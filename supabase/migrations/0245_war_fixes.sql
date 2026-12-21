-- v0.33.7: fixes from the release check of the war, diplomacy and kingdom patches (0236-0244). Re-runnable.
--
-- Diplomacy
-- * An offer made before a war could still be accepted during it, and a third guild could take a guild's enemy into
--   its alliance. No pact and no alliance now joins two guilds at war; declaring war drops the open offers between them.
-- * Renewing a pact could shorten it. A pact now never ends sooner than it already did.
-- * Two players opening the page at the same moment could end one alliance twice (Standing given twice).
-- * A guild that joins an alliance while an ally's war is still mobilising now gets the call to arms too.
-- * An independent guild cannot swear to the kingdom of a guild it is at war with (that made a civil war).
-- Peace
-- * Terms are checked again when they are accepted: the payer must hold the gold, and the land must still be theirs.
--   Before, a side could offer 100,000 gold with an empty treasury and the war ended for nothing.
-- * Peace in the first hours could still count as "before the war opened" for up to a minute, and gave back gold.
-- * Terms agreed before the war opened no longer count as a won war.
-- * A war cannot end while a battle for a claimed land is being fought: the battle comes first. Other sieges of the
--   war are lifted when it ends (they went on, and could take the land after the peace). At the 7 day limit a siege
--   already declared is still decided; no new one can be declared.
-- Sieges
-- * A friendly guild could declare empty sieges to use up the defenders' 2 sieges a day and the 12 hour rest of a land,
--   and so shield it from the real enemy. Both limits now count for each war side by itself.
-- * In a war between guilds only allies who joined the war fight in its battles. Before, an ally who had refused the
--   call, or had a pact with the enemy, was still pulled into them.
-- * Walls broken early while no defender was in the land gave the land away on the spot, without the 30 minutes'
--   notice. A guild's land now always waits for the battle at the end of the 30 minutes.
-- * The siege panel, the war badge and the news of an ally in the war now show the siege and count the allies.
-- * A battle with no besieger on the field said the walls had fallen, also when they stood.
-- Kingdoms
-- * Giving up the crown and accepting a vassal always failed for players with "DELETE requires a WHERE clause": the
--   API refuses a DELETE or UPDATE without one, and the list of front lands is rebuilt with such a DELETE. The Test
--   lab's pace settings and the test heroes' global chat broke on the same rule. tests/db/war_fixes.test.mjs now looks
--   for such statements in every function.
-- Glory and score
-- * One enemy guild gives at most 30 Glory in 30 days, so two friendly guilds cannot trade wins for stars.
-- * Glory for holding every claim needs at least one full day of war.
-- * The same hero gives points for a field kill at most 3 times a day.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('glory_enemy_cap', 30, 'war: most Glory one enemy guild gives in glory_enemy_days'),
  ('glory_enemy_days', 30, 'war: days the Glory from one enemy guild is counted over'),
  ('war_kill_same', 3, 'war: field kills of the same hero that score in a day')
on conflict (key) do nothing;

-- Glory won from each enemy, for the cap.
create table if not exists public.guild_glory_log (
  id bigint generated always as identity primary key,
  guild_id uuid not null references public.guilds(id) on delete cascade,
  enemy uuid not null references public.guilds(id) on delete cascade,
  pts numeric not null,
  at timestamptz not null default now()
);
create index if not exists guild_glory_log_pair on public.guild_glory_log (guild_id, enemy, at);
create index if not exists guild_glory_log_enemy on public.guild_glory_log (enemy);
alter table public.guild_glory_log enable row level security;
revoke all on public.guild_glory_log from anon, authenticated;

-- ---------------------------------------------------------------------------- diplomacy
select pg_temp.patch('public.diplo_settle()',
$a$  for l in select a.id, a.name from public.alliances a where a.ends_at <= now() loop$a$,
$b$  for l in select a.id, a.name from public.alliances a where a.ends_at <= now() for update skip locked loop   /* v0245 */$b$);

select pg_temp.patch('public.diplo_alliance_check(uuid,uuid)',
$a$  -- No two guilds of the alliance-to-be may serve kingdoms at war on a front.$a$,
$b$  -- v0245: nor may two guilds of the alliance-to-be be at war with each other.
  select x.name into bad
    from public.war_sides s join public.war_sides e on e.war_id = s.war_id and e.side <> s.side and e.joined_at is not null
    join public.guild_wars w on w.id = s.war_id and w.status <> 'ended'
    join public.guilds x on x.id = s.guild_id
   where s.joined_at is not null
     and s.guild_id in (select guild_id from public.alliance_members where alliance_id = target union select p_a union select p_b)
     and e.guild_id in (select guild_id from public.alliance_members where alliance_id = target union select p_a union select p_b)
   order by x.name limit 1;
  if bad is not null then
    raise exception 'Guilds at war with each other cannot be allies (%)', bad
      using detail = public.err_ev('e_diplo_war_ally', jsonb_build_array(bad));
  end if;
  -- No two guilds of the alliance-to-be may serve kingdoms at war on a front.$b$);

-- New allies hear the call to arms of wars that have not opened yet.
create or replace function public.war_call_new(p_alliance bigint) returns void
language plpgsql security definer set search_path = public as $$
declare w record; r record;
begin
  for w in select g.id, g.attacker, g.defender, s.side, x.name, x.tag, e.name as ename, e.tag as etag
             from public.guild_wars g
             join public.war_sides s on s.war_id = g.id and s.guild_id in (g.attacker, g.defender)
             join public.alliance_members m on m.guild_id = s.guild_id and m.alliance_id = p_alliance
             join public.guilds x on x.id = s.guild_id
             join public.guilds e on e.id = case when s.side = 'a' then g.defender else g.attacker end
            where g.status = 'mobilising' and g.opens_at > now() loop
    for r in insert into public.war_sides (war_id, guild_id, side)
               select w.id, m.guild_id, w.side from public.alliance_members m
                where m.alliance_id = p_alliance and m.joined_at >= now() - interval '1 minute'
                  and m.guild_id not in (w.attacker, w.defender)
             on conflict do nothing returning guild_id loop
      perform public.guild_note(r.guild_id, format('Call to arms: our ally %s [%s] is going to war with %s [%s]. Our leader can join on the Diplomacy page before the war opens.',
                                                   w.name, w.tag, w.ename, w.etag));
    end loop;
  end loop;
