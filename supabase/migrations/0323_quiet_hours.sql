-- v0.42.0: the server rests when nobody plays, and it keeps less.
--
-- 1. Test heroes ("Live on the server" in the Test lab) move with the heartbeats of the players. Up to now a job opened a connection of its own every three
--    minutes, day and night, planned everything anew and moved every living hero, also when nobody played. Now a player's pulse() moves at most one of them,
--    over the connection that is open anyway: first whoever this player has asked for something (three seconds later, so that it looks like thinking), then
--    whoever stands beside the player (every 25 to 65 seconds), then the others (every 10 to 20 minutes). Nobody online = no pulse = no turn.
--    Measured, processor seconds an hour on the test machine: 5 heroes 11.1 always -> 0 with nobody online, 0.9 with players far away, 1.7 to 3.3 beside a player.
--    An invitation used to wait 98 seconds on average, now about 10.
-- 2. Less is stored: one index instead of two for the journal and for the days heroes played, 30 fights in the journal instead of 50 (the game shows 30), no
--    reports of fights older than three days, no second copy of the English text of every translation. A world with 1,091 heroes: 163 MB before,
--    159 at once, 138 after the three lines below when all its fights were more than three days old (156 when all of them were newer).
--    Sieges, wars and the damage done to a fallen world boss go 90 days after they are over.
-- 3. The minute writes one note for all its parts instead of one for each, looks at the weather only when it changes, and works out lands every 30 minutes
--    (every five minutes as before while somebody of a guild that builds there is online).
--
-- Taking back the first point: the functions of 0321 for get_my_state(), lab_live_one(), pulse(), play_look() and party_start_fight_v0215(), and
--   select cron.schedule('tv-lab-life', '*/3 * * * *', 'call public.lab_live_run()');
-- Room that is freed is used again by new rows at once. To give it back to the disk, by hand at a quiet hour, each line on its own (each locks its table for
-- one or two seconds):
--   update public.translations set source = null where source = key;     the second copies that are there already: 63,000 rows. Not in this file, because every
--   vacuum (full, analyze) public.translations;                           trial of a release would leave 20 MB of old rows behind, and the game would wait a second longer
--   vacuum (full, analyze) public.battles;                                a day later, when the hourly sweep has emptied the old reports
--
-- It runs in one transaction and may be run again. What locks a table comes last.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. Test heroes move with the heartbeats of the players
-- ------------------------------------------------------------------------------------------------

-- Nobody reads the answer of sync() when the server moves a test hero. The setting names the account it is meant for, so it never empties a player's own state.
-- (Settings called 'tv.…' are wiped by play_tidy() between two calls, those called 'lab.…' are not.)
select pg_temp.patch('public.get_my_state()', $a$declare r json;
begin
$a$, $b$declare r json; quiet text := current_setting('lab.no_state', true);
begin
  if quiet <> '' and quiet = auth.uid()::text then return null; end if;   /* v0420: a test hero moved by the server */
$b$);

-- Which test heroes owe this player an answer, and since when: invited, asked, challenged, in a trade or a duel with them. Read from the player's side by index.
create or replace function public.lab_asked(p_me uuid)
 returns table(bot uuid, at timestamptz)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
#variable_conflict use_column
begin
  return query select x.bot, max(x.at) from (
    select i.character_id as bot, i.created_at as at from public.party_members m join public.party_invites i on i.party_id = m.party_id where m.character_id = p_me
    union all select q.to_id, q.created_at from public.friend_requests q where q.from_id = p_me
    union all select g.character_id, g.created_at from public.guild_members m join public.guild_invites g on g.guild_id = m.guild_id where m.character_id = p_me
    union all select t.b, greatest(t.updated_at, t.a_moved + interval '6 seconds') from public.trades t   -- (an offer is accepted 8 seconds after its last change at the earliest)
      where t.status = 'open' and t.a = p_me and (not t.b_joined or (t.a_ok and not t.b_ok))
    union all select p.target, p.created_at from public.pvp_fights p where p.challenger = p_me and p.status = 'pending'
    union all select u.who, p.turn_ends_at - make_interval(secs => public.ct('turn_max')) from public.pvp_fights p cross join lateral unnest(p.side_a || p.side_b) u(who)
      where p.status = 'active' and p.live and p_me = any (p.side_a || p.side_b) and u.who <> p_me and p.state -> 'f' -> (p.state ->> 'actor')::int ->> 'id' = u.who::text
  ) x join public.lab_bots b on b.character_id = x.bot and b.live is not null group by x.bot;   -- as plpgsql: its plan is kept
