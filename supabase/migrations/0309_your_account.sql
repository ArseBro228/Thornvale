-- v0.40.2: your account and data. A player can delete the account, take the data along and change the e-mail address.
--   1. delete_my_account(name): what others have a share in is settled first (hero_leaves), then hero and account go.
--   2. farewell_run(), once a minute: takes the name of a hero who left off things in the bags and stores of others.
--   3. A ban stays with the e-mail address until it ends (banned_mails holds a keyed hash and the end, nothing else).
--   4. export_my_data(): everything stored about the player as one JSON, three times a day.
-- What happens to each table that names a hero: docs/DEVELOPMENT.md, "Your account and data"; tests/db/your_account.test.mjs
-- fails when a new column names a hero and nobody has decided. Runs in one transaction and may be run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- Tables (for the functions below only)
-- ------------------------------------------------------------------------------------------------

-- Heroes who left and whose name still stands on things of others. A row lives a minute or two.
create table if not exists public.farewells (
  hero uuid primary key,
  user_id uuid not null,
  name text not null,
  at timestamptz not null default now()
);
-- A ban that outlives its account: the address as a keyed hash, and when the ban ends.
create table if not exists public.banned_mails (
  mark text primary key,
  until timestamptz not null
);
create table if not exists public.data_exports (
  user_id uuid not null references auth.users(id) on delete cascade,
  at timestamptz not null default now()
);
create index if not exists data_exports_user on public.data_exports (user_id, at);
alter table public.farewells enable row level security;
alter table public.banned_mails enable row level security;
alter table public.data_exports enable row level security;
revoke all on public.farewells, public.banned_mails, public.data_exports from public, anon, authenticated;

create index if not exists inventory_maker_id on public.inventory (maker_id) where maker_id is not null;

-- A report stays open for the moderators when the one who wrote it leaves.
alter table public.chat_reports alter column reporter drop not null;
alter table public.chat_reports drop constraint if exists chat_reports_reporter_fkey;
alter table public.chat_reports add constraint chat_reports_reporter_fkey foreign key (reporter) references public.characters(id) on delete set null;

-- ------------------------------------------------------------------------------------------------
-- 1. Leaving
-- ------------------------------------------------------------------------------------------------

-- What stands where the name of a hero stood.
create or replace function public.gone_name() returns text
 language sql immutable set search_path to 'public' as $f$ select 'a hero who left' $f$;