end $$;
revoke all on function public.war_call_new(bigint) from public, anon, authenticated;

select pg_temp.patch('public.diplo_accept(public.diplo_offers)',
$a$    perform public.system_chat(format('%s [%s] and %s [%s] have sworn an alliance: the %s.', ga.name, ga.tag, gb.name, gb.tag, aname));$a$,
$b$    perform public.system_chat(format('%s [%s] and %s [%s] have sworn an alliance: the %s.', ga.name, ga.tag, gb.name, gb.tag, aname));
    perform public.war_call_new(target);   /* v0245 */$b$);
select pg_temp.patch('public.diplo_accept(public.diplo_offers)',
$a$      raise exception 'You are already allies' using detail = public.err_ev('e_diplo_allied', '[]'::jsonb);
    end if;$a$,
$b$      raise exception 'You are already allies' using detail = public.err_ev('e_diplo_allied', '[]'::jsonb);
    end if;
    if public.guild_relation(ga.id, gb.id) = 'war' then   /* v0245 */
      raise exception 'You are at war with them: offer peace on the war page' using detail = public.err_ev('e_diplo_at_war', '[]'::jsonb);
    end if;$b$);
select pg_temp.patch('public.diplo_accept(public.diplo_offers)',
$a$do update set made_at = now(), ends_at = excluded.ends_at;$a$,
$b$do update set made_at = now(), ends_at = greatest(public.guild_pacts.ends_at, excluded.ends_at);$b$);

select pg_temp.patch('public.guild_join_kingdom()',
$a$  select count(*) into odd from public.guild_members gm join public.characters x on x.id = gm.character_id$a$,
$b$  if exists (select 1 from public.guilds x where x.side = s.id and not x.independent and public.guild_relation(g.id, x.id) = 'war') then   /* v0245 */
    raise exception 'Your guild is at war with a guild of that kingdom' using detail = public.err_ev('e_pledge_war', '[]'::jsonb);
  end if;
  select count(*) into odd from public.guild_members gm join public.characters x on x.id = gm.character_id$b$);

select pg_temp.patch('public.war_declare(uuid,text[],integer,boolean)',
$a$  insert into public.war_sides (war_id, guild_id, side, joined_at) values (wid, g.id, 'a', now()), (wid, t.id, 'd', now());$a$,
$b$  insert into public.war_sides (war_id, guild_id, side, joined_at) values (wid, g.id, 'a', now()), (wid, t.id, 'd', now());
  delete from public.diplo_offers where (from_guild = g.id and to_guild = t.id) or (from_guild = t.id and to_guild = g.id);   /* v0245 */$b$);

-- The War button is shut for guilds of one's own kingdom.
select pg_temp.patch('public.diplo_state()',
$a$                 'front_clash', public.diplo_front_clash(g.id, x.id))$a$,
$b$                 'same_crown', not g.independent and not x.independent and g.side is not null and g.side = x.side,   /* v0245 */
                 'front_clash', public.diplo_front_clash(g.id, x.id))$b$);

-- ---------------------------------------------------------------------------- the end of a war
-- The sieges of a war still under way.
create or replace function public.war_sieges(p_war bigint) returns setof public.sieges
language plpgsql stable security definer set search_path = public as $$
begin
  return query select s.* from public.guild_wars w
    join public.war_sides x on x.war_id = w.id and x.side = 'a' and x.joined_at is not null
    join public.sieges s on s.attacker = x.guild_id and s.status = 'pending' and s.region = any (w.claims)
                        and s.defender_kind = 'guild' and s.defender_ref = w.defender::text
   where w.id = p_war;
end $$;
-- Is a battle for one of its claims being fought right now?
create or replace function public.war_battle_live(p_war bigint) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return exists (select 1 from public.war_sieges(p_war) s where s.battle ->> 'pvp_id' is not null);
end $$;
revoke all on function public.war_sieges(bigint) from public, anon, authenticated;
revoke all on function public.war_battle_live(bigint) from public, anon, authenticated;

select pg_temp.patch('public.war_can_siege(uuid,text)',
$a$                  where w.status = 'open' and p_region = any (w.claims));$a$,
$b$                  where w.status = 'open' and w.ends_at > now() /* v0245 */ and p_region = any (w.claims));$b$);

select pg_temp.patch('public.war_settle()',
$a$    if w.ends_at <= now() then$a$,
$b$    if w.ends_at <= now() and exists (select 1 from public.war_sieges(w.id)) then continue; end if;   /* v0245 the last siege decides */
    if w.ends_at <= now() then$b$);
select pg_temp.patch('public.war_settle()',
$a$    while w.upkeep_days < due loop$a$,
$b$    while w.upkeep_days < due and not public.war_battle_live(w.id) loop   /* v0245 */$b$);

