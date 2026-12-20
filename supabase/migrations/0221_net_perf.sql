-- v0.31.1: far fewer requests per player, safer retries, and unpredictable dice.
--  1. Random numbers
--     a. rng_*: a counter-based generator (HMAC-SHA-256). A value is worked out from a key, a stream name and an
--        index, in any order, with nothing stored. src/lib/rng.ts gives the same values in the browser.
--     b. Keys are derived from one server-only master key (rng_keys). Players get public seeds for cosmetic use
--        (rng_seeds()); server streams (weather) use keys that never leave the database.
--     c. rnd(): every gameplay roll now comes from the operating system's secure generator instead of random(),
--        whose state could in theory be worked out from enough observed rolls.
--  2. play(): one request carries an ordered list of calls (actions and the reads that follow them), each in its own
--     savepoint, with an idempotency key, a sequence number, a state revision and a per-player rate limit.
--  3. pulse(): one cheap check replaces five polling timers; poke(): the database nudges a player over Realtime.
--  4. The stat sheet inside get_my_state() works out all passive bonuses in one pass.
--  5. One scheduled job a minute instead of five; an index for the trade poll.
--  6. Ukrainian for the patch notes and the new error texts.
-- Nothing is removed: every function older clients call keeps working. Re-runnable.

-- ===============================================================================================================
-- 1. Random numbers
-- ===============================================================================================================

-- The master key. Only the database owner reads it; every other key is derived from it and it never leaves.
create table if not exists public.rng_keys (
  id int primary key check (id = 1),
  key bytea not null,
  made_at timestamptz not null default now()
);
alter table public.rng_keys enable row level security;
revoke all on public.rng_keys from public, anon, authenticated;
insert into public.rng_keys (id, key)
select 1, decode(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 'hex')
on conflict (id) do nothing;

-- Tunables for this migration (seed period, batch limits). Server-only.
create table if not exists public.net_tune (key text primary key, val numeric not null, note text);
alter table public.net_tune enable row level security;
revoke all on public.net_tune from public, anon, authenticated;
insert into public.net_tune (key, val, note) values
  ('seed_secs', 1800, 'How long a public (cosmetic) seed lasts, in seconds'),
  ('batch_max', 24, 'Most calls in one play() request'),
  ('calls_per_min', 600, 'Most calls one account may send through play() in a minute'),
  ('reqs_per_min', 240, 'Most play() requests one account may send in a minute'),
  ('idem_minutes', 15, 'How long the answer to a batch with actions is kept for retries'),
  ('stale_secs', 300, 'A batch with actions that says it was sent longer ago (or further ahead) than this is refused'),
  ('batch_ms', 4000, 'Time budget of one play() request; calls after it are sent back as not run')
on conflict (key) do nothing;
create or replace function public.net_tune(k text) returns numeric
language sql stable security definer set search_path = public as $$
  select val from public.net_tune where key = k
$$;
revoke all on function public.net_tune(text) from public, anon, authenticated;

-- The block of 32 bytes for (key, stream, index, block): HMAC-SHA-256(key, stream || 0x00 || index as 8 bytes
-- big-endian || block as 4 bytes big-endian). A proven keyed function: without the key, no output says anything
-- about any other.
create or replace function public.rng_raw(p_key bytea, p_stream text, p_index bigint, p_block int default 0) returns bytea
language sql immutable strict parallel safe set search_path = public, extensions as $$
  select hmac(convert_to(p_stream, 'UTF8') || '\x00'::bytea || int8send(p_index) || int4send(p_block), p_key, 'sha256')
$$;

-- A number in [0, 1) with 53 random bits (every double in steps of 2^-53, the same on every platform).
create or replace function public.rng_float(p_key bytea, p_stream text, p_index bigint) returns double precision
language sql immutable strict parallel safe set search_path = public, extensions as $$
  select (('x' || encode(substring(public.rng_raw(p_key, p_stream, p_index, 0) from 1 for 7), 'hex'))::bit(56)::bigint >> 3)::double precision
         / 9007199254740992.0
$$;

-- A whole number in [0, n) without modulo bias: 32-bit words are drawn until one falls below the largest multiple
-- of n (rejection sampling). Word j is bytes 4j..4j+3 of block j / 8, so the answer is still a pure function of
-- (key, stream, index).
create or replace function public.rng_int(p_key bytea, p_stream text, p_index bigint, p_n int) returns int
language plpgsql immutable strict parallel safe set search_path = public, extensions as $$
declare lim bigint; h bytea; w bigint;
begin
  if p_n < 1 then raise exception '%', 'rng_int: n must be at least 1'; end if;
  if p_n = 1 then return 0; end if;
  lim := (4294967296 / p_n) * p_n;
  for j in 0 .. 127 loop
    if j % 8 = 0 then h := public.rng_raw(p_key, p_stream, p_index, j / 8); end if;
    w := (get_byte(h, (j % 8) * 4)::bigint << 24) | (get_byte(h, (j % 8) * 4 + 1) << 16)
       | (get_byte(h, (j % 8) * 4 + 2) << 8) | get_byte(h, (j % 8) * 4 + 3);
    if w < lim then return (w % p_n)::int; end if;
  end loop;
  -- 128 refusals in a row has a chance below 2^-128.
  raise exception '%', 'rng_int: no word accepted';
end $$;

-- Picks position 1..n by weight (weights need not sum to anything); 0 when none is positive.
create or replace function public.rng_pick(p_key bytea, p_stream text, p_index bigint, p_weights numeric[]) returns int
language plpgsql immutable strict parallel safe set search_path = public, extensions as $$
declare total numeric := 0; x numeric; acc numeric := 0; last int := 0;
begin
  for i in 1 .. coalesce(array_length(p_weights, 1), 0) loop
    if p_weights[i] > 0 then total := total + p_weights[i]; end if;
  end loop;
  if total <= 0 then return 0; end if;
  x := public.rng_float(p_key, p_stream, p_index)::numeric * total;
  for i in 1 .. array_length(p_weights, 1) loop
    if p_weights[i] > 0 then
      acc := acc + p_weights[i]; last := i;
      if x < acc then return i; end if;
    end if;
  end loop;
  return last;
end $$;
revoke all on function public.rng_raw(bytea, text, bigint, int) from public, anon, authenticated;
revoke all on function public.rng_float(bytea, text, bigint) from public, anon, authenticated;
revoke all on function public.rng_int(bytea, text, bigint, int) from public, anon, authenticated;
revoke all on function public.rng_pick(bytea, text, bigint, numeric[]) from public, anon, authenticated;

-- A derived key: HMAC(master, label). Labels starting with 'pub' are the only ones whose keys are ever sent out.
create or replace function public.rng_key(p_label text) returns bytea
language sql stable security definer set search_path = public, extensions as $$
  select hmac(convert_to(p_label, 'UTF8'), k.key, 'sha256') from public.rng_keys k where k.id = 1