end $function$;

-- Between two turns of a living hero the clock of its own fight stands still, so there is never a backlog to play out. Two turns of three are its own blow, one
-- is left to instinct (skills, bandages, guard: ten times the price of a blow). An Auto-Battle that was left alone goes on from now.
create or replace function public.lab_rest(p_hero uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  update public.battles set turn_at = now() - case when public.rnd() < 0.34 then make_interval(secs => public.ct('turn_max') + 1) else interval '5 seconds' end
   where character_id = p_hero and status = 'active' and mode = 'manual' and group_id is null and turn_at < now() - interval '20 seconds';
  update public.characters set action_started_at = now() - (action_ends_at - action_started_at), action_ends_at = now()
   where id = p_hero and action = 'hunt' and action_ends_at < now() - interval '90 seconds';
end $function$;

-- One turn of one living hero.
create or replace function public.lab_live_one(b lab_bots)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare mode jsonb := coalesce(b.live, '{}'::jsonb); c public.characters; bt public.battles; z public.zones; lead public.characters;
  did text[] := '{}'; e text; res jsonb; st text; roll numeric; chance numeric; said text;
  mon_id text; mon_name text; nx_id text; nx_name text; kills int; hurt boolean := false;
  hunt boolean := coalesce((mode ->> 'hunt')::boolean, false);
  wander boolean := coalesce((mode ->> 'wander')::boolean, false);
  ans boolean := coalesce((mode ->> 'answer')::boolean, false);
  duels boolean := coalesce((mode ->> 'duels')::boolean, false);
  auto boolean := coalesce((mode ->> 'auto')::boolean, true);      -- false: fights by hand only (a fight in Auto-Battle costs ten times as much per minute)
  seen interval := least(now() - b.live_at, interval '15 minutes'); b0 bigint; t0 int;
begin
  perform set_config('lab.no_state', b.user_id::text, true);
  -- in a fight of its own whose turn is not over there is nothing to settle; else the hero's own heartbeat: roads end, fights are counted, finished work is collected
  --  (a hero that just stands there settles every fourth time: the night watch and the like)
  select * into bt from public.battles where character_id = b.character_id and status = 'active' order by id desc limit 1;
  b0 := bt.id; t0 := bt.turn;
  select * into c from public.characters where id = b.character_id;
  if auto or bt.group_id is not null or (bt.id is not null and bt.turn_at + make_interval(secs => public.ct('turn_max')) <= now())
     or (bt.id is null and (c.action is not null or c.auto_monster is not null or public.rnd() < 0.25)) then
    e := public.lab_try(b.user_id, 'sync', '{}'::jsonb);
    select * into c from public.characters where id = b.character_id;
  end if;
  if c.id is null then return null; end if;
  if c.seen_at is null or c.seen_at < now() - interval '1 minute' then update public.characters set seen_at = now() where id = c.id; end if;
  if c.banned_until is not null and c.banned_until > now() then return 'banned'; end if;

  if (ans or duels) and (exists (select 1 from public.party_invites i where i.character_id = c.id) or exists (select 1 from public.friend_requests q where q.to_id = c.id)
      or exists (select 1 from public.guild_invites g where g.character_id = c.id) or exists (select 1 from public.trades t where t.status = 'open' and c.id in (t.a, t.b))
      or (duels and exists (select 1 from public.pvp_fights p where p.status in ('pending', 'active') and (p.target = c.id or p.challenger = c.id)))) then
    res := public.lab_step_core(array[c.id], jsonb_build_object('answer', ans, 'duels', duels, 'duel', duels));
    if jsonb_array_length(res) > 0 then
      did := did || array(select jsonb_array_elements_text(res -> 0 -> 'did'));
      select * into c from public.characters where id = c.id;
    end if;
  end if;
  -- in a party led by a player: stay ready beside the leader instead of hunting alone
  select l.* into lead from public.party_members m join public.parties p on p.id = m.party_id join public.characters l on l.id = p.leader_id
   where m.character_id = c.id and l.id <> c.id and not exists (select 1 from public.lab_bots y where y.character_id = l.id);

  select * into bt from public.battles where character_id = c.id and status = 'active' order by id desc limit 1;
  if bt.group_id is not null then
    did := did || ('fighting beside the party: ' || bt.monster_name);   -- the group's own round plays it on instinct, nobody waits
  elsif bt.id is not null then
    if bt.id is distinct from b0 or bt.turn is not distinct from t0 then e := public.lab_try(b.user_id, 'fight_action', jsonb_build_object('p_action', 'attack')); end if;   -- else instinct has just had this turn, in the sync above
    select status into st from public.battles where id = bt.id;
    did := did || (case coalesce(st, 'over') when 'active' then 'fighting ' when 'won' then 'won against ' when 'lost' then 'lost to '
                     when 'fled' then 'left the fight with ' else 'fought ' end || bt.monster_name);
  elsif c.action is not null or c.auto_monster is not null then
    did := did || (case when c.action = 'travel' then 'on the way to ' || coalesce((select name from public.zones where id = c.action_zone), 'a place')
                     when c.auto_monster is not null then 'Auto-Battle: ' || coalesce((select name from public.monsters where id = c.auto_monster), c.auto_monster) else c.action end);
    if c.auto_monster is not null and (not auto or lead.id is not null or (wander and public.rnd() < 0.04)) then
      e := public.lab_try(b.user_id, 'stop_auto', '{}'::jsonb);
      if e is null then did := did || 'stopped Auto-Battle'::text; end if;
    end if;
  elsif lead.id is not null then
    if lead.seen_at < now() - interval '10 minutes' then
      e := public.lab_try(b.user_id, 'party_leave', '{}'::jsonb); did := did || coalesce('party: ' || e, 'left the party');
    elsif lead.location <> c.location and exists (select 1 from public.zone_paths p join public.zones zz on zz.id = lead.location
            where c.location in (p.a, p.b) and lead.location in (p.a, p.b) and p.a <> p.b and zz.min_level <= c.level) then
      e := public.lab_try(b.user_id, 'travel', jsonb_build_object('p_zone', lead.location)); did := did || coalesce('road: ' || e, 'follows ' || lead.name);
    else did := did || ('ready beside ' || lead.name); end if;
  else
    select * into z from public.zones where id = c.location;
    roll := public.rnd();
    hurt := public.current_hp(c.id) * 3 < (select max_hp from public.char_stats(c.id));
    if hunt and not hurt and (auto or public.rnd() < 0.6) then   -- now and then it just stands there, free for a duel or a party
      select m.id, m.name into mon_id, mon_name from public.monsters m
       where m.zone_id = c.location and m.kind = 'normal' and m.level <= c.level + 1 and cardinality(m.tricks) = 0
       order by (m.level >= c.level - 3) desc, public.rnd() limit 1;
    end if;
    if wander and (roll < (case when coalesce(z.city, false) then 0.30 else 0.12 end) or (mon_id is null and roll < 0.55)) then
      -- towards the players: a neighbouring place where one is, as long as fewer than two living heroes stand there already
      select zz.id, zz.name into nx_id, nx_name
        from public.zone_paths p join public.zones zz on zz.id = case when p.a = c.location then p.b else p.a end
       where c.location in (p.a, p.b) and zz.dungeon is null and zz.min_level <= c.level
       order by (exists (select 1 from public.characters o where o.location = zz.id and o.seen_at > now() - interval '3 minutes' and not exists (select 1 from public.lab_bots y where y.character_id = o.id))
                 and (select count(*) from public.lab_bots y join public.characters o on o.id = y.character_id where y.live is not null and (o.location = zz.id or o.action_zone = zz.id)) < 2) desc, public.rnd() limit 1;
      if nx_id is not null then
        e := public.lab_try(b.user_id, 'travel', jsonb_build_object('p_zone', nx_id));
        did := did || coalesce('road: ' || e, 'set out for ' || nx_name);
      end if;
    elsif mon_id is not null then
      select r.kills into kills from public.monster_records r where r.character_id = c.id and r.monster_id = mon_id;
      if auto and coalesce(kills, 0) >= public.auto_unlock_kills(mon_id) then
        e := public.lab_try(b.user_id, 'start_auto', jsonb_build_object('p_monster', mon_id));
        did := did || coalesce('Auto-Battle: ' || e, 'started Auto-Battle on ' || mon_name);
      else
        e := public.lab_try(b.user_id, 'start_fight', jsonb_build_object('p_monster', mon_id));
        did := did || coalesce('hunt: ' || e, 'attacked ' || mon_name);
      end if;
    else
      did := did || (case when hurt then 'resting' else 'looking around' end)::text;
    end if;
  end if;

  -- as talkative as before, however often the turns come (the chances were meant for one turn in 195 seconds)
  chance := case mode ->> 'chat' when 'often' then 0.20 when 'some' then 0.08 when 'rare' then 0.03 else 0 end;
  if chance > 0 and public.rnd() < 1 - power(1 - chance, coalesce(extract(epoch from seen), 195) / 195) then
    select * into c from public.characters where id = c.id;
    said := public.lab_say(b, c, false);
    if said is not null then did := did || said; end if;
  end if;
  perform set_config('lab.no_state', '', true);
  return nullif(array_to_string(did, '; '), '');
exception when others then
  perform set_config('lab.no_state', '', true);
  raise;
end $function$;

-- The heartbeat. Called by pulse(), which every open game asks for every 10 to 30 seconds and with every action. At most one turn a call and one at a time on the
-- whole server. A request that only asks (play_look() marks it) takes a turn that is due; one that a player waits for takes only a turn that nobody has taken for
-- another 40 seconds.
create or replace function public.lab_beat(p_me uuid, p_zone text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare sw public.lab_switch; b public.lab_bots; r record; did text; nxt timestamptz; h public.characters;
  late interval := case when current_setting('lab.look', true) = '1' then interval '0' else interval '40 seconds' end;
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true); lt text := current_setting('lock_timeout');
begin
  if not exists (select 1 from public.lab_bots x where x.live is not null) then return; end if;
  select * into sw from public.lab_switch;
  if not coalesce(sw.enabled, false) or not pg_try_advisory_xact_lock(4321, 22) then return; end if;
  -- who is next: asked by this player and has had 3 seconds to think; standing here, last moved 25-65 s ago; arriving; elsewhere, once in 10-20 minutes
  select x.character_id, q.at is not null as asked, (o.location = p_zone and coalesce(o.action, '') <> 'travel') as near into r
    from public.lab_bots x join public.characters o on o.id = x.character_id left join public.lab_asked(p_me) q on q.bot = x.character_id
   where x.live is not null and x.character_id <> p_me
     and ((q.at <= now() - interval '3 seconds' - late / 8 and coalesce(x.live_at, '-infinity') < q.at + interval '3 seconds')
          or coalesce(x.live_next, '-infinity') <= now() - late
          or (o.location = p_zone and coalesce(o.action, '') <> 'travel' and x.live_at < now() - interval '65 seconds' - late))
   order by (q.at <= now() - interval '3 seconds' and coalesce(x.live_at, '-infinity') < q.at + interval '3 seconds') desc nulls last,
            (o.location = p_zone and coalesce(o.action, '') <> 'travel') desc, x.live_at nulls first limit 1;
  if sw.live_ran_at is null or sw.live_ran_at < now() - interval '3 minutes' then
    -- as long as somebody plays they all count as online (the list of names, friends, who is here)
    update public.characters set seen_at = now() where id in (select o.id from public.characters o where o.id in (select x.character_id from public.lab_bots x where x.live is not null) for no key update skip locked);
    update public.lab_switch set live_ran_at = now(), live_note = 'they live with the players'' heartbeats' where true;
  end if;
  if r.character_id is null then return; end if;
  select * into b from public.lab_bots where character_id = r.character_id for update skip locked;
  if b.character_id is null then return; end if;
  begin
    perform set_config('lock_timeout', '200ms', true), set_config('lab.quiet', '1', true);
    perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);   -- nothing of the player's own token goes with the test hero
    perform public.lab_rest(b.character_id);
    b.live := b.live || jsonb_build_object('auto', false, 'hunt', (b.live ->> 'hunt')::boolean and r.near);   -- fights only where somebody can see them
    did := public.lab_live_one(b);
  exception when others then did := 'error: ' || sqlerrm;
  end;
  perform set_config('lab.quiet', '', true), set_config('lock_timeout', lt, true);
  perform public.lab_unwear(sub, cl);
  select * into h from public.characters where id = b.character_id;
  nxt := clock_timestamp() + case when h.action = 'travel' then greatest(interval '20 seconds', h.action_ends_at - clock_timestamp() + make_interval(secs => 5 + floor(public.rnd() * 20)))
                                  when h.location = p_zone then make_interval(secs => 25 + floor(public.rnd() * 40)) else make_interval(secs => 600 + floor(public.rnd() * 600)) end;
  -- live_at is when this turn began, not when it was over: what came up during it (its own first blow in a duel it has just accepted) is newer, so it is asked again
  update public.lab_bots set live_next = nxt, live_at = now(), live_did = left(coalesce(did, live_did), 300) where character_id = b.character_id;