select pg_temp.patch('public.war_end(bigint,text)',
$a$  win := case p_result$a$,
$b$  with lifted as (   /* v0245: the war is over, and so are its sieges */
    update public.sieges set status = 'cancelled', resolved_at = now()
     where status = 'pending' and defender_kind = 'guild' and defender_ref = w.defender::text and region = any (w.claims)
       and attacker in (select guild_id from public.war_sides where war_id = w.id and side = 'a' and joined_at is not null)
    returning region)
  select string_agg(r.name, ', ' order by r.name) into msg from lifted l join public.regions r on r.id = l.region;
  if msg is not null then perform public.system_chat(format('The war is over, and the siege of %s is lifted.', msg)); end if;
  win := case p_result$b$);
select pg_temp.patch('public.war_end(bigint,text)',
$a$  if p_result <> 'called_off' and w.opens_at <= now()
     and not exists$a$,
$b$  if p_result <> 'called_off' and w.held_days >= 1   /* v0245: a day of war at least */
     and not exists$b$);

select pg_temp.patch('public.war_enforce(bigint,text)',
$a$  loser := case when side = 'a' then w.defender else w.attacker end;$a$,
$b$  if public.war_battle_live(w.id) then   /* v0245 */
    raise exception 'A battle of this war is being fought: it must end first' using detail = public.err_ev('e_war_battle', '[]'::jsonb);
  end if;
  loser := case when side = 'a' then w.defender else w.attacker end;$b$);

-- Terms that cannot be kept.
create or replace function public.war_terms_can(w public.guild_wars, t jsonb) returns void
language plpgsql stable security definer set search_path = public as $$
declare have bigint; g public.guilds;
begin
  if t is null or t ->> 'payer' is null then return; end if;
  perform public.war_terms(w, t);   -- the land is still theirs
  if (t ->> 'gold')::bigint > 0 then
    select * into g from public.guilds where id = case when t ->> 'payer' = 'a' then w.attacker else w.defender end;
    if g.treasury < (t ->> 'gold')::bigint then
      raise exception 'The treasury of % holds only % gold', g.name, g.treasury
        using detail = public.err_ev('e_war_terms_poor', jsonb_build_array(g.name, g.treasury));
    end if;
  end if;
end $$;
revoke all on function public.war_terms_can(public.guild_wars, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.war_peace(bigint,jsonb)',
$a$  counter := w.peace_from = other;$a$,
$b$  if t ->> 'payer' = (case when w.attacker = m.guild_id then 'a' else 'd' end) then perform public.war_terms_can(w, t); end if;   /* v0245 */
  counter := w.peace_from = other;$b$);

select pg_temp.patch('public.war_peace_answer(bigint,boolean)',
$a$begin
  m := public.guild_require('leader');$a$,
$b$begin
  perform public.war_settle();   /* v0245 */
  m := public.guild_require('leader');$b$);
select pg_temp.patch('public.war_peace_answer(bigint,boolean)',
$a$  if w.status = 'mobilising' then$a$,
$b$  if public.war_battle_live(w.id) then   /* v0245 */
    raise exception 'A battle of this war is being fought: it must end first' using detail = public.err_ev('e_war_battle', '[]'::jsonb);
  end if;
  perform public.war_terms_can(w, w.peace_terms);
  if w.status = 'mobilising' then$b$);
select pg_temp.patch('public.war_peace_answer(bigint,boolean)',
$a$    update public.guild_wars set winner = win where id = w.id;$a$,
$b$    if w.status = 'open' then update public.guild_wars set winner = win where id = w.id; end if;   /* v0245 */$b$);

-- ---------------------------------------------------------------------------- sieges
-- Guilds that fight this defender on the same side as p_guild: its fellow besiegers.
create or replace function public.war_comrades(p_guild uuid, p_defender text) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
begin
  return array(select p_guild union
    select y.guild_id from public.guild_wars w
      join public.war_sides x on x.war_id = w.id and x.guild_id = p_guild and x.side = 'a' and x.joined_at is not null
      join public.war_sides y on y.war_id = w.id and y.side = 'a' and y.joined_at is not null
     where w.status = 'open' and w.defender::text = p_defender);
end $$;

-- When this guild may besiege the land again. A land taken rests for everyone. A guild's land held rests only from
-- those who failed at it (and their comrades), so a friendly guild cannot shield it with empty sieges.
create or replace function public.siege_land_free_at(p_region text, p_guild uuid) returns timestamptz
language plpgsql stable security definer set search_path = public as $$
declare r public.regions; mates uuid[];
begin
  select * into r from public.regions where id = p_region;
  if p_guild is null or r.owner_kind is distinct from 'guild' then return public.siege_land_free_at(p_region); end if;
  mates := public.war_comrades(p_guild, r.owner_ref);
  return (select max(coalesce(resolved_at, ends_at)
                     + case when status = 'failed' then make_interval(hours => public.ct('siege_held_hours')::int)
                            else public.siege_truce() end)
            from public.sieges where region = p_region and (status = 'won' or (status = 'failed' and attacker = any (mates))));
end $$;
revoke all on function public.war_comrades(uuid, text) from public, anon, authenticated;
revoke all on function public.siege_land_free_at(text, uuid) from public, anon, authenticated;

select pg_temp.patch('public.siege_declare(text)',
$a$  last_end := public.siege_land_free_at(r.id) - public.siege_truce();$a$,
$b$  last_end := public.siege_land_free_at(r.id, g.id) - public.siege_truce();$b$);
select pg_temp.patch('public.siege_declare(text)',
$a$                                    and status <> 'cancelled' and declared_at$a$,
$b$                                    and attacker = any (public.war_comrades(g.id, r.owner_ref))   /* v0245 */
                                    and status <> 'cancelled' and declared_at$b$);
select pg_temp.patch('public.siege_state()',
$a$                 select region, public.siege_land_free_at(region) as until
                   from public.sieges where status in ('won', 'failed') group by region
                 having public.siege_land_free_at(region) > now()) x),$a$,