$$;
revoke all on function public.rng_key(text) from public, anon, authenticated;

-- The public (cosmetic) seeds of the signed-in hero: the one in use and the next one, each with its time window,
-- plus the world's seed that every player shares. Epochs are staggered per hero so that not everyone changes seed
-- in the same second. Nothing is stored: a seed is HMAC(master, 'pub|hero|epoch'), so two requests at once, a
-- reconnect or a restart always give the same answer.
create or replace function public.rng_seeds() returns jsonb
language plpgsql stable security definer set search_path = public, extensions as $$
declare
  c public.characters := public.my_character();
  per int := greatest(60, coalesce(public.net_tune('seed_secs'), 1800)::int);
  t bigint := floor(extract(epoch from now()))::bigint;
  shift int; e bigint; w bigint;
begin
  if c.id is null then return null; end if;
  shift := (('x' || substr(md5(c.id::text), 1, 7))::bit(28)::int) % per;
  e := (t + shift) / per;
  w := t / per;
  return jsonb_build_object(
    'period', per,
    'cur', jsonb_build_object('id', e, 'key', encode(public.rng_key('pub|' || c.id || '|' || e), 'hex'),
                              'from', (e * per - shift) * 1000, 'until', ((e + 1) * per - shift) * 1000),
    'next', jsonb_build_object('id', e + 1, 'key', encode(public.rng_key('pub|' || c.id || '|' || (e + 1)), 'hex'),
                               'from', ((e + 1) * per - shift) * 1000, 'until', ((e + 2) * per - shift) * 1000),
    'world', jsonb_build_object('id', w, 'key', encode(public.rng_key('pubworld|' || w), 'hex'),
                                'from', w * per * 1000, 'until', (w + 1) * per * 1000));
end $$;
revoke all on function public.rng_seeds() from public, anon;
grant execute on function public.rng_seeds() to authenticated;

-- Every gameplay roll. In [0, 1) with 53 bits from the operating system's secure generator (gen_random_uuid() is
-- built on it and needs no extension). Tests set tv.rng_pg = '1' to get random() back, so that setseed() still
-- makes a fight play out the same way every run. A plain SQL function without settings, so Postgres inlines it.
create or replace function public.rnd() returns double precision
language sql volatile parallel restricted as $$
  select case when pg_catalog.current_setting('tv.rng_pg', true) = '1' then pg_catalog.random()
    else ((('x' || pg_catalog.encode(pg_catalog.substring(pg_catalog.uuid_send(pg_catalog.gen_random_uuid()), 9, 8), 'hex'))::bit(64)::bigint
          & 9007199254740991)::double precision / 9007199254740992.0) end
$$;
revoke all on function public.rnd() from public, anon, authenticated;

-- Every function of the game that rolls with random() rolls with rnd() from now on. The text of each function is
-- otherwise untouched (settings, volatility, owner and grants stay as they are).
do $$
declare r record; def text; n int := 0;
begin
  for r in
    select p.oid, p.oid::regprocedure::text as sig
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
       and p.prosrc ~ '\mrandom\(\)' and p.proname <> 'rnd'
  loop
    def := pg_get_functiondef(r.oid);
    if def ~ 'pg_catalog\.random\(\)' then raise exception 'rnd patch: % calls pg_catalog.random()', r.sig; end if;
    execute regexp_replace(def, '\mrandom\(\)', 'public.rnd()', 'g');
    n := n + 1;
  end loop;
  raise notice 'rnd(): % functions now roll with the secure generator', n;
end $$;

