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
--   7. Two heroes of one party may try their strength against each other.
--   8. The weather map says how the season and the weather stretch a road, so that the map names the time a road will take.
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
declare lvl int; sd text; deep int; today date := public.court_key('daily'); this_week date := public.court_key('weekly');
begin
  select level, side into lvl, sd from public.characters where id = cid;
  lvl := coalesce(lvl, 1);
  select min(d.min_level) into deep from public.dungeons d join public.regions r on r.id = d.region where r.open and r.side = sd;
  if deep is null then
    select coalesce(min(d.min_level), 1) into deep from public.dungeons d join public.regions r on r.id = d.region where r.open and r.side is null and not public.on_isle(r.id);
  end if;
  return query
  select (t).* from (
    select t, row_number() over (partition by t.period order by (cc.task_id is null), md5(cid::text || k.day::text || t.id)) as n
      from public.court_tasks t cross join lateral (select case t.period when 'weekly' then this_week else today end as day) k
      left join public.character_court cc on cc.character_id = cid and cc.task_id = t.id and cc.pkey = k.day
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

-- Who rides the post: sworn to a side, not above the level, no horse worn, no load of trade goods. (src/lib/types.ts: postRide)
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
-- 5. What grows near the cities
-- ------------------------------------------------------------------------------------------------

-- From every side's cities each of ore, wood and herbs up to tier 7 lies within an hour on foot, in an own land or one that is nobody's
-- (tests/db/work_close_by.test.mjs). All of them are wild sites like the others: something of the hunting place beside them roams there.
drop table if exists pg_temp.new_sites;
create temp table new_sites (id text, land text, beside text, secs int, name text, kind text, tier int, lvl int, sort int, blurb text);
insert into new_sites values
  -- tier 2 by every capital, behind its hunting place
  ('g2_mine_aurelis', 'aurelis_land', 'hh_aurelis', 60, 'The Aurelis Iron Cut', 'mine', 2, 6, 5601, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_aurelis', 'aurelis_land', 'hh_aurelis', 60, 'The Aurelis Oak Stand', 'forest', 2, 6, 5602, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_aurelis', 'aurelis_land', 'hh_aurelis', 60, 'The Aurelis Bloodmoss Bank', 'herbs', 2, 6, 5603, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_ashcross', 'ashcross_land', 'hh_ashcross', 60, 'The Ashcross Iron Cut', 'mine', 2, 6, 5604, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_ashcross', 'ashcross_land', 'hh_ashcross', 60, 'The Ashcross Oak Stand', 'forest', 2, 6, 5605, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_ashcross', 'ashcross_land', 'hh_ashcross', 60, 'The Ashcross Bloodmoss Bank', 'herbs', 2, 6, 5606, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_crownwatch', 'crownwatch_land', 'hh_crownwatch', 60, 'The Crownwatch Iron Cut', 'mine', 2, 6, 5607, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_crownwatch', 'crownwatch_land', 'hh_crownwatch', 60, 'The Crownwatch Oak Stand', 'forest', 2, 6, 5608, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_crownwatch', 'crownwatch_land', 'hh_crownwatch', 60, 'The Crownwatch Bloodmoss Bank', 'herbs', 2, 6, 5609, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_emberdeep', 'emberdeep_land', 'hh_emberdeep', 60, 'The Emberdeep Iron Cut', 'mine', 2, 6, 5610, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_emberdeep', 'emberdeep_land', 'hh_emberdeep', 60, 'The Emberdeep Oak Stand', 'forest', 2, 6, 5611, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_emberdeep', 'emberdeep_land', 'hh_emberdeep', 60, 'The Emberdeep Bloodmoss Bank', 'herbs', 2, 6, 5612, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_lirethal', 'lirethal_land', 'hh_lirethal', 60, 'The Lirethal Iron Cut', 'mine', 2, 6, 5613, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_lirethal', 'lirethal_land', 'hh_lirethal', 60, 'The Lirethal Oak Stand', 'forest', 2, 6, 5614, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_lirethal', 'lirethal_land', 'hh_lirethal', 60, 'The Lirethal Bloodmoss Bank', 'herbs', 2, 6, 5615, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_saltgrave', 'saltgrave_land', 'hh_saltgrave', 60, 'The Saltgrave Iron Cut', 'mine', 2, 6, 5616, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_saltgrave', 'saltgrave_land', 'hh_saltgrave', 60, 'The Saltgrave Oak Stand', 'forest', 2, 6, 5617, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_saltgrave', 'saltgrave_land', 'hh_saltgrave', 60, 'The Saltgrave Bloodmoss Bank', 'herbs', 2, 6, 5618, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('g2_mine_skarnhold', 'skarnhold_land', 'hh_skarnhold', 60, 'The Skarnhold Iron Cut', 'mine', 2, 6, 5619, 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('g2_forest_skarnhold', 'skarnhold_land', 'hh_skarnhold', 60, 'The Skarnhold Oak Stand', 'forest', 2, 6, 5620, 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('g2_herbs_skarnhold', 'skarnhold_land', 'hh_skarnhold', 60, 'The Skarnhold Bloodmoss Bank', 'herbs', 2, 6, 5621, 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  -- tiers 3 to 7 under Ashcross: the city has no other land of these levels
  ('g3_mine_ashcross', 'ashcross_land', 'hh_ash_cellars', 60, 'The Silver Drain', 'mine', 3, 11, 5622, 'Every toll that was ever paid lost a little silver down this drain. Bring a pickaxe.'),
  ('g3_forest_ashcross', 'ashcross_land', 'hh_ash_cellars', 60, 'The Ashwood Stacks', 'forest', 3, 11, 5623, 'Ash trunks, taken as toll and never fetched. They have been drying for a hundred years. Bring a woodaxe.'),
  ('g3_herbs_ashcross', 'ashcross_land', 'hh_ash_cellars', 60, 'The Lily Cistern', 'herbs', 3, 11, 5624, 'Fen lilies on black water, under a grating where a little light falls in. Bring a sickle.'),
  ('g4_mine_ashcross', 'ashcross_land', 'hh_ash_glass', 60, 'The Blackiron Beds', 'mine', 4, 16, 5625, 'The gardeners dug for roses and struck blackiron. They planted around it. Bring a pickaxe.'),
  ('g4_forest_ashcross', 'ashcross_land', 'hh_ash_glass', 60, 'The Yew Maze', 'forest', 4, 16, 5626, 'A maze of yew, cut by somebody who did not want visitors to find the way out. Bring a woodaxe.'),
  ('g4_herbs_ashcross', 'ashcross_land', 'hh_ash_glass', 60, 'The Ashbloom Border', 'herbs', 4, 16, 5627, 'The one bed that nobody had to plant. It came up after the last fire. Bring a sickle.'),
  ('g5_mine_ashcross', 'ashcross_land', 'hh_ash_stair', 60, 'The Starsilver Landing', 'mine', 5, 22, 5628, 'The stair is cut through a vein of starsilver. Whoever cut it was in a hurry to get down. Bring a pickaxe.'),
  ('g5_forest_ashcross', 'ashcross_land', 'hh_ash_stair', 60, 'The Ironwood Props', 'forest', 5, 22, 5629, 'Ironwood props hold up the old galleries. Take the ones that hold up nothing. Bring a woodaxe.'),
  ('g5_herbs_ashcross', 'ashcross_land', 'hh_ash_stair', 60, 'The Cold Steps', 'herbs', 5, 22, 5630, 'A draught comes up from below and never stops. Frostleaf likes it. Bring a sickle.'),
  ('g6_mine_ashcross', 'ashcross_land', 'hh_ash_stair', 90, 'The Emberite Gallery', 'mine', 6, 26, 5631, 'The rock is warm here, and it glows where you hit it. Bring a pickaxe.'),
  ('g6_forest_ashcross', 'ashcross_land', 'hh_ash_stair', 90, 'The Emberpine Roots', 'forest', 6, 26, 5632, 'The pines stand on the edge of the crater. Their roots come down this far, as thick as barrels. Bring a woodaxe.'),
  ('g6_herbs_ashcross', 'ashcross_land', 'hh_ash_stair', 90, 'The Stormroot Crack', 'herbs', 6, 26, 5633, 'The air smells of thunder, and so does the root. Bring a sickle.'),
  ('g7_mine_ashcross', 'ashcross_land', 'hh_ash_stair', 120, 'The Thornheart Shaft', 'mine', 7, 30, 5634, 'The last lamp hangs here. Below it, the ore has a pulse. Bring a pickaxe.'),
  ('g7_forest_ashcross', 'ashcross_land', 'hh_ash_stair', 120, 'The Elderthorn Knot', 'forest', 7, 30, 5635, 'Old thorn has come up through the stair and closed it. Nobody minds if you cut some away. Bring a woodaxe.'),
  ('g7_herbs_ashcross', 'ashcross_land', 'hh_ash_stair', 120, 'The Thornrose Ledge', 'herbs', 7, 30, 5636, 'Roses, this deep down. Do not ask what they drink. Bring a sickle.'),
  -- two cities that have no land of the right level near them
  ('g5_mine_mosshithe', 'kl_bracken_old_groves', 'kp_bracken_old_groves', 75, 'The Mosshithe Starsilver Vein', 'mine', 5, 24, 5637, 'It runs under the roots of the old grove. The trees do not mind, as long as you are quick. Bring a pickaxe.'),
  ('g5_forest_mosshithe', 'kl_bracken_old_groves', 'kp_bracken_old_groves', 75, 'The Mosshithe Ironwood Stand', 'forest', 5, 24, 5638, 'These trees ruin axes. The shipwrights of Mosshithe pay in advance and do not ask how long it takes. Bring a woodaxe.'),
  ('g5_herbs_mosshithe', 'kl_bracken_old_groves', 'kp_bracken_old_groves', 75, 'The Mosshithe Frostleaf Hollow', 'herbs', 5, 24, 5639, 'A hollow the cold never leaves, not even in summer. Bring a sickle.'),
  ('g6_mine_liontomb', 'kl_liontomb', 'kp_liontomb', 75, 'The Liontomb Emberite Shaft', 'mine', 6, 25, 5640, 'The tomb goes deeper than the lions. Down here the rock glows where you hit it. Bring a pickaxe.'),
  ('g6_forest_liontomb', 'kl_liontomb', 'kp_liontomb', 75, 'The Liontomb Emberpines', 'forest', 6, 25, 5641, 'Planted round the tomb of a king, so that he would have shade. He has it. Bring a woodaxe.'),
  ('g6_herbs_liontomb', 'kl_liontomb', 'kp_liontomb', 75, 'The Liontomb Stormroot Bed', 'herbs', 6, 25, 5642, 'It smells of thunder, in a land where it never rains. Bring a sickle.'),
  -- single woods and glades, in own lands of the level that had a mine already
  ('g_herbs_kl_palestrand', 'kl_palestrand', 'kp_palestrand', 75, 'Palestrand Herb Glade', 'herbs', 3, 11, 5643, 'Herbs grow thick here between the thorns. Bring a sickle.'),
  ('g_forest_kl_lantern_mistmoors', 'kl_lantern_mistmoors', 'kp_lantern_mistmoors', 75, 'Lantern Mistmoors Timberwood', 'forest', 5, 22, 5644, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_drownmist', 'kl_drownmist', 'kp_drownmist', 75, 'Drownmist Timberwood', 'forest', 6, 26, 5645, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_mournblight', 'kl_mournblight', 'kp_mournblight', 75, 'Mournblight Timberwood', 'forest', 7, 30, 5646, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_herbs_kl_sleet_crags', 'kl_sleet_crags', 'kp_sleet_crags', 75, 'Sleet Crags Herb Glade', 'herbs', 4, 17, 5647, 'Herbs grow thick here between the thorns. Bring a sickle.'),
  ('g_herbs_kl_skaldhaug', 'kl_skaldhaug', 'kp_skaldhaug', 75, 'Skaldhaug Herb Glade', 'herbs', 5, 20, 5648, 'Herbs grow thick here between the thorns. Bring a sickle.'),
  ('g_forest_kl_brightdune', 'kl_brightdune', 'kp_brightdune', 75, 'Brightdune Timberwood', 'forest', 3, 12, 5649, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_brassmirage', 'kl_brassmirage', 'kp_brassmirage', 75, 'Brassmirage Timberwood', 'forest', 7, 30, 5650, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_ivy_glimmerwood', 'kl_ivy_glimmerwood', 'kp_ivy_glimmerwood', 75, 'Ivy Glimmerwood Timberwood', 'forest', 3, 11, 5651, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_witchwood', 'witchwood', 'witchwood_place', 75, 'Witchwood Timberwood', 'forest', 4, 15, 5652, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_sorrelroot', 'kl_sorrelroot', 'kp_sorrelroot', 75, 'Sorrelroot Timberwood', 'forest', 5, 20, 5653, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_bracken_old_groves', 'kl_bracken_old_groves', 'kp_bracken_old_groves', 75, 'Bracken Old Groves Timberwood', 'forest', 6, 25, 5654, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_elder_old_groves', 'kl_elder_old_groves', 'kp_elder_old_groves', 75, 'Elder Old Groves Timberwood', 'forest', 7, 32, 5655, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_forest_kl_yewgloam', 'kl_yewgloam', 'kp_yewgloam', 75, 'Yewgloam Timberwood', 'forest', 8, 36, 5656, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_herbs_kl_stagtower', 'kl_stagtower', 'kp_stagtower', 75, 'Stagtower Herb Glade', 'herbs', 4, 16, 5657, 'Herbs grow thick here between the thorns. Bring a sickle.'),
  ('g_forest_kl_grey_battlefields', 'kl_grey_battlefields', 'kp_grey_battlefields', 75, 'Grey Battlefields Timberwood', 'forest', 5, 20, 5658, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_herbs_cinder_plain', 'cinder_plain', 'cinder_plain_place', 75, 'Cinder Plain Herb Glade', 'herbs', 4, 16, 5659, 'Herbs grow thick here between the thorns. Bring a sickle.'),
  ('g_forest_khans_road', 'khans_road', 'khans_road_place', 75, 'Khan''s Road Timberwood', 'forest', 5, 22, 5660, 'Tall timber, good for planks and hafts. Bring a woodaxe.'),
  ('g_herbs_dwarfgate', 'dwarfgate', 'dwarfgate_place', 75, 'Dwarfgate Herb Glade', 'herbs', 6, 28, 5661, 'Herbs grow thick here between the thorns. Bring a sickle.');
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, region, gather, gather_tier, site, roam)
select id, name, blurb, lvl, 60, sort, land, kind, tier, 'wild', beside from new_sites
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds) select beside, id, secs from new_sites on conflict do nothing;
drop table pg_temp.new_sites;

-- Where they stand on the map of the land: icons and trails keep clear of the places already there.
insert into public.place_spots (key, region, dx, dy) values
  ('g5_forest_mosshithe', 'kl_bracken_old_groves', 0.837, -1.045),
  ('g5_herbs_mosshithe', 'kl_bracken_old_groves', -0.833, -0.509),
  ('g5_mine_mosshithe', 'kl_bracken_old_groves', -0.008, 0.768),
  ('g_forest_kl_bracken_old_groves', 'kl_bracken_old_groves', 0.858, 0.662),
  ('g_forest_kl_grey_battlefields', 'kl_grey_battlefields', 0.429, -0.599),
  ('g_forest_kl_lantern_mistmoors', 'kl_lantern_mistmoors', 0.473, 0.87),
  ('g6_forest_liontomb', 'kl_liontomb', -0.41, -1.193),
  ('g6_herbs_liontomb', 'kl_liontomb', 0.378, 0.885),
  ('g6_mine_liontomb', 'kl_liontomb', -0.833, -0.371),
  ('g_forest_kl_mournblight', 'kl_mournblight', -0.223, -1.024),
  ('g2_forest_ashcross', 'ashcross_land', -0.272, -1.415),
  ('g2_herbs_ashcross', 'ashcross_land', 1.008, 0.914),
  ('g2_mine_ashcross', 'ashcross_land', -0.888, -1.78),
  ('g3_forest_ashcross', 'ashcross_land', -0.548, 1.262),
  ('g3_herbs_ashcross', 'ashcross_land', -1.595, 0.096),
  ('g3_mine_ashcross', 'ashcross_land', -1.309, -0.63),
  ('g4_forest_ashcross', 'ashcross_land', -0.804, 0.985),
  ('g4_herbs_ashcross', 'ashcross_land', -0.53, -1.152),
  ('g4_mine_ashcross', 'ashcross_land', 0.369, -0.906),
  ('g5_forest_ashcross', 'ashcross_land', 0.455, 1.3),
  ('g5_herbs_ashcross', 'ashcross_land', 0.808, -0.774),
  ('g5_mine_ashcross', 'ashcross_land', -1.157, -1.42),
  ('g6_forest_ashcross', 'ashcross_land', 0.184, 0.945),
  ('g6_herbs_ashcross', 'ashcross_land', -1.835, -0.509),
  ('g6_mine_ashcross', 'ashcross_land', 0.769, 0.045),
  ('g7_forest_ashcross', 'ashcross_land', 0.929, 1.318),
  ('g7_herbs_ashcross', 'ashcross_land', -1.142, 1.24),
  ('g7_mine_ashcross', 'ashcross_land', -1.438, 0.493),
  ('g2_forest_skarnhold', 'skarnhold_land', -0.376, 0.908),
  ('g2_herbs_skarnhold', 'skarnhold_land', -0.186, -1.264),
  ('g2_mine_skarnhold', 'skarnhold_land', -1.494, -0.204),
  ('g2_forest_aurelis', 'aurelis_land', 0.79, -0.85),
  ('g2_herbs_aurelis', 'aurelis_land', -0.112, -1.501),
  ('g2_mine_aurelis', 'aurelis_land', -1.558, 0.008),
  ('g2_forest_saltgrave', 'saltgrave_land', 1.03, -0.633),
  ('g2_herbs_saltgrave', 'saltgrave_land', 0.827, 1.1),
  ('g2_mine_saltgrave', 'saltgrave_land', -0.361, -1.347),
  ('g_forest_kl_drownmist', 'kl_drownmist', 0.227, -0.985),
  ('g_forest_kl_elder_old_groves', 'kl_elder_old_groves', 0.48, -0.695),
  ('g_herbs_cinder_plain', 'cinder_plain', -0.672, 0.781),
  ('g2_forest_crownwatch', 'crownwatch_land', -0.786, -0.982),
  ('g2_herbs_crownwatch', 'crownwatch_land', 0.578, 0.663),
  ('g2_mine_crownwatch', 'crownwatch_land', 0.771, -0.972),
  ('g_herbs_dwarfgate', 'dwarfgate', -1.087, 0.564),
  ('g2_forest_emberdeep', 'emberdeep_land', -1.044, 0.688),
  ('g2_herbs_emberdeep', 'emberdeep_land', 1.607, -0.782),
  ('g2_mine_emberdeep', 'emberdeep_land', 0.664, 0.715),
  ('g_forest_khans_road', 'khans_road', 1.195, -0.939),
  ('g_forest_kl_brassmirage', 'kl_brassmirage', 1.224, -0.539),
  ('g_forest_kl_brightdune', 'kl_brightdune', -0.367, -0.94),
  ('g_forest_kl_ivy_glimmerwood', 'kl_ivy_glimmerwood', -0.656, 1.079),
  ('g_herbs_kl_palestrand', 'kl_palestrand', -0.16, 0.889),
  ('g_herbs_kl_skaldhaug', 'kl_skaldhaug', -0.167, 0.925),
  ('g_herbs_kl_sleet_crags', 'kl_sleet_crags', 0.847, 0.176),
  ('g_forest_kl_sorrelroot', 'kl_sorrelroot', 1.449, 0.459),
  ('g_herbs_kl_stagtower', 'kl_stagtower', -0.822, -0.653),
  ('g_forest_kl_yewgloam', 'kl_yewgloam', -1.072, 0.25),
  ('g2_forest_lirethal', 'lirethal_land', 0.126, -0.777),
  ('g2_herbs_lirethal', 'lirethal_land', -0.986, 0.414),
  ('g2_mine_lirethal', 'lirethal_land', -1.21, -1.213),
  ('g_forest_witchwood', 'witchwood', 0.889, 0.748)
on conflict (key) do nothing;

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

-- ------------------------------------------------------------------------------------------------
-- 7. A bout between two of one party
-- ------------------------------------------------------------------------------------------------

-- Both keep their party: the two of them fight, the others look on.
select pg_temp.patch('public.pvp_challenge(uuid, integer)'::regprocedure,
$a$  if public.party_of(c.id) is not null and public.party_of(c.id) = public.party_of(t.id) then
    raise exception '% is in your party', t.name using detail = public.err_ev('e_in_party', jsonb_build_array(t.name));
  end if;
$a$, $b$  -- v0326: two of one party fight alone, see where the sides are taken
$b$);
select pg_temp.patch('public.pvp_challenge(uuid, integer)'::regprocedure,
$a$  a := public.pvp_side(c.id); b := public.pvp_side(t.id);
$a$, $b$  a := public.pvp_side(c.id); b := public.pvp_side(t.id);
  if public.party_of(c.id) = public.party_of(t.id) then a := array[c.id]; b := array[t.id]; end if;
$b$);
select pg_temp.patch('public.pvp_accept(bigint)'::regprocedure,
$a$  -- v0407: a party may have changed since the challenge; every hero stands on one side
$a$, $b$  if public.party_of(p.challenger) = public.party_of(c.id) then
    a := array(select x from unnest(a) x where x = p.challenger); b := array(select x from unnest(b) x where x = c.id);
  end if;
  -- v0407: a party may have changed since the challenge; every hero stands on one side
$b$);

-- ------------------------------------------------------------------------------------------------
-- 8. What the sky makes of a road
-- ------------------------------------------------------------------------------------------------

-- For every kind of weather, in this season; the same numbers as clime_fx(land, 'travel', now()).
select pg_temp.patch('public.clime_map()'::regprocedure,
$a$    'season', public.season_at(now()),
$a$, $b$    'season', public.season_at(now()),
    'roads', (select jsonb_object_agg(k.id, round(coalesce((s.fx ->> 'travel')::numeric, 1) * coalesce((k.fx ->> 'travel')::numeric, 1), 4))   /* v0326 */
                from public.weather_kinds k join public.seasons s on s.id = public.season_at(now()) where (select public.clime_on())),
$b$);