$b$                 select q.region, public.siege_land_free_at(q.region, m.guild_id) as until   /* v0245 */
                   from (select region from public.sieges where status in ('won', 'failed')
                            and coalesce(resolved_at, ends_at) > now() - interval '2 days' group by region) q
                  where public.siege_land_free_at(q.region, m.guild_id) > now()) x),$b$);

-- The guilds whose heroes stand on one side of the battle for a land.
create or replace function public.siege_side_guilds(p_region text, p_guild uuid) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
declare aid bigint := public.guild_alliance(p_guild); out uuid[] := array[p_guild]; crown text;
  held boolean := exists (select 1 from public.regions where id = p_region and owner_kind = 'guild');
begin
  if aid is not null then
    out := out || array(select am.guild_id from public.alliance_members am where am.alliance_id = aid and am.guild_id <> p_guild
                -- In a war between guilds: the allies who answered its call to arms.
                and (not held or exists (select 1 from public.guild_wars w
                       join public.war_sides x on x.war_id = w.id and x.guild_id = p_guild and x.joined_at is not null
                       join public.war_sides y on y.war_id = w.id and y.guild_id = am.guild_id and y.joined_at is not null and y.side = x.side
                      where w.status = 'open' and p_region = any (w.claims)))
              order by am.joined_at);
  end if;
  crown := public.crown_capital_side(p_region);   /* v0244 */
  if crown is not null and exists (select 1 from public.sides where id = crown and royal_guild = p_guild) then
    out := out || array(select id from public.guilds where side = crown and not independent and id <> p_guild and public.guild_alliance(id) is null order by id);
  end if;
  return out;
end $$;
revoke all on function public.siege_side_guilds(text, uuid) from public, anon, authenticated;

create or replace function public.siege_side_heroes(p_region text, p_guild uuid) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
declare out uuid[] := '{}'; g uuid;
begin
  foreach g in array public.siege_side_guilds(p_region, p_guild) loop
    out := out || public.siege_callable(p_region, g);
  end loop;
  return out;
end $$;

-- The siege panel counts the allies too.
select pg_temp.patch('public.siege_field(public.sieges)',
$a$c.id in (select public.siege_heroes(s.region, s.attacker));$a$,
$b$c.id in (select public.siege_heroes(s.region, x) from unnest(public.siege_side_guilds(s.region, s.attacker)) x);$b$);
select pg_temp.patch('public.siege_field(public.sieges)',
$a$c.id in (select public.siege_heroes(s.region, s.defender_ref::uuid));$a$,
$b$c.id in (select public.siege_heroes(s.region, x) from unnest(public.siege_side_guilds(s.region, s.defender_ref::uuid)) x);$b$);

-- Walls broken early with no defender in the land gave the land away on the spot. A guild's land now always waits for
-- the battle at the end of the 30 minutes.
select pg_temp.patch('public.siege_breach(bigint,text)',
$a$  if s.defender_kind <> 'guild' or not exists (select 1 from public.guilds where id::text = s.defender_ref)
     or (jsonb_array_length(f -> 'defenders') = 0 and (f ->> 'soldiers')::int = 0) then$a$,
$b$  if s.defender_kind <> 'guild' or not exists (select 1 from public.guilds where id::text = s.defender_ref) then   /* v0245 */$b$);

-- The war badge and the news stamp of an ally in the war show its sieges too.
create or replace function public.war_my_side(p_siege public.sieges, p_guild uuid) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  if p_siege.attacker = p_guild then return 'a'; end if;
  if p_siege.defender_kind = 'guild' and p_siege.defender_ref = p_guild::text then return 'd'; end if;
  return (select y.side from public.guild_wars w
            join public.war_sides x on x.war_id = w.id and x.guild_id = p_siege.attacker and x.side = 'a' and x.joined_at is not null
            join public.war_sides y on y.war_id = w.id and y.guild_id = p_guild and y.joined_at is not null
           where w.status = 'open' and w.defender::text = p_siege.defender_ref and p_siege.region = any (w.claims) limit 1);
end $$;
revoke all on function public.war_my_side(public.sieges, uuid) from public, anon, authenticated;
select pg_temp.patch('public.war_state()',
$a$                  'attacking', s.attacker = gid,$a$,
$b$                  'attacking', public.war_my_side(s, gid) = 'a',   /* v0245 allies too */$b$);
select pg_temp.patch('public.war_state()',
$a$                where s.status = 'pending' and (s.attacker = gid or (s.defender_kind = 'guild' and s.defender_ref = gid::text))),$a$,
$b$                where s.status = 'pending' and public.war_my_side(s, gid) is not null),$b$);
select pg_temp.patch('public.war_stamp(uuid)',
$a$      where s.status = 'pending' and (s.attacker = gid or (s.defender_kind = 'guild' and s.defender_ref = gid::text))));$a$,
$b$      where s.status = 'pending' and public.war_my_side(s, gid) is not null));   /* v0245 */$b$);

select pg_temp.patch('public.siege_battle(bigint)',
$a$  if cardinality(a) = 0 then$a$,
$b$  if cardinality(a) = 0 and s.garrison_hp > 0 then   /* v0245 the walls still stand */
    update public.sieges set battle = jsonb_build_object('live', true, 'winner', 'd', 'units', '[]'::jsonb, 'rounds', '[]'::jsonb,
           'how', 'No besieger stood on the field when the battle was called.', 'soldiers', sold_n, 'fought_at', now())
     where id = s.id;
    perform public.siege_lost(s.id, 'No besieger stood on the field when the battle was called.');
    return null;
  elsif cardinality(a) = 0 then$b$);