-- Weather was hashtext(cell : block) % 100000: no secret (anyone could work out next week's storms) and a modulo.
-- It is now a keyed stream: index = the 3-hour block, stream = the weather cell.
do $$
declare def text := pg_get_functiondef('public.weather_at(text, timestamptz)'::regprocedure); a text;
begin
  a := $a$u := (abs(hashtext(coalesce(r.wcell, '') || ':' || public.weather_block(r.wcell, t))) % 100000) / 100000.0;$a$;
  if position(a in def) > 0 then
    execute replace(def, a,
      $b$u := public.rng_float(public.rng_key('srv|weather'), coalesce(r.wcell, ''), public.weather_block(r.wcell, t))::numeric;  /* keyed stream (migration 0221) */$b$);
  elsif position('keyed stream (migration 0221)' in def) = 0 then
    raise exception 'weather_at: the line to replace was not found';
  end if;
end $$;

-- ===============================================================================================================
-- 2. play(): an ordered batch of calls in one request
-- ===============================================================================================================
-- What may travel in a batch. 'read': safe to run again (polls, sync). 'act': changes the hero alone; its answer
-- is kept under the batch's key so a retry never runs it twice. Anything not listed must be sent on its own, at
-- once: fights, PvP, trades between players, auctions, guilds, sieges, parties, chat.
create table if not exists public.play_rules (
  fn text primary key,
  kind text not null check (kind in ('read', 'act'))
);
alter table public.play_rules enable row level security;
revoke all on public.play_rules from public, anon, authenticated;
insert into public.play_rules (fn, kind)
select x, 'read' from unnest(array[
  'sync', 'get_my_state', 'get_skill_points', 'pulse', 'rng_seeds', 'hero_stamp', 'battles_recent',
  'nearby', 'ground_here', 'get_city_state', 'get_town', 'party_state', 'trade_state', 'trade_news', 'trade_ledger',
  'pvp_poll', 'pvp_state', 'pvp_ladder', 'mail_count', 'mail_state', 'friends_state', 'auto_sessions_mine',
  'auto_salvage_explain', 'junk_state', 'my_chat_status', 'is_admin', 'my_guild', 'guild_list', 'siege_state',
  'engine_state', 'settlement_state', 'city_works', 'clime_map', 'clime_almanac', 'content_revs', 'fallen_board',
  'chronicle', 'charter_state', 'court_state', 'embassy_state', 'caravan_toll_state', 'enchant_info', 'cook_preview',
  'grocer_goods', 'larder', 'monster_variants_info', 'order_catalog_for', 'orders_state', 'profession_sheet',
  'rune_state', 'tavern_state', 'war_board', 'water_sources', 'auction_browse', 'auction_browse_resources',
  'auction_my_resources']) x
on conflict (fn) do nothing;
insert into public.play_rules (fn, kind)
select x, 'act' from unnest(array[
  -- the hero's build and gear
  'allocate_stat', 'equip_item', 'unequip_item', 'equip_belt', 'equip_skill', 'learn_skill', 'learn_perk',
  'refund_perk', 'set_mastery', 'set_skill_sigils', 'set_arrows', 'set_auto_style', 'set_auto_salvage',
  'set_portrait', 'lock_item', 'choose_race', 'choose_role', 'choose_second_spec', 'choose_side',
  'choose_subclass', 'change_side', 'create_character', 'trainer_reset_stats', 'trainer_reset_tree',
  'trainer_switch_role', 'trainer_switch_spec', 'train', 'train_mount',
  -- moving and working alone
  'start_auto', 'stop_auto', 'start_fight', 'travel', 'journey', 'cancel_travel', 'plan_route', 'stop_route',
  'continue_route', 'plan_walk', 'stop_walk', 'city_walk', 'gather', 'gather_stop', 'craft', 'craft_start',
  'craft_stop', 'cook', 'eat_dish', 'draw_water', 'use_relic', 'field_use', 'field_cast',
  -- the hero's own things
  'repair_items', 'dismantle_items', 'disenchant', 'drop_item', 'enchant_random', 'enchant_targeted',
  'lift_curse', 'upgrade_item', 'rune_combine', 'rune_inscribe', 'rune_refine', 'rune_socket', 'rune_unsocket',
  -- buying from and selling to the game's own merchants (never another player)
  'buy_item', 'buy_consumable', 'buy_food', 'buy_mount', 'sell_item', 'sell_items', 'sell_resource',
  'junk_sell_bulk', 'embassy_buy_mount', 'escort_hire',
  -- quests, story, court, charters, companions
  'accept_quest', 'abandon_quest', 'claim_quest', 'story_talk', 'court_take', 'court_drop', 'court_claim',
  'contract_take', 'contract_drop', 'contract_deliver', 'charter_unlock', 'charter_rank_up', 'charter_capstone',
  'companion_ascend', 'companion_dismiss', 'companion_learn', 'companion_set_active', 'companion_train',
  'companion_tree_reset', 'tavern_hire', 'tavern_hire_recruit', 'tavern_reroll', 'war_take', 'war_drop',
  'embassy_register',
  -- the hero's own mail box, notices and lists
  'mail_read', 'mail_delete', 'mail_collect', 'mail_return', 'chat_notices_seen', 'block_hero', 'unblock_hero',
  'friend_add', 'friend_answer', 'friend_cancel', 'friend_remove', 'report_chat']) x
on conflict (fn) do nothing;

create or replace function public.play_kind(p_fn text) returns text
language sql stable security definer set search_path = public as $$
  select kind from public.play_rules where fn = p_fn
$$;
revoke all on function public.play_kind(text) from public, anon;
grant execute on function public.play_kind(text) to authenticated;

-- Game functions pass hints to each other in transaction-local settings (tv.craft_aim, tv.rarity_floor, the stat
-- sheet cache...). A request used to be one call, so nothing ever met a leftover. Between the calls of a batch
-- every one of them is cleared, which is exactly what a new request on a pooled connection sees. The list is
-- rebuilt from the functions' own text (play_gucs_refresh, also once a minute when a function changed), and
-- tests/db/play.test.mjs fails if a setting is missing. tv.rng_pg and tv.mvar_force are test switches set from
-- outside and are left alone.
create table if not exists public.play_gucs (name text primary key);
alter table public.play_gucs enable row level security;
revoke all on public.play_gucs from public, anon, authenticated;
create table if not exists public.play_gucs_mark (id int primary key check (id = 1), mark text not null);
alter table public.play_gucs_mark enable row level security;
revoke all on public.play_gucs_mark from public, anon, authenticated;

create or replace function public.play_gucs_refresh() returns int
language plpgsql volatile security definer set search_path = public as $$
declare n int; m text;
begin
  select count(*) || ':' || coalesce(max(p.xmin::text::bigint), 0) || ':' || coalesce(max(p.oid::bigint), 0) into m
    from pg_proc p where p.pronamespace = 'public'::regnamespace;
  if exists (select 1 from public.play_gucs_mark where id = 1 and mark = m) then return 0; end if;
  insert into public.play_gucs (name)
  select distinct x[1] from pg_proc p, regexp_matches(p.prosrc, '''(tv\.[a-z_0-9]+)''', 'g') x
   where p.pronamespace = 'public'::regnamespace and x[1] not in ('tv.rng_pg', 'tv.mvar_force')
  on conflict (name) do nothing;
  get diagnostics n = row_count;
  insert into public.play_gucs_mark (id, mark) values (1, m) on conflict (id) do update set mark = excluded.mark;
  return n;
end $$;
revoke all on function public.play_gucs_refresh() from public, anon, authenticated;

create or replace function public.play_tidy() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform set_config(g.name, '', true) from public.play_gucs g
   where coalesce(current_setting(g.name, true), '') <> '';
end $$;
revoke all on function public.play_tidy() from public, anon;
grant execute on function public.play_tidy() to authenticated;

-- One row per account: the state revision, the rate window and the last sequence number. Its row lock is what
-- makes two requests of the same account run one after the other.
create table if not exists public.play_state (
  user_id uuid primary key,
  rev bigint not null,
  inst text,
  seq bigint,
  win timestamptz not null default now(),
  calls int not null default 0,
  reqs int not null default 0
);
alter table public.play_state enable row level security;
revoke all on public.play_state from public, anon, authenticated;

-- Answers to batches with actions, kept for retries (idem_minutes).
create table if not exists public.play_done (
  user_id uuid not null,
  key text not null,
  at timestamptz not null default now(),
  fp text not null,
  acks jsonb not null,
  primary key (user_id, key)
);
create index if not exists play_done_at on public.play_done (at);
alter table public.play_done enable row level security;
revoke all on public.play_done from public, anon, authenticated;

-- Opens a batch: rate limit, the account's lock, a new revision, and the stored answer when this key was already
-- run. p_key is null for a batch of reads.
create or replace function public.play_begin(p_key text, p_inst text, p_seq bigint, p_sent bigint, p_n int, p_fp text)
returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  uid uuid := auth.uid(); st public.play_state; d public.play_done; old_lt text;
  ms bigint := floor(extract(epoch from clock_timestamp()) * 1000)::bigint;
  max_n int := coalesce(public.net_tune('batch_max'), 24)::int;
  cpm int := coalesce(public.net_tune('calls_per_min'), 600)::int;
  rpm int := coalesce(public.net_tune('reqs_per_min'), 240)::int;
  stale bigint := coalesce(public.net_tune('stale_secs'), 300)::bigint * 1000;
begin
  if uid is null then
    raise exception 'Sign in first' using detail = public.err_ev('e_play_auth', '[]'::jsonb);
  end if;
  if p_n < 1 or p_n > max_n then
    raise exception 'Too many calls in one request' using detail = public.err_ev('e_play_size', jsonb_build_array(max_n));
  end if;
  if p_key is not null and (length(p_key) < 8 or length(p_key) > 64) then
    raise exception 'Bad request key' using detail = public.err_ev('e_play_key', '[]'::jsonb);
  end if;
  -- 1. Over the limit already: refuse without waiting for anything.
  select * into st from public.play_state where user_id = uid;
  if found and st.win > now() - interval '60 seconds' and (st.calls + p_n > cpm or st.reqs + 1 > rpm) then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
  -- 2. The account's lock (held to the end of the request) and the next revision. A request that cannot get
  --    the lock in 4 seconds gives up instead of holding a connection.
  old_lt := current_setting('lock_timeout');
  perform set_config('lock_timeout', '4s', true);
  begin
    insert into public.play_state as s (user_id, rev, win, calls, reqs) values (uid, ms, now(), p_n, 1)
    on conflict (user_id) do update set
      rev = greatest(s.rev + 1, ms),
      win = case when s.win > now() - interval '60 seconds' then s.win else now() end,
      calls = case when s.win > now() - interval '60 seconds' then s.calls + p_n else p_n end,
      reqs = case when s.win > now() - interval '60 seconds' then s.reqs + 1 else 1 end
    returning * into st;
  exception when lock_not_available then
    perform set_config('lock_timeout', old_lt, true);
    raise exception 'Another request of yours is still running. Try again.' using detail = public.err_ev('e_play_busy', '[]'::jsonb);
  end;
  perform set_config('lock_timeout', old_lt, true);
  if st.calls > cpm or st.reqs > rpm then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
  -- 3. A batch with actions: the same key again gets the first answer; a new key must be fresh and in order.
  if p_key is not null then
    delete from public.play_done where user_id = uid and at < now() - make_interval(mins => coalesce(public.net_tune('idem_minutes'), 15)::int);
    select * into d from public.play_done where user_id = uid and key = p_key;
    if found then
      if d.fp is distinct from p_fp then
        raise exception 'This request key was used for something else' using detail = public.err_ev('e_play_key_reuse', '[]'::jsonb);
      end if;
      return jsonb_build_object('rev', st.rev, 'acks', d.acks, 'ms', coalesce(public.net_tune('batch_ms'), 4000));
    end if;
    if p_sent is null or abs(ms - p_sent) > stale then
      raise exception 'This request is too old. Send it again.' using detail = public.err_ev('e_play_stale', jsonb_build_array(ms));
    end if;
    if p_inst is not null and p_inst = st.inst and p_seq is not null and st.seq is not null and p_seq <= st.seq then
      raise exception 'This request arrived out of order' using detail = public.err_ev('e_play_order', jsonb_build_array(st.seq));
    end if;
    update public.play_state set inst = p_inst, seq = p_seq where user_id = uid;
  end if;
  return jsonb_build_object('rev', st.rev, 'ms', coalesce(public.net_tune('batch_ms'), 4000));
end $$;
revoke all on function public.play_begin(text, text, bigint, bigint, int, text) from public, anon;
grant execute on function public.play_begin(text, text, bigint, bigint, int, text) to authenticated;

-- Closes a batch with actions: the answers are kept under its key.
create or replace function public.play_end(p_key text, p_fp text, p_acks jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null or p_key is null then return; end if;
  insert into public.play_done (user_id, key, fp, acks) values (uid, p_key, p_fp, p_acks)
  on conflict (user_id, key) do nothing;
end $$;
revoke all on function public.play_end(text, text, jsonb) from public, anon;
grant execute on function public.play_end(text, text, jsonb) to authenticated;

-- A short fingerprint of what the client shows of the hero. Every play() answer carries it, so the client knows
-- from any answer (also a cheap pulse) whether something changed behind its back and a sync is due.
create or replace function public.hero_stamp() returns text
language sql stable security definer set search_path = public as $$
  select md5(concat_ws('|',
    coalesce(c.action, '~'), coalesce(c.action_ends_at::text, '~'), coalesce(c.action_zone, '~'), c.location,
    coalesce(c.city_spot, '~'), coalesce(c.auto_monster, '~'), c.level, c.xp, c.gold, c.hp, c.hp_updated_at,
    c.stat_points, coalesce(c.group_auto::text, '~'), coalesce(array_length(c.route, 1), 0),
    coalesce((select b.id from public.battles b where b.character_id = c.id and b.status = 'active'), 0),
    coalesce((select l.id from public.adventure_log l where l.character_id = c.id order by l.id desc limit 1), 0),
    (select count(*) || ':' || coalesce(max(i.id), 0) from public.inventory i where i.character_id = c.id)))
  from public.my_character() c where c.id is not null
$$;
revoke all on function public.hero_stamp() from public, anon;
grant execute on function public.hero_stamp() to authenticated;

-- The statement that runs one call: public.<fn>(name => value, ...) with the values taken from the call's JSON,
-- the way the Data API does it. Only arguments the function really has are accepted.
create or replace function public.play_stmt(p_fn text, p_args jsonb, out stmt text, out is_void boolean)
language plpgsql stable set search_path = public as $$
declare keys text[]; f record; cols text[] := '{}'; named text[] := '{}';
begin
  keys := coalesce(array(select jsonb_object_keys(case when jsonb_typeof(p_args) = 'object' then p_args else '{}'::jsonb end)), '{}');
  select p.oid, p.proretset, p.prorettype, p.pronargs, coalesce(p.proargnames[1:p.pronargs], '{}') as names, p.proargtypes
    into f
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = p_fn and p.prokind = 'f'
     and (p.proargmodes is null or not (p.proargmodes && array['o', 'b', 'v']::"char"[]))
     and (p.pronargs = 0 or (array_length(p.proargnames, 1) >= p.pronargs and not ('' = any(p.proargnames[1:p.pronargs]))))
     and keys <@ coalesce(p.proargnames[1:p.pronargs], '{}')
     and coalesce(p.proargnames[1:(p.pronargs - p.pronargdefaults)], '{}') <@ keys
   order by p.pronargs limit 1;
  if not found then
    raise exception 'No such call' using detail = public.err_ev('e_play_args', jsonb_build_array(p_fn));
  end if;
  for i in 1 .. f.pronargs loop
    if f.names[i] = any(keys) then
      cols := cols || format('%I %s', f.names[i], format_type(f.proargtypes[i - 1], null));
      named := named || format('%I => r.%I', f.names[i], f.names[i]);
    end if;
  end loop;
  is_void := f.prorettype = 'void'::regtype;
  if f.proretset then
    stmt := format('select coalesce(json_agg(x), ''[]''::json) from %s public.%I(%s) x',
      case when cardinality(cols) > 0 then format('jsonb_to_record($1) as r(%s), lateral', array_to_string(cols, ', ')) else '' end,
      p_fn, array_to_string(named, ', '));
  else
    stmt := format('select %s public.%I(%s)%s%s',
      case when is_void then '' else 'to_json(' end, p_fn, array_to_string(named, ', '),
      case when is_void then '' else ')' end,
      case when cardinality(cols) > 0 then format(' from jsonb_to_record($1) as r(%s)', array_to_string(cols, ', ')) else '' end);
  end if;
end $$;
revoke all on function public.play_stmt(text, jsonb) from public, anon;
grant execute on function public.play_stmt(text, jsonb) to authenticated;

-- The batch itself. It runs with the caller's own rights (not the owner's), so a batch can never call anything the
-- player could not call directly. Request: {k: key, i: client instance, n: sequence number, t: when it was sent
-- (server time, ms), c: [{f: function, a: {arguments}, g: chain, h: hash of the answer the client holds}]}.
-- Answer: {rev, t, hs, dup, r: [one per call]} where an entry is {d: result (, h: hash)} | {u: 1} unchanged |
-- {e: [message, details, hint, code]} | {s: 1} skipped because an earlier call of its chain failed |
-- {s: 2} not run, out of time.
create or replace function public.play(p jsonb) returns json
language plpgsql volatile set search_path = public as $$
declare
  calls jsonb := coalesce(p -> 'c', '[]'::jsonb);
  key text := nullif(p ->> 'k', '');
  n int; st jsonb; acks jsonb; has_act boolean := false; fp text;
  kinds text[] := '{}'; failed text[] := '{}'; out json[] := '{}'; store jsonb := '[]'::jsonb;
  one jsonb; fn text; args jsonb; kind text; grp text; item json; res json; h text;
  q record; t0 timestamptz := clock_timestamp(); budget numeric;
  m text; dt text; hnt text; code text;
begin
  if jsonb_typeof(calls) is distinct from 'array' then
    raise exception 'Bad request' using detail = public.err_ev('e_play_bad', '[]'::jsonb);
  end if;
  n := jsonb_array_length(calls);
  for i in 0 .. n - 1 loop
    kind := coalesce(public.play_kind(calls -> i ->> 'f'), 'no');
    kinds := kinds || kind;
    if kind = 'act' then has_act := true; end if;
  end loop;
  if has_act and key is null then
    raise exception 'Bad request key' using detail = public.err_ev('e_play_key', '[]'::jsonb);
  end if;
  fp := md5(calls::text);
  st := public.play_begin(case when has_act then key end, p ->> 'i', (p ->> 'n')::bigint, (p ->> 't')::bigint, n, fp);
  acks := st -> 'acks';
  budget := (st ->> 'ms')::numeric;
  for i in 0 .. n - 1 loop
    one := calls -> i; fn := one ->> 'f'; args := one -> 'a'; grp := one ->> 'g'; kind := kinds[i + 1];
    if acks is not null and kind = 'act' then
      item := (acks -> i)::json;   -- the answer from the first time; never run again
      if grp is not null and item::jsonb ? 'e' then failed := failed || grp; end if;
    elsif grp is not null and grp = any(failed) then
      item := json_build_object('s', 1);
    elsif i > 0 and extract(epoch from clock_timestamp() - t0) * 1000 > budget then
      item := json_build_object('s', 2);
    else
      begin
        if kind = 'no' then
          raise exception 'This call cannot be part of a batch' using detail = public.err_ev('e_play_direct', jsonb_build_array(fn));
        end if;
        q := public.play_stmt(fn, args);
        res := null;
        if q.is_void then
          if position('$1' in q.stmt) > 0 then execute q.stmt using args; else execute q.stmt; end if;
        elsif position('$1' in q.stmt) > 0 then
          execute q.stmt into res using args;
        else
          execute q.stmt into res;
        end if;
        if one ? 'h' then
          h := md5(coalesce(res::text, ''));
          item := case when h = one ->> 'h' then json_build_object('u', 1) else json_build_object('d', res, 'h', h) end;
        else
          item := json_build_object('d', res);
        end if;
      exception when others then
        get stacked diagnostics m = message_text, dt = pg_exception_detail, hnt = pg_exception_hint, code = returned_sqlstate;
        item := json_build_object('e', json_build_array(m, nullif(dt, ''), nullif(hnt, ''), code));
        if grp is not null then failed := failed || grp; end if;
      end;
      perform public.play_tidy();
    end if;
    out := out || item;
    if has_act and acks is null then
      store := store || case when kind <> 'act' then 'null'::jsonb
                             when length(item::text) > 8000 then '{"d": null, "big": 1}'::jsonb
                             else item::jsonb end;
    end if;
  end loop;
  if has_act and acks is null then perform public.play_end(key, fp, store); end if;
  return json_build_object('v', 1, 'rev', (st ->> 'rev')::bigint,
    't', floor(extract(epoch from clock_timestamp()) * 1000)::bigint,
    'hs', public.hero_stamp(), 'dup', acks is not null, 'r', array_to_json(out));
end $$;
revoke all on function public.play(jsonb) from public, anon;
grant execute on function public.play(jsonb) to authenticated;

-- What the client needs to know to use play(): which calls may travel together, and the limits. Asked for once
-- per visit; a client that never asks (or an older one) simply sends every call on its own, as before.
create or replace function public.play_info() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('v', 1,
    'read', (select coalesce(jsonb_agg(fn order by fn), '[]'::jsonb) from public.play_rules where kind = 'read'),
    'act', (select coalesce(jsonb_agg(fn order by fn), '[]'::jsonb) from public.play_rules where kind = 'act'),
    'max', coalesce(public.net_tune('batch_max'), 24)::int,
    't', floor(extract(epoch from clock_timestamp()) * 1000)::bigint)
$$;
revoke all on function public.play_info() from public, anon;
grant execute on function public.play_info() to authenticated;

-- The hero's latest finished fights, newest first (what the client read from the battles table one request at a
-- time; as a function it can ride in a batch).
create or replace function public.battles_recent(p_limit int default 15) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(b) order by b.id desc), '[]'::jsonb)
    from (select x.* from public.battles x, public.my_character() c
           where x.character_id = c.id and x.status <> 'active'
           order by x.id desc limit greatest(1, least(coalesce(p_limit, 15), 30))) b