exception when others then
  null;   -- a test hero never spoils a player's heartbeat
end $function$;
revoke all on function public.lab_asked(uuid), public.lab_rest(uuid), public.lab_beat(uuid, text) from public, anon, authenticated;

-- Before the stamps are read, so that an answer shows in this very heartbeat.
select pg_temp.patch('public.pulse()', $a$  perform public.trade_expire();
$a$, $b$  perform public.trade_expire();
  perform public.lab_beat(c.id, c.location);   /* v0420: a living test hero may move */
$b$);
select pg_temp.patch('public.play_look(integer)', $a$  perform set_config('lock_timeout', '1s', true);
$a$, $b$  perform set_config('lock_timeout', '1s', true);
  perform set_config('lab.look', '1', true);   /* v0420: nobody waits for this request, a test hero may move right away */
$b$);
-- A round of a fight in a group ends as soon as the players in it have acted; test heroes in it play on instinct.
select pg_temp.patch('public.party_start_fight_v0215(text)', $a$  return public.party_fight_json(g.id, c.id);$a$, $b$  update public.battles set h_state = coalesce(h_state, '{}'::jsonb) || '{"away": 2}'::jsonb   /* v0420: nobody waits for a test hero */
   where group_id = g.id and character_id in (select x.character_id from public.lab_bots x where x.live is not null);
  return public.party_fight_json(g.id, c.id);$b$);

