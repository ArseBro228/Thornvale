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
-- (auto_ff_book() of 0324 books what worked-out fights give, for a hero alone and for a hero of a group)
select pg_temp.patch('public.auto_ff_book(uuid, bigint, jsonb, jsonb, timestamptz, integer[], numeric[], numeric[], bigint, integer, integer, integer, jsonb)'::regprocedure,
$a$    perform public.oath_drop_many(cid, r.m, k);   /* v02226 */$a$,
$b$    perform public.oath_drop_many(cid, r.m, k);   /* v02226 */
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
-- ---- Ukrainian (written by scripts/l10n0326/gen.mjs) ----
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

-- Interface, patch notes and journal lines (67)
with t(k, uk, src) as (values
  ('Board', 'Дошка', 'Board'),
  ('The village board', 'Сільська дошка', 'The village board'),
  ('{0} with a trade post and a Bounty board. Walk here to trade, and to take or hand in bounties.', '{0} з торговим постом і дошкою нагород. Прийди сюди, щоб торгувати, а також брати й здавати замовлення.', '{0} with a trade post and a Bounty board. Walk here to trade, and to take or hand in bounties.'),
  ('Nailed to the door of the trader''s shed: the same notices as in the city, those from around here first. Take them here, hand them in here.', 'Прибита до дверей торгової комори: ті самі замовлення, що й у місті, а спершу ті, що поблизу. Тут їх беруть, тут і здають.', 'Nailed to the door of the trader''s shed: the same notices as in the city, those from around here first. Take them here, hand them in here.'),
  ('{0} · trade post, board', '{0} · торговий пост, дошка', '{0} · trade post, board'),
  ('Hand in your bounty here', 'Здай своє замовлення тут', 'Hand in your bounty here'),
  ('📌 To the Bounty board{0}', '📌 До дошки нагород{0}', '📌 To the Bounty board{0}'),
  ('Done. Hand it in at any Bounty board, in a city or a village.', 'Виконано. Здай на будь-якій дошці нагород, у місті чи в селі.', 'Done. Hand it in at any Bounty board, in a city or a village.'),
  ('The steward of {0} has the story of your banner, and every city and village has a Bounty board', 'Історію твого стягу веде управитель (місто {0}), а дошка нагород є в кожному місті й селі', 'The steward of {0} has the story of your banner, and every city and village has a Bounty board'),
  ('You have no quests. The steward in {0} has the story of your banner, and the Bounty board of any city or village pays for wins in the lands around it.', 'У тебе немає завдань. Історію твого стягу веде управитель (місто {0}), а дошка нагород у будь-якому місті чи селі платить за перемоги в навколишніх краях.', 'You have no quests. The steward in {0} has the story of your banner, and the Bounty board of any city or village pays for wins in the lands around it.'),
  ('· at {0}', '· місце: {0}', '· at {0}'),
  ('· in {0}', '· край: {0}', '· in {0}'),
  ('The envoys of all crowns', 'Посланці всіх корон', 'The envoys of all crowns'),
  ('Hand them in at the {0} in {1}, or over the sea in any Envoys'' hall. Unfinished tasks run out with their day or week.', 'Здай їх у місті {1} («{0}»), а за морем у будь-якій Залі посланців. Незавершені завдання згорають разом зі своїм днем чи тижнем.', 'Hand them in at the {0} in {1}, or over the sea in any Envoys'' hall. Unfinished tasks run out with their day or week.'),
  ('The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here, or over the sea in any Envoys'' hall. Kills count against monsters no more than 5 levels below you, in your kingdom''s lands and from level {0} on in lands without a crown too. Royal Reputation is earned with the side you serve, and a Specialist Charter asks for it.', 'Герольд веде книгу тих, хто служив державі. Візьми завдання тут, виконай будь-де й здай тут або за морем у будь-якій Залі посланців. Рахуються перемоги над монстрами, не більш ніж на 5 рівнів нижчими за тебе: у землях твого королівства, а з рівня {0} і в землях без корони. Королівську репутацію заробляєш у сторони, якій служиш, і її вимагає Хартія фахівця.', 'The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here, or over the sea in any Envoys'' hall. Kills count against monsters no more than 5 levels below you, in your kingdom''s lands and from level {0} on in lands without a crown too. Royal Reputation is earned with the side you serve, and a Specialist Charter asks for it.'),
  ('Your Court is in {0}, and over the sea every Envoys'' hall serves you as well. You can see your tasks from anywhere, but take and hand them in there.', 'Твій Двір у місті {0}, а за морем тобі служить і кожна Зала посланців. Бачити завдання можна звідусіль, але брати й здавати лише там.', 'Your Court is in {0}, and over the sea every Envoys'' hall serves you as well. You can see your tasks from anywhere, but take and hand them in there.'),
  ('Your crown has no Court of its own, but every Envoys'' hall over the sea serves you.', 'Твоя корона не має власного Двору, але за морем тобі служить кожна Зала посланців.', 'Your crown has no Court of its own, but every Envoys'' hall over the sea serves you.'),
  ('Task taken. Hand it in here when it is done, or in any other hall that serves you.', 'Завдання взято. Коли виконаєш, здай його тут або в будь-якій іншій залі, що тобі служить.', 'Task taken. Hand it in here when it is done, or in any other hall that serves you.'),
  ('Your service is written into the ledger. The rewards are in your journal.', 'Твою службу вписано до книги. Нагороди чекають у твоєму журналі.', 'Your service is written into the ledger. The rewards are in your journal.'),
  ('🐎 On the crown''s post, free up to level {0}.', '🐎 Тебе везе коронна пошта, безкоштовно до рівня {0}.', '🐎 On the crown''s post, free up to level {0}.'),
  ('🐎 On the Council''s post, free up to level {0}.', '🐎 Тебе везе пошта Ради, безкоштовно до рівня {0}.', '🐎 On the Council''s post, free up to level {0}.'),
  ('🐎 The post carries you up to level {0}. After that you need a horse: a {1} costs {2} gold at any Stables, and you have {3}.', '🐎 Пошта возить тебе до рівня {0}. Далі потрібен кінь: {1} коштує {2} золота в будь-яких Стайнях, а в тебе {3}.', '🐎 The post carries you up to level {0}. After that you need a horse: a {1} costs {2} gold at any Stables, and you have {3}.'),
  ('🐎 You go on foot. A {0} costs {1} gold at any Stables, and you have {2}.', '🐎 Ти йдеш пішки. {0} коштує {1} золота в будь-яких Стайнях, а в тебе {2}.', '🐎 You go on foot. A {0} costs {1} gold at any Stables, and you have {2}.'),
  ('The post rider takes the reins back. "Buy your own," he says, not unkindly.', 'Поштар забирає повіддя. «Купи собі власного», каже він, і то без злості.', 'The post rider takes the reins back. "Buy your own," he says, not unkindly.'),
  ('The steward''s tasks lead far into the land: about {0} of road for all of them together. The crown''s post carries you for free up to level {1}, and a horse of your own makes the rest shorter.', 'Завдання управителя ведуть далеко вглиб краю: разом це близько {0} дороги. До рівня {1} тебе безкоштовно возить коронна пошта, а далі шлях скоротить власний кінь.', 'The steward''s tasks lead far into the land: about {0} of road for all of them together. The crown''s post carries you for free up to level {1}, and a horse of your own makes the rest shorter.'),
  ('Places', 'Місця', 'Places'),
  ('Nearest:', 'Найближче:', 'Nearest:'),
  ('🚶 Take me there', '🚶 Відвести мене туди', '🚶 Take me there'),
  ('{0}, lv {1}+', '{0}, рів. {1}+', '{0}, lv {1}+'),
  ('{0}, lv {1}, {2}: 1 in {3}', '{0}, рів. {1}, {2}: 1 з {3}', '{0}, lv {1}, {2}: 1 in {3}'),
  ('{0}, lv {1}{2}, {3}', '{0}, рів. {1}{2}, {3}', '{0}, lv {1}{2}, {3}'),
  ('Sold for {0} gold in the Shops district of every city.', 'Продається за {0} золота у Крамничному кварталі кожного міста.', 'Sold for {0} gold in the Shops district of every city.'),
  ('Sold for {0} gold{1} in the Shops district of every city.', 'Продається за {0} золота{1} у Крамничному кварталі кожного міста.', 'Sold for {0} gold{1} in the Shops district of every city.'),
  ('Hobb Tanner sells it for {0} gold from level {1}, at the Stables of every city.', 'Гобб Теннер продає це за {0} золота з рівня {1} у Стайнях кожного міста.', 'Hobb Tanner sells it for {0} gold from level {1}, at the Stables of every city.'),
  ('Every rank of a perk of a Specialist Charter takes them, at the Master of the profession. The charter itself is unlocked at the Royal Court.', 'Їх потребує кожен ранг переваги Хартії фахівця, у Майстра професії. Саму хартію відкривають при Королівському дворі.', 'Every rank of a perk of a Specialist Charter takes them, at the Master of the profession. The charter itself is unlocked at the Royal Court.'),
  ('No companions. Hire one in the tavern of any city.', 'Супутників немає. Найми когось у таверні будь-якого міста.', 'No companions. Hire one in the tavern of any city.'),
  ('You carry no consumables. The Apothecary of any city sells them.', 'У тебе немає витратних матеріалів. Їх продає Аптекар у будь-якому місті.', 'You carry no consumables. The Apothecary of any city sells them.'),
  ('Empty. The Fletcher of any city sells arrows by the quiver.', 'Порожньо. Стрілороб у будь-якому місті продає стріли сагайдаками.', 'Empty. The Fletcher of any city sells arrows by the quiver.'),
  ('Your pouch is empty. The Apothecary of any city sells medicine and potions, and alchemists brew more at the Herb Garden.', 'Торбинка порожня. Аптекар у будь-якому місті продає ліки й зілля, а алхіміки варять ще й у Трав''яному саду.', 'Your pouch is empty. The Apothecary of any city sells medicine and potions, and alchemists brew more at the Herb Garden.'),
  ('Use: {0}', 'Використати: {0}', 'Use: {0}'),
  ('{0} ({1} s)', '{0} ({1} с)', '{0} ({1} s)'),
  ('Levels come from making things. Each craft has a Master in every city, who sells lasting perks.', 'Рівні дає виготовлення речей. Кожне ремесло має в кожному місті свого Майстра, який продає постійні переваги.', 'Levels come from making things. Each craft has a Master in every city, who sells lasting perks.'),
  ('Martial artist of the empty hand. Dexterity for fists and staves, the most dodge, and chi that strengthens the party.', 'Майстер бою голіруч. Вправність для кулаків і посохів, найбільше ухилення та ці, що посилює загін.', 'Martial artist of the empty hand. Dexterity for fists and staves, the most dodge, and chi that strengthens the party.'),
  ('Only the two of you fight, the rest of the party looks on. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. If you put up a stake, the winner takes it all.', 'Б''єтеся лише ви двоє, решта загону дивиться. Бій іде наживо, хід за ходом, 30 секунд на хід, з твоїми вміннями й поясом. Насправді ніхто не постраждає: здоров''я й мана після бою будуть такі ж, як до нього. Якщо зробите ставку, переможець забирає все.', 'Only the two of you fight, the rest of the party looks on. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. If you put up a stake, the winner takes it all.'),
  ('Townsfolk with 📜, the Steward''s hall in a capital, the Bounty board by the gate of every city and in every village; your Quests tab lists them all', 'Містяни з 📜, Зала управителя в столиці, дошка нагород біля брами кожного міста та в кожному селі; вкладка «Завдання» показує все взяте', 'Townsfolk with 📜, the Steward''s hall in a capital, the Bounty board by the gate of every city and in every village; your Quests tab lists them all'),
  ('Winning gives <strong>XP</strong>, <strong>gold</strong> and sometimes <strong>gear</strong>. The Journal tab of any place lists your last 15 fights, each of them blow by blow for three days.', 'Перемога дає <strong>досвід</strong>, <strong>золото</strong>, а іноді й <strong>спорядження</strong>. Вкладка «Журнал» у будь-якому місці показує твої останні 15 боїв, а кожен удар у них зберігається три дні.', 'Winning gives <strong>XP</strong>, <strong>gold</strong> and sometimes <strong>gear</strong>. The Journal tab of any place lists your last 15 fights, each of them blow by blow for three days.'),
  ('<strong>Losing a fight</strong> costs 10% of the gold you carry and leaves you at 0 HP. HP grows back by itself, empty to full in 2 minutes; mana takes 5 minutes. At night wounds do not heal in the wild: rest in a city, a village or at a camp fire. Nothing else is lost: no XP, no items.', '<strong>Поразка в бою</strong> коштує 10% золота, яке ти маєш при собі, і лишає тебе з 0 ОЗ. ОЗ відновлюються самі, від нуля до повного запасу за 2 хвилини; мані потрібно 5 хвилин. Уночі серед дикої природи рани не гояться: відпочивай у місті, у селі або біля багаття. Більше нічого не втрачається: ні досвіду, ні предметів.', '<strong>Losing a fight</strong> costs 10% of the gold you carry and leaves you at 0 HP. HP grows back by itself, empty to full in 2 minutes; mana takes 5 minutes. At night wounds do not heal in the wild: rest in a city, a village or at a camp fire. Nothing else is lost: no XP, no items.'),
  ('Your class: the story leads you to the trainers. 2 skill slots. Classless skills. Gathering, crafting, quests, parties, trading.', 'Твій клас: історія приведе тебе до наставників. 2 слоти вмінь. Уміння без класу. Збиральництво, ремесло, завдання, загони, торгівля.', 'Your class: the story leads you to the trainers. 2 skill slots. Classless skills. Gathering, crafting, quests, parties, trading.'),
  ('Auction house. 3rd skill slot. First horse (Hill Pony).', 'Аукціон. 3-й слот уміння. Перший кінь (Поні з пагорбів).', 'Auction house. 3rd skill slot. First horse (Hill Pony).'),
  ('<strong>Hearthmoor Isle.</strong> New heroes wash ashore at the Wreck of the Gull, a hunting place on the isle''s shore, where Captain Brannoc finds them. The isle is safe: nobody may attack another hero there and dying costs no gold. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach fighting, gear, shops, gathering, crafting and a class, one at a time. The fifteenth is the Harbourmaster''s.', '<strong>Острів Гартмур.</strong> Нових героїв викидає на берег біля уламків «Чайки», мисливської місцини на березі острова, де їх знаходить капітан Браннок. Острів безпечний: там ніхто не може напасти на іншого героя, а смерть не коштує золота. Капітан Браннок, Стара Маг і сестра Рен дають чотирнадцять сюжетних завдань, які по черзі вчать бою, спорядження, крамниць, збирання, ремесла та класу. П''ятнадцяте дає начальник гавані.', '<strong>Hearthmoor Isle.</strong> New heroes wash ashore at the Wreck of the Gull, a hunting place on the isle''s shore, where Captain Brannoc finds them. The isle is safe: nobody may attack another hero there and dying costs no gold. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach fighting, gear, shops, gathering, crafting and a class, one at a time. The fifteenth is the Harbourmaster''s.'),
  ('<strong>Under Ashcross.</strong> The Free City has no quiet lands of its own, so its story goes down instead: the Toll Cellars (levels 11 to 15), the Glass Gardens (16 to 21) and the Crater Stair (22 to 30), a few minutes from the square and each with a boss of its own. Behind each of them lie a mine, a wood and herbs of the same levels.', '<strong>Під Попелохрестям.</strong> Вільне місто не має власних тихих країв, тож його історія веде вниз: Митні підвали (рівні 11–15), Скляні сади (16–21) і Кратерні сходи (22–30), за кілька хвилин від площі, і в кожному місці свій бос. За кожним із них є копальня, ліс і трави тих самих рівнів.', '<strong>Under Ashcross.</strong> The Free City has no quiet lands of its own, so its story goes down instead: the Toll Cellars (levels 11 to 15), the Glass Gardens (16 to 21) and the Crater Stair (22 to 30), a few minutes from the square and each with a boss of its own. Behind each of them lie a mine, a wood and herbs of the same levels.'),
  ('<strong>Independence:</strong> the leader can break away from the kingdom for 5,000 gold (from the treasury first, then their purse). An independent guild takes heroes of every side. After 7 days it may swear to its leader''s kingdom again for 5,000 gold, once every member belongs to that kingdom.', '<strong>Незалежність:</strong> лідер може відокремити гільдію від королівства за 5,000 золота (спершу зі скарбниці, потім із власного гаманця). Незалежна гільдія приймає героїв будь-якої сторони. Через 7 днів вона може знову присягнути королівству свого лідера за 5,000 золота, щойно всі учасники належатимуть до цього королівства.', '<strong>Independence:</strong> the leader can break away from the kingdom for 5,000 gold (from the treasury first, then their purse). An independent guild takes heroes of every side. After 7 days it may swear to its leader''s kingdom again for 5,000 gold, once every member belongs to that kingdom.'),
  ('<strong>Envoys'' halls.</strong> Far from home the crowns share one roof: the six port cities, Varrow Landing, Dustwater and Last Wharf each have a hall where the envoy of your own side gives out the same tasks and settles them. Only the charters stay at the court in your capital.', '<strong>Зали посланців.</strong> Далеко від дому всі корони живуть під одним дахом: шість портових міст, Варровська Пристань, Пилова Вода й Остання Пристань мають по залі, де посланець твоєї сторони дає ті самі завдання й платить за них. Лише хартії лишаються при дворі твоєї столиці.', '<strong>Envoys'' halls.</strong> Far from home the crowns share one roof: the six port cities, Varrow Landing, Dustwater and Last Wharf each have a hall where the envoy of your own side gives out the same tasks and settles them. Only the charters stay at the court in your capital.'),
  ('Take a task at the Court, do it anywhere, and hand it in at the Court or in any envoys'' hall. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you, and from level {0} on also those in lands without a crown. Auto-Battle and the fast-forward for time away count too. Dungeon tasks wait until you reach the level of your side''s first dungeon. Other tasks count dungeon guardians, land rulers, gathering, crafting jobs, cooking, dismantling or bounties.', 'Візьми завдання при Дворі, виконай будь-де й здай при Дворі або в будь-якій Залі посланців. Завдання на вбивства рахують монстрів у землях твого королівства, не більш ніж на 5 рівнів нижчих за тебе, а з рівня {0} також у землях без корони. Автобій і перемотування часу, поки тебе не було, теж рахуються. Завдання про підземелля чекають, поки ти доростеш до першого підземелля своєї сторони. Інші завдання рахують вартових підземель, володарів земель, збирання, ремісничі роботи, готування, розбирання чи нагороди за голови.', 'Take a task at the Court, do it anywhere, and hand it in at the Court or in any envoys'' hall. Kill tasks count monsters in your own kingdom''s lands no more than 5 levels below you, and from level {0} on also those in lands without a crown. Auto-Battle and the fast-forward for time away count too. Dungeon tasks wait until you reach the level of your side''s first dungeon. Other tasks count dungeon guardians, land rulers, gathering, crafting jobs, cooking, dismantling or bounties.'),
  ('<strong>Challenge:</strong> fight another hero. Your side is you plus your party members standing here and not busy; theirs is them plus their party members here. So it can be a <strong>duel</strong> (1v1), <strong>party vs one</strong> or <strong>party vs party</strong>. They have 3 minutes to accept or refuse. The challenge pops up at the top of their screen wherever they are in the game. If the two of you are in one party, only you two fight and the others look on.', '<strong>Кинути виклик:</strong> бій з іншим героєм. На твоєму боці ти та учасники твого загону, що стоять тут і не зайняті; на протилежному суперник та учасники його загону, що тут. Тож це може бути <strong>дуель</strong> (1v1), <strong>загін проти одного</strong> або <strong>загін проти загону</strong>. На прийняття чи відмову є 3 хвилини. Виклик з''являється вгорі екрана суперника, хоч би де в грі той був. Якщо ви двоє в одному загоні, б''єтеся лише ви, а решта дивиться.', '<strong>Challenge:</strong> fight another hero. Your side is you plus your party members standing here and not busy; theirs is them plus their party members here. So it can be a <strong>duel</strong> (1v1), <strong>party vs one</strong> or <strong>party vs party</strong>. They have 3 minutes to accept or refuse. The challenge pops up at the top of their screen wherever they are in the game. If the two of you are in one party, only you two fight and the others look on.'),
  ('<strong>The story start</strong> (v0.20.7): new heroes wash ashore on Hearthmoor Isle. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach the game one step at a time and tell the history of the world. A side is chosen from level 6 (the fifteenth and last one, <em>Passage off the isle</em>); choosing on the isle sails you to that side''s capital at once, and no ship takes a hero with a side back. Dying on the isle costs no gold, and nobody may fight another hero there.', '<strong>Сюжетний початок</strong> (v0.20.7): нових героїв викидає на берег острова Гартмур. Капітан Браннок, Стара Маг і Сестра Рен дають чотирнадцять сюжетних завдань, які крок за кроком навчають гри й розповідають історію світу. Сторону обирають із 6 рівня (п''ятнадцяте й останнє завдання, <em>Переправа з острова</em>); якщо обрати її на острові, корабель одразу відвезе тебе до столиці цієї сторони, і жоден корабель не візьме назад героя, який уже має сторону. Смерть на острові не коштує золота, і ніхто не може битися там з іншим героєм.', '<strong>The story start</strong> (v0.20.7): new heroes wash ashore on Hearthmoor Isle. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach the game one step at a time and tell the history of the world. A side is chosen from level 6 (the fifteenth and last one, <em>Passage off the isle</em>); choosing on the isle sails you to that side''s capital at once, and no ship takes a hero with a side back. Dying on the isle costs no gold, and nobody may fight another hero there.'),
  ('<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). A long road takes <strong>30 to 60 minutes on foot</strong>, and only a few minutes on a good horse or, up to level {0}, with the crown''s post (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land''s first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.', '<strong>Між краями</strong> ведуть довгі дороги з <strong>мапи світу</strong> (торкнися краю й натисни «Вирушити»). Довга дорога забирає <strong>від 30 до 60 хвилин пішки</strong> і лише кілька хвилин на доброму коні або, до рівня {0}, з коронною поштою (див. «Коні»). На острові Гартмур новачок долає короткі дороги вдвічі швидше: щонайбільше за півтори хвилини. Дорога приводить до першого місця краю, де на тебе може хтось чекати. Обери будь-який відомий край, і ти підеш найкоротшим відомим шляхом, однією довгою дорогою за іншою, або склади маршрут із власними зупинками. Обмежень за рівнем немає: іти можна куди завгодно на власний ризик (⚠ позначає краї, набагато сильніші за тебе). Повернути назад чи зупинитися в наступному краї можна будь-коли.', '<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). A long road takes <strong>30 to 60 minutes on foot</strong>, and only a few minutes on a good horse or, up to level {0}, with the crown''s post (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land''s first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.'),
  ('<strong>Road ambushes:</strong> each long road has a 30% chance that a monster from one of its two lands jumps you on the way (horse Barding lowers it by 10% per level). Win or flee and you ride on; lose and you limp back to where you set out from. Those who fit your level come first. Below level 20 nobody waits for you who is more than 3 levels above you.', '<strong>Засідки на шляху:</strong> на кожному довгому шляху є 30% шансу, що монстр з однієї з двох його земель нападе на тебе дорогою (Кінська броня зменшує шанс на 10% за рівень). Переможеш або втечеш, то їдеш далі; програєш, то пошкандибаєш назад до місця, звідки вирушив. Першими нападають ті, хто пасує твоєму рівню. До 20 рівня на тебе не чатує ніхто, хто вищий за тебе більш ніж на 3 рівні.', '<strong>Road ambushes:</strong> each long road has a 30% chance that a monster from one of its two lands jumps you on the way (horse Barding lowers it by 10% per level). Win or flee and you ride on; lose and you limp back to where you set out from. Those who fit your level come first. Below level 20 nobody waits for you who is more than 3 levels above you.'),
  ('The World map is big: drag or scroll it to explore, and press ⌂ Where am I to find your land again. Further lands are more dangerous. Two more are drawn on the map, but no road leads there yet: the Southern Pass, and the Unmapped North inside the Heartstone Crater.', 'Мапа світу велика: тягни або гортай її, щоб досліджувати, і натисни ⌂ Де я, щоб знову знайти свою землю. Що далі земля, то вона небезпечніша. Ще дві намальовано на мапі, але дороги туди поки немає: Південний Перевал і Незвідана Північ усередині кратера Серцекаменя.', 'The World map is big: drag or scroll it to explore, and press ⌂ Where am I to find your land again. Further lands are more dangerous. Two more are drawn on the map, but no road leads there yet: the Southern Pass, and the Unmapped North inside the Heartstone Crater.'),
  ('<strong>The crown''s post</strong> carries you for free up to level {0}. Once you serve one of the kingdoms or Ashcross, it takes you along the long roads as fast as a Hill Pony, until you ride a horse of your own. It is no caravan: with more than {1} units of trade goods you walk. From level {2} on you need your own horse, so put some gold aside in time.', '<strong>Коронна пошта</strong> возить тебе безкоштовно до рівня {0}. Щойно ти служиш одному з королівств або Попелохрестю, вона везе тебе довгими дорогами так само швидко, як Поні з пагорбів, доки ти не сядеш на власного коня. Це не караван: маючи понад {1} одиниць торгових товарів, ти йдеш пішки. З рівня {2} потрібен власний кінь, тож вчасно відклади трохи золота.', '<strong>The crown''s post</strong> carries you for free up to level {0}. Once you serve one of the kingdoms or Ashcross, it takes you along the long roads as fast as a Hill Pony, until you ride a horse of your own. It is no caravan: with more than {1} units of trade goods you walk. From level {2} on you need your own horse, so put some gold aside in time.'),
  ('<strong>Villages</strong>: about one land in three has a hamlet, a village or a market town, a minute and a half''s walk from the land''s way in, marked 🏡 or 🏘 on the map. Each has a <strong>trade post</strong> and a <strong>Bounty board</strong>. Every city has a <strong>Market</strong> in its market square, which deals in more goods than any village.', '<strong>Села</strong>: приблизно в кожній третій землі є хутір, село або торгове містечко, за півтори хвилини ходу від входу в землю, позначені 🏡 або 🏘 на мапі. У кожному є <strong>торговий пост</strong> і <strong>дошка нагород</strong>. У кожному місті є <strong>Ринок</strong> на ринковій площі, який торгує більшою кількістю товарів, ніж будь-яке село.', '<strong>Villages</strong>: about one land in three has a hamlet, a village or a market town, a minute and a half''s walk from the land''s way in, marked 🏡 or 🏘 on the map. Each has a <strong>trade post</strong> and a <strong>Bounty board</strong>. Every city has a <strong>Market</strong> in its market square, which deals in more goods than any village.'),
  ('<strong>Where:</strong> every land has gathering areas: ⛏ mines (ore, and gems now and then), 🌲 timberwoods (logs) and 🌿 herb glades (herbs). Most lands have two of the three; Hearthmoor Vale has all three. They are areas on the land''s region map, a short walk from where the road arrives. Every capital has iron, oak and bloodmoss two minutes from its gate. The Item database lists the places for each material, the nearest one you may enter first, and takes you there.', '<strong>Де:</strong> кожна земля має області для збирання: ⛏ копальні (руда, а часом і самоцвіти), 🌲 лісосіки (колоди) і 🌿 трав''яні галявини (трави). Більшість земель має два з трьох; Гартмурська Долина має всі три. Це області на мапі регіону землі, неподалік від місця, куди приводить шлях. Біля кожної столиці за дві хвилини від брами є залізо, дуб і кров''яний мох. База предметів показує місця для кожного матеріалу, першим найближче з тих, куди тобі можна, і відведе тебе туди.', '<strong>Where:</strong> every land has gathering areas: ⛏ mines (ore, and gems now and then), 🌲 timberwoods (logs) and 🌿 herb glades (herbs). Most lands have two of the three; Hearthmoor Vale has all three. They are areas on the land''s region map, a short walk from where the road arrives. Every capital has iron, oak and bloodmoss two minutes from its gate. The Item database lists the places for each material, the nearest one you may enter first, and takes you there.'),
  ('<strong>The Bounty Board</strong> stands by the gate of every city and port, and in every village, hamlet and town with a trade post. Take a bounty at one board and hand it in at any other. It has two kinds of repeatable notice, each once every 20 hours: a <strong>bounty for a land</strong> (win 15 fights anywhere in that land) and a <strong>Wanted</strong> notice for the strongest boss of a land (about fifteen fights'' pay for one head). A board posts the 24 notices that suit you best: up to 2 levels above you and 8 below, in your own kingdom''s lands, the lands around that board and the neutral ones. Each shows how long the road is.', '<strong>Дошка нагород</strong> стоїть біля брами кожного міста й порту, а також у кожному селі, хуторі й містечку з торговим постом. Візьми замовлення на одній дошці, а здай на будь-якій іншій. На ній два види замовлень, кожне раз на 20 годин: <strong>нагорода за край</strong> (виграй 15 боїв будь-де в цьому краї) і <strong>розшук</strong> найсильнішого боса краю (близько п''ятнадцяти боїв платні за одну голову). Дошка вивішує 24 замовлення, які пасують тобі найкраще: до 2 рівнів вище за твій і до 8 нижче, у землях твого королівства, навколо цієї дошки й у нейтральних краях. Біля кожного видно, скільки триває дорога.', '<strong>The Bounty Board</strong> stands by the gate of every city and port, and in every village, hamlet and town with a trade post. Take a bounty at one board and hand it in at any other. It has two kinds of repeatable notice, each once every 20 hours: a <strong>bounty for a land</strong> (win 15 fights anywhere in that land) and a <strong>Wanted</strong> notice for the strongest boss of a land (about fifteen fights'' pay for one head). A board posts the 24 notices that suit you best: up to 2 levels above you and 8 below, in your own kingdom''s lands, the lands around that board and the neutral ones. Each shows how long the road is.'),
  ('<strong>☠ Board of the fallen</strong>, beside the Bounty Board of every city: a hero beaten by a monster that one of their quests asked for is posted there with the monster and the place. A Bounty Board contract is <strong>lost</strong> with that fight and must be taken again (there is no wait); quests from people keep their progress. <strong>Avenge</strong> a posted hero by beating the same monster within a day: the Watch pays you a purse of about three fights'' gold at that monster''s level, and both of you are told. One posting per defeat, and at most one per quest every six hours.', '<strong>☠ Дошка полеглих</strong>, поруч із Дошкою нагород кожного міста: героя, якого переміг монстр, потрібний для одного з його завдань, вивішують там разом із монстром і місцем. Контракт із Дошки нагород <strong>втрачається</strong> разом із цим боєм, і його треба взяти знову (чекати не треба); завдання від людей зберігають прогрес. <strong>Помстися</strong> за вивішеного героя, перемігши того самого монстра протягом доби: Варта виплатить тобі гаманець золота, приблизно як за три бої на рівні цього монстра, і вам обом про це повідомлять. Одне оголошення на поразку і щонайбільше одне на завдання кожні шість годин.', '<strong>☠ Board of the fallen</strong>, beside the Bounty Board of every city: a hero beaten by a monster that one of their quests asked for is posted there with the monster and the place. A Bounty Board contract is <strong>lost</strong> with that fight and must be taken again (there is no wait); quests from people keep their progress. <strong>Avenge</strong> a posted hero by beating the same monster within a day: the Watch pays you a purse of about three fights'' gold at that monster''s level, and both of you are told. One posting per defeat, and at most one per quest every six hours.'),
  ('<strong>Stables</strong> (Shops district): Hobb Tanner sells horses, and they are very expensive. A horse is gear: equip it in your <strong>Mount</strong> slot on the Hero tab. Only the equipped horse counts: it makes travel faster and adds saddlebag slots to your bag (+9, +15, +22, +33) and room to your Resource Bag (+900, +1,500, +2,200, +3,300). A new horse is saddled at once if your Mount slot is empty, otherwise it goes to your bag. Sell a spare horse for half its price, or trade it at the auction house.', '<strong>Стайні</strong> (Крамничний квартал): Гобб Теннер продає коней, і вони дуже дорогі. Коня вдягають, як спорядження: у слот <strong>Скакун</strong> на вкладці «Герой». Зараховується лише вдягнений кінь: він пришвидшує подорожі й додає до сумки слоти сідельних сумок (+9, +15, +22, +33), а до Сумки ресурсів місце (+900, +1,500, +2,200, +3,300). Нового коня одразу сідлають, якщо слот Скакуна порожній, інакше він іде до сумки. Зайвого коня можна продати за половину ціни або виставити на аукціоні.', '<strong>Stables</strong> (Shops district): Hobb Tanner sells horses, and they are very expensive. A horse is gear: equip it in your <strong>Mount</strong> slot on the Hero tab. Only the equipped horse counts: it makes travel faster and adds saddlebag slots to your bag (+9, +15, +22, +33) and room to your Resource Bag (+900, +1,500, +2,200, +3,300). A new horse is saddled at once if your Mount slot is empty, otherwise it goes to your bag. Sell a spare horse for half its price, or trade it at the auction house.'),
  ('What a horse costs:', 'Скільки коштує кінь:', 'What a horse costs:'),
  ('{0} {1} gold (level {2})', '{0}: {1} золота (рівень {2})', '{0} {1} gold (level {2})')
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

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_charter_at_home', 'Посланці не мають печатки. Хартію відкривають при Дворі твоєї столиці', 'The envoys keep no seal. A charter is unlocked at the Court of your own capital'),
  ('e_need_board', 'Для цього треба бути в місті або в селі', 'You need to be in a city or a village for that')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (91)
with t(k, uk, src) as (values
  ('Envoys'' hall', 'Зала посланців', 'Envoys'' hall'),
  ('Seven desks, seven inkwells and one stove. The envoy of every crown gives out tasks here and settles them, for those who are too far from home.', 'Сім столів, сім чорнильниць і одна піч. Посланець кожної корони дає тут завдання й платить за них тим, хто надто далеко від дому.', 'Seven desks, seven inkwells and one stove. The envoy of every crown gives out tasks here and settles them, for those who are too far from home.'),
  ('Duskmoor End', 'Край Сутінкового Пустища', 'Duskmoor End'),
  ('Travellers are robbed within sight of the walls. Win 15 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.', 'Подорожніх грабують просто на очах у варти. Виграй 15 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе. З 41 рівня рахуються й землі без корони.', 'Travellers are robbed within sight of the walls. Win 15 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.'),
  ('The border lands are overrun. Win 40 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.', 'Прикордонні землі кишать нечистю. Виграй 40 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе. З 41 рівня рахуються й землі без корони.', 'The border lands are overrun. Win 40 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.'),
  ('A summer of war in one week. Win 200 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.', 'Ціле літо війни за один тиждень. Виграй 200 боїв у землях свого королівства проти монстрів, не більш ніж на 5 рівнів нижчих за тебе. З 41 рівня рахуються й землі без корони.', 'A summer of war in one week. Win 200 fights in your kingdom''s lands against monsters no more than 5 levels below you. From level 41 on, lands without a crown count too.'),
  ('The Aurelis Iron Cut', 'Залізний розріз Авреліса', 'The Aurelis Iron Cut'),
  ('The Aurelis Oak Stand', 'Діброва Авреліса', 'The Aurelis Oak Stand'),
  ('The Aurelis Bloodmoss Bank', 'Кров''яні мохи Авреліса', 'The Aurelis Bloodmoss Bank'),
  ('The Ashcross Iron Cut', 'Залізний розріз Попелохрестя', 'The Ashcross Iron Cut'),
  ('The Ashcross Oak Stand', 'Діброва Попелохрестя', 'The Ashcross Oak Stand'),
  ('The Ashcross Bloodmoss Bank', 'Кров''яні мохи Попелохрестя', 'The Ashcross Bloodmoss Bank'),
  ('The Lirethal Iron Cut', 'Залізний розріз Ліретала', 'The Lirethal Iron Cut'),
  ('The Lirethal Oak Stand', 'Діброва Ліретала', 'The Lirethal Oak Stand'),
  ('The Lirethal Bloodmoss Bank', 'Кров''яні мохи Ліретала', 'The Lirethal Bloodmoss Bank'),
  ('The Crownwatch Iron Cut', 'Залізний розріз Коронної Варти', 'The Crownwatch Iron Cut'),
  ('The Crownwatch Oak Stand', 'Діброва Коронної Варти', 'The Crownwatch Oak Stand'),
  ('The Crownwatch Bloodmoss Bank', 'Кров''яні мохи Коронної Варти', 'The Crownwatch Bloodmoss Bank'),
  ('The Skarnhold Iron Cut', 'Залізний розріз Скарнгольда', 'The Skarnhold Iron Cut'),
  ('The Skarnhold Oak Stand', 'Діброва Скарнгольда', 'The Skarnhold Oak Stand'),
  ('The Skarnhold Bloodmoss Bank', 'Кров''яні мохи Скарнгольда', 'The Skarnhold Bloodmoss Bank'),
  ('The Emberdeep Iron Cut', 'Залізний розріз Жарової Глибіні', 'The Emberdeep Iron Cut'),
  ('The Emberdeep Oak Stand', 'Діброва Жарової Глибіні', 'The Emberdeep Oak Stand'),
  ('The Emberdeep Bloodmoss Bank', 'Кров''яні мохи Жарової Глибіні', 'The Emberdeep Bloodmoss Bank'),
  ('The Saltgrave Iron Cut', 'Залізний розріз Солоної Могили', 'The Saltgrave Iron Cut'),
  ('The Saltgrave Oak Stand', 'Діброва Солоної Могили', 'The Saltgrave Oak Stand'),
  ('The Saltgrave Bloodmoss Bank', 'Кров''яні мохи Солоної Могили', 'The Saltgrave Bloodmoss Bank'),
  ('A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.', 'Жила, яку місто покинуло, коли тут оселилися звірі. Залізо, а часом і самоцвіт. Візьми кайло.', 'A seam the town gave up when the beasts moved in. Iron, and now and then a gem. Bring a pickaxe.'),
  ('Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.', 'Старі дуби за мисливською місциною. Місто рубало б і їх, якби хтось став на варту. Візьми сокиру.', 'Old oaks behind the hunting ground. The town would fell them too, if anybody would stand guard. Bring a woodaxe.'),
  ('Wet stones and red moss. It grows best where something has died. Bring a sickle.', 'Мокре каміння й червоний мох. Найкраще він росте там, де щось померло. Візьми серп.', 'Wet stones and red moss. It grows best where something has died. Bring a sickle.'),
  ('The Silver Drain', 'Срібний стік', 'The Silver Drain'),
  ('Every toll that was ever paid lost a little silver down this drain. Bring a pickaxe.', 'З кожного сплаченого мита трохи срібла стекло сюди. Візьми кайло.', 'Every toll that was ever paid lost a little silver down this drain. Bring a pickaxe.'),
  ('The Ashwood Stacks', 'Ясенові штабелі', 'The Ashwood Stacks'),
  ('Ash trunks, taken as toll and never fetched. They have been drying for a hundred years. Bring a woodaxe.', 'Ясенові стовбури, які взяли за мито й так і не забрали. Вони сохнуть уже сто років. Візьми сокиру.', 'Ash trunks, taken as toll and never fetched. They have been drying for a hundred years. Bring a woodaxe.'),
  ('The Lily Cistern', 'Лілейна цистерна', 'The Lily Cistern'),
  ('Fen lilies on black water, under a grating where a little light falls in. Bring a sickle.', 'Болотяні лілії на чорній воді, під ґратами, крізь які падає трохи світла. Візьми серп.', 'Fen lilies on black water, under a grating where a little light falls in. Bring a sickle.'),
  ('The Blackiron Beds', 'Чорнозалізні клумби', 'The Blackiron Beds'),
  ('The gardeners dug for roses and struck blackiron. They planted around it. Bring a pickaxe.', 'Садівники копали під троянди й натрапили на чорне залізо. Посадили довкола. Візьми кайло.', 'The gardeners dug for roses and struck blackiron. They planted around it. Bring a pickaxe.'),
  ('The Yew Maze', 'Тисовий лабіринт', 'The Yew Maze'),
  ('A maze of yew, cut by somebody who did not want visitors to find the way out. Bring a woodaxe.', 'Лабіринт із тиса. Його вистриг хтось, хто не хотів, щоб гості знайшли вихід. Візьми сокиру.', 'A maze of yew, cut by somebody who did not want visitors to find the way out. Bring a woodaxe.'),
  ('The Ashbloom Border', 'Рабатка попелоцвіту', 'The Ashbloom Border'),
  ('The one bed that nobody had to plant. It came up after the last fire. Bring a sickle.', 'Єдина грядка, яку нікому не довелося садити. Вона зійшла після останньої пожежі. Візьми серп.', 'The one bed that nobody had to plant. It came up after the last fire. Bring a sickle.'),
  ('The Starsilver Landing', 'Зоресрібний майданчик', 'The Starsilver Landing'),
  ('The stair is cut through a vein of starsilver. Whoever cut it was in a hurry to get down. Bring a pickaxe.', 'Сходи прорубані крізь жилу зоресрібла. Той, хто рубав, дуже поспішав униз. Візьми кайло.', 'The stair is cut through a vein of starsilver. Whoever cut it was in a hurry to get down. Bring a pickaxe.'),
  ('The Ironwood Props', 'Підпори із залізного дерева', 'The Ironwood Props'),
  ('Ironwood props hold up the old galleries. Take the ones that hold up nothing. Bring a woodaxe.', 'Старі галереї тримаються на підпорах із залізного дерева. Бери ті, що не тримають нічого. Візьми сокиру.', 'Ironwood props hold up the old galleries. Take the ones that hold up nothing. Bring a woodaxe.'),
  ('The Cold Steps', 'Холодні сходинки', 'The Cold Steps'),
  ('A draught comes up from below and never stops. Frostleaf likes it. Bring a sickle.', 'Знизу весь час тягне холодом. Морозолисту це до вподоби. Візьми серп.', 'A draught comes up from below and never stops. Frostleaf likes it. Bring a sickle.'),
  ('The Emberite Gallery', 'Жаритова галерея', 'The Emberite Gallery'),
  ('The rock is warm here, and it glows where you hit it. Bring a pickaxe.', 'Скеля тут тепла й жевріє там, куди вдариш. Візьми кайло.', 'The rock is warm here, and it glows where you hit it. Bring a pickaxe.'),
  ('The Emberpine Roots', 'Коріння жарососен', 'The Emberpine Roots'),
  ('The pines stand on the edge of the crater. Their roots come down this far, as thick as barrels. Bring a woodaxe.', 'Сосни стоять на краю кратера. Їхнє коріння сягає аж сюди, завтовшки з бочку. Візьми сокиру.', 'The pines stand on the edge of the crater. Their roots come down this far, as thick as barrels. Bring a woodaxe.'),
  ('The Stormroot Crack', 'Щілина грозокореня', 'The Stormroot Crack'),
  ('The air smells of thunder, and so does the root. Bring a sickle.', 'Повітря пахне громом, і корінь теж. Візьми серп.', 'The air smells of thunder, and so does the root. Bring a sickle.'),
  ('The Thornheart Shaft', 'Терносерцева шахта', 'The Thornheart Shaft'),
  ('The last lamp hangs here. Below it, the ore has a pulse. Bring a pickaxe.', 'Тут висить остання лампа. Нижче в руди є пульс. Візьми кайло.', 'The last lamp hangs here. Below it, the ore has a pulse. Bring a pickaxe.'),
  ('The Elderthorn Knot', 'Вузол старотерну', 'The Elderthorn Knot'),
  ('Old thorn has come up through the stair and closed it. Nobody minds if you cut some away. Bring a woodaxe.', 'Старий терен проріс крізь сходи й закрив їх. Ніхто не заперечує, якщо ти трохи вирубаєш. Візьми сокиру.', 'Old thorn has come up through the stair and closed it. Nobody minds if you cut some away. Bring a woodaxe.'),
  ('The Thornrose Ledge', 'Виступ тернових троянд', 'The Thornrose Ledge'),
  ('Roses, this deep down. Do not ask what they drink. Bring a sickle.', 'Троянди, аж на такій глибині. Не питай, що вони п''ють. Візьми серп.', 'Roses, this deep down. Do not ask what they drink. Bring a sickle.'),
  ('The Mosshithe Starsilver Vein', 'Зоресрібна жила Мохової Пристані', 'The Mosshithe Starsilver Vein'),
  ('It runs under the roots of the old grove. The trees do not mind, as long as you are quick. Bring a pickaxe.', 'Вона йде під корінням старого гаю. Дерева не проти, якщо ти швидко впораєшся. Візьми кайло.', 'It runs under the roots of the old grove. The trees do not mind, as long as you are quick. Bring a pickaxe.'),
  ('The Mosshithe Ironwood Stand', 'Гай залізних дерев Мохової Пристані', 'The Mosshithe Ironwood Stand'),
  ('These trees ruin axes. The shipwrights of Mosshithe pay in advance and do not ask how long it takes. Bring a woodaxe.', 'Об ці дерева тупляться сокири. Корабели Мохової Пристані платять наперед і не питають, скільки це забере часу. Візьми сокиру.', 'These trees ruin axes. The shipwrights of Mosshithe pay in advance and do not ask how long it takes. Bring a woodaxe.'),
  ('The Mosshithe Frostleaf Hollow', 'Морозолиста улоговина Мохової Пристані', 'The Mosshithe Frostleaf Hollow'),
  ('A hollow the cold never leaves, not even in summer. Bring a sickle.', 'Улоговина, з якої холод не йде навіть улітку. Візьми серп.', 'A hollow the cold never leaves, not even in summer. Bring a sickle.'),
  ('The Liontomb Emberite Shaft', 'Жаритова шахта Левової Гробниці', 'The Liontomb Emberite Shaft'),
  ('The tomb goes deeper than the lions. Down here the rock glows where you hit it. Bring a pickaxe.', 'Гробниця сягає глибше, ніж леви. Тут, унизу, скеля жевріє там, куди вдариш. Візьми кайло.', 'The tomb goes deeper than the lions. Down here the rock glows where you hit it. Bring a pickaxe.'),
  ('The Liontomb Emberpines', 'Жарососни Левової Гробниці', 'The Liontomb Emberpines'),
  ('Planted round the tomb of a king, so that he would have shade. He has it. Bring a woodaxe.', 'Їх посадили довкола гробниці короля, щоб він мав затінок. Він його має. Візьми сокиру.', 'Planted round the tomb of a king, so that he would have shade. He has it. Bring a woodaxe.'),
  ('The Liontomb Stormroot Bed', 'Грозокорінь Левової Гробниці', 'The Liontomb Stormroot Bed'),
  ('It smells of thunder, in a land where it never rains. Bring a sickle.', 'Тут пахне громом, хоча в цьому краї ніколи не дощить. Візьми серп.', 'It smells of thunder, in a land where it never rains. Bring a sickle.'),
  ('Ivy Glimmerwood Timberwood', 'Лісосіка Плющевого Мерехтливого Лісу', 'Ivy Glimmerwood Timberwood'),
  ('Brightdune Timberwood', 'Лісосіка Яскравої Дюни', 'Brightdune Timberwood'),
  ('Witchwood Timberwood', 'Лісосіка Відьминого Лісу', 'Witchwood Timberwood'),
  ('Grey Battlefields Timberwood', 'Лісосіка Сірих Бойовищ', 'Grey Battlefields Timberwood'),
  ('Lantern Mistmoors Timberwood', 'Лісосіка Ліхтарних Імлистих Пустищ', 'Lantern Mistmoors Timberwood'),
  ('Sorrelroot Timberwood', 'Лісосіка Щавлевого Кореня', 'Sorrelroot Timberwood'),
  ('Khan''s Road Timberwood', 'Лісосіка Шляху Хана', 'Khan''s Road Timberwood'),
  ('Bracken Old Groves Timberwood', 'Лісосіка Папоротевих Старих Гаїв', 'Bracken Old Groves Timberwood'),
  ('Drownmist Timberwood', 'Лісосіка Утопленої Імли', 'Drownmist Timberwood'),
  ('Mournblight Timberwood', 'Лісосіка Скорботної Скверни', 'Mournblight Timberwood'),
  ('Elder Old Groves Timberwood', 'Лісосіка Бузинових Старих Гаїв', 'Elder Old Groves Timberwood'),
  ('Brassmirage Timberwood', 'Лісосіка Латунного Міражу', 'Brassmirage Timberwood'),
  ('Yewgloam Timberwood', 'Лісосіка Тисового Присмерку', 'Yewgloam Timberwood'),
  ('Palestrand Herb Glade', 'Трав''яна галявина Блідого Берега', 'Palestrand Herb Glade'),
  ('Cinder Plain Herb Glade', 'Трав''яна галявина Жаристої Рівнини', 'Cinder Plain Herb Glade'),
  ('Stagtower Herb Glade', 'Трав''яна галявина Оленячої Вежі', 'Stagtower Herb Glade'),
  ('Sleet Crags Herb Glade', 'Трав''яна галявина Скель Мряки', 'Sleet Crags Herb Glade'),
  ('Skaldhaug Herb Glade', 'Трав''яна галявина Скальдгаугу', 'Skaldhaug Herb Glade'),
  ('Dwarfgate Herb Glade', 'Трав''яна галявина Гномової Брами', 'Dwarfgate Herb Glade')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