$$;
revoke all on function public.battles_recent(int) from public, anon;
grant execute on function public.battles_recent(int) to authenticated;

-- ===============================================================================================================
-- 3. pulse(): one cheap check instead of five polling timers; poke(): the database nudges the player
-- ===============================================================================================================
-- A short stamp per feature. The client keeps the last ones and loads a feature's details only when its stamp
-- changes. Also does for an idle hero what sync() does at night (night_watch), so no full sync is needed for it.
create or replace function public.pulse() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character(); pid bigint;
begin
  if c.id is null then return null; end if;
  perform public.night_watch(c.id);
  perform public.trade_expire();
  pid := public.party_of(c.id);
  return jsonb_build_object(
    'party', concat_ws(':', coalesce(pid::text, '-'),
      (select count(*) from public.party_members m where m.party_id = pid),
      (select coalesce(string_agg(i.party_id::text, ',' order by i.party_id), '-') from public.party_invites i
        where i.character_id = c.id and i.created_at > now() - public.party_invite_ttl()),
      (select coalesce(string_agg(i.character_id::text, ',' order by i.character_id), '-') from public.party_invites i
        where i.party_id = pid and i.created_at > now() - public.party_invite_ttl()),
      coalesce((select b.group_id::text from public.battles b
                 where b.character_id = c.id and b.status = 'active' and b.group_id is not null), '-'),
      coalesce(c.group_auto::text, '-')),
    'trade', (select coalesce(string_agg(concat_ws('/', x.id, x.status, floor(extract(epoch from x.updated_at) * 1000)::bigint, x.b_joined), ',' order by x.id), '-')
                from public.trades x
               where (x.a = c.id or x.b = c.id)
                 and (x.status = 'open' or (x.status <> 'open' and x.closed_at > now() - interval '1 minute'))),
    'pvp', concat_ws(':',
      coalesce((select p.id::text from public.pvp_fights p
                 where p.status = 'active' and p.live and c.id = any(p.side_a || p.side_b) order by p.id desc limit 1), '-'),
      (select coalesce(string_agg(p.id::text, ',' order by p.id), '-') from public.pvp_fights p
        where p.status = 'pending' and p.created_at > now() - public.pvp_ttl() and (p.challenger = c.id or p.target = c.id))),
    'mail', (select count(*)::int from public.mail m
              where m.to_id = c.id and not m.hidden_to and m.arrives_at <= now()
                and (m.read_at is null or (m.post is not null and m.collected_at is null))),
    'friends', concat_ws(':', (select count(*) from public.friend_requests r where r.to_id = c.id),
                              (select count(*) from public.friends f where f.owner = c.id)),
    'ground', (select concat_ws(':', count(*), coalesce(max(g.id), 0)) from public.ground_items g
                where g.zone_id = c.location and g.expires_at > now()));