-- ---------------------------------------------------------------------------- statements the API refuses
select pg_temp.patch('public.war_refresh_lands()', $a$  delete from public.war_front_lands;$a$, $b$  delete from public.war_front_lands where true;   /* v0245 */$b$);
select pg_temp.patch('public.lab_live_config(jsonb)', $a$coalesce((p ->> 'chat_gap_hero')::int, chat_gap_hero), 86400));$a$,
  $b$coalesce((p ->> 'chat_gap_hero')::int, chat_gap_hero), 86400)) where true;   /* v0245 */$b$);
do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname = 'lab_say' loop
    perform pg_temp.patch(f, $a$update public.lab_switch set said_global_at = now(); end if;$a$, $b$update public.lab_switch set said_global_at = now() where true; end if;   /* v0245 */$b$);
  end loop;
end $$;

-- ---------------------------------------------------------------------------- Glory and score
create or replace function public.glory_add(p_guild uuid, p_pts numeric, p_enemy uuid) returns numeric
language plpgsql security definer set search_path = public as $$
declare mine int; theirs int; pts numeric := p_pts; s0 int; s1 int; g public.guilds; days interval := make_interval(days => public.ct('glory_enemy_days')::int);
begin
  if p_guild is null or coalesce(p_pts, 0) <= 0 then return 0; end if;
  if p_enemy is not null then
    mine := public.war_side_heroes(p_guild);
    theirs := public.war_side_heroes(p_enemy);
    if theirs * 4 < mine then pts := 0;
    elsif theirs * 2 < mine then pts := pts / 2; end if;
  end if;
  if pts <= 0 then return 0; end if;
  select * into g from public.guilds where id = p_guild for update;
  if g.id is null then return 0; end if;
  if p_enemy is not null and p_pts < public.ct('crown_glory') then   /* v0245: a fallen crown always counts in full */
    delete from public.guild_glory_log where guild_id = g.id and at <= now() - days;
    pts := least(pts, public.ct('glory_enemy_cap')
                      - coalesce((select sum(l.pts) from public.guild_glory_log l where l.guild_id = g.id and l.enemy = p_enemy), 0));
    if pts <= 0 then return 0; end if;
    insert into public.guild_glory_log (guild_id, enemy, pts) select g.id, e.id, pts from public.guilds e where e.id = p_enemy;
  end if;
  s0 := public.guild_stars(g.glory);
  update public.guilds set glory = glory + pts where id = g.id returning * into g;
  s1 := public.guild_stars(g.glory);
  perform public.guild_note(g.id, format('Our guild gains %s Glory.', pts));
  if s1 > s0 then
    perform public.system_chat(format('%s [%s] has risen to %s stars of Glory!', g.name, g.tag, s1));
  end if;
  return pts;
end $$;