-- The job goes (where there is one).
do $do$ begin
  if to_regclass('cron.job') is not null then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-lab-life';
  end if;
end $do$;

-- ------------------------------------------------------------------------------------------------
-- 2. What is kept
-- ------------------------------------------------------------------------------------------------

-- The journal keeps the last 30 fights and finds (the game shows 30 lines) and the last 50 of everything else. It is tidied by about every eighth line, not by
-- each one: `n % 8` would keep step with an action that always writes two lines, and then one of the two kinds would never be tidied.
create or replace function public.write_log(cid uuid, k text, b text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
#variable_conflict use_column
declare f boolean := k in ('win', 'loss', 'loot'); n bigint;
begin
  insert into public.adventure_log (character_id, kind, body) values (cid, k, b) returning id into n;
  if ((n # (n >> 3)) & 7) <> 0 then return; end if;
  delete from public.adventure_log where character_id = cid and (kind in ('win', 'loss', 'loot')) = f
     and id < (select id from public.adventure_log where character_id = cid and (kind in ('win', 'loss', 'loot')) = f
                order by id desc offset case when f then 29 else 49 end limit 1);
end $function$;

-- Three days after a fight its report and the snapshots of both sides go (7 kB -> 0.5 kB); its line in the history stays as long as before, 14 days.
-- Sieges, wars and the damage done to earlier world bosses are read for a few days at most; taken-out translations by devices that were away meanwhile.
select pg_temp.patch('public.retention_sweep(integer)', $a$    -- letters thrown away by the reader; a parcel only when it was collected
$a$, $b$    ['fight_reports', $q$update public.battles set log = '[]', hero = '{}', m_state = '{}', h_state = '{}', skill_cds = '{}' where id in (select id from public.battles
        where status <> 'active' and ended_at < now() - interval '3 days' and (pg_column_size(log) > 8 or pg_column_size(hero) > 8) limit $1)$q$],   /* v0420 */
    ['sieges', $q$delete from public.sieges where id in (select id from public.sieges where status <> 'pending' and coalesce(resolved_at, ends_at) < now() - interval '90 days' limit $1)$q$],
    ['wars', $q$delete from public.guild_wars where id in (select id from public.guild_wars where status = 'ended' and ended_at < now() - interval '90 days' limit $1)$q$],
    ['boss_damage', $q$delete from public.boss_damage where (generation, character_id) in (select d.generation, d.character_id from public.boss_damage d
        where d.generation < (select min(w.generation) from public.world_boss w) and d.last_at < now() - interval '90 days' limit $1)$q$],
    ['words_gone', $q$delete from public.translations_gone where (lang, section, key) in (select g.lang, g.section, g.key from public.translations_gone g where g.at < now() - interval '180 days' limit $1)$q$],
    -- letters thrown away by the reader; a parcel only when it was collected
$b$);

-- The English original of a text is its key ('ui' and 'content'); it is stored a second time only where it differs ('code'). null = made from the key itself.
create or replace function public.translations_touch()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  -- A row from before says it twice until somebody tidies up (head of this file). A new one that meets it does the same, so that whoever compares the two finds them equal:
  -- the same words again are nothing new, and a migration leaves an admin's own wording alone.
  if new.source = new.key and (tg_op = 'UPDATE' or not exists (select 1 from public.translations t where t.lang = new.lang and t.section = new.section and t.key = new.key and t.source = t.key)) then
    new.source := null;
  end if;
  if tg_op = 'INSERT' or (new.text, coalesce(new.source, new.key)) is distinct from (old.text, coalesce(old.source, old.key)) then new.updated_at := clock_timestamp(); end if;
  return new;
end $function$;
select pg_temp.patch('public.admin_tr_rows(text)', $a$'src', source,$a$, $b$'src', coalesce(source, key),$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. The minute
-- ------------------------------------------------------------------------------------------------

-- Lands: every 30 minutes. One long tick pays what many short ones pay, and whoever acts on a land or stands in it brings it up to date first. Only the lists of
-- a guild's own buildings show the numbers of lands far away: as long as somebody of a guild that builds there is online, every five minutes as before.
select pg_temp.patch('public.lands_tick()', $a$or e.updated_at < now() - interval '5 minutes' order by$a$, $b$or e.updated_at < now() - interval '30 minutes'
               or (e.updated_at < now() - interval '5 minutes' and exists (select 1 from public.settlements s join public.guild_members m on m.guild_id = s.guild_id
                     join public.characters c on c.id = m.character_id where s.region = x.region and c.seen_at > now() - interval '10 minutes'))   /* v0420 */
            order by$b$);

-- Weather: a row says how long it holds (to the end of its three hours, or to midnight when another season begins then). The lands change at 73 different minutes
-- of the three hours; in the other minutes this is one look at a small table.
create or replace function public.weather_holds(p_region text, t timestamptz)
 returns timestamptz
 language plpgsql
 stable
 set search_path to 'public'
as $function$
declare e timestamptz := public.weather_until(p_region, t);
begin
  if public.season_at(e) = public.season_at(t) then return e; end if;
  return ((t at time zone public.clime_tz())::date + 1)::timestamp at time zone public.clime_tz();
end $function$;
revoke all on function public.weather_holds(text, timestamptz) from public, anon, authenticated;
create or replace function public.weather_fill()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s text; n int;
begin
  if not public.clime_on() then return 0; end if;
  if exists (select 1 from public.weather_now) and not exists (select 1 from public.weather_now w where w.until <= now()) then return 0; end if;
  s := public.season_at(now());
  insert into public.weather_now as w (region, block, season, kind, until)
  select r.id, public.weather_block(r.wcell, now()), s, public.weather_at(r.id, now()), public.weather_holds(r.id, now())
    from public.regions r
   where r.open and not r.water and not exists (select 1 from public.weather_now x where x.region = r.id and x.until > now())
  on conflict (region) do update set block = excluded.block, season = excluded.season, kind = excluded.kind, until = excluded.until;
  get diagnostics n = row_count;
  delete from public.weather_now w where w.until <= now();   -- a land that was closed meanwhile
  return n;
end $function$;

-- Notes: the parts that went well are written down together, before the groups; a part that failed at once, as before. When a minute has not come to its end for
-- three minutes, every part is noted by itself again, so that one can see behind which part it stops.
create or replace function public.tick_notes(p jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  insert into public.tick_log as l (part, ran_at, ms, ok_at)
  select x.part, x.at, least(2000000000, x.ms)::int, x.at from jsonb_to_recordset(p) x(part text, at timestamptz, ms numeric)
  on conflict (part) do update set ran_at = excluded.ran_at, ms = excluded.ms, ok_at = excluded.ok_at, fails = 0;
end $function$;
revoke all on function public.tick_notes(jsonb) from public, anon, authenticated;
select pg_temp.patch('public.minute_run()', $a$declare t0 timestamptz := clock_timestamp();$a$, $b$declare notes jsonb := '[]'; alone boolean := not exists (select 1 from public.tick_log where part = 'minute' and ran_at > now() - interval '3 minutes');   /* v0420 */
  t0 timestamptz := clock_timestamp();$b$);
select pg_temp.patch('public.minute_run()', $a$      perform public.tick_note('siege', t, bad);
$a$, $b$      e := bad;
$b$);
select pg_temp.patch('public.minute_run()', $a$      perform public.tick_part(p[1], p[2]);
    end if;
$a$, $b$      t := clock_timestamp(); e := public.tick_try(p[2]);
    end if;
    if e is null and not alone then
      notes := notes || jsonb_build_object('part', p[1], 'at', clock_timestamp(), 'ms', round(extract(epoch from clock_timestamp() - t) * 1000));
    else perform public.tick_note(p[1], t, e); end if;
$b$);
select pg_temp.patch('public.minute_run()', $a$  if not exists (select 1 from public.tick_log where part = 'retention'$a$, $b$  perform public.tick_notes(notes);
  commit;
  if not exists (select 1 from public.tick_log where part = 'retention'$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. Once: what is there already
-- ------------------------------------------------------------------------------------------------
-- From here on tables are locked until the end of the release, for well under a second. All at once or none: whoever plays holds one of them and asks for the next,
-- so a release that has some and waits for another would stand in the way of a player who stands in its way. The heroes come first, as in every request that
-- changes something (they can still be read). Between two tries nobody waits. (Skills, pages and sigils are for 0325, which comes in the same release.)
do $do$
declare had text := current_setting('lock_timeout');
begin
  for i in 1 .. 60 loop
    begin
      perform set_config('lock_timeout', '400ms', true);
      lock table public.characters, public.character_skills, public.hero_pages, public.hero_sigils in share row exclusive mode;
      lock table public.lab_bots, public.lab_switch, public.weather_now, public.adventure_log, public.hero_days in access exclusive mode;
      perform set_config('lock_timeout', had, true);
      return;
    exception when lock_not_available or deadlock_detected then perform pg_sleep(0.3);
    end;
  end loop;
  raise exception 'The tables of the heroes and their journal were busy for half a minute. Nothing has changed: try again.';
end $do$;

delete from public.adventure_log l using (select character_id, id, row_number() over (partition by character_id order by id desc) rn from public.adventure_log where kind in ('win', 'loss', 'loot')) x
 where l.character_id = x.character_id and l.id = x.id and x.rn > 30;

alter table public.weather_now add column if not exists until timestamptz not null default '-infinity';
-- The index only the job of the test heroes needed: at most 300 rows, and every turn had to write it. Room on the page for a turn's change.
drop index if exists public.lab_bots_live;
alter table public.lab_bots set (fillfactor = 70);
alter table public.lab_switch set (fillfactor = 50);
-- Every line of the journal and every day a hero played stood in two indexes. (character_id, id) and (character_id, day) do the work of both; nothing looks a line
-- up by its number alone, and the two questions "how many on this day" are asked once a day.
do $do$ begin
  if to_regclass('public.adventure_log_character') is not null then
    alter table public.adventure_log drop constraint adventure_log_pkey, add constraint adventure_log_pkey primary key (character_id, id);
    drop index public.adventure_log_character;
  end if;
  if to_regclass('public.hero_days_hero') is not null then
    alter table public.hero_days drop constraint hero_days_pkey, add constraint hero_days_pkey primary key (character_id, day);
    drop index public.hero_days_hero;
  end if;
end $do$;

-- ---- Ukrainian (written by scripts/l10n0323/gen.mjs) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;

-- Interface, patch notes and journal lines (2)
with t(k, uk, src) as (values
  ('The report of this fight is no longer kept.', 'Звіту про цей бій уже немає.', 'The report of this fight is no longer kept.'),
  ('You can close the game at any time. When you come back, a window tells you what happened meanwhile. The Journal keeps the last 30 fights and finds, and the last 50 news of every other kind.', 'Гру можна закрити будь-коли. Коли повернешся, вікно розповість, що сталося за цей час. Журнал зберігає останні 30 боїв і знахідок та останні 50 усіх інших новин.', 'You can close the game at any time. When you come back, a window tells you what happened meanwhile. The Journal keeps the last 30 fights and finds, and the last 50 news of every other kind.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
