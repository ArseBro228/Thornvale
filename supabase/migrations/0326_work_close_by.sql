-- Work close to where the hero is.
--
--   1. The Royal Court counts the monster a hero fights: by hand, in a party, on Auto-Battle and in the fights worked out while the
--      hero was away. A heap of gear taken apart in one press counts every piece.
--   2. The Court offers only what can be done at the hero's level, and the envoys of all crowns keep a hall in the cities that have an
--      embassy and no Court.
--   3. The board of bounties hangs in every village too.
--   4. The crown's post: until level 15 a sworn hero without a horse travels the long roads at a horse's pace.
--   5. Iron, oak and bloodmoss two minutes from every capital, and the places of the higher tiers that were missing.
--   6. Who waits by the road looks at the hero's level.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. What the Court counts
-- ------------------------------------------------------------------------------------------------

-- kill_credit() gets what fell beside the monster that was fought (packmates, helpers); the monster itself is told to the Court here.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$  perform public.kill_credit(c.id, kq, b.monster_id);$a$,
$b$  perform public.kill_credit(c.id, kq, b.monster_id);
  if b.status = 'won' then perform public.court_kills(c.id, jsonb_build_object(b.monster_id, 1)); end if;   /* v0326 */$b$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
$a$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */$a$,
$b$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */
      if r.won > 0 then perform public.court_kills(cid, jsonb_build_object(r.m, r.won)); end if;   /* v0326 */$b$);