-- Takes the name out of the news the game wrote: in the chat of a guild, or in the world chat. Only in front of a deed, because
-- a guild or a land may begin with the same word as the name of the hero.
create or replace function public.name_out(p_name text, p_gone text, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare like_name text := replace(replace(replace(p_name, '\', '\\'), '%', '\%'), '_', '\_');
begin
  if p_guild is not null then
    update public.guild_chat set body = left(p_gone || substr(body, length(p_name) + 1), 280)
     where guild_id = p_guild and kind = 'system' and body like like_name || ' %'
       and substr(body, length(p_name) + 2) ~ '^(\(level|bought|brings|brought|broke the walls|built|burned|called off|carries|cleared|declared|founded|gave|has had|hired|improved|invited|is now an? |is raiding|joined|lays|left|marked|now leads|plundered|posted|proclaimed|raised|set the|swore|takes|took|tore|turned down the invite|was removed|went in)';
    return;
  end if;
  update public.chat_messages set body = left(p_gone || substr(body, length(p_name) + 1), 280)
   where kind = 'system' and body like like_name || ' %'
     and substr(body, length(p_name) + 2) ~ '^(has arrived|defeated|found|founded|reached|rides|is the first|is Wanted|landed|cleared) ';
  update public.chat_messages set body = left(replace(body, ' defeated ' || p_name || ' in a fight', ' defeated ' || p_gone || ' in a fight'), 280)
   where kind = 'system' and body like '% defeated ' || like_name || ' in a fight%';
end $$;
-- A parcel that a guild order brought (order_fill): whoever sent it has the gold for it.
create or replace function public.order_parcel(p_subject text, p_body text, p_gold bigint) returns boolean
language sql immutable as $$ select p_gold = 0 and p_body = '' and p_subject like 'Order: % × %' $$;

-- Settles what a hero has with others. Nobody else loses or gains an item or a coin: things of the hero go with the hero, things
-- of others go back to them. Refuses while a fight, a trade or the assault of a siege is running, because others wait in it.
-- Locks in the order of the game: ships, party and guild, lots, then the hero.
create or replace function public.hero_leaves(p_hero uuid) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare c public.characters; m public.guild_members; heir uuid; gone text := public.gone_name(); x record; pid bigint; port text; g public.guilds; ends timestamptz;
begin
  -- What ran out while nobody looked is finished first, so it holds nobody back.
  perform public.trade_expire();
  for x in select s.id from public.ships s where s.owner_id = p_hero or s.id = (select ship_id from public.ship_aboard where character_id = p_hero) order by s.id loop
    perform public.ship_settle(x.id);
  end loop;
  for x in select id from public.pvp_fights where status = 'active' and live and p_hero = any(side_a || side_b) and turn_ends_at <= now() loop
    perform public.pvp_settle(x.id);
  end loop;

  pid := public.party_of(p_hero);
  perform 1 from public.parties where id = pid for update;
  perform 1 from public.guild_members where guild_id = (select guild_id from public.guild_members where character_id = p_hero) order by character_id for update;
  perform 1 from public.trades where status = 'open' and p_hero in (a, b) order by id for update;
  perform 1 from public.auction_listings where seller_id = p_hero and status = 'open' order by id for update;
  perform 1 from public.resource_listings where seller_id = p_hero and status = 'open' order by id for update;
  select * into c from public.characters where id = p_hero for update;
  if c.id is null then return; end if;

  if exists (select 1 from public.pvp_fights where status = 'active' and c.id = any(side_a || side_b))
     or exists (select 1 from public.battles b left join public.party_fights f on f.id = b.group_id
                 where b.character_id = c.id and b.status = 'active' and (b.mode <> 'auto' or f.status = 'active')) then
    raise exception 'You are in a fight. Finish it or flee, then come back here' using detail = public.err_ev('e_leave_fight', '[]'::jsonb);
  end if;
  if exists (select 1 from public.ships s where s.state = 'battle' and (s.owner_id = c.id or s.id = (select ship_id from public.ship_aboard where character_id = c.id))) then
    raise exception 'Your ship is in a battle. Wait for its end, then come back here' using detail = public.err_ev('e_leave_sea', '[]'::jsonb);
  end if;
  if exists (select 1 from public.trades where status = 'open' and b_joined and c.id in (a, b)) then
    raise exception 'You have an open trade. Finish or cancel it first' using detail = public.err_ev('e_leave_trade', '[]'::jsonb);
  end if;
  select * into m from public.guild_members where character_id = c.id;
  -- The next in rank, then the longest in the guild; a banned hero only when there is nobody else.
  select o.character_id into heir from public.guild_members o join public.characters h on h.id = o.character_id
   where o.guild_id = m.guild_id and o.character_id <> c.id
   order by coalesce(h.banned_until > now(), false), o.rank = 'leader' desc, o.rank = 'officer' desc, o.joined_at, o.character_id limit 1;
  if m.guild_id is not null and heir is null then
    select max(greatest(s.ends_at, s.battle_at)) into ends from public.sieges s
     where s.status = 'pending' and s.starts_at <= now() and (s.attacker = m.guild_id or s.defender_ref = m.guild_id::text);
    if ends is not null then
      raise exception 'You are the last of your guild, and it stands in a siege until % (UTC). Wait for its end', to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')
        using detail = public.err_ev('e_leave_siege', jsonb_build_array(to_char(ends at time zone 'utc', 'YYYY-MM-DD HH24:MI')));
    end if;
  end if;

  -- The party goes on without the hero.
  if pid is not null then
    delete from public.party_members where character_id = c.id;
    delete from public.party_chat where party_id = pid and kind = 'system' and body in (format('%s joined the party.', c.name), format('%s left the party.', c.name));
    perform public.party_note(pid, 'One of the party has left Thornvale for good.');
    perform public.party_tidy(pid);
  end if;

  -- The guild: led by the next in rank, or ended as when its last member leaves.
  if heir is not null then
    if m.rank = 'leader' then
      update public.guild_members set rank = 'member' where character_id = c.id;
      update public.guild_members set rank = 'leader' where character_id = heir;
    end if;
    delete from public.guild_members where character_id = c.id;   -- (its triggers hand on the galleon and close the hero's orders)
    perform public.name_out(c.name, gone, m.guild_id);
    perform public.guild_note(m.guild_id, 'One of us has left Thornvale for good.');
    if m.rank = 'leader' then perform public.guild_note(m.guild_id, format('%s now leads the guild.', (select name from public.characters where id = heir))); end if;
  elsif m.guild_id is not null then
    select * into g from public.guilds where id = m.guild_id;
    delete from public.guilds where id = g.id;
    perform public.system_chat(format('%s has been disbanded.', g.name));
  end if;

  -- Ships go with their owner. Whoever sails on one is brought to the nearest harbour, free of charge.
  for x in select s.id, w.x, w.y from public.ships s join public.sea_waters w on w.id = coalesce(s.water, s.to_water)
            where s.owner_id = c.id and s.state in ('anchored', 'sailing') and exists (select 1 from public.ship_aboard a where a.ship_id = s.id and a.character_id <> c.id) order by s.id loop
    select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - x.x, 2) + power(r.y - x.y, 2) limit 1;
    perform public.ship_in_port(x.id, port, now());
  end loop;

  -- Parcels nobody collected go back to those who sent them. What the hero sent stays with its readers, without the name.
  update public.mail p
     set to_id = p.from_id, from_id = null, from_name = gone, post = p.from_post, from_post = p.post, returned = true, read_at = null, hidden_to = false, hidden_from = false,
         sent_at = now(), arrives_at = now() + make_interval(secs => public.mail_parcel_secs(p.post, p.from_post))
   where p.to_id = c.id and p.from_id <> c.id and p.collected_at is null and not p.returned
     and (p.gold > 0 or p.items <> '[]'::jsonb or p.res <> '{}'::jsonb)
     and not public.order_parcel(p.subject, p.body, p.gold);   -- what a guild order brought: paid for already
  update public.mail set from_name = gone where from_id = c.id and to_id <> c.id;

  -- Whoever rests at the hero's camp has rested until now.
  perform public.camp_stamp_all(id) from public.camps where owner_id = c.id;
  -- A lot at the Junk Dealer on which the hero bid the most is free again; those outbid have their gold back already.
  update public.junk_stock set bidder = null, bid = null, bid_at = null, ends_at = null, bids = 0 where bidder = c.id and not settled;
  -- Finished fights are kept for the ladder and "your last fights": these go from both sides.
  delete from public.pvp_fights where status <> 'active' and (c.id = any(side_a || side_b) or c.id in (challenger, target));

  -- Lines in the chats stay as long as any line does, without the name.
  update public.chat_messages set author = gone where character_id = c.id;
  update public.guild_chat set author = gone where character_id = c.id;
  update public.party_chat set author = gone where character_id = c.id;
  update public.place_chat set author = gone where character_id = c.id;
  update public.admin_chat set author = gone where character_id = c.id;
  delete from public.chat_messages where kind = 'system' and body = format('%s has arrived in Thornvale.', c.name);
  perform public.name_out(c.name, gone, null);
  -- Books and boards that remember who was first.
  update public.dishes set discovered_name = gone where discovered_by = c.id;
  update public.combo_firsts set name = gone where character_id = c.id;
  update public.rune_word_firsts set name = gone where character_id = c.id;
  update public.secret_firsts set name = gone where character_id = c.id;
  update public.lamp_lights set by_name = gone where by_id = c.id;
  update public.admin_actions set target_name = gone, detail = replace(detail, c.name, gone) where target_id = c.id;

  insert into public.farewells (hero, user_id, name) values (c.id, c.user_id, c.name) on conflict (hero) do nothing;
  delete from public.characters where id = c.id;
end $f$;

-- ------------------------------------------------------------------------------------------------
-- 3. A ban stays with the address
-- ------------------------------------------------------------------------------------------------

-- An address as nobody can read it back: hashed with the key of the server. What stands after a + does not make another address.
create or replace function public.mail_mark(p_mail text) returns text
 language sql stable security definer set search_path to 'public', 'extensions' as $f$
  select encode(hmac(convert_to(regexp_replace(lower(btrim(p_mail)), '\+[^@]*@', '@'), 'UTF8'), public.rng_key('srv|mail'), 'sha256'), 'hex')
$f$;

-- The ban of a deleted account goes over to the new hero of the same address. True when there was one.
create or replace function public.ban_follow(p_hero uuid) returns boolean
 language plpgsql security definer set search_path to 'public' as $f$
declare mark_ text; till timestamptz;
begin
  if not exists (select 1 from public.banned_mails where until > now()) then return false; end if;
  select public.mail_mark(u.email) into mark_ from public.characters c join auth.users u on u.id = c.user_id where c.id = p_hero and u.email <> '';
  delete from public.banned_mails b where b.mark = mark_ and b.until > now() returning b.until into till;
  if till is null then return false; end if;
  insert into public.chat_sanctions (character_id, kind, reason, until, created_by) values (p_hero, 'ban', 'A ban of the account that was deleted goes on', till, 'Thornvale');
  perform public.chat_sanction_sync(p_hero);
  return true;
end $f$;

select pg_temp.patch('public.create_character(text, text)', $a$  perform public.system_chat(format('%s has arrived in Thornvale.', p_name));$a$,
  $b$  if public.ban_follow(cid) then return cid; end if;   /* v0402 */
  perform public.system_chat(format('%s has arrived in Thornvale.', p_name));$b$);
-- A login that is still good for some minutes after its account is gone gets the game's own words.
select pg_temp.patch('public.create_character(text, text)', $a$  if auth.uid() is null then raise$a$,
  $b$  if auth.uid() is null or not exists (select 1 from auth.users where id = auth.uid()) then raise$b$);

-- ------------------------------------------------------------------------------------------------
-- 1b. The account
-- ------------------------------------------------------------------------------------------------

-- Deletes the caller's own account. p_name: the name of the hero, typed by the player (nothing to type without a hero).
create or replace function public.delete_my_account(p_name text default null) returns void
 language plpgsql security definer set search_path to 'public' set lock_timeout to '5s' set statement_timeout to '55s' as $f$
declare u uuid := auth.uid(); c public.characters; mail_ text; till timestamptz;
begin
  perform public.account_queue();
  if u is null or not exists (select 1 from auth.users where id = u) then raise exception 'Not signed in' using detail = public.err_ev('e_not_signed_in', '[]'::jsonb); end if;
  if exists (select 1 from public.admins where user_id = u) then
    raise exception 'Admins cannot delete their account. Give back the admin rights first' using detail = public.err_ev('e_leave_admin', '[]'::jsonb);
  end if;
  select * into c from public.characters where user_id = u;    -- (not my_character(): a banned player may leave too)
  if c.id is not null and lower(btrim(coalesce(p_name, ''))) <> lower(c.name) then
    raise exception 'That is not the name of your hero' using detail = public.err_ev('e_leave_name', '[]'::jsonb);
  end if;
  begin
    if c.id is not null then
      perform public.hero_leaves(c.id);
      select email into mail_ from auth.users where id = u;
      if c.banned_until > now() and mail_ <> '' then
        insert into public.banned_mails as b (mark, until) values (public.mail_mark(mail_), c.banned_until)
          on conflict (mark) do update set until = greatest(b.until, excluded.until);
      end if;
      delete from public.login_attempts where name_lower = lower(c.name);
      delete from public.contacts where from_id = c.id or to_id = c.id;
    end if;
    delete from public.play_state where user_id = u;
    delete from public.play_done where user_id = u;
    delete from public.call_counts where user_id = u;
    delete from public.error_counts where who = u::text;
    delete from auth.users where id = u;     -- admins, login_places, data_exports, sessions and identities go with it
  exception when deadlock_detected or lock_not_available then
    raise exception 'Another request of yours is still running. Try again.' using detail = public.err_ev('e_play_busy', '[]'::jsonb);
  end;
end $f$;

-- ------------------------------------------------------------------------------------------------
-- 2. The name on things of others
-- ------------------------------------------------------------------------------------------------

-- "Made by": the piece keeps that somebody made it (its price depends on it), not who. Rows in use wait for the next minute.
create or replace function public.farewell_run() returns int
 language plpgsql security definer set search_path to 'public' as $f$
declare w public.farewells; gone text := public.gone_name(); off jsonb; k int; n int := 0; id_ uuid; t text;
begin
  delete from public.banned_mails where until <= now();
  -- An address of a banned account that was put on another hero later (a guest who saves it).
  if exists (select 1 from public.banned_mails) then
    for id_ in select c.id from auth.users u join public.characters c on c.user_id = u.id
                where u.email <> '' and u.updated_at > now() - interval '2 hours' and coalesce(c.banned_until <= now(), true)
                  and exists (select 1 from public.banned_mails b where b.mark = public.mail_mark(u.email)) loop
      perform public.ban_follow(id_);
    end loop;
  end if;
  off := jsonb_build_object('maker', gone, 'maker_id', null);
  for w in select * from public.farewells order by at limit 20 for update skip locked loop
    begin
      update public.inventory set maker = gone, maker_id = null where id in (select i.id from public.inventory i where i.maker_id = w.hero order by i.id limit 2000 for update skip locked);
      for t in select unnest(array['bank_items', 'home_items', 'ground_items', 'auction_listings']) loop
        execute format('update public.%1$I set item = item || $1 where id in (select x.id from public.%1$I x where x.item ->> ''maker_id'' = $2 order by x.id for update skip locked)', t) using off, w.hero::text;
      end loop;
      update public.mail m set items = (select jsonb_agg(case when e ->> 'maker_id' = w.hero::text then e || off else e end order by o) from jsonb_array_elements(m.items) with ordinality q(e, o))
       where m.id in (select x.id from public.mail x where x.items @> jsonb_build_array(jsonb_build_object('maker_id', w.hero)) order by x.id for update skip locked);
      update public.ground_items set dropped_by = null, dropper = gone where dropped_by = w.hero;
      update public.guild_upgrades set bought_by = null where bought_by = w.hero;
      update public.auction_listings set buyer_name = gone where buyer_name = w.name and status <> 'open';
      update public.quest_failures set avenged_by = gone where avenged_by = w.name;
      delete from public.play_state where user_id = w.user_id;
      -- The log of the login service names the address. It belongs to the host: when it may not be touched, its own time runs.
      begin
        execute 'delete from auth.audit_log_entries where payload ->> ''actor_id'' = $1' using w.user_id::text;
      exception when others then null;
      end;
      select (select count(*) from public.inventory where maker_id = w.hero)
           + (select count(*) from public.bank_items where item ->> 'maker_id' = w.hero::text) + (select count(*) from public.home_items where item ->> 'maker_id' = w.hero::text)
           + (select count(*) from public.ground_items where item ->> 'maker_id' = w.hero::text) + (select count(*) from public.auction_listings where item ->> 'maker_id' = w.hero::text)
           + (select count(*) from public.mail where items @> jsonb_build_array(jsonb_build_object('maker_id', w.hero))) into k;
      if k = 0 then delete from public.farewells where hero = w.hero; n := n + 1; end if;
    exception when others then perform public.tick_fail('farewell ' || w.hero, sqlerrm); end;
  end loop;
  return n;
end $f$;
select pg_temp.patch('public.tick_parts()', $a$['sweep', 'select public.minute_sweep()']$a$, $b$['farewell', 'select public.farewell_run()'], ['sweep', 'select public.minute_sweep()']$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. The data of a player
-- ------------------------------------------------------------------------------------------------

-- Tables whose rows belong to one hero, as they go into the file: name of the part, table, column of the hero.
create or replace function public.export_tables() returns text[]
 language sql immutable set search_path to 'public' as $f$
  select array[['items', 'inventory', 'character_id'], ['materials', 'character_resources', 'character_id'], ['consumables', 'character_consumables', 'character_id'],
    ['belt', 'character_belt', 'character_id'], ['arrows', 'character_arrows', 'character_id'], ['runes', 'character_runes', 'character_id'], ['relics', 'character_relics', 'character_id'],
    ['dishes', 'character_dishes', 'character_id'], ['meals', 'character_meals', 'character_id'], ['hides', 'character_hides', 'character_id'],
    ['skills', 'character_skills', 'character_id'], ['perks', 'character_perks', 'character_id'], ['masteries', 'character_masteries', 'character_id'],
    ['trainings', 'character_trainings', 'character_id'], ['proficiencies', 'character_proficiencies', 'character_id'], ['charters', 'character_charters', 'character_id'],
    ['charter_nodes', 'character_charter_nodes', 'character_id'], ['companions', 'character_companions', 'character_id'], ['tavern', 'tavern_boards', 'character_id'],
    ['quests', 'character_quests', 'character_id'], ['quest_failures', 'quest_failures', 'character_id'], ['story_talks', 'story_talks', 'character_id'],
    ['court', 'character_court', 'character_id'], ['reputation', 'character_reputation', 'character_id'], ['border_writs', 'border_writs', 'character_id'],
    ['war_contracts', 'war_contracts', 'character_id'], ['exile', 'crown_exiles', 'character_id'], ['siege_actions', 'siege_actions', 'character_id'],
    ['records', 'monster_records', 'character_id'], ['boss_damage', 'boss_damage', 'character_id'], ['auto_battles', 'auto_sessions', 'character_id'],
    ['group_auto_battles', 'party_autos', 'leader_id'], ['combos', 'hero_combos', 'character_id'], ['deeds', 'hero_deeds', 'character_id'], ['words', 'hero_words', 'character_id'],
    ['pages', 'hero_pages', 'character_id'], ['sigils', 'hero_sigils', 'character_id'], ['vitals', 'hero_vitals', 'character_id'], ['visits', 'hero_visits', 'character_id'],
    ['days_played', 'hero_days', 'character_id'], ['journal', 'adventure_log', 'character_id'], ['auctions', 'auction_listings', 'seller_id'],
    ['material_auctions', 'resource_listings', 'seller_id'], ['guild_orders', 'guild_orders', 'poster'], ['town_orders', 'town_orders', 'character_id'], ['town_fame', 'town_fame', 'character_id'],
    ['merchant', 'merchants', 'character_id'], ['merchant_contracts', 'merchant_contracts', 'character_id'], ['trade_ledger', 'trade_ledger', 'character_id'],
    ['bank_account', 'bank_accounts', 'owner_id'], ['bank_deposits', 'bank_deposits', 'owner_id'], ['bank_items', 'bank_items', 'owner_id'], ['bank_goods', 'bank_goods', 'owner_id'],
    ['homes', 'homes', 'owner_id'], ['workshops', 'home_shops', 'owner_id'], ['camps', 'camps', 'owner_id'], ['ships', 'ships', 'owner_id'], ['ship_licence', 'ship_licences', 'character_id'],
    ['sea_log', 'sea_log', 'character_id'], ['sea_wrecks', 'sea_wrecks', 'character_id'], ['aboard', 'ship_aboard', 'character_id'],
    ['dishes_discovered', 'dishes', 'discovered_by'], ['first_combos', 'combo_firsts', 'character_id'], ['first_rune_words', 'rune_word_firsts', 'character_id'],
    ['first_secrets', 'secret_firsts', 'character_id'], ['lamps_lit', 'lamp_lights', 'by_id'], ['settlements_built', 'settlements', 'built_by']]
$f$;

-- One JSON of what is stored about the caller. Of others it holds what the game shows the player anyway: names, and letters they sent.
create or replace function public.export_my_data() returns jsonb
 language plpgsql security definer set search_path to 'public' set statement_timeout to '55s' as $f$
declare u uuid := auth.uid(); c public.characters; o jsonb; h jsonb := '{}'; t text[]; v jsonb; most constant int := 3;
  -- Columns that name others or say nothing: ids of heroes, and what a program keeps for itself.
  hide constant text[] := array['character_id', 'owner_id', 'seller_id', 'user_id', 'leader_id', 'poster', 'discovered_by', 'by_id', 'built_by', 'governor', 'guild_id', 'maker_id', 'buyer_name',
    'sample', 'sample_sig', 'sample_ctx', 'stash', 'res_stash', 'policy', 'soldiers', 'road_ambush_at', 'road_ambush_monster', 'shop_host'];
begin
  perform public.account_queue();
  if u is null or not exists (select 1 from auth.users where id = u) then raise exception 'Not signed in' using detail = public.err_ev('e_not_signed_in', '[]'::jsonb); end if;
  delete from public.data_exports where user_id = u and at < now() - interval '1 day';
  if (select count(*) from public.data_exports where user_id = u) >= most then
    raise exception 'You can take your data % times a day. Try again tomorrow', most using detail = public.err_ev('e_export_limit', jsonb_build_array(most));
  end if;
  insert into public.data_exports (user_id) values (u);

  -- (to_jsonb, so that a column the login service gives another name does not break this)
  select jsonb_build_object('email', a -> 'email', 'new_email', nullif(coalesce(a ->> 'email_change', ''), ''), 'guest', a -> 'is_anonymous', 'created_at', a -> 'created_at', 'email_confirmed_at', a -> 'email_confirmed_at',
      'last_sign_in_at', a -> 'last_sign_in_at', 'password', case when coalesce(a ->> 'encrypted_password', '') <> '' then 'hashed' end, 'notes', a -> 'raw_user_meta_data')
    into o from (select to_jsonb(x) a from auth.users x where x.id = u) q;
  if to_regclass('auth.sessions') is not null then
    execute format($q$select jsonb_agg(jsonb_build_object('created_at', s -> 'created_at', 'last_used_at', s -> 'refreshed_at', 'browser', s -> 'user_agent', 'address', s -> 'ip'))
                 from (select to_jsonb(x) s from %s x where x.user_id = $1) q$q$, to_regclass('auth.sessions')) into v using u;
    o := o || jsonb_build_object('logins', coalesce(v, '[]'));
  end if;
  o := o || jsonb_build_object('known_places', coalesce((select jsonb_agg(jsonb_build_object('last_used_at', at, 'address', 'hashed') order by at desc) from public.login_places where user_id = u), '[]'));
  o := jsonb_build_object('game', 'Thornvale', 'made_at', now(), 'account', o);

  select * into c from public.characters where user_id = u;    -- (not my_character(): a banned player may ask too)
  if c.id is null then return o; end if;
  o := o || jsonb_build_object('hero', to_jsonb(c) - hide);
  foreach t slice 1 in array public.export_tables() loop
    execute format('select jsonb_agg((r - $2) || case when r ? ''item'' then jsonb_build_object(''item'', (r -> ''item'') - $2) else ''{}'' end)
      from (select to_jsonb(x) r from public.%I x where x.%I = $1) q', t[2], t[3]) into v using c.id, hide;
    if v is not null then h := h || jsonb_build_object(t[1], v); end if;
  end loop;
  o := o || h || jsonb_strip_nulls(jsonb_build_object(
    'home_contents', (select jsonb_agg(jsonb_build_object('city', m.city,
        'items', (select jsonb_agg(i.item - hide) from public.home_items i where i.home_id = m.id), 'goods', (select jsonb_object_agg(g.resource_id, g.qty) from public.home_goods g where g.home_id = m.id)))
      from public.homes m where m.owner_id = c.id),
    'ship_goods', (select jsonb_agg(jsonb_build_object('ship', s.name, 'resource_id', g.resource_id, 'qty', g.qty)) from public.ship_goods g join public.ships s on s.id = g.ship_id where s.owner_id = c.id),
    'fights', (select jsonb_agg(jsonb_build_object('monster', b.monster_name, 'level', b.monster_level, 'mode', b.mode, 'result', b.status, 'xp', b.xp, 'gold', b.gold, 'started_at', b.started_at, 'ended_at', b.ended_at) order by b.id)
      from public.battles b where b.character_id = c.id),
    'duels', (select jsonb_agg(jsonb_build_object('kind', p.kind, 'place', p.location, 'result', case when p.status <> 'done' then p.status when p.winner is null then 'draw' when (p.winner = 'a') = (c.id = any(p.side_a)) then 'won' else 'lost' end, 'at', p.created_at) order by p.id)
      from public.pvp_fights p where c.id = any(p.side_a || p.side_b)),
    'guild', (select jsonb_build_object('name', g.name, 'rank', m.rank, 'joined_at', m.joined_at) from public.guild_members m join public.guilds g on g.id = m.guild_id where m.character_id = c.id),
    'guild_requests', (select jsonb_agg(jsonb_build_object('guild', g.name, 'at', r.created_at)) from public.guild_requests r join public.guilds g on g.id = r.guild_id where r.character_id = c.id),
    'party_since', (select m.joined_at from public.party_members m where m.character_id = c.id),
    'friends', (select jsonb_agg(jsonb_build_object('name', f.name, 'since', r.since)) from public.friends r join public.characters f on f.id = r.friend where r.owner = c.id),
    'friend_requests_sent', (select jsonb_agg(jsonb_build_object('name', f.name, 'at', r.created_at)) from public.friend_requests r join public.characters f on f.id = r.to_id where r.from_id = c.id),
    'blocked', (select jsonb_agg(jsonb_build_object('name', f.name, 'at', r.created_at)) from public.hero_blocks r join public.characters f on f.id = r.blocked where r.owner = c.id),
    'letters_sent', (select jsonb_agg(jsonb_build_object('to', f.name, 'subject', m.subject, 'body', m.body, 'gold', m.gold, 'items', (select jsonb_agg(e - hide) from jsonb_array_elements(m.items) e), 'materials', m.res, 'sent_at', m.sent_at) order by m.id)
      from public.mail m join public.characters f on f.id = m.to_id where m.from_id = c.id and not m.returned),
    'letters_received', (select jsonb_agg(jsonb_build_object('from', m.from_name, 'subject', m.subject, 'body', m.body, 'gold', m.gold, 'items', (select jsonb_agg(e - hide) from jsonb_array_elements(m.items) e), 'materials', m.res, 'sent_at', m.sent_at, 'read_at', m.read_at, 'collected_at', m.collected_at) order by m.id)
      from public.mail m where m.to_id = c.id),
    'chat', (select jsonb_agg(jsonb_build_object('channel', l.channel, 'text', l.body, 'at', l.created_at) order by l.created_at) from (
        select 'world' channel, body, created_at from public.chat_messages where character_id = c.id and kind = 'player'
        union all select 'guild', body, created_at from public.guild_chat where character_id = c.id and kind = 'player'
        union all select 'party', body, created_at from public.party_chat where character_id = c.id and kind = 'player'
        union all select 'place', body, created_at from public.place_chat where character_id = c.id and kind = 'player'
        union all select 'admins', body, created_at from public.admin_chat where character_id = c.id and kind = 'player'
        union all select 'guest_book', body, created_at from public.home_book where guest_id = c.id) l),
    'sanctions', (select jsonb_agg(jsonb_build_object('kind', s.kind, 'reason', s.reason, 'at', s.created_at, 'until', s.until, 'lifted_at', s.lifted_at) order by s.id) from public.chat_sanctions s where s.character_id = c.id),
    'reports_written', (select jsonb_agg(jsonb_build_object('about', r.author, 'line', r.body, 'reason', r.reason, 'at', r.created_at, 'status', r.status) order by r.id) from public.chat_reports r where r.reporter = c.id),
    'reports_about_you', (select nullif(count(*), 0) from public.chat_reports r where r.target = c.id),
    'errors_reported', (select jsonb_agg(jsonb_build_object('version', e.version, 'message', e.message, 'place', e.place, 'browser', e.ua, 'at', e.last_at)) from public.error_reports e where e.last_hero = c.id)));
  return o;
end $f$;

-- ------------------------------------------------------------------------------------------------
-- Rights: two functions for players, the rest for the server
-- ------------------------------------------------------------------------------------------------
revoke all on function public.name_out(text, text, uuid), public.order_parcel(text, text, bigint), public.gone_name(), public.hero_leaves(uuid), public.mail_mark(text), public.ban_follow(uuid), public.farewell_run(), public.export_tables(),
  public.delete_my_account(text), public.export_my_data() from public, anon, authenticated;
grant execute on function public.delete_my_account(text), public.export_my_data() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0309/gen.mjs) ----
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

-- Interface, patch notes and journal lines (32)
with t(k, uk, src) as (values
  ('Your account and data', 'Ваш обліковий запис і дані', 'Your account and data'),
  ('Change email', 'Змінити пошту', 'Change email'),
  ('New email', 'Нова пошта', 'New email'),
  ('Save the new address', 'Зберегти нову адресу', 'Save the new address'),
  ('That is your address already.', 'Це і є ваша теперішня адреса.', 'That is your address already.'),
  ('Your new address is saved.', 'Нову адресу збережено.', 'Your new address is saved.'),
  ('Letters are on their way. Your old address holds until you open the links in them.', 'Листи вже в дорозі. Стара адреса діє, доки ви не відкриєте посилання в них.', 'Letters are on their way. Your old address holds until you open the links in them.'),
  ('We sent letters to', 'Ми надіслали листи на', 'We sent letters to'),
  ('. Open the link in each one you get. Until then your old address holds.', '. Відкрийте посилання в кожному, який отримаєте. Доти діє стара адреса.', '. Open the link in each one you get. Until then your old address holds.'),
  ('I opened the links', 'Посилання відкрито', 'I opened the links'),
  ('Send them again', 'Надіслати ще раз', 'Send them again'),
  ('A link was not opened yet. Look in both mailboxes; a letter can take a few minutes.', 'Якесь посилання ще не відкрито. Зазирніть в обидві скриньки; лист може йти кілька хвилин.', 'A link was not opened yet. Look in both mailboxes; a letter can take a few minutes.'),
  ('One letter is done. Now open the link in the other one, in your other mailbox.', 'Один лист підтверджено. Тепер відкрийте посилання в другому, в іншій вашій скриньці.', 'One letter is done. Now open the link in the other one, in your other mailbox.'),
  ('The letter could not be sent, so nothing was changed. Try again later, or ask us on Discord.', 'Лист не вдалося надіслати, тож нічого не змінилося. Спробуйте пізніше або запитайте нас у Discord.', 'The letter could not be sent, so nothing was changed. Try again later, or ask us on Discord.'),
  ('Download my data', 'Завантажити мої дані', 'Download my data'),
  ('A file with everything the game keeps about you.', 'Файл з усім, що гра про вас зберігає.', 'A file with everything the game keeps about you.'),
  ('Your file is ready. Look in your downloads.', 'Файл готовий. Шукайте його серед завантажень.', 'Your file is ready. Look in your downloads.'),
  ('Delete my account', 'Видалити обліковий запис', 'Delete my account'),
  ('Your hero, everything they own and your account are deleted at once and for good. Nobody can bring them back. Type the name of your hero to go on.', 'Ваш герой, усе його майно й обліковий запис зникнуть одразу й назавжди. Повернути їх не зможе ніхто. Щоб продовжити, введіть ім''я свого героя.', 'Your hero, everything they own and your account are deleted at once and for good. Nobody can bring them back. Type the name of your hero to go on.'),
  ('Your account is deleted at once and for good. Go on?', 'Обліковий запис зникне одразу й назавжди. Продовжити?', 'Your account is deleted at once and for good. Go on?'),
  ('Your account is deleted. Farewell, and thank you for playing.', 'Обліковий запис видалено. Прощавайте, і дякуємо за гру.', 'Your account is deleted. Farewell, and thank you for playing.'),
  ('Privacy', 'Приватність', 'Privacy'),
  ('Terms', 'Правила гри', 'Terms'),
  ('a hero who left', 'герой, який пішов', 'a hero who left'),
  ('One of the party has left Thornvale for good.', 'Хтось із загону назавжди покинув Thornvale.', 'One of the party has left Thornvale for good.'),
  ('One of us has left Thornvale for good.', 'Хтось із нас назавжди покинув Thornvale.', 'One of us has left Thornvale for good.'),
  ('A ban of the account that was deleted goes on', 'Блокування видаленого облікового запису триває', 'A ban of the account that was deleted goes on'),
  ('Your Account and Data', 'Ваш обліковий запис і дані', 'Your Account and Data'),
  ('New in Settings, Account: "Your account and data". Download everything the game keeps about you as one file, up to three times a day.', 'Нове в налаштуваннях, «Обліковий запис»: «Ваш обліковий запис і дані». Завантажте одним файлом усе, що гра про вас зберігає, до трьох разів на добу.', 'New in Settings, Account: "Your account and data". Download everything the game keeps about you as one file, up to three times a day.'),
  ('You can delete your account there, also as a guest. Your hero and all they own are gone for good. What belongs to others goes back to them, and your guild gets a new leader.', 'Там само можна видалити обліковий запис, навіть якщо ви гість. Герой і все його майно зникають назавжди. Те, що належить іншим, повертається до них, а гільдія отримує нового лідера.', 'You can delete your account there, also as a guest. Your hero and all they own are gone for good. What belongs to others goes back to them, and your guild gets a new leader.'),
  ('You can change the email address of your account.', 'Адресу пошти облікового запису тепер можна змінити.', 'You can change the email address of your account.'),
  ('Two new pages tell what is kept, for how long and who sees it, and the few rules of the game. You find them on the login screen and in Settings.', 'Дві нові сторінки розповідають, що гра зберігає, як довго й хто це бачить, а також про кілька правил гри. Вони є на екрані входу й у налаштуваннях.', 'Two new pages tell what is kept, for how long and who sees it, and the few rules of the game. You find them on the login screen and in Settings.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (7)
with t(k, uk, src) as (values
  ('e_export_limit', 'Завантажити свої дані можна {0} рази на добу. Спробуйте завтра', 'You can take your data {0} times a day. Try again tomorrow'),
  ('e_leave_admin', 'Адміністратор не може видалити свій обліковий запис. Спершу відмовтеся від прав адміністратора', 'Admins cannot delete their account. Give back the admin rights first'),
  ('e_leave_fight', 'Ви в бою. Завершіть його або втечіть і поверніться сюди', 'You are in a fight. Finish it or flee, then come back here'),
  ('e_leave_name', 'Вашого героя звати інакше', 'That is not the name of your hero'),
  ('e_leave_sea', 'Ваш корабель у бою. Дочекайтеся кінця бою й поверніться сюди', 'Your ship is in a battle. Wait for its end, then come back here'),
  ('e_leave_siege', 'Ви останні у своїй гільдії, а її облога триває до {0} (UTC). Дочекайтеся її кінця', 'You are the last of your guild, and it stands in a siege until {0} (UTC). Wait for its end'),
  ('e_leave_trade', 'У вас відкрито обмін. Спершу завершіть або скасуйте його', 'You have an open trade. Finish or cancel it first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