select pg_temp.patch('public.war_field_kill(uuid,uuid)',
$a$  perform public.war_score_add(v_war, v_side, 'kill',$a$,
$b$  if (select count(*) from public.war_events where war_id = v_war and side = v_side and kind = 'kill' and data ->> 'loser' = l.name   /* v0245 */
         and at >= date_trunc('day', now())) >= public.ct('war_kill_same') then return; end if;
  perform public.war_score_add(v_war, v_side, 'kill',$b$);
-- ---- Ukrainian (written by scripts/l10n0245/gen.mjs) ----
-- Interface, patch notes and journal lines (40)
with t(k, uk, src) as (values
  ('Days of upkeep in the treasury: {0}.{1}', 'Утримання в скарбниці вистачить на днів: {0}.{1}', 'Days of upkeep in the treasury: {0}.{1}'),
  ('· members: {0} · lands: {1} · Standing {2}', '· учасників: {0} · земель: {1} · Репутація {2}', '· members: {0} · lands: {1} · Standing {2}'),
  ('You are at war with them', 'Ви з ними у війні', 'You are at war with them'),
  ('Guilds of one kingdom cannot go to war with each other', 'Гільдії одного королівства не можуть воювати між собою', 'Guilds of one kingdom cannot go to war with each other'),
  ('<strong>Alliances</strong> are sworn for <strong>7 or 14 days</strong> and hold up to <strong>4 guilds</strong>. If one of the two guilds is already in an alliance, the other joins it until its term ends; two guilds that are both in alliances cannot merge them. When the term ends, the alliance ends and the guilds can swear a new one. Guilds at war with each other cannot swear an alliance or a pact. The founding guild''s leader names the alliance and picks its colour. Leaving takes <strong>24 hours'' notice</strong>, which can be taken back; an alliance left with one guild ends.', '<strong>Союзи</strong> укладають на <strong>7 або 14 днів</strong>, і в них буває до <strong>4 гільдій</strong>. Якщо одна з двох гільдій уже в союзі, інша приєднується до нього до кінця його строку; дві гільдії, що обидві вже в союзах, не можуть їх об’єднати. Коли строк минає, союз закінчується, і гільдії можуть укласти новий. Гільдії, що воюють між собою, не можуть укласти ні союз, ні пакт. Ватажок гільдії-засновниці дає союзу назву й обирає колір. Вихід потребує <strong>попередження за 24 години</strong>, яке можна відкликати; союз, у якому лишилася одна гільдія, закінчується.', '<strong>Alliances</strong> are sworn for <strong>7 or 14 days</strong> and hold up to <strong>4 guilds</strong>. If one of the two guilds is already in an alliance, the other joins it until its term ends; two guilds that are both in alliances cannot merge them. When the term ends, the alliance ends and the guilds can swear a new one. Guilds at war with each other cannot swear an alliance or a pact. The founding guild''s leader names the alliance and picks its colour. Leaving takes <strong>24 hours'' notice</strong>, which can be taken back; an alliance left with one guild ends.'),
  ('<strong>Mobilisation:</strong> until the war opens, allies of both guilds (also a guild that joins the alliance in that time) get a <strong>call to arms</strong> and must accept to fight. The attacker can call the war off before it opens: half the cost back, Standing -5.', '<strong>Мобілізація:</strong> до початку війни союзники обох гільдій (також гільдія, що вступає до союзу в цей час) отримують <strong>заклик до зброї</strong> і мають погодитися, щоб воювати. Нападник може скасувати війну до її початку: половина ціни повертається, Репутація −5.', '<strong>Mobilisation:</strong> until the war opens, allies of both guilds (also a guild that joins the alliance in that time) get a <strong>call to arms</strong> and must accept to fight. The attacker can call the war off before it opens: half the cost back, Standing -5.'),
  ('<strong>Peace</strong> is always an offer the other side must accept; peace before the war opens gives the attacker half the cost back. A war ends by itself after <strong>7 days</strong>. Every ending brings a <strong>72 hour truce</strong>. No peace can be made while a battle for a land is being fought; a siege whose battle has not begun is lifted by the peace, and at the 7 day limit the war waits for the battle of a siege already declared.', '<strong>Мир</strong> — це завжди пропозиція, яку інша сторона має прийняти; мир до початку війни повертає нападнику половину ціни. Війна закінчується сама через <strong>7 днів</strong>. Після будь-якого завершення настає <strong>перемир’я на 72 години</strong>. Поки точиться битва за землю, миру укласти не можна; облогу, битва якої ще не почалася, мир знімає, а на межі 7 днів війна чекає на битву вже оголошеної облоги.', '<strong>Peace</strong> is always an offer the other side must accept; peace before the war opens gives the attacker half the cost back. A war ends by itself after <strong>7 days</strong>. Every ending brings a <strong>72 hour truce</strong>. No peace can be made while a battle for a land is being fought; a siege whose battle has not begun is lifted by the peace, and at the 7 day limit the war waits for the battle of a siege already declared.'),
  ('<strong>War score:</strong> each side of an open war earns points. A claimed land taken in a siege gives the attackers <strong>+40</strong>; a siege beaten off gives the defenders <strong>+25</strong>; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side and 3 a day for the same hero, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.', '<strong>Рахунок війни:</strong> кожна сторона відкритої війни заробляє очки. Заявлена земля, взята в облозі, дає нападникам <strong>+40</strong>; відбита облога дає оборонцям <strong>+25</strong>; наприкінці кожного дня війни оборонці отримують <strong>+5</strong> за кожну заявлену землю, яку ще тримають; кожен ворожий герой, переможений у полі, дає <strong>+1</strong> (щонайбільше 15 на добу для сторони й 3 на добу за того самого героя, нічого за героя на 10 і більше рівнів нижчого за вас). Картка війни показує рахунок і за що його здобуто.', '<strong>War score:</strong> each side of an open war earns points. A claimed land taken in a siege gives the attackers <strong>+40</strong>; a siege beaten off gives the defenders <strong>+25</strong>; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side and 3 a day for the same hero, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.'),
  ('<strong>Peace terms:</strong> a peace offer can carry terms: gold one side pays, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts, refuses, or answers with its own terms. The payer''s treasury must hold the gold, and the paying side the land, when the peace is made. Peace without terms is a draw.', '<strong>Умови миру:</strong> пропозиція миру може містити умови: золото, яке платить одна сторона, одну заявлену землю, яку платник тримає і передає, і пакт на 3 або 7 днів після перемир’я. Інша сторона приймає, відмовляє або відповідає власними умовами. На момент миру в скарбниці платника має бути це золото, а земля має належати його стороні. Мир без умов — це нічия.', '<strong>Peace terms:</strong> a peace offer can carry terms: gold one side pays, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts, refuses, or answers with its own terms. The payer''s treasury must hold the gold, and the paying side the land, when the peace is made. Peace without terms is a draw.'),
  ('<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who kept every claimed land through an open war of at least a day <strong>6</strong>, each ally on the winning side <strong>4</strong>.', '<strong>Слава</strong> — це літопис перемог гільдії: облога, виграна проти гільдії, <strong>3</strong>, відбита облога <strong>2</strong>, взята земля володаря чи корони <strong>1</strong>, виграна війна <strong>10</strong>, оборонці, що втримали всі заявлені землі за відкритої війни тривалістю щонайменше день, <strong>6</strong>, кожен союзник на боці переможців <strong>4</strong>.', '<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who kept every claimed land through an open war of at least a day <strong>6</strong>, each ally on the winning side <strong>4</strong>.'),
  ('No glory in beating the weak: Glory is <strong>halved</strong> when the enemy side has under half your heroes, and <strong>none</strong> is given under a quarter. One enemy guild can bring you at most <strong>30 Glory in 30 days</strong> (the fall of a kingdom is not counted).', 'Немає слави в перемозі над слабким: Слава <strong>удвічі менша</strong>, коли у ворожої сторони менше половини ваших героїв, і <strong>жодної</strong>, коли менше чверті. Одна ворожа гільдія може дати вам щонайбільше <strong>30 Слави за 30 днів</strong> (падіння королівства не рахується).', 'No glory in beating the weak: Glory is <strong>halved</strong> when the enemy side has under half your heroes, and <strong>none</strong> is given under a quarter. One enemy guild can bring you at most <strong>30 Glory in 30 days</strong> (the fall of a kingdom is not counted).'),
  ('<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours. A land that held is safe from the same side for 12, and a guild can face at most 2 sieges a day from one side of a war.', '<strong>Обмеження:</strong> гільдія веде одну облогу за раз. Земля, що змінила власника, у безпеці 24 години. Земля, що встояла, 12 годин у безпеці від тієї самої сторони, і одна сторона війни може облягати гільдію щонайбільше 2 рази на добу.', '<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours. A land that held is safe from the same side for 12, and a guild can face at most 2 sieges a day from one side of a war.'),
  ('land is decided in a field battle at minute 30 of the siege, if any member of the holding guild (or of its alliance) stands in the land, or any of its buildings has soldiers. Otherwise it falls to the besiegers at that minute, never sooner.', 'земля вирішується в польовій битві на 30-й хвилині облоги, якщо на землі є хтось із гільдії-власника (або її союзу) чи в будь-якій її будівлі є солдати. Інакше вона дістається облягачам саме цієї хвилини, не раніше.', 'land is decided in a field battle at minute 30 of the siege, if any member of the holding guild (or of its alliance) stands in the land, or any of its buildings has soldiers. Otherwise it falls to the besiegers at that minute, never sooner.'),
  ('<strong>Who fights.</strong> Besiegers: every member of the besieging guild and of its alliance standing anywhere in the land with at least 1 HP. Defenders: every member of the holding guild and of its alliance standing in the land, plus the <strong>regional garrison</strong>: the soldiers of every building in the whole land, each building as one <strong>company</strong>. In a war, only the allies whose guild <strong>answered the call to arms</strong> fight. Heroes on Auto-Battle, Group Auto-Battle or gathering there are called to the field (those runs stop). Heroes on the road, at a workbench or in another fight are left out.', '<strong>Хто б’ється.</strong> Облягачі: кожен член гільдії-облягача та її союзу, що стоїть будь-де на цій землі й має хоча б 1 ОЗ. Оборонці: кожен член гільдії-власника та її союзу на цій землі, а також <strong>регіональний гарнізон</strong>: солдати кожної будівлі на всій землі, кожна будівля як одна <strong>рота</strong>. У війні б’ються лише ті союзники, чия гільдія <strong>відгукнулася на заклик до зброї</strong>. Героїв в автобою, груповому автобою чи на збиранні там кличуть на поле (ці заняття зупиняються). Герої в дорозі, за верстатом чи в іншому бою не беруть участі.', '<strong>Who fights.</strong> Besiegers: every member of the besieging guild and of its alliance standing anywhere in the land with at least 1 HP. Defenders: every member of the holding guild and of its alliance standing in the land, plus the <strong>regional garrison</strong>: the soldiers of every building in the whole land, each building as one <strong>company</strong>. In a war, only the allies whose guild <strong>answered the call to arms</strong> fight. Heroes on Auto-Battle, Group Auto-Battle or gathering there are called to the field (those runs stop). Heroes on the road, at a workbench or in another fight are left out.'),
  ('<strong>Who wins.</strong> The side with someone left standing. After 120 rounds (duels in the ring stop at 30), the side with the larger share of its HP left holds the field. A draw means the defenders hold. If no besieger stands in the land when the muster ends, the defenders win; if nobody defends, the land falls.', '<strong>Хто перемагає.</strong> Бік, у якого хтось лишився на ногах. Після 120 раундів (поєдинки на арені закінчуються на 30) поле тримає бік, у якого лишилася більша частка здоров’я. Нічия означає, що захисники встояли. Якщо після збору в землі немає жодного облягача, перемагають захисники; якщо ніхто не захищає, земля падає.', '<strong>Who wins.</strong> The side with someone left standing. After 120 rounds (duels in the ring stop at 30), the side with the larger share of its HP left holds the field. A draw means the defenders hold. If no besieger stands in the land when the muster ends, the defenders win; if nobody defends, the land falls.'),
  ('Our ally is attacking this land.', 'Наш союзник нападає на цю землю.', 'Our ally is attacking this land.'),
  ('Our ally is defending this land.', 'Наш союзник захищає цю землю.', 'Our ally is defending this land.'),
  ('{0} Be in {1} when the countdown ends: you fight in the battle beside them.', '{0} Будьте в землі {1}, коли закінчиться відлік: ви битиметеся поруч із ним.', '{0} Be in {1} when the countdown ends: you fight in the battle beside them.'),
  ('The battle for the land', 'Битва за землю', 'The battle for the land'),
  ('Everyone of both sides standing in {0} when the countdown ends is called to a live, hand-played battle (30 seconds a turn). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.', 'Кожен з обох сторін, хто стоїть у {0}, коли закінчиться відлік, іде в живу битву, яку ведуть вручну (30 секунд на хід). Ті, кого немає, б’ються інстинктивно, доки не повернуться. Наймати нових солдатів більше не можна.', 'Everyone of both sides standing in {0} when the countdown ends is called to a live, hand-played battle (30 seconds a turn). Heroes who are away fight on instinct until they come back. No more soldiers can be hired.'),
  ('soldiers in {0} {1}. In a battle for the land they all fight beside you.', 'солдатів у {0} {1}. У битві за землю всі вони б’ються поруч із вами.', 'soldiers in {0} {1}. In a battle for the land they all fight beside you.'),
  ('Your guild needs an open war that claims this land', 'Вашій гільдії потрібна відкрита війна, що претендує на цю землю', 'Your guild needs an open war that claims this land'),
  ('The paying side''s treasury must hold the gold when the peace is made. Only a claimed land it holds can be handed over.', 'На момент миру золото має бути в скарбниці сторони, що платить. Передати можна лише заявлену землю, яку вона тримає.', 'The paying side''s treasury must hold the gold when the peace is made. Only a claimed land it holds can be handed over.'),
  ('War and kingdoms: the big check', 'Війни й королівства: велика перевірка', 'War and kingdoms: the big check'),
  ('The war, siege and kingdom rules of the last nine updates were played through from start to end and corrected. These are the changes you may notice.', 'Правила війн, облог і королівств з останніх дев’яти оновлень пройдено в грі від початку до кінця й виправлено. Ось зміни, які ви можете помітити.', 'The war, siege and kingdom rules of the last nine updates were played through from start to end and corrected. These are the changes you may notice.'),
  ('Allies: a guild that joins an alliance while a war is still mobilising now gets the call to arms too. In a war only the allies who answered the call fight in its battles, on either side, and they now see the siege, its countdown and their part in it.', 'Союзники: гільдія, що вступає до союзу, поки війна ще мобілізується, тепер теж отримує заклик до зброї. У війні б’ються лише ті союзники, що відгукнулися на заклик, на будь-якому боці, і тепер вони бачать облогу, її відлік і свою роль у ній.', 'Allies: a guild that joins an alliance while a war is still mobilising now gets the call to arms too. In a war only the allies who answered the call fight in its battles, on either side, and they now see the siege, its countdown and their part in it.'),
  ('Guilds at war with each other can no longer swear a pact or an alliance, and a guild cannot join the kingdom of a guild it is fighting.', 'Гільдії, що воюють між собою, більше не можуть укласти пакт чи союз, а гільдія не може приєднатися до королівства гільдії, з якою воює.', 'Guilds at war with each other can no longer swear a pact or an alliance, and a guild cannot join the kingdom of a guild it is fighting.'),
  ('Peace: the paying side must really hold the gold and the land it promises when the peace is made. No peace can be made in the middle of a battle for a land; a siege whose battle has not begun is lifted by it. At the 7 day limit a war waits for the battle of a siege already declared.', 'Мир: на момент його укладення сторона, що платить, справді має мати обіцяне золото й землю. Посеред битви за землю миру укласти не можна; облогу, битва якої ще не почалася, мир знімає. На межі 7 днів війна чекає на битву вже оголошеної облоги.', 'Peace: the paying side must really hold the gold and the land it promises when the peace is made. No peace can be made in the middle of a battle for a land; a siege whose battle has not begun is lifted by it. At the 7 day limit a war waits for the battle of a siege already declared.'),
  ('Sieges: an undefended guild land falls only when the 30 minutes run out, even if its walls are broken sooner, so its defenders always have the full half hour. The limit of 2 sieges a day and the 12 hours of rest after a siege that failed now count for each side of a war, so a friendly guild can no longer use them up to shield a land.', 'Облоги: незахищена земля гільдії падає лише тоді, коли спливуть 30 хвилин, навіть якщо стіни зруйновано раніше, тож оборонці завжди мають повні пів години. Межа у 2 облоги на добу та 12 годин спокою після невдалої облоги тепер рахуються окремо для кожної сторони війни, тож дружня гільдія більше не може вичерпати їх, щоб прикрити землю.', 'Sieges: an undefended guild land falls only when the 30 minutes run out, even if its walls are broken sooner, so its defenders always have the full half hour. The limit of 2 sieges a day and the 12 hours of rest after a siege that failed now count for each side of a war, so a friendly guild can no longer use them up to shield a land.'),
  ('Glory: at most 30 Glory from the same enemy guild in 30 days, the 6 Glory for holding every claimed land needs a war of at least a day, and the same hero counts for the war score at most 3 times a day.', 'Слава: щонайбільше 30 Слави від тієї самої ворожої гільдії за 30 днів, 6 Слави за втримання всіх заявлених земель дають лише за війну тривалістю щонайменше день, а той самий герой іде до рахунку війни не більше 3 разів на добу.', 'Glory: at most 30 Glory from the same enemy guild in 30 days, the 6 Glory for holding every claimed land needs a war of at least a day, and the same hero counts for the war score at most 3 times a day.'),
  ('Fixed: giving up the crown failed with an error, and so would taking in or losing a vassal.', 'Виправлено: зречення корони завершувалося помилкою, і так само завершилося б прийняття чи втрата васала.', 'Fixed: giving up the crown failed with an error, and so would taking in or losing a vassal.'),
  ('Fixed: in the battle for a land on a computer the picture covered the title and the turn clock. On phones the siege buttons now come before the explanation. The war badge opens the Guild tab right at Diplomacy.', 'Виправлено: у битві за землю на комп’ютері картинка закривала заголовок і годинник ходів. На телефонах кнопки облоги тепер стоять перед поясненням. Значок війни відкриває вкладку Гільдії одразу на Дипломатії.', 'Fixed: in the battle for a land on a computer the picture covered the title and the turn clock. On phones the siege buttons now come before the explanation. The war badge opens the Guild tab right at Diplomacy.'),
  ('No besieger stood on the field when the battle was called.', 'Коли покликали до битви, на полі не було жодного облягача.', 'No besieger stood on the field when the battle was called.'),
  ('The war is over, and the siege of {0} is lifted.', 'Війну закінчено, і облогу {0} знято.', 'The war is over, and the siege of {0} is lifted.'),
  ('Alliance offered to {0}.', 'Союз запропоновано: {0}.', 'Alliance offered to {0}.'),
  ('Pact offered to {0}.', 'Пакт запропоновано: {0}.', 'Pact offered to {0}.'),
  ('Accepted.', 'Прийнято.', 'Accepted.'),
  ('Turned down.', 'Відхилено.', 'Turned down.'),
  ('Offer withdrawn.', 'Пропозицію відкликано.', 'Offer withdrawn.'),
  ('Alliance renamed.', 'Союз перейменовано.', 'Alliance renamed.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_diplo_war_ally', 'Гільдії, що воюють між собою, не можуть бути союзниками ({0})', 'Guilds at war with each other cannot be allies ({0})'),
  ('e_war_battle', 'Точиться битва цієї війни: спершу вона має закінчитися', 'A battle of this war is being fought: it must end first'),
  ('e_war_terms_poor', 'У скарбниці {0} лише {1} золота', 'The treasury of {0} holds only {1} gold')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