-- Every piece of a heap counts, and a single piece once.
select pg_temp.patch('public.dismantle_items(bigint[])'::regprocedure,
$a$perform public.quest_do(cid, 'dismantle');$a$,
$b$perform public.quest_do(cid, 'dismantle', (res ->> 'items')::int);   /* v0326 */$b$);
select pg_temp.patch('public.dismantle_item(bigint)'::regprocedure,
$a$perform public.quest_do(cid, 'dismantle');$a$,
$b$/* v0326: dismantle_items() has counted the piece */$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Tasks that can be done, and halls of the envoys
-- ------------------------------------------------------------------------------------------------

insert into public.combat_tune (key, val) values ('court_free_from', 41) on conflict (key) do nothing;   -- from this level on, lands without a crown count like the own ones

-- 'dungeon' = offered only when one lies within reach
alter table public.court_tasks add column if not exists needs text;
update public.court_tasks set needs = 'dungeon' where act in ('guardian', 'dungeon_bottom') and needs is null;
update public.court_tasks set intro = intro || ' From level 41 on, lands without a crown count too.' where act = 'hunt_home' and intro not like '%lands without a crown%';

-- What the Court offers today: the tasks of the hero's level, a dungeon only from the first one on that the hero may walk to without a
-- writ (in an own land; a crown without dungeons looks at the lands that are nobody's). What was taken today stays on the list.
create or replace function public.court_offers(cid uuid) returns setof public.court_tasks
language plpgsql stable security definer set search_path to 'public' as $function$
declare lvl int; sd text; deep int;
begin
  select level, side into lvl, sd from public.characters where id = cid;
  lvl := coalesce(lvl, 1);
  select coalesce(min(d.min_level) filter (where r.side = sd), min(d.min_level) filter (where r.side is null and not public.on_isle(r.id)), 1) into deep
    from public.dungeons d join public.regions r on r.id = d.region where r.open;
  return query
  select (t).* from (
    select t, row_number() over (partition by t.period order by (cc.task_id is null), md5(cid::text || public.court_key(t.period)::text || t.id)) as n
      from public.court_tasks t
      left join public.character_court cc on cc.character_id = cid and cc.task_id = t.id and cc.pkey = public.court_key(t.period)
     where cc.task_id is not null or (t.min_level <= lvl and (t.needs is distinct from 'dungeon' or lvl >= deep))
  ) x where x.n <= public.court_offer_count((x.t).period)
  order by (x.t).sort;
end $function$;

select pg_temp.patch('public.court_kills(uuid, jsonb)'::regprocedure,
$a$filter (where r.side = c.side and m.level >= c.level - 5)$a$,
$b$filter (where (r.side = c.side or (r.side is null and c.level >= public.ct('court_free_from'))) and m.level >= c.level - 5)$b$);

-- One hall in each city that has an embassy and no Court. The envoy of every crown sits there, so it serves whoever is sworn to a side.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select s.city || '_envoys', s.city, 'Envoys'' hall', 'court', 'envoys', 'town', 3, -7,
       'Seven desks, seven inkwells and one stove. The envoy of every crown gives out tasks here and settles them, for those who are too far from home.', 3
  from public.city_spots s
 where s.kind = 'embassy' and not exists (select 1 from public.city_spots x where x.city = s.city and x.kind = 'court')
on conflict (id) do nothing;

-- The Court is served in the own capital and in every hall of the envoys.
select pg_temp.patch('public.court_require()'::regprocedure,
$a$  select * into s from public.city_spots where kind = 'court' and npc = c.side limit 1;$a$,
$b$  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  select * into s from public.city_spots x   /* v0326: the hall of the envoys the hero stands in, else the side's own Court */
   where x.kind = 'court' and (x.npc = c.side or (x.npc = 'envoys' and x.id = c.city_spot and x.city = c.location))
   order by (x.npc = 'envoys') desc limit 1;$b$);
select pg_temp.patch('public.court_require()'::regprocedure,
$a$return public.city_require('court', c.side);$a$, $b$return public.city_require('court', s.npc);$b$);
select pg_temp.patch('public.court_state()'::regprocedure,
$a$    'here', s.id is not null and c.city_spot = s.id and c.location = s.city,$a$,
$b$    'here', exists (select 1 from public.city_spots h where h.id = c.city_spot and h.city = c.location and h.kind = 'court' and h.npc in (c.side, 'envoys')),   /* v0326 */$b$);
-- The Crown's seal stays in the capital.
select pg_temp.patch('public.charter_unlock(text)'::regprocedure,
$a$  c := public.court_require();$a$,
$b$  c := public.court_require();
  if not exists (select 1 from public.city_spots s where s.id = c.city_spot and s.npc = c.side) then   /* v0326 */
    raise exception 'The envoys keep no seal. A charter is unlocked at the Court of your own capital' using detail = public.err_ev('e_charter_at_home', '[]'::jsonb);
  end if;$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. The board of bounties hangs in every village
-- ------------------------------------------------------------------------------------------------

-- A village, hamlet or town with a trade post has the board of a city: the same notices, the same pay, the same limits. The hero stands
-- still there, as in a city.
select pg_temp.patch('public.quest_giver_require(public.quests)'::regprocedure,
$a$  if p.npc is null then
    return public.city_require($a$,
$b$  if p.npc is null then
    if q.npc = 'board' then   /* v0326 */
      c := public.my_hero();
      if c.id is not null and not exists (select 1 from public.zones z where z.id = c.location and z.city) then
        if not exists (select 1 from public.zones z where z.id = c.location and z.trade is not null) then
          raise exception 'You need to be in a city or a village for that' using detail = public.err_ev('e_need_board', '[]'::jsonb);
        end if;
        if c.action is not null then raise exception '%', public.busy_why(c); end if;
        return c;
      end if;
    end if;
    return public.city_require($b$);

-- A hamlet of Valdremar had the name of the enemy kingdom.
update public.zones set name = 'Duskmoor End' where id = 'v_kl_heathley' and name = 'Duskmere';

-- ------------------------------------------------------------------------------------------------
-- 4. The crown's post
-- ------------------------------------------------------------------------------------------------

insert into public.combat_tune (key, val) values ('post_level', 15), ('post_speed', 0.75) on conflict (key) do nothing;   -- as fast as a Hill Pony

-- Who rides the post: sworn to a side, not above the level, no horse worn, no load of trade goods. (src/lib/types.ts: postMul)
create or replace function public.post_ride(cid uuid) returns boolean
language plpgsql stable security definer set search_path to 'public' as $function$
declare c record;
begin
  select side, level into c from public.characters where id = cid;
  return c.side is not null and c.level <= public.ct('post_level') and public.pack_drag(cid) <= 1 and public.mount_bonus(cid) = 0 and not public.trade_loaded(cid);
end $function$;
revoke execute on function public.post_ride(uuid) from public, anon, authenticated;

create or replace function public.mount_road_speed(cid uuid) returns numeric
language plpgsql stable security definer set search_path to 'public' as $function$
declare drag numeric := public.pack_drag(cid);
begin
  if drag > 1 then return 1 - drag; end if;
  return 1 - 1 / (1 + public.mount_road_mult() * case when public.post_ride(cid) then public.ct('post_speed') else public.mount_bonus(cid) end);
end $function$;

-- The last ride is said once, at the level after it.
select pg_temp.patch('public.give_xp(uuid, integer)'::regprocedure,
$a$  if (select level from public.characters where id = cid) > lv0 then perform public.quest_state_check(cid); end if;$a$,
$b$  if (select level from public.characters where id = cid) > lv0 then
    if public.ct('post_level') between lv0 and lv0 + r - 1 and public.mount_bonus(cid) = 0 and exists (select 1 from public.characters where id = cid and side is not null) then   /* v0326 */
      perform public.write_log(cid, 'info', 'The post rider takes the reins back. "Buy your own," he says, not unkindly.');
    end if;
    perform public.quest_state_check(cid);
  end if;$b$);

-- ------------------------------------------------------------------------------------------------
-- 6. Who waits by the road
-- ------------------------------------------------------------------------------------------------

insert into public.combat_tune (key, val) values ('ambush_over', 3), ('ambush_calm_level', 20) on conflict (key) do nothing;

-- One of the two lands the road joins, first of all one not far above the hero. Where there is none, nobody troubles a hero below level 20.
drop function if exists public.road_ambusher(text, text);
create or replace function public.road_ambusher(p_a text, p_b text, p_level int) returns text
language plpgsql security definer set search_path to 'public' as $function$
declare m record; top numeric := p_level + public.ct('ambush_over');
begin
  select mo.id, mo.level into m from public.monsters mo join public.zones z on z.id = mo.zone_id
   where z.region in (p_a, p_b) and not coalesce(z.city, false) and mo.kind <> 'boss' and cardinality(mo.tricks) = 0
     and mo.id not like 'guard\_%'
   order by (mo.level <= top) desc, (mo.kind = 'aggressive') desc, public.rnd() limit 1;
  if m.level > top and p_level < public.ct('ambush_calm_level') then return null; end if;
  return m.id;
end $function$;
revoke execute on function public.road_ambusher(text, text, int) from public, anon, authenticated;
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)'::regprocedure,
$a$mon := public.road_ambusher(cur, r.id); end if;$a$, $b$mon := public.road_ambusher(cur, r.id, c.level); end if;$b$);