end $$;
revoke all on function public.pulse() from public, anon;
grant execute on function public.pulse() to authenticated;

-- The trade poll (and pulse) look for trades closed in the last minute; without this they read every old trade.
create index if not exists trades_closed_recent on public.trades (closed_at) where status <> 'open';

-- A nudge to one hero over Realtime ("look at your party / trades / duels / friends / mail now"). The client
-- already listens on tv:me:<hero>; with nudges it can check far less often.
create or replace function public.poke(p_char uuid, p_what text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_char is null then return; end if;
  perform public.rt_send('tv:me:' || p_char::text, 'poke', jsonb_build_object('k', p_what));
end $$;
revoke all on function public.poke(uuid, text) from public, anon, authenticated;

create or replace function public.poke_trg() returns trigger
language plpgsql volatile security definer set search_path = public as $$
declare r record; x uuid;
begin
  if tg_table_name = 'party_invites' then
    perform public.poke(coalesce(new.character_id, old.character_id), 'party');
  elsif tg_table_name = 'party_members' then
    perform public.poke(coalesce(new.character_id, old.character_id), 'party');
    for r in select m.character_id from public.party_members m
              where m.party_id = coalesce(new.party_id, old.party_id) and m.character_id <> coalesce(new.character_id, old.character_id) loop
      perform public.poke(r.character_id, 'party');
    end loop;
  elsif tg_table_name = 'party_fights' then
    -- A party fight started or ended: every member should look (the leader may have pulled them in).
    if tg_op = 'INSERT' or new.status is distinct from old.status then
      for r in select m.character_id from public.party_members m where m.party_id = new.party_id loop
        perform public.poke(r.character_id, 'party');
      end loop;
    end if;
  elsif tg_table_name = 'trades' then
    perform public.poke(new.a, 'trade');
    perform public.poke(new.b, 'trade');
  elsif tg_table_name = 'pvp_fights' then
    if tg_op = 'INSERT' or new.status is distinct from old.status or new.seq is distinct from old.seq then
      for x in select distinct u from unnest(coalesce(new.side_a, '{}') || coalesce(new.side_b, '{}') || array[new.challenger, new.target]) u where u is not null loop
        perform public.poke(x, 'pvp');
      end loop;
    end if;
  elsif tg_table_name = 'friend_requests' then
    perform public.poke(coalesce(new.to_id, old.to_id), 'friends');
    perform public.poke(coalesce(new.from_id, old.from_id), 'friends');
  elsif tg_table_name = 'friends' then
    perform public.poke(coalesce(new.owner, old.owner), 'friends');
  elsif tg_table_name = 'mail' then
    if new.arrives_at <= now() + interval '5 seconds' then perform public.poke(new.to_id, 'mail'); end if;
  end if;
  return null;
exception when others then
  return null;   -- a nudge must never stop the action that caused it
end $$;
revoke all on function public.poke_trg() from public, anon, authenticated;

do $$
declare t text; ev text;
begin
  for t, ev in values ('party_invites', 'insert or delete'), ('party_members', 'insert or delete'),
                      ('party_fights', 'insert or update of status'), ('trades', 'insert or update'),
                      ('pvp_fights', 'insert or update'), ('friend_requests', 'insert or delete'),
                      ('friends', 'insert or delete'), ('mail', 'insert') loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists zz_poke on public.%I', t);
      execute format('create trigger zz_poke after %s on public.%I for each row execute function public.poke_trg()', ev, t);
    end if;
  end loop;
end $$;

-- ===============================================================================================================
-- 4. The stat sheet: all passive bonuses in one pass
-- ===============================================================================================================
-- get_my_state() asks for about 40 bonuses. Each one walked the hero's passives, masteries and curses again
-- (about a quarter of the whole answer for a developed hero). Inside the request-level cache that exists since
-- v0.22.19 they are now summed once per hero, for every effect at the same time, and each lookup reads the result.
-- Outside that cache nothing changes. tests/db/play.test.mjs checks both ways give the same numbers.
do $$
begin
  if to_regprocedure('public.perk_bonus_v0110_each(uuid, text)') is null then
    alter function public.perk_bonus_v0110(uuid, text) rename to perk_bonus_v0110_each;
  end if;
end $$;

create or replace function public.perk_bonus_map(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(b.eff, b.v), '{}'::jsonb) from (
    select a.eff, sum(a.v) as v from (
      select p.effect as eff, cp.rank * p.per_rank as v
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
       where cp.character_id = cid
      union all
      select e.key, cp.rank * (e.value #>> '{}')::numeric
                    * case when p.mastery is not null and (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, p.mastery) else 1 end
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
        cross join lateral jsonb_each(case when jsonb_typeof(p.fx) = 'object' then p.fx else '{}'::jsonb end) e
       where cp.character_id = cid
      union all
      select e.key, (e.value #>> '{}')::numeric
                    * case when (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, m.id) else 1 end
        from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
        cross join lateral jsonb_each(case when jsonb_typeof(m.effects) = 'object' then m.effects else '{}'::jsonb end) e
       where cm.character_id = cid
      union all
      select e.key, (e.value #>> '{}')::numeric
        from public.inventory i
        cross join lateral jsonb_each(case when jsonb_typeof(i.curse -> 'fx') = 'object' then i.curse -> 'fx' else '{}'::jsonb end) e
       where i.character_id = cid and i.curse is not null and i.equip_slot is not null and coalesce(i.durability, 1) > 0
    ) a where a.eff is not null and a.v is not null group by a.eff) b
$$;
revoke all on function public.perk_bonus_map(uuid) from public, anon, authenticated;

create or replace function public.perk_bonus_v0110(cid uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare v text; j jsonb;
begin
  if current_setting('tv.cs_on', true) = '1' then
    if current_setting('tv.pm_id', true) = cid::text then
      v := nullif(current_setting('tv.pm_val', true), '');
    end if;
    if v is null then
      j := public.perk_bonus_map(cid);
      perform set_config('tv.pm_id', cid::text, true);
      perform set_config('tv.pm_val', j::text, true);
    else
      j := v::jsonb;
    end if;
    return coalesce((j ->> eff)::numeric, 0) + public.train_bonus(cid, eff);
  end if;
  return public.perk_bonus_v0110_each(cid, eff);
end $$;
revoke all on function public.perk_bonus_v0110(uuid, text) from public, anon, authenticated;
revoke all on function public.perk_bonus_v0110_each(uuid, text) from public, anon, authenticated;

-- The one-pass sums are forgotten together with the rest of the stat sheet.
create or replace function public.stats_forget() returns void
language sql as $$
  select set_config('tv.cs_val', '', true), set_config('tv.ps_val', '', true), set_config('tv.pb_val', '', true),
         set_config('tv.pm_val', '', true);
$$;

-- Outside a replay nothing was remembered at all, so every stat sheet asked for on its own (the night watch,
-- health and mana after a click, each turn of a fight by hand) still looked every bonus up one by one. The fronts
-- of char_stats() and perk_set() now remember the bonuses for the length of that one working-out and forget them
-- at once after it. Measured on a level 12 hero: char_stats 4.5 -> 2.9 ms, perk_set 2.4 -> 1.5 ms, same answers.
do $$
declare f record; cols text;
begin
  for f in select * from (values ('char_stats', 'cs', 'authenticated, service_role'), ('perk_set', 'ps', 'service_role')) v(fn, k, who) loop
    select string_agg(format('%I %s', a.name, format_type(a.typ, null)), ', ' order by a.ord)
      into cols
      from pg_proc p,
           lateral unnest(p.proargnames, p.proallargtypes, p.proargmodes) with ordinality as a(name, typ, mode, ord)
     where p.oid = format('public.%s_calc(uuid)', f.fn)::regprocedure and a.mode = 't';
    execute format($f$
      create or replace function public.%1$s(cid uuid)
      returns table(%2$s)
      language plpgsql stable security definer set search_path = public as $body$
      declare v text; j jsonb;
      begin
        if current_setting('tv.cs_on', true) = '1' then
          if current_setting('tv.%3$s_id', true) = cid::text then
            v := current_setting('tv.%3$s_val', true);
          end if;
          if v is not null and v <> '' then
            return query select x.* from jsonb_to_record(v::jsonb) as x(%2$s);
            return;
          end if;
          select to_jsonb(s) into j from public.%1$s_calc(cid) s;
          perform set_config('tv.%3$s_id', cid::text, true);
          perform set_config('tv.%3$s_val', j::text, true);
          return query select x.* from jsonb_to_record(j) as x(%2$s);
          return;
        end if;
        -- v0.31.1: nothing is remembered between calls here, but within this one working-out the bonuses are
        -- (one pass over perks, masteries and curses instead of a lookup per bonus). Nothing can change
        -- in the middle of it, so the answer is the same.
        perform set_config('tv.cs_on', '1', true);
        perform public.stats_forget();
        return query select * from public.%1$s_calc(cid);
        perform set_config('tv.cs_on', '0', true);
        perform public.stats_forget();
      end $body$;
    $f$, f.fn, cols, f.k);
  end loop;
end $$;

-- Small lookups written since v0.22.19 as SQL + SECURITY DEFINER (trade_loaded, trade_cargo_units, guild_of,
-- wanted, escorted, city_here... and this migration's own) are planned from scratch on every call, like the ones
-- migration 0172 dealt with. "Who is here" asks trade_loaded() once per hero in the place: with a crowd that was
-- most of its cost. The same pass again: each body is kept word for word inside a plpgsql shell that keeps its plan.
create or replace function pg_temp.to_plpgsql(fn regprocedure, how text default 'scalar') returns boolean language plpgsql as $$
declare def text; src text; lang text; body text; ret text;
begin
  select p.prosrc, l.lanname, pg_get_function_result(p.oid) into src, lang, ret
    from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = fn;
  if lang is distinct from 'sql' or src is null or btrim(src) = '' then return false; end if;
  def := pg_get_functiondef(fn);
  body := rtrim(btrim(src, E' \n\t\r'), ';');
  body := case how
    when 'scalar' then E'\n#variable_conflict use_column\nbegin\n  return (select q.v from (\n' || body || E'\n  ) q(v) limit 1);\nend\n'
    when 'setof'  then E'\n#variable_conflict use_column\nbegin\n  return query\n' || body || E';\nend\n'
    when 'row'    then E'\n#variable_conflict use_column\ndeclare r ' || ret || E';\nbegin\n  select q.* into r from (\n' || body
                       || E'\n  ) q limit 1;\n  if not found then return null; end if;\n  return r;\nend\n'
    when 'void'   then E'\n#variable_conflict use_column\nbegin\n' || body || E';\nend\n'
  end;
  if position(src in def) = 0 then return false; end if;
  def := replace(def, src, body);
  def := regexp_replace(def, '\mLANGUAGE sql\M', 'LANGUAGE plpgsql');
  begin
    execute def;
  exception when others then
    raise notice 'to_plpgsql: % left as it is (%)', fn, sqlerrm;
    return false;
  end;
  return true;
end $$;

do $$
declare f record; n int := 0;
begin
  for f in
    select p.oid::regprocedure as fn
      from pg_proc p join pg_language l on l.oid = p.prolang join pg_type t on t.oid = p.prorettype
     where p.pronamespace = 'public'::regnamespace and l.lanname = 'sql' and p.prokind = 'f'
       and (p.prosecdef or p.proconfig is not null)
       and p.provolatile in ('s', 'i') and not p.proretset and t.typtype in ('b', 'd', 'e')
       and p.prorettype <> 'void'::regtype
       and p.prosrc ~* '^\s*(select|with)\M' and rtrim(btrim(p.prosrc, E' \n\t\r'), ';') !~ ';'
     order by p.proname
  loop
    if pg_temp.to_plpgsql(f.fn, 'scalar') then n := n + 1; end if;
  end loop;
  raise notice 'to_plpgsql: % more functions now keep their plans', n;
end $$;

-- ===============================================================================================================
-- 5. One scheduled job a minute instead of five
-- ===============================================================================================================
-- Each job opened its own database session every minute. One job now runs them in turn (a failure in one does not
-- stop the others), sweeps old batch answers, keeps the settings list of play() current and, once an hour, clears
-- the scheduler's own log, which is never emptied otherwise.
create or replace function public.minute_tick() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  begin perform public.junk_settle(); exception when others then raise warning 'minute_tick junk_settle: %', sqlerrm; end;
  begin perform public.pvp_settle_all(); exception when others then raise warning 'minute_tick pvp_settle_all: %', sqlerrm; end;
  begin perform public.siege_tick(); exception when others then raise warning 'minute_tick siege_tick: %', sqlerrm; end;
  begin perform public.party_auto_tick(); exception when others then raise warning 'minute_tick party_auto_tick: %', sqlerrm; end;
  begin perform public.city_builds_settle(); exception when others then raise warning 'minute_tick city_builds_settle: %', sqlerrm; end;
  begin
    delete from public.play_done where at < now() - make_interval(mins => coalesce(public.net_tune('idem_minutes'), 15)::int + 5);
    delete from public.play_state where win < now() - interval '2 days';
    perform public.play_gucs_refresh();
  exception when others then raise warning 'minute_tick play sweep: %', sqlerrm; end;
  if extract(minute from now())::int = 0 and to_regclass('cron.job_run_details') is not null then
    begin
      execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days''';
    exception when others then raise warning 'minute_tick cron log: %', sqlerrm; end;
  end if;
end $$;
revoke all on function public.minute_tick() from public, anon, authenticated;

select public.play_gucs_refresh();

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job
     where jobname in ('tv-junk-settle', 'tv-pvp-settle', 'tv-siege-tick', 'tv-group-auto', 'tv-city-build', 'tv-minute');
    perform cron.schedule('tv-minute', '* * * * *', 'select public.minute_tick()');
  end if;
exception when others then
  raise notice 'pg_cron not usable (%); the minute jobs were left as they are', sqlerrm;
end $$;

-- ===============================================================================================================
-- 6. Ukrainian: the patch notes and the new error texts
-- ===============================================================================================================
with t(k, uk, src) as (values
  ('e_play_auth', 'Спершу увійдіть', 'Sign in first'),
  ('e_play_size', 'Забагато дій в одному запиті', 'Too many calls in one request'),
  ('e_play_key', 'Хибний ключ запиту', 'Bad request key'),
  ('e_play_rate', 'Забагато запитів. Зачекайте хвильку.', 'Too many requests. Wait a moment.'),
  ('e_play_busy', 'Ваш попередній запит ще виконується. Спробуйте ще раз.', 'Another request of yours is still running. Try again.'),
  ('e_play_key_reuse', 'Цей ключ запиту вже використано для іншого', 'This request key was used for something else'),
  ('e_play_stale', 'Цей запит застарів. Надішліть його ще раз.', 'This request is too old. Send it again.'),
  ('e_play_order', 'Цей запит надійшов не по черзі', 'This request arrived out of order'),
  ('e_play_args', 'Немає такої дії', 'No such call'),
  ('e_play_bad', 'Хибний запит', 'Bad request'),
  ('e_play_direct', 'Цю дію не можна надсилати разом з іншими', 'This call cannot be part of a batch')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.31.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('A lighter, quicker game', 'Легша і швидша гра', 'A lighter, quicker game'),
  ('The game talks to the server far less. Spending a point, equipping or buying used to take about six requests and now takes one; an open game that just stands there asks 4 times a minute instead of 46; an Auto-Battle fight costs about 2 requests instead of 15. The game reacts quicker on a slow connection and the server can carry many more players.', 'Гра набагато рідше звертається до сервера. Витратити очко, вдягнути річ чи щось купити раніше коштувало близько шести запитів, а тепер один; відкрита гра, що просто стоїть, питає сервер 4 рази на хвилину замість 46; бій автобою коштує близько 2 запитів замість 15. Гра швидше відгукується на повільному зв’язку, а сервер витримує значно більше гравців.', 'The game talks to the server far less. Spending a point, equipping or buying used to take about six requests and now takes one; an open game that just stands there asks 4 times a minute instead of 46; an Auto-Battle fight costs about 2 requests instead of 15. The game reacts quicker on a slow connection and the server can carry many more players.'),
  ('News arrives at once: a party invitation, a duel challenge, a trade request, a letter or a friend request reaches you the moment it happens instead of at the next check.', 'Новини приходять одразу: запрошення до загону, виклик на дуель, запит на обмін, лист чи запит у друзі з’являються тієї ж миті, а не під час наступної перевірки.', 'News arrives at once: a party invitation, a duel challenge, a trade request, a letter or a friend request reaches you the moment it happens instead of at the next check.'),
  ('A lost connection can no longer double an action. If the answer to a purchase, a craft or a learned node gets lost on the way, the game asks again by itself and the server answers from its record instead of doing it twice.', 'Втрачений зв’язок більше не може подвоїти дію. Якщо відповідь на купівлю, виготовлення чи вивчений вузол загубилася дорогою, гра сама питає ще раз, а сервер відповідає зі свого запису й не виконує дію вдруге.', 'A lost connection can no longer double an action. If the answer to a purchase, a craft or a learned node gets lost on the way, the game asks again by itself and the server answers from its record instead of doing it twice.'),
  ('Fairer dice: every roll (hits, crits, loot, rewards) now comes from a secure generator that nobody can predict, and the weather can no longer be worked out ahead of time.', 'Чесніші кубики: кожен кидок (влучання, крити, здобич, нагороди) тепер дає захищений генератор, який ніхто не може передбачити, а погоду більше не можна вирахувати наперед.', 'Fairer dice: every roll (hits, crits, loot, rewards) now comes from a secure generator that nobody can predict, and the weather can no longer be worked out ahead of time.'),
  ('Behind the scenes: the hero''s sheet is worked out faster on the server, five once-a-minute jobs became one, and fights, duels, trades, auctions, guilds and sieges are still sent at once, each on its own.', 'За лаштунками: аркуш героя рахується на сервері швидше, п’ять щохвилинних завдань стали одним, а бої, дуелі, обміни, аукціони, гільдії та облоги, як і раніше, надсилаються одразу, кожна дія окремо.', 'Behind the scenes: the hero''s sheet is worked out faster on the server, five once-a-minute jobs became one, and fights, duels, trades, auctions, guilds and sieges are still sent at once, each on its own.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
