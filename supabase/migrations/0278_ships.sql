-- v0.37.2 "Ships of Your Own" (Arsen, 2026-12-23: "to get ships and islands, player must paid money and build ship with resourses, and it must be availible to craft many
-- different ships with differents details from any resourses", "ports where you can begin constructing a ship and set sail anywhere across the sea, moving step-by-step",
-- "pay a substantial sum to obtain a license that grants permission to use shipyards in cities").
-- Written by scripts/seagen.ts from scripts/ships/body.sql: the 634 waters are cut out of the map, the rest stands in body.sql. Re-runnable. Guns and sea battles come later.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The sea: 634 waters, the areas a ship crosses one by one
-- ---------------------------------------------------------------------------------------------------------------
-- kind: 1 home waters, 2 the outer ocean, 3 the dark water, 4 the edge of the world. near: the waters next to it. shore: the lands it touches. poly: its outline, x and y in turn.
-- Every water is a place as well (zones 'sea_<id>', in no land), so a hero at sea fishes, chats and meets people the way they do on land.
create table if not exists public.sea_waters (
  id int primary key,
  x numeric not null, y numeric not null,
  kind int not null check (kind between 1 and 4),
  level int not null,                -- of its fish and its wrecks
  near int[] not null,
  shore text[] not null default '{}',
  poly numeric[] not null
);
alter table public.sea_waters enable row level security;
drop policy if exists "content is public" on public.sea_waters;
create policy "content is public" on public.sea_waters for select using (true);

-- A water lies in no land.
alter table public.zones alter column region drop not null;

create temp table tv_sea (id int primary key, name text, about text, level int, x numeric, y numeric, kind int, near int[], shore text[], poly numeric[]) on commit drop;
insert into tv_sea values
  (1, 'Gull Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 31, -2.03, 17.17, 1, '{2,4}', '{hollin_farm,kl_hollow_wildlands,withered_reach,kl_hook_thornwastes,kl_withermoor}', '{-0.6,16.07,-0.82,19.49,-2.03,19.4,-4.06,17.18,-4.12,16.83,-3.11,15.84,-1.2,15.66}'),
  (2, 'Gull Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 25, 0.68, 17.35, 1, '{1,3,5}', '{hearthmoor_vale,hollin_farm,kl_withermoor,obsidian_flats}', '{2.1,16.77,1.89,18.46,0.34,19.88,-0.42,19.78,-0.82,19.49,-0.6,16.07,0.97,15.66}'),
  (3, 'Gull Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 17, 3.34, 17.67, 1, '{2,5}', '{sulphur_springs,ashfall_ridge,obsidian_flats}', '{3.82,16.26,4.8,18.68,4.62,19.05,1.89,18.46,2.1,16.77}'),
  (4, 'Gull Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 18, -4.25, 19.2, 1, '{1,7}', '{kl_hollow_wildlands,hollin_farm}', '{-6.06,19.72,-4.06,17.18,-2.03,19.4,-4.28,21.16}'),
  (5, 'Gull Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 10, 2.89, 19.77, 1, '{2,3,6}', '{quarry_road,ashfall_ridge}', '{4.04,21.1,0.52,20.08,0.34,19.88,1.89,18.46,4.62,19.05,4.76,19.94}'),
  (6, 'Herring Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 28, 5.73, 21.55, 1, '{5,8}', '{ashen_cauldron,molten_falls,ashfall_ridge}', '{6.72,20.58,6.85,22.58,5.73,23.35,5.44,23.31,4.04,21.36,4.04,21.1,4.76,19.94}'),
  (7, 'Lantern Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 38, -6.2, 21.6, 1, '{4,9}', '{kl_barb_thornwastes,kl_bramblethorn,kl_briar_thornwastes,kl_hollow_wildlands}', '{-6.06,19.72,-4.28,21.16,-4.28,21.3,-5.61,23.34,-8.13,21.56,-8.12,20.24,-6.95,19.67}'),
  (8, 'Herring Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 5, 3.68, 23.02, 1, '{6,10}', '{quarry_road,eastmarch}', '{2.07,23.19,4.04,21.36,5.44,23.31,3.47,24.88,3.19,24.8}'),
  (9, 'Lantern Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 5, -3.78, 23.17, 1, '{7,12}', '{hollin_farm,millbrook,kl_grave_thornwastes}', '{-4.28,21.3,-2.15,23.22,-3.13,24.84,-4.35,25.17,-5.6,23.35,-5.61,23.34}'),
  (10, 'Herring Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 23, 5.33, 25.09, 1, '{8,11,39,75}', '{molten_falls}', '{5.73,23.35,6.93,25.6,5.83,27.49,4.85,27.41,3.47,24.88,5.44,23.31}'),
  (11, 'Herring Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 5, 2.65, 26.57, 1, '{10,58,75}', '{eastmarch}', '{0.11,26.88,3.19,24.8,3.47,24.88,4.85,27.41,3.04,28.71}'),
  (12, 'Lantern Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 21, -2.85, 26.61, 1, '{9,51,58,71,91}', '{millbrook,kl_grave_thornwastes}', '{-4.35,25.17,-3.13,24.84,-0.29,27.01,-0.93,27.92,-4.02,28.67,-5,27.89,-5.17,26.96}'),
  (13, 'Cormorant Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 32, 26.87, -4.86, 1, '{57,60,65}', '{kl_sun_glasslands,kl_sand_glasslands,kl_bell_sumps}', '{26.49,-7.41,28.77,-4.53,27.27,-2.98,25.06,-3.59,25.57,-7.2,26.05,-7.56}'),
  (14, 'Idol Bay Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 39, 12.38, 24.41, 1, '{29,56,74}', '{il_idol_bay,wyrmscar,ember_deeps,warbanner_hill}', '{14.26,24.35,13.23,25.9,12.42,26.1,10.41,25.12,11.72,22.61,12.56,22.3,13.51,22.61}'),
  (15, 'Cormorant Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 37, 27.33, 2.68, 1, '{26,47,66}', '{sandglass_city,sunken_oasis}', '{28.26,1.23,29.05,4.24,26.27,4.4,25.21,3.31,25.2,3.19,26.81,1.03}'),
  (16, 'Old Rope Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 30, -26.7, -6.63, 1, '{22,62,64}', '{kl_knight_gravefields,kl_bracken_reedbeds,kl_reed_blightwood}', '{-25.94,-8.32,-25.47,-5.37,-25.99,-4.36,-26.68,-4.24,-27.09,-4.33,-28.22,-6,-27.09,-8.64}'),
  (17, 'Widow''s Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 36, 7.04, -26.68, 1, '{63,77,82}', '{glacier_maw,kl_sleetfrost,kl_sleetgrav}', '{7.97,-24.82,5.29,-26.11,4.53,-27.45,6.22,-28.27,8.59,-27.59,9.25,-25.81,9.22,-25.69}'),
  (18, 'Cooper''s Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 32, -22.45, -16.09, 1, '{19,38,69,79}', '{kl_bannerchapel,kl_shield_eyries}', '{-20.97,-15.65,-22.47,-14.21,-23.88,-15.11,-23.92,-16.77,-22.06,-18.04,-20.91,-17.27}'),
  (19, 'Old Rope Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 32, -24.17, -13.4, 1, '{18,22,67,69}', '{kl_lancechapel,kl_greycloister}', '{-22.45,-14.1,-23.06,-12.36,-24.46,-11.55,-25.42,-12,-25.72,-14.28,-23.88,-15.11,-22.47,-14.21}'),
  (20, 'Bellquay Roads', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 31, 23.08, -15.21, 1, '{53,61,84}', '{kl_weep_rotfens,kl_mournblight,kl_tidesump}', '{24.57,-15.99,24.14,-12.88,22.48,-13.05,21.3,-15.75,21.44,-16.26,23.24,-16.93}'),
  (21, 'Saltcellar Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 35, 1.67, -27.59, 1, '{25,68,72}', '{frostfang_peaks,kl_sleetfrost}', '{2.8,-26.26,-0.29,-26.45,-0.46,-26.67,-0.44,-27.9,1.55,-29.29,4.31,-27.51}'),
  (22, 'Old Rope Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 32, -25.72, -10.15, 1, '{16,19,67,73}', '{kl_greycloister,kl_lanceaerie,kl_knight_gravefields}', '{-24.46,-11.55,-24.15,-10.27,-25.55,-8.44,-25.94,-8.32,-27.09,-8.64,-27.12,-8.68,-26.84,-11.37,-25.42,-12}'),
  (23, 'Nine Oars Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 32, 25.59, -10.59, 1, '{61,65,76}', '{kl_bell_sumps,kl_weep_rotfens}', '{25.59,-12.71,27.27,-10.51,26.04,-8.06,24.09,-10.54,24.27,-12.77}'),
  (24, 'Mosshithe Roads', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 26, -26.87, 6.79, 1, '{41,45,87,90}', '{kl_hazeloak,kl_bracken_old_groves,kl_brackenblight}', '{-27.28,9.3,-29.03,5.92,-28.76,5.54,-26.18,4.83,-25.51,5.34,-24.86,6.89,-25.11,8.76}'),
  (25, 'Kaldhavn Roads', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 32, -2.56, -27.63, 1, '{21,34,68,78}', '{kl_rimespire,kl_kald_glaciers}', '{-0.46,-26.67,-3.1,-26.12,-4.54,-26.82,-4.73,-28.32,-4.51,-28.69,-1.44,-28.98,-0.44,-27.9}'),
  (26, 'Cormorant Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 41, 27.75, -0.42, 1, '{15,57,66}', '{kl_sun_glasslands,cl_gianthaven,sunken_oasis}', '{26.24,-0.04,27.56,-2.1,29.33,-0.97,29.16,0.48,28.26,1.23,26.81,1.03}'),
  (27, 'Whistle Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 38, -12.81, 24.63, 1, '{28,30,70}', '{kl_rotheath,kl_bleak_wildlands}', '{-13.08,22.9,-11.22,24.83,-11.8,26.04,-14.83,25.37,-14.86,25.3,-13.45,22.84}'),
  (28, 'Whistle Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 37, -15.32, 23.19, 1, '{27,35,96,101}', '{kl_barbruin,kl_bleak_wildlands}', '{-13.45,22.84,-14.86,25.3,-17.08,24.41,-17.53,23.5,-15.93,21.19,-15.2,21.09,-14.16,21.62}'),
  (29, 'Tar Barrel Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 22, 15.6, 23.03, 1, '{14,31,74,100,106}', '{warbanner_hill}', '{16.7,24.87,14.26,24.35,13.51,22.61,16.16,20.59,16.28,20.6,18.14,22.99,18,23.88}'),
  (30, 'Lantern Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 38, -10.07, 25.93, 1, '{27,51,70,105}', '{kl_rotheath,kl_barb_thornwastes,kl_grave_thornwastes}', '{-11.8,26.04,-11.22,24.83,-9.43,23.96,-8.35,25.06,-8.19,25.66,-9.62,28.17,-11.29,27.77}'),
  (31, 'Cindermouth Roads', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 24, 18.8, 20.53, 1, '{29,50,100}', '{cinder_fields,kl_ember_lavafields}', '{22.16,20.82,18.14,22.99,16.28,20.6,18.02,18.41,19.62,18}'),
  (32, 'Oyster Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 49, -27.78, -2.1, 1, '{55,62,81}', '{kl_reed_blightwood}', '{-26.68,-4.24,-26.93,-0.05,-27.07,0.01,-29.27,-0.93,-28.87,-3.29,-27.09,-4.33}'),
  (33, 'Widow''s Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 33, 11.59, -25.36, 1, '{52,63,89}', '{kl_grey_sumps,kl_sleetgrav}', '{13.07,-24.2,10.54,-24.27,9.22,-25.69,9.25,-25.81,11.78,-27.02,13.57,-25.68}'),
  (34, 'Pilot''s Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 33, -6.65, -27.1, 1, '{25,59,86}', '{kl_greywyrm,kl_kald_glaciers}', '{-5.02,-26.26,-8.48,-25.86,-7.4,-28.56,-4.73,-28.32,-4.54,-26.82}'),
  (35, 'Whistle Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 20, -18.02, 21.31, 1, '{28,49,88,101}', '{kl_hookwild}', '{-17.7,19.48,-15.93,21.19,-17.53,23.5,-19.76,22.85,-19.96,20.7,-19.25,19.83}'),
  (36, 'Bannerhaven Roads', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 32, -17.71, -21.62, 1, '{38,54,98}', '{kl_marlabbey,kl_holy_shrines,kl_rookfield}', '{-18.04,-24.08,-15.98,-22.22,-16.09,-21.07,-17.31,-19.58,-18.58,-19.87,-20.05,-21.45}'),
  (37, 'Mackerel Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 35, -22.39, 16.75, 1, '{43,49,95}', '{kl_thorn_thickets,kl_reed_withered_groves}', '{-21.16,15.71,-20.85,17.29,-23.73,19.2,-24.35,16.22,-22.48,14.89}'),
  (38, 'Cooper''s Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 33, -20.39, -19.14, 1, '{18,36,79,85}', '{kl_rookfield,kl_shield_eyries}', '{-18.58,-19.87,-20.18,-17.48,-20.91,-17.27,-22.06,-18.04,-22.19,-18.7,-20.42,-21.45,-20.05,-21.45}'),
  (39, 'Herring Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 39, 8.17, 26.75, 1, '{10,56,75,97}', '{molten_falls,wyrmscar}', '{5.83,27.49,6.93,25.6,9.16,24.99,9.81,25.3,9.48,27.99,7.41,29.17}'),
  (40, 'Blue Shawl Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 32, 26.16, 9.94, 1, '{44,47,92,94}', '{kl_myrrhglass,kl_lionflame}', '{28.17,10.62,26.04,12.2,24.59,11.56,24.43,10.46,25.9,7.64,27.78,8.29}'),
  (41, 'Oyster Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 29, -27.78, 3.5, 1, '{24,55,90}', '{kl_moss_sedgemarsh,kl_hazeloak}', '{-27.6,1.8,-26.12,3.55,-26.18,4.83,-28.76,5.54,-29.38,2.72}'),
  (42, 'Tern Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 33, 19.87, -19.79, 1, '{48,53,83}', '{kl_weepdeep}', '{19.63,-21.92,21.52,-19.7,20.35,-18.21,17.72,-19.97}'),
  (43, 'Mackerel Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 32, -24.2, 14.2, 1, '{37,45,95,114}', '{kl_ivy_sedgemarsh,kl_reed_withered_groves,kl_yewoak}', '{-23.41,12.56,-22.49,13.82,-22.48,14.89,-24.35,16.22,-27.11,14.75,-27.16,13.94,-24.1,12.29}'),
  (44, 'Lionhaven Roads', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 31, 24.44, 13.81, 1, '{40,50,92,103}', '{kl_goldshard,kl_honey_firesands,kl_myrrhglass}', '{26.53,13.97,24.65,16.44,22.5,15.12,22.43,14.25,23.75,12.01,24.59,11.56,26.04,12.2}'),
  (45, 'Mackerel Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 32, -25.75, 11.33, 1, '{24,43,99,114}', '{kl_yewoak,kl_brackenblight}', '{-24.69,9.06,-24.1,12.29,-27.16,13.94,-27.49,13.48,-27.53,9.6,-27.28,9.3,-25.11,8.76}'),
  (46, 'Pilot''s Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 33, -12.01, -25.45, 1, '{54,59,80,93}', '{kl_hartpeak,kl_draug_glaciers}', '{-10.42,-24.7,-13.49,-23.99,-14.14,-25.59,-12.86,-27,-10.28,-26.5,-9.64,-25.73}'),
  (47, 'Blue Shawl Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 35, 27.52, 5.99, 1, '{15,40,94,102}', '{sandglass_city,kl_lionflame}', '{25.7,7.37,26.27,4.4,29.05,4.24,29.05,4.24,29.56,7.04,27.78,8.29,25.9,7.64}'),
  (48, 'Tern Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 33, 17.49, -22.11, 1, '{42,52,104}', '{kl_brinedeep,kl_greytrench}', '{19.63,-21.92,17.72,-19.97,17.72,-19.96,15.9,-21.47,15.75,-22.59,17.53,-24.74,17.91,-24.73,19.7,-22.3}'),
  (49, 'Whistle Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 38, -20.94, 18.92, 1, '{35,37,88}', '{kl_hookwild,kl_thorn_thickets}', '{-20.23,17.59,-19.25,19.83,-19.96,20.7,-23.83,19.56,-23.73,19.2,-20.85,17.29}'),
  (50, 'Tar Barrel Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 28, 22.22, 17.44, 1, '{31,44,103,110,124}', '{kl_ember_lavafields,kl_goldshard}', '{22.16,20.82,19.62,18,20.04,16.49,22.5,15.12,24.65,16.44,24.89,17.25,23.26,20.55,22.57,20.92}'),
  (51, 'Lantern Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 38, -7.46, 27.41, 1, '{12,30,91,105}', '{kl_grave_thornwastes}', '{-9.62,28.17,-8.19,25.66,-5.17,26.96,-5,27.89,-8.39,29.91}'),
  (52, 'Tern Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 34, 14.95, -24.21, 1, '{33,48,89,109}', '{kl_greytrench,kl_grey_sumps}', '{17.53,-24.74,15.75,-22.59,13.36,-23.3,13.07,-24.2,13.57,-25.68,15.41,-26.55}'),
  (53, 'Nine Oars Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 40, 22, -18.12, 1, '{20,42,84}', '{cl_cairnvia,kl_tidesump,kl_weepdeep}', '{21.89,-19.74,23.45,-18.15,23.24,-16.93,21.44,-16.26,20.36,-17.67,20.35,-18.21,21.52,-19.7}'),
  (54, 'Limpet Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 32, -15.56, -24, 1, '{36,46,93,98,117}', '{kl_hartpeak,kl_marlabbey}', '{-14.14,-25.59,-13.49,-23.99,-13.61,-23.26,-15.98,-22.22,-18.04,-24.08,-18.1,-25.31,-16.77,-26.36}'),
  (55, 'Oyster Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -29.09, 0.96, 1, '{32,41,90}', '{cl_motherpulse,cl_witherweep,kl_moss_sedgemarsh}', '{-27.6,1.8,-29.38,2.72,-30.14,2.38,-30.48,1.4,-29.35,-0.9,-29.27,-0.93,-27.07,0.01}'),
  (56, 'Little Auntie Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 37, 11.05, 27.11, 1, '{14,39,97}', '{il_idol_bay,il_little_auntie,wyrmscar}', '{12.42,26.1,11.9,28.26,11.25,28.78,9.48,27.99,9.81,25.3,10.41,25.12}'),
  (57, 'Cormorant Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 44, 29.16, -2.63, 1, '{13,26}', '{cl_marrowcrag,cl_moorsump,cl_gianthaven,kl_sun_glasslands}', '{29.2,-4.56,30.57,-2.35,30.28,-1.56,29.33,-0.97,27.56,-2.1,27.27,-2.98,28.77,-4.53}'),
  (58, 'Keeper''s Folly Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 24, 0.94, 29.3, 1, '{11,12,71,75,108}', '{il_keepers_folly,millbrook}', '{2.21,30.69,-0.33,30.6,-0.93,27.92,-0.29,27.01,0,26.87,0.11,26.88,3.04,28.71,2.86,30.25}'),
  (59, 'Pilot''s Shallows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -8.96, -28.02, 1, '{34,46,80,86}', '{cl_searerg,kl_draug_glaciers}', '{-10.28,-26.5,-10.19,-29.02,-8.05,-29.47,-7.4,-28.56,-8.48,-25.86,-8.7,-25.68,-9.64,-25.73}'),
  (60, 'Cormorant Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 42, 28.88, -6.46, 1, '{13,65}', '{cl_grave_grey_wood,cl_hollowvia,cl_marrowcrag}', '{29.55,-8.02,30.31,-5.72,30.16,-5.29,29.2,-4.56,28.77,-4.53,26.49,-7.41}'),
  (61, 'Nine Oars Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 43, 25.79, -14.83, 1, '{20,23,76,84}', '{cl_legion_cliffs,cl_varrvia}', '{26.27,-16.39,27.29,-14.58,27.18,-13.81,25.59,-12.71,24.27,-12.77,24.14,-12.88,24.57,-15.99,26.01,-16.49}'),
  (62, 'Old Rope Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -29.37, -4.82, 1, '{16,32,64,81}', '{cl_eldercrown,cl_thornmould}', '{-28.87,-3.29,-30.84,-4.08,-30.5,-5.68,-29.57,-6.28,-28.22,-6,-27.09,-4.33}'),
  (63, 'Widow''s Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, 10.37, -27.91, 1, '{17,33,77,89}', '{cl_scorchsteppe,cl_ruincrater}', '{9.27,-28.97,10.23,-29.34,11.91,-28.63,11.78,-27.02,9.25,-25.81,8.59,-27.59}'),
  (64, 'Last Wharf Roads', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -28.81, -7.53, 1, '{16,62,73}', '{cl_thornmould,last_wharf_land}', '{-27.09,-8.64,-28.22,-6,-29.57,-6.28,-30.09,-8.46,-29.21,-9.12,-27.12,-8.68}'),
  (65, 'Varrow Landing Roads', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 41, 28.33, -9.21, 1, '{13,23,60,76}', '{varrow_landing_land,cl_grave_grey_wood,kl_bell_sumps}', '{29.07,-10.83,29.85,-8.42,29.55,-8.02,26.49,-7.41,26.05,-7.56,26.04,-8.06,27.27,-10.51,28.93,-10.9}'),
  (66, 'Wet Sleeve Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 47, 29.79, 2.04, 1, '{15,26,102}', '{cl_tide_giant_moors,cl_reed_cliffs,cl_gianthaven}', '{30.79,1.22,31.14,3.05,30.93,3.5,29.05,4.24,29.05,4.24,28.26,1.23,29.16,0.48}'),
  (67, 'Old Rope Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -26.99, -13.03, 1, '{19,22,69,73}', '{cl_elderspore,cl_seedweep,cl_gnarlholt}', '{-28.2,-12,-28.41,-12.88,-27.23,-14.56,-26.5,-14.71,-25.72,-14.28,-25.42,-12,-26.84,-11.37}'),
  (68, 'Dustwater Roads', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 50, 0, -29.98, 1, '{21,25,72,78}', '{cl_obsidglim,dustwater_land,cl_dunevault}', '{-1.44,-28.98,-1.36,-30.86,-1.12,-31.09,0.82,-31.09,1.58,-30.35,1.55,-29.29,-0.44,-27.9}'),
  (69, 'Cooper''s Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -25.35, -16.02, 1, '{18,19,67,79}', '{cl_gnarlholt,cl_seed_rot_gardens}', '{-26.5,-14.71,-26.47,-16.6,-25.17,-17.47,-23.92,-16.77,-23.88,-15.11,-25.72,-14.28}'),
  (70, 'Free Bench Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 36, -13.31, 26.89, 1, '{27,30,96,105}', '{il_free_bench}', '{-13.17,29.05,-14.93,26.26,-14.83,25.37,-11.8,26.04,-11.29,27.77,-13.06,29.07}'),
  (71, 'Tallow Head Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 23, -2.04, 29.96, 1, '{12,58,91}', '{il_keepers_folly,il_tallow_head,il_oilcan_cay}', '{-0.93,27.92,-0.33,30.6,-0.72,31.17,-1.23,31.41,-3.82,30.92,-4.02,28.67}'),
  (72, 'Saltcellar Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 51, 3.14, -29.88, 1, '{21,68,82}', '{cl_dunevault,cl_glass_burnt_plain}', '{4.29,-30.63,4.33,-27.51,4.31,-27.51,1.55,-29.29,1.58,-30.35,3.03,-31.22}'),
  (73, 'Kettle Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -28.19, -10.41, 1, '{22,64,67}', '{last_wharf_land,cl_elderspore}', '{-26.84,-11.37,-27.12,-8.68,-29.21,-9.12,-29.55,-10.94,-28.2,-12}'),
  (74, 'Idol Bay Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 37, 14.94, 26.1, 1, '{14,29,106,107}', '{il_idol_bay}', '{16.5,26.79,14.6,27.48,13.23,25.9,14.26,24.35,16.7,24.87}'),
  (75, 'Sandpiper Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 16, 4.94, 29.77, 1, '{10,11,39,58,97,108,130}', '{}', '{5.33,32.07,2.86,30.25,3.04,28.71,4.85,27.41,5.83,27.49,7.41,29.17,7.42,31.56}'),
  (76, 'Nine Oars Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 42, 27.64, -12.15, 1, '{23,61,65}', '{cl_marrow_sinks,cl_varrvia}', '{28.73,-13.02,28.93,-10.9,27.27,-10.51,25.59,-12.71,27.18,-13.81}'),
  (77, 'Widow''s Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, 7.77, -29.19, 1, '{17,63,82}', '{cl_scorchsteppe,cl_ash_singing_flats,cl_scorchmount}', '{7.81,-30.79,9.27,-28.97,8.59,-27.59,6.22,-28.27,6.97,-30.7,7.31,-30.87}'),
  (78, 'Ferry Bell Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 50, -2.8, -30.1, 1, '{25,68,86}', '{cl_sun_dune_sea,cl_obsidglim}', '{-4.63,-30.46,-3.06,-31.35,-1.36,-30.86,-1.44,-28.98,-4.51,-28.69}'),
  (79, 'Cooper''s Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -24.02, -18.38, 1, '{18,38,69,85}', '{cl_seed_rot_gardens,cl_hollowholt}', '{-23.92,-16.77,-25.17,-17.47,-25.36,-18.41,-24.29,-19.89,-24,-19.95,-22.19,-18.7,-22.06,-18.04}'),
  (80, 'Pilot''s Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -11.49, -28.12, 1, '{46,59,93}', '{cl_kharforge,cl_khar_dark_halls}', '{-12.58,-29.22,-10.36,-29.17,-10.19,-29.02,-10.28,-26.5,-12.86,-27,-13.11,-28.8}'),
  (81, 'Oyster Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -30.29, -2.53, 1, '{32,62}', '{cl_gall_spore_fields,cl_elder_thorn_sea,cl_eldercrown,cl_witherweep}', '{-30.85,-1.31,-31.65,-3.09,-31.33,-3.8,-30.84,-4.08,-28.87,-3.29,-29.27,-0.93,-29.35,-0.9}'),
  (82, 'Widow''s Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 52, 5.47, -29.91, 1, '{17,72,77}', '{cl_glass_burnt_plain,cl_ash_singing_flats}', '{6.97,-30.7,6.22,-28.27,4.53,-27.45,4.33,-27.51,4.29,-30.63,5.3,-31.27}'),
  (83, 'Tern Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 48, 21.7, -21.34, 1, '{42,104,115}', '{cl_reedspire,cl_cairnvia}', '{21.98,-23.18,23.2,-22.04,23.27,-21.16,21.89,-19.74,21.52,-19.7,19.63,-21.92,19.7,-22.3}'),
  (84, 'Nine Oars Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 47, 24.81, -17.65, 1, '{20,53,61}', '{cl_mistsump,cl_cairnvia,cl_cairn_wreck_coast}', '{25.8,-18.48,26.01,-16.49,24.57,-15.99,23.24,-16.93,23.45,-18.15,24.73,-19.01}'),
  (85, 'Cooper''s Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -22.53, -20.53, 1, '{38,79,98,111}', '{cl_weep_spore_fields}', '{-20.42,-21.45,-22.19,-18.7,-24,-19.95,-23.32,-21.72,-21.74,-22.28}'),
  (86, 'Pilot''s Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 53, -6.4, -29.87, 1, '{34,59,78}', '{cl_searerg,cl_storm_dark_halls,cl_ashforge,cl_sun_dune_sea}', '{-4.73,-28.32,-7.4,-28.56,-8.05,-29.47,-7.89,-30.37,-7.13,-31.03,-4.91,-30.75,-4.63,-30.46,-4.51,-28.69}'),
  (87, 'Ribcage Reef Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -29.57, 8.19, 1, '{24,90,99,113}', '{il_ribcage_reef}', '{-29.03,5.92,-27.28,9.3,-27.53,9.6,-29.77,9.81,-31.46,8.06,-31.55,7.64,-30.51,6.26}'),
  (88, 'Plaice Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 38, -21.75, 21.66, 1, '{35,49,101,121,127}', '{}', '{-23.83,19.56,-19.96,20.7,-19.76,22.85,-21.35,24.08,-23.67,22.72,-24.09,19.82}'),
  (89, 'Net-Mender''s Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, 13.32, -27.68, 1, '{33,52,63,109,112}', '{cl_ruincrater,cl_dust_dark_halls}', '{13.88,-28.95,15.45,-27.07,15.41,-26.55,13.57,-25.68,11.78,-27.02,11.91,-28.63,12.26,-28.9}'),
  (90, 'Oyster Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -30.51, 4.1, 1, '{24,41,55,87,113}', '{cl_bramblegrave,cl_motherpulse}', '{-30.51,6.26,-31.85,4.66,-31.63,3.29,-30.14,2.38,-29.38,2.72,-28.76,5.54,-29.03,5.92}'),
  (91, 'Oilcan Cay Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 25, -5.75, 30.28, 1, '{12,51,71,105,116,136}', '{il_oilcan_cay}', '{-4.26,31.57,-7.21,32.25,-8.48,31.48,-8.39,29.91,-5,27.89,-4.02,28.67,-3.82,30.92}'),
  (92, 'Second Step Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 43, 28.24, 12.75, 1, '{40,44,94,103,125}', '{il_second_step}', '{30.2,11.58,29.77,13.7,29,14.56,28.74,14.66,26.53,13.97,26.04,12.2,28.17,10.62}'),
  (93, 'Limpet Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -14.49, -27.7, 1, '{46,54,80,117,119}', '{cl_khar_dark_halls}', '{-16.61,-28.13,-14.44,-29.3,-13.11,-28.8,-12.86,-27,-14.14,-25.59,-16.77,-26.36}'),
  (94, 'Giant''s Heel Shallows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 47, 29.86, 9.32, 1, '{40,47,92,102}', '{il_giants_heel,il_stumble,il_toe_rock}', '{30.96,7.48,31.35,8.73,30.67,11.15,30.34,11.52,30.2,11.58,28.17,10.62,27.78,8.29,29.56,7.04}'),
  (95, 'Mackerel Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 35, -25.94, 17.48, 1, '{37,43,114,121,139}', '{}', '{-24.35,16.22,-23.73,19.2,-23.83,19.56,-24.09,19.82,-27.82,19.92,-28.56,16.76,-27.11,14.75}'),
  (96, 'Free Bench Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 36, -16.64, 26.51, 1, '{28,70,101,118}', '{il_free_bench}', '{-14.83,25.37,-14.93,26.26,-16.55,27.99,-18.61,27.06,-17.08,24.41,-14.86,25.3}'),
  (97, 'Little Auntie Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 37, 9.88, 29.76, 1, '{39,56,75,128}', '{il_little_auntie}', '{7.41,29.17,9.48,27.99,11.25,28.78,11.55,30.87,11.47,31.02,7.65,31.76,7.42,31.56}'),
  (98, 'Limpet Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -20.49, -23.75, 1, '{36,54,85,111,117,133}', '{}', '{-18.04,-24.08,-20.05,-21.45,-20.42,-21.45,-21.74,-22.28,-22.22,-24.61,-21.1,-26.5,-18.1,-25.31}'),
  (99, 'Ribcage Reef Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 42, -29.27, 11.36, 1, '{45,87,114,131}', '{il_ribcage_reef}', '{-27.49,13.48,-30.9,12.62,-31.01,11.68,-29.77,9.81,-27.53,9.6}'),
  (100, 'Tar Barrel Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 40, 20.56, 23.78, 1, '{29,31,106,124,129}', '{}', '{22.96,23.81,20.39,26.03,18,23.88,18.14,22.99,22.16,20.82,22.57,20.92}'),
  (101, 'Whistle Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 38, -19.12, 25.08, 1, '{28,35,88,96,118,122}', '{}', '{-17.08,24.41,-18.61,27.06,-19.22,27.28,-21.36,24.31,-21.35,24.08,-19.76,22.85,-17.53,23.5}'),
  (102, 'Giant''s Heel Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 50, 31.1, 5.33, 1, '{47,66,94}', '{cl_reed_cliffs,cl_sunk_old_road,il_giants_heel}', '{30.93,3.5,32.52,4.9,32.56,6.52,30.96,7.48,29.56,7.04,29.05,4.24}'),
  (103, 'First Step Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 43, 27.23, 15.95, 1, '{44,50,92,110}', '{il_first_step}', '{28.74,14.66,28.16,17.78,27.91,17.99,24.89,17.25,24.65,16.44,26.53,13.97}'),
  (104, 'Tern Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 49, 20.54, -24.35, 1, '{48,83,109,115,134,142}', '{}', '{21.28,-26.5,22.36,-24.79,21.98,-23.18,19.7,-22.3,17.91,-24.73,20.05,-26.78}'),
  (105, 'Long Supper Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 36, -11.05, 29.96, 1, '{30,51,70,91,120,136,146}', '{}', '{-12.07,32.06,-13.06,29.07,-11.29,27.77,-9.62,28.17,-8.39,29.91,-8.48,31.48,-10.34,32.63}'),
  (106, 'Tanglefoot Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 35, 18.17, 26.43, 1, '{29,74,100,107,129,137}', '{il_tanglefoot}', '{20.43,26.76,19,27.95,17.08,27.53,16.5,26.79,16.7,24.87,18,23.88,20.39,26.03}'),
  (107, 'Talking Shore Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 37, 15.75, 28.32, 1, '{74,106}', '{il_tanglefoot,il_talking_shore,il_little_auntie,il_idol_bay}', '{17.08,27.53,16.41,29.4,14.48,29.36,14.26,28.73,14.6,27.48,16.5,26.79}'),
  (108, 'Keeper''s Folly Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 24, 3.03, 32.38, 1, '{58,75,130,132}', '{il_keepers_folly}', '{3.99,34.19,1.74,33.26,2.21,30.69,2.86,30.25,5.33,32.07}'),
  (109, 'Net-Mender''s Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, 17.64, -27.37, 1, '{52,89,104,112,140,142}', '{}', '{17.53,-24.74,15.41,-26.55,15.45,-27.07,17.15,-29.24,19.35,-28.78,20.05,-26.78,17.91,-24.73}'),
  (110, 'Tar Barrel Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 46, 26.36, 19.49, 1, '{50,103,124,135}', '{}', '{27.91,17.99,28.44,21.93,28.29,22.04,23.26,20.55,24.89,17.25}'),
  (111, 'Grey Goose Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -23.47, -23.14, 1, '{85,98,133}', '{cl_weep_spore_fields,cl_briarwild}', '{-21.74,-22.28,-23.32,-21.72,-24.72,-22.7,-24.56,-24.3,-22.22,-24.61}'),
  (112, 'Net-Mender''s Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, 15.23, -29.27, 1, '{89,109,140}', '{cl_dust_dark_halls,cl_khar_slag_fields,cl_bonedeep}', '{15.45,-27.07,13.88,-28.95,14.64,-30.61,15.45,-30.85,16.62,-30.35,17.15,-29.24}'),
  (113, 'Dropped Ring Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -32.63, 5.89, 1, '{87,90,126,138,143}', '{cl_bramblegrave}', '{-33.22,7.36,-34.24,5.95,-34.04,4.99,-31.85,4.66,-30.51,6.26,-31.55,7.64}'),
  (114, 'Mackerel Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 42, -30.07, 14.49, 1, '{43,45,95,99,131,139,153}', '{}', '{-28.56,16.76,-32.49,16.26,-32.26,13.98,-30.9,12.62,-27.49,13.48,-27.16,13.94,-27.11,14.75}'),
  (115, 'Cork Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 49, 23.79, -23.58, 1, '{83,104,134}', '{cl_brackvia,cl_reedspire,cl_ghostvia}', '{25.16,-24.5,24.69,-22.79,23.2,-22.04,21.98,-23.18,22.36,-24.79,24.87,-25.03,24.89,-25.02}'),
  (116, 'Moth Island Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 25, -5.04, 33.38, 1, '{91,136,152}', '{il_oilcan_cay,il_moth_island}', '{-4.26,31.57,-3.57,33.47,-5.19,35.11,-6.33,34.87,-7.21,32.25}'),
  (117, 'Limpet Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -18.77, -28.09, 1, '{54,93,98,119,133,148,157,169}', '{}', '{-20.89,-29.9,-17.73,-29.77,-16.61,-28.13,-16.77,-26.36,-18.1,-25.31,-21.1,-26.5,-21.71,-27.8,-21.52,-29.58}'),
  (118, 'Blackmail Point Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 36, -17.72, 28.9, 1, '{96,101}', '{il_blackmail_point,il_dead_mans_vote,il_marooners_key,il_free_bench}', '{-16.43,28.32,-17.02,29.98,-18.19,30.61,-19.31,27.43,-19.22,27.28,-18.61,27.06,-16.55,27.99}'),
  (119, 'Limpet Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -15.79, -30.14, 1, '{93,117,148}', '{cl_cinderpeak,cl_zulforge,cl_khar_dark_halls}', '{-17.21,-30.83,-15.27,-31.33,-14.71,-30.91,-14.44,-29.3,-16.61,-28.13,-17.73,-29.77}'),
  (120, 'Dead Man''s Vote Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 35, -14.14, 30.99, 1, '{105,146,151}', '{il_dead_mans_vote,il_blackmail_point,il_free_bench}', '{-13.89,32.94,-15.26,31.95,-15.35,30.74,-14.17,29.36,-13.17,29.05,-13.06,29.07,-12.07,32.06}'),
  (121, 'Plaice Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 29, -25.81, 22.25, 1, '{88,95,127,139,155,158}', '{}', '{-24.09,19.82,-23.67,22.72,-25.69,24.36,-27.68,23.81,-28.39,20.66,-27.82,19.92}'),
  (122, 'Marooner''s Key Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 29, -21.34, 26.68, 1, '{101,127,147}', '{il_marooners_key,il_purse_key}', '{-21.36,24.31,-19.22,27.28,-19.31,27.43,-20.59,28.19,-21.61,28.17,-22.97,26.59,-22.99,26.43}'),
  (123, 'Talking Shore Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 36, 13.46, 31.45, 1, '{128,144,171}', '{il_little_auntie,il_talking_shore}', '{11.55,30.87,14.2,30.09,14.88,31.63,13.41,33.91,12.81,34.01,11.47,31.02}'),
  (124, 'Tar Barrel Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 42, 25.27, 23.13, 1, '{50,100,110,129,159,172}', '{}', '{27.39,24.94,24.92,25.49,22.96,23.81,22.57,20.92,23.26,20.55,28.29,22.04}'),
  (125, 'Toe Rock Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 46, 31.55, 13.42, 1, '{92,145}', '{il_second_step,il_toe_rock,il_lastfoot}', '{33.07,14.99,29.77,13.7,30.2,11.58,30.34,11.52,33.02,13.17,33.34,14.1,33.19,14.99}'),
  (126, 'Ribcage Reef Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 51, -33.13, 8.95, 1, '{113,131,138,156}', '{il_ribcage_reef}', '{-31.46,8.06,-32.78,10.35,-34.21,10.53,-34.96,9.52,-34.94,9.29,-33.22,7.36,-31.55,7.64}'),
  (127, 'Parley Rock Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 29, -23.66, 24.91, 1, '{88,121,122,155}', '{il_parley_rock}', '{-21.36,24.31,-22.99,26.43,-25.24,25.58,-25.69,24.36,-23.67,22.72,-21.35,24.08}'),
  (128, 'Sandpiper Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 36, 10.46, 32.79, 1, '{97,123,130,165,171}', '{}', '{7.65,31.76,11.47,31.02,12.81,34.01,11.83,35.09,8.69,34.84}'),
  (129, 'Squawk Cay Shallows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 40, 22.63, 26.19, 1, '{100,106,124,159}', '{il_squawk_cay}', '{24.12,27.7,20.76,27.03,20.43,26.76,20.39,26.03,22.96,23.81,24.92,25.49}'),
  (130, 'Sandpiper Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 27, 6.04, 34.29, 1, '{75,108,128,132,160,165}', '{}', '{4.21,35.94,3.99,34.19,5.33,32.07,7.42,31.56,7.65,31.76,8.69,34.84,6.83,37.5,6.38,37.54}'),
  (131, 'Puffin Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 51, -32.78, 11.79, 1, '{99,114,126,153,156}', '{il_ribcage_reef}', '{-32.26,13.98,-34.57,12.21,-34.21,10.53,-32.78,10.35,-31.01,11.68,-30.9,12.62}'),
  (132, 'Smuggler''s Yawn Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 27, 2.03, 34.78, 1, '{108,130,150,160}', '{il_smugglers_yawn,il_keepers_folly}', '{1.92,36.71,0.85,35.68,0.9,33.61,1.74,33.26,3.99,34.19,4.21,35.94}'),
  (133, 'Grey Goose Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -23.8, -25.71, 1, '{98,111,117,157}', '{cl_briarwild,cl_gnarl_hollow_courts}', '{-22.22,-24.61,-24.56,-24.3,-25.1,-24.78,-25.6,-26.87,-21.71,-27.8,-21.1,-26.5}'),
  (134, 'Cork Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 50, 23.53, -26.25, 1, '{104,115,142,164}', '{cl_palecrag}', '{24.43,-27.72,24.87,-25.03,22.36,-24.79,21.28,-26.5,23.33,-28.12}'),
  (135, 'Long Stride Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 46, 29.81, 19.02, 1, '{110,162,166,172}', '{il_first_step,il_long_stride}', '{28.16,17.78,30.52,17.68,31.71,18.62,31.81,19.24,29.6,21.86,28.44,21.93,27.91,17.99}'),
  (136, 'Long Supper Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 29, -8.26, 34.46, 1, '{91,105,116,146,152,199}', '{}', '{-7.21,32.25,-6.33,34.87,-8.71,37.49,-10.44,36.57,-10.34,32.63,-8.48,31.48}'),
  (137, 'Big Auntie Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 42, 20.36, 29.04, 1, '{106}', '{il_squawk_cay,il_big_auntie,il_tanglefoot}', '{20.76,27.03,21.86,30.84,21.57,31.05,18.97,29.87,19,27.95,20.43,26.76}'),
  (138, 'Saltlick Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 49, -34.8, 7.46, 1, '{113,126,143}', '{il_saltlick}', '{-33.22,7.36,-34.94,9.29,-36.31,7.09,-36.21,6.75,-34.24,5.95}'),
  (139, 'Plaice Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 54, -30.59, 18.57, 1, '{95,114,121,153,158,179,186}', '{}', '{-28.39,20.66,-31.54,21.04,-33.33,18.53,-32.89,16.61,-32.49,16.26,-28.56,16.76,-27.82,19.92}'),
  (140, 'Net-Mender''s Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, 18.34, -30.75, 1, '{109,112,142,163,170}', '{cl_bonedeep}', '{17.15,-29.24,16.62,-30.35,18.04,-32.36,19,-32.51,20.54,-30.69,19.35,-28.78}'),
  (141, 'Giant''s Heel Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 50, 35.09, 7.26, 1, '{149,176}', '{il_giants_heel,cl_sunk_old_road,cl_pale_standing_stones}', '{34.42,8.63,33.5,6.84,34.87,6.06,36.76,6.99,36.59,8.35}'),
  (142, 'Net-Mender''s Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, 21.56, -28.74, 1, '{104,109,134,140,164,170}', '{}', '{22.69,-31.07,23.33,-28.12,21.28,-26.5,20.05,-26.78,19.35,-28.78,20.54,-30.69}'),
  (143, 'Dropped Ring Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -35.7, 5.26, 1, '{113,138,161}', '{cl_bramblegore,cl_rootpulse}', '{-36.09,4.03,-34.11,4.87,-34.04,4.99,-34.24,5.95,-36.21,6.75,-37.3,5.03}'),
  (144, 'Feverleaf Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 35, 15.63, 32.85, 1, '{123,171,180}', '{il_feverleaf,il_talking_shore}', '{16.57,31.82,16.99,34.06,15.68,34.83,13.41,33.91,14.88,31.63,16.39,31.67}'),
  (145, 'Lastfoot Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 50, 34.34, 12.47, 1, '{125,149,184}', '{il_lastfoot,il_toe_rock}', '{36.17,12.44,33.34,14.1,33.02,13.17,34.01,10.78,36.28,11.68}'),
  (146, 'Long Supper Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 35, -12.5, 34.34, 1, '{105,120,136,151,183,199}', '{}', '{-13.51,37.46,-14.61,35.3,-13.89,32.94,-12.07,32.06,-10.34,32.63,-10.44,36.57}'),
  (147, 'Rumhollow Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 35, -21.42, 29.66, 1, '{122,178}', '{il_marooners_key,il_rumhollow,il_purse_key}', '{-20.59,28.19,-20.43,31.39,-22.12,31.64,-22.6,29.33,-21.61,28.17}'),
  (148, 'Low Candle Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -18.63, -31.53, 1, '{117,119,169,174}', '{cl_cinderpeak}', '{-17.75,-32.95,-17.21,-30.83,-17.73,-29.77,-20.89,-29.9,-19.35,-33.14}'),
  (149, 'Stumble Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 47, 35.42, 9.78, 1, '{141,145,176,184}', '{il_stumble,il_giants_heel}', '{36.28,11.68,34.01,10.78,33.92,10.65,33.84,9.64,34.42,8.63,36.59,8.35,37.99,10.25,37.98,10.35}'),
  (150, 'Snuffed Light Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 29, -0.01, 36.88, 1, '{132,160,188}', '{il_snuffed_light,il_smugglers_yawn}', '{-1.62,38.09,-1.44,35.97,0.85,35.68,1.92,36.71,1.04,38.88,-1.39,38.45}'),
  (151, 'Dead Man''s Vote Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 35, -15.82, 33.32, 1, '{120,146,154,183}', '{il_dead_mans_vote}', '{-14.61,35.3,-17.62,34.52,-16.95,32.49,-15.26,31.95,-13.89,32.94}'),
  (152, 'Moth Island Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 29, -5.73, 36.76, 1, '{116,136,177,191,199}', '{il_moth_island,il_snuffed_light}', '{-5.19,35.11,-4.4,36.09,-4.31,37.67,-5.15,38.52,-8.39,38.1,-8.71,37.49,-6.33,34.87}'),
  (153, 'Dry Fleet Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 54, -34.51, 14.05, 1, '{114,131,139,156,179,194}', '{il_dry_fleet}', '{-34.57,12.21,-32.26,13.98,-32.49,16.26,-32.89,16.61,-35.86,15.44,-36.45,13.38,-36.32,13.11}'),
  (154, 'Marooner''s Key Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 36, -18.34, 32.47, 1, '{151,178,183}', '{il_dead_mans_vote,il_marooners_key}', '{-18.23,30.69,-16.95,32.49,-17.62,34.52,-18.89,35.06,-20.07,31.5}'),
  (155, 'Parley Rock Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 30, -26.88, 26.1, 1, '{121,127,158,182,195}', '{il_parley_rock}', '{-25.69,24.36,-25.24,25.58,-26.18,27.75,-26.39,27.91,-27.5,27.93,-29.3,25.58,-27.68,23.81}'),
  (156, 'Whitepan Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 50, -36.03, 11.1, 1, '{126,131,153}', '{il_dry_fleet,il_whitepan,il_saltlick}', '{-34.57,12.21,-36.32,13.11,-37.28,11.25,-36.89,9.99,-34.96,9.52,-34.21,10.53}'),
  (157, 'Grey Goose Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -24.52, -28.72, 1, '{117,133,169,181,213}', '{cl_gnarl_hollow_courts}', '{-21.71,-27.8,-25.6,-26.87,-26.23,-27.24,-26.45,-30.3,-23.37,-31.21,-21.52,-29.58}'),
  (158, 'Plaice Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 30, -30.03, 23.21, 1, '{121,139,155,186,195,225}', '{}', '{-28.39,20.66,-27.68,23.81,-29.3,25.58,-30.43,25.72,-32.66,23.29,-31.54,21.04}'),
  (159, 'Squawk Cay Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 42, 26.23, 27.48, 1, '{124,129,172,175,232}', '{il_squawk_cay}', '{29.01,27.18,27.24,29.87,24.26,28.22,24.12,27.7,24.92,25.49,27.39,24.94}'),
  (160, 'Sandpiper Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 29, 3.18, 38.18, 1, '{130,132,150,188,204,269}', '{}', '{1.04,38.88,1.92,36.71,4.21,35.94,6.38,37.54,3.38,41.43,2.38,41.18}'),
  (161, 'Brineback Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 49, -37.77, 6.58, 1, '{143,212}', '{il_saltlick,il_brineback,cl_elder_first_wilds,cl_rootpulse}', '{-37.3,5.03,-36.21,6.75,-36.31,7.09,-37.55,7.79,-39.42,7.24,-39.39,5.5,-38.11,4.89}'),
  (162, 'Long Stride Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 47, 33.64, 18.42, 1, '{135,166,167,243}', '{il_long_stride}', '{34.7,20.59,31.81,19.24,31.71,18.62,33.42,16.68,36.29,18.88}'),
  (163, 'Eel Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, 17.84, -33.97, 1, '{140,170,200}', '{cl_bonedeep,cl_keshmount,cl_duneforge}', '{18.04,-32.36,16.78,-33.3,16.69,-34.47,17.91,-35.46,19.79,-34.66,19,-32.51}'),
  (164, 'Cork Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 50, 24.69, -29.42, 1, '{134,142,168,170,217,234}', '{cl_palecrag}', '{24.66,-32.36,26.76,-29.34,26.04,-28.33,24.43,-27.72,23.33,-28.12,22.69,-31.07,23.68,-32.17}'),
  (165, 'Sandpiper Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 36, 10.12, 37.15, 1, '{128,130,171,204,259}', '{}', '{11.83,35.09,12.78,39.36,9.4,39.99,6.83,37.5,8.69,34.84}'),
  (166, 'Harbour Cat Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 46, 32.36, 21.17, 1, '{135,162,172,243,248}', '{}', '{32.6,23.75,29.6,21.86,31.81,19.24,34.7,20.59,34.54,22.86}'),
  (167, 'Lastfoot Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 51, 35.16, 16.44, 1, '{162,229}', '{il_long_stride,il_lastfoot}', '{36.29,18.88,33.42,16.68,33.32,15.16,36.91,15.3,36.69,18.74}'),
  (168, 'Cork Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 50, 27.53, -27.42, 1, '{164,217,224}', '{cl_varrcrag,cl_mist_giant_moors,cl_ghostvia,cl_palecrag}', '{27.98,-29.39,28.86,-28.17,28.42,-26.3,27.83,-26,26.97,-26.31,26.04,-28.33,26.76,-29.34}'),
  (169, 'Grey Goose Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -21.06, -32.67, 1, '{117,148,157,174,207,213,235}', '{}', '{-19.35,-33.14,-20.89,-29.9,-21.52,-29.58,-23.37,-31.21,-23.37,-32.09,-20.97,-34.77,-20.42,-34.73}'),
  (170, 'Cork Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, 20.84, -32.87, 1, '{140,142,163,164,200,234}', '{}', '{20.54,-30.69,19,-32.51,19.79,-34.66,21.13,-35.36,23.68,-32.17,22.69,-31.07}'),
  (171, 'Two Brothers Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 35, 14.26, 36.22, 1, '{123,128,144,165,180,259,289}', '{}', '{15.68,34.83,16.19,38.89,13.31,39.63,12.78,39.36,11.83,35.09,12.81,34.01,13.41,33.91}'),
  (172, 'Harbour Cat Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 46, 30.17, 24.64, 1, '{124,135,159,166,232,248}', '{}', '{29.6,21.86,32.6,23.75,31.78,27.36,29.01,27.18,27.39,24.94,28.29,22.04,28.44,21.93}'),
  (173, 'Feverleaf Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 37, 20.15, 33.47, 1, '{180,185,237}', '{il_feverleaf,il_big_auntie}', '{18.42,34.24,19.07,32.75,21.33,31.75,22.07,35.01,19.39,35.38}'),
  (174, 'Low Candle Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -18.27, -34.54, 1, '{148,169,210,235}', '{cl_bonereach,cl_saltpit,cl_cinderpeak}', '{-17.83,-35.91,-16.91,-34.31,-17.06,-33.51,-17.75,-32.95,-19.35,-33.14,-20.42,-34.73,-19.34,-35.89}'),
  (175, 'Squawk Cay Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 42, 24.68, 30.29, 1, '{159,185,232,270}', '{il_squawk_cay}', '{25.85,32.75,22.52,30.69,24.26,28.22,27.24,29.87,27.44,32.11}'),
  (176, 'Shrimp Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 50, 38.32, 7.65, 1, '{141,149,221,247}', '{cl_pale_standing_stones,cl_hollow_old_road,cl_reed_standing_stones}', '{36.59,8.35,36.76,6.99,37.04,6.69,39.19,6.33,40.28,7.22,40.38,7.96,37.99,10.25}'),
  (177, 'Snuffed Light Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 29, -3.39, 39.07, 1, '{152,188,191,292}', '{il_snuffed_light}', '{-3.8,42.27,-5.15,38.52,-4.31,37.67,-1.62,38.09,-1.39,38.45,-3.16,42.13}'),
  (178, 'Marooner''s Key Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 35, -20.88, 33.32, 1, '{147,154,183,187,252,262}', '{il_marooners_key}', '{-20.07,31.5,-18.89,35.06,-19.83,36.35,-20.58,36.55,-22.88,34.12,-22.13,31.65,-22.12,31.64,-20.43,31.39}'),
  (179, 'Plaice Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 52, -35.82, 17.38, 1, '{139,153,186,194,240}', '{}', '{-35.57,19.51,-38.37,17.45,-35.86,15.44,-32.89,16.61,-33.33,18.53}'),
  (180, 'Feverleaf Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 37, 17.39, 35.83, 1, '{144,171,173,237,289}', '{il_feverleaf}', '{16.19,38.89,15.68,34.83,16.99,34.06,18.42,34.24,19.39,35.38,17.96,39.34}'),
  (181, 'Grey Goose Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -28.13, -28.46, 1, '{157,213,238,260}', '{cl_gnarl_hollow_courts,cl_mother_first_wilds,cl_bramblepulse}', '{-26.45,-30.3,-26.23,-27.24,-27.68,-26.63,-27.99,-26.68,-29.81,-28.33,-29.83,-29.69,-27.68,-31.02}'),
  (182, 'Gallows Key Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 32, -26.8, 29.74, 1, '{155,187,195,246,272}', '{il_gallows_key,il_rumhollow}', '{-26.39,27.91,-25.25,30.55,-25.28,30.86,-25.94,31.54,-28.9,31.08,-29.13,30.47,-27.5,27.93}'),
  (183, 'Long Supper Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 35, -16.63, 36.45, 1, '{146,151,154,178,199,262,279}', '{}', '{-15.96,39.61,-19.83,36.35,-18.89,35.06,-17.62,34.52,-14.61,35.3,-13.51,37.46,-14.34,38.97}'),
  (184, 'Lastfoot Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 50, 37.91, 12.98, 1, '{145,149,221,229,300}', '{il_lastfoot}', '{40.17,14.5,37.16,14.99,36.17,12.44,36.28,11.68,37.98,10.35,40.8,12.91}'),
  (185, 'Big Auntie Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 42, 23.13, 32.8, 1, '{173,175,237,270}', '{il_big_auntie,il_squawk_cay}', '{22.07,35.01,21.33,31.75,21.57,31.05,21.86,30.84,22.52,30.69,25.85,32.75,23.6,35.91}'),
  (186, 'Smoked Fish Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 52, -34.18, 21.14, 1, '{139,158,179,240,242}', '{}', '{-32.99,23.38,-36.34,21.68,-35.57,19.51,-33.33,18.53,-31.54,21.04,-32.66,23.29}'),
  (187, 'Rumhollow Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 32, -24.11, 32.34, 1, '{178,182,246,252}', '{il_rumhollow}', '{-25.36,34.33,-25.94,31.54,-25.28,30.86,-22.13,31.65,-22.88,34.12}'),
  (188, 'Button Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 29, -0.62, 40.4, 1, '{150,160,177,269,292}', '{}', '{-3.16,42.13,-1.39,38.45,1.04,38.88,2.38,41.18,-0.6,42.98}'),
  (189, 'Mermaid''s Comb Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 47, 40.36, -1.96, 1, '{196,227,249}', '{cl_sunkcrag,cl_reed_old_road,cl_grave_standing_stones}', '{42.17,-1.97,40.48,-0.46,39.4,-1.12,39.2,-2.33,40.72,-3.56,41.19,-3.55}'),
  (190, 'Old Boot Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -38.46, -12.8, 1, '{203,233,257}', '{cl_elderheart,cl_brambleholt,cl_bramblewild}', '{-38.73,-14.41,-37.17,-13.13,-37.41,-11.91,-38.69,-11.19,-40.37,-12.21,-39.67,-14.21}'),
  (191, 'Barnacle Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 29, -6.16, 40.07, 1, '{152,177,199,265,306}', '{}', '{-5.15,38.52,-3.8,42.27,-3.8,42.27,-4.97,42.49,-8.69,40.9,-8.39,38.1}'),
  (192, 'Driftwood Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -8.88, -39.57, 1, '{211,251,268}', '{cl_cindercamp,cl_dunehollow,cl_ash_crystal_fields,cl_ruin_thunder_mesas}', '{-7.47,-40.69,-7.69,-38.67,-8.03,-38.39,-10.31,-38.71,-10.7,-39.17,-10.68,-40.69,-9.53,-41.55}'),
  (193, 'Heron Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 44, 38.91, -11.5, 1, '{220,255,264}', '{cl_varrveil,cl_legion_giant_moors,cl_ember_talons,cl_moorhush,cl_ember_barrows}', '{40.7,-12.43,40.38,-10.71,38.96,-9.99,38.32,-10.2,37.46,-11.98,37.65,-12.65,38.53,-13.29,39.81,-13.29}'),
  (194, 'Keelgrave Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 52, -37.75, 14.97, 1, '{153,179,258,285}', '{il_keelgrave,il_dry_fleet}', '{-39.23,15.74,-38.39,13.64,-36.45,13.38,-35.86,15.44,-38.37,17.45,-38.54,17.45,-38.95,17.04}'),
  (195, 'Starfish Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 30, -29.44, 28.05, 1, '{155,158,182,225,272,274}', '{}', '{-29.3,25.58,-27.5,27.93,-29.13,30.47,-31.32,29.19,-31.7,27.81,-30.43,25.72}'),
  (196, 'Mermaid''s Comb Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 46, 40.47, -5.19, 1, '{189,245,249}', '{cl_grave_standing_stones,cl_brackpoint,cl_wyrmfort}', '{40.72,-3.56,39.24,-4.81,39.33,-5.74,40.62,-6.84,42.44,-5.52,41.19,-3.55}'),
  (197, 'Fishwife''s Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -40.94, 1.13, 1, '{198,218,266}', '{cl_gnarl_red_glass,cl_weep_hollow_courts,cl_elder_first_wilds}', '{-40.68,-0.19,-39.44,1.33,-39.56,1.98,-40.31,2.51,-43.02,1.88,-42.23,-0.18}'),
  (198, 'Fishwife''s Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -40.96, -1.51, 1, '{197,236,266}', '{cl_gnarl_red_glass,cl_gallfrost,cl_rootrot}', '{-39.56,-1.56,-40.68,-0.19,-42.23,-0.18,-42.96,-1.77,-40.77,-3.06,-39.63,-2.12}'),
  (199, 'Long Supper Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 29, -10.98, 39.55, 1, '{136,146,152,183,191,265,279,312}', '{}', '{-8.39,38.1,-8.69,40.9,-10.3,42.38,-11.08,42.58,-11.29,42.52,-14.34,38.97,-13.51,37.46,-10.44,36.57,-8.71,37.49}'),
  (200, 'Eel Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, 18.92, -36.55, 1, '{163,170,202,234,261,278}', '{cl_duneforge}', '{19.79,-34.66,17.91,-35.46,17.19,-37.53,17.42,-37.99,19.74,-38.5,21.47,-36.47,21.13,-35.36}'),
  (201, 'Seven Knots Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -35.9, -20.34, 1, '{208,253,271}', '{cl_bleakhorn,cl_bramblecrown,cl_barbgrave}', '{-34.46,-20.94,-35.3,-19.06,-36.04,-18.85,-37.66,-19.92,-37.7,-21.41,-34.94,-22.05}'),
  (202, 'Eel Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, 15.36, -38.31, 1, '{200,205,261,273}', '{cl_duneforge,cl_salt_dark_halls,cl_miragereach}', '{17.19,-37.53,15.36,-36.78,14.7,-37,14,-38.83,14.48,-39.98,16.16,-40.19,17.42,-37.99}'),
  (203, 'Old Boot Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -40.01, -10.24, 1, '{190,228,257,276}', '{cl_bramblewild,cl_bramble_spore_fields,cl_mother_red_glass}', '{-38.69,-11.19,-38.6,-10.34,-39.64,-8.7,-40.04,-8.55,-41.68,-9.3,-41.69,-11.66,-40.37,-12.21}'),
  (204, 'Two Brothers Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 29, 6.58, 40.8, 1, '{160,165,259,269,280,311}', '{}', '{9.4,39.99,8.51,42.51,7.34,43.04,3.68,41.86,3.38,41.43,6.38,37.54,6.83,37.5}'),
  (205, 'Eel Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, 12.68, -39.43, 1, '{202,250,273}', '{cl_miragereach,cl_slagcrater,cl_keshpit}', '{14,-38.83,12.39,-38.27,11.57,-38.77,11.48,-40.22,13.12,-41.27,14.48,-39.98}'),
  (206, 'Clam Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 54, 1.1, -41.43, 1, '{226,277}', '{cl_scorchprism,cl_kharpeak,cl_cinderdeep}', '{2.09,-43.17,2.47,-40.62,1.17,-40.09,0.24,-40.55,-0.19,-42.84}'),
  (207, 'Long White Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -23.04, -34.45, 1, '{169,213,235}', '{il_long_white,il_breath_hole}', '{-25.01,-34.53,-23.65,-35.64,-21.83,-35.58,-20.97,-34.77,-23.37,-32.09}'),
  (208, 'Seven Knots Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -37.35, -18.13, 1, '{201,233,271}', '{cl_bramblecrown,cl_rimetangle}', '{-36.04,-18.85,-36.34,-17.43,-37.57,-16.5,-39.5,-18.1,-37.66,-19.92}'),
  (209, 'Thirst Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 46, -40.48, 9.24, 1, '{212,222,288}', '{il_brineback,il_whitepan,il_thirst}', '{-39.77,7.67,-39.25,9.65,-39.72,10.53,-40.75,10.68,-42.23,9.66,-42.31,8.2}'),
  (210, 'Low Candle Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -18.32, -37.28, 1, '{174,235,239,267,299}', '{cl_glasshollow,cl_bonereach}', '{-17,-38.1,-16.9,-36.97,-17.83,-35.91,-19.34,-35.89,-19.8,-38.57,-19.4,-38.89,-17.61,-38.74}'),
  (211, 'Low Candle Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -12.5, -39.61, 1, '{192,239,268,284}', '{cl_ruin_thunder_mesas,cl_scorchcrater}', '{-10.7,-39.17,-12.41,-38.29,-14.29,-39.25,-14.37,-40.38,-13.03,-41.64,-10.68,-40.69}'),
  (212, 'Brineback Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -41.04, 6.51, 1, '{161,209,218,283,288}', '{cl_elder_first_wilds,il_brineback}', '{-39.77,7.67,-42.31,8.2,-43.51,6.97,-42.61,5.19,-40.4,4.86,-39.39,5.5,-39.42,7.24}'),
  (213, 'Long White Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -25.68, -32.68, 1, '{157,169,181,207,260,281}', '{il_long_white}', '{-25.01,-34.53,-23.37,-32.09,-23.37,-31.21,-26.45,-30.3,-27.68,-31.02,-28.14,-33.23,-25.43,-34.64}'),
  (214, 'Fiddler''s Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 48, 34.39, -23.37, 1, '{223,256,293}', '{cl_wyrmhowe,cl_old_mistlands}', '{36.39,-23.62,34.33,-21.9,33.28,-22.67,33.17,-25.11,36.31,-24.56}'),
  (215, 'Seven Knots Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -33.75, -24.3, 1, '{253,263}', '{cl_briarvein,cl_barbgrave,cl_weep_grey_halls}', '{-32.23,-24.56,-33.47,-22.92,-34.7,-22.6,-35.8,-25.32,-32.56,-26.16}'),
  (216, 'Driftwood Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -4.93, -41.31, 1, '{244,251,287}', '{cl_scorch_singing_flats,cl_cindercamp}', '{-3.08,-41.09,-5.19,-39.99,-6.67,-41.02,-5.77,-43.14,-4.07,-42.97}'),
  (217, 'Rowan Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 50, 27.4, -31.31, 1, '{164,168,224,234,290,296,314}', '{}', '{30,-31.86,27.98,-29.39,26.76,-29.34,24.66,-32.36,26.3,-34,26.91,-34.14,30.03,-32.91}'),
  (218, 'Fishwife''s Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -41.49, 3.47, 1, '{197,212,266,283}', '{cl_elder_first_wilds}', '{-40.31,2.51,-40.4,4.86,-42.61,5.19,-43.72,2.39,-43.02,1.88}'),
  (219, 'Heron Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 46, 37.8, -17.5, 1, '{220,254,291}', '{cl_drown_giant_moors,cl_old_grey_wood,cl_sunkfort}', '{39.77,-16.95,37.56,-15.93,36.33,-17.61,36.37,-18.17,37.43,-19.03,39.28,-18.61}'),
  (220, 'Heron Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 44, 38.91, -15.08, 1, '{193,219,264,291}', '{cl_ember_barrows}', '{38.53,-13.29,37.47,-15.68,37.56,-15.93,39.77,-16.95,40.76,-16.3,39.81,-13.29}'),
  (221, 'Shrimp Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 50, 40.59, 10.03, 1, '{176,184,247,300,315}', '{}', '{40.8,12.91,37.98,10.35,37.99,10.25,40.38,7.96,43.15,9.53,42.15,12.29}'),
  (222, 'Dry Fleet Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 54, -40.08, 11.99, 1, '{209}', '{il_dry_fleet,il_keelgrave,il_thirst,il_whitepan}', '{-39.03,11.35,-39.19,12.98,-41.48,13.29,-40.75,10.68,-39.72,10.53}'),
  (223, 'Fiddler''s Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 47, 35.78, -21.7, 1, '{214,254,293}', '{cl_sunkfort,cl_brack_cliffs,cl_wyrmhowe}', '{37.02,-20.83,34.95,-20.59,34.42,-21.03,34.33,-21.9,36.39,-23.62,37.65,-21.98}'),
  (224, 'Rowan Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 50, 29.99, -29.2, 1, '{168,217,230,290}', '{cl_varrcrag}', '{30,-31.86,32.01,-29.19,30.75,-27.95,28.86,-28.17,27.98,-29.39}'),
  (225, 'Starfish Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 30, -32.96, 25.91, 1, '{158,195,242,274,295}', '{}', '{-31.7,27.81,-34,27.41,-34.97,25.69,-32.99,23.38,-32.66,23.29,-30.43,25.72}'),
  (226, 'Clam Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 54, 3.54, -41.79, 1, '{206,231,277,282}', '{cl_bone_dark_halls,cl_scorchprism}', '{5.17,-40.84,2.78,-40.45,2.47,-40.62,2.09,-43.17,2.88,-44,5.37,-42.58}'),
  (227, 'Mermaid''s Comb Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 49, 41.95, -0.17, 1, '{189,241,249,304}', '{cl_mistvia,cl_sunkcrag}', '{43.66,0.94,41.83,1.36,40.56,0.34,40.48,-0.46,42.17,-1.97,43.74,-1.5}'),
  (228, 'Old Boot Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -41.29, -7.42, 1, '{203,275,276}', '{cl_mother_red_glass,cl_first_grey_halls}', '{-40.04,-8.55,-40.16,-6.76,-42.18,-5.7,-43.36,-8.06,-41.68,-9.3}'),
  (229, 'Fog Horn Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 51, 38.5, 16.66, 1, '{167,184,243,297,300}', '{il_lastfoot}', '{40.88,16.3,38.64,19.38,36.69,18.74,36.91,15.3,37.16,14.99,40.17,14.5}'),
  (230, 'Rowan Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 50, 31.99, -27.17, 1, '{224,256,290}', '{cl_old_barrows,cl_varrcrag}', '{33.04,-25.31,30.95,-26.2,30.75,-27.95,32.01,-29.19,34.06,-28.9}'),
  (231, 'Clam Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, 6.97, -41.4, 1, '{226,250,282,286}', '{cl_kharsands,cl_dune_slag_fields}', '{9.13,-41.18,7.38,-40.07,5.27,-40.69,5.17,-40.84,5.37,-42.58,7.19,-43.65,9.1,-41.8}'),
  (232, 'Harbour Cat Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 42, 29.84, 29.85, 1, '{159,172,175,248,270,294,307}', '{}', '{32.15,27.76,31.23,31.16,28.11,32.5,27.44,32.11,27.24,29.87,29.01,27.18,31.78,27.36}'),
  (233, 'Old Boot Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -39.13, -15.98, 1, '{190,208,257,271,320}', '{cl_rimetangle,cl_elderheart}', '{-39.5,-18.1,-37.57,-16.5,-37.53,-16,-38.73,-14.41,-39.67,-14.21,-41.46,-16.2,-40.68,-18.02}'),
  (234, 'Kiteless Rock Shallows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, 23.62, -35.1, 1, '{164,170,200,217,278,296}', '{il_kiteless_rock}', '{24.12,-37.02,26.3,-34,24.66,-32.36,23.68,-32.17,21.13,-35.36,21.47,-36.47,23.05,-37.21}'),
  (235, 'Breath Hole Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -20.77, -36.86, 1, '{169,174,207,210,298,299}', '{il_breath_hole}', '{-19.8,-38.57,-19.34,-35.89,-20.42,-34.73,-20.97,-34.77,-21.83,-35.58,-21.91,-37.9,-21.17,-38.6}'),
  (236, 'Fishwife''s Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -42.22, -3.64, 1, '{198,266,275,331}', '{cl_first_grey_halls,cl_gallfrost}', '{-42.2,-5.59,-40.73,-4.01,-40.77,-3.06,-42.96,-1.77,-44.7,-2.66,-44.8,-3.53}'),
  (237, 'Two Brothers Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 37, 20.64, 37.01, 1, '{173,180,185,270,289,319,326}', '{}', '{17.96,39.34,19.39,35.38,22.07,35.01,23.6,35.91,23.73,36.39,22.1,39.35,18.46,39.81}'),
  (238, 'Weathercock Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -31.5, -28.42, 1, '{181,260,263,332}', '{cl_bramblepulse,cl_weep_grey_halls}', '{-29.83,-29.69,-29.81,-28.33,-31.63,-26.56,-32.43,-26.39,-33.75,-29.67,-32.7,-30.83}'),
  (239, 'Low Candle Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -16.11, -39.36, 1, '{210,211,267,284}', '{cl_glasshollow,cl_scorchcrater}', '{-14.58,-38.83,-17,-38.1,-17.61,-38.74,-16.46,-41.16,-14.37,-40.38,-14.29,-39.25}'),
  (240, 'Smoked Fish Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 52, -37.67, 19.9, 1, '{179,186,242,285,305}', '{}', '{-37.09,22.11,-38.22,21.56,-39.15,18.67,-38.54,17.45,-38.37,17.45,-35.57,19.51,-36.34,21.68}'),
  (241, 'Anchor Stone Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 50, 42.62, 2.69, 1, '{227,303,304}', '{cl_reed_standing_stones,cl_mistvia}', '{42.49,4.89,40.99,3.52,41.83,1.36,43.66,0.94,45.44,2.77,42.93,4.92}'),
  (242, 'Smoked Fish Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 39, -35.5, 23.74, 1, '{186,225,240,305}', '{}', '{-35.05,25.69,-37.35,23.43,-37.09,22.11,-36.34,21.68,-32.99,23.38,-34.97,25.69}'),
  (243, 'Harbour Cat Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 51, 36.93, 21.49, 1, '{162,166,229,248,302,309}', '{}', '{38.76,19.57,38.32,22.88,35.89,23.69,34.54,22.86,34.7,20.59,36.29,18.88,36.69,18.74,38.64,19.38}'),
  (244, 'Penny Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 54, -2.22, -42.74, 1, '{216,277,287}', '{cl_cinderdeep,cl_scorch_singing_flats}', '{-0.3,-42.89,-2.78,-40.93,-3.08,-41.09,-4.07,-42.97,-1.98,-45.42,-1.91,-45.42}'),
  (245, 'Mermaid''s Comb Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 45, 42.15, -7.49, 1, '{196,249,255,310,323}', '{cl_wyrmfort,cl_varrveil}', '{42.44,-5.52,40.62,-6.84,40.52,-7.46,41.87,-9.2,43.02,-9.23,44.66,-6.35,44.38,-5.93}'),
  (246, 'Otter Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 32, -27.3, 33, 1, '{182,187,252,272,316,341}', '{}', '{-25.94,31.54,-25.36,34.33,-26.88,36.07,-27.51,35.92,-29.58,32.81,-28.9,31.08}'),
  (247, 'Shrimp Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 50, 42.28, 7.08, 1, '{176,221,303,315}', '{cl_reed_standing_stones}', '{40.28,7.22,42.49,4.89,42.93,4.92,44.88,8.56,43.15,9.53,40.38,7.96}'),
  (248, 'Harbour Cat Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 46, 34.4, 25.61, 1, '{166,172,232,243,301,302}', '{}', '{35.89,23.69,36.51,26.56,32.43,27.83,32.15,27.76,31.78,27.36,32.6,23.75,34.54,22.86}'),
  (249, 'Mermaid''s Comb Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 47, 42.98, -3.59, 1, '{189,196,227,245,304,323}', '{}', '{43.74,-1.5,42.17,-1.97,41.19,-3.55,42.44,-5.52,44.38,-5.93,45.24,-2.54}'),
  (250, 'Thimble Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, 11.26, -41.64, 1, '{205,231,273,286,340}', '{cl_keshpit}', '{13.12,-41.27,11.48,-40.22,9.26,-41.04,9.13,-41.18,9.1,-41.8,12.12,-44.2,13.01,-43.57}'),
  (251, 'Driftwood Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -7.67, -42.48, 1, '{192,216,268,287,334}', '{cl_cindercamp}', '{-5.77,-43.14,-6.67,-41.02,-7.47,-40.69,-9.53,-41.55,-9.32,-44.37,-7.15,-45}'),
  (252, 'Otter Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 32, -23.79, 36.08, 1, '{178,187,246,262,321,341}', '{}', '{-25.36,34.33,-22.88,34.12,-20.58,36.55,-21.78,38.17,-25.78,38.13,-26.88,36.07}'),
  (253, 'Seven Knots Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -36.56, -23.16, 1, '{201,215,263,271,322}', '{cl_barbgrave}', '{-35.8,-25.32,-34.7,-22.6,-34.94,-22.05,-37.7,-21.41,-39.57,-23.26,-36.41,-25.63}'),
  (254, 'Fiddler''s Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 46, 38.42, -20.26, 1, '{219,223,291,293,350}', '{cl_sunkfort}', '{40.87,-21.04,39.28,-18.61,37.43,-19.03,37.02,-20.83,37.65,-21.98,40.29,-21.99}'),
  (255, 'Heron Banks', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 45, 42.04, -10.92, 1, '{193,245,264,310,337}', '{cl_varrveil}', '{43.02,-9.23,41.87,-9.2,40.38,-10.71,40.7,-12.43,43.55,-12.83,44.54,-11.67}'),
  (256, 'Fiddler''s Banks', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 49, 34.91, -26.34, 1, '{214,230,290,293,335}', '{}', '{36.31,-24.56,33.17,-25.11,33.09,-25.18,33.04,-25.31,34.06,-28.9,34.56,-29.14,37.93,-26.72}'),
  (257, 'Old Boot Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -41.5, -13.86, 1, '{190,203,233,276,320,347}', '{}', '{-41.46,-16.2,-39.67,-14.21,-40.37,-12.21,-41.69,-11.66,-43.85,-12.76,-43.93,-15.1}'),
  (258, 'Keelgrave Narrows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 51, -40.89, 15.65, 1, '{194,285,308,318}', '{il_keelgrave}', '{-41.8,13.81,-39.23,15.74,-38.95,17.04,-41.69,16.9,-42.47,15.9,-42.27,14.3}'),
  (259, 'Two Brothers Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 35, 11.09, 42.38, 1, '{165,171,204,289,311,327}', '{}', '{13.31,39.63,13.47,43.01,10.73,44.61,8.51,42.51,9.4,39.99,12.78,39.36}'),
  (260, 'Weathercock Bight', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -30.18, -31.76, 1, '{181,213,238,281,332,354}', '{}', '{-29.85,-34.58,-28.14,-33.23,-27.68,-31.02,-29.83,-29.69,-32.7,-30.83,-32.68,-33.54}'),
  (261, 'Eel Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, 18.18, -39.94, 1, '{200,202,273,278,344}', '{}', '{20.46,-41.25,19.74,-38.5,17.42,-37.99,16.16,-40.19,17.55,-42.6}'),
  (262, 'Otter Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 36, -19.19, 39.49, 1, '{178,183,252,279,321,336,357}', '{}', '{-19.83,36.35,-15.96,39.61,-17.05,41.47,-20,41.85,-21.35,40.86,-21.78,38.17,-20.58,36.55}'),
  (263, 'Weathercock Race', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -34.5, -27.21, 1, '{215,238,253,322,332}', '{}', '{-33.75,-29.67,-32.43,-26.39,-32.56,-26.16,-35.8,-25.32,-36.41,-25.63,-37.2,-28.97,-37.07,-29.16}'),
  (264, 'Heron Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 45, 41.57, -14.25, 1, '{193,220,255,291,337}', '{}', '{43.75,-16.54,43.55,-12.83,40.7,-12.43,39.81,-13.29,40.76,-16.3,43.67,-16.61}'),
  (265, 'Barnacle Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 29, -7.54, 43.3, 1, '{191,199,306,312}', '{}', '{-4.97,42.49,-7.39,45.51,-10.3,42.38,-8.69,40.9}'),
  (266, 'Fishwife''s Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -44.06, -0.07, 1, '{197,198,218,236,283,331,353}', '{}', '{-42.96,-1.77,-42.23,-0.18,-43.02,1.88,-43.72,2.39,-45.67,2.16,-46.94,-0.16,-44.7,-2.66}'),
  (267, 'Blue Hollow Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, -18.07, -40.3, 1, '{210,239,284,299}', '{il_blue_hollow}', '{-19.38,-40.69,-17.03,-42.03,-16.46,-41.16,-17.61,-38.74,-19.4,-38.89}'),
  (268, 'Driftwood Channel', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -11.24, -42.74, 1, '{192,211,251,284,334,363}', '{}', '{-9.32,-44.37,-9.53,-41.55,-10.68,-40.69,-13.03,-41.64,-13.34,-44.27,-11.68,-45.69}'),
  (269, 'Button Shallows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 29, 1.67, 44.2, 1, '{160,188,204,280,292,325,367}', '{}', '{3.68,41.86,3.51,44.92,0.99,46.59,0.18,46.58,-0.6,42.98,2.38,41.18,3.38,41.43}'),
  (270, 'Market Day Race', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 42, 26.7, 35.33, 1, '{175,185,232,237,313,319,338}', '{}', '{28.23,32.72,28.41,36.62,26.21,37.53,23.73,36.39,23.6,35.91,25.85,32.75,27.44,32.11,28.11,32.5}'),
  (271, 'Seven Knots Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -39.44, -20.26, 1, '{201,208,233,253,320,351}', '{}', '{-39.57,-23.26,-37.7,-21.41,-37.66,-19.92,-39.5,-18.1,-40.68,-18.02,-42.19,-20.29,-39.63,-23.27}'),
  (272, 'Starfish Reach', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 32, -31.39, 31.4, 1, '{182,195,246,274,316,329,349}', '{}', '{-29.58,32.81,-31.93,33.53,-32.7,32.93,-33.22,31.02,-31.32,29.19,-29.13,30.47,-28.9,31.08}'),
  (273, 'Thimble Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, 14.93, -41.81, 1, '{202,205,250,261,340,344}', '{}', '{17.55,-42.6,16.16,-40.19,14.48,-39.98,13.12,-41.27,13.01,-43.57,16.9,-44.24}'),
  (274, 'Starfish Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 30, -33.52, 29.17, 1, '{195,225,272,295,329}', '{}', '{-31.32,29.19,-33.22,31.02,-34.07,30.72,-35.1,28.94,-34,27.41,-31.7,27.81}'),
  (275, 'First Catch Channel', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 55, -44.09, -6.02, 1, '{228,236,276,331,345}', '{}', '{-43.36,-8.06,-42.18,-5.7,-42.2,-5.59,-44.8,-3.53,-46.75,-5.62,-45.01,-8.34}'),
  (276, 'First Catch Shallows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -43.36, -10.22, 1, '{203,228,257,275,345,347}', '{}', '{-41.69,-11.66,-41.68,-9.3,-43.36,-8.06,-45.01,-8.34,-46.2,-10.79,-43.85,-12.76}'),
  (277, 'Clam Race', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 54, 0.65, -44.56, 1, '{206,226,244,282,343,356}', '{}', '{2.88,-44,2.09,-43.17,-0.19,-42.84,-0.3,-42.89,-1.91,-45.42,0.73,-47.24,2.89,-45.87}'),
  (278, 'Kiteless Rock Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, 21.8, -38.99, 1, '{200,234,261,346}', '{il_kiteless_rock}', '{22.92,-40.48,23.05,-40.26,23.05,-37.21,21.47,-36.47,19.74,-38.5,20.46,-41.25,20.77,-41.36}'),
  (279, 'Otter Narrows', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 33, -14.27, 42.38, 1, '{183,199,262,324,336,359}', '{}', '{-14.34,38.97,-11.29,42.52,-14.47,44.56,-16.3,43.57,-17.05,41.47,-15.96,39.61}'),
  (280, 'Button Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 29, 5.41, 44.42, 1, '{204,269,311,325}', '{}', '{7.34,43.04,6.73,45.87,6.49,46.06,5.02,46.12,3.51,44.92,3.68,41.86}'),
  (281, 'Seal Parliament Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, -27.18, -35.55, 1, '{213,260,328}', '{il_seal_parliament,il_long_white}', '{-29.78,-34.93,-27.02,-37.41,-26.54,-37.43,-26.44,-37.38,-25.43,-34.64,-28.14,-33.23,-29.85,-34.58}'),
  (282, 'Clam Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 55, 5.12, -44.56, 1, '{226,231,277,286,356,365}', '{}', '{7.48,-45.68,7.19,-43.65,5.37,-42.58,2.88,-44,2.89,-45.87,5.7,-47.31}'),
  (283, 'Curlew Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -44.61, 4.71, 1, '{212,218,266,288,353,358}', '{}', '{-43.72,2.39,-42.61,5.19,-43.51,6.97,-45.49,7.22,-47.59,5.21,-45.67,2.16}'),
  (284, 'Goodwife''s Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -15.02, -42.29, 1, '{211,239,267,268,330,363}', '{}', '{-13.03,-41.64,-14.37,-40.38,-16.46,-41.16,-17.03,-42.03,-17.03,-42.09,-15.49,-44.52,-13.34,-44.27}'),
  (285, 'Smoked Fish Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 52, -41.02, 18.22, 1, '{194,240,258,362}', '{}', '{-42.69,19.35,-41.69,16.9,-38.95,17.04,-38.54,17.45,-39.15,18.67,-41.44,20.04,-42.16,20.01}'),
  (286, 'Thimble Narrows', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, 9.43, -43.94, 1, '{231,250,282,340,365}', '{}', '{12.12,-44.2,9.1,-41.8,7.19,-43.65,7.48,-45.68,11.15,-46.6}'),
  (287, 'Driftwood Bight', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 54, -4.59, -44.76, 1, '{216,244,251,334,343,390}', '{}', '{-4.78,-47.75,-1.98,-45.42,-4.07,-42.97,-5.77,-43.14,-7.15,-45,-5.95,-47.49}'),
  (288, 'Thirst Bight', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 50, -44.01, 9.44, 1, '{209,212,283,308,358,364}', '{il_thirst}', '{-42.31,8.2,-42.23,9.66,-43.77,11.21,-45.17,11.34,-46.31,9.86,-45.49,7.22,-43.51,6.97}'),
  (289, 'Two Brothers Channel', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 37, 15.79, 42.16, 1, '{171,180,237,259,326,327,366,384}', '{}', '{18.46,39.81,18.58,43.62,18.22,43.93,14.93,44.33,13.47,43.01,13.31,39.63,16.19,38.89,17.96,39.34}'),
  (290, 'Rowan Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 50, 32.55, -31.14, 1, '{217,224,230,256,314,335,378}', '{}', '{32.64,-34.52,35.37,-31.83,34.56,-29.14,34.06,-28.9,32.01,-29.19,30,-31.86,30.03,-32.91,32.34,-34.55}'),
  (291, 'Ship''s Bread Race', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 46, 41.13, -18.49, 1, '{219,220,254,264,350,369}', '{}', '{43.67,-16.61,40.76,-16.3,39.77,-16.95,39.28,-18.61,40.87,-21.04,43.16,-20.22}'),
  (292, 'Button Banks', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 29, -2.16, 45.04, 1, '{177,188,269,306,352}', '{}', '{-0.6,42.98,0.18,46.58,-0.02,46.78,-3.53,46.7,-3.62,46.59,-3.8,42.27,-3.8,42.27,-3.16,42.13}'),
  (293, 'Fiddler''s Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 47, 38.41, -23.71, 1, '{214,223,254,256,335,350,376}', '{}', '{40.86,-24.86,40.29,-21.99,37.65,-21.98,36.39,-23.62,36.31,-24.56,37.93,-26.72,38.52,-26.82}'),
  (294, 'Red Buoy Reach', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 42, 33.1, 30.72, 1, '{232,301,307}', '{}', '{32.43,27.83,35.13,30.57,35.02,31.27,32.57,32.22,31.23,31.16,32.15,27.76}'),
  (295, 'Starfish Shallows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 30, -35.82, 27.53, 1, '{225,274}', '{}', '{-37.03,28.92,-36.76,26.58,-35.05,25.69,-34.97,25.69,-34,27.41,-35.1,28.94,-36.9,29.03}'),
  (296, 'Wet Gum Channel', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 55, 26.1, -36.89, 1, '{217,234,314}', '{il_kiteless_rock,il_wet_gum}', '{26.3,-34,24.12,-37.02,25.4,-38.12,28.14,-38.23,28.21,-38.11,26.91,-34.14}'),
  (297, 'Fog Horn Shallows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 51, 41.27, 18.67, 1, '{229,300,309}', '{}', '{42.63,17.05,42.84,18.76,41.55,20.39,41.21,20.5,38.76,19.57,38.64,19.38,40.88,16.3}'),
  (298, 'Breath Hole Banks', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 55, -22.89, -39.09, 1, '{235,299,317,348}', '{il_breath_hole}', '{-21.91,-37.9,-24.05,-37.97,-24.17,-40.78,-22.42,-40.81,-21.17,-38.6}'),
  (299, 'Blue Hollow Banks', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 55, -20.7, -40.33, 1, '{210,235,267,298,342,348}', '{il_blue_hollow}', '{-20.62,-41.9,-19.38,-40.69,-19.4,-38.89,-19.8,-38.57,-21.17,-38.6,-22.42,-40.81,-21.33,-41.92}'),
  (300, 'Shrimp Narrows', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 51, 42.86, 14.94, 1, '{184,221,229,297,315,361}', '{}', '{44.57,13.67,44.74,14.75,43.75,16.56,42.63,17.05,40.88,16.3,40.17,14.5,40.8,12.91,42.15,12.29}'),
  (301, 'Fog Horn Reach', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 46, 35.31, 28.54, 1, '{248,294,302}', '{}', '{37.03,27.16,36.03,30.03,35.13,30.57,32.43,27.83,36.51,26.56,36.96,26.89}'),
  (302, 'Fog Horn Channel', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 51, 38.04, 24.83, 1, '{243,248,301,309}', '{}', '{39.42,23.63,39.58,24.23,38.68,26.15,36.96,26.89,36.51,26.56,35.89,23.69,38.32,22.88}'),
  (303, 'Shrimp Shallows', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 50, 45.08, 5.57, 1, '{241,247,315,360,372}', '{}', '{44.88,8.56,42.93,4.92,45.44,2.77,45.79,2.79,48.18,6.35,45.83,8.6}'),
  (304, 'Anchor Stone Race', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 49, 45.44, -0.05, 1, '{227,241,249,323,360,383}', '{}', '{48.3,0.32,45.79,2.79,45.44,2.77,43.66,0.94,43.74,-1.5,45.24,-2.54,47.6,-1.86}'),
  (305, 'Smoked Fish Reach', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 52, -39.18, 23.03, 1, '{240,242,339}', '{}', '{-38,24.06,-39.51,24.48,-40.01,24.21,-40.51,23.03,-39.82,21.85,-38.22,21.56,-37.09,22.11,-37.35,23.43}'),
  (306, 'Button Bight', 'Green water with a sandy bottom you can almost see. The crew argues about supper.', 29, -5.2, 45.17, 1, '{191,265,292}', '{}', '{-3.62,46.59,-6.68,46.28,-7.39,45.55,-7.39,45.51,-4.97,42.49,-3.8,42.27}'),
  (307, 'Red Buoy Narrows', 'Home water. The wind smells of smoke and drying nets when it comes from the land.', 42, 31.23, 33.07, 1, '{232,294,313}', '{}', '{31.23,31.16,32.57,32.22,32.62,33.5,31.48,34.63,28.23,32.72,28.11,32.5}'),
  (308, 'Thirst Reach', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.', 51, -43.69, 13, 1, '{258,288,318,364}', '{il_thirst,il_keelgrave}', '{-43.77,11.21,-41.7,13.47,-41.8,13.81,-42.27,14.3,-45.91,13.9,-45.17,11.34}'),
  (309, 'Fog Horn Bight', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.', 51, 40.03, 21.9, 1, '{243,297,302,333}', '{}', '{41.21,20.5,41.19,22.61,39.42,23.63,38.32,22.88,38.76,19.57}'),
  (310, 'Albatross Run', 'No land in any direction. The waves are long, and each one takes its time.', 45, 44.96, -9.09, 2, '{245,255,323,337,374}', '{}', '{47.32,-11.27,46.77,-7.18,44.66,-6.35,43.02,-9.23,44.54,-11.67}'),
  (311, 'Lampless Hush', 'It is noon. The stars are out.', 70, 8.53, 45.09, 3, '{204,259,280,327,355}', '{}', '{10.67,45.51,8.83,46.49,6.73,45.87,7.34,43.04,8.51,42.51,10.73,44.61}'),
  (312, 'Pale Eye Gulf', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -9.58, 45.21, 3, '{199,265,324}', '{}', '{-10.3,42.38,-7.39,45.51,-7.39,45.55,-8.9,46.6,-10.97,46.11,-11.08,42.58}'),
  (313, 'Falling Star Verge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 30, 35.17, 4, '{270,307,338}', '{}', '{28.23,32.72,31.48,34.63,31.55,35.36,30.09,36.98,29.32,37.1,28.41,36.62}'),
  (314, 'Petrel Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 68, 29.19, -35.87, 2, '{217,290,296,373,382}', '{}', '{26.91,-34.14,28.21,-38.11,30.98,-37.35,32.34,-34.55,30.03,-32.91}'),
  (315, 'Broken Chain Brink', 'The water runs downhill here, a little. You try not to think about it.', 70, 44.79, 11.55, 4, '{221,247,300,303,361,372}', '{}', '{47.48,11.81,44.57,13.67,42.15,12.29,43.15,9.53,44.88,8.56,45.83,8.6,47.48,11.81}'),
  (316, 'Whalebone Deep', 'The outer ocean. Even the gulls have turned back.', 35, -30.29, 34.99, 2, '{246,272,341,349,368}', '{}', '{-30,37.08,-32.15,35.59,-31.93,33.53,-29.58,32.81,-27.51,35.92}'),
  (317, 'Slow Floe Run', 'Blue on blue, and a ship that suddenly feels small.', 61, -25.3, -38.98, 2, '{298,348}', '{il_long_white,il_seal_parliament,il_slow_floe}', '{-24.17,-40.78,-24.05,-37.97,-24.07,-37.95,-26.44,-37.38,-26.54,-37.43,-26.19,-40.04,-25.06,-41.1,-24.66,-41.11}'),
  (318, 'Sleepless Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 51, -43.93, 15.27, 2, '{258,308,370}', '{}', '{-42.47,15.9,-44.25,16.62,-45.4,15.93,-45.96,13.95,-45.91,13.9,-42.27,14.3}'),
  (319, 'Falling Star Brink', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 24.86, 39.33, 4, '{237,270,326,338,375}', '{}', '{26.21,37.53,26.74,40.49,23.67,41.47,22.1,39.35,23.73,36.39}'),
  (320, 'Broken Mast Expanse', 'No land in any direction. The waves are long, and each one takes its time.', 64, -43.23, -17.74, 2, '{233,257,271,347,351,393}', '{}', '{-40.68,-18.02,-41.46,-16.2,-43.93,-15.1,-46.03,-16.67,-44.44,-20.54,-42.19,-20.29}'),
  (321, 'Whalebone Swell', 'The outer ocean. Even the gulls have turned back.', 35, -23.83, 40.22, 2, '{252,262,341,357,377,387}', '{}', '{-21.35,40.86,-23.66,42.21,-26.26,40.59,-26.45,40.15,-25.78,38.13,-21.78,38.17}'),
  (322, 'North Star Swell', 'Blue on blue, and a ship that suddenly feels small.', 69, -38.83, -26.18, 2, '{253,263,351,381,406}', '{}', '{-37.2,-28.97,-36.41,-25.63,-39.57,-23.26,-39.63,-23.27,-41.73,-25.78,-40.98,-28.2}'),
  (323, 'Albatross Deep', 'Something large breathes out on the left side, looks at you, and goes under.', 46, 46.73, -4.54, 2, '{245,249,304,310,374,383,428}', '{}', '{47.6,-1.86,45.24,-2.54,44.38,-5.93,44.66,-6.35,46.77,-7.18,49.72,-5.49,49.87,-4.74}'),
  (324, 'Pale Eye Gloaming', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -12.41, 45.29, 3, '{279,312,359}', '{}', '{-11.08,42.58,-10.97,46.11,-11.14,46.29,-13.14,46.58,-14.31,45.51,-14.47,44.56,-11.29,42.52}'),
  (325, 'Drowned Sun Dark', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 3.46, 46.89, 3, '{269,280,367}', '{}', '{3.51,44.92,5.02,46.12,4.22,47.98,3.07,48.41,0.99,46.59}'),
  (326, 'Falling Star Fall', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 21.27, 41.99, 4, '{237,289,319,375,384,410}', '{}', '{22.1,39.35,23.67,41.47,23.4,43.69,21.96,44.84,18.58,43.62,18.46,39.81}'),
  (327, 'Lampless Gulf', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 12.84, 45.39, 3, '{259,289,311,355,366}', '{}', '{14.57,45.78,13.23,46.78,11,45.99,10.67,45.51,10.73,44.61,13.47,43.01,14.93,44.33}'),
  (328, 'Seal Parliament Heave', 'Something large breathes out on the left side, looks at you, and goes under.', 56, -28.89, -37.45, 2, '{281,354,392}', '{il_seal_parliament}', '{-29.4,-39.47,-27.02,-37.41,-29.78,-34.93,-30.79,-38.21,-29.52,-39.48}'),
  (329, 'Blind Compass Swell', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -34.61, 32.27, 2, '{272,274,349}', '{}', '{-32.7,32.93,-35.51,33.87,-35.96,33.48,-35.62,31.62,-34.07,30.72,-33.22,31.02}'),
  (330, 'Blue Hollow Deep', 'No land in any direction. The waves are long, and each one takes its time.', 62, -17.71, -43.99, 2, '{284,342,363,389}', '{il_blue_hollow}', '{-15.49,-44.52,-17.03,-42.09,-19.12,-43.51,-19.39,-45.02,-16.9,-46.25}'),
  (331, 'Last Biscuit Run', 'The outer ocean. Even the gulls have turned back.', 67, -47.34, -3.01, 2, '{236,266,275,345,353,403,427}', '{}', '{-46.75,-5.62,-44.8,-3.53,-44.7,-2.66,-46.94,-0.16,-49.83,-0.75,-50.58,-2.18,-48.6,-5.56}'),
  (332, 'North Star Rolls', 'Blue on blue, and a ship that suddenly feels small.', 70, -35.21, -31.8, 2, '{238,260,263,354,381,409}', '{}', '{-32.68,-33.54,-32.7,-30.83,-33.75,-29.67,-37.07,-29.16,-38.07,-34.24,-37.85,-34.46,-34.71,-34.94}'),
  (333, 'Loose Stone Verge', 'The water runs downhill here, a little. You try not to think about it.', 70, 42.36, 21.92, 4, '{309}', '{}', '{41.55,20.39,43.39,21.41,43.43,22.53,42.18,23.16,41.19,22.61,41.21,20.5}'),
  (334, 'Grey Mare Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 55, -8.94, -46.85, 2, '{251,268,287,363,390,422,435}', '{}', '{-8.91,-49.94,-5.95,-47.49,-7.15,-45,-9.32,-44.37,-11.68,-45.69,-11.82,-48.62,-11.13,-49.54}'),
  (335, 'Petrel Run', 'No land in any direction. The waves are long, and each one takes its time.', 50, 37.33, -29.7, 2, '{256,290,293,376,378,430}', '{}', '{40.28,-30.18,38.52,-26.82,37.93,-26.72,34.56,-29.14,35.37,-31.83,39.04,-32.8}'),
  (336, 'Pale Eye Hush', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -18.63, 43.93, 3, '{262,279,357,359,385}', '{}', '{-16.3,43.57,-18.33,46.06,-20.46,44.41,-20,41.85,-17.05,41.47}'),
  (337, 'Albatross Fetch', 'Blue on blue, and a ship that suddenly feels small.', 45, 45.66, -14.02, 2, '{255,264,310,369,404,432}', '{}', '{48.15,-15.84,47.5,-11.38,47.32,-11.27,44.54,-11.67,43.55,-12.83,43.75,-16.54,47.48,-16.59}'),
  (338, 'Falling Star Plunge', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 28.11, 38.75, 4, '{270,313,319}', '{}', '{29.32,37.1,29.33,39.27,27.66,40.58,26.98,40.63,26.74,40.49,26.21,37.53,28.41,36.62}'),
  (339, 'Drowned Drum Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 52, -40.55, 25.56, 2, '{305,380}', '{}', '{-39.52,26.07,-41.01,26.98,-41.99,25.32,-40.01,24.21,-39.51,24.48}'),
  (340, 'Narwhal Rolls', 'No land in any direction. The waves are long, and each one takes its time.', 59, 14.23, -45.87, 2, '{250,273,286,344,365,405,418,453}', '{}', '{16.9,-44.24,13.01,-43.57,12.12,-44.2,11.15,-46.6,11.42,-47.3,15.87,-48.94,16.38,-48.73,17.62,-46.28}'),
  (341, 'Whalebone Expanse', 'The outer ocean. Even the gulls have turned back.', 35, -28.6, 38.65, 2, '{246,252,316,321,368,387,391}', '{}', '{-26.45,40.15,-29.62,40.53,-30.47,38.54,-30,37.08,-27.51,35.92,-26.88,36.07,-25.78,38.13}'),
  (342, 'Drifting Acre Heave', 'Blue on blue, and a ship that suddenly feels small.', 62, -20.6, -43.47, 2, '{299,330,348,389,398}', '{il_blue_hollow,il_drifting_acre}', '{-19.39,-45.02,-19.12,-43.51,-20.62,-41.9,-21.33,-41.92,-22.18,-43.99,-21.9,-44.69,-20.46,-45.45}'),
  (343, 'Thunderhead Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 54, -1.8, -48.11, 2, '{277,287,356,390,415}', '{}', '{0.73,-47.24,-1.91,-45.42,-1.98,-45.42,-4.78,-47.75,-2.7,-51.23,0.57,-49.65}'),
  (344, 'Narwhal Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 65, 20, -43.83, 2, '{261,273,340,346,416,418}', '{}', '{21.04,-46.32,22.37,-44.72,20.77,-41.36,20.46,-41.25,17.55,-42.6,16.9,-44.24,17.62,-46.28}'),
  (345, 'Broken Mast Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 66, -47.51, -8.2, 2, '{275,276,331,347,403,407}', '{}', '{-45.01,-8.34,-46.75,-5.62,-48.6,-5.56,-50.57,-8.34,-47.78,-11.14,-46.2,-10.79}'),
  (346, 'Broken Tooth Fetch', 'The outer ocean. Even the gulls have turned back.', 65, 23.17, -42.32, 2, '{278,344,388,416}', '{il_broken_tooth}', '{23.11,-44.63,24.84,-42.36,22.92,-40.48,20.77,-41.36,22.37,-44.72}'),
  (347, 'Broken Mast Rolls', 'Blue on blue, and a ship that suddenly feels small.', 64, -46.27, -13.68, 2, '{257,276,320,345,393,407,433}', '{}', '{-46.03,-16.67,-43.93,-15.1,-43.85,-12.76,-46.2,-10.79,-47.78,-11.14,-49.16,-13.83,-47.85,-16.35}'),
  (348, 'Drifting Acre Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 62, -22.94, -42.51, 2, '{298,299,317,342,379}', '{il_drifting_acre}', '{-24.66,-41.11,-24.01,-43.38,-22.18,-43.99,-21.33,-41.92,-22.42,-40.81,-24.17,-40.78}'),
  (349, 'Whalebone Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -33.84, 34.6, 2, '{272,316,329,368}', '{}', '{-32.15,35.59,-32.54,35.82,-35.29,35.58,-35.51,33.87,-32.7,32.93,-31.93,33.53}'),
  (350, 'Empty Cask Swell', 'No land in any direction. The waves are long, and each one takes its time.', 47, 42.69, -22.85, 2, '{254,291,293,369,376,423}', '{}', '{40.29,-21.99,40.86,-24.86,43.59,-25.52,45.83,-22.3,43.16,-20.22,40.87,-21.04}'),
  (351, 'Broken Mast Deep', 'The outer ocean. Even the gulls have turned back.', 66, -42.64, -23, 2, '{271,320,322,393,406,431}', '{}', '{-39.63,-23.27,-42.19,-20.29,-44.44,-20.54,-45.53,-21.94,-44.76,-24.97,-41.73,-25.78}'),
  (352, 'Drowned Sun Murk', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -2.24, 48.42, 3, '{292,367,394}', '{}', '{-0.4,49.26,-2.64,50.07,-2.98,49.95,-3.81,47.88,-3.53,46.7,-0.02,46.78}'),
  (353, 'Last Biscuit Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 69, -48.42, 2.31, 2, '{266,283,331,358,414,427}', '{}', '{-46.94,-0.16,-45.67,2.16,-47.59,5.21,-49.15,5.34,-51.19,2.01,-49.83,-0.75}'),
  (354, 'Homesick Rolls', 'The horizon goes up and down. After an hour, so does breakfast.', 57, -31.94, -36.52, 2, '{260,328,332,392,409}', '{}', '{-30.79,-38.21,-29.78,-34.93,-29.85,-34.58,-32.68,-33.54,-34.71,-34.94,-33.62,-38.53}'),
  (355, 'Lampless Dark', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 9.81, 47.52, 3, '{311,327}', '{}', '{11,45.99,10.91,48.2,9.92,48.81,8.81,48.35,8.83,46.49,10.67,45.51}'),
  (356, 'Thunderhead Heave', 'The outer ocean. Even the gulls have turned back.', 54, 3.13, -48.45, 2, '{277,282,343,365,415,421}', '{}', '{2.98,-51.35,5.83,-49.6,5.7,-47.31,2.89,-45.87,0.73,-47.24,0.57,-49.65}'),
  (357, 'Skua Swell', 'Blue on blue, and a ship that suddenly feels small.', 35, -22.01, 43.33, 2, '{262,321,336,377,385}', '{}', '{-20,41.85,-20.46,44.41,-21.64,45.02,-22.62,44.72,-23.75,42.94,-23.66,42.21,-21.35,40.86}'),
  (358, 'Last Biscuit Deep', 'Something large breathes out on the left side, looks at you, and goes under.', 50, -47.96, 8.21, 2, '{283,288,353,364,400,412,414}', '{}', '{-45.49,7.22,-46.31,9.86,-48.55,10.24,-49.91,8.08,-49.49,5.74,-49.15,5.34,-47.59,5.21}'),
  (359, 'Pale Eye Dark', 'It is noon. The stars are out.', 70, -16.18, 45.92, 3, '{279,324,336,385,402,424}', '{}', '{-14.31,45.51,-15.98,47.54,-17.87,47.67,-18.22,47.28,-18.33,46.06,-16.3,43.57,-14.47,44.56}'),
  (360, 'Black Pearl Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 50, 48.63, 3.18, 2, '{303,304,372,383,417,441}', '{}', '{51.66,3.17,49.01,6.32,48.18,6.35,45.79,2.79,48.3,0.32,51.17,1.38}'),
  (361, 'Broken Chain Fall', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 46.59, 14.36, 4, '{300,315,395}', '{}', '{47.48,11.81,48.11,14.99,46.77,15.72,44.74,14.75,44.57,13.67}'),
  (362, 'White Horses Expanse', 'Blue on blue, and a ship that suddenly feels small.', 51, -44.16, 20.73, 2, '{285,396}', '{}', '{-42.91,21.96,-44.39,22.44,-45.39,22.11,-45.51,21.95,-45.53,20.66,-44.05,18.91,-42.69,19.35,-42.16,20.01}'),
  (363, 'Grey Mare Heave', 'Something large breathes out on the left side, looks at you, and goes under.', 61, -14.52, -46.58, 2, '{268,284,330,334,389,422}', '{}', '{-13.34,-44.27,-15.49,-44.52,-16.9,-46.25,-16.68,-48.83,-11.82,-48.62,-11.68,-45.69}'),
  (364, 'Far Lantern Swell', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -47.32, 11.96, 2, '{288,308,358,386,400}', '{}', '{-45.17,11.34,-45.91,13.9,-45.96,13.95,-46.36,13.99,-48.11,13.24,-49.05,11.05,-48.55,10.24,-46.31,9.86}'),
  (365, 'Narwhal Run', 'No land in any direction. The waves are long, and each one takes its time.', 57, 8.38, -48.14, 2, '{282,286,340,356,405,421,460}', '{}', '{9.5,-51.23,11.42,-47.3,11.15,-46.6,7.48,-45.68,5.7,-47.31,5.83,-49.6,8.77,-51.44}'),
  (366, 'Lampless Murk', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 16.29, 46.23, 3, '{289,327,384,408}', '{}', '{18.22,43.93,17.76,48.15,16.11,47.92,14.57,45.78,14.93,44.33}'),
  (367, 'Drowned Sun Gulf', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 1.61, 49, 3, '{269,325,352,394,399}', '{}', '{0.99,46.59,3.07,48.41,2.89,49.97,2.03,50.48,0.05,49.88,-0.4,49.26,-0.02,46.78,0.18,46.58}'),
  (368, 'Whalebone Rolls', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -32.05, 37.53, 2, '{316,341,349,391}', '{}', '{-30.47,38.54,-32.79,38.89,-33.45,38.38,-33.47,38.31,-32.54,35.82,-32.15,35.59,-30,37.08}'),
  (369, 'Empty Cask Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 46, 45.59, -19.11, 2, '{291,337,350,423,432,458}', '{}', '{43.67,-16.61,43.16,-20.22,45.83,-22.3,47.07,-22.14,48.36,-20.57,47.48,-16.59,43.75,-16.54}'),
  (370, 'Sleepless Heave', 'No land in any direction. The waves are long, and each one takes its time.', 51, -46.99, 16.14, 2, '{318,386,397,425}', '{}', '{-45.4,15.93,-46.81,17.65,-48.43,17.07,-48.71,16.44,-46.36,13.99,-45.96,13.95}'),
  (371, 'Rodholm Swell', 'The outer ocean. Even the gulls have turned back.', 65, 27.6, -41.33, 2, '{373,388}', '{il_rodholm,il_wet_gum,il_broken_tooth,il_black_bite,il_thunder_molar}', '{28.48,-42.27,28.91,-40.45,28.1,-39.29,26.22,-40.85,25.92,-42.18,26.63,-42.79,27.62,-42.83}'),
  (372, 'Broken Chain Maw', 'The water runs downhill here, a little. You try not to think about it.', 70, 48.83, 9.47, 4, '{303,315,360,395,417,437}', '{}', '{49.01,6.32,52.05,9.39,50.14,11.54,47.48,11.81,45.83,8.6,48.18,6.35}'),
  (373, 'First Fang Run', 'Something large breathes out on the left side, looks at you, and goes under.', 61, 30.2, -39.54, 2, '{314,371,382,434}', '{il_rodholm,il_first_fang,il_wet_gum}', '{28.1,-39.29,28.91,-40.45,31.08,-40.94,32.07,-40.6,32.36,-39.85,30.98,-37.35,28.21,-38.11,28.14,-38.23}'),
  (374, 'Albatross Rolls', 'The horizon goes up and down. After an hour, so does breakfast.', 45, 49.02, -8.55, 2, '{310,323,404,428,447}', '{}', '{51.82,-8.36,49.72,-5.49,46.77,-7.18,47.32,-11.27,47.5,-11.38,50.89,-10.69}'),
  (375, 'Old Map Brink', 'The water runs downhill here, a little. You try not to think about it.', 70, 25.87, 42.53, 4, '{319,326,410,420}', '{}', '{26.98,40.63,27.22,43.41,25.77,44.53,23.4,43.69,23.67,41.47,26.74,40.49}'),
  (376, 'Empty Cask Heave', 'The outer ocean. Even the gulls have turned back.', 48, 41.56, -27.48, 2, '{293,335,350,423,430,467}', '{}', '{43.59,-25.52,40.86,-24.86,38.52,-26.82,40.28,-30.18,44.23,-29.37,44.75,-28.26}'),
  (377, 'Skua Heave', 'Blue on blue, and a ship that suddenly feels small.', 35, -25.52, 42.93, 2, '{321,357,387}', '{}', '{-23.75,42.94,-25.78,44.56,-27.03,43.09,-26.26,40.59,-23.66,42.21}'),
  (378, 'Petrel Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 62, 36.02, -34.66, 2, '{290,335,382,430,448,455}', '{}', '{39.04,-32.8,35.37,-31.83,32.64,-34.52,36.2,-37.61,37.96,-36.91,39.25,-33.34}'),
  (379, 'Slow Floe Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 58, -25.37, -43.21, 2, '{348,413,426}', '{il_drifting_acre,il_slow_floe}', '{-25.32,-44.85,-24.01,-43.38,-24.66,-41.11,-25.06,-41.1,-27.12,-42.79,-26.7,-44.69}'),
  (380, 'Drowned Drum Run', 'No land in any direction. The waves are long, and each one takes its time.', 52, -42.47, 26.69, 2, '{339,401}', '{}', '{-43.72,26.7,-42.5,25.12,-41.99,25.32,-41.01,26.98,-41.07,27.35,-41.75,27.96,-43.55,27.73}'),
  (381, 'North Star Fetch', 'The outer ocean. Even the gulls have turned back.', 70, -39.78, -30.9, 2, '{322,332,406,452,454}', '{}', '{-42.8,-30.57,-40.46,-33.99,-38.07,-34.24,-37.07,-29.16,-37.2,-28.97,-40.98,-28.2}'),
  (382, 'Petrel Rolls', 'Blue on blue, and a ship that suddenly feels small.', 62, 33.26, -37.85, 2, '{314,373,378,434,455}', '{}', '{30.98,-37.35,32.36,-39.85,35.65,-38.93,36.2,-37.61,32.64,-34.52,32.34,-34.55}'),
  (383, 'Albatross Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 49, 50.42, -1.64, 2, '{304,323,360,428,441,477}', '{}', '{47.6,-1.86,49.87,-4.74,53.55,-2.56,53.65,-1.54,51.17,1.38,48.3,0.32}'),
  (384, 'Moth Gloaming', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 19.61, 46.6, 3, '{289,326,366,408,410,440}', '{}', '{22.26,48.24,18.17,48.68,17.76,48.15,18.22,43.93,18.58,43.62,21.96,44.84}'),
  (385, 'Skua Deep', 'No land in any direction. The waves are long, and each one takes its time.', 35, -20.47, 46.3, 2, '{336,357,359,424}', '{}', '{-18.22,47.28,-20.41,47.82,-21.7,46.7,-21.64,45.02,-20.46,44.41,-18.33,46.06}'),
  (386, 'Sleepless Deep', 'The outer ocean. Even the gulls have turned back.', 51, -48.48, 14.7, 2, '{364,370,425}', '{}', '{-46.36,13.99,-48.71,16.44,-49.71,15.88,-49.5,14.11,-48.11,13.24}'),
  (387, 'Skua Run', 'Blue on blue, and a ship that suddenly feels small.', 35, -28.19, 42.12, 2, '{321,341,377,391,419}', '{}', '{-26.26,40.59,-27.03,43.09,-28.48,43.54,-30.06,42.73,-30.03,41.2,-29.62,40.53,-26.45,40.15}'),
  (388, 'Black Bite Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 67, 25.32, -43.96, 2, '{346,371,416,436}', '{il_black_bite,il_broken_tooth}', '{26.22,-45.2,26.63,-42.79,25.92,-42.18,24.84,-42.36,23.11,-44.63,25.15,-45.79}'),
  (389, 'Storm Glass Rolls', 'The horizon goes up and down. After an hour, so does breakfast.', 62, -19.19, -46.97, 2, '{330,342,363,398,449}', '{}', '{-16.9,-46.25,-19.39,-45.02,-20.46,-45.45,-21.09,-49.04,-21.09,-49.04,-16.96,-49.17,-16.68,-48.83}'),
  (390, 'Grey Mare Swell', 'No land in any direction. The waves are long, and each one takes its time.', 55, -5.87, -50.54, 2, '{287,334,343,415,435,456}', '{}', '{-2.7,-51.23,-4.78,-47.75,-5.95,-47.49,-8.91,-49.94,-6.77,-53.81,-2.9,-51.87}'),
  (391, 'Skua Fetch', 'The outer ocean. Even the gulls have turned back.', 35, -31.68, 39.97, 2, '{341,368,387,419}', '{}', '{-30.03,41.2,-32.8,40.91,-32.79,38.89,-30.47,38.54,-29.62,40.53}'),
  (392, 'Thin Ice Swell', 'Blue on blue, and a ship that suddenly feels small.', 59, -31.53, -40.12, 2, '{328,354,409,443}', '{il_thin_ice,il_kettle_floe}', '{-34.09,-39.45,-32.5,-41.93,-30.16,-40.72,-29.52,-39.48,-30.79,-38.21,-33.62,-38.53}'),
  (393, 'Broken Mast Run', 'Something large breathes out on the left side, looks at you, and goes under.', 64, -47.26, -19.4, 2, '{320,347,351,431,433,462}', '{}', '{-44.44,-20.54,-46.03,-16.67,-47.85,-16.35,-50.03,-18.78,-49.19,-21.71,-45.53,-21.94}'),
  (394, 'Drowned Sun Gloaming', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -1.28, 51.08, 3, '{352,367,399}', '{}', '{0.05,49.88,-0.36,52.08,-1.14,52.51,-2.13,52.02,-2.64,50.07,-0.4,49.26}'),
  (395, 'Broken Chain Verge', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 49.27, 13.83, 4, '{361,372,437,445}', '{}', '{50.14,11.54,51.18,14.14,50.75,14.75,48.77,15.34,48.11,14.99,47.48,11.81,47.48,11.81}'),
  (396, 'White Horses Rolls', 'The outer ocean. Even the gulls have turned back.', 51, -45.25, 23.94, 2, '{362,411}', '{}', '{-44.16,24.35,-45.72,25.58,-45.91,25.6,-46.11,25.49,-46.7,24.56,-45.39,22.11,-44.39,22.44}'),
  (397, 'Sleepless Expanse', 'Blue on blue, and a ship that suddenly feels small.', 51, -47.9, 18.7, 2, '{370,425}', '{}', '{-46.59,18.12,-47.02,19.55,-47.86,19.96,-49.65,19.35,-48.43,17.07,-46.81,17.65}'),
  (398, 'Drifting Acre Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 62, -22.18, -46.45, 2, '{342,389,426,451}', '{il_drifting_acre}', '{-21.09,-49.04,-20.46,-45.45,-21.9,-44.69,-23.96,-46.49,-23.97,-47.34}'),
  (399, 'Long Night Gloaming', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 0.87, 51.47, 3, '{367,394}', '{}', '{2.03,50.48,1.97,52.09,1.01,52.7,-0.36,52.08,0.05,49.88}'),
  (400, 'Far Lantern Deep', 'No land in any direction. The waves are long, and each one takes its time.', 51, -50.64, 9.9, 2, '{358,364,412,429}', '{}', '{-50.44,11.53,-50.97,11.34,-51.92,9.92,-51.79,8.99,-49.91,8.08,-48.55,10.24,-49.05,11.05}'),
  (401, 'Drowned Drum Rolls', 'The outer ocean. Even the gulls have turned back.', 52, -42.76, 29, 2, '{380}', '{}', '{-41.75,27.96,-41.63,29.33,-42.89,30.48,-43.43,30.53,-43.48,30.51,-44.32,29.05,-44.23,28.48,-43.55,27.73}'),
  (402, 'Whisper Gulf', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -15.97, 49.18, 3, '{359,424,439}', '{}', '{-15.98,47.54,-14.54,48.87,-14.68,49.81,-15.84,50.62,-17.85,49.69,-17.87,47.67}'),
  (403, 'Last Biscuit Rolls', 'Something large breathes out on the left side, looks at you, and goes under.', 67, -51.45, -5.41, 2, '{331,345,407,427,463,468}', '{}', '{-50.57,-8.34,-48.6,-5.56,-50.58,-2.18,-53.59,-3.1,-53.87,-7.15,-52.25,-8.54}'),
  (404, 'Cold Supper Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 45, 50.01, -13.39, 2, '{337,374,432,447,470}', '{}', '{47.5,-11.38,48.15,-15.84,51.78,-15.65,52.76,-13.03,50.89,-10.69}'),
  (405, 'Narwhal Heave', 'No land in any direction. The waves are long, and each one takes its time.', 57, 12.63, -50.22, 2, '{340,365,453,460,495}', '{}', '{13.81,-53.28,15.87,-48.94,11.42,-47.3,9.5,-51.23,13.33,-53.41}'),
  (406, 'North Star Deep', 'The outer ocean. Even the gulls have turned back.', 69, -43.9, -27.74, 2, '{322,351,381,431,454,471}', '{}', '{-41.73,-25.78,-44.76,-24.97,-46.89,-27.21,-44.97,-30.69,-42.8,-30.57,-40.98,-28.2}'),
  (407, 'Kraken Deep', 'Blue on blue, and a ship that suddenly feels small.', 66, -50.73, -11.4, 2, '{345,347,403,433,463,482}', '{}', '{-47.78,-11.14,-50.57,-8.34,-52.25,-8.54,-53.66,-12.56,-52.84,-13.66,-49.16,-13.83}'),
  (408, 'Moth Murk', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 15.81, 49.6, 3, '{366,384,440,442}', '{}', '{17.96,49.78,15.6,50.98,14.42,50.04,14.44,49.03,16.11,47.92,17.76,48.15,18.17,48.68}'),
  (409, 'Homesick Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 59, -36.14, -37.79, 2, '{332,354,392,443,452,484}', '{}', '{-33.62,-38.53,-34.71,-34.94,-37.85,-34.46,-38.58,-39.47,-36.98,-40.53,-34.09,-39.45}'),
  (410, 'Old Map Fall', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 24.59, 46.15, 4, '{326,375,384,420,440,475,478}', '{}', '{25.77,44.53,26.82,47.25,25.05,49.02,22.77,48.78,22.26,48.24,21.96,44.84,23.4,43.69}'),
  (411, 'White Horses Heave', 'The outer ocean. Even the gulls have turned back.', 51, -46.99, 23.01, 2, '{396}', '{}', '{-45.39,22.11,-46.7,24.56,-47.62,24.25,-48.33,22.38,-47.67,21.86,-45.51,21.95}'),
  (412, 'Far Lantern Heave', 'Blue on blue, and a ship that suddenly feels small.', 62, -51.79, 7.53, 2, '{358,400,414,457}', '{}', '{-49.91,8.08,-51.79,8.99,-53.42,7.89,-53.1,6.22,-49.49,5.74}'),
  (413, 'Kettle Floe Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 59, -28.52, -43.91, 2, '{379,426,446,461}', '{il_slow_floe,il_kettle_floe,il_thin_ice}', '{-26.7,-44.69,-27.12,-42.79,-27.65,-42.55,-29.26,-42.78,-30.25,-43.9,-30.09,-45.11,-27.99,-46.1}'),
  (414, 'Far Lantern Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 62, -52.18, 4.61, 2, '{353,358,412,427,457,481}', '{}', '{-51.19,2.01,-49.15,5.34,-49.49,5.74,-53.1,6.22,-54.77,4.33,-54.37,2.66}'),
  (415, 'Thunderhead Run', 'No land in any direction. The waves are long, and each one takes its time.', 54, 0.29, -52.46, 2, '{343,356,390,421,456,472}', '{}', '{0.57,-49.65,-2.7,-51.23,-2.9,-51.87,-0.37,-55.72,2.95,-53.71,2.98,-51.35}'),
  (416, 'Lost Letter Fetch', 'The outer ocean. Even the gulls have turned back.', 67, 23.67, -46.88, 2, '{344,346,388,418,436,480}', '{}', '{25.39,-48.68,25.15,-45.79,23.11,-44.63,22.37,-44.72,21.04,-46.32,22.91,-49.98}'),
  (417, 'Black Pearl Rolls', 'Blue on blue, and a ship that suddenly feels small.', 50, 52.17, 6.17, 2, '{360,372,441,464,494}', '{}', '{55.19,6.76,52.09,9.39,52.05,9.39,49.01,6.32,51.66,3.17,54.98,4.72}'),
  (418, 'Narwhal Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 67, 19.95, -48.79, 2, '{340,344,416,453,487}', '{}', '{22.91,-49.98,21.04,-46.32,17.62,-46.28,16.38,-48.73,19.84,-51.74,22.76,-50.38}'),
  (419, 'Silver Whale Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -31.91, 42.06, 2, '{387,391,450}', '{}', '{-30.71,43.36,-32.66,43.09,-33.47,41.64,-33.45,41.52,-32.8,40.91,-30.03,41.2,-30.06,42.73}'),
  (420, 'Old Map Maw', 'The water runs downhill here, a little. You try not to think about it.', 70, 27.73, 44.93, 4, '{375,410,459,475}', '{}', '{28.33,43.69,29.14,45.35,27.89,47.21,26.82,47.25,25.77,44.53,27.22,43.41}'),
  (421, 'Thunderhead Deep', 'The outer ocean. Even the gulls have turned back.', 54, 5.64, -52.54, 2, '{356,365,415,460,472,505}', '{}', '{7.18,-55.31,8.77,-51.44,5.83,-49.6,2.98,-51.35,2.95,-53.71,5.78,-55.65}'),
  (422, 'Grey Mare Run', 'Blue on blue, and a ship that suddenly feels small.', 62, -14.33, -50.89, 2, '{334,363,435,449,485}', '{}', '{-12.87,-53.41,-11.13,-49.54,-11.82,-48.62,-16.68,-48.83,-16.96,-49.17,-16.67,-53.41}'),
  (423, 'Empty Cask Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 47, 46.41, -25.44, 2, '{350,369,376,458,467,502}', '{}', '{49.38,-25.84,47.07,-22.14,45.83,-22.3,43.59,-25.52,44.75,-28.26,48.78,-27.4}'),
  (424, 'Whisper Gloaming', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -19.75, 49.2, 3, '{359,385,402,439,466}', '{}', '{-18.86,50.9,-21.12,50.89,-21.22,50.82,-21.35,49.5,-20.41,47.82,-18.22,47.28,-17.87,47.67,-17.85,49.69}'),
  (425, 'Sleepless Swell', 'No land in any direction. The waves are long, and each one takes its time.', 51, -50.08, 17.54, 2, '{370,386,397}', '{}', '{-49.79,19.33,-51.35,17.95,-51.29,17.24,-49.79,15.89,-49.71,15.88,-48.71,16.44,-48.43,17.07,-49.65,19.35,-49.65,19.36}'),
  (426, 'Old Captain Heave', 'The outer ocean. Even the gulls have turned back.', 58, -25.75, -46.44, 2, '{379,398,413,451,461,496}', '{il_drifting_acre}', '{-23.96,-46.49,-25.32,-44.85,-26.7,-44.69,-27.99,-46.1,-27.64,-48.45,-26.52,-48.99,-23.97,-47.34}'),
  (427, 'Last Biscuit Swell', 'Blue on blue, and a ship that suddenly feels small.', 67, -53.11, 0.01, 2, '{331,353,403,414,468,481,491}', '{}', '{-49.83,-0.75,-51.19,2.01,-54.37,2.66,-55.9,0.81,-55.36,-2.09,-53.59,-3.1,-50.58,-2.18}'),
  (428, 'Cold Supper Run', 'Something large breathes out on the left side, looks at you, and goes under.', 45, 52.84, -5.75, 2, '{323,374,383,447,477,493}', '{}', '{53.55,-2.56,49.87,-4.74,49.72,-5.49,51.82,-8.36,54.96,-7.77,55.77,-5.08}'),
  (429, 'Far Lantern Run', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -51.63, 12.65, 2, '{400}', '{}', '{-50.68,13.29,-52.39,14.25,-53.43,12.78,-53.31,12.53,-50.97,11.34,-50.44,11.53}'),
  (430, 'Torn Flag Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 49, 42.52, -32.17, 2, '{335,376,378,448,467,510,520}', '{}', '{44.23,-29.37,40.28,-30.18,39.04,-32.8,39.25,-33.34,43.96,-35.15,44.97,-34.72,45.74,-33.05}'),
  (431, 'Moonpath Rolls', 'The outer ocean. Even the gulls have turned back.', 65, -47.56, -24.24, 2, '{351,393,406,462,471,492}', '{}', '{-45.53,-21.94,-49.19,-21.71,-50.47,-23.38,-49.21,-27.02,-46.89,-27.21,-44.76,-24.97}'),
  (432, 'Empty Cask Deep', 'Blue on blue, and a ship that suddenly feels small.', 45, 50.25, -18.09, 2, '{337,369,404,458,470,490}', '{}', '{51.78,-15.65,48.15,-15.84,47.48,-16.59,48.36,-20.57,51.69,-20.52,53.21,-17.75}'),
  (433, 'Kraken Heave', 'Something large breathes out on the left side, looks at you, and goes under.', 64, -50.95, -16.1, 2, '{347,393,407,462,482}', '{}', '{-49.16,-13.83,-52.84,-13.66,-53.82,-17.89,-50.03,-18.78,-47.85,-16.35}'),
  (434, 'Wailing Fang Swell', 'The horizon goes up and down. After an hour, so does breakfast.', 62, 34.17, -41.09, 2, '{373,382,455,476}', '{il_first_fang,il_wailing_fang}', '{35.65,-38.93,32.36,-39.85,32.07,-40.6,32.52,-41.48,34.76,-42.86,36.39,-41.34}'),
  (435, 'Grey Mare Deep', 'No land in any direction. The waves are long, and each one takes its time.', 59, -10.01, -52.83, 2, '{334,390,422,485,488}', '{}', '{-6.77,-53.81,-8.91,-49.94,-11.13,-49.54,-12.87,-53.41,-10.96,-56.06,-6.9,-54.19}'),
  (436, 'Black Bite Run', 'The outer ocean. Even the gulls have turned back.', 69, 26.79, -46.63, 2, '{388,416,444,473,480}', '{il_black_bite}', '{28.41,-45.86,26.22,-45.2,25.15,-45.79,25.39,-48.68,27.11,-49.03,28.72,-46.69}'),
  (437, 'Nothing Maw', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 52.36, 12.59, 4, '{372,395,445,464,474,503}', '{}', '{52.09,9.39,54.98,12.44,54.74,13.34,53.29,14.3,51.18,14.14,50.14,11.54,52.05,9.39}'),
  (438, 'Titan''s Step Verge', 'The water runs downhill here, a little. You try not to think about it.', 70, 50.98, 18.28, 4, '{445}', '{}', '{52.02,18.87,50.79,19.48,49.85,18.91,49.89,17.61,51.25,16.93,52.2,17.37}'),
  (439, 'Whisper Dark', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -17.02, 51.45, 3, '{402,424,466}', '{}', '{-15.84,50.62,-15.73,51.89,-16.52,52.74,-18.32,52.2,-18.86,50.9,-17.85,49.69}'),
  (440, 'Moth Dark', 'It is noon. The stars are out.', 70, 20.01, 50.41, 3, '{384,408,410,442,478,483}', '{}', '{21.66,52.12,19.27,52.23,18.75,51.86,17.96,49.78,18.17,48.68,22.26,48.24,22.77,48.78}'),
  (441, 'Black Pearl Swell', 'The outer ocean. Even the gulls have turned back.', 50, 54.27, 1.63, 2, '{360,383,417,477,494}', '{}', '{53.65,-1.54,58.35,1.51,54.98,4.72,51.66,3.17,51.17,1.38}'),
  (442, 'Moth Gulf', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 16.85, 51.62, 3, '{408,440}', '{}', '{18.75,51.86,16.53,52.96,15.55,51.95,15.6,50.98,17.96,49.78}'),
  (443, 'Thin Ice Run', 'Something large breathes out on the left side, looks at you, and goes under.', 59, -34.54, -42.05, 2, '{392,409,446,484,497}', '{il_thin_ice}', '{-34.27,-44.39,-32.52,-42.4,-32.5,-41.93,-34.09,-39.45,-36.98,-40.53,-36.75,-43.84}'),
  (444, 'Thunder Molar Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 69, 30.13, -45.37, 2, '{436,465,473}', '{il_first_fang,il_thunder_molar,il_black_bite}', '{31.54,-47.29,31.6,-44.35,30.45,-43.88,28.8,-44.85,28.41,-45.86,28.72,-46.69}'),
  (445, 'Nothing Brink', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 52.11, 15.85, 4, '{395,437,438,474}', '{}', '{53.29,14.3,53.31,16.93,52.2,17.37,51.25,16.93,50.75,14.75,51.18,14.14}'),
  (446, 'Thin Ice Expanse', 'The outer ocean. Even the gulls have turned back.', 59, -31.92, -44.37, 2, '{413,443,461,497}', '{il_thin_ice}', '{-30.25,-43.9,-32.52,-42.4,-34.27,-44.39,-32.8,-47,-30.09,-45.11}'),
  (447, 'Cold Supper Heave', 'Blue on blue, and a ship that suddenly feels small.', 45, 53.71, -10.42, 2, '{374,404,428,470,493,521}', '{}', '{54.96,-7.77,51.82,-8.36,50.89,-10.69,52.76,-13.03,55.75,-12.46,56.64,-9.95}'),
  (448, 'Torn Flag Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 62, 40.89, -36.41, 2, '{378,430,455,510,519}', '{}', '{43.96,-35.15,39.25,-33.34,37.96,-36.91,41.1,-39.45,42.21,-39.19}'),
  (449, 'Storm Glass Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 62, -19.33, -51.23, 2, '{389,422,451,500,512}', '{}', '{-16.96,-49.17,-21.09,-49.04,-22.07,-51.41,-20.82,-53.69,-16.9,-53.66,-16.67,-53.41}'),
  (450, 'Silver Whale Run', 'No land in any direction. The waves are long, and each one takes its time.', 35, -32.22, 44.28, 2, '{419}', '{}', '{-31.22,45.18,-33.12,45.26,-33.62,44.85,-33.65,44.66,-32.66,43.09,-30.71,43.36,-30.88,44.77}'),
  (451, 'Storm Glass Fetch', 'The outer ocean. Even the gulls have turned back.', 62, -23.88, -49.34, 2, '{398,426,449,496,500}', '{}', '{-21.09,-49.04,-23.97,-47.34,-26.52,-48.99,-25.38,-51.55,-22.07,-51.41,-21.09,-49.04}'),
  (452, 'North Star Expanse', 'Blue on blue, and a ship that suddenly feels small.', 59, -40.44, -37.15, 2, '{381,409,454,484,515}', '{}', '{-38.58,-39.47,-37.85,-34.46,-38.07,-34.24,-40.46,-33.99,-43.46,-36.58,-41.66,-40.21}'),
  (453, 'Green Flash Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 67, 16.93, -52.26, 2, '{340,405,418,487,495,530}', '{}', '{19.84,-51.74,16.38,-48.73,15.87,-48.94,13.81,-53.28,17.14,-55.25,19.2,-54.31}'),
  (454, 'Moonpath Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 70, -43.58, -33.5, 2, '{381,406,452,471,515,518}', '{}', '{-43.46,-36.58,-40.46,-33.99,-42.8,-30.57,-44.97,-30.69,-46.54,-32.71,-45.16,-36.21}'),
  (455, 'Petrel Deep', 'No land in any direction. The waves are long, and each one takes its time.', 62, 38.09, -39.88, 2, '{378,382,434,448,476,519}', '{}', '{41.1,-39.45,37.96,-36.91,36.2,-37.61,35.65,-38.93,36.39,-41.34,39.29,-42.61}'),
  (456, 'Thunderhead Fetch', 'The outer ocean. Even the gulls have turned back.', 54, -3.62, -55.04, 2, '{390,415,472,488,513}', '{}', '{-0.37,-55.72,-2.9,-51.87,-6.77,-53.81,-6.9,-54.19,-4.48,-58.5,-0.49,-56.21}'),
  (457, 'Nine Days Run', 'Blue on blue, and a ship that suddenly feels small.', 62, -54.8, 6.94, 2, '{412,414,481,498}', '{}', '{-53.1,6.22,-53.42,7.89,-54.06,8.29,-56.35,8,-56.56,5.55,-54.77,4.33}'),
  (458, 'Salt Prayer Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 46, 50.32, -22.99, 2, '{369,423,432,490,502,550}', '{}', '{51.69,-20.52,48.36,-20.57,47.07,-22.14,49.38,-25.84,53.13,-24.58,53.53,-23.54}'),
  (459, 'Torn Sky Plunge', 'The water runs downhill here, a little. You try not to think about it.', 70, 30.06, 46.48, 4, '{420,469,475}', '{}', '{31.48,46.17,29.88,48.58,29.84,48.59,27.89,47.21,29.14,45.35,30.71,45.11,31.38,45.64}'),
  (460, 'Green Flash Deep', 'No land in any direction. The waves are long, and each one takes its time.', 57, 10.23, -54.43, 2, '{365,405,421,495,505,562}', '{}', '{11.23,-57.67,13.33,-53.41,9.5,-51.23,8.77,-51.44,7.18,-55.31,10.45,-57.84}'),
  (461, 'Old Captain Swell', 'The outer ocean. Even the gulls have turned back.', 59, -30.03, -47.08, 2, '{413,426,446,496,497,538}', '{}', '{-27.64,-48.45,-27.99,-46.1,-30.09,-45.11,-32.8,-47,-32.97,-48.36,-30.51,-49.85}'),
  (462, 'Kraken Fetch', 'Blue on blue, and a ship that suddenly feels small.', 64, -52.04, -20.77, 2, '{393,431,433,482,492,532}', '{}', '{-49.19,-21.71,-50.03,-18.78,-53.82,-17.89,-54.4,-18.26,-54.89,-23.14,-54.82,-23.22,-50.47,-23.38}'),
  (463, 'Kraken Run', 'Something large breathes out on the left side, looks at you, and goes under.', 66, -55.22, -9.82, 2, '{403,407,468,482,555,557}', '{}', '{-53.66,-12.56,-52.25,-8.54,-53.87,-7.15,-58.45,-7.94,-58.69,-8.36,-57.6,-12.26}'),
  (464, 'Nothing Plunge', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 55.28, 9.84, 4, '{417,437,494,503,539}', '{}', '{57.64,11.19,54.98,12.44,52.09,9.39,55.19,6.76,57.92,8.52}'),
  (465, 'Wailing Fang Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 62, 33.02, -45.43, 2, '{444,473,476,509}', '{il_wailing_fang}', '{34.59,-44.2,31.61,-44.34,31.6,-44.35,31.54,-47.29,31.98,-47.81,35.42,-45.74}'),
  (466, 'Whisper Hush', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -19.76, 52.59, 3, '{424,439,479,499}', '{}', '{-18.86,50.9,-18.32,52.2,-19.08,53.91,-21.01,54.26,-21.12,50.89}'),
  (467, 'Torn Flag Expanse', 'Blue on blue, and a ship that suddenly feels small.', 48, 47.41, -30.16, 2, '{376,423,430,502,520,566}', '{}', '{48.78,-27.4,44.75,-28.26,44.23,-29.37,45.74,-33.05,49.93,-32.09,50.69,-30.65}'),
  (468, 'Dolphin Heave', 'Something large breathes out on the left side, looks at you, and goes under.', 67, -56.03, -5.09, 2, '{403,427,463,491,557}', '{}', '{-53.87,-7.15,-53.59,-3.1,-55.36,-2.09,-59.17,-4.1,-58.45,-7.94}'),
  (469, 'Torn Sky Brink', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 32.91, 45.95, 4, '{459}', '{}', '{33.87,45.27,33.89,46.6,32.89,47.17,31.48,46.17,31.38,45.64,32.84,44.8}'),
  (470, 'Cold Supper Deep', 'No land in any direction. The waves are long, and each one takes its time.', 45, 54.6, -15.1, 2, '{404,432,447,490,521,542}', '{}', '{55.74,-17.79,57.55,-14.92,55.75,-12.46,52.76,-13.03,51.78,-15.65,53.21,-17.75}'),
  (471, 'Moonpath Run', 'The outer ocean. Even the gulls have turned back.', 69, -48.04, -30.03, 2, '{406,431,454,492,518,563}', '{}', '{-44.97,-30.69,-46.89,-27.21,-49.21,-27.02,-51.29,-29.12,-50.44,-32.62,-46.54,-32.71}'),
  (472, 'Cracked Bell Fetch', 'Blue on blue, and a ship that suddenly feels small.', 54, 2.82, -56.64, 2, '{415,421,456,505,513,580}', '{}', '{3.96,-59.88,5.78,-55.65,2.95,-53.71,-0.37,-55.72,-0.49,-56.21,2.11,-59.73}'),
  (473, 'Lost Letter Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 69, 29.46, -48.47, 2, '{436,444,465,480,509,552}', '{}', '{31.98,-47.81,31.54,-47.29,28.72,-46.69,27.11,-49.03,29.03,-51.61,32.16,-49.8}'),
  (474, 'Nothing Fall', 'The water runs downhill here, a little. You try not to think about it.', 70, 54.49, 15.83, 4, '{437,445,503,514}', '{}', '{56.36,15.57,55.57,16.89,53.85,17.19,53.31,16.93,53.29,14.3,54.74,13.34}'),
  (475, 'Old Map Verge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 27.92, 49.49, 4, '{410,420,459,478,508,603}', '{}', '{27.89,47.21,29.84,48.59,28.57,53.01,27.61,53.4,27.54,53.38,25.05,49.02,26.82,47.25}'),
  (476, 'Wailing Fang Deep', 'The outer ocean. Even the gulls have turned back.', 62, 36.48, -43.57, 2, '{434,455,465,509,519,531}', '{il_wailing_fang}', '{36.39,-41.34,34.76,-42.86,34.59,-44.2,35.42,-45.74,36.53,-46.22,39.45,-43.29,39.29,-42.61}'),
  (477, 'Black Pearl Deep', 'Blue on blue, and a ship that suddenly feels small.', 48, 56.8, -2.26, 2, '{383,428,441,493,568,570}', '{}', '{58.35,1.51,53.65,-1.54,53.55,-2.56,55.77,-5.08,59.59,-4.28,59.73,0.01,58.54,1.48}'),
  (478, 'Black Wick Murk', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 24, 51.73, 3, '{410,440,475,483,546,572}', '{}', '{23.16,54.68,21.66,52.12,22.77,48.78,25.05,49.02,27.54,53.38,23.64,54.86}'),
  (479, 'Halfway Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -22.36, 52.68, 2, '{466,526}', '{}', '{-23.54,54.02,-23.51,52.11,-22.27,51.03,-21.22,50.82,-21.12,50.89,-21.01,54.26,-21.28,54.57}'),
  (480, 'Lost Letter Rolls', 'No land in any direction. The waves are long, and each one takes its time.', 69, 25.9, -51.12, 2, '{416,436,473,487,552,581}', '{}', '{29.03,-51.61,27.11,-49.03,25.39,-48.68,22.91,-49.98,22.76,-50.38,25.48,-54.54,28.69,-52.83}'),
  (481, 'Nine Days Expanse', 'The outer ocean. Even the gulls have turned back.', 62, -57.21, 3.41, 2, '{414,427,457,491,498,577}', '{}', '{-54.77,4.33,-56.56,5.55,-59.91,4.8,-60,1.76,-55.9,0.81,-54.37,2.66}'),
  (482, 'Kraken Swell', 'Blue on blue, and a ship that suddenly feels small.', 66, -55.61, -15.03, 2, '{407,433,462,463,532,555,590}', '{}', '{-53.82,-17.89,-52.84,-13.66,-53.66,-12.56,-57.6,-12.26,-58.97,-14.26,-57.87,-17.19,-54.4,-18.26}'),
  (483, 'Black Wick Gloaming', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 20.18, 53.98, 3, '{440,478,516,546}', '{}', '{23.16,54.68,20,56.19,18.71,55.18,19.27,52.23,21.66,52.12}'),
  (484, 'Homesick Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 59, -39.17, -42.37, 2, '{409,443,452,497,515,574,575}', '{}', '{-36.75,-43.84,-36.98,-40.53,-38.58,-39.47,-41.66,-40.21,-42.44,-41.67,-41.06,-44.76,-38.49,-45.43}'),
  (485, 'Swordfish Run', 'No land in any direction. The waves are long, and each one takes its time.', 62, -14.33, -55.93, 2, '{422,435,488,512,576}', '{}', '{-12.87,-53.41,-16.67,-53.41,-16.9,-53.66,-16.72,-58.35,-11.56,-58.6,-10.96,-56.06}'),
  (486, 'Rope''s End Fetch', 'The outer ocean. Even the gulls have turned back.', 51, -56.88, 10.34, 2, '{498,524}', '{}', '{-56.72,8.5,-55.59,10.65,-55.97,11.65,-57.51,11.63,-58.86,9.3}'),
  (487, 'Lost Letter Heave', 'Blue on blue, and a ship that suddenly feels small.', 69, 22.18, -53.56, 2, '{418,453,480,530,581,594}', '{}', '{25.48,-54.54,22.76,-50.38,19.84,-51.74,19.2,-54.31,22.05,-56.49,25.11,-55.48}'),
  (488, 'Swordfish Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 55, -7.89, -57.44, 2, '{435,456,485,513,579,583}', '{}', '{-4.48,-58.5,-6.9,-54.19,-10.96,-56.06,-11.56,-58.6,-11.54,-58.63,-7.21,-60.62,-4.65,-59.06}'),
  (489, 'Sunken Crown Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -41.2, 40.95, 2, '{523}', '{}', '{-41.26,39.45,-39.96,40.95,-40.22,42.41,-42.73,41.6,-41.86,39.61,-41.43,39.41}'),
  (490, 'Salt Prayer Swell', 'No land in any direction. The waves are long, and each one takes its time.', 46, 54.51, -20.44, 2, '{432,458,470,542,550,605}', '{}', '{57.49,-20.4,55.74,-17.79,53.21,-17.75,51.69,-20.52,53.53,-23.54,56.85,-22.32}'),
  (491, 'Nine Days Fetch', 'The outer ocean. Even the gulls have turned back.', 67, -58.21, -0.95, 2, '{427,468,481,557,577,596}', '{}', '{-55.9,0.81,-60,1.76,-60.99,0.77,-60.69,-3.07,-59.17,-4.1,-55.36,-2.09}'),
  (492, 'Moonpath Fetch', 'Blue on blue, and a ship that suddenly feels small.', 64, -52.23, -25.86, 2, '{431,462,471,563,586}', '{}', '{-49.21,-27.02,-50.47,-23.38,-54.82,-23.22,-55.13,-28.05,-51.29,-29.12}'),
  (493, 'Cold Supper Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 45, 57.84, -7.24, 2, '{428,447,477,521,568,592}', '{}', '{59.59,-4.28,55.77,-5.08,54.96,-7.77,56.64,-9.95,59.89,-9.44,60.95,-5.61}'),
  (494, 'Black Pearl Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 50, 58.03, 5.58, 2, '{417,441,464,539,570,614}', '{}', '{60.51,7.32,57.92,8.52,55.19,6.76,54.98,4.72,58.35,1.51,58.54,1.48,61.18,5.27}'),
  (495, 'Green Flash Heave', 'No land in any direction. The waves are long, and each one takes its time.', 64, 14.41, -56.5, 2, '{405,453,460,530,562,601}', '{}', '{16.55,-58.52,17.14,-55.25,13.81,-53.28,13.33,-53.41,11.23,-57.67,14.37,-59.58}'),
  (496, 'Old Captain Deep', 'The outer ocean. Even the gulls have turned back.', 60, -28.03, -51.18, 2, '{426,451,461,500,538,591}', '{}', '{-26.81,-54.08,-25.38,-51.55,-26.52,-48.99,-27.64,-48.45,-30.51,-49.85,-30.23,-53.41}'),
  (497, 'Homesick Swell', 'Blue on blue, and a ship that suddenly feels small.', 59, -35.51, -46.4, 2, '{443,446,461,484,538,574,608}', '{}', '{-32.97,-48.36,-32.8,-47,-34.27,-44.39,-36.75,-43.84,-38.49,-45.43,-37.59,-48.76,-35.15,-49.52}'),
  (498, 'Nine Days Deep', 'Something large breathes out on the left side, looks at you, and goes under.', 62, -58.06, 7.21, 2, '{457,481,486,524,577,582}', '{}', '{-56.56,5.55,-56.35,8,-56.72,8.5,-58.86,9.3,-59.93,9.08,-60.68,5.77,-59.91,4.8}'),
  (499, 'Under-Choir Gloaming', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -19.25, 55.38, 3, '{466,526,547}', '{}', '{-19.08,53.91,-18,54.85,-17.88,56.84,-21.04,57.05,-21.28,54.57,-21.01,54.26}'),
  (500, 'Storm Glass Expanse', 'No land in any direction. The waves are long, and each one takes its time.', 62, -23.7, -53.63, 2, '{449,451,496,512,591,593}', '{}', '{-22.29,-56.27,-20.82,-53.69,-22.07,-51.41,-25.38,-51.55,-26.81,-54.08,-25.85,-56.02}'),
  (501, 'Deep Breath Rolls', 'The outer ocean. Even the gulls have turned back.', 51, -48.82, 32.49, 2, '{507,556,584}', '{}', '{-47.32,32.14,-48.35,33.66,-49.94,34.17,-50.68,33.85,-50.99,33.08,-48.59,30.71,-47.43,31.64}'),
  (502, 'Salt Prayer Expanse', 'Blue on blue, and a ship that suddenly feels small.', 46, 51.85, -27.55, 2, '{423,458,467,550,566,617}', '{}', '{54.76,-27.75,53.13,-24.58,49.38,-25.84,48.78,-27.4,50.69,-30.65,53.6,-30.08}'),
  (503, 'Thunder Stair Verge', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 57.17, 13.88, 4, '{437,464,474,514,539,564,612}', '{}', '{59.8,13.99,58.21,15.66,56.36,15.57,54.74,13.34,54.98,12.44,57.64,11.19,59.79,13.06}'),
  (504, 'Weeping Sail Swell', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -45.08, 37.88, 2, '{522}', '{}', '{-44.83,36.49,-43.77,38.15,-43.84,38.67,-44.17,38.95,-46.46,38.78,-46.64,38.6,-45.7,36.47,-45.28,36.34}'),
  (505, 'Cracked Bell Deep', 'No land in any direction. The waves are long, and each one takes its time.', 55, 7.09, -58.48, 2, '{421,460,472,562,580,615}', '{}', '{5.78,-55.65,3.96,-59.88,5.19,-61.2,8.73,-60.91,10.45,-57.84,7.18,-55.31}'),
  (506, 'Cinnamon Run', 'The outer ocean. Even the gulls have turned back.', 51, -55.76, 19.57, 2, '{529,571}', '{}', '{-54.75,18.8,-54.34,20.75,-54.7,21.07,-57.65,20.17,-57.63,19.53,-56.17,17.89}'),
  (507, 'Deep Breath Fetch', 'Blue on blue, and a ship that suddenly feels small.', 51, -50.38, 30.93, 2, '{501,584}', '{}', '{-52.05,32.23,-51.09,29.76,-50.87,29.66,-48.68,30.33,-48.59,30.71,-50.99,33.08}'),
  (508, 'First Day Verge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 30.99, 50.38, 4, '{475,525,573,603}', '{}', '{28.57,53.01,29.84,48.59,29.88,48.58,32.27,49.24,32.73,51.23,32.63,51.57,29.38,53.07}'),
  (509, 'Ambergris Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 62, 34.58, -48.01, 2, '{465,473,476,531,552,602}', '{}', '{34.52,-51.09,37.43,-48.59,36.53,-46.22,35.42,-45.74,31.98,-47.81,32.16,-49.8}'),
  (510, 'Torn Flag Heave', 'No land in any direction. The waves are long, and each one takes its time.', 62, 45.14, -38.25, 2, '{430,448,519,520,607,610}', '{}', '{47.99,-37.76,44.97,-34.72,43.96,-35.15,42.21,-39.19,44.95,-41.16,47.55,-40.24}'),
  (511, 'Lonely Oar Swell', 'The outer ocean. Even the gulls have turned back.', 51, -53.07, 26.46, 2, '{540,541}', '{}', '{-52.72,25.28,-51.53,26.88,-52.86,27.87,-54.49,27.06,-54.09,25.39,-53.38,25.1}'),
  (512, 'Storm Glass Run', 'Blue on blue, and a ship that suddenly feels small.', 62, -19.29, -56.12, 2, '{449,485,500,593,611}', '{}', '{-16.9,-53.66,-20.82,-53.69,-22.29,-56.27,-21.09,-58.5,-16.93,-58.56,-16.72,-58.35}'),
  (513, 'Cracked Bell Run', 'Something large breathes out on the left side, looks at you, and goes under.', 54, -1.05, -59.5, 2, '{456,472,488,579,580}', '{}', '{-4.65,-59.06,-1.19,-63.02,2.11,-59.73,-0.49,-56.21,-4.48,-58.5}'),
  (514, 'Thunder Stair Plunge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 57.02, 17.33, 4, '{474,503,553,564}', '{}', '{57.44,18.91,56.35,18.67,55.57,16.89,56.36,15.57,58.21,15.66,58.83,18.25}'),
  (515, 'Homesick Expanse', 'No land in any direction. The waves are long, and each one takes its time.', 59, -44.83, -39.33, 2, '{452,454,484,518,575,616}', '{}', '{-41.66,-40.21,-43.46,-36.58,-45.16,-36.21,-47.92,-38.51,-45.81,-42.15,-42.44,-41.67}'),
  (516, 'No Echo Hush', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 17.9, 56.91, 3, '{483,546,598}', '{}', '{16.71,59.21,16.5,56.54,18.27,55.2,18.71,55.18,20,56.19,19.72,58.28,17.09,59.37}'),
  (517, 'Tortoise Heave', 'Blue on blue, and a ship that suddenly feels small.', 35, -35.52, 48, 2, '{536,537}', '{}', '{-35.53,46.36,-34.3,47.57,-34.23,48.81,-36.97,49.88,-37.09,49.72,-36.67,46.45,-36.25,46.27}'),
  (518, 'Moonpath Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 59, -48.16, -35.32, 2, '{454,471,515,563,616,620}', '{}', '{-45.16,-36.21,-46.54,-32.71,-50.44,-32.62,-51.29,-33.85,-49.24,-38.39,-47.92,-38.51}'),
  (519, 'Ambergris Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 62, 42.25, -42.27, 2, '{448,455,476,510,531,607,618}', '{}', '{44.2,-44.49,44.95,-41.16,42.21,-39.19,41.1,-39.45,39.29,-42.61,39.45,-43.29,41.68,-45}'),
  (520, 'Torn Flag Run', 'No land in any direction. The waves are long, and each one takes its time.', 62, 48.5, -34.92, 2, '{430,467,510,566,610}', '{}', '{44.97,-34.72,47.99,-37.76,51.59,-36.09,49.93,-32.09,45.74,-33.05}'),
  (521, 'Red Dawn Fetch', 'The outer ocean. Even the gulls have turned back.', 45, 58.61, -12.16, 2, '{447,470,493,542,592,622}', '{}', '{59.53,-14.9,61.89,-11.79,59.89,-9.44,56.64,-9.95,55.75,-12.46,57.55,-14.92}'),
  (522, 'Deep Breath Swell', 'Blue on blue, and a ship that suddenly feels small.', 40, -47.16, 36.97, 2, '{504,556,561,623}', '{}', '{-48.75,36.41,-47.02,35.68,-45.7,36.47,-46.64,38.6,-48.8,38.4,-49.13,37.88}'),
  (523, 'Sunken Crown Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -41.88, 43.02, 2, '{489,543,589}', '{}', '{-40.11,42.63,-42.18,44.77,-43.62,43.97,-42.88,41.67,-42.73,41.6,-40.22,42.41}'),
  (524, 'Rope''s End Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -58.94, 11.53, 2, '{486,498,533,582,595}', '{}', '{-58.86,9.3,-57.51,11.63,-58.81,13.52,-59.99,13.59,-61.2,10.41,-59.93,9.08}'),
  (525, 'First Day Brink', 'The water runs downhill here, a little. You try not to think about it.', 70, 33.93, 49.7, 4, '{508,559,565}', '{}', '{35.38,50.16,32.73,51.23,32.27,49.24,32.78,48.72,34.99,48.76,35.52,49.43}'),
  (526, 'Under-Choir Hush', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -23.12, 55.76, 3, '{479,499,528,547,604,609}', '{}', '{-25.17,56.58,-24.26,54.37,-23.54,54.02,-21.28,54.57,-21.04,57.05,-21.38,57.56,-24.43,57.98}'),
  (527, 'Last Gull Maw', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 39.47, 45.68, 4, '{535,569}', '{}', '{38.17,45.52,39.42,44.49,40.63,45.18,40.34,46.63,39.23,47,38.19,46.28}'),
  (528, 'Turning Tide Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -26.04, 54.55, 2, '{526,558,604}', '{}', '{-27.38,55.92,-27.6,53.88,-27.58,53.84,-25.7,53.34,-24.26,54.37,-25.17,56.58}'),
  (529, 'Cinnamon Rolls', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -56.41, 21.72, 2, '{506,571,621}', '{}', '{-54.97,22.48,-57.85,23.06,-58.12,22.89,-58.43,21.22,-57.65,20.17,-54.7,21.07}'),
  (530, 'Green Flash Swell', 'No land in any direction. The waves are long, and each one takes its time.', 69, 19.25, -57.37, 2, '{453,487,495,594,601}', '{}', '{22.05,-56.49,19.2,-54.31,17.14,-55.25,16.55,-58.52,20.69,-61}'),
  (531, 'Ambergris Heave', 'The outer ocean. Even the gulls have turned back.', 62, 39.18, -46.26, 2, '{476,509,519,602,618}', '{}', '{40.52,-49.54,41.68,-45,39.45,-43.29,36.53,-46.22,37.43,-48.59}'),
  (532, 'Marlin Swell', 'Blue on blue, and a ship that suddenly feels small.', 64, -57.21, -20.25, 2, '{462,482,586,590}', '{}', '{-54.89,-23.14,-54.4,-18.26,-57.87,-17.19,-62.14,-22.21,-62.07,-22.43}'),
  (533, 'Rope''s End Deep', 'Something large breathes out on the left side, looks at you, and goes under.', 51, -58.7, 15.51, 2, '{524,595,626}', '{}', '{-57.12,16.14,-59.9,17.2,-61.02,14.88,-59.99,13.59,-58.81,13.52,-56.92,14.84}'),
  (534, 'Upside-Down Plunge', 'The water runs downhill here, a little. You try not to think about it.', 70, 56.09, 23.87, 4, '{567}', '{}', '{56.65,22.21,57.31,24.49,56.23,25.01,54.99,24.45,55.01,23.24}'),
  (535, 'Last Gull Brink', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 38.07, 47.7, 4, '{527,565,569,628}', '{}', '{39.23,47,39.01,49.1,38.47,49.44,37.25,48.89,37.01,47,38.19,46.28}'),
  (536, 'Tortoise Rolls', 'The outer ocean. Even the gulls have turned back.', 35, -34.63, 50.28, 2, '{517,613,619}', '{}', '{-36.97,49.88,-34.23,48.81,-33.58,49.23,-33.09,51.02,-33.34,51.94,-33.5,52.1,-36.79,51.47}'),
  (537, 'Tortoise Expanse', 'Blue on blue, and a ship that suddenly feels small.', 35, -38.18, 47.66, 2, '{517,606,619}', '{}', '{-40.01,47.84,-38.23,46.14,-37.68,46.05,-36.67,46.45,-37.09,49.72,-39.84,48.85}'),
  (538, 'Old Captain Run', 'Something large breathes out on the left side, looks at you, and goes under.', 59, -32.76, -51.56, 2, '{461,496,497,591,608}', '{}', '{-30.23,-53.41,-30.51,-49.85,-32.97,-48.36,-35.15,-49.52,-34.67,-56.16,-34.48,-56.27,-34.15,-56.47}'),
  (539, 'Thunder Stair Brink', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 60.24, 10.35, 4, '{464,494,503,612,614}', '{}', '{60.51,7.32,63.56,10.7,59.79,13.06,57.64,11.19,57.92,8.52}'),
  (540, 'Lonely Oar Deep', 'No land in any direction. The waves are long, and each one takes its time.', 51, -54.11, 28.56, 2, '{511,541,600,624}', '{}', '{-52.83,28.89,-54.14,30.31,-56.05,29.58,-55.86,27.77,-54.49,27.06,-52.86,27.87}'),
  (541, 'Lonely Oar Run', 'The outer ocean. Even the gulls have turned back.', 51, -55.48, 25.89, 2, '{511,540,597,624}', '{}', '{-56.85,25.08,-55.12,24.66,-54.09,25.39,-54.49,27.06,-55.86,27.77,-57.27,26.38}'),
  (542, 'Salt Prayer Heave', 'Blue on blue, and a ship that suddenly feels small.', 45, 58.66, -17.66, 2, '{470,490,521,605,622}', '{}', '{62.46,-19.11,59.53,-14.9,57.55,-14.92,55.74,-17.79,57.49,-20.4}'),
  (543, 'Sunken Crown Rolls', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -44.47, 42.19, 2, '{523,589,627}', '{}', '{-46.18,41.46,-44.33,40.86,-42.88,41.67,-43.62,43.97,-45.16,44.36,-46.43,41.81}'),
  (544, 'Cold Lamp Gloaming', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 1.69, 61.37, 3, '{549,588,625}', '{}', '{1.8,63.64,-0.31,61.2,-0.29,61.06,0.12,60.52,2.41,60.09,3.54,60.89,3.52,62.2}'),
  (545, 'Sleeping Eel Dark', 'It is noon. The stars are out.', 70, -16.18, 59.27, 3, '{547,560,631}', '{}', '{-18.09,60.58,-17.29,57.71,-14.43,58.68,-14.38,58.75,-15.56,60.92}'),
  (546, 'Black Wick Hush', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 21.83, 57.44, 3, '{478,483,516,572,598}', '{}', '{24.38,61.32,23.85,61.53,19.72,58.28,20,56.19,23.16,54.68,23.64,54.86}'),
  (547, 'Under-Choir Gulf', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -19.05, 58.47, 3, '{499,526,545,609,631}', '{}', '{-17.29,57.71,-18.09,60.58,-19.85,61.7,-21.38,57.56,-21.04,57.05,-17.88,56.84,-17.51,57.11}'),
  (548, 'Blind Fish Murk', 'It is noon. The stars are out.', 70, -8.7, 60.99, 3, '{578,585,633}', '{}', '{-10.42,60.67,-8.7,59.69,-6.73,60.6,-6.65,60.73,-8.17,62.91,-10.1,62.07}'),
  (549, 'Cold Lamp Dark', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 5.38, 61.43, 3, '{544,551,625}', '{}', '{4.35,60.23,6.54,60.24,6.8,60.45,7.13,63.87,7.07,63.99,3.52,62.2,3.54,60.89}'),
  (550, 'Salt Prayer Rolls', 'No land in any direction. The waves are long, and each one takes its time.', 46, 56.29, -25.27, 2, '{458,490,502,605,617}', '{}', '{60.07,-27.32,60.43,-26.5,56.85,-22.32,53.53,-23.54,53.13,-24.58,54.76,-27.75}'),
  (551, 'Ink Hush', 'It is noon. The stars are out.', 70, 8.38, 61.14, 3, '{549,630}', '{}', '{7.13,63.87,6.8,60.45,8.71,59.71,10.68,61.1,10.63,61.42}'),
  (552, 'Lost Letter Swell', 'Blue on blue, and a ship that suddenly feels small.', 67, 31.97, -52.81, 2, '{473,480,509,581,602}', '{}', '{32.91,-57.2,34.48,-56.27,35.57,-55.58,34.52,-51.09,32.16,-49.8,29.03,-51.61,28.69,-52.83}'),
  (553, 'Upside-Down Verge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 58.4, 20.24, 4, '{514,564,567}', '{}', '{59.45,18.53,59.42,20.91,57.92,21.74,57.33,21.66,57.44,18.91,58.83,18.25}'),
  (554, 'Turning Tide Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -31.68, 53.23, 2, '{558,613,632}', '{}', '{-33.34,51.94,-30.39,52.34,-30.25,52.47,-30.01,53.51,-30.76,54.76,-33.39,54.79,-33.5,52.1}'),
  (555, 'Dolphin Run', 'No land in any direction. The waves are long, and each one takes its time.', 66, -60.89, -11.4, 2, '{463,482,557,590}', '{}', '{-58.69,-8.36,-65.31,-9.42,-65.19,-10.32,-64.73,-12.88,-64.45,-14.16,-58.97,-14.26,-57.6,-12.26}'),
  (556, 'Deep Breath Expanse', 'The outer ocean. Even the gulls have turned back.', 51, -50.41, 36.14, 2, '{501,522,584,623}', '{}', '{-49.94,34.17,-48.75,36.41,-49.13,37.88,-53.42,37.37,-50.68,33.85}'),
  (557, 'Dolphin Rolls', 'Blue on blue, and a ship that suddenly feels small.', 67, -61.73, -6.16, 2, '{463,468,491,555,596}', '{}', '{-60.69,-3.07,-65.81,-4.92,-65.8,-5.18,-65.54,-7.76,-65.31,-9.42,-58.69,-8.36,-58.45,-7.94,-59.17,-4.1}'),
  (558, 'Turning Tide Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -28.98, 54.87, 2, '{528,554,604,632}', '{}', '{-29.4,57.27,-30.76,54.76,-30.01,53.51,-27.6,53.88,-27.38,55.92}'),
  (559, 'Long Drop Plunge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 34.65, 51.5, 4, '{525,565,573}', '{}', '{35.87,52.24,33.62,52.6,32.63,51.57,32.73,51.23,35.38,50.16,36.23,51.74}'),
  (560, 'Sleeping Eel Hush', 'It is noon. The stars are out.', 70, -13.85, 60.54, 3, '{545,578,631}', '{}', '{-13.56,58.92,-12.45,60.47,-14.06,63.2,-15.56,60.92,-14.38,58.75}'),
  (561, 'Quiet Friday Deep', 'The outer ocean. Even the gulls have turned back.', 35, -47.45, 40.1, 2, '{522,623,627}', '{}', '{-46.46,38.78,-46.18,41.46,-46.43,41.81,-49.68,41.94,-48.8,38.4,-46.64,38.6}'),
  (562, 'Green Flash Run', 'Blue on blue, and a ship that suddenly feels small.', 57, 11.66, -61.04, 2, '{460,495,505,601,615}', '{}', '{10.45,-57.84,8.73,-60.91,11.25,-65.02,12.88,-64.73,13.98,-64.49,14.37,-59.58,11.23,-57.67}'),
  (563, 'Marlin Fetch', 'Something large breathes out on the left side, looks at you, and goes under.', 67, -53.76, -31.43, 2, '{471,492,518,586,620}', '{}', '{-50.44,-32.62,-51.29,-29.12,-55.13,-28.05,-58.59,-30.37,-57.58,-32.25,-56.27,-34.48,-55.91,-35.06,-51.29,-33.85}'),
  (564, 'Thunder Stair Fall', 'The water runs downhill here, a little. You try not to think about it.', 70, 60.03, 16.61, 4, '{503,514,553,612}', '{}', '{62.28,16.14,59.57,18.52,59.45,18.53,58.83,18.25,58.21,15.66,59.8,13.99}'),
  (565, 'Last Gull Fall', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 36.89, 50.28, 4, '{525,535,559,628}', '{}', '{38.41,50.06,36.87,51.72,36.23,51.74,35.38,50.16,35.52,49.43,37.25,48.89,38.47,49.44}'),
  (566, 'Bosun''s Heave', 'The outer ocean. Even the gulls have turned back.', 55, 52.94, -33.08, 2, '{467,502,520,610,617}', '{}', '{54.48,-37.24,54.88,-36.67,56.27,-34.48,56.7,-33.76,53.6,-30.08,50.69,-30.65,49.93,-32.09,51.59,-36.09}'),
  (567, 'Upside-Down Maw', 'The water runs downhill here, a little. You try not to think about it.', 70, 58.01, 23.31, 4, '{534,553}', '{}', '{57.92,21.74,59.66,23.83,58.15,24.81,57.31,24.49,56.65,22.21,56.75,21.96,57.33,21.66}'),
  (568, 'Red Dawn Deep', 'Something large breathes out on the left side, looks at you, and goes under.', 47, 62.51, -2.45, 2, '{477,493,570,592}', '{}', '{65.78,-5.4,65.8,-5.18,65.95,-2.59,66,-0.04,59.73,0.01,59.59,-4.28,60.95,-5.61}'),
  (569, 'Last Gull Plunge', 'Every map stops before this. Some with a drawing, some with an apology.', 70, 40.22, 47.92, 4, '{527,535,628,634}', '{}', '{41.67,48.05,40.06,49.25,39.01,49.1,39.23,47,40.34,46.63,41.71,47.59}'),
  (570, 'Amber Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 50, 62.55, 2.42, 2, '{477,494,568,614}', '{}', '{66,-0.04,66,0,65.95,2.59,65.85,4.33,61.18,5.27,58.54,1.48,59.73,0.01}'),
  (571, 'Cinnamon Expanse', 'The outer ocean. Even the gulls have turned back.', 51, -59.51, 19.44, 2, '{506,529,621,626}', '{}', '{-59.93,17.42,-57.63,19.53,-57.65,20.17,-58.43,21.22,-62.71,20.32}'),
  (572, 'Black Wick Gulf', 'It is noon. The stars are out.', 70, 25.99, 56.96, 3, '{478,546,603}', '{}', '{27.61,53.4,28.88,59.33,27.63,59.94,25.26,60.98,24.38,61.32,23.64,54.86,27.54,53.38}'),
  (573, 'First Day Plunge', 'The water runs downhill here, a little. You try not to think about it.', 70, 32.48, 53.59, 4, '{508,559,603}', '{}', '{32.63,51.57,33.62,52.6,34.05,56.53,33.83,56.66,29.38,53.07}'),
  (574, 'Sea Cow Swell', 'The horizon goes up and down. After an hour, so does breakfast.', 59, -40.58, -47.77, 2, '{484,497,575,608}', '{}', '{-37.59,-48.76,-38.49,-45.43,-41.06,-44.76,-44.59,-48.65,-42.86,-50.19,-41.11,-51.63}'),
  (575, 'Sea Cow Deep', 'No land in any direction. The waves are long, and each one takes its time.', 59, -44.1, -44.58, 2, '{484,515,574,616}', '{}', '{-47.9,-45.39,-46.67,-46.67,-44.8,-48.47,-44.59,-48.65,-41.06,-44.76,-42.44,-41.67,-45.81,-42.15}'),
  (576, 'Swordfish Fetch', 'The outer ocean. Even the gulls have turned back.', 62, -14.57, -61, 2, '{485,583,611}', '{}', '{-16.93,-58.56,-17.01,-63.76,-15.41,-64.18,-13.13,-64.68,-11.54,-58.63,-11.56,-58.6,-16.72,-58.35}'),
  (577, 'Nine Days Rolls', 'Blue on blue, and a ship that suddenly feels small.', 62, -62.7, 3.57, 2, '{481,491,498,582,596}', '{}', '{-60.68,5.77,-65.71,6.07,-65.8,5.18,-65.95,2.59,-65.97,1.56,-60.99,0.77,-60,1.76,-59.91,4.8}'),
  (578, 'Sleeping Eel Murk', 'It is noon. The stars are out.', 70, -11.83, 61.72, 3, '{548,560,631,633}', '{}', '{-13.01,64.7,-13.88,64.51,-14.06,63.2,-12.45,60.47,-10.78,60.4,-10.42,60.67,-10.1,62.07}'),
  (579, 'Swordfish Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 54, -4.71, -62.69, 2, '{488,513,580,583}', '{}', '{-7.68,-65.55,-5.18,-65.8,-2.59,-65.95,-1.28,-65.97,-1.19,-63.02,-4.65,-59.06,-7.21,-60.62}'),
  (580, 'Cracked Bell Heave', 'No land in any direction. The waves are long, and each one takes its time.', 54, 2.33, -62.9, 2, '{472,505,513,579,615}', '{}', '{2.11,-59.73,-1.19,-63.02,-1.28,-65.97,0,-66,2.59,-65.95,4.59,-65.83,5.19,-61.2,3.96,-59.88}'),
  (581, 'Frozen Beard Swell', 'The outer ocean. Even the gulls have turned back.', 69, 28.56, -56.1, 2, '{480,487,552,594}', '{}', '{25.11,-55.48,27.65,-59.93,29.96,-58.81,32.25,-57.58,32.91,-57.2,28.69,-52.83,25.48,-54.54}'),
  (582, 'Rope''s End Run', 'Blue on blue, and a ship that suddenly feels small.', 51, -62.42, 8.2, 2, '{498,524,577,595}', '{}', '{-60.68,5.77,-59.93,9.08,-61.2,10.41,-65.13,10.65,-65.19,10.32,-65.54,7.76,-65.71,6.07}'),
  (583, 'Swordfish Rolls', 'Something large breathes out on the left side, looks at you, and goes under.', 62, -10.07, -62.18, 2, '{488,576,579}', '{}', '{-7.21,-60.62,-11.54,-58.63,-13.13,-64.68,-12.88,-64.73,-10.32,-65.19,-7.76,-65.54,-7.68,-65.55}'),
  (584, 'Deep Breath Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -52.95, 34.15, 2, '{501,507,556,600,623}', '{}', '{-50.68,33.85,-53.42,37.37,-54.17,37.69,-54.88,36.67,-56.11,34.75,-53.23,32.07,-52.05,32.23,-50.99,33.08}'),
  (585, 'Blind Fish Dark', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -6.2, 62.74, 3, '{548,629,633}', '{}', '{-6.1,60.86,-4.35,62.73,-6.07,65.71,-7.39,65.58,-8.17,62.91,-6.65,60.73}'),
  (586, 'Marlin Expanse', 'The outer ocean. Even the gulls have turned back.', 64, -57.74, -25.51, 2, '{492,532,563}', '{}', '{-55.13,-28.05,-54.82,-23.22,-54.89,-23.14,-62.07,-22.43,-61.92,-22.84,-60.98,-25.26,-59.94,-27.63,-58.81,-29.96,-58.59,-30.37}'),
  (587, 'No Echo Gulf', 'It is noon. The stars are out.', 70, 12.85, 61.87, 3, '{599,630}', '{}', '{14.55,64.36,12.88,64.73,12.77,64.75,10.63,61.42,10.68,61.1,10.74,61.05,13.05,60.37,14.31,60.96}'),
  (588, 'Cold Lamp Murk', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -0.43, 63.2, 3, '{544,625,629}', '{}', '{-0.31,61.2,1.8,63.64,1.31,65.97,0,66,-1.1,65.98,-2.31,62.76}'),
  (589, 'Sunken Crown Deep', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -43.51, 45.94, 2, '{523,543,606,627}', '{}', '{-41.63,46.34,-44.67,48.58,-44.8,48.47,-46.61,46.72,-45.16,44.36,-43.62,43.97,-42.18,44.77,-41.62,45.88}'),
  (590, 'Dolphin Fetch', 'No land in any direction. The waves are long, and each one takes its time.', 65, -61, -17.04, 2, '{482,532,555}', '{}', '{-64.45,-14.16,-64.18,-15.41,-63.52,-17.92,-62.77,-20.4,-62.14,-22.21,-57.87,-17.19,-58.97,-14.26}'),
  (591, 'Old Captain Fetch', 'The outer ocean. Even the gulls have turned back.', 60, -29.04, -56.3, 2, '{496,500,538,593}', '{}', '{-26.81,-54.08,-30.23,-53.41,-34.15,-56.47,-32.25,-57.58,-29.96,-58.81,-27.71,-59.9,-25.85,-56.02}'),
  (592, 'Red Dawn Rolls', 'Blue on blue, and a ship that suddenly feels small.', 45, 62.78, -8.62, 2, '{493,521,568,622}', '{}', '{64.89,-11.96,65.19,-10.32,65.54,-7.76,65.78,-5.4,60.95,-5.61,59.89,-9.44,61.89,-11.79}'),
  (593, 'Old Thunder Expanse', 'Something large breathes out on the left side, looks at you, and goes under.', 62, -24.07, -58.69, 2, '{500,512,591,611}', '{}', '{-22.29,-56.27,-25.85,-56.02,-27.71,-59.9,-27.63,-59.94,-25.26,-60.98,-22.84,-61.92,-22.74,-61.96,-21.09,-58.5}'),
  (594, 'Frozen Beard Heave', 'The horizon goes up and down. After an hour, so does breakfast.', 69, 23.9, -58.77, 2, '{487,530,581,601}', '{}', '{22.05,-56.49,20.69,-61,21.25,-62.47,22.84,-61.92,25.26,-60.98,27.63,-59.94,27.65,-59.93,25.11,-55.48}'),
  (595, 'Rope''s End Swell', 'No land in any direction. The waves are long, and each one takes its time.', 51, -62.14, 12.76, 2, '{524,533,582,626}', '{}', '{-61.2,10.41,-59.99,13.59,-61.02,14.88,-64.26,15.01,-64.73,12.88,-65.13,10.65}'),
  (596, 'Dolphin Deep', 'The outer ocean. Even the gulls have turned back.', 67, -63.47, -1.36, 2, '{491,557,577}', '{}', '{-60.99,0.77,-65.97,1.56,-66,0,-65.95,-2.59,-65.81,-4.92,-60.69,-3.07}'),
  (597, 'Comet Run', 'Blue on blue, and a ship that suddenly feels small.', 51, -58.43, 24.93, 2, '{541,621,624}', '{}', '{-57.85,23.06,-56.85,25.08,-57.27,26.38,-60.21,27,-60.98,25.26,-61.11,24.91,-58.12,22.89}'),
  (598, 'No Echo Murk', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 19.4, 60.53, 3, '{516,546,599}', '{}', '{23.85,61.53,22.84,61.92,20.4,62.77,18.37,63.38,17.09,59.37,19.72,58.28}'),
  (599, 'No Echo Gloaming', 'It is noon. The stars are out.', 70, 15.88, 61.66, 3, '{587,598}', '{}', '{18.37,63.38,17.92,63.52,15.41,64.18,14.55,64.36,14.31,60.96,16.63,59.22,16.71,59.21,17.09,59.37}'),
  (600, 'Lonely Oar Expanse', 'No land in any direction. The waves are long, and each one takes its time.', 51, -55.28, 31.64, 2, '{540,584,624}', '{}', '{-54.14,30.31,-53.23,32.07,-56.11,34.75,-56.27,34.48,-57.58,32.25,-58.2,31.1,-56.05,29.58}'),
  (601, 'Frozen Beard Deep', 'The outer ocean. Even the gulls have turned back.', 69, 16.81, -61.45, 2, '{495,530,562,594}', '{}', '{13.98,-64.49,15.41,-64.18,17.92,-63.52,20.4,-62.77,21.25,-62.47,20.69,-61,16.55,-58.52,14.37,-59.58}'),
  (602, 'Ambergris Swell', 'Blue on blue, and a ship that suddenly feels small.', 62, 37.57, -51.5, 2, '{509,531,552,618}', '{}', '{37.43,-48.59,34.52,-51.09,35.57,-55.58,36.67,-54.88,38.79,-53.4,40.86,-51.83,41.7,-51.14,40.52,-49.54}'),
  (603, 'First Day Fall', 'The water runs downhill here, a little. You try not to think about it.', 70, 30.55, 55.99, 4, '{475,508,572,573}', '{}', '{29.38,53.07,33.83,56.66,32.25,57.58,29.96,58.81,28.88,59.33,27.61,53.4,28.57,53.01}'),
  (604, 'Turning Tide Run', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -27.01, 57.8, 2, '{526,528,558,609,632}', '{}', '{-25.68,60.79,-27.63,59.94,-29.9,58.84,-29.4,57.27,-27.38,55.92,-25.17,56.58,-24.43,57.98}'),
  (605, 'Red Dawn Expanse', 'No land in any direction. The waves are long, and each one takes its time.', 46, 59.84, -22.22, 2, '{490,542,550,622}', '{}', '{60.43,-26.5,60.98,-25.26,61.92,-22.84,62.77,-20.4,63.09,-19.34,62.46,-19.11,57.49,-20.4,56.85,-22.32}'),
  (606, 'Hammerhead Rolls', 'The outer ocean. Even the gulls have turned back.', 35, -41.8, 48.25, 2, '{537,589,619}', '{}', '{-41.89,50.99,-42.86,50.19,-44.67,48.58,-41.63,46.34,-40.01,47.84,-39.84,48.85}'),
  (607, 'Bosun''s Expanse', 'Blue on blue, and a ship that suddenly feels small.', 62, 46.92, -43.31, 2, '{510,519,610,618}', '{}', '{46.63,-46.71,46.67,-46.67,48.47,-44.8,50.19,-42.86,50.34,-42.67,47.55,-40.24,44.95,-41.16,44.2,-44.49}'),
  (608, 'Sea Cow Heave', 'Something large breathes out on the left side, looks at you, and goes under.', 59, -37.23, -51.88, 2, '{497,538,574}', '{}', '{-41.11,-51.63,-40.86,-51.83,-38.79,-53.4,-36.67,-54.88,-34.67,-56.16,-35.15,-49.52,-37.59,-48.76}'),
  (609, 'Under-Choir Dark', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -22.56, 59.77, 3, '{526,547,604,631}', '{}', '{-21.38,57.56,-19.85,61.7,-20.33,62.79,-20.4,62.77,-22.84,61.92,-25.26,60.98,-25.68,60.79,-24.43,57.98}'),
  (610, 'Bosun''s Deep', 'No land in any direction. The waves are long, and each one takes its time.', 62, 50.49, -39.2, 2, '{510,520,566,607}', '{}', '{50.34,-42.67,51.83,-40.86,53.4,-38.79,54.48,-37.24,51.59,-36.09,47.99,-37.76,47.55,-40.24}'),
  (611, 'Old Thunder Run', 'The outer ocean. Even the gulls have turned back.', 62, -19.36, -60.92, 2, '{512,576,593}', '{}', '{-22.74,-61.96,-20.4,-62.77,-17.92,-63.52,-17.01,-63.76,-16.93,-58.56,-21.09,-58.5}'),
  (612, 'Here Be Dragons Maw', 'The water runs downhill here, a little. You try not to think about it.', 70, 62.42, 13.85, 4, '{503,539,564,614}', '{}', '{65.07,10.97,64.73,12.88,64.18,15.41,63.9,16.47,62.28,16.14,59.8,13.99,59.79,13.06,63.56,10.7}'),
  (613, 'Tortoise Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 35, -35.22, 53.38, 2, '{536,554,619,632}', '{}', '{-34.56,56.23,-36.67,54.88,-38.29,53.75,-36.79,51.47,-33.5,52.1,-33.39,54.79}'),
  (614, 'Amber Expanse', 'The horizon goes up and down. After an hour, so does breakfast.', 50, 63.55, 7.36, 2, '{494,539,570,612}', '{}', '{65.85,4.33,65.8,5.18,65.54,7.76,65.19,10.32,65.07,10.97,63.56,10.7,60.51,7.32,61.18,5.27}'),
  (615, 'Cracked Bell Swell', 'No land in any direction. The waves are long, and each one takes its time.', 54, 7.52, -63.57, 2, '{505,562,580}', '{}', '{4.59,-65.83,5.18,-65.8,7.76,-65.54,10.32,-65.19,11.25,-65.02,8.73,-60.91,5.19,-61.2}'),
  (616, 'Marlin Deep', 'The outer ocean. Even the gulls have turned back.', 59, -48.74, -41.6, 2, '{515,518,575,620}', '{}', '{-45.81,-42.15,-47.92,-38.51,-49.24,-38.39,-52.03,-40.6,-51.83,-40.86,-50.19,-42.86,-48.47,-44.8,-47.9,-45.39}'),
  (617, 'Bosun''s Run', 'Blue on blue, and a ship that suddenly feels small.', 46, 56.67, -29.95, 2, '{502,550,566}', '{}', '{56.7,-33.76,57.58,-32.25,58.81,-29.96,59.94,-27.63,60.07,-27.32,54.76,-27.75,53.6,-30.08}'),
  (618, 'Ambergris Run', 'Something large breathes out on the left side, looks at you, and goes under.', 62, 43.27, -47.31, 2, '{519,531,602,607}', '{}', '{41.7,-51.14,42.86,-50.19,44.8,-48.47,46.63,-46.71,44.2,-44.49,41.68,-45,40.52,-49.54}'),
  (619, 'Tortoise Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 35, -39.16, 50.79, 2, '{536,537,606,613}', '{}', '{-38.29,53.75,-38.79,53.4,-40.86,51.83,-41.89,50.99,-39.84,48.85,-37.09,49.72,-36.97,49.88,-36.79,51.47}'),
  (620, 'Marlin Rolls', 'No land in any direction. The waves are long, and each one takes its time.', 59, -52.26, -37.17, 2, '{518,563,616}', '{}', '{-49.24,-38.39,-51.29,-33.85,-55.91,-35.06,-54.88,-36.67,-53.4,-38.79,-52.03,-40.6}'),
  (621, 'Cinnamon Heave', 'The outer ocean. Even the gulls have turned back.', 51, -60.13, 22.42, 2, '{529,571,597}', '{}', '{-58.12,22.89,-61.11,24.91,-61.92,22.84,-62.77,20.4,-62.78,20.35,-62.71,20.32,-58.43,21.22}'),
  (622, 'Red Dawn Heave', 'Blue on blue, and a ship that suddenly feels small.', 45, 62.41, -15.05, 2, '{521,542,592,605}', '{}', '{63.09,-19.34,63.52,-17.92,64.18,-15.41,64.73,-12.88,64.89,-11.96,61.89,-11.79,59.53,-14.9,62.46,-19.11}'),
  (623, 'Quiet Friday Swell', 'Something large breathes out on the left side, looks at you, and goes under.', 40, -50.79, 39.28, 2, '{522,556,561,584,627}', '{}', '{-50.44,42.56,-51.83,40.86,-53.4,38.79,-54.17,37.69,-53.42,37.37,-49.13,37.88,-48.8,38.4,-49.68,41.94}'),
  (624, 'Lonely Oar Fetch', 'The horizon goes up and down. After an hour, so does breakfast.', 51, -57.74, 28.17, 2, '{540,541,597,600}', '{}', '{-58.2,31.1,-58.81,29.96,-59.94,27.63,-60.21,27,-57.27,26.38,-55.86,27.77,-56.05,29.58}'),
  (625, 'Cold Lamp Hush', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, 4.01, 64.14, 3, '{544,549,588,630}', '{}', '{7.21,65.6,5.18,65.8,2.59,65.95,1.31,65.97,1.8,63.64,3.52,62.2,7.07,63.99}'),
  (626, 'Cinnamon Fetch', 'The outer ocean. Even the gulls have turned back.', 51, -61.97, 17.09, 2, '{533,571,595}', '{}', '{-61.02,14.88,-59.9,17.2,-59.93,17.42,-62.71,20.32,-62.78,20.35,-63.52,17.92,-64.18,15.41,-64.26,15.01}'),
  (627, 'Sunken Crown Swell', 'Blue on blue, and a ship that suddenly feels small.', 35, -47.31, 43.6, 2, '{543,561,589,623}', '{}', '{-46.43,41.81,-45.16,44.36,-46.61,46.72,-46.67,46.67,-48.47,44.8,-50.19,42.86,-50.44,42.56,-49.68,41.94}'),
  (628, 'Unfinished Verge', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 39.86, 50.57, 4, '{535,565,569}', '{}', '{40.06,49.25,41.53,51.28,40.86,51.83,40,52.48,38.41,50.06,38.47,49.44,39.01,49.1}'),
  (629, 'Blind Fish Hush', 'It is noon. The stars are out.', 70, -3.43, 64.33, 3, '{585,588}', '{}', '{-1.1,65.98,-2.59,65.95,-5.18,65.8,-6.07,65.71,-4.35,62.73,-3.2,62.47,-2.31,62.76}'),
  (630, 'Ink Dark', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, 10.12, 63.63, 3, '{551,587,625}', '{}', '{12.77,64.75,10.32,65.19,7.76,65.54,7.21,65.6,7.07,63.99,7.13,63.87,10.63,61.42}'),
  (631, 'Sleeping Eel Gulf', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 70, -16.59, 62.35, 3, '{545,547,560,578,609}', '{}', '{-13.88,64.51,-15.41,64.18,-17.92,63.52,-20.33,62.79,-19.85,61.7,-18.09,60.58,-15.56,60.92,-14.06,63.2}'),
  (632, 'Turning Tide Rolls', 'Blue on blue, and a ship that suddenly feels small.', 35, -31.64, 56.31, 2, '{554,558,604,613}', '{}', '{-30.76,54.76,-29.4,57.27,-29.9,58.84,-29.96,58.81,-32.25,57.58,-34.48,56.27,-34.56,56.23,-33.39,54.79}'),
  (633, 'Blind Fish Gloaming', 'The light goes thin here. The lamps burn, but they do not reach the water.', 70, -9.93, 63.83, 3, '{548,578,585}', '{}', '{-7.39,65.58,-7.76,65.54,-10.32,65.19,-12.88,64.73,-13.01,64.7,-10.1,62.07,-8.17,62.91}'),
  (634, 'Falling Star Maw', 'Stones hang in the air above the waves, on chains too long to see the end of.', 70, 43.11, 48.17, 4, '{569}', '{}', '{45.23,48.05,44.8,48.47,43.11,49.97,41.67,48.05,41.71,47.59,42.56,46.94,44.24,47.02}')
;
insert into public.sea_waters (id, x, y, kind, level, near, shore, poly) select id, x, y, kind, level, near, shore, poly from tv_sea
on conflict (id) do update set x = excluded.x, y = excluded.y, kind = excluded.kind, level = excluded.level, near = excluded.near, shore = excluded.shore, poly = excluded.poly;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'sea_' || id, name, about, 1, 60, 200000 + id, false, null, 'water', public.level_tier(level), 'sea', 'safe' from tv_sea
on conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort, region = excluded.region, gather = excluded.gather,
  gather_tier = excluded.gather_tier, water = excluded.water, site = excluded.site;

do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'public.sea_waters'::regclass and tgname = 'content_note_ins') then
    create trigger content_note_ins after insert on public.sea_waters referencing new table as n for each statement execute function public.content_note_ins();
    create trigger content_note_upd after update on public.sea_waters referencing old table as o new table as n for each statement execute function public.content_note_upd();
    create trigger content_note_del after delete on public.sea_waters referencing old table as o for each statement execute function public.content_note_del();
    create trigger content_note_trunc after truncate on public.sea_waters for each statement execute function public.content_note_trunc();
  end if;
end $$;

-- The nine cities with a harbour.
create table if not exists public.sea_ports (city text primary key references public.zones (id) on delete cascade, region text not null references public.regions (id));
insert into public.sea_ports (city, region)
select z.id, z.region from public.zones z
 where z.id in ('kaldhavn', 'bellquay', 'lionhaven', 'cindermouth', 'mosshithe', 'bannerhaven', 'varrow_landing', 'dustwater', 'last_wharf')
on conflict (city) do update set region = excluded.region;
alter table public.sea_ports enable row level security;
drop policy if exists "content is public" on public.sea_ports;
create policy "content is public" on public.sea_ports for select using (true);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What a ship is made of
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.ship_hulls (
  id text primary key, size int not null, name text not null, blurb text not null,
  skill int not null,                -- the Sailing skill it takes to build one
  gold bigint not null, secs int not null,
  hp int not null, pace numeric not null,   -- minutes for a mile
  hold int not null, heroes int not null, sailors int not null,
  plank int not null, ingot int not null, leather int not null, cutgem int not null, herb int not null,
  open boolean not null default false
);
insert into public.ship_hulls (id, size, name, blurb, skill, gold, secs, hp, pace, hold, heroes, sailors, plank, ingot, leather, cutgem, herb, open) values
  ('skiff', 1, 'Skiff', 'One mast, one sail and a bench to argue on. Two heroes can sail it, if they like each other.', 0, 2000, 7200, 60, 2.6, 500, 2, 6, 30, 8, 10, 1, 5, true),
  ('cutter', 2, 'Cutter', 'Quick and narrow, with a real cabin. Smugglers love it, and so do the people who chase smugglers.', 15, 10000, 28800, 110, 2.0, 1500, 4, 16, 90, 24, 30, 1, 10, true),
  ('brig', 3, 'Brig', 'Two masts and a proper captain''s table. Merchants live on it for years and come home with opinions.', 35, 45000, 86400, 180, 2.2, 4000, 4, 40, 260, 80, 90, 2, 20, false),
  ('frigate', 4, 'Frigate', 'Three masts and nothing to spare. When it turns towards you, you start to remember your sins.', 60, 160000, 172800, 280, 1.8, 5000, 4, 80, 600, 200, 200, 3, 40, false),
  ('galleon', 5, 'Galleon', 'A town that floats. A guild builds it, and a guild sails it.', 80, 600000, 345600, 420, 2.8, 20000, 8, 150, 1400, 420, 450, 5, 80, false)
on conflict (id) do update set size = excluded.size, name = excluded.name, blurb = excluded.blurb, skill = excluded.skill, gold = excluded.gold, secs = excluded.secs, hp = excluded.hp,
  pace = excluded.pace, hold = excluded.hold, heroes = excluded.heroes, sailors = excluded.sailors, plank = excluded.plank, ingot = excluded.ingot, leather = excluded.leather,
  cutgem = excluded.cutgem, herb = excluded.herb, open = excluded.open;

create table if not exists public.ship_builds (id text primary key, sort int not null, name text not null, blurb text not null, pace numeric not null, hold numeric not null, hp numeric not null, rough int not null);
insert into public.ship_builds (id, sort, name, blurb, pace, hold, hp, rough) values
  ('even', 1, 'Even', 'A bit of everything, the way the shipwrights'' grandfathers did it.', 1, 1, 1, 0),
  ('slim', 2, 'Slim', '15% faster, but a quarter less room, and it likes rough water less.', 1.15, 0.75, 1, -2),
  ('broad', 3, 'Broad', 'A third more room, 12% slower.', 0.88, 1.35, 1, 0),
  ('deep', 4, 'Deep', 'A fifth more hull, and it takes rougher water. 6% slower.', 0.94, 1, 1.2, 4)
on conflict (id) do update set sort = excluded.sort, name = excluded.name, blurb = excluded.blurb, pace = excluded.pace, hold = excluded.hold, hp = excluded.hp, rough = excluded.rough;

-- What every material does in a ship, whatever its tier. The words of the woods, metals and leathers are those of their temper. The same numbers stand in src/lib/ships.ts;
-- tests/db/ships.test.mjs compares what both make of a ship.
--   pace, with, against, night_pace: faster (always, with the wind, against it, at night) · night: no slower at night · hp, hold: more hull, more room · rough: takes rougher water
--   storm, wear: storms, the sea itself hurt less · mend: hull that comes back in an hour · food, crew, hire, repair: less eaten, fewer sailors needed, cheaper sailors, cheaper repairs
--   sight: sees that many waters further · fish: more fish · calm: one storm a day passes by · fair: one headwind a day turns · drift: never becalmed · wreck: finds more wrecks
--   xp: Sailing grows faster · tow: less cargo lost when towed · save: once a day the last plank holds
create table if not exists public.ship_natures (id text primary key references public.resources (id), part text not null check (part in ('plank', 'ingot', 'leather', 'cutgem', 'herb')),
  word text not null, does text not null default '', fx jsonb not null default '{}'::jsonb);
insert into public.ship_natures (id, part, word, does, fx)
select v.id, split_part(v.id, '_', 1), coalesce((select t.word from public.tempers t where t.id = v.id), v.word), v.does, v.fx::jsonb from (values
  ('plank_1', 'Light', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('plank_2', 'Stout', '8% more hull.', '{"hp": 0.08}'),
  ('plank_3', 'Springy', 'The sea wears it down a third less.', '{"wear": 0.33}'),
  ('plank_4', 'Patient', 'Storms hurt it a quarter less.', '{"storm": 0.25}'),
  ('plank_5', 'Stubborn', 'Takes rougher water than its planks should.', '{"rough": 3}'),
  ('plank_6', 'Warm', 'No slower at night.', '{"night": 1}'),
  ('plank_7', 'Wild', '8% faster against the wind.', '{"against": 0.08}'),
  ('plank_8', 'Pale', 'Storms hurt it 15% less, and it sails 3% faster.', '{"storm": 0.15, "pace": 0.03}'),
  ('plank_9', 'Deep', '10% more room.', '{"hold": 0.1}'),
  ('plank_10', 'Kind', 'The hull mends itself, 2% in an hour.', '{"mend": 0.02}'),
  ('plank_11', 'Cold', 'Takes rougher water, and no slower at night.', '{"rough": 2, "night": 1}'),
  ('plank_12', 'Tidal', '8% faster with the wind.', '{"with": 0.08}'),
  ('plank_13', 'Bright', '6% more hull, and it sails 3% faster.', '{"hp": 0.06, "pace": 0.03}'),
  ('plank_14', 'Royal', '6% more room, and it sails 4% faster.', '{"hold": 0.06, "pace": 0.04}'),
  ('plank_15', 'Old', 'Takes much rougher water, and storms hurt it 10% less.', '{"rough": 5, "storm": 0.1}'),
  ('plank_16', 'Bone', '15% more hull.', '{"hp": 0.15}'),
  ('plank_17', 'Lit', 'You see one water further.', '{"sight": 1}'),
  ('plank_18', 'Last', '8% more hull, 8% more room, and it sails 4% faster.', '{"hp": 0.08, "hold": 0.08, "pace": 0.04}'),
  ('ingot_1', 'Lively', 'Nothing grows on a copper keel: sails 4% faster.', '{"pace": 0.04}'),
  ('ingot_2', 'Honest', '5% more hull.', '{"hp": 0.05}'),
  ('ingot_3', 'Pure', 'The water in the casks stays fresh: the crew eats 10% less.', '{"food": 0.1}'),
  ('ingot_4', 'Heavy', 'Good ballast: takes rougher water.', '{"rough": 3}'),
  ('ingot_5', 'True', 'A true rudder: 6% faster against the wind.', '{"against": 0.06}'),
  ('ingot_6', 'Angry', 'Storms hurt it a fifth less.', '{"storm": 0.2}'),
  ('ingot_7', 'Barbed', 'The cargo is lashed down: half as much is lost when the ship is towed.', '{"tow": 0.5}'),
  ('ingot_8', 'Hungry', 'Finds half as many wrecks again.', '{"wreck": 0.5}'),
  ('ingot_9', 'Swift', 'Needs a quarter fewer sailors.', '{"crew": 0.25}'),
  ('ingot_10', 'Living', 'The hull mends itself, 1.5% in an hour.', '{"mend": 0.015}'),
  ('ingot_11', 'Cold', 'Storms hurt it a tenth less, and it takes rougher water.', '{"storm": 0.1, "rough": 2}'),
  ('ingot_12', 'Tidal', 'No slower at night, and 3% faster against the wind.', '{"night": 1, "against": 0.03}'),
  ('ingot_13', 'Bright', '6% faster with the wind.', '{"with": 0.06}'),
  ('ingot_14', 'Royal', 'A proud crew: Sailing grows 15% faster.', '{"xp": 0.15}'),
  ('ingot_15', 'Old', '8% more hull, and it takes rougher water.', '{"hp": 0.08, "rough": 2}'),
  ('ingot_16', 'Bone', 'The hull mends itself, 2% in an hour, and there is 5% more of it.', '{"mend": 0.02, "hp": 0.05}'),
  ('ingot_17', 'Lit', 'No slower at night, and it sails 5% faster.', '{"night": 1, "pace": 0.05}'),
  ('ingot_18', 'Last', '10% more hull, and the sea wears it down a third less.', '{"hp": 0.1, "wear": 0.33}'),
  ('leather_1', 'Patched', 'Repairs cost a third less.', '{"repair": 0.33}'),
  ('leather_2', 'Nimble', '6% faster against the wind.', '{"against": 0.06}'),
  ('leather_3', 'Weathered', 'Storms hurt the ship a quarter less.', '{"storm": 0.25}'),
  ('leather_4', 'Padded', 'The sea wears the ship down a fifth less.', '{"wear": 0.2}'),
  ('leather_5', 'Scaly', 'Takes rougher water.', '{"rough": 2}'),
  ('leather_6', 'Hot', 'Never freezes: no slower at night.', '{"night": 1}'),
  ('leather_7', 'Bristly', 'Holds its shape: needs 15% fewer sailors.', '{"crew": 0.15}'),
  ('leather_8', 'Sated', 'The crew eats a fifth less.', '{"food": 0.2}'),
  ('leather_9', 'Towering', '8% faster with the wind.', '{"with": 0.08}'),
  ('leather_10', 'Faithful', 'Needs a quarter fewer sailors.', '{"crew": 0.25}'),
  ('leather_11', 'Cold', 'Storms hurt the ship a fifth less, and the crew eats 5% less.', '{"storm": 0.2, "food": 0.05}'),
  ('leather_12', 'Tidal', 'No slower at night, and it sails 3% faster.', '{"night": 1, "pace": 0.03}'),
  ('leather_13', 'Bright', '10% faster with the wind.', '{"with": 0.1}'),
  ('leather_14', 'Royal', 'Takes much rougher water.', '{"rough": 4}'),
  ('leather_15', 'Old', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('leather_16', 'Bone', 'Storms hurt the ship a quarter less, and it takes rougher water.', '{"storm": 0.25, "rough": 2}'),
  ('leather_17', 'Lit', '8% faster with the wind, and no slower at night.', '{"with": 0.08, "night": 1}'),
  ('leather_18', 'Last', 'Sails 8% faster.', '{"pace": 0.08}'),
  ('cutgem_1', 'Heron', 'You see one water further.', '{"sight": 1}'),
  ('cutgem_2', 'Otter', 'Fish gather around you: a third more of them.', '{"fish": 0.33}'),
  ('cutgem_3', 'Mermaid', 'Sings one storm a day to sleep.', '{"calm": 1}'),
  ('cutgem_4', 'Lion', 'Sailors come cheaper: a third off.', '{"hire": 0.33}'),
  ('cutgem_5', 'Gull', 'Turns the wind once a day, when it blows in your face.', '{"fair": 1}'),
  ('cutgem_6', 'Cat', 'No slower at night.', '{"night": 1}'),
  ('cutgem_7', 'Wolf', 'Sailing grows a fifth faster.', '{"xp": 0.2}'),
  ('cutgem_8', 'Octopus', 'Finds twice as many wrecks.', '{"wreck": 1}'),
  ('cutgem_9', 'Thunderbird', 'Storms hurt the ship a third less.', '{"storm": 0.33}'),
  ('cutgem_10', 'Phoenix', 'Once a day the last plank holds.', '{"save": 1}'),
  ('cutgem_11', 'Seal', 'Takes rougher water.', '{"rough": 3}'),
  ('cutgem_12', 'Owl', 'You see one water further, and the ship is no slower at night.', '{"sight": 1, "night": 1}'),
  ('cutgem_13', 'Sun', 'Never becalmed, and 4% faster with the wind.', '{"drift": 1, "with": 0.04}'),
  ('cutgem_14', 'Stag', 'Sailors come at half price, and Sailing grows a tenth faster.', '{"hire": 0.5, "xp": 0.1}'),
  ('cutgem_15', 'Dragon', 'Sails 6% faster.', '{"pace": 0.06}'),
  ('cutgem_16', 'Leviathan', 'Storms hurt the ship a quarter less, and it takes rougher water.', '{"storm": 0.25, "rough": 3}'),
  ('cutgem_17', 'Moth', 'You see one water further, and the ship sails 3% faster.', '{"sight": 1, "pace": 0.03}'),
  ('cutgem_18', 'Titan', 'Once a day the last plank holds, and there is 8% more hull.', '{"save": 1, "hp": 0.08}'),
  ('herb_1', 'Cream', '', '{}'), ('herb_2', 'Blood red', '', '{}'), ('herb_3', 'White', '', '{}'), ('herb_4', 'Ash grey', '', '{}'), ('herb_5', 'Ice blue', '', '{}'),
  ('herb_6', 'Storm blue', '', '{}'), ('herb_7', 'Rose', '', '{}'), ('herb_8', 'Violet', '', '{}'), ('herb_9', 'Sky blue', '', '{}'), ('herb_10', 'Deep green', '', '{}'),
  ('herb_11', 'Frost silver', '', '{}'), ('herb_12', 'Moon silver', '', '{}'), ('herb_13', 'Sun gold', '', '{}'), ('herb_14', 'King''s purple', '', '{}'), ('herb_15', 'Black', '', '{}'),
  ('herb_16', 'Bone white', '', '{}'), ('herb_17', 'Midnight blue', '', '{}'), ('herb_18', 'Last red', '', '{}')) v(id, word, does, fx)
 where exists (select 1 from public.resources r where r.id = v.id)
on conflict (id) do update set part = excluded.part, word = excluded.word, does = excluded.does, fx = excluded.fx;

insert into public.combat_tune (key, val) values
  ('ship_licence', 25000),      -- gold for the licence, once, good in every port
  ('ship_max', 3),              -- ships a hero can own
  ('ship_sailor', 40),          -- gold to hire one sailor
  ('ship_ration', 2),           -- gold for one ration
  ('ship_food', 0.5),           -- rations a sailor eats in an hour under way
  ('ship_with', 0.8),           -- time with the wind
  ('ship_against', 1.25),       -- time against it
  ('ship_night', 1.15),         -- time at night
  ('ship_hungry', 1.5),         -- time with nothing left to eat
  ('ship_calm', 1.3),           -- time into a water without wind
  ('ship_repair', 0.15),        -- a whole new hull, as a part of the shipwrights' gold and the planks
  ('ship_refit', 0.1),          -- gold for changing one part, as a part of the shipwrights' gold
  ('ship_tow', 0.25)            -- the part of the cargo that is lost when the ship is towed
on conflict (key) do nothing;

alter table public.ship_hulls enable row level security;
alter table public.ship_builds enable row level security;
alter table public.ship_natures enable row level security;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What heroes own
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.ship_licences (character_id uuid primary key references public.characters (id) on delete cascade, bought_at timestamptz not null default now(), paid bigint not null);

-- building (materials still missing, or on the slipway until ready_at) · docked (in a port) · anchored (on a water) · sailing (between two waters) · coming (sent for, in `city` at ready_at)
create table if not exists public.ships (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.characters (id) on delete cascade,
  name text not null,
  hull text not null references public.ship_hulls (id),
  build text not null references public.ship_builds (id),
  parts jsonb not null,              -- {"plank": "plank_5", "ingot": …, "leather": …, "cutgem": …, "herb": …}
  state text not null default 'building' check (state in ('building', 'docked', 'anchored', 'sailing', 'coming')),
  city text references public.zones (id),
  water int references public.sea_waters (id),
  need jsonb not null default '{}'::jsonb,   -- materials the shipyard still waits for
  ready_at timestamptz,
  hp numeric not null default 0, hp_at timestamptz not null default now(),
  sailors int not null default 0, rations int not null default 0,
  to_water int references public.sea_waters (id), from_x numeric, from_y numeric, started_at timestamptz, arrives_at timestamptz,
  route int[] not null default '{}', dock_at text references public.zones (id), hungry boolean not null default false,
  used jsonb not null default '{}'::jsonb,   -- when the figurehead last did its trick
  open_to text not null default 'friends' check (open_to in ('none', 'friends', 'all')),
  begun_at timestamptz not null default now()
);
create index if not exists ships_owner on public.ships (owner_id);
create index if not exists ships_city on public.ships (city) where city is not null;
create index if not exists ships_water on public.ships (water) where water is not null;

create table if not exists public.ship_aboard (
  character_id uuid primary key references public.characters (id) on delete cascade,
  ship_id bigint not null references public.ships (id) on delete cascade,
  since timestamptz not null default now()
);
create index if not exists ship_aboard_ship on public.ship_aboard (ship_id);

create table if not exists public.ship_goods (
  ship_id bigint not null references public.ships (id) on delete cascade,
  resource_id text not null references public.resources (id),
  qty int not null check (qty > 0),
  primary key (ship_id, resource_id)
);

-- What a hero has learned at sea.
create table if not exists public.sea_log (
  character_id uuid primary key references public.characters (id) on delete cascade,
  xp int not null default 0, miles numeric not null default 0, storms int not null default 0, wrecks int not null default 0,
  seen int[] not null default '{}'
);
create table if not exists public.sea_wrecks (character_id uuid not null references public.characters (id) on delete cascade, water int not null, block bigint not null, primary key (character_id, water, block));

alter table public.ship_licences enable row level security;
alter table public.ships enable row level security;
alter table public.ship_aboard enable row level security;
alter table public.ship_goods enable row level security;
alter table public.sea_log enable row level security;
alter table public.sea_wrecks enable row level security;
revoke all on public.ship_hulls, public.ship_builds, public.ship_natures, public.ship_licences, public.ships, public.ship_aboard, public.ship_goods, public.sea_log, public.sea_wrecks
  from public, anon, authenticated;

alter table public.characters drop constraint if exists characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action = any (array['hunt', 'fight', 'travel', 'walk', 'gather', 'pvp', 'craft', 'group', 'sail']));
select pg_temp.patch('public.busy_why(public.characters)', $a$when 'group' then$a$, $b$when 'sail' then 'You are at sea. You can do that when the ship drops anchor'
    when 'group' then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Two new places in the nine port cities
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare d text := pg_get_constraintdef((select oid from pg_constraint where conrelid = 'public.city_spots'::regclass and conname = 'city_spots_kind_check'));
begin
  if d !~ '''shipyard''' then
    execute 'alter table public.city_spots drop constraint city_spots_kind_check';
    execute format('alter table public.city_spots add constraint city_spots_kind_check %s', replace(d, 'ARRAY[', 'ARRAY[''shipyard''::text, ''harbour''::text, '));
  end if;
end $$;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select p.city || v.suffix, p.city, v.name, v.kind, v.npc, 'town', v.x, v.y, v.blurb, v.sort
  from public.sea_ports p
  cross join (values
    ('_shipyard', 'Shipyard', 'shipyard', 'bera', -11, 9,
     'Ribs of unfinished ships against the sky, and hammers from dawn. With a licence and enough planks one of them could be yours.', 52),
    ('_harbour', 'Harbour', 'harbour', 'ivo', -12, -3,
     'Masts, ropes and shouting. Hire sailors, fill the casks, and set sail.', 53)
  ) v(suffix, name, kind, npc, x, y, blurb, sort)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Wind, storms and what the lookout sees (nobody can know them ahead: they are rolled from the server's own key)
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sea_roll(p_stream text, p_i int default 0) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return public.rng_float(public.rng_key('srv|sea'), p_stream, p_i)::numeric;
end $$;

-- Where the wind blows to: 0 east, 1 south-east, 2 south … 7 north-east. Every day has its wind, and it turns a little round it every hour and a half.
create or replace function public.sea_wind(t timestamptz) returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare b bigint := floor(extract(epoch from t) / 5400); d int;
begin
  d := floor(8 * public.sea_roll('day|' || b / 16))::int + (array[-1, 0, 0, 0, 1, 1, 0, -1])[1 + floor(8 * public.sea_roll('wind|' || b))::int];
  return (d + 8) % 8;
end $$;

-- 1 with the wind, -1 against it, 0 across.
create or replace function public.sea_course(p_wind int, dx numeric, dy numeric) returns integer language sql immutable set search_path to 'public' as $$
  select case when c > 0.5 then 1 when c < -0.5 then -1 else 0 end
    from (select (dx * cos(p_wind * pi() / 4) + dy * sin(p_wind * pi() / 4)) / greatest(0.001, sqrt(dx * dx + dy * dy)) as c) q
$$;

-- storm, calm (no wind), shoal (fish), wreck, or nothing. It changes every two hours, each water at its own time. Before a port the sea is quiet.
create or replace function public.sea_block(p_water int, t timestamptz) returns bigint language sql immutable set search_path to 'public' as $$
  select floor((extract(epoch from t) + p_water * 613) / 7200)::bigint
$$;
create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare w public.sea_waters; r numeric; s numeric;
begin
  select * into w from public.sea_waters where id = p_water;
  if w.id is null or exists (select 1 from public.sea_ports p where p.region = any(w.shore)) then return null; end if;
  r := public.sea_roll('sight|' || p_water || '|' || public.sea_block(p_water, t));
  s := (array[0.05, 0.11, 0.15, 0.18])[w.kind];
  return case when r < s then 'storm' when r < s + 0.05 then 'calm' when r < s + 0.13 then 'shoal'
              when r >= 1 - 0.03 * (1 + p_wreck) then 'wreck' end;
end $$;

-- What can be seen from these waters, so many waters far: {"12": {"k": "storm", "until": …}}
create or replace function public.sea_watch(p_from int[], p_far int, p_wreck numeric, cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a int[] := p_from; b int[] := p_from;
begin
  for i in 1 .. least(4, p_far) loop
    b := coalesce((select array_agg(distinct n) from public.sea_waters w, unnest(w.near) n where w.id = any(b) and n <> all(a)), '{}');
    a := a || b;
  end loop;
  return coalesce((select jsonb_object_agg(q.id, jsonb_build_object('k', q.k, 'until', to_timestamp((public.sea_block(q.id, now()) + 1) * 7200 - q.id * 613)))
                     from (select x.id, public.sea_sight(x.id, now(), p_wreck) k from unnest(a) x(id)) q
                    where q.k is not null
                      and not (q.k = 'wreck' and exists (select 1 from public.sea_wrecks s where s.character_id = cid and s.water = q.id and s.block = public.sea_block(q.id, now())))), '{}'::jsonb);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. What a ship can do
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sail_level(cid uuid) returns integer language sql stable security definer set search_path to 'public' as $$
  select public.prof_level_of(coalesce((select l.xp from public.sea_log l where l.character_id = cid), 0))
$$;

create or replace function public.ship_fx(p_parts jsonb) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb)
    from (select e.key k, sum(e.value::numeric) v from jsonb_each_text(p_parts) p join public.ship_natures n on n.id = p.value cross join lateral jsonb_each_text(n.fx) e group by 1) q
$$;

-- Everything the chosen parts add up to. pace: minutes for a mile, across the wind, with a full crew. water: the roughest kind of water it can take.
create or replace function public.ship_spec(p_hull text, p_build text, p_parts jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.ship_hulls; b public.ship_builds; fx jsonb := public.ship_fx(p_parts); wood numeric; sail numeric; rough int;
  f text;
begin
  select * into h from public.ship_hulls where id = p_hull;
  select * into b from public.ship_builds where id = p_build;
  wood := public.tier_pow((select tier from public.resources where id = p_parts ->> 'plank'));
  sail := public.tier_pow((select tier from public.resources where id = p_parts ->> 'leather'));
  rough := floor(10 * h.size + 3 * wood + b.rough + coalesce((fx ->> 'rough')::numeric, 0))::int;
  return jsonb_build_object(
    'hp', round(h.hp * (0.8 + 0.08 * wood) * b.hp * (1 + coalesce((fx ->> 'hp')::numeric, 0)))::int,
    'pace', round(h.pace / (b.pace * (0.95 + 0.015 * sail) * (1 + coalesce((fx ->> 'pace')::numeric, 0))), 3),
    'hold', round(h.hold * b.hold * (1 + coalesce((fx ->> 'hold')::numeric, 0)) / 50)::int * 50,
    'rough', rough, 'water', case when rough >= 68 then 4 when rough >= 52 then 3 when rough >= 36 then 2 else 1 end,
    'heroes', h.heroes, 'sailors', ceil(h.sailors * (1 - public.soft_up(coalesce((fx ->> 'crew')::numeric, 0), 0.6)))::int, 'fx', fx);
end $$;

create or replace function public.ship_hp(s public.ships, sp jsonb, t timestamptz) returns numeric language sql stable set search_path to 'public' as $$
  select least((sp ->> 'hp')::numeric, s.hp + greatest(0, extract(epoch from t - s.hp_at)) / 3600 * (sp ->> 'hp')::numeric * coalesce((sp -> 'fx' ->> 'mend')::numeric, 0))
$$;

-- How long a stretch takes, in seconds. p_wind: 1 with, 0 across, -1 against.
create or replace function public.ship_secs(s public.ships, sp jsonb, p_miles numeric, p_wind int, p_night boolean, p_level int) returns numeric language sql stable security definer set search_path to 'public' as $$
  select greatest(60, 60 * p_miles * (sp ->> 'pace')::numeric
    * case p_wind when 1 then public.ct('ship_with') / (1 + coalesce((sp -> 'fx' ->> 'with')::numeric, 0))
                  when -1 then public.ct('ship_against') / (1 + coalesce((sp -> 'fx' ->> 'against')::numeric, 0)) else 1 end
    * case when p_night and not sp -> 'fx' ? 'night' then public.ct('ship_night') else 1 end
    / (0.5 + 0.5 * least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int)))
    * (1 - 0.002 * p_level))
$$;

-- The hero is done with whatever they were doing alone (fishing at anchor), so that the ship can leave.
create or replace function public.gather_stop_for(cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare run jsonb;
begin
  if not exists (select 1 from public.characters where id = cid and action = 'gather') then return; end if;
  if public.gather_finish(cid) then
    select gather_run into run from public.characters where id = cid;
    run := coalesce(run, '{}'::jsonb) || jsonb_build_object('ended', now(), 'why', 'stop');
    update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null, gather_left = null, gather_auto = false, gather_run = run where id = cid;
    if coalesce((run ->> 'tries')::int, 0) > 0 then
      perform public.write_log(cid, case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end, public.gather_summary(run, 'stop'));
    end if;
    perform public.gather_fights_note(cid);
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The voyage
-- ---------------------------------------------------------------------------------------------------------------
-- The ship sets out for the next water of its route at a moment (which may lie in the past: the voyage goes on while everybody is away).
create or replace function public.ship_leg(sid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; x0 numeric; y0 numeric; wind int; miles numeric; secs numeric; eat int; dry boolean := false; u jsonb;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.route[1];
  sp := public.ship_spec(s.hull, s.build, s.parts);
  if s.water is null then select r.x, r.y into x0, y0 from public.sea_ports p join public.regions r on r.id = p.region where p.city = s.city;
  else select x, y into x0, y0 from public.sea_waters where id = s.water; end if;
  miles := sqrt(power(w.x - x0, 2) + power(w.y - y0, 2));
  wind := public.sea_course(public.sea_wind(t), w.x - x0, w.y - y0);
  u := s.used;
  if wind = -1 and sp -> 'fx' ? 'fair' and coalesce((u ->> 'fair')::timestamptz, '-infinity') < t - interval '1 day' then
    wind := 1; u := u || jsonb_build_object('fair', t);
  end if;
  secs := public.ship_secs(s, sp, miles, wind, public.clime_on() and public.world_night(t), public.sail_level(s.owner_id));
  if not sp -> 'fx' ? 'drift' and public.sea_sight(w.id, t) = 'calm' then secs := secs * public.ct('ship_calm'); end if;
  eat := ceil(s.sailors * secs / 3600 * public.ct('ship_food') * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'food')::numeric, 0), 0.6)))::int;
  if eat > s.rations then dry := true; secs := secs * public.ct('ship_hungry'); eat := s.rations; end if;
  update public.ships set state = 'sailing', to_water = w.id, from_x = x0, from_y = y0, started_at = t, arrives_at = t + make_interval(secs => secs), route = s.route[2:],
         rations = s.rations - eat, hungry = dry, used = u where id = sid;
  update public.characters c set action = 'sail', action_zone = 'sea_' || w.id, action_started_at = t, action_ends_at = t + make_interval(secs => secs)
    from public.ship_aboard a where a.ship_id = sid and c.id = a.character_id;
end $$;

-- Everybody aboard steps ashore in a port.
create or replace function public.ship_in_port(sid bigint, p_city text, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare cid uuid; nm text := (select name from public.zones where id = p_city); ship text;
begin
  update public.ships set state = 'docked', city = p_city, water = null, to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, route = '{}', dock_at = null, hungry = false
   where id = sid returning name into ship;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    update public.characters set location = p_city, action = null, action_zone = null, action_started_at = null, action_ends_at = null,
           discovered = case when p_city = any(discovered) then discovered else discovered || p_city end where id = cid;
    -- A hero who comes into a city stands at its gate; from a ship it is the harbour.
    update public.characters set city_spot = (select id from public.city_spots where city = p_city and kind = 'harbour' limit 1) where id = cid;
    perform public.write_log(cid, 'info', format('%s drops anchor in the harbour of %s.', ship, nm));
  end loop;
  delete from public.ship_aboard where ship_id = sid;
end $$;

-- A hero who comes ashore any other way (a defeat, a hand from above) is not on the ship any more.
create or replace function public.ship_left() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  delete from public.ship_aboard where character_id = new.id;
  return null;
end $$;
drop trigger if exists ship_left on public.characters;
create trigger ship_left after update of location on public.characters for each row
  when (old.location is distinct from new.location and new.location not like 'sea\_%') execute function public.ship_left();

-- The ship reaches the water it was heading for.
create or replace function public.ship_arrive(sid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; t timestamptz; mx numeric; now_hp numeric; hurt numeric; sight text; u jsonb; miles numeric; cid uuid; gain int; before int; after int;
  first boolean; wn text; ends boolean; need int; port text; x numeric;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.to_water;
  sp := public.ship_spec(s.hull, s.build, s.parts); mx := (sp ->> 'hp')::numeric; t := s.arrives_at; u := s.used;
  miles := sqrt(power(w.x - s.from_x, 2) + power(w.y - s.from_y, 2));
  now_hp := public.ship_hp(s, sp, t);
  hurt := mx * 0.004 * w.kind * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'wear')::numeric, 0), 0.7));
  sight := public.sea_sight(w.id, t);
  if sight = 'storm' and sp -> 'fx' ? 'calm' and coalesce((u ->> 'calm')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('calm', t); sight := 'sung';
  end if;
  if sight = 'storm' then
    -- A ship that is only just good enough for the water suffers more in it.
    need := (array[13, 36, 52, 68])[w.kind];
    hurt := hurt + mx * (0.05 + 0.03 * w.kind) * (0.7 + 0.6 * public.rnd()) * greatest(0.5, least(1.2, 1.2 - 0.03 * ((sp ->> 'rough')::int - need)))
                      * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'storm')::numeric, 0), 0.7));
  end if;
  now_hp := now_hp - hurt;
  if now_hp <= 0 and sp -> 'fx' ? 'save' and coalesce((u ->> 'save')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('save', t); now_hp := mx * 0.1;
  end if;
  select name into wn from public.zones where id = 'sea_' || w.id;
  ends := cardinality(s.route) = 0 or now_hp < mx * 0.25;
  update public.ships set water = w.id, city = null, state = 'anchored', to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, hp = greatest(0, now_hp), hp_at = t, used = u,
         route = case when ends then '{}' else s.route end where id = sid;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    x := 1 + coalesce((sp -> 'fx' ->> 'xp')::numeric, 0);
    gain := round(10 * miles * (0.75 + 0.25 * w.kind) * x * case when sight = 'storm' then 1.5 else 1 end)::int;
    select l.xp, w.id <> all(l.seen) into before, first from public.sea_log l where l.character_id = cid;
    first := coalesce(first, true); before := coalesce(before, 0);
    if first then gain := gain + 10 * w.kind; end if;
    insert into public.sea_log (character_id, xp, miles, storms, seen) values (cid, gain, miles, (sight is not distinct from 'storm')::int, array[w.id])
    on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + gain), miles = sea_log.miles + excluded.miles, storms = sea_log.storms + excluded.storms,
      seen = case when first then sea_log.seen || w.id else sea_log.seen end
    returning xp into after;
    if public.prof_level_of(after) > public.prof_level_of(before) then perform public.write_log(cid, 'info', format('Sailing rises to %s.', public.prof_level_of(after))); end if;
    if sight = 'storm' then perform public.write_log(cid, 'loss', format('A storm over %s. %s loses %s hull.', wn, s.name, round(hurt)));
    elsif sight = 'sung' then perform public.write_log(cid, 'info', format('A storm waits over %s, and the mermaid of %s sings it to sleep.', wn, s.name)); end if;
    update public.characters set location = 'sea_' || w.id, city_spot = null, action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid;
  end loop;

  if now_hp <= 0 then
    -- Towed to the nearest port. A ship is never lost, but the water takes its share of the cargo.
    select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - w.x, 2) + power(r.y - w.y, 2) limit 1;
    x := public.ct('ship_tow') * (1 - least(0.9, coalesce((sp -> 'fx' ->> 'tow')::numeric, 0)));
    update public.ship_goods set qty = greatest(1, qty - ceil(qty * x)::int) where ship_id = sid;
    update public.ships set hp = mx * 0.1, rations = 0 where id = sid;
    for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
      perform public.write_log(cid, 'loss', format('%s takes on water faster than you can bail. Fishermen tow it to %s, and part of the cargo stays with the sea.', s.name, (select name from public.zones where id = port)));
    end loop;
    perform public.ship_in_port(sid, port, t);
  elsif not ends then
    perform public.ship_leg(sid, t);
  else
    if s.dock_at is not null and cardinality(s.route) = 0 then
      perform public.ship_in_port(sid, s.dock_at, t);
    else
      update public.ships set dock_at = null, hungry = false where id = sid;
      for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
        perform public.write_log(cid, 'info', case when cardinality(s.route) > 0 then format('The hull groans. %s stops at %s before it gets worse.', s.name, wn) else format('%s drops anchor at %s.', s.name, wn) end);
      end loop;
    end if;
  end if;
end $$;

-- Brings a ship up to now, and locks it. The ship is always locked before the heroes on it.
create or replace function public.ship_settle(sid bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships;
begin
  select * into s from public.ships where id = sid for update;
  if s.id is null then return s; end if;
  if s.state in ('building', 'coming') and s.ready_at <= now() then
    update public.ships set state = 'docked', ready_at = null, hp = case when s.state = 'building' then (public.ship_spec(s.hull, s.build, s.parts) ->> 'hp')::numeric else s.hp end,
           hp_at = case when s.state = 'building' then s.ready_at else s.hp_at end where id = sid;
    perform public.write_log(s.owner_id, 'info', case when s.state = 'building'
      then format('%s slides down the slipway in %s. She floats, and she is yours.', s.name, (select name from public.zones where id = s.city))
      else format('%s has come to %s.', s.name, (select name from public.zones where id = s.city)) end);
  end if;
  if s.state = 'sailing' and s.arrives_at <= now() then
    perform 1 from public.characters c join public.ship_aboard a on a.character_id = c.id where a.ship_id = sid order by c.id for update of c;
    for i in 1 .. 60 loop
      perform public.ship_arrive(sid);
      exit when not exists (select 1 from public.ships where id = sid and state = 'sailing' and arrives_at <= now());
    end loop;
  end if;
  select * into s from public.ships where id = sid;
  return s;
end $$;

-- Called by sync(): the ship this hero is on, and the ones that are being built or sent for.
create or replace function public.ship_settle_hero(cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare sid bigint;
begin
  for sid in select s.id from public.ships s where (s.owner_id = cid or s.id = (select a.ship_id from public.ship_aboard a where a.character_id = cid))
               and ((s.state in ('building', 'coming') and s.ready_at <= now()) or (s.state = 'sailing' and s.arrives_at <= now())) order by 1 loop
    perform public.ship_settle(sid);
  end loop;
  -- Nobody sails without a ship.
  update public.characters c set action = null, action_zone = null, action_started_at = null, action_ends_at = null
   where c.id = cid and c.action = 'sail' and not exists (select 1 from public.ship_aboard a join public.ships s on s.id = a.ship_id and s.state = 'sailing' where a.character_id = cid);
end $$;
select pg_temp.patch('public.sync()', $a$return public.sync_v0149();$a$, $b$if cid is not null then perform public.ship_settle_hero(cid); end if;   /* v0372 ships */
      return public.sync_v0149();$b$);

-- Fish: a shoal doubles the lucky catches, an otter at the bow brings more.
create or replace function public.sea_fish(cid uuid, p_zone text) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
declare s public.ships;
begin
  if p_zone not like 'sea\_%' then return 0; end if;
  select x.* into s from public.ship_aboard a join public.ships x on x.id = a.ship_id where a.character_id = cid;
  return coalesce((public.ship_fx(s.parts) ->> 'fish')::numeric, 0) + case when public.sea_sight(substr(p_zone, 5)::int, public.play_now()) = 'shoal' then 1 else 0 end;
end $$;
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$  x_fin := public.tool_work_n(cid, pr, 'finesse');$a$, $b$  if z.region is null then x_extra := x_extra + public.sea_fish(cid, z.id); end if;   /* v0372 ships */
  x_fin := public.tool_work_n(cid, pr, 'finesse');$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Checks that many calls share (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- The hero, brought up to now with their ship, free, and locked.
create or replace function public.sea_hero() returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  perform 1 from public.ships where id = (select a.ship_id from public.ship_aboard a where a.character_id = c.id) for update;   -- the ship before the hero, always
  perform public.ship_settle_hero(c.id);
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id for update;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first' using detail = public.err_ev('e_stop_auto_combat_first', '[]'::jsonb); end if;
  if c.action is not null and c.action <> 'sail' then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  return c;
end $$;

-- The hero, standing at the shipyard or in the harbour of a port.
create or replace function public.port_hero(p_kind text) returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); w text;
begin
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if not exists (select 1 from public.city_spots where id = c.city_spot and city = c.location and kind = p_kind) then
    select name into w from public.city_spots where city = c.location and kind = p_kind limit 1;
    if w is null then raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb); end if;
    raise exception 'Walk to % first', w using detail = public.err_ev('e_walk_first', jsonb_build_array(w));
  end if;
  return c;
end $$;

create or replace function public.ship_of(cid uuid, p_ship bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships;
begin
  if not exists (select 1 from public.ships where id = p_ship and owner_id = cid) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  s := public.ship_settle(p_ship);
  return s;
end $$;

-- A ship of this hero that lies in this port.
create or replace function public.ship_docked(c public.characters, p_ship bigint) returns public.ships language plpgsql security definer set search_path to 'public' as $$
declare s public.ships := public.ship_of(c.id, p_ship);
begin
  if s.state <> 'docked' or s.city is distinct from c.location then
    raise exception '% does not lie in this harbour', s.name using detail = public.err_ev('e_ship_not_here', jsonb_build_array(s.name));
  end if;
  return s;
end $$;

create or replace function public.ship_name_ok(p_name text) returns text language plpgsql security definer set search_path to 'public' as $$
declare n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if n !~ '^[[:alpha:]][[:alpha:]0-9'' -]{2,23}$' then
    raise exception 'A ship''s name has 3 to 24 letters' using detail = public.err_ev('e_ship_name', '[]'::jsonb);
  end if;
  return public.chat_clean(n);
end $$;

-- Who may help to build it, load it, and come aboard.
create or replace function public.ship_friend(s public.ships, cid uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.owner_id = cid
      or (not public.blocked_between(s.owner_id, cid)
          and (s.open_to = 'all'
               or (s.open_to = 'friends' and (exists (select 1 from public.friends f where f.owner = s.owner_id and f.friend = cid)
                    or coalesce(public.party_of(cid) = public.party_of(s.owner_id), false)
                    or coalesce(public.guild_of(cid) = public.guild_of(s.owner_id), false)))))
$$;

-- Where a hero stands on the land by the water: the first place of the land, where boats can be pulled up.
create or replace function public.sea_landing(p_zone text) returns text language sql stable security definer set search_path to 'public' as $$
  select r.id from public.regions r where r.entry = p_zone
$$;
-- A ship this hero can reach from where they stand: in the harbour of their city, off the landing place they stand on, or the one they are on.
create or replace function public.ship_in_reach(s public.ships, c public.characters) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.ship_aboard a where a.character_id = c.id and a.ship_id = s.id)
      or (s.state = 'docked' and s.city = c.location and exists (select 1 from public.city_spots p where p.id = c.city_spot and p.city = c.location and p.kind = 'harbour'))
      or (s.state = 'anchored' and exists (select 1 from public.sea_waters w where w.id = s.water and public.sea_landing(c.location) = any(w.shore)))
$$;

create or replace function public.ship_pay(c public.characters, p_gold bigint) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if c.gold < p_gold then raise exception 'You need % gold for this. You have %', p_gold, c.gold using detail = public.err_ev('e_home_gold', jsonb_build_array(p_gold, c.gold)); end if;
  update public.characters set gold = gold - p_gold where id = c.id;
end $$;

-- What of these materials the hero can put on the table: from the Resource Bag, and in a city with a house of theirs from its chest. Takes as much as is there, up to what is asked.
create or replace function public.ship_take(c public.characters, p_res text, p_qty int) returns integer language plpgsql security definer set search_path to 'public' as $$
declare bag int; box int := 0; hid bigint;
begin
  bag := least(p_qty, coalesce((select qty from public.character_resources where character_id = c.id and resource_id = p_res), 0));
  if bag > 0 then perform public.res_take(c.id, p_res, bag); end if;
  if bag < p_qty then
    select id into hid from public.homes where owner_id = c.id and city = c.location;
    box := least(p_qty - bag, coalesce((select qty from public.home_goods where home_id = hid and resource_id = p_res), 0));
    if box > 0 then
      delete from public.home_goods where home_id = hid and resource_id = p_res and qty = box;
      if not found then update public.home_goods set qty = qty - box where home_id = hid and resource_id = p_res; end if;
    end if;
  end if;
  return bag + box;
end $$;
create or replace function public.ship_have(cid uuid, p_city text, p_res text) returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select qty from public.character_resources where character_id = cid and resource_id = p_res), 0)
       + coalesce((select g.qty from public.homes h join public.home_goods g on g.home_id = h.id where h.owner_id = cid and h.city = p_city and g.resource_id = p_res), 0)
$$;
create or replace function public.ship_need(c public.characters, p_mats jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare k text; n int; have int;
begin
  for k, n in select key, value::int from jsonb_each_text(p_mats) loop
    have := public.ship_have(c.id, c.location, k);
    if have < n then
      raise exception 'You need % × % (you have %)', n, (select name from public.resources where id = k), have
        using detail = public.err_ev('e_need_have', jsonb_build_array(n, (select name from public.resources where id = k), have));
    end if;
  end loop;
  for k, n in select key, value::int from jsonb_each_text(p_mats) loop perform public.ship_take(c, k, n); end loop;
end $$;
create or replace function public.ship_room(s public.ships) returns integer language sql stable security definer set search_path to 'public' as $$
  select greatest(0, (public.ship_spec(s.hull, s.build, s.parts) ->> 'hold')::int - s.rations - coalesce((select sum(qty) from public.ship_goods where ship_id = s.id), 0))::int
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 9. The shipyard
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_licence_buy() returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); p bigint := public.ct('ship_licence')::bigint;
begin
  if exists (select 1 from public.ship_licences where character_id = c.id) then raise exception 'You already have the licence' using detail = public.err_ev('e_ship_licensed', '[]'::jsonb); end if;
  perform public.ship_pay(c, p);
  insert into public.ship_licences (character_id, paid) values (c.id, p);
  perform public.write_log(c.id, 'info', format('You pay %s gold for the shipwright''s licence. From now on every shipyard works for you.', p));
end $$;

-- Lays the keel: the gold is paid now, the materials can come bit by bit.
create or replace function public.ship_begin(p_name text, p_hull text, p_build text, p_parts jsonb) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); h public.ship_hulls; parts jsonb := '{}'::jsonb; need jsonb := '{}'::jsonb; k text; r text; sid bigint; n text;
begin
  if not exists (select 1 from public.ship_licences where character_id = c.id) then
    raise exception 'The shipyards work only for people with a licence' using detail = public.err_ev('e_ship_no_licence', '[]'::jsonb);
  end if;
  select * into h from public.ship_hulls where id = p_hull and open;
  if h.id is null or not exists (select 1 from public.ship_builds where id = p_build) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  if public.sail_level(c.id) < h.skill then
    raise exception 'It takes Sailing % to build a %', h.skill, h.name using detail = public.err_ev('e_ship_skill', jsonb_build_array(h.skill, h.name));
  end if;
  if (select count(*) from public.ships where owner_id = c.id) >= public.ct('ship_max') then
    raise exception 'You can own % ships. Break one up first', public.ct('ship_max') using detail = public.err_ev('e_ship_max', jsonb_build_array(public.ct('ship_max')));
  end if;
  foreach k in array array['plank', 'ingot', 'leather', 'cutgem', 'herb'] loop
    r := p_parts ->> k;
    if not exists (select 1 from public.ship_natures where id = r and part = k) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
    parts := parts || jsonb_build_object(k, r);
    need := need || jsonb_build_object(r, case k when 'plank' then h.plank when 'ingot' then h.ingot when 'leather' then h.leather when 'cutgem' then h.cutgem else h.herb end);
  end loop;
  n := public.ship_name_ok(p_name);
  perform public.ship_pay(c, h.gold);
  insert into public.ships (owner_id, name, hull, build, parts, state, city, need) values (c.id, n, h.id, p_build, parts, 'building', c.location, need) returning id into sid;
  perform public.write_log(c.id, 'info', format('The shipwrights of %s lay the keel of %s for %s gold. Now they need the materials.', (select name from public.zones where id = c.location), n, h.gold));
  return sid;
end $$;

-- Brings materials to a ship on the slipway: {"plank_5": 40}. Anybody the captain trusts can bring some. When the last piece is there, the work begins.
create or replace function public.ship_give(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships; k text; q int; got int; moved int := 0; left_n jsonb; h public.ship_hulls;
begin
  s := public.ship_settle(p_ship);
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if s.state <> 'building' or s.ready_at is not null or s.city <> c.location then
    raise exception 'Nothing is missing for %', s.name using detail = public.err_ev('e_ship_complete', jsonb_build_array(s.name));
  end if;
  left_n := s.need;
  for k, q in select n.key, least(n.value::int, case when jsonb_typeof(p_goods -> n.key) = 'number' then greatest(0, (p_goods ->> n.key)::numeric) else 0 end)::int from jsonb_each_text(s.need) n loop
    continue when q <= 0;
    got := public.ship_take(c, k, q);
    moved := moved + got;
    left_n := case when (left_n ->> k)::int <= got then left_n - k else left_n || jsonb_build_object(k, (left_n ->> k)::int - got) end;
  end loop;
  if moved = 0 then raise exception 'You have none of the materials it needs' using detail = public.err_ev('e_ship_nothing', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  update public.ships set need = left_n, ready_at = case when left_n = '{}'::jsonb then now() + make_interval(secs => h.secs) end where id = s.id;
  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s brings %s units of materials for %s.', c.name, moved, s.name)); end if;
  if left_n = '{}'::jsonb then
    perform public.write_log(s.owner_id, 'info', format('Every piece of %s is there. The shipwrights roll up their sleeves.', s.name));
  end if;
  return json_build_object('given', moved, 'done', left_n = '{}'::jsonb);
end $$;

-- What the shipwrights ask for changing one part. A part keeps its old material until then; half of it comes back.
create or replace function public.ship_part_n(h public.ship_hulls, p_part text) returns integer language sql immutable set search_path to 'public' as $$
  select case p_part when 'plank' then h.plank when 'ingot' then h.ingot when 'leather' then h.leather when 'cutgem' then h.cutgem when 'herb' then h.herb end
$$;
create or replace function public.ship_refit(p_ship bigint, p_part text, p_res text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_docked(c, p_ship); h public.ship_hulls; n int; old text; sp0 jsonb; sp1 jsonb; was numeric; back int;
begin
  if not exists (select 1 from public.ship_natures where id = p_res and part = p_part) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  old := s.parts ->> p_part;
  if old = p_res then raise exception 'It is made of that already' using detail = public.err_ev('e_ship_same', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  n := public.ship_part_n(h, p_part);
  perform public.ship_pay(c, ceil(h.gold * public.ct('ship_refit'))::bigint);
  perform public.ship_need(c, jsonb_build_object(p_res, n));
  sp0 := public.ship_spec(s.hull, s.build, s.parts); was := public.ship_hp(s, sp0, now());
  sp1 := public.ship_spec(s.hull, s.build, s.parts || jsonb_build_object(p_part, p_res));
  -- The hull keeps its wounds: the same part of it is whole.
  update public.ships set parts = parts || jsonb_build_object(p_part, p_res), hp = round(was / greatest(1, (sp0 ->> 'hp')::numeric) * (sp1 ->> 'hp')::numeric), hp_at = now(),
         sailors = least(sailors, (sp1 ->> 'sailors')::int) where id = s.id;
  back := n / 2;
  if back > 0 then perform set_config('tv.restore', 'on', true); perform public.res_add(c.id, old, back); perform set_config('tv.restore', '', true); end if;
  perform public.write_log(c.id, 'info', format('%s gets new parts: %s.', s.name, (select name from public.resources where id = p_res)));
end $$;

create or replace function public.ship_repair_cost(s public.ships) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.ship_hulls; sp jsonb := public.ship_spec(s.hull, s.build, s.parts); miss numeric; k numeric;
begin
  select * into h from public.ship_hulls where id = s.hull;
  miss := 1 - public.ship_hp(s, sp, now()) / greatest(1, (sp ->> 'hp')::numeric);
  if miss < 0.005 then return null; end if;
  k := public.ct('ship_repair') * miss * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'repair')::numeric, 0), 0.7));
  return jsonb_build_object('gold', ceil(h.gold * k)::bigint, 'mats', jsonb_build_object(s.parts ->> 'plank', ceil(h.plank * k)::int));
end $$;
create or replace function public.ship_repair(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_docked(c, p_ship); q jsonb := public.ship_repair_cost(s);
begin
  if q is null then raise exception 'The hull is whole' using detail = public.err_ev('e_ship_whole', '[]'::jsonb); end if;
  perform public.ship_pay(c, (q ->> 'gold')::bigint);
  perform public.ship_need(c, q -> 'mats');
  update public.ships set hp = (public.ship_spec(hull, build, parts) ->> 'hp')::numeric, hp_at = now() where id = s.id;
  perform public.write_log(c.id, 'info', format('The shipwrights caulk and plank %s until she is as good as new.', s.name));
end $$;

create or replace function public.ship_rename(p_ship bigint, p_name text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  update public.ships set name = public.ship_name_ok(p_name) where id = s.id;
end $$;
create or replace function public.ship_open(p_ship bigint, p_open text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  if p_open is null or p_open not in ('none', 'friends', 'all') then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  update public.ships set open_to = p_open where id = s.id;
end $$;

-- Breaks a ship up. Half of its materials come back, the gold does not. A ship whose keel was only laid gives back what was brought, and half the gold.
create or replace function public.ship_break(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_of(c.id, p_ship); h public.ship_hulls; k text; r text; n int; early boolean;
begin
  early := s.state = 'building' and s.ready_at is null;
  if s.city is distinct from c.location or not (early or s.state = 'docked') then
    raise exception '% does not lie in this harbour', s.name using detail = public.err_ev('e_ship_not_here', jsonb_build_array(s.name));
  end if;
  if exists (select 1 from public.ship_goods where ship_id = s.id) then raise exception 'Empty the hold first' using detail = public.err_ev('e_ship_not_empty', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  perform set_config('tv.restore', 'on', true);
  for k, r in select key, value from jsonb_each_text(s.parts) loop
    n := public.ship_part_n(h, k);
    n := case when early then n - coalesce((s.need ->> r)::int, 0) else n / 2 end;
    if n > 0 then perform public.res_add(c.id, r, n); end if;
  end loop;
  perform set_config('tv.restore', '', true);
  if early then update public.characters set gold = least(2000000000, gold::bigint + h.gold / 2)::int where id = c.id; end if;
  delete from public.ships where id = s.id;
  perform public.write_log(c.id, 'info', format('%s is broken up. You keep a splinter of her, for luck.', s.name));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 10. The harbour: sailors, rations, cargo, and a ship that lies elsewhere
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_hire(p_ship bigint, p_n int) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_docked(c, p_ship); sp jsonb := public.ship_spec(s.hull, s.build, s.parts); n int;
begin
  n := least(greatest(0, coalesce(p_n, 0)), (sp ->> 'sailors')::int - s.sailors);
  if n <= 0 then raise exception 'The crew is complete' using detail = public.err_ev('e_ship_crewed', '[]'::jsonb); end if;
  perform public.ship_pay(c, ceil(n * public.ship_sailor_price(sp))::bigint);
  update public.ships set sailors = sailors + n where id = s.id;
end $$;
create or replace function public.ship_sailor_price(sp jsonb) returns numeric language sql stable security definer set search_path to 'public' as $$
  select round(public.ct('ship_sailor') * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'hire')::numeric, 0), 0.6)))
$$;
create or replace function public.ship_stock(p_ship bigint, p_n int) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_docked(c, p_ship); n int := least(greatest(0, coalesce(p_n, 0)), public.ship_room(s));
begin
  if n <= 0 then raise exception 'The hold is full' using detail = public.err_ev('e_ship_full', '[]'::jsonb); end if;
  perform public.ship_pay(c, ceil(n * public.ct('ship_ration'))::bigint);
  update public.ships set rations = rations + n where id = s.id;
end $$;

-- Materials into the hold and out of it: {"ore_5": 200}, as far as there is room. In the harbour, aboard, or on the beach where the ship lies.
create or replace function public.ship_load(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship); free int; k text; q int; moved int := 0; asked boolean := false;
begin
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  free := public.ship_room(s);
  for k, q in select r.id, least((e.value #>> '{}')::numeric, cr.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.resources r on r.id = e.key and r.kind <> 'cargo'
                join public.character_resources cr on cr.character_id = c.id and cr.resource_id = r.id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1 order by r.sort, r.id loop
    asked := true; q := least(q, free);
    continue when q <= 0;
    perform public.res_take(c.id, k, q);
    insert into public.ship_goods (ship_id, resource_id, qty) values (s.id, k, q) on conflict (ship_id, resource_id) do update set qty = ship_goods.qty + excluded.qty;
    free := free - q; moved := moved + q;
  end loop;
  if asked and moved = 0 then raise exception 'The hold is full' using detail = public.err_ev('e_ship_full', '[]'::jsonb); end if;
  return json_build_object('moved', moved);
end $$;
create or replace function public.ship_unload(p_ship bigint, p_goods jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); free int; k text; q int; moved int := 0; asked boolean := false;
begin
  if not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  free := public.res_cap(c.id) - public.res_used(c.id);
  perform set_config('tv.restore', 'on', true);   -- what is taken back is not a find
  for k, q in select g.resource_id, least((e.value #>> '{}')::numeric, g.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.ship_goods g on g.ship_id = s.id and g.resource_id = e.key join public.resources r on r.id = g.resource_id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1 order by r.sort, r.id loop
    asked := true; q := least(q, free);
    continue when q <= 0;
    delete from public.ship_goods where ship_id = s.id and resource_id = k and qty = q;
    if not found then update public.ship_goods set qty = qty - q where ship_id = s.id and resource_id = k; end if;
    perform public.res_add(c.id, k, q);
    free := free - q; moved := moved + q;
  end loop;
  perform set_config('tv.restore', '', true);
  if asked and moved = 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  return json_build_object('moved', moved);
end $$;

-- Sends for a ship that lies somewhere else with nobody on it: a pilot brings it here, for gold and time.
create or replace function public.ship_fetch_cost(s public.ships, p_city text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare px numeric; py numeric; r public.regions; sp jsonb := public.ship_spec(s.hull, s.build, s.parts); miles numeric; h public.ship_hulls;
begin
  select * into h from public.ship_hulls where id = s.hull;
  if s.water is not null then select w.x, w.y into px, py from public.sea_waters w where w.id = s.water;
  else select g.x, g.y into px, py from public.sea_ports p join public.regions g on g.id = p.region where p.city = s.city; end if;
  select g.* into r from public.sea_ports p join public.regions g on g.id = p.region where p.city = p_city;
  miles := sqrt(power(r.x - px, 2) + power(r.y - py, 2));
  return jsonb_build_object('gold', ceil(100 * h.size + 10 * h.size * miles)::int, 'secs', greatest(600, ceil(miles * (sp ->> 'pace')::numeric * 90))::int);
end $$;
create or replace function public.ship_fetch(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('harbour'); s public.ships := public.ship_of(c.id, p_ship); q jsonb;
begin
  if s.state not in ('docked', 'anchored') or s.city = c.location then raise exception '% cannot be sent for now', s.name using detail = public.err_ev('e_ship_no_fetch', jsonb_build_array(s.name)); end if;
  if s.state = 'anchored' and exists (select 1 from public.ship_aboard where ship_id = s.id) then
    raise exception 'Somebody is still aboard %', s.name using detail = public.err_ev('e_ship_aboard', jsonb_build_array(s.name));
  end if;
  q := public.ship_fetch_cost(s, c.location);
  perform public.ship_pay(c, (q ->> 'gold')::bigint);
  delete from public.ship_aboard where ship_id = s.id;
  update public.ships set state = 'coming', city = c.location, water = null, ready_at = now() + make_interval(secs => (q ->> 'secs')::int) where id = s.id;
  perform public.write_log(c.id, 'info', format('A pilot sets out to bring %s to %s.', s.name, (select name from public.zones where id = c.location)));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 11. Aboard, at sea, ashore
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.ship_board(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship); sp jsonb;
begin
  if s.id is null or not public.ship_friend(s, c.id) then raise exception 'The captain does not take you aboard' using detail = public.err_ev('e_ship_no_board', '[]'::jsonb); end if;
  if exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id) then return; end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if c.location like 'sea\_%' or s.state not in ('docked', 'anchored') or not public.ship_in_reach(s, c) then raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
  if c.group_auto is not null then raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb); end if;
  if public.trade_loaded(c.id) then raise exception 'Your pack animals do not go on ships. Leave the load first' using detail = public.err_ev('e_ship_cargo', '[]'::jsonb); end if;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  -- One berth is always kept for the captain.
  if (select count(*) from public.ship_aboard where ship_id = s.id and character_id <> s.owner_id) >= (sp ->> 'heroes')::int - (c.id <> s.owner_id)::int then
    raise exception 'There is no berth left on %', s.name using detail = public.err_ev('e_ship_berths', jsonb_build_array(s.name));
  end if;
  insert into public.ship_aboard (character_id, ship_id) values (c.id, s.id) on conflict (character_id) do update set ship_id = excluded.ship_id, since = now();
  if s.state = 'anchored' then
    update public.characters set location = 'sea_' || s.water, city_spot = null, route = '{}', walk_route = '{}', road_from = null where id = c.id;
  end if;
  if c.id <> s.owner_id then perform public.write_log(s.owner_id, 'info', format('%s comes aboard %s.', c.name, s.name)); end if;
end $$;

-- A border that this hero has to pay for when they step on this land from the sea.
create or replace function public.sea_border(cid uuid, p_region text) returns integer language sql stable security definer set search_path to 'public' as $$
  select case when public.border_due(cid, null, p_region) is null then 0 else public.border_fee((select level from public.characters where id = cid)) end
$$;
create or replace function public.sea_writ(c public.characters, p_region text) returns void language plpgsql security definer set search_path to 'public' as $$
declare due text := public.border_due(c.id, null, p_region); fee int; nm text;
begin
  if due is null then return; end if;
  fee := public.border_fee(c.level);
  select name into nm from public.sides where id = due;
  if c.gold < fee then raise exception 'Entering % needs a border writ: % gold', nm, fee using detail = public.err_ev('e_border_writ', jsonb_build_array(nm, fee)); end if;
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.border_writs (character_id, side, until) values (c.id, due, now() + interval '24 hours') on conflict (character_id, side) do update set until = excluded.until;
  perform public.write_log(c.id, 'info', format('You buy a border writ for %s: %s gold, good for 24 hours.', nm, fee));
end $$;

-- Off the ship: in a harbour by simply leaving it, at anchor onto one of the lands the water touches.
create or replace function public.ship_ashore(p_region text default null) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships; w public.sea_waters; r public.regions; z public.zones;
begin
  s := public.ship_settle((select ship_id from public.ship_aboard where character_id = c.id));
  if s.id is null then raise exception 'You are not on a ship' using detail = public.err_ev('e_ship_not_aboard', '[]'::jsonb); end if;
  if s.state = 'docked' then delete from public.ship_aboard where character_id = c.id; return; end if;
  if s.state <> 'anchored' then raise exception '%', public.busy_why(c); end if;
  select * into w from public.sea_waters where id = s.water;
  select * into r from public.regions where id = p_region and open and id = any(w.shore);
  if r.id is null or r.entry is null then raise exception 'There is no landing from here' using detail = public.err_ev('e_sea_no_landing', '[]'::jsonb); end if;
  select * into z from public.zones where id = r.entry;
  perform public.wanted_check_city(c.id, z.id);
  perform public.sea_writ(c, r.id);
  delete from public.ship_aboard where character_id = c.id;
  update public.characters set location = z.id, city_spot = null, discovered = case when z.id = any(discovered) then discovered else discovered || z.id end where id = c.id;
  perform public.write_log(c.id, 'info', case when z.id = any(c.discovered) then format('The boat puts you ashore at %s.', z.name) else format('The boat puts you ashore. You discover %s!', z.name) end);
end $$;

-- Sets sail: water after water, each next to the one before, and into a port at the end if the captain wants.
create or replace function public.ship_sail(p_ship bigint, p_route int[], p_dock text default null) returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); sp jsonb; w public.sea_waters; prev int; i int; h record; port text; who text;
begin
  if s.state = 'sailing' then raise exception 'The ship is under way' using detail = public.err_ev('e_ship_under_way', '[]'::jsonb); end if;
  if s.state not in ('docked', 'anchored') then raise exception '% is not ready to sail', s.name using detail = public.err_ev('e_ship_not_ready', jsonb_build_array(s.name)); end if;
  if s.state = 'docked' then
    if not public.ship_in_reach(s, c) then perform public.port_hero('harbour'); raise exception '% is out of reach', s.name using detail = public.err_ev('e_ship_reach', jsonb_build_array(s.name)); end if;
    if public.trade_loaded(c.id) then raise exception 'Your pack animals do not go on ships. Leave the load first' using detail = public.err_ev('e_ship_cargo', '[]'::jsonb); end if;
  elsif not exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id) then
    raise exception 'Go aboard first' using detail = public.err_ev('e_ship_go_aboard', '[]'::jsonb);
  end if;
  if cardinality(coalesce(p_route, '{}')) = 0 or cardinality(p_route) > 80 then raise exception 'Choose where to sail' using detail = public.err_ev('e_ship_no_route', '[]'::jsonb); end if;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  if public.ship_hp(s, sp, now()) < (sp ->> 'hp')::numeric * 0.1 then raise exception 'The hull would not survive it. Repair it first' using detail = public.err_ev('e_ship_wreck', '[]'::jsonb); end if;
  prev := s.water;
  for i in 1 .. cardinality(p_route) loop
    select * into w from public.sea_waters where id = p_route[i];
    if w.id is null or (prev is not null and w.id <> all((select near from public.sea_waters where id = prev)::int[]))
       or (prev is null and not exists (select 1 from public.sea_ports p where p.city = s.city and p.region = any(w.shore))) then
      raise exception 'No way leads there from here' using detail = public.err_ev('e_sea_no_way', '[]'::jsonb);
    end if;
    if w.kind > (sp ->> 'water')::int then
      raise exception '% is too rough for %', (select name from public.zones where id = 'sea_' || w.id), s.name
        using detail = public.err_ev('e_sea_rough', jsonb_build_array((select name from public.zones where id = 'sea_' || w.id), s.name));
    end if;
    prev := w.id;
  end loop;
  if p_dock is not null then
    select p.city into port from public.sea_ports p where p.city = p_dock and p.region = any(w.shore);
    if port is null then raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb); end if;
    who := public.ship_wanted(s.id, c.id);
    if who is not null then raise exception 'The harbour guards turn the ship away: % is Wanted', who using detail = public.err_ev('e_ship_wanted', jsonb_build_array(who)); end if;
    perform public.sea_writ(c, (select region from public.sea_ports where city = port));
  end if;
  if s.state = 'docked' then
    insert into public.ship_aboard (character_id, ship_id) values (c.id, s.id) on conflict (character_id) do update set ship_id = excluded.ship_id, since = now();
    -- Who signed on but walked off again stays behind.
    delete from public.ship_aboard a where a.ship_id = s.id and a.character_id <> c.id
      and not exists (select 1 from public.characters o join public.city_spots p on p.id = o.city_spot and p.kind = 'harbour' and p.city = s.city
                       where o.id = a.character_id and o.location = s.city and o.action is null and o.auto_monster is null and o.group_auto is null and not public.trade_loaded(o.id));
  end if;
  for h in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
    perform public.gather_stop_for(h.character_id);
    if h.character_id <> c.id then perform public.poke(h.character_id, 'ship'); end if;
  end loop;
  update public.characters o set route = '{}', walk_route = '{}', road_from = null, travel_left = null from public.ship_aboard a where a.ship_id = s.id and o.id = a.character_id;
  update public.ships set route = p_route, dock_at = port where id = s.id;
  perform public.ship_leg(s.id, now());
  perform public.write_log(c.id, 'info', format('%s sets sail for %s.', s.name, (select name from public.zones where id = coalesce(port, 'sea_' || p_route[cardinality(p_route)]))));
  return (select arrives_at from public.ships where id = s.id);
end $$;
-- The first hero aboard whom the guards look for.
create or replace function public.ship_wanted(sid bigint, cid uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select c.name from public.characters c where (c.id = cid or c.id in (select a.character_id from public.ship_aboard a where a.ship_id = sid)) and public.wanted(c.id) order by (c.id = cid) desc limit 1
$$;

-- The captain shortens the voyage: the ship drops anchor at the next water.
create or replace function public.ship_halt(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  update public.ships set route = '{}', dock_at = null where id = s.id and state = 'sailing';
end $$;

-- From the anchorage before a port into its harbour. The captain's writ is good for everybody aboard.
create or replace function public.ship_dock(p_ship bigint, p_city text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_of(c.id, p_ship); who text; h record;
begin
  if s.state <> 'anchored' or not exists (select 1 from public.ship_aboard where character_id = c.id and ship_id = s.id)
     or not exists (select 1 from public.sea_ports p join public.sea_waters w on w.id = s.water where p.city = p_city and p.region = any(w.shore)) then
    raise exception 'There is no harbour here' using detail = public.err_ev('e_ship_no_port', '[]'::jsonb);
  end if;
  who := public.ship_wanted(s.id, c.id);
  if who is not null then raise exception 'The harbour guards turn the ship away: % is Wanted', who using detail = public.err_ev('e_ship_wanted', jsonb_build_array(who)); end if;
  perform public.sea_writ(c, (select region from public.sea_ports where city = p_city));
  for h in select a.character_id from public.ship_aboard a where a.ship_id = s.id order by 1 loop
    perform public.gather_stop_for(h.character_id);
    if h.character_id <> c.id then perform public.poke(h.character_id, 'ship'); end if;
  end loop;
  perform public.ship_in_port(s.id, p_city, now());
end $$;

-- A wreck in this water: every hero can search it once. Raw materials of its level, and a few coins.
create or replace function public.ship_salvage() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships; w public.sea_waters; b bigint; r record; got int; coins int; res jsonb := '{}'::jsonb;
begin
  s := public.ship_settle((select ship_id from public.ship_aboard where character_id = c.id));
  if s.id is null or s.state <> 'anchored' then raise exception 'You are not at anchor' using detail = public.err_ev('e_ship_not_anchored', '[]'::jsonb); end if;
  select * into w from public.sea_waters where id = s.water;
  b := public.sea_block(w.id, now());
  if public.sea_sight(w.id, now(), coalesce((public.ship_fx(s.parts) ->> 'wreck')::numeric, 0)) is distinct from 'wreck' then raise exception 'There is no wreck here' using detail = public.err_ev('e_sea_no_wreck', '[]'::jsonb); end if;
  insert into public.sea_wrecks (character_id, water, block) values (c.id, w.id, b) on conflict do nothing;
  if not found then raise exception 'You have searched this wreck' using detail = public.err_ev('e_sea_wreck_done', '[]'::jsonb); end if;
  delete from public.sea_wrecks where character_id = c.id and block < b - 24;
  perform set_config('tv.restore', 'on', true);
  for r in select q.id, 5 + floor(public.rnd() * 8)::int n from (select id from public.resources where tier = public.level_tier(w.level) and kind in ('ore', 'wood', 'hide', 'ingot', 'plank', 'leather', 'gem') order by public.rnd() limit 2) q loop
    got := public.res_add(c.id, r.id, r.n);
    if got > 0 then res := res || jsonb_build_object(r.id, got); end if;
  end loop;
  perform set_config('tv.restore', '', true);
  coins := round(w.level * (1 + public.rnd()))::int;
  update public.characters set gold = least(2000000000, gold::bigint + coins)::int where id = c.id;
  insert into public.sea_log (character_id, xp, wrecks) values (c.id, 30, 1) on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + 30), wrecks = sea_log.wrecks + 1;
  perform public.write_log(c.id, 'loot', format('You search the wreck at %s and bring up what the crabs left: %s gold and some materials.', (select name from public.zones where id = 'sea_' || w.id), coins));
  return json_build_object('gold', coins, 'res', res);
end $$;

-- A hero on an island or at sea without a ship is not lost: a signal fire, and a fishing boat takes them to the nearest port. It takes three quarters of an hour, and what they can pay.
create or replace function public.sea_stranded(c public.characters) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare px numeric; py numeric;
begin
  if exists (select 1 from public.ship_aboard a join public.ships s on s.id = a.ship_id where a.character_id = c.id and s.owner_id = c.id) then return null; end if;
  if c.location like 'sea\_%' then select w.x, w.y into px, py from public.sea_waters w where w.id = substr(c.location, 5)::int;
  else select r.x, r.y into px, py from public.zones z join public.regions r on r.id = z.region where z.id = c.location and z.dungeon is null and public.isle_land(r.id); end if;
  if px is null then return null; end if;
  return (select p.city from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - px, 2) + power(r.y - py, 2) limit 1);
end $$;
create or replace function public.sea_rescue() returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); port text := public.sea_stranded(c); fee int; ends timestamptz := now() + interval '45 minutes';
begin
  if port is null then raise exception 'Nobody has to rescue you here' using detail = public.err_ev('e_sea_no_rescue', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if public.wanted(c.id) then raise exception 'Fishermen do not take Wanted heroes' using detail = public.err_ev('e_sea_rescue_wanted', '[]'::jsonb); end if;
  fee := least(c.gold, 20 * c.level);
  delete from public.ship_aboard where character_id = c.id;
  update public.characters set gold = gold - fee, action = 'travel', action_zone = port, action_started_at = now(), action_ends_at = ends, route = '{}', walk_route = '{}', road_from = null where id = c.id;
  perform public.write_log(c.id, 'info', format('A fishing boat answers your signal fire and takes you to %s for %s gold.', (select name from public.zones where id = port), fee));
  return ends;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 12. What the game shows
-- ---------------------------------------------------------------------------------------------------------------
-- The shipyard's book: hulls, builds, and what every material does. The same for everybody.
create or replace function public.ship_catalog() returns json language sql stable security definer set search_path to 'public' as $$
  select json_build_object(
    'hulls', (select json_agg(row_to_json(h) order by h.size) from public.ship_hulls h),
    'builds', (select json_agg(row_to_json(b) order by b.sort) from public.ship_builds b),
    'natures', (select json_agg(json_build_object('id', n.id, 'part', n.part, 'word', n.word, 'does', n.does, 'fx', n.fx, 'name', r.name, 'tier', r.tier, 'pow', public.tier_pow(r.tier)) order by n.part, r.tier)
                  from public.ship_natures n join public.resources r on r.id = n.id),
    'ports', (select json_agg(json_build_object('city', p.city, 'region', p.region) order by p.city) from public.sea_ports p),
    'tune', (select json_object_agg(key, val) from public.combat_tune where key like 'ship\_%'))
$$;

create or replace function public.ship_json(s public.ships, c public.characters) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare sp jsonb := public.ship_spec(s.hull, s.build, s.parts); mine boolean := s.owner_id = c.id; st text := s.state; reach boolean := public.ship_in_reach(s, c);
begin
  if st in ('building', 'coming') and s.ready_at <= now() then st := 'docked'; end if;
  return jsonb_build_object('id', s.id, 'name', s.name, 'mine', mine, 'owner', (select name from public.characters where id = s.owner_id), 'hull', s.hull, 'build', s.build, 'parts', s.parts,
    'state', st, 'city', s.city, 'water', s.water, 'to_water', s.to_water, 'from', case when s.from_x is not null then jsonb_build_array(s.from_x, s.from_y) end,
    'started_at', s.started_at, 'arrives_at', s.arrives_at, 'ready_at', case when s.ready_at > now() then s.ready_at end, 'route', s.route, 'dock_at', s.dock_at, 'hungry', s.hungry,
    'hp', case when s.state = 'building' and st = 'docked' then (sp ->> 'hp')::numeric else floor(public.ship_hp(s, sp, now())) end, 'spec', sp, 'sailors', s.sailors, 'rations', s.rations, 'room', public.ship_room(s),
    'open_to', s.open_to, 'reach', reach,
    'aboard', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'level', o.level, 'class', o.class) order by a.since) from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id), '[]'::jsonb))
    || case when s.state = 'building' and s.ready_at is null then jsonb_build_object('need', s.need, 'have', coalesce((select jsonb_object_agg(k, public.ship_have(c.id, c.location, k)) from jsonb_object_keys(s.need) k), '{}'::jsonb)) else '{}'::jsonb end
    || case when mine or reach then jsonb_build_object('goods', coalesce((select jsonb_object_agg(g.resource_id, g.qty) from public.ship_goods g where g.ship_id = s.id), '{}'::jsonb)) else '{}'::jsonb end
    || case when mine and st = 'docked' then jsonb_build_object('repair', public.ship_repair_cost(s), 'sailor_price', public.ship_sailor_price(sp)) else '{}'::jsonb end
    || case when mine and st in ('docked', 'anchored') and s.city is distinct from c.location and exists (select 1 from public.sea_ports p where p.city = c.location)
            then jsonb_build_object('fetch', public.ship_fetch_cost(s, c.location)) else '{}'::jsonb end;
end $$;

create or replace function public.ship_state() returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); on_ship public.ships; l public.sea_log; eyes int[]; fx jsonb := '{}'::jsonb; b bigint := floor(extract(epoch from now()) / 5400); w int;
begin
  if c.id is null then return null; end if;
  select s.* into on_ship from public.ship_aboard a join public.ships s on s.id = a.ship_id where a.character_id = c.id;
  select * into l from public.sea_log where character_id = c.id;
  if on_ship.id is not null then fx := public.ship_fx(on_ship.parts); end if;
  -- From where the lookout looks: the ship, or the quay of a port, or the beach.
  if on_ship.id is not null and on_ship.state in ('anchored', 'sailing') then eyes := array[coalesce(on_ship.to_water, on_ship.water)] || coalesce(on_ship.water, on_ship.to_water);
  else eyes := (select array_agg(x.id) from public.sea_waters x join public.zones z on z.id = c.location and z.region = any(x.shore)); end if;
  w := public.sea_wind(now());
  return json_build_object(
    'licence', exists (select 1 from public.ship_licences where character_id = c.id),
    'port', (select p.city from public.sea_ports p where p.city = c.location),
    'at', case when c.action is null then (select s.kind from public.city_spots s where s.id = c.city_spot and s.city = c.location and s.kind in ('shipyard', 'harbour')) end,
    'landing', public.sea_landing(c.location),
    'sail', json_build_object('xp', coalesce(l.xp, 0), 'level', public.prof_level_of(coalesce(l.xp, 0)), 'miles', floor(coalesce(l.miles, 0)), 'storms', coalesce(l.storms, 0), 'wrecks', coalesce(l.wrecks, 0), 'seen', coalesce(l.seen, '{}')),
    'ships', coalesce((select json_agg(public.ship_json(s, c) order by s.id) from public.ships s where s.owner_id = c.id), '[]'::json),
    'aboard', on_ship.id,
    'on', case when on_ship.id is not null and on_ship.owner_id <> c.id then public.ship_json(on_ship, c) end,
    'here', coalesce((select json_agg(public.ship_json(s, c) order by s.id desc) from (
        select s.* from public.ships s where s.owner_id <> c.id and s.id is distinct from on_ship.id and public.ship_friend(s, c.id)
           and ((s.city = c.location and s.state in ('docked', 'building')) or (s.state = 'anchored' and exists (select 1 from public.sea_waters x where x.id = s.water and public.sea_landing(c.location) = any(x.shore))))
         order by s.id desc limit 20) s), '[]'::json),
    'wind', w, 'wind_until', to_timestamp((b + 1) * 5400), 'wind_next', public.sea_wind(to_timestamp((b + 1) * 5400 + 1)), 'night', public.clime_on() and public.world_night(now()),
    'eyes', coalesce(eyes, '{}'),
    'sights', case when eyes is not null then public.sea_watch(eyes, 1 + coalesce((fx ->> 'sight')::int, 0), coalesce((fx ->> 'wreck')::numeric, 0), c.id) else '{}'::jsonb end,
    'stranded', (select json_build_object('city', q.p, 'gold', least(c.gold, 20 * c.level)) from (select public.sea_stranded(c) p) q where q.p is not null),
    -- What a border writ costs in the ports, and on the lands beside the water where the ship lies.
    'writs', (select json_object_agg(q.r, public.sea_border(c.id, q.r)) from (
        select p.region r from public.sea_ports p union select unnest(x.shore) from public.sea_waters x where x.id = on_ship.water) q));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 13. Who may call what
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
             and (p.proname ~ '^(ship|sea)_' or p.proname in ('sail_level', 'port_hero', 'gather_stop_for')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.ship_catalog(), public.ship_state(), public.ship_licence_buy(), public.ship_begin(text, text, text, jsonb), public.ship_give(bigint, jsonb),
  public.ship_refit(bigint, text, text), public.ship_repair(bigint), public.ship_rename(bigint, text), public.ship_open(bigint, text), public.ship_break(bigint), public.ship_hire(bigint, int),
  public.ship_stock(bigint, int), public.ship_load(bigint, jsonb), public.ship_unload(bigint, jsonb), public.ship_fetch(bigint), public.ship_board(bigint), public.ship_ashore(text),
  public.ship_sail(bigint, int[], text), public.ship_halt(bigint), public.ship_dock(bigint, text), public.ship_salvage(), public.sea_rescue() to authenticated;

-- Only what touches nobody but the hero may travel in a batch.
insert into public.play_rules (fn, kind) values ('ship_state', 'read'), ('ship_catalog', 'read'), ('ship_licence_buy', 'act'), ('ship_begin', 'act')
on conflict (fn) do update set kind = excluded.kind;

select pg_temp.patch('public.tr_content_rows()', $a$    union all select 'Places', name, 'House: size ' || size from public.home_sizes$a$, $b$    union all select 'Places', name, 'Ship: ' || id from public.ship_hulls   /* v0372 */
    union all select 'Places', blurb, 'Ship: ' || name from public.ship_hulls
    union all select 'Places', name, 'Ship build: ' || id from public.ship_builds
    union all select 'Places', blurb, 'Ship build: ' || name from public.ship_builds
    union all select 'Places', word, 'Ship part: ' || id from public.ship_natures
    union all select 'Places', does, 'Ship part: ' || id from public.ship_natures where does <> ''
    union all select 'Places', name, 'House: size ' || size from public.home_sizes$b$);

-- ---- Ukrainian (written by scripts/l10n0278/gen.mjs) ----
-- Interface, patch notes and journal lines (271)
with t(k, uk, src) as (values
  ('Ship', 'Корабель', 'Ship'),
  ('Bera Holt, the shipwright', 'Бера Голт, корабельниця', 'Bera Holt, the shipwright'),
  ('Ivo Marr, the harbour master', 'Іво Марр, начальник гавані', 'Ivo Marr, the harbour master'),
  ('<strong>Ports</strong> (v0.36.6): each of the six kingdoms also has a port city on its coast, with the same services as a town, a Merchant Embassy, Home Street, a Shipyard and a Harbour. See <em>The port cities</em> under World & travel.', '<strong>Порти</strong> (v0.36.6): кожне з шести королівств має на узбережжі ще й портове місто з тими самими послугами, що й інші міста, з Купецьким посольством, Вулицею осель, Корабельнею та Гаванню. Дивіться <em>Портові міста</em> в розділі «Світ і подорожі».', '<strong>Ports</strong> (v0.36.6): each of the six kingdoms also has a port city on its coast, with the same services as a town, a Merchant Embassy, Home Street, a Shipyard and a Harbour. See <em>The port cities</em> under World & travel.'),
  ('<strong>The islands</strong> (v0.36.6): seven groups lie far out in the sea. The <strong>Candle Isles</strong> (20-30) are in the south, the <strong>Cutpurse Keys</strong> (28-38) in the south-west, the <strong>Parrot Isles</strong> (32-42) in the south-east, the <strong>Giant''s Steps</strong> (42-52) in the east, the <strong>Saltbones</strong> (45-55) in the west, the <strong>Long Floes</strong> (55-65) in the north-west and the <strong>Storm Teeth</strong> (60-70) in the north-east. Each group has one harbour village with a trade post and a hearth. No ferry goes there: only a ship of your own, or a friend''s, will take you (see <em>A ship of your own</em>).', '<strong>Острови</strong> (v0.36.6): далеко в морі лежать сім груп островів. <strong>Свічкові острови</strong> (20–30) на півдні, <strong>Гаманорізні острови</strong> (28–38) на південному заході, <strong>Папужі острови</strong> (32–42) на південному сході, <strong>Кроки Велетня</strong> (42–52) на сході, <strong>Соляні Кістки</strong> (45–55) на заході, <strong>Довгі Криги</strong> (55–65) на північному заході та <strong>Зуби Бурі</strong> (60–70) на північному сході. У кожній групі є одне портове село з торговим постом і вогнищем. Поромів туди немає: дістатися можна лише власним кораблем або кораблем друга (дивіться <em>Власний корабель</em>).', '<strong>The islands</strong> (v0.36.6): seven groups lie far out in the sea. The <strong>Candle Isles</strong> (20-30) are in the south, the <strong>Cutpurse Keys</strong> (28-38) in the south-west, the <strong>Parrot Isles</strong> (32-42) in the south-east, the <strong>Giant''s Steps</strong> (42-52) in the east, the <strong>Saltbones</strong> (45-55) in the west, the <strong>Long Floes</strong> (55-65) in the north-west and the <strong>Storm Teeth</strong> (60-70) in the north-east. Each group has one harbour village with a trade post and a hearth. No ferry goes there: only a ship of your own, or a friend''s, will take you (see <em>A ship of your own</em>).'),
  ('⛵ A ship of your own', '⛵ Власний корабель', '⛵ A ship of your own'),
  ('<strong>The licence.</strong> Nine cities have a <strong>Port</strong> with a Shipyard and a Harbour: the six port cities, Varrow Landing, Dustwater and Last Wharf. Before the shipwrights build anything for you, you buy their licence for 25,000 gold. You need it once, and it is good in every port.', '<strong>Ліцензія.</strong> Дев’ять міст мають <strong>Порт</strong> із Корабельнею та Гаванню: шість портових міст, Варровська Пристань, Пилова Вода й Остання Пристань. Перш ніж корабельники щось для вас збудують, ви купуєте їхню ліцензію за 25 000 золота. Вона потрібна один раз і діє в кожному порту.', '<strong>The licence.</strong> Nine cities have a <strong>Port</strong> with a Shipyard and a Harbour: the six port cities, Varrow Landing, Dustwater and Last Wharf. Before the shipwrights build anything for you, you buy their licence for 25,000 gold. You need it once, and it is good in every port.'),
  ('<strong>Building.</strong> At the Shipyard you choose the hull, its build and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any material of the right kind will do, of any tier, and each one gives the ship something of its own. The picture and the numbers show the ship before you pay. The gold is paid when the keel is laid. The materials can follow in as many trips as you like, also from your house in the same city, and friends can bring some too. The work begins when the last piece is there. You can own three ships.', '<strong>Будівництво.</strong> У Корабельні ви обираєте корпус, його будову й матеріал кожної частини: дошки, кріплення, вітрила, самоцвіт носової фігури та фарбу. Підійде будь-який матеріал потрібного виду, будь-якого рангу, і кожен дає кораблю щось своє. Малюнок і числа показують корабель ще до оплати. Золото платять, коли закладають кіль. Матеріали можна довозити скільки завгодно разів, зокрема з вашого дому в цьому ж місті, і друзі теж можуть щось принести. Робота починається, коли на місці остання частина. Ви можете мати три кораблі.', '<strong>Building.</strong> At the Shipyard you choose the hull, its build and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any material of the right kind will do, of any tier, and each one gives the ship something of its own. The picture and the numbers show the ship before you pay. The gold is paid when the keel is laid. The materials can follow in as many trips as you like, also from your house in the same city, and friends can bring some too. The work begins when the last piece is there. You can own three ships.'),
  ('<strong>Hulls:</strong> the <strong>Skiff</strong> (2 heroes, 2,000 gold, 30 planks, 2 hours) and, from Sailing 15, the <strong>Cutter</strong> (4 heroes, 10,000 gold, 90 planks, 8 hours). The Brig, the Frigate and the Galleon come later.', '<strong>Корпуси:</strong> <strong>Ялик</strong> (2 герої, 2 000 золота, 30 дощок, 2 години) і, з рівня Мореплавства 15, <strong>Куттер</strong> (4 герої, 10 000 золота, 90 дощок, 8 годин). Бриг, Фрегат і Галеон з’являться згодом.', '<strong>Hulls:</strong> the <strong>Skiff</strong> (2 heroes, 2,000 gold, 30 planks, 2 hours) and, from Sailing 15, the <strong>Cutter</strong> (4 heroes, 10,000 gold, 90 planks, 8 hours). The Brig, the Frigate and the Galleon come later.'),
  ('<strong>Builds:</strong> Even, Slim (faster, less room), Broad (more room, slower) and Deep (more hull, takes rougher water, a little slower).', '<strong>Будова:</strong> Рівний, Вузький (швидший, але менше місця), Широкий (більше місця, але повільніший) і Глибокий (міцніший корпус, витримує неспокійнішу воду, трохи повільніший).', '<strong>Builds:</strong> Even, Slim (faster, less room), Broad (more room, slower) and Deep (more hull, takes rougher water, a little slower).'),
  ('<strong>How far it goes.</strong> Planks of a better tier make a stronger hull that takes rougher water. Home waters are open to every ship. The outer ocean asks for 36, the dark water for 52 and the edge of the world for 68; the Shipyard shows the number of your ship. In water that is too rough a ship turns back.', '<strong>Як далеко він зайде.</strong> З дощок кращого рангу виходить міцніший корпус, який витримує неспокійнішу воду. Домашні води відкриті для кожного корабля. Зовнішній океан вимагає 36, темна вода 52, а край світу 68; Корабельня показує число вашого корабля. Перед водою, надто неспокійною для нього, корабель повертає назад.', '<strong>How far it goes.</strong> Planks of a better tier make a stronger hull that takes rougher water. Home waters are open to every ship. The outer ocean asks for 36, the dark water for 52 and the edge of the world for 68; the Shipyard shows the number of your ship. In water that is too rough a ship turns back.'),
  ('<strong>Changing it later.</strong> The Shipyard changes one part at a time for a tenth of the price of the hull, and half of the old material comes back. It also repairs the hull, for gold and some of the ship''s own planks. A ship that is broken up gives back half of its materials.', '<strong>Зміни згодом.</strong> Корабельня міняє по одній частині за десяту частину ціни корпусу, і половина старого матеріалу повертається. Вона також лагодить корпус за золото й трохи тих самих дощок, з яких зроблено корабель. Розібраний корабель повертає половину своїх матеріалів.', '<strong>Changing it later.</strong> The Shipyard changes one part at a time for a tenth of the price of the hull, and half of the old material comes back. It also repairs the hull, for gold and some of the ship''s own planks. A ship that is broken up gives back half of its materials.'),
  ('<strong>The crew.</strong> At the Harbour you hire sailors (40 gold each, once) and buy rations (2 gold each). A ship without sailors takes twice as long. A sailor eats half a ration in an hour under way; when the food runs out, every stretch takes half as long again. Sailors at anchor eat nothing.', '<strong>Команда.</strong> У Гавані ви наймаєте матросів (40 золота за кожного, один раз) і купуєте харчі (2 золота за пайок). Без матросів корабель іде вдвічі довше. Матрос з’їдає пів пайка за годину плавання; коли їжа закінчується, кожен перехід триває в півтора раза довше. На якорі матроси нічого не їдять.', '<strong>The crew.</strong> At the Harbour you hire sailors (40 gold each, once) and buy rations (2 gold each). A ship without sailors takes twice as long. A sailor eats half a ration in an hour under way; when the food runs out, every stretch takes half as long again. Sailors at anchor eat nothing.'),
  ('<strong>Friends.</strong> You decide who may come aboard: nobody, friends, or everybody in the harbour. Whoever is aboard when you set sail comes along. You are the captain and choose the way.', '<strong>Друзі.</strong> Ви вирішуєте, хто може зійти на борт: ніхто, друзі чи всі в гавані. Хто на борту, коли ви відпливаєте, той пливе з вами. Ви капітан і обираєте шлях.', '<strong>Friends.</strong> You decide who may come aboard: nobody, friends, or everybody in the harbour. Whoever is aboard when you set sail comes along. You are the captain and choose the way.'),
  ('🌊 At sea', '🌊 У морі', '🌊 At sea'),
  ('<strong>The sea chart.</strong> The sea is made of 634 <strong>waters</strong>, and a ship goes from one to the next, as you go from place to place on land. There are no roads: every water beside yours is open, as long as your ship can take it. Press <strong>Open the chart and set sail</strong> at the Harbour, then tap a water on the world map or choose a port. The quickest way is drawn, with the time and the food it takes. A voyage goes on by itself, also while you are away.', '<strong>Морська карта.</strong> Море поділене на 634 <strong>води</strong>, і корабель іде від однієї до іншої, як ви на суші ходите від місця до місця. Доріг немає: відкрита кожна сусідня вода, якщо ваш корабель її витримає. Натисніть у Гавані <strong>Відкрити карту й відплисти</strong>, а потім торкніться води на мапі світу або оберіть порт. Найшвидший шлях буде намальовано разом із часом і потрібною їжею. Плавання триває саме, навіть поки вас немає.', '<strong>The sea chart.</strong> The sea is made of 634 <strong>waters</strong>, and a ship goes from one to the next, as you go from place to place on land. There are no roads: every water beside yours is open, as long as your ship can take it. Press <strong>Open the chart and set sail</strong> at the Harbour, then tap a water on the world map or choose a port. The quickest way is drawn, with the time and the food it takes. A voyage goes on by itself, also while you are away.'),
  ('<strong>The wind</strong> turns every hour and a half. With the wind a stretch takes a fifth less time, against it a quarter more. At night ships are 15% slower.', '<strong>Вітер</strong> змінюється кожні півтори години. За вітром перехід триває на п’яту частину менше, проти вітру на чверть довше. Уночі кораблі на 15% повільніші.', '<strong>The wind</strong> turns every hour and a half. With the wind a stretch takes a fifth less time, against it a quarter more. At night ships are 15% slower.'),
  ('<strong>The lookout</strong> sees the waters around the ship. A <strong>storm</strong> ⛈ tears at the hull, but Sailing grows faster in it. In a water without <strong>wind</strong> 〰 the ship takes a third longer. Over a <strong>shoal</strong> 🐟 you catch twice as many extra fish. A <strong>wreck</strong> ⚓ can be searched once by every hero, for gold and materials. All of them last up to two hours.', '<strong>Дозорець</strong> бачить води навколо корабля. <strong>Буря</strong> ⛈ шматує корпус, зате Мореплавство росте в ній швидше. У воді без <strong>вітру</strong> 〰 корабель іде на третину довше. Над <strong>косяком</strong> 🐟 трапляється вдвічі більше додаткової риби. <strong>Уламки</strong> ⚓ кожен герой може обшукати один раз заради золота й матеріалів. Усе це тримається до двох годин.', '<strong>The lookout</strong> sees the waters around the ship. A <strong>storm</strong> ⛈ tears at the hull, but Sailing grows faster in it. In a water without <strong>wind</strong> 〰 the ship takes a third longer. Over a <strong>shoal</strong> 🐟 you catch twice as many extra fish. A <strong>wreck</strong> ⚓ can be searched once by every hero, for gold and materials. All of them last up to two hours.'),
  ('<strong>At anchor</strong> you can fish, go ashore, or enter a harbour if there is one. The boat puts you on the beach of any land the water touches, and the ship waits for you with everything in its hold. To go back aboard, return to that beach and press <strong>Row to the ship</strong>. In a kingdom that is not yours, landing takes a border writ, as on the road. In a harbour the captain''s writ is enough for everybody aboard.', '<strong>На якорі</strong> можна рибалити, зійти на берег або увійти в гавань, якщо вона є. Човен висадить вас на берег будь-якої землі, якої торкається вода, а корабель чекатиме на вас з усім, що в трюмі. Щоб повернутися на борт, прийдіть на той самий берег і натисніть <strong>Веслувати до корабля</strong>. У чужому королівстві для висадки потрібна прикордонна грамота, як і на дорозі. У гавані досить грамоти капітана для всіх на борту.', '<strong>At anchor</strong> you can fish, go ashore, or enter a harbour if there is one. The boat puts you on the beach of any land the water touches, and the ship waits for you with everything in its hold. To go back aboard, return to that beach and press <strong>Row to the ship</strong>. In a kingdom that is not yours, landing takes a border writ, as on the road. In a harbour the captain''s writ is enough for everybody aboard.'),
  ('<strong>The hold</strong> carries materials beside your Resource Bag: 500 in an Even Skiff, 1,500 in a Cutter. Load and unload it in a harbour or from the beach.', '<strong>Трюм</strong> везе матеріали на додачу до вашої Сумки ресурсів: 500 у рівному Ялику, 1 500 у Куттері. Завантажувати й розвантажувати його можна в гавані або з берега.', '<strong>The hold</strong> carries materials beside your Resource Bag: 500 in an Even Skiff, 1,500 in a Cutter. Load and unload it in a harbour or from the beach.'),
  ('<strong>The hull</strong> wears down a little with every water. A ship is never lost: when the hull is gone, it is towed to the nearest port, and a quarter of what is in the hold stays in the sea.', '<strong>Корпус</strong> трохи зношується з кожною водою. Корабель ніколи не пропадає: коли корпусу не лишається, його відбуксирують до найближчого порту, а чверть того, що в трюмі, забирає море.', '<strong>The hull</strong> wears down a little with every water. A ship is never lost: when the hull is gone, it is towed to the nearest port, and a quarter of what is in the hold stays in the sea.'),
  ('<strong>Without a ship on an island?</strong> Light a signal fire on the beach. A fishing boat takes you to the nearest port in 45 minutes, for 20 gold a level. From any harbour you can send a pilot for a ship you left behind.', '<strong>На острові без корабля?</strong> Запаліть на березі сигнальний вогонь. Рибальський човен відвезе вас до найближчого порту за 45 хвилин, по 20 золота за рівень. З будь-якої гавані можна послати лоцмана по корабель, який ви десь лишили.', '<strong>Without a ship on an island?</strong> Light a signal fire on the beach. A fishing boat takes you to the nearest port in 45 minutes, for 20 gold a level. From any harbour you can send a pilot for a ship you left behind.'),
  ('<strong>Sailing</strong> is a skill of its own. It grows with every mile under your command, faster in rough water and storms. It opens bigger hulls and makes every voyage a little shorter.', '<strong>Мореплавство</strong> це окрема навичка. Вона росте з кожною милею під вашою командою, а в неспокійній воді та в бурі швидше. Вона відкриває більші корпуси й трохи скорочує кожне плавання.', '<strong>Sailing</strong> is a skill of its own. It grows with every mile under your command, faster in rough water and storms. It opens bigger hulls and makes every voyage a little shorter.'),
  ('Ivo ties a knot and looks up…', 'Іво зав’язує вузол і підводить очі…', 'Ivo ties a knot and looks up…'),
  ('Sailors', 'Матроси', 'Sailors'),
  ('With half a crew the ship is a quarter slower. Sailors stay with the ship until it is towed or broken up, and they eat one ration every two hours under way.', 'З половиною команди корабель на чверть повільніший. Матроси лишаються на кораблі, доки його не відбуксирують чи не розберуть, і в плаванні з’їдають один пайок на дві години.', 'With half a crew the ship is a quarter slower. Sailors stay with the ship until it is towed or broken up, and they eat one ration every two hours under way.'),
  ('Hire {0} · {1}g', 'Найняти {0} · {1} зол.', 'Hire {0} · {1}g'),
  ('Rations', 'Харчі', 'Rations'),
  ('enough for {0} under way', 'вистачить на {0} плавання', 'enough for {0} under way'),
  ('nothing to eat on the way', 'у дорозі нічого їсти', 'nothing to eat on the way'),
  ('Rations take room in the hold. When they run out the crew goes hungry and the ship gets half as slow again.', 'Харчі займають місце в трюмі. Коли вони закінчуються, команда голодує, і кожен перехід триває в півтора раза довше.', 'Rations take room in the hold. When they run out the crew goes hungry and the ship gets half as slow again.'),
  ('Buy · {0}g', 'Купити · {0} зол.', 'Buy · {0}g'),
  ('⛵ Open the chart and set sail', '⛵ Відкрити карту й відплисти', '⛵ Open the chart and set sail'),
  ('Aboard: {0}', 'На борту: {0}', 'Aboard: {0}'),
  ('A ship without sailors goes at half its speed.', 'Корабель без матросів іде вдвічі повільніше.', 'A ship without sailors goes at half its speed.'),
  ('The hold', 'Трюм', 'The hold'),
  ('None of your ships lies in this harbour.', 'У цій гавані немає ваших кораблів.', 'None of your ships lies in this harbour.'),
  ('You have no ship yet. The shipyard next door builds one from any materials you like, once you have the licence.', 'У вас ще немає корабля. Корабельня поруч збудує його з будь-яких матеріалів, щойно матимете ліцензію.', 'You have no ship yet. The shipyard next door builds one from any materials you like, once you have the licence.'),
  ('Ships that would take you along', 'Кораблі, які взяли б вас із собою', 'Ships that would take you along'),
  ('You are aboard and wait for {0} to set sail.', 'Ви на борту й чекаєте, поки {0} відпливе.', 'You are aboard and wait for {0} to set sail.'),
  ('Go ashore again', 'Зійти назад на берег', 'Go ashore again'),
  ('Go aboard', 'Зійти на борт', 'Go aboard'),
  ('{0}/{1} heroes', 'Героїв: {0}/{1}', '{0}/{1} heroes'),
  ('Bring materials for the voyage', 'Приносьте матеріали для плавання', 'Bring materials for the voyage'),
  ('Your ships elsewhere', 'Ваші кораблі в інших місцях', 'Your ships elsewhere'),
  ('Send a pilot for it', 'Послати по нього лоцмана', 'Send a pilot for it'),
  ('Send a pilot for {0}? It costs {1} gold and takes {2}. What is in the hold stays there.', 'Послати лоцмана по корабель «{0}»? Це коштує {1} золота й триває {2}. Те, що в трюмі, лишається там.', 'Send a pilot for {0}? It costs {1} gold and takes {2}. What is in the hold stays there.'),
  ('Sailing to {0}', 'Плавання до: {0}', 'Sailing to {0}'),
  ('Reaching {0}…', 'Прибуття: {0}…', 'Reaching {0}…'),
  ('then on to {0}', 'потім далі до: {0}', 'then on to {0}'),
  ('Open the sea chart', 'Відкрити морську карту', 'Open the sea chart'),
  ('too rough', 'надто неспокійно', 'too rough'),
  ('The lookout climbs the mast…', 'Дозорець лізе на щоглу…', 'The lookout climbs the mast…'),
  ('You are at sea without a ship, in a boat that is mostly holes.', 'Ви в морі без корабля, у човні, який складається переважно з дірок.', 'You are at sea without a ship, in a boat that is mostly holes.'),
  ('🔥 Wave for a fishing boat', '🔥 Помахати рибальському човну', '🔥 Wave for a fishing boat'),
  ('{0}/{1} sailors', 'Матросів: {0}/{1}', '{0}/{1} sailors'),
  ('{0} rations', 'Пайків: {0}', '{0} rations'),
  ('· the crew is hungry', '· команда голодна', '· the crew is hungry'),
  ('The wind blows to the {0} and keeps to it for hours.', 'Вітер дме на {0} і протримається так кілька годин.', 'The wind blows to the {0} and keeps to it for hours.'),
  ('The wind blows to the {0} for another {1}, then to the {2}.', 'Вітер дме на {0} ще {1}, а потім на {2}.', 'The wind blows to the {0} for another {1}, then to the {2}.'),
  ('It is night: ships go slower.', 'Ніч: кораблі йдуть повільніше.', 'It is night: ships go slower.'),
  ('Wind', 'Вітер', 'Wind'),
  ('With the wind a ship needs a fifth less time, against it a quarter more. It turns every hour and a half, and mostly keeps near the direction of the day.', 'За вітром кораблю треба на п’яту частину менше часу, проти вітру на чверть більше. Вітер змінюється кожні півтори години й здебільшого тримається напрямку дня.', 'With the wind a ship needs a fifth less time, against it a quarter more. It turns every hour and a half, and mostly keeps near the direction of the day.'),
  ('Then on to {0}: {1} in about {2}', 'Потім далі до: {0}: {1}, приблизно за {2}', 'Then on to {0}: {1} in about {2}'),
  ('and the food will not last', 'і їжі не вистачить', 'and the food will not last'),
  ('. The voyage goes on while you are away.', '. Плавання триває, поки вас немає.', '. The voyage goes on while you are away.'),
  ('⚓ Drop anchor at the next water', '⚓ Кинути якір у наступній воді', '⚓ Drop anchor at the next water'),
  ('{0} is the captain and chooses the way.', '{0} тут капітан і обирає шлях.', '{0} is the captain and chooses the way.'),
  ('For another {0}.', 'Ще {0}.', 'For another {0}.'),
  ('Search the wreck', 'Обшукати уламки', 'Search the wreck'),
  ('⚓ Into the harbour of {0}', '⚓ У гавань: {0}', '⚓ Into the harbour of {0}'),
  ('border writ {0} gold', 'прикордонна грамота {0} золота', 'border writ {0} gold'),
  ('🚣 Go ashore: {0}', '🚣 Зійти на берег: {0}', '🚣 Go ashore: {0}'),
  ('{0}border writ {1} gold', '{0}прикордонна грамота {1} золота', '{0}border writ {1} gold'),
  ('Where to?', 'Куди?', 'Where to?'),
  ('A port', 'Порт', 'A port'),
  ('To a port…', 'До порту…', 'To a port…'),
  ('Tap any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.', 'Торкніться будь-якої води на мапі або оберіть порт. Найшвидший шлях іде від води до води й обминає бурі, які видно.', 'Tap any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.'),
  ('{0} · fish of the {1} tier', '{0} · риба рангу «{1}»', '{0} · fish of the {1} tier'),
  ('Lands you can reach from it: {0}.', 'Звідси можна дістатися до земель: {0}.', 'Lands you can reach from it: {0}.'),
  ('{0}, about {1}', '{0}, приблизно {1}', '{0}, about {1}'),
  ('(with the wind of this moment)', '(за теперішнього вітру)', '(with the wind of this moment)'),
  ('⛈ {0} on the way.', '⛈ {0} на шляху.', '⛈ {0} on the way.'),
  ('⛵ Set sail for {0}', '⛵ Відплисти: {0}', '⛵ Set sail for {0}'),
  ('⛵ Set sail', '⛵ Відплисти', '⛵ Set sail'),
  ('…and into {0}', '…і в гавань: {0}', '…and into {0}'),
  ('You are already before {0}.', 'Ви вже тут: {0}.', 'You are already before {0}.'),
  ('Setting sail takes everybody along who waits aboard', 'Разом із вами відпливуть усі, хто чекає на борту', 'Setting sail takes everybody along who waits aboard'),
  ('{0} is the captain and chooses the way. You can fish, or go ashore.', '{0} тут капітан і обирає шлях. Ви можете рибалити або зійти на берег.', '{0} is the captain and chooses the way. You can fish, or go ashore.'),
  ('What the lookout sees', 'Що бачить дозорець', 'What the lookout sees'),
  ('{0}, for {1}', '{0}, ще {1}', '{0}, for {1}'),
  ('Aboard: {0}.', 'На борту: {0}.', 'Aboard: {0}.'),
  ('What this ship can do', 'Що вміє цей корабель', 'What this ship can do'),
  ('The crew will eat about {0} rations and you have {1}. When the food runs out the ship gets half as slow again. Set sail all the same?', 'Команда з’їсть приблизно {0} пайків, а у вас {1}. Коли їжа закінчиться, кожен перехід триватиме в півтора раза довше. Усе одно відплисти?', 'The crew will eat about {0} rations and you have {1}. When the food runs out the ship gets half as slow again. Set sail all the same?'),
  ('A fishing boat takes you to {0}. It takes 45 minutes and costs {1} gold.', 'Рибальський човен відвезе вас до порту {0}. Це триває 45 хвилин і коштує {1} золота.', 'A fishing boat takes you to {0}. It takes 45 minutes and costs {1} gold.'),
  ('This water is too rough for {0}. A bigger hull, better planks or a deep build would do.', 'Ця вода надто неспокійна для корабля «{0}». Допоможе більший корпус, кращі дошки або глибока будова.', 'This water is too rough for {0}. A bigger hull, better planks or a deep build would do.'),
  ('No way leads there that {0} can take.', 'Туди немає шляху, який витримає «{0}».', 'No way leads there that {0} can take.'),
  ('Sailing', 'Мореплавство', 'Sailing'),
  ('water|waters', 'вода|води|вод', 'water|waters'),
  ('ration|rations', 'пайок|пайки|пайків', 'ration|rations'),
  ('storm|storms', 'буря|бурі|бур', 'storm|storms'),
  ('🚣 Row to the ship', '🚣 Веслувати до корабля', '🚣 Row to the ship'),
  ('No ship of yours lies off this beach. A signal fire brings a fishing boat, which takes you to {0}.', 'Біля цього берега немає вашого корабля. На сигнальний вогонь припливе рибальський човен і відвезе вас до порту {0}.', 'No ship of yours lies off this beach. A signal fire brings a fishing boat, which takes you to {0}.'),
  ('🔥 Light a signal fire', '🔥 Запалити сигнальний вогонь', '🔥 Light a signal fire'),
  ('{0}captain {1}', '{0}капітан {1}', '{0}captain {1}'),
  ('Hull {0}/{1}', 'Корпус {0}/{1}', 'Hull {0}/{1}'),
  ('On the slipway in {0}, ready in {1}', 'На стапелі: {0}, буде готовий через {1}', 'On the slipway in {0}, ready in {1}'),
  ('On the slipway in {0}, waiting for materials', 'На стапелі: {0}, чекає на матеріали', 'On the slipway in {0}, waiting for materials'),
  ('A pilot brings it to {0}, {1} left', 'Лоцман веде його сюди: {0}, ще {1}', 'A pilot brings it to {0}, {1} left'),
  ('In the harbour of {0}', 'У гавані: {0}', 'In the harbour of {0}'),
  ('Under way to {0}, {1} left', 'У плаванні: {0}, ще {1}', 'Under way to {0}, {1} left'),
  ('At anchor: {0}', 'На якорі: {0}', 'At anchor: {0}'),
  ('Nothing in the hold, and no materials in your Resource Bag.', 'У трюмі порожньо, і в Сумці ресурсів немає матеріалів.', 'Nothing in the hold, and no materials in your Resource Bag.'),
  ('Load all shown', 'Завантажити все показане', 'Load all shown'),
  ('Unload all shown', 'Вивантажити все показане', 'Unload all shown'),
  ('Hold {0}/{1}', 'Трюм {0}/{1}', 'Hold {0}/{1}'),
  ('{0}({1} rations)', '{0}(пайків: {1})', '{0}({1} rations)'),
  (', Resource Bag {0}/{1}', ', Сумка ресурсів {0}/{1}', ', Resource Bag {0}/{1}'),
  ('hold', 'трюм', 'hold'),
  ('Load', 'Завантажити', 'Load'),
  ('Unload', 'Вивантажити', 'Unload'),
  ('Parts of the ship', 'Частини корабля', 'Parts of the ship'),
  ('Only what I have enough of ({0})', 'Лише те, чого мені вистачає ({0})', 'Only what I have enough of ({0})'),
  ('Fittings', 'Кріплення', 'Fittings'),
  ('Sails', 'Вітрила', 'Sails'),
  ('Figurehead', 'Носова фігура', 'Figurehead'),
  ('Paint', 'Фарба', 'Paint'),
  ('The planks decide how much the hull can take and how rough a water may be. A better tier helps, and every wood has its own nature.', 'Дошки вирішують, скільки витримає корпус і якою неспокійною може бути вода. Кращий ранг допомагає, а кожне дерево має власний характер.', 'The planks decide how much the hull can take and how rough a water may be. A better tier helps, and every wood has its own nature.'),
  ('Nails, rudder and anchor. Every metal has its own nature; its tier does not matter.', 'Цвяхи, стерно та якір. Кожен метал має власний характер, а його ранг не має значення.', 'Nails, rudder and anchor. Every metal has its own nature; its tier does not matter.'),
  ('A better tier of leather sails a little faster, and every leather has its own nature.', 'Шкіра кращого рангу йде під вітрилом трохи швидше, і кожна шкіра має власний характер.', 'A better tier of leather sails a little faster, and every leather has its own nature.'),
  ('The gem in the eyes of the figurehead. It decides who looks ahead of you, and what they can do.', 'Самоцвіт в очах носової фігури. Він вирішує, хто дивиться вперед замість вас і що він уміє.', 'The gem in the eyes of the figurehead. It decides who looks ahead of you, and what they can do.'),
  ('The colour of the rail and the flag. Only for looks.', 'Колір поручнів і прапора. Лише для краси.', 'The colour of the rail and the flag. Only for looks.'),
  ('Goes as far as', 'Куди зайде', 'Goes as far as'),
  ('Rough water', 'Неспокійна вода', 'Rough water'),
  ('Near the coast the water is calm. The outer ocean, the dark water and the edge of the world get rougher and rougher, and a ship that cannot take a water does not sail there.', 'Біля берега вода спокійна. Зовнішній океан, темна вода й край світу дедалі неспокійніші, і корабель, який не витримує води, туди не йде.', 'Near the coast the water is calm. The outer ocean, the dark water and the edge of the world get rougher and rougher, and a ship that cannot take a water does not sail there.'),
  ('A bigger hull, better planks and a deep build take rougher water: home waters any ship, the outer ocean from {0}, the dark water from {1}, the edge of the world from {2}.', 'Більший корпус, кращі дошки й глибока будова витримують неспокійнішу воду: домашні води будь-який корабель, зовнішній океан від {0}, темну воду від {1}, край світу від {2}.', 'A bigger hull, better planks and a deep build take rougher water: home waters any ship, the outer ocean from {0}, the dark water from {1}, the edge of the world from {2}.'),
  ('Hull', 'Корпус', 'Hull'),
  ('From water to water', 'Від води до води', 'From water to water'),
  ('about {0} min', 'близько {0} хв', 'about {0} min'),
  ('Hold', 'Трюм', 'Hold'),
  ('On board', 'На борту', 'On board'),
  ('hero|heroes', 'герой|герої|героїв', 'hero|heroes'),
  ('sailor|sailors', 'матрос|матроси|матросів', 'sailor|sailors'),
  ('you have', 'у вас є', 'you have'),
  ('When the last piece is here, the work takes {0}.', 'Коли на місці остання частина, робота триває {0}.', 'When the last piece is here, the work takes {0}.'),
  ('Bera puts down her hammer…', 'Бера відкладає молоток…', 'Bera puts down her hammer…'),
  ('The shipwright''s licence', 'Ліцензія корабельників', 'The shipwright''s licence'),
  ('No shipyard works for somebody without the licence. You buy it once, and it is good in every port of the world, for as many ships as you like (you can own {0} at a time).', 'Без ліцензії жодна корабельня для вас не працює. Її купують один раз, і вона діє в кожному порту світу для скількох завгодно кораблів (одночасно можна мати {0}).', 'No shipyard works for somebody without the licence. You buy it once, and it is good in every port of the world, for as many ships as you like (you can own {0} at a time).'),
  ('“Anybody can drown. To do it in a ship of your own, you need a paper.”', '«Потонути може кожен. А щоб зробити це на власному кораблі, потрібен папірець».', '“Anybody can drown. To do it in a ship of your own, you need a paper.”'),
  ('Buy the licence for {0} gold', 'Купити ліцензію за {0} золота', 'Buy the licence for {0} gold'),
  ('Your house in this city counts too, and friends can bring some.', 'Ваш дім у цьому місті теж рахується, і друзі можуть щось принести.', 'Your house in this city counts too, and friends can bring some.'),
  ('Repair the hull', 'Полагодити корпус', 'Repair the hull'),
  ('The hull is whole.', 'Корпус цілий.', 'The hull is whole.'),
  ('Change a part', 'Змінити частину', 'Change a part'),
  ('Change it', 'Змінити', 'Change it'),
  ('Everything about it', 'Усе про нього', 'Everything about it'),
  ('Who may come aboard and bring things:', 'Хто може зійти на борт і приносити речі:', 'Who may come aboard and bring things:'),
  ('Break it up', 'Розібрати', 'Break it up'),
  ('Build a new ship', 'Збудувати новий корабель', 'Build a new ship'),
  ('Sailing {0}', 'Мореплавство {0}', 'Sailing {0}'),
  ('for beginners', 'для початківців', 'for beginners'),
  ('Still on the drawing board: {0}.', 'Ще на кресленнях: {0}.', 'Still on the drawing board: {0}.'),
  ('What it costs', 'Скільки це коштує', 'What it costs'),
  ('{0} of work', '{0} роботи', '{0} of work'),
  ('The gold is paid now. The materials can follow in as many trips as you like, also from your house in this city, and friends can bring some too. The work begins when the last piece is here.', 'Золото платять зараз. Матеріали можна довозити скільки завгодно разів, зокрема з вашого дому в цьому місті, і друзі теж можуть щось принести. Робота починається, коли на місці остання частина.', 'The gold is paid now. The materials can follow in as many trips as you like, also from your house in this city, and friends can bring some too. The work begins when the last piece is here.'),
  ('Name of the ship', 'Назва корабля', 'Name of the ship'),
  ('Another name', 'Інша назва', 'Another name'),
  ('Lay the keel in {0}', 'Закласти кіль: {0}', 'Lay the keel in {0}'),
  ('Your other ships', 'Інші ваші кораблі', 'Your other ships'),
  ('{0}{1} at sea', '{0}{1} у морі', '{0}{1} at sea'),
  ('. It grows with every mile under sail and faster in rough water and storms.', '. Росте з кожною милею під вітрилом, а в неспокійній воді та в бурі швидше.', '. It grows with every mile under sail and faster in rough water and storms.'),
  ('Second Breakfast', 'Другий Сніданок', 'Second Breakfast'),
  ('Not My Fault', 'Не Моя Провина', 'Not My Fault'),
  ('Wet Socks', 'Мокрі Шкарпетки', 'Wet Socks'),
  ('The Late Captain', 'Покійний Капітан', 'The Late Captain'),
  ('Borrowed Time', 'Позичений Час', 'Borrowed Time'),
  ('Salt and Regret', 'Сіль і Каяття', 'Salt and Regret'),
  ('Grandmother''s Advice', 'Бабусина Порада', 'Grandmother''s Advice'),
  ('The Leaky Promise', 'Дірява Обіцянка', 'The Leaky Promise'),
  ('Almost There', 'Майже Приїхали', 'Almost There'),
  ('Polite Threat', 'Ввічлива Погроза', 'Polite Threat'),
  ('The Humble Brag', 'Скромні Хвастощі', 'The Humble Brag'),
  ('Fish Were Harmed', 'Риба Постраждала', 'Fish Were Harmed'),
  ('Herring Aid', 'Оселедець на Поміч', 'Herring Aid'),
  ('The Unpaid Debt', 'Несплачений Борг', 'The Unpaid Debt'),
  ('Good Enough', 'І Так Зійде', 'Good Enough'),
  ('Last Clean Shirt', 'Остання Чиста Сорочка', 'Last Clean Shirt'),
  ('Quiet Please', 'Прошу Тиші', 'Quiet Please'),
  ('The Other Boat', 'Той Інший Човен', 'The Other Boat'),
  ('You need the licence first.', 'Спершу потрібна ліцензія.', 'You need the licence first.'),
  ('The shipwrights do not build these yet.', 'Корабельники такого ще не будують.', 'The shipwrights do not build these yet.'),
  ('It takes Sailing {0}, and yours is {1}.', 'Потрібне Мореплавство {0}, а у вас {1}.', 'It takes Sailing {0}, and yours is {1}.'),
  ('You own {0} ships, and that is as many as one captain can. Break one up first.', 'У вас уже {0} кораблі, і більше одному капітанові не впоратися. Спершу розберіть якийсь.', 'You own {0} ships, and that is as many as one captain can. Break one up first.'),
  ('You have {0} gold.', 'У вас {0} золота.', 'You have {0} gold.'),
  ('Give it a name first.', 'Спершу дайте йому назву.', 'Give it a name first.'),
  ('Pay {0} gold and let the shipwrights lay the keel of {1}? The materials can follow bit by bit.', 'Заплатити {0} золота й дозволити корабельникам закласти кіль корабля «{1}»? Матеріали можна довозити потроху.', 'Pay {0} gold and let the shipwrights lay the keel of {1}? The materials can follow bit by bit.'),
  ('Pay {0} gold for the licence? You need it only once, and it is good in every port.', 'Заплатити {0} золота за ліцензію? Вона потрібна лише один раз і діє в кожному порту.', 'Pay {0} gold for the licence? You need it only once, and it is good in every port.'),
  ('Change this part of {0}? You get {1} × {2} back.', 'Змінити цю частину корабля «{0}»? Вам повернеться {1} × {2}.', 'Change this part of {0}? You get {1} × {2} back.'),
  ('A new name for {0}?', 'Нова назва для корабля «{0}»?', 'A new name for {0}?'),
  ('Give up {0}? You get back every material you brought and half of the gold.', 'Відмовитися від корабля «{0}»? Вам повернуться всі принесені матеріали й половина золота.', 'Give up {0}? You get back every material you brought and half of the gold.'),
  ('Break up {0} for good? Half of its materials come back, the gold does not.', 'Розібрати корабель «{0}» назавжди? Повернеться половина матеріалів, а золото ні.', 'Break up {0} for good? Half of its materials come back, the gold does not.'),
  ('friends, party and guild', 'друзі, загін і гільдія', 'friends, party and guild'),
  ('everybody', 'усі', 'everybody'),
  ('mile|miles', 'миля|милі|миль', 'mile|miles'),
  ('tap a water to sail there', 'торкніться води, щоб плисти туди', 'tap a water to sail there'),
  ('click a water to plan the way there', 'клацніть на воду, щоб прокласти шлях', 'click a water to plan the way there'),
  ('The sea chart', 'Морська карта', 'The sea chart'),
  ('← Back to the harbour', '← Назад до гавані', '← Back to the harbour'),
  ('You are at sea. Sail to a water by this land and go ashore', 'Ви в морі. Допливіть до води біля цієї землі й зійдіть на берег', 'You are at sea. Sail to a water by this land and go ashore'),
  ('Port', 'Порт', 'Port'),
  ('The Shipyard, where you buy the licence and build a ship of your own, and the Harbour, where ships take on sailors and food and set sail.', 'Корабельня, де купують ліцензію й будують власний корабель, і Гавань, де кораблі беруть матросів та їжу й відпливають.', 'The Shipyard, where you buy the licence and build a ship of your own, and the Harbour, where ships take on sailors and food and set sail.'),
  ('From a ship: {0} waters of the open sea', 'З корабля: вод відкритого моря {0}', 'From a ship: {0} waters of the open sea'),
  ('Ships of Your Own', 'Власні кораблі', 'Ships of Your Own'),
  ('You can own a ship. Nine cities have a new Port section with a Shipyard and a Harbour: Kaldhavn, Bellquay, Lionhaven, Cindermouth, Mosshithe, Bannerhaven, Varrow Landing, Dustwater and Last Wharf.', 'Тепер можна мати власний корабель. Дев’ять міст мають новий район «Порт» із Корабельнею та Гаванню: Кальдгавн, Дзвонна Пристань, Лев’яча Гавань, Жарове Гирло, Мохова Пристань, Гавань Прапорів, Варровська Пристань, Пилова Вода й Остання Пристань.', 'You can own a ship. Nine cities have a new Port section with a Shipyard and a Harbour: Kaldhavn, Bellquay, Lionhaven, Cindermouth, Mosshithe, Bannerhaven, Varrow Landing, Dustwater and Last Wharf.'),
  ('First comes the shipwrights'' licence. It costs 25,000 gold, once, and it is good in every port.', 'Спершу ліцензія корабельників. Вона коштує 25 000 золота, один раз, і діє в кожному порту.', 'First comes the shipwrights'' licence. It costs 25,000 gold, once, and it is good in every port.'),
  ('Then you build. Choose a hull, one of four builds, and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any tier will do. Each of the 90 materials gives the ship something of its own and changes how it looks.', 'Потім будівництво. Оберіть корпус, одну з чотирьох будов і матеріал кожної частини: дошки, кріплення, вітрила, самоцвіт носової фігури та фарбу. Підійде будь-який ранг. Кожен із 90 матеріалів дає кораблю щось своє й змінює його вигляд.', 'Then you build. Choose a hull, one of four builds, and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any tier will do. Each of the 90 materials gives the ship something of its own and changes how it looks.'),
  ('The gold is paid when the keel is laid. Bring the materials bit by bit, from your bag or your house in the city, and let friends bring some too.', 'Золото платять, коли закладають кіль. Матеріали приносьте потроху, із сумки чи з дому в місті, і друзі теж можуть щось принести.', 'The gold is paid when the keel is laid. Bring the materials bit by bit, from your bag or your house in the city, and let friends bring some too.'),
  ('Two hulls to begin with: the Skiff for two heroes, and the Cutter for four, from Sailing 15. The Brig, the Frigate and the Galleon come later.', 'Для початку є два корпуси: Ялик на двох героїв і Куттер на чотирьох, з рівня Мореплавства 15. Бриг, Фрегат і Галеон з’являться згодом.', 'Two hulls to begin with: the Skiff for two heroes, and the Cutter for four, from Sailing 15. The Brig, the Frigate and the Galleon come later.'),
  ('Hire sailors, buy rations, open the chart and set sail. The sea is made of 634 waters, and you sail from one to the next, wherever you like. Tap a water or choose a port, and the quickest way is drawn on the map. The voyage goes on while you are away.', 'Найміть матросів, купіть харчі, відкрийте карту й відпливайте. Море поділене на 634 води, і ви йдете від однієї до іншої, куди заманеться. Торкніться води або оберіть порт, і найшвидший шлях з’явиться на мапі. Плавання триває, поки вас немає.', 'Hire sailors, buy rations, open the chart and set sail. The sea is made of 634 waters, and you sail from one to the next, wherever you like. Tap a water or choose a port, and the quickest way is drawn on the map. The voyage goes on while you are away.'),
  ('The sea is not the land. The wind turns and helps or hinders you. The lookout sees storms, waters without wind, shoals full of fish and wrecks to search. Far out the water gets rougher, and only a well-built ship gets through.', 'Море не суша. Вітер змінюється й то допомагає, то заважає. Дозорець бачить бурі, води без вітру, косяки риби й уламки, які можна обшукати. Далеко від берега вода неспокійніша, і пройде там лише добре збудований корабель.', 'The sea is not the land. The wind turns and helps or hinders you. The lookout sees storms, waters without wind, shoals full of fish and wrecks to search. Far out the water gets rougher, and only a well-built ship gets through.'),
  ('Drop anchor anywhere: fish, go ashore on any land by the water, and row back to your ship later. This is the way to the seven groups of islands. No ferry goes there.', 'Кидайте якір де завгодно: рибальте, сходьте на берег будь-якої землі біля води, а потім повертайтеся човном на корабель. Це і є шлях до семи груп островів. Поромів туди немає.', 'Drop anchor anywhere: fish, go ashore on any land by the water, and row back to your ship later. This is the way to the seven groups of islands. No ferry goes there.'),
  ('Friends can come along. The captain chooses the way.', 'Друзі можуть плисти з вами. Шлях обирає капітан.', 'Friends can come along. The captain chooses the way.'),
  ('The hold carries materials beside your Resource Bag: 500 in a Skiff, 1,500 in a Cutter.', 'Трюм везе матеріали на додачу до вашої Сумки ресурсів: 500 у Ялику, 1 500 у Куттері.', 'The hold carries materials beside your Resource Bag: 500 in a Skiff, 1,500 in a Cutter.'),
  ('A ship is never lost. When the hull is gone, it is towed to the nearest port, and a quarter of its cargo stays in the sea.', 'Корабель ніколи не пропадає. Коли корпусу не лишається, його відбуксирують до найближчого порту, а чверть вантажу забирає море.', 'A ship is never lost. When the hull is gone, it is towed to the nearest port, and a quarter of its cargo stays in the sea.'),
  ('Sailing is a new skill. It grows with every mile, and faster in storms.', 'Мореплавство це нова навичка. Вона росте з кожною милею, а в бурі швидше.', 'Sailing is a new skill. It grows with every mile, and faster in storms.'),
  ('Two new pages in the guide, under World & travel: A ship of your own, and At sea.', 'У довіднику дві нові сторінки в розділі «Світ і подорожі»: «Власний корабель» і «У морі».', 'Two new pages in the guide, under World & travel: A ship of your own, and At sea.'),
  ('A storm', 'Буря', 'A storm'),
  ('It will cost the ship some of its hull. Sailing grows half as much again in it.', 'Вона забере в корабля частину корпусу. Мореплавство в ній росте в півтора раза швидше.', 'It will cost the ship some of its hull. Sailing grows half as much again in it.'),
  ('No wind', 'Безвітря', 'No wind'),
  ('Flat water. Sailing into it takes a third longer.', 'Гладенька вода. Зайти в неї триває на третину довше.', 'Flat water. Sailing into it takes a third longer.'),
  ('Gulls over a shoal', 'Чайки над косяком', 'Gulls over a shoal'),
  ('Drop anchor and fish: twice as many lucky catches.', 'Киньте якір і рибальте: удвічі більше щасливих уловів.', 'Drop anchor and fish: twice as many lucky catches.'),
  ('A mast above the water', 'Щогла над водою', 'A mast above the water'),
  ('A wreck. Drop anchor and search it: some gold and materials, once for every hero.', 'Уламки корабля. Киньте якір і обшукайте їх: трохи золота й матеріалів, один раз для кожного героя.', 'A wreck. Drop anchor and search it: some gold and materials, once for every hero.'),
  ('Home waters', 'Домашні води', 'Home waters'),
  ('The outer ocean', 'Зовнішній океан', 'The outer ocean'),
  ('The dark water', 'Темна вода', 'The dark water'),
  ('The edge of the world', 'Край світу', 'The edge of the world'),
  ('From the wreck: {0} gold{1}.', 'З уламків: {0} золота{1}.', 'From the wreck: {0} gold{1}.'),
  ('{0} brings {1} units of materials for {2}.', '{0} приносить матеріалів: {1}, для корабля «{2}».', '{0} brings {1} units of materials for {2}.'),
  ('{0} comes aboard {1}.', '{0} сходить на борт корабля «{1}».', '{0} comes aboard {1}.'),
  ('{0} drops anchor at {1}.', '«{0}» кидає якір: {1}.', '{0} drops anchor at {1}.'),
  ('{0} drops anchor in the harbour of {1}.', '«{0}» кидає якір у гавані: {1}.', '{0} drops anchor in the harbour of {1}.'),
  ('{0} gets new parts: {1}.', '«{0}» отримує нові частини: {1}.', '{0} gets new parts: {1}.'),
  ('{0} has come to {1}.', '«{0}» прибуває: {1}.', '{0} has come to {1}.'),
  ('{0} is broken up. You keep a splinter of her, for luck.', 'Корабель «{0}» розібрано. Ви лишаєте собі скіпку від нього, на щастя.', '{0} is broken up. You keep a splinter of her, for luck.'),
  ('{0} sets sail for {1}.', '«{0}» відпливає. Курс: {1}.', '{0} sets sail for {1}.'),
  ('{0} slides down the slipway in {1}. She floats, and she is yours.', '«{0}» з’їжджає зі стапеля: {1}. Він тримається на воді, і він ваш.', '{0} slides down the slipway in {1}. She floats, and she is yours.'),
  ('{0} takes on water faster than you can bail. Fishermen tow it to {1}, and part of the cargo stays with the sea.', '«{0}» набирає воду швидше, ніж ви встигаєте її вичерпувати. Рибалки буксирують його до порту {1}, а частину вантажу забирає море.', '{0} takes on water faster than you can bail. Fishermen tow it to {1}, and part of the cargo stays with the sea.'),
  ('A fishing boat answers your signal fire and takes you to {0} for {1} gold.', 'Рибальський човен помічає ваш сигнальний вогонь і везе вас до порту {0} за {1} золота.', 'A fishing boat answers your signal fire and takes you to {0} for {1} gold.'),
  ('A pilot sets out to bring {0} to {1}.', 'Лоцман вирушає, щоб привести корабель «{0}» сюди: {1}.', 'A pilot sets out to bring {0} to {1}.'),
  ('A storm over {0}. {1} loses {2} hull.', 'Буря: {0}. Корпус корабля «{1}» втрачає {2}.', 'A storm over {0}. {1} loses {2} hull.'),
  ('A storm waits over {0}, and the mermaid of {1} sings it to sleep.', 'Над водою чатує буря: {0}. Та русалка корабля «{1}» присипляє її піснею.', 'A storm waits over {0}, and the mermaid of {1} sings it to sleep.'),
  ('Every piece of {0} is there. The shipwrights roll up their sleeves.', 'Усі частини корабля «{0}» на місці. Корабельники закочують рукави.', 'Every piece of {0} is there. The shipwrights roll up their sleeves.'),
  ('Sailing rises to {0}.', 'Мореплавство зростає до {0}.', 'Sailing rises to {0}.'),
  ('The boat puts you ashore at {0}.', 'Човен висаджує вас на берег: {0}.', 'The boat puts you ashore at {0}.'),
  ('The boat puts you ashore. You discover {0}!', 'Човен висаджує вас на берег. Ви відкриваєте землю: {0}!', 'The boat puts you ashore. You discover {0}!'),
  ('The hull groans. {0} stops at {1} before it gets worse.', 'Корпус стогне. «{0}» зупиняється, доки не стало гірше: {1}.', 'The hull groans. {0} stops at {1} before it gets worse.'),
  ('The shipwrights caulk and plank {0} until she is as good as new.', 'Корабельники конопатять і латають корабель «{0}», доки він не стає як новий.', 'The shipwrights caulk and plank {0} until she is as good as new.'),
  ('The shipwrights of {0} lay the keel of {1} for {2} gold. Now they need the materials.', 'Корабельники ({0}) закладають кіль корабля «{1}» за {2} золота. Тепер їм потрібні матеріали.', 'The shipwrights of {0} lay the keel of {1} for {2} gold. Now they need the materials.'),
  ('You are at sea. You can do that when the ship drops anchor', 'Ви в морі. Це можна зробити, коли корабель кине якір', 'You are at sea. You can do that when the ship drops anchor'),
  ('You pay {0} gold for the shipwright''s licence. From now on every shipyard works for you.', 'Ви платите {0} золота за ліцензію корабельників. Відтепер кожна корабельня працює для вас.', 'You pay {0} gold for the shipwright''s licence. From now on every shipyard works for you.'),
  ('You search the wreck at {0} and bring up what the crabs left: {1} gold and some materials.', 'Ви обшукуєте уламки ({0}) і піднімаєте те, що лишили краби: {1} золота й трохи матеріалів.', 'You search the wreck at {0} and bring up what the crabs left: {1} gold and some materials.'),
  ('east', 'схід', 'east'),
  ('south-east', 'південний схід', 'south-east'),
  ('south', 'південь', 'south'),
  ('south-west', 'південний захід', 'south-west'),
  ('west', 'захід', 'west'),
  ('north-west', 'північний захід', 'north-west'),
  ('north', 'північ', 'north'),
  ('north-east', 'північний схід', 'north-east')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (37)
with t(k, uk, src) as (values
  ('e_sea_no_landing', 'Звідси немає де висадитися', 'There is no landing from here'),
  ('e_sea_no_rescue', 'Вас тут не треба рятувати', 'Nobody has to rescue you here'),
  ('e_sea_no_way', 'Звідси туди немає шляху', 'No way leads there from here'),
  ('e_sea_no_wreck', 'Тут немає уламків', 'There is no wreck here'),
  ('e_sea_rescue_wanted', 'Рибалки не беруть героїв у розшуку', 'Fishermen do not take Wanted heroes'),
  ('e_sea_rough', '{0}: надто неспокійно для корабля «{1}»', '{0} is too rough for {1}'),
  ('e_sea_wreck_done', 'Ви вже обшукали ці уламки', 'You have searched this wreck'),
  ('e_ship_aboard', 'На кораблі «{0}» ще хтось є', 'Somebody is still aboard {0}'),
  ('e_ship_berths', 'На кораблі «{0}» немає вільної койки', 'There is no berth left on {0}'),
  ('e_ship_cargo', 'Ваші в’ючні тварини на кораблі не плавають. Спершу залиште вантаж', 'Your pack animals do not go on ships. Leave the load first'),
  ('e_ship_complete', 'Для корабля «{0}» усе вже є', 'Nothing is missing for {0}'),
  ('e_ship_crewed', 'Команда повна', 'The crew is complete'),
  ('e_ship_full', 'Трюм повний', 'The hold is full'),
  ('e_ship_go_aboard', 'Спершу зійдіть на борт', 'Go aboard first'),
  ('e_ship_licensed', 'У вас уже є ліцензія', 'You already have the licence'),
  ('e_ship_max', 'Можна мати {0} кораблі. Спершу розберіть якийсь', 'You can own {0} ships. Break one up first'),
  ('e_ship_name', 'Назва корабля має від 3 до 24 літер', 'A ship''s name has 3 to 24 letters'),
  ('e_ship_no_board', 'Капітан не бере вас на борт', 'The captain does not take you aboard'),
  ('e_ship_no_fetch', 'Корабель «{0}» зараз не можна прислати', '{0} cannot be sent for now'),
  ('e_ship_no_licence', 'Корабельні працюють лише для людей із ліцензією', 'The shipyards work only for people with a licence'),
  ('e_ship_no_port', 'Тут немає гавані', 'There is no harbour here'),
  ('e_ship_no_route', 'Оберіть, куди плисти', 'Choose where to sail'),
  ('e_ship_not_aboard', 'Ви не на кораблі', 'You are not on a ship'),
  ('e_ship_not_anchored', 'Ви не на якорі', 'You are not at anchor'),
  ('e_ship_not_empty', 'Спершу спорожніть трюм', 'Empty the hold first'),
  ('e_ship_not_here', 'Корабель «{0}» не стоїть у цій гавані', '{0} does not lie in this harbour'),
  ('e_ship_not_ready', 'Корабель «{0}» не готовий до плавання', '{0} is not ready to sail'),
  ('e_ship_not_yours', 'Це не ваш корабель', 'That is not your ship'),
  ('e_ship_nothing', 'У вас немає жодного потрібного матеріалу', 'You have none of the materials it needs'),
  ('e_ship_reach', '«{0}»: туди не дістатися', '{0} is out of reach'),
  ('e_ship_same', 'Це вже зроблено саме з цього', 'It is made of that already'),
  ('e_ship_skill', 'Потрібне Мореплавство {0}, щоб збудувати корабель «{1}»', 'It takes Sailing {0} to build a {1}'),
  ('e_ship_under_way', 'Корабель у плаванні', 'The ship is under way'),
  ('e_ship_unknown', 'Корабельники такого не будують', 'The shipwrights do not build that'),
  ('e_ship_wanted', 'Портова варта завертає корабель: {0} у розшуку', 'The harbour guards turn the ship away: {0} is Wanted'),
  ('e_ship_whole', 'Корпус цілий', 'The hull is whole'),
  ('e_ship_wreck', 'Корпус цього не витримає. Спершу полагодьте його', 'The hull would not survive it. Repair it first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (816)
with t(k, uk, src) as (values
  ('10% faster with the wind.', 'На 10% швидший за вітром.', '10% faster with the wind.'),
  ('10% more hull, and the sea wears it down a third less.', 'На 10% міцніший корпус, і море зношує його на третину менше.', '10% more hull, and the sea wears it down a third less.'),
  ('10% more room.', 'На 10% більше місця.', '10% more room.'),
  ('15% faster, but a quarter less room, and it likes rough water less.', 'На 15% швидший, але місця на чверть менше, і неспокійну воду він любить менше.', '15% faster, but a quarter less room, and it likes rough water less.'),
  ('15% more hull.', 'На 15% міцніший корпус.', '15% more hull.'),
  ('5% more hull.', 'На 5% міцніший корпус.', '5% more hull.'),
  ('6% faster against the wind.', 'На 6% швидший проти вітру.', '6% faster against the wind.'),
  ('6% faster with the wind.', 'На 6% швидший за вітром.', '6% faster with the wind.'),
  ('6% more hull, and it sails 3% faster.', 'На 6% міцніший корпус і на 3% швидший хід.', '6% more hull, and it sails 3% faster.'),
  ('6% more room, and it sails 4% faster.', 'На 6% більше місця й на 4% швидший хід.', '6% more room, and it sails 4% faster.'),
  ('8% faster against the wind.', 'На 8% швидший проти вітру.', '8% faster against the wind.'),
  ('8% faster with the wind.', 'На 8% швидший за вітром.', '8% faster with the wind.'),
  ('8% faster with the wind, and no slower at night.', 'На 8% швидший за вітром і не сповільнюється вночі.', '8% faster with the wind, and no slower at night.'),
  ('8% more hull.', 'На 8% міцніший корпус.', '8% more hull.'),
  ('8% more hull, 8% more room, and it sails 4% faster.', 'На 8% міцніший корпус, на 8% більше місця й на 4% швидший хід.', '8% more hull, 8% more room, and it sails 4% faster.'),
  ('8% more hull, and it takes rougher water.', 'На 8% міцніший корпус, і витримує неспокійнішу воду.', '8% more hull, and it takes rougher water.'),
  ('A bit of everything, the way the shipwrights'' grandfathers did it.', 'Усього потроху, як робили ще діди корабельників.', 'A bit of everything, the way the shipwrights'' grandfathers did it.'),
  ('A fifth more hull, and it takes rougher water. 6% slower.', 'Корпус міцніший на п’яту частину й витримує неспокійнішу воду. На 6% повільніший.', 'A fifth more hull, and it takes rougher water. 6% slower.'),
  ('Angry', 'Гнівний', 'Angry'),
  ('A proud crew: Sailing grows 15% faster.', 'Горда команда: Мореплавство росте на 15% швидше.', 'A proud crew: Sailing grows 15% faster.'),
  ('Ash grey', 'Попелясто-сірий', 'Ash grey'),
  ('A third more room, 12% slower.', 'На третину більше місця, на 12% повільніший.', 'A third more room, 12% slower.'),
  ('A town that floats. A guild builds it, and a guild sails it.', 'Місто, що плаває. Його будує гільдія, і гільдія на ньому ходить.', 'A town that floats. A guild builds it, and a guild sails it.'),
  ('A true rudder: 6% faster against the wind.', 'Вірне стерно: на 6% швидший проти вітру.', 'A true rudder: 6% faster against the wind.'),
  ('Barbed', 'Колючий', 'Barbed'),
  ('Black', 'Чорний', 'Black'),
  ('Blood red', 'Криваво-червоний', 'Blood red'),
  ('Bone white', 'Кістяно-білий', 'Bone white'),
  ('Brig', 'Бриг', 'Brig'),
  ('Bright', 'Яскравий', 'Bright'),
  ('Bristly', 'Щетинистий', 'Bristly'),
  ('Broad', 'Широкий', 'Broad'),
  ('Cat', 'Кіт', 'Cat'),
  ('Cream', 'Кремовий', 'Cream'),
  ('Crisp', 'Дзвінкий', 'Crisp'),
  ('Cutter', 'Куттер', 'Cutter'),
  ('Deep', 'Глибокий', 'Deep'),
  ('Deep green', 'Темно-зелений', 'Deep green'),
  ('Dragon', 'Дракон', 'Dragon'),
  ('Dreaming', 'Сонний', 'Dreaming'),
  ('Even', 'Рівний', 'Even'),
  ('Faithful', 'Вірний', 'Faithful'),
  ('Fiery', 'Полум''яний', 'Fiery'),
  ('Final', 'Останній', 'Final'),
  ('Finds half as many wrecks again.', 'Знаходить у півтора раза більше уламків.', 'Finds half as many wrecks again.'),
  ('Finds twice as many wrecks.', 'Знаходить удвічі більше уламків.', 'Finds twice as many wrecks.'),
  ('Fish gather around you: a third more of them.', 'Риба збирається навколо вас: її на третину більше.', 'Fish gather around you: a third more of them.'),
  ('Frigate', 'Фрегат', 'Frigate'),
  ('Frost silver', 'Морозне срібло', 'Frost silver'),
  ('Galleon', 'Галеон', 'Galleon'),
  ('Ghostly', 'Примарний', 'Ghostly'),
  ('Glowing', 'Світний', 'Glowing'),
  ('Good ballast: takes rougher water.', 'Добрий баласт: витримує неспокійнішу воду.', 'Good ballast: takes rougher water.'),
  ('Gull', 'Чайка', 'Gull'),
  ('Heavy', 'Важкий', 'Heavy'),
  ('Heron', 'Чапля', 'Heron'),
  ('Holds its shape: needs 15% fewer sailors.', 'Тримає форму: треба на 15% менше матросів.', 'Holds its shape: needs 15% fewer sailors.'),
  ('Honest', 'Чесний', 'Honest'),
  ('Ice blue', 'Крижано-блакитний', 'Ice blue'),
  ('Kind', 'Добрий', 'Kind'),
  ('King''s purple', 'Королівський пурпур', 'King''s purple'),
  ('Last red', 'Останній червоний', 'Last red'),
  ('Leviathan', 'Левіафан', 'Leviathan'),
  ('Light', 'Легкий', 'Light'),
  ('Lion', 'Лев', 'Lion'),
  ('Lively', 'Жвавий', 'Lively'),
  ('Living', 'Живий', 'Living'),
  ('Massive', 'Могутній', 'Massive'),
  ('Masts, ropes and shouting. Hire sailors, fill the casks, and set sail.', 'Щогли, линви й галас. Найміть матросів, наповніть бочки й відпливайте.', 'Masts, ropes and shouting. Hire sailors, fill the casks, and set sail.'),
  ('Merciless', 'Безжальний', 'Merciless'),
  ('Mermaid', 'Русалка', 'Mermaid'),
  ('Midnight blue', 'Опівнічно-синій', 'Midnight blue'),
  ('Moonlit', 'Місячний', 'Moonlit'),
  ('Moon silver', 'Місячне срібло', 'Moon silver'),
  ('Moth', 'Метелик', 'Moth'),
  ('Needs a quarter fewer sailors.', 'Треба на чверть менше матросів.', 'Needs a quarter fewer sailors.'),
  ('Never becalmed, and 4% faster with the wind.', 'Безвітря йому не страшне, і на 4% швидший за вітром.', 'Never becalmed, and 4% faster with the wind.'),
  ('Never freezes: no slower at night.', 'Не замерзає: не сповільнюється вночі.', 'Never freezes: no slower at night.'),
  ('Nimble', 'Спритний', 'Nimble'),
  ('Noble', 'Шляхетний', 'Noble'),
  ('No slower at night.', 'Не сповільнюється вночі.', 'No slower at night.'),
  ('No slower at night, and 3% faster against the wind.', 'Не сповільнюється вночі й на 3% швидший проти вітру.', 'No slower at night, and 3% faster against the wind.'),
  ('No slower at night, and it sails 3% faster.', 'Не сповільнюється вночі, і хід на 3% швидший.', 'No slower at night, and it sails 3% faster.'),
  ('No slower at night, and it sails 5% faster.', 'Не сповільнюється вночі, і хід на 5% швидший.', 'No slower at night, and it sails 5% faster.'),
  ('Nothing grows on a copper keel: sails 4% faster.', 'На мідному кілі нічого не росте: хід на 4% швидший.', 'Nothing grows on a copper keel: sails 4% faster.'),
  ('Octopus', 'Восьминіг', 'Octopus'),
  ('Once a day the last plank holds.', 'Раз на день остання дошка витримує.', 'Once a day the last plank holds.'),
  ('Once a day the last plank holds, and there is 8% more hull.', 'Раз на день остання дошка витримує, і корпус на 8% міцніший.', 'Once a day the last plank holds, and there is 8% more hull.'),
  ('One mast, one sail and a bench to argue on. Two heroes can sail it, if they like each other.', 'Одна щогла, одне вітрило й лавка, на якій зручно сперечатися. З ним упораються двоє героїв, якщо вони подобаються одне одному.', 'One mast, one sail and a bench to argue on. Two heroes can sail it, if they like each other.'),
  ('Otter', 'Видра', 'Otter'),
  ('Owl', 'Сова', 'Owl'),
  ('Padded', 'М''який', 'Padded'),
  ('Pale', 'Блідий', 'Pale'),
  ('Patched', 'Латаний', 'Patched'),
  ('Patient', 'Терплячий', 'Patient'),
  ('Phoenix', 'Фенікс', 'Phoenix'),
  ('Primal', 'Первісний', 'Primal'),
  ('Proud', 'Гордий', 'Proud'),
  ('Quick and narrow, with a real cabin. Smugglers love it, and so do the people who chase smugglers.', 'Швидкий і вузький, зі справжньою каютою. Його люблять контрабандисти й ті, хто за ними ганяється.', 'Quick and narrow, with a real cabin. Smugglers love it, and so do the people who chase smugglers.'),
  ('Radiant', 'Променистий', 'Radiant'),
  ('Repairs cost a third less.', 'Лагодження на третину дешевше.', 'Repairs cost a third less.'),
  ('Ribs of unfinished ships against the sky, and hammers from dawn. With a licence and enough planks one of them could be yours.', 'Ребра недобудованих кораблів на тлі неба й молотки від світанку. З ліцензією та купою дощок один із них може стати вашим.', 'Ribs of unfinished ships against the sky, and hammers from dawn. With a licence and enough planks one of them could be yours.'),
  ('Rose', 'Рожевий', 'Rose'),
  ('Sailing grows a fifth faster.', 'Мореплавство росте на п’яту частину швидше.', 'Sailing grows a fifth faster.'),
  ('Sailors come at half price, and Sailing grows a tenth faster.', 'Матроси наймаються за пів ціни, і Мореплавство росте на 10% швидше.', 'Sailors come at half price, and Sailing grows a tenth faster.'),
  ('Sailors come cheaper: a third off.', 'Матроси дешевші на третину.', 'Sailors come cheaper: a third off.'),
  ('Sails 6% faster.', 'Хід на 6% швидший.', 'Sails 6% faster.'),
  ('Sails 8% faster.', 'Хід на 8% швидший.', 'Sails 8% faster.'),
  ('Sated', 'Ситий', 'Sated'),
  ('Scaly', 'Лускатий', 'Scaly'),
  ('Seal', 'Тюлень', 'Seal'),
  ('Shaggy', 'Кудлатий', 'Shaggy'),
  ('Shipyard', 'Корабельня', 'Shipyard'),
  ('Shrouded', 'Повитий', 'Shrouded'),
  ('Sings one storm a day to sleep.', 'Раз на день присипляє бурю піснею.', 'Sings one storm a day to sleep.'),
  ('Skiff', 'Ялик', 'Skiff'),
  ('Sky blue', 'Небесно-блакитний', 'Sky blue'),
  ('Slim', 'Вузький', 'Slim'),
  ('Soaring', 'Крилатий', 'Soaring'),
  ('Springy', 'Пружний', 'Springy'),
  ('Stag', 'Олень', 'Stag'),
  ('Steadfast', 'Незламний', 'Steadfast'),
  ('Stealthy', 'Скрадливий', 'Stealthy'),
  ('Storm blue', 'Грозово-синій', 'Storm blue'),
  ('Storms hurt it 15% less, and it sails 3% faster.', 'Бурі шкодять йому на 15% менше, і хід на 3% швидший.', 'Storms hurt it 15% less, and it sails 3% faster.'),
  ('Storms hurt it a fifth less.', 'Бурі шкодять йому на п’яту частину менше.', 'Storms hurt it a fifth less.'),
  ('Storms hurt it a quarter less.', 'Бурі шкодять йому на чверть менше.', 'Storms hurt it a quarter less.'),
  ('Storms hurt it a tenth less, and it takes rougher water.', 'Бурі шкодять йому на десяту частину менше, і він витримує неспокійнішу воду.', 'Storms hurt it a tenth less, and it takes rougher water.'),
  ('Storms hurt the ship a fifth less, and the crew eats 5% less.', 'Бурі шкодять кораблю на п’яту частину менше, а команда їсть на 5% менше.', 'Storms hurt the ship a fifth less, and the crew eats 5% less.'),
  ('Storms hurt the ship a quarter less.', 'Бурі шкодять кораблю на чверть менше.', 'Storms hurt the ship a quarter less.'),
  ('Storms hurt the ship a quarter less, and it takes rougher water.', 'Бурі шкодять кораблю на чверть менше, і він витримує неспокійнішу воду.', 'Storms hurt the ship a quarter less, and it takes rougher water.'),
  ('Storms hurt the ship a third less.', 'Бурі шкодять кораблю на третину менше.', 'Storms hurt the ship a third less.'),
  ('Stout', 'Дужий', 'Stout'),
  ('Sun', 'Сонце', 'Sun'),
  ('Sun gold', 'Сонячне золото', 'Sun gold'),
  ('Swift', 'Стрімкий', 'Swift'),
  ('Takes much rougher water.', 'Витримує значно неспокійнішу воду.', 'Takes much rougher water.'),
  ('Takes much rougher water, and storms hurt it 10% less.', 'Витримує значно неспокійнішу воду, і бурі шкодять йому на 10% менше.', 'Takes much rougher water, and storms hurt it 10% less.'),
  ('Takes rougher water.', 'Витримує неспокійнішу воду.', 'Takes rougher water.'),
  ('Takes rougher water, and no slower at night.', 'Витримує неспокійнішу воду й не сповільнюється вночі.', 'Takes rougher water, and no slower at night.'),
  ('Takes rougher water than its planks should.', 'Витримує неспокійнішу воду, ніж мали б його дошки.', 'Takes rougher water than its planks should.'),
  ('The cargo is lashed down: half as much is lost when the ship is towed.', 'Вантаж прив’язано: коли корабель буксирують, пропадає вдвічі менше.', 'The cargo is lashed down: half as much is lost when the ship is towed.'),
  ('The crew eats a fifth less.', 'Команда їсть на п’яту частину менше.', 'The crew eats a fifth less.'),
  ('The hull mends itself, 1.5% in an hour.', 'Корпус сам себе лагодить, 1,5% за годину.', 'The hull mends itself, 1.5% in an hour.'),
  ('The hull mends itself, 2% in an hour.', 'Корпус сам себе лагодить, 2% за годину.', 'The hull mends itself, 2% in an hour.'),
  ('The hull mends itself, 2% in an hour, and there is 5% more of it.', 'Корпус сам себе лагодить, 2% за годину, і він на 5% міцніший.', 'The hull mends itself, 2% in an hour, and there is 5% more of it.'),
  ('The sea wears it down a third less.', 'Море зношує його на третину менше.', 'The sea wears it down a third less.'),
  ('The sea wears the ship down a fifth less.', 'Море зношує корабель на п’яту частину менше.', 'The sea wears the ship down a fifth less.'),
  ('The water in the casks stays fresh: the crew eats 10% less.', 'Вода в бочках лишається свіжою: команда їсть на 10% менше.', 'The water in the casks stays fresh: the crew eats 10% less.'),
  ('Thorny', 'Тернистий', 'Thorny'),
  ('Three masts and nothing to spare. When it turns towards you, you start to remember your sins.', 'Три щогли й нічого зайвого. Коли він повертає до вас, ви починаєте згадувати свої гріхи.', 'Three masts and nothing to spare. When it turns towards you, you start to remember your sins.'),
  ('Tidal', 'Припливний', 'Tidal'),
  ('Titan', 'Титан', 'Titan'),
  ('Titanic', 'Титанічний', 'Titanic'),
  ('Towering', 'Величний', 'Towering'),
  ('True', 'Точний', 'True'),
  ('Turns the wind once a day, when it blows in your face.', 'Раз на день повертає вітер, коли той дме вам в обличчя.', 'Turns the wind once a day, when it blows in your face.'),
  ('Two masts and a proper captain''s table. Merchants live on it for years and come home with opinions.', 'Дві щогли й справжній капітанський стіл. Купці живуть на ньому роками й повертаються додому з власною думкою про все.', 'Two masts and a proper captain''s table. Merchants live on it for years and come home with opinions.'),
  ('Violet', 'Фіалковий', 'Violet'),
  ('Warm', 'Теплий', 'Warm'),
  ('White', 'Білий', 'White'),
  ('Wild', 'Дикий', 'Wild'),
  ('Wolf', 'Вовк', 'Wolf'),
  ('You see one water further.', 'Ви бачите на одну воду далі.', 'You see one water further.'),
  ('You see one water further, and the ship is no slower at night.', 'Ви бачите на одну воду далі, і корабель не сповільнюється вночі.', 'You see one water further, and the ship is no slower at night.'),
  ('You see one water further, and the ship sails 3% faster.', 'Ви бачите на одну воду далі, і хід корабля на 3% швидший.', 'You see one water further, and the ship sails 3% faster.'),
  ('Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.', 'Короткі хвилі, чайки, а десь позаду земля. Рибальські човни махають, пропливаючи повз.', 'Short waves, gulls, and land somewhere behind you. Fishing boats wave as they pass.'),
  ('Green water with a sandy bottom you can almost see. The crew argues about supper.', 'Зелена вода з піщаним дном, яке майже видно. Команда сперечається про вечерю.', 'Green water with a sandy bottom you can almost see. The crew argues about supper.'),
  ('Home water. The wind smells of smoke and drying nets when it comes from the land.', 'Домашня вода. Коли вітер віє з берега, він пахне димом і сітями, що сохнуть.', 'Home water. The wind smells of smoke and drying nets when it comes from the land.'),
  ('A busy stretch of sea. Two sails on the horizon, both minding their own business.', 'Жвавий шмат моря. На обрії два вітрила, і кожне зайняте своїм ділом.', 'A busy stretch of sea. Two sails on the horizon, both minding their own business.'),
  ('Weed floats by, then a plank, then a hat. Nobody claims the hat.', 'Повз пливуть водорості, потім дошка, потім капелюх. Капелюха ніхто не визнає своїм.', 'Weed floats by, then a plank, then a hat. Nobody claims the hat.'),
  ('No land in any direction. The waves are long, and each one takes its time.', 'Землі не видно ніде. Хвилі довгі, і кожна не поспішає.', 'No land in any direction. The waves are long, and each one takes its time.'),
  ('The outer ocean. Even the gulls have turned back.', 'Зовнішній океан. Навіть чайки вже повернули назад.', 'The outer ocean. Even the gulls have turned back.'),
  ('Blue on blue, and a ship that suddenly feels small.', 'Синє на синьому, і корабель раптом здається маленьким.', 'Blue on blue, and a ship that suddenly feels small.'),
  ('Something large breathes out on the left side, looks at you, and goes under.', 'Щось велике видихає ліворуч, дивиться на вас і пірнає.', 'Something large breathes out on the left side, looks at you, and goes under.'),
  ('The horizon goes up and down. After an hour, so does breakfast.', 'Обрій ходить угору й униз. За годину те саме робить сніданок.', 'The horizon goes up and down. After an hour, so does breakfast.'),
  ('The light goes thin here. The lamps burn, but they do not reach the water.', 'Світло тут рідшає. Лампи горять, та до води не дістають.', 'The light goes thin here. The lamps burn, but they do not reach the water.'),
  ('Black water without a ripple. The crew speaks quietly, and nobody asked them to.', 'Чорна вода без жодної брижі. Команда говорить тихо, хоч ніхто про це не просив.', 'Black water without a ripple. The crew speaks quietly, and nobody asked them to.'),
  ('It is noon. The stars are out.', 'Полудень. На небі зірки.', 'It is noon. The stars are out.'),
  ('The water runs downhill here, a little. You try not to think about it.', 'Вода тут трохи тече згори вниз. Ви намагаєтеся про це не думати.', 'The water runs downhill here, a little. You try not to think about it.'),
  ('Stones hang in the air above the waves, on chains too long to see the end of.', 'Над хвилями висить каміння на ланцюгах, яким не видно кінця.', 'Stones hang in the air above the waves, on chains too long to see the end of.'),
  ('Every map stops before this. Some with a drawing, some with an apology.', 'Усі мапи закінчуються раніше. Одні малюнком, інші вибаченням.', 'Every map stops before this. Some with a drawing, some with an apology.'),
  ('Albatross Deep', 'Глибочінь «Альбатрос»', 'Albatross Deep'),
  ('Albatross Expanse', 'Широчінь «Альбатрос»', 'Albatross Expanse'),
  ('Albatross Fetch', 'Простір «Альбатрос»', 'Albatross Fetch'),
  ('Albatross Rolls', 'Вали «Альбатрос»', 'Albatross Rolls'),
  ('Albatross Run', 'Розгін «Альбатрос»', 'Albatross Run'),
  ('Amber Expanse', 'Широчінь «Бурштин»', 'Amber Expanse'),
  ('Amber Fetch', 'Простір «Бурштин»', 'Amber Fetch'),
  ('Ambergris Deep', 'Глибочінь «Амбра»', 'Ambergris Deep'),
  ('Ambergris Expanse', 'Широчінь «Амбра»', 'Ambergris Expanse'),
  ('Ambergris Heave', 'Хвилі «Амбра»', 'Ambergris Heave'),
  ('Ambergris Run', 'Розгін «Амбра»', 'Ambergris Run'),
  ('Ambergris Swell', 'Бриж «Амбра»', 'Ambergris Swell'),
  ('Anchor Stone Race', 'Бистрина «Якірний Камінь»', 'Anchor Stone Race'),
  ('Anchor Stone Shallows', 'Мілини «Якірний Камінь»', 'Anchor Stone Shallows'),
  ('Bannerhaven Roads', 'Рейд «Гавань Прапорів»', 'Bannerhaven Roads'),
  ('Barnacle Channel', 'Протока «Морський Жолудь»', 'Barnacle Channel'),
  ('Barnacle Narrows', 'Вузина «Морський Жолудь»', 'Barnacle Narrows'),
  ('Bellquay Roads', 'Рейд «Дзвонна Пристань»', 'Bellquay Roads'),
  ('Big Auntie Race', 'Бистрина «Велика Тітонька»', 'Big Auntie Race'),
  ('Big Auntie Shallows', 'Мілини «Велика Тітонька»', 'Big Auntie Shallows'),
  ('Black Bite Fetch', 'Простір «Чорний Укус»', 'Black Bite Fetch'),
  ('Black Bite Run', 'Розгін «Чорний Укус»', 'Black Bite Run'),
  ('Blackmail Point Narrows', 'Вузина «Мис Шантажу»', 'Blackmail Point Narrows'),
  ('Black Pearl Deep', 'Глибочінь «Чорна Перлина»', 'Black Pearl Deep'),
  ('Black Pearl Expanse', 'Широчінь «Чорна Перлина»', 'Black Pearl Expanse'),
  ('Black Pearl Fetch', 'Простір «Чорна Перлина»', 'Black Pearl Fetch'),
  ('Black Pearl Rolls', 'Вали «Чорна Перлина»', 'Black Pearl Rolls'),
  ('Black Pearl Swell', 'Бриж «Чорна Перлина»', 'Black Pearl Swell'),
  ('Black Wick Gloaming', 'Сутінь «Чорний Ґніт»', 'Black Wick Gloaming'),
  ('Black Wick Gulf', 'Безодня «Чорний Ґніт»', 'Black Wick Gulf'),
  ('Black Wick Hush', 'Тиша «Чорний Ґніт»', 'Black Wick Hush'),
  ('Black Wick Murk', 'Морок «Чорний Ґніт»', 'Black Wick Murk'),
  ('Blind Compass Swell', 'Бриж «Сліпий Компас»', 'Blind Compass Swell'),
  ('Blind Fish Dark', 'Темрява «Сліпа Риба»', 'Blind Fish Dark'),
  ('Blind Fish Gloaming', 'Сутінь «Сліпа Риба»', 'Blind Fish Gloaming'),
  ('Blind Fish Hush', 'Тиша «Сліпа Риба»', 'Blind Fish Hush'),
  ('Blind Fish Murk', 'Морок «Сліпа Риба»', 'Blind Fish Murk'),
  ('Blue Hollow Banks', 'Обмілина «Синя Порожнина»', 'Blue Hollow Banks'),
  ('Blue Hollow Bight', 'Лука «Синя Порожнина»', 'Blue Hollow Bight'),
  ('Blue Hollow Deep', 'Глибочінь «Синя Порожнина»', 'Blue Hollow Deep'),
  ('Blue Shawl Banks', 'Обмілина «Синя Хустка»', 'Blue Shawl Banks'),
  ('Blue Shawl Narrows', 'Вузина «Синя Хустка»', 'Blue Shawl Narrows'),
  ('Bosun''s Deep', 'Глибочінь «Боцман»', 'Bosun''s Deep'),
  ('Bosun''s Expanse', 'Широчінь «Боцман»', 'Bosun''s Expanse'),
  ('Bosun''s Heave', 'Хвилі «Боцман»', 'Bosun''s Heave'),
  ('Bosun''s Run', 'Розгін «Боцман»', 'Bosun''s Run'),
  ('Breath Hole Banks', 'Обмілина «Віддушина»', 'Breath Hole Banks'),
  ('Breath Hole Race', 'Бистрина «Віддушина»', 'Breath Hole Race'),
  ('Brineback Channel', 'Протока «Ропна Спина»', 'Brineback Channel'),
  ('Brineback Reach', 'Плесо «Ропна Спина»', 'Brineback Reach'),
  ('Broken Chain Brink', 'Край «Порваний Ланцюг»', 'Broken Chain Brink'),
  ('Broken Chain Fall', 'Обрив «Порваний Ланцюг»', 'Broken Chain Fall'),
  ('Broken Chain Maw', 'Паща «Порваний Ланцюг»', 'Broken Chain Maw'),
  ('Broken Chain Verge', 'Межа «Порваний Ланцюг»', 'Broken Chain Verge'),
  ('Broken Mast Deep', 'Глибочінь «Зламана Щогла»', 'Broken Mast Deep'),
  ('Broken Mast Expanse', 'Широчінь «Зламана Щогла»', 'Broken Mast Expanse'),
  ('Broken Mast Fetch', 'Простір «Зламана Щогла»', 'Broken Mast Fetch'),
  ('Broken Mast Rolls', 'Вали «Зламана Щогла»', 'Broken Mast Rolls'),
  ('Broken Mast Run', 'Розгін «Зламана Щогла»', 'Broken Mast Run'),
  ('Broken Tooth Fetch', 'Простір «Зламаний Зуб»', 'Broken Tooth Fetch'),
  ('Button Banks', 'Обмілина «Ґудзик»', 'Button Banks'),
  ('Button Bight', 'Лука «Ґудзик»', 'Button Bight'),
  ('Button Narrows', 'Вузина «Ґудзик»', 'Button Narrows'),
  ('Button Reach', 'Плесо «Ґудзик»', 'Button Reach'),
  ('Button Shallows', 'Мілини «Ґудзик»', 'Button Shallows'),
  ('Cindermouth Roads', 'Рейд «Жарове Гирло»', 'Cindermouth Roads'),
  ('Cinnamon Expanse', 'Широчінь «Кориця»', 'Cinnamon Expanse'),
  ('Cinnamon Fetch', 'Простір «Кориця»', 'Cinnamon Fetch'),
  ('Cinnamon Heave', 'Хвилі «Кориця»', 'Cinnamon Heave'),
  ('Cinnamon Rolls', 'Вали «Кориця»', 'Cinnamon Rolls'),
  ('Cinnamon Run', 'Розгін «Кориця»', 'Cinnamon Run'),
  ('Clam Banks', 'Обмілина «Мушля»', 'Clam Banks'),
  ('Clam Channel', 'Протока «Мушля»', 'Clam Channel'),
  ('Clam Race', 'Бистрина «Мушля»', 'Clam Race'),
  ('Clam Reach', 'Плесо «Мушля»', 'Clam Reach'),
  ('Clam Shallows', 'Мілини «Мушля»', 'Clam Shallows'),
  ('Cold Lamp Dark', 'Темрява «Холодна Лампа»', 'Cold Lamp Dark'),
  ('Cold Lamp Gloaming', 'Сутінь «Холодна Лампа»', 'Cold Lamp Gloaming'),
  ('Cold Lamp Hush', 'Тиша «Холодна Лампа»', 'Cold Lamp Hush'),
  ('Cold Lamp Murk', 'Морок «Холодна Лампа»', 'Cold Lamp Murk'),
  ('Cold Supper Deep', 'Глибочінь «Холодна Вечеря»', 'Cold Supper Deep'),
  ('Cold Supper Expanse', 'Широчінь «Холодна Вечеря»', 'Cold Supper Expanse'),
  ('Cold Supper Fetch', 'Простір «Холодна Вечеря»', 'Cold Supper Fetch'),
  ('Cold Supper Heave', 'Хвилі «Холодна Вечеря»', 'Cold Supper Heave'),
  ('Cold Supper Run', 'Розгін «Холодна Вечеря»', 'Cold Supper Run'),
  ('Comet Run', 'Розгін «Комета»', 'Comet Run'),
  ('Cooper''s Bight', 'Лука «Бондар»', 'Cooper''s Bight'),
  ('Cooper''s Channel', 'Протока «Бондар»', 'Cooper''s Channel'),
  ('Cooper''s Narrows', 'Вузина «Бондар»', 'Cooper''s Narrows'),
  ('Cooper''s Race', 'Бистрина «Бондар»', 'Cooper''s Race'),
  ('Cooper''s Shallows', 'Мілини «Бондар»', 'Cooper''s Shallows'),
  ('Cork Bight', 'Лука «Корок»', 'Cork Bight'),
  ('Cork Channel', 'Протока «Корок»', 'Cork Channel'),
  ('Cork Race', 'Бистрина «Корок»', 'Cork Race'),
  ('Cork Reach', 'Плесо «Корок»', 'Cork Reach'),
  ('Cork Shallows', 'Мілини «Корок»', 'Cork Shallows'),
  ('Cormorant Banks', 'Обмілина «Баклан»', 'Cormorant Banks'),
  ('Cormorant Bight', 'Лука «Баклан»', 'Cormorant Bight'),
  ('Cormorant Channel', 'Протока «Баклан»', 'Cormorant Channel'),
  ('Cormorant Narrows', 'Вузина «Баклан»', 'Cormorant Narrows'),
  ('Cormorant Race', 'Бистрина «Баклан»', 'Cormorant Race'),
  ('Cracked Bell Deep', 'Глибочінь «Тріснутий Дзвін»', 'Cracked Bell Deep'),
  ('Cracked Bell Fetch', 'Простір «Тріснутий Дзвін»', 'Cracked Bell Fetch'),
  ('Cracked Bell Heave', 'Хвилі «Тріснутий Дзвін»', 'Cracked Bell Heave'),
  ('Cracked Bell Run', 'Розгін «Тріснутий Дзвін»', 'Cracked Bell Run'),
  ('Cracked Bell Swell', 'Бриж «Тріснутий Дзвін»', 'Cracked Bell Swell'),
  ('Curlew Shallows', 'Мілини «Кроншнеп»', 'Curlew Shallows'),
  ('Dead Man''s Vote Bight', 'Лука «Голос Мерця»', 'Dead Man''s Vote Bight'),
  ('Dead Man''s Vote Race', 'Бистрина «Голос Мерця»', 'Dead Man''s Vote Race'),
  ('Deep Breath Expanse', 'Широчінь «Глибокий Подих»', 'Deep Breath Expanse'),
  ('Deep Breath Fetch', 'Простір «Глибокий Подих»', 'Deep Breath Fetch'),
  ('Deep Breath Heave', 'Хвилі «Глибокий Подих»', 'Deep Breath Heave'),
  ('Deep Breath Rolls', 'Вали «Глибокий Подих»', 'Deep Breath Rolls'),
  ('Deep Breath Swell', 'Бриж «Глибокий Подих»', 'Deep Breath Swell'),
  ('Dolphin Deep', 'Глибочінь «Дельфін»', 'Dolphin Deep'),
  ('Dolphin Fetch', 'Простір «Дельфін»', 'Dolphin Fetch'),
  ('Dolphin Heave', 'Хвилі «Дельфін»', 'Dolphin Heave'),
  ('Dolphin Rolls', 'Вали «Дельфін»', 'Dolphin Rolls'),
  ('Dolphin Run', 'Розгін «Дельфін»', 'Dolphin Run'),
  ('Drifting Acre Expanse', 'Широчінь «Дрейфуюче Поле»', 'Drifting Acre Expanse'),
  ('Drifting Acre Heave', 'Хвилі «Дрейфуюче Поле»', 'Drifting Acre Heave'),
  ('Drifting Acre Swell', 'Бриж «Дрейфуюче Поле»', 'Drifting Acre Swell'),
  ('Driftwood Bight', 'Лука «Топляк»', 'Driftwood Bight'),
  ('Driftwood Channel', 'Протока «Топляк»', 'Driftwood Channel'),
  ('Driftwood Narrows', 'Вузина «Топляк»', 'Driftwood Narrows'),
  ('Driftwood Reach', 'Плесо «Топляк»', 'Driftwood Reach'),
  ('Driftwood Shallows', 'Мілини «Топляк»', 'Driftwood Shallows'),
  ('Dropped Ring Bight', 'Лука «Загублений Перстень»', 'Dropped Ring Bight'),
  ('Dropped Ring Shallows', 'Мілини «Загублений Перстень»', 'Dropped Ring Shallows'),
  ('Drowned Drum Fetch', 'Простір «Втоплений Барабан»', 'Drowned Drum Fetch'),
  ('Drowned Drum Rolls', 'Вали «Втоплений Барабан»', 'Drowned Drum Rolls'),
  ('Drowned Drum Run', 'Розгін «Втоплений Барабан»', 'Drowned Drum Run'),
  ('Drowned Sun Dark', 'Темрява «Втоплене Сонце»', 'Drowned Sun Dark'),
  ('Drowned Sun Gloaming', 'Сутінь «Втоплене Сонце»', 'Drowned Sun Gloaming'),
  ('Drowned Sun Gulf', 'Безодня «Втоплене Сонце»', 'Drowned Sun Gulf'),
  ('Drowned Sun Murk', 'Морок «Втоплене Сонце»', 'Drowned Sun Murk'),
  ('Dry Fleet Banks', 'Обмілина «Сухий Флот»', 'Dry Fleet Banks'),
  ('Dry Fleet Narrows', 'Вузина «Сухий Флот»', 'Dry Fleet Narrows'),
  ('Dustwater Roads', 'Рейд «Пилова Вода»', 'Dustwater Roads'),
  ('Eel Banks', 'Обмілина «Вугор»', 'Eel Banks'),
  ('Eel Channel', 'Протока «Вугор»', 'Eel Channel'),
  ('Eel Narrows', 'Вузина «Вугор»', 'Eel Narrows'),
  ('Eel Race', 'Бистрина «Вугор»', 'Eel Race'),
  ('Eel Shallows', 'Мілини «Вугор»', 'Eel Shallows'),
  ('Empty Cask Deep', 'Глибочінь «Порожня Бочка»', 'Empty Cask Deep'),
  ('Empty Cask Expanse', 'Широчінь «Порожня Бочка»', 'Empty Cask Expanse'),
  ('Empty Cask Fetch', 'Простір «Порожня Бочка»', 'Empty Cask Fetch'),
  ('Empty Cask Heave', 'Хвилі «Порожня Бочка»', 'Empty Cask Heave'),
  ('Empty Cask Swell', 'Бриж «Порожня Бочка»', 'Empty Cask Swell'),
  ('Falling Star Brink', 'Край «Падуча Зірка»', 'Falling Star Brink'),
  ('Falling Star Fall', 'Обрив «Падуча Зірка»', 'Falling Star Fall'),
  ('Falling Star Maw', 'Паща «Падуча Зірка»', 'Falling Star Maw'),
  ('Falling Star Plunge', 'Прірва «Падуча Зірка»', 'Falling Star Plunge'),
  ('Falling Star Verge', 'Межа «Падуча Зірка»', 'Falling Star Verge'),
  ('Far Lantern Deep', 'Глибочінь «Далекий Ліхтар»', 'Far Lantern Deep'),
  ('Far Lantern Fetch', 'Простір «Далекий Ліхтар»', 'Far Lantern Fetch'),
  ('Far Lantern Heave', 'Хвилі «Далекий Ліхтар»', 'Far Lantern Heave'),
  ('Far Lantern Run', 'Розгін «Далекий Ліхтар»', 'Far Lantern Run'),
  ('Far Lantern Swell', 'Бриж «Далекий Ліхтар»', 'Far Lantern Swell'),
  ('Ferry Bell Bight', 'Лука «Дзвін Порома»', 'Ferry Bell Bight'),
  ('Feverleaf Banks', 'Обмілина «Гарячколист»', 'Feverleaf Banks'),
  ('Feverleaf Narrows', 'Вузина «Гарячколист»', 'Feverleaf Narrows'),
  ('Feverleaf Race', 'Бистрина «Гарячколист»', 'Feverleaf Race'),
  ('Fiddler''s Banks', 'Обмілина «Скрипаль»', 'Fiddler''s Banks'),
  ('Fiddler''s Channel', 'Протока «Скрипаль»', 'Fiddler''s Channel'),
  ('Fiddler''s Narrows', 'Вузина «Скрипаль»', 'Fiddler''s Narrows'),
  ('Fiddler''s Race', 'Бистрина «Скрипаль»', 'Fiddler''s Race'),
  ('Fiddler''s Reach', 'Плесо «Скрипаль»', 'Fiddler''s Reach'),
  ('First Catch Channel', 'Протока «Перший Улов»', 'First Catch Channel'),
  ('First Catch Shallows', 'Мілини «Перший Улов»', 'First Catch Shallows'),
  ('First Day Brink', 'Край «Перший День»', 'First Day Brink'),
  ('First Day Fall', 'Обрив «Перший День»', 'First Day Fall'),
  ('First Day Plunge', 'Прірва «Перший День»', 'First Day Plunge'),
  ('First Day Verge', 'Межа «Перший День»', 'First Day Verge'),
  ('First Fang Run', 'Розгін «Перше Ікло»', 'First Fang Run'),
  ('First Step Banks', 'Обмілина «Перший Крок»', 'First Step Banks'),
  ('Fishwife''s Banks', 'Обмілина «Перекупка»', 'Fishwife''s Banks'),
  ('Fishwife''s Bight', 'Лука «Перекупка»', 'Fishwife''s Bight'),
  ('Fishwife''s Channel', 'Протока «Перекупка»', 'Fishwife''s Channel'),
  ('Fishwife''s Reach', 'Плесо «Перекупка»', 'Fishwife''s Reach'),
  ('Fishwife''s Shallows', 'Мілини «Перекупка»', 'Fishwife''s Shallows'),
  ('Fog Horn Banks', 'Обмілина «Туманний Ріг»', 'Fog Horn Banks'),
  ('Fog Horn Bight', 'Лука «Туманний Ріг»', 'Fog Horn Bight'),
  ('Fog Horn Channel', 'Протока «Туманний Ріг»', 'Fog Horn Channel'),
  ('Fog Horn Reach', 'Плесо «Туманний Ріг»', 'Fog Horn Reach'),
  ('Fog Horn Shallows', 'Мілини «Туманний Ріг»', 'Fog Horn Shallows'),
  ('Free Bench Banks', 'Обмілина «Вільна Лава»', 'Free Bench Banks'),
  ('Free Bench Reach', 'Плесо «Вільна Лава»', 'Free Bench Reach'),
  ('Frozen Beard Deep', 'Глибочінь «Замерзла Борода»', 'Frozen Beard Deep'),
  ('Frozen Beard Heave', 'Хвилі «Замерзла Борода»', 'Frozen Beard Heave'),
  ('Frozen Beard Swell', 'Бриж «Замерзла Борода»', 'Frozen Beard Swell'),
  ('Gallows Key Reach', 'Плесо «Шибеничний Острів»', 'Gallows Key Reach'),
  ('Giant''s Heel Bight', 'Лука «П''ята Велетня»', 'Giant''s Heel Bight'),
  ('Giant''s Heel Race', 'Бистрина «П''ята Велетня»', 'Giant''s Heel Race'),
  ('Giant''s Heel Shallows', 'Мілини «П''ята Велетня»', 'Giant''s Heel Shallows'),
  ('Goodwife''s Race', 'Бистрина «Господиня»', 'Goodwife''s Race'),
  ('Green Flash Deep', 'Глибочінь «Зелений Промінь»', 'Green Flash Deep'),
  ('Green Flash Expanse', 'Широчінь «Зелений Промінь»', 'Green Flash Expanse'),
  ('Green Flash Heave', 'Хвилі «Зелений Промінь»', 'Green Flash Heave'),
  ('Green Flash Run', 'Розгін «Зелений Промінь»', 'Green Flash Run'),
  ('Green Flash Swell', 'Бриж «Зелений Промінь»', 'Green Flash Swell'),
  ('Grey Goose Bight', 'Лука «Сіра Гуска»', 'Grey Goose Bight'),
  ('Grey Goose Channel', 'Протока «Сіра Гуска»', 'Grey Goose Channel'),
  ('Grey Goose Narrows', 'Вузина «Сіра Гуска»', 'Grey Goose Narrows'),
  ('Grey Goose Reach', 'Плесо «Сіра Гуска»', 'Grey Goose Reach'),
  ('Grey Goose Shallows', 'Мілини «Сіра Гуска»', 'Grey Goose Shallows'),
  ('Grey Mare Deep', 'Глибочінь «Сіра Кобила»', 'Grey Mare Deep'),
  ('Grey Mare Expanse', 'Широчінь «Сіра Кобила»', 'Grey Mare Expanse'),
  ('Grey Mare Heave', 'Хвилі «Сіра Кобила»', 'Grey Mare Heave'),
  ('Grey Mare Run', 'Розгін «Сіра Кобила»', 'Grey Mare Run'),
  ('Grey Mare Swell', 'Бриж «Сіра Кобила»', 'Grey Mare Swell'),
  ('Gull Banks', 'Обмілина «Чайка»', 'Gull Banks'),
  ('Gull Bight', 'Лука «Чайка»', 'Gull Bight'),
  ('Gull Channel', 'Протока «Чайка»', 'Gull Channel'),
  ('Gull Race', 'Бистрина «Чайка»', 'Gull Race'),
  ('Gull Shallows', 'Мілини «Чайка»', 'Gull Shallows'),
  ('Halfway Fetch', 'Простір «Півдороги»', 'Halfway Fetch'),
  ('Hammerhead Rolls', 'Вали «Молот-риба»', 'Hammerhead Rolls'),
  ('Harbour Cat Banks', 'Обмілина «Портовий Кіт»', 'Harbour Cat Banks'),
  ('Harbour Cat Bight', 'Лука «Портовий Кіт»', 'Harbour Cat Bight'),
  ('Harbour Cat Narrows', 'Вузина «Портовий Кіт»', 'Harbour Cat Narrows'),
  ('Harbour Cat Race', 'Бистрина «Портовий Кіт»', 'Harbour Cat Race'),
  ('Harbour Cat Shallows', 'Мілини «Портовий Кіт»', 'Harbour Cat Shallows'),
  ('Here Be Dragons Maw', 'Паща «Тут Живуть Дракони»', 'Here Be Dragons Maw'),
  ('Heron Banks', 'Обмілина «Чапля»', 'Heron Banks'),
  ('Heron Channel', 'Протока «Чапля»', 'Heron Channel'),
  ('Heron Narrows', 'Вузина «Чапля»', 'Heron Narrows'),
  ('Heron Race', 'Бистрина «Чапля»', 'Heron Race'),
  ('Heron Shallows', 'Мілини «Чапля»', 'Heron Shallows'),
  ('Herring Banks', 'Обмілина «Оселедець»', 'Herring Banks'),
  ('Herring Bight', 'Лука «Оселедець»', 'Herring Bight'),
  ('Herring Narrows', 'Вузина «Оселедець»', 'Herring Narrows'),
  ('Herring Race', 'Бистрина «Оселедець»', 'Herring Race'),
  ('Herring Shallows', 'Мілини «Оселедець»', 'Herring Shallows'),
  ('Homesick Deep', 'Глибочінь «Туга за Домом»', 'Homesick Deep'),
  ('Homesick Expanse', 'Широчінь «Туга за Домом»', 'Homesick Expanse'),
  ('Homesick Fetch', 'Простір «Туга за Домом»', 'Homesick Fetch'),
  ('Homesick Rolls', 'Вали «Туга за Домом»', 'Homesick Rolls'),
  ('Homesick Swell', 'Бриж «Туга за Домом»', 'Homesick Swell'),
  ('Idol Bay Race', 'Бистрина «Затока Ідола»', 'Idol Bay Race'),
  ('Idol Bay Reach', 'Плесо «Затока Ідола»', 'Idol Bay Reach'),
  ('Ink Dark', 'Темрява «Чорнило»', 'Ink Dark'),
  ('Ink Hush', 'Тиша «Чорнило»', 'Ink Hush'),
  ('Kaldhavn Roads', 'Рейд «Кальдгавн»', 'Kaldhavn Roads'),
  ('Keelgrave Banks', 'Обмілина «Могила Кілів»', 'Keelgrave Banks'),
  ('Keelgrave Narrows', 'Вузина «Могила Кілів»', 'Keelgrave Narrows'),
  ('Keeper''s Folly Channel', 'Протока «Примха Доглядача»', 'Keeper''s Folly Channel'),
  ('Keeper''s Folly Shallows', 'Мілини «Примха Доглядача»', 'Keeper''s Folly Shallows'),
  ('Kettle Floe Swell', 'Бриж «Крига-Казан»', 'Kettle Floe Swell'),
  ('Kettle Shallows', 'Мілини «Казанок»', 'Kettle Shallows'),
  ('Kiteless Rock Banks', 'Обмілина «Скеля без Змія»', 'Kiteless Rock Banks'),
  ('Kiteless Rock Shallows', 'Мілини «Скеля без Змія»', 'Kiteless Rock Shallows'),
  ('Kraken Deep', 'Глибочінь «Кракен»', 'Kraken Deep'),
  ('Kraken Fetch', 'Простір «Кракен»', 'Kraken Fetch'),
  ('Kraken Heave', 'Хвилі «Кракен»', 'Kraken Heave'),
  ('Kraken Run', 'Розгін «Кракен»', 'Kraken Run'),
  ('Kraken Swell', 'Бриж «Кракен»', 'Kraken Swell'),
  ('Lampless Dark', 'Темрява «Без Ліхтаря»', 'Lampless Dark'),
  ('Lampless Gulf', 'Безодня «Без Ліхтаря»', 'Lampless Gulf'),
  ('Lampless Hush', 'Тиша «Без Ліхтаря»', 'Lampless Hush'),
  ('Lampless Murk', 'Морок «Без Ліхтаря»', 'Lampless Murk'),
  ('Lantern Banks', 'Обмілина «Ліхтар»', 'Lantern Banks'),
  ('Lantern Channel', 'Протока «Ліхтар»', 'Lantern Channel'),
  ('Lantern Race', 'Бистрина «Ліхтар»', 'Lantern Race'),
  ('Lantern Reach', 'Плесо «Ліхтар»', 'Lantern Reach'),
  ('Lantern Shallows', 'Мілини «Ліхтар»', 'Lantern Shallows'),
  ('Last Biscuit Deep', 'Глибочінь «Останній Сухар»', 'Last Biscuit Deep'),
  ('Last Biscuit Fetch', 'Простір «Останній Сухар»', 'Last Biscuit Fetch'),
  ('Last Biscuit Rolls', 'Вали «Останній Сухар»', 'Last Biscuit Rolls'),
  ('Last Biscuit Run', 'Розгін «Останній Сухар»', 'Last Biscuit Run'),
  ('Last Biscuit Swell', 'Бриж «Останній Сухар»', 'Last Biscuit Swell'),
  ('Lastfoot Banks', 'Обмілина «Остання Стопа»', 'Lastfoot Banks'),
  ('Lastfoot Channel', 'Протока «Остання Стопа»', 'Lastfoot Channel'),
  ('Lastfoot Narrows', 'Вузина «Остання Стопа»', 'Lastfoot Narrows'),
  ('Last Gull Brink', 'Край «Остання Чайка»', 'Last Gull Brink'),
  ('Last Gull Fall', 'Обрив «Остання Чайка»', 'Last Gull Fall'),
  ('Last Gull Maw', 'Паща «Остання Чайка»', 'Last Gull Maw'),
  ('Last Gull Plunge', 'Прірва «Остання Чайка»', 'Last Gull Plunge'),
  ('Last Wharf Roads', 'Рейд «Остання Пристань»', 'Last Wharf Roads'),
  ('Limpet Banks', 'Обмілина «Морське Блюдце»', 'Limpet Banks'),
  ('Limpet Bight', 'Лука «Морське Блюдце»', 'Limpet Bight'),
  ('Limpet Channel', 'Протока «Морське Блюдце»', 'Limpet Channel'),
  ('Limpet Narrows', 'Вузина «Морське Блюдце»', 'Limpet Narrows'),
  ('Limpet Reach', 'Плесо «Морське Блюдце»', 'Limpet Reach'),
  ('Lionhaven Roads', 'Рейд «Лев''яча Гавань»', 'Lionhaven Roads'),
  ('Little Auntie Narrows', 'Вузина «Мала Тітонька»', 'Little Auntie Narrows'),
  ('Little Auntie Reach', 'Плесо «Мала Тітонька»', 'Little Auntie Reach'),
  ('Lonely Oar Deep', 'Глибочінь «Самотнє Весло»', 'Lonely Oar Deep'),
  ('Lonely Oar Expanse', 'Широчінь «Самотнє Весло»', 'Lonely Oar Expanse'),
  ('Lonely Oar Fetch', 'Простір «Самотнє Весло»', 'Lonely Oar Fetch'),
  ('Lonely Oar Run', 'Розгін «Самотнє Весло»', 'Lonely Oar Run'),
  ('Lonely Oar Swell', 'Бриж «Самотнє Весло»', 'Lonely Oar Swell'),
  ('Long Drop Plunge', 'Прірва «Довге Падіння»', 'Long Drop Plunge'),
  ('Long Night Gloaming', 'Сутінь «Довга Ніч»', 'Long Night Gloaming'),
  ('Long Stride Bight', 'Лука «Довгий Крок»', 'Long Stride Bight'),
  ('Long Stride Channel', 'Протока «Довгий Крок»', 'Long Stride Channel'),
  ('Long Supper Bight', 'Лука «Довга Вечеря»', 'Long Supper Bight'),
  ('Long Supper Narrows', 'Вузина «Довга Вечеря»', 'Long Supper Narrows'),
  ('Long Supper Race', 'Бистрина «Довга Вечеря»', 'Long Supper Race'),
  ('Long Supper Reach', 'Плесо «Довга Вечеря»', 'Long Supper Reach'),
  ('Long Supper Shallows', 'Мілини «Довга Вечеря»', 'Long Supper Shallows'),
  ('Long White Race', 'Бистрина «Довга Білизна»', 'Long White Race'),
  ('Long White Shallows', 'Мілини «Довга Білизна»', 'Long White Shallows'),
  ('Loose Stone Verge', 'Межа «Хиткий Камінь»', 'Loose Stone Verge'),
  ('Lost Letter Expanse', 'Широчінь «Загублений Лист»', 'Lost Letter Expanse'),
  ('Lost Letter Fetch', 'Простір «Загублений Лист»', 'Lost Letter Fetch'),
  ('Lost Letter Heave', 'Хвилі «Загублений Лист»', 'Lost Letter Heave'),
  ('Lost Letter Rolls', 'Вали «Загублений Лист»', 'Lost Letter Rolls'),
  ('Lost Letter Swell', 'Бриж «Загублений Лист»', 'Lost Letter Swell'),
  ('Low Candle Bight', 'Лука «Низька Свічка»', 'Low Candle Bight'),
  ('Low Candle Channel', 'Протока «Низька Свічка»', 'Low Candle Channel'),
  ('Low Candle Narrows', 'Вузина «Низька Свічка»', 'Low Candle Narrows'),
  ('Low Candle Reach', 'Плесо «Низька Свічка»', 'Low Candle Reach'),
  ('Low Candle Shallows', 'Мілини «Низька Свічка»', 'Low Candle Shallows'),
  ('Mackerel Banks', 'Обмілина «Скумбрія»', 'Mackerel Banks'),
  ('Mackerel Bight', 'Лука «Скумбрія»', 'Mackerel Bight'),
  ('Mackerel Channel', 'Протока «Скумбрія»', 'Mackerel Channel'),
  ('Mackerel Race', 'Бистрина «Скумбрія»', 'Mackerel Race'),
  ('Mackerel Shallows', 'Мілини «Скумбрія»', 'Mackerel Shallows'),
  ('Market Day Race', 'Бистрина «Базарний День»', 'Market Day Race'),
  ('Marlin Deep', 'Глибочінь «Марлін»', 'Marlin Deep'),
  ('Marlin Expanse', 'Широчінь «Марлін»', 'Marlin Expanse'),
  ('Marlin Fetch', 'Простір «Марлін»', 'Marlin Fetch'),
  ('Marlin Rolls', 'Вали «Марлін»', 'Marlin Rolls'),
  ('Marlin Swell', 'Бриж «Марлін»', 'Marlin Swell'),
  ('Marooner''s Key Race', 'Бистрина «Острів Покинутих»', 'Marooner''s Key Race'),
  ('Marooner''s Key Reach', 'Плесо «Острів Покинутих»', 'Marooner''s Key Reach'),
  ('Marooner''s Key Shallows', 'Мілини «Острів Покинутих»', 'Marooner''s Key Shallows'),
  ('Mermaid''s Comb Bight', 'Лука «Русалчин Гребінь»', 'Mermaid''s Comb Bight'),
  ('Mermaid''s Comb Channel', 'Протока «Русалчин Гребінь»', 'Mermaid''s Comb Channel'),
  ('Mermaid''s Comb Race', 'Бистрина «Русалчин Гребінь»', 'Mermaid''s Comb Race'),
  ('Mermaid''s Comb Reach', 'Плесо «Русалчин Гребінь»', 'Mermaid''s Comb Reach'),
  ('Mermaid''s Comb Shallows', 'Мілини «Русалчин Гребінь»', 'Mermaid''s Comb Shallows'),
  ('Moonpath Fetch', 'Простір «Місячна Стежка»', 'Moonpath Fetch'),
  ('Moonpath Heave', 'Хвилі «Місячна Стежка»', 'Moonpath Heave'),
  ('Moonpath Rolls', 'Вали «Місячна Стежка»', 'Moonpath Rolls'),
  ('Moonpath Run', 'Розгін «Місячна Стежка»', 'Moonpath Run'),
  ('Moonpath Swell', 'Бриж «Місячна Стежка»', 'Moonpath Swell'),
  ('Mosshithe Roads', 'Рейд «Мохова Пристань»', 'Mosshithe Roads'),
  ('Moth Dark', 'Темрява «Нічний Метелик»', 'Moth Dark'),
  ('Moth Gloaming', 'Сутінь «Нічний Метелик»', 'Moth Gloaming'),
  ('Moth Gulf', 'Безодня «Нічний Метелик»', 'Moth Gulf'),
  ('Moth Island Banks', 'Обмілина «Острів Метеликів»', 'Moth Island Banks'),
  ('Moth Island Race', 'Бистрина «Острів Метеликів»', 'Moth Island Race'),
  ('Moth Murk', 'Морок «Нічний Метелик»', 'Moth Murk'),
  ('Narwhal Deep', 'Глибочінь «Нарвал»', 'Narwhal Deep'),
  ('Narwhal Expanse', 'Широчінь «Нарвал»', 'Narwhal Expanse'),
  ('Narwhal Heave', 'Хвилі «Нарвал»', 'Narwhal Heave'),
  ('Narwhal Rolls', 'Вали «Нарвал»', 'Narwhal Rolls'),
  ('Narwhal Run', 'Розгін «Нарвал»', 'Narwhal Run'),
  ('Net-Mender''s Banks', 'Обмілина «Латальник Сітей»', 'Net-Mender''s Banks'),
  ('Net-Mender''s Bight', 'Лука «Латальник Сітей»', 'Net-Mender''s Bight'),
  ('Net-Mender''s Channel', 'Протока «Латальник Сітей»', 'Net-Mender''s Channel'),
  ('Net-Mender''s Race', 'Бистрина «Латальник Сітей»', 'Net-Mender''s Race'),
  ('Net-Mender''s Reach', 'Плесо «Латальник Сітей»', 'Net-Mender''s Reach'),
  ('Nine Days Deep', 'Глибочінь «Дев''ять Днів»', 'Nine Days Deep'),
  ('Nine Days Expanse', 'Широчінь «Дев''ять Днів»', 'Nine Days Expanse'),
  ('Nine Days Fetch', 'Простір «Дев''ять Днів»', 'Nine Days Fetch'),
  ('Nine Days Rolls', 'Вали «Дев''ять Днів»', 'Nine Days Rolls'),
  ('Nine Days Run', 'Розгін «Дев''ять Днів»', 'Nine Days Run'),
  ('Nine Oars Banks', 'Обмілина «Дев''ять Весел»', 'Nine Oars Banks'),
  ('Nine Oars Channel', 'Протока «Дев''ять Весел»', 'Nine Oars Channel'),
  ('Nine Oars Narrows', 'Вузина «Дев''ять Весел»', 'Nine Oars Narrows'),
  ('Nine Oars Race', 'Бистрина «Дев''ять Весел»', 'Nine Oars Race'),
  ('Nine Oars Reach', 'Плесо «Дев''ять Весел»', 'Nine Oars Reach'),
  ('No Echo Gloaming', 'Сутінь «Без Відлуння»', 'No Echo Gloaming'),
  ('No Echo Gulf', 'Безодня «Без Відлуння»', 'No Echo Gulf'),
  ('No Echo Hush', 'Тиша «Без Відлуння»', 'No Echo Hush'),
  ('No Echo Murk', 'Морок «Без Відлуння»', 'No Echo Murk'),
  ('North Star Deep', 'Глибочінь «Полярна Зірка»', 'North Star Deep'),
  ('North Star Expanse', 'Широчінь «Полярна Зірка»', 'North Star Expanse'),
  ('North Star Fetch', 'Простір «Полярна Зірка»', 'North Star Fetch'),
  ('North Star Rolls', 'Вали «Полярна Зірка»', 'North Star Rolls'),
  ('North Star Swell', 'Бриж «Полярна Зірка»', 'North Star Swell'),
  ('Nothing Brink', 'Край «Ніщо»', 'Nothing Brink'),
  ('Nothing Fall', 'Обрив «Ніщо»', 'Nothing Fall'),
  ('Nothing Maw', 'Паща «Ніщо»', 'Nothing Maw'),
  ('Nothing Plunge', 'Прірва «Ніщо»', 'Nothing Plunge'),
  ('Oilcan Cay Reach', 'Плесо «Острівець Маслянка»', 'Oilcan Cay Reach'),
  ('Old Boot Banks', 'Обмілина «Старий Чобіт»', 'Old Boot Banks'),
  ('Old Boot Bight', 'Лука «Старий Чобіт»', 'Old Boot Bight'),
  ('Old Boot Channel', 'Протока «Старий Чобіт»', 'Old Boot Channel'),
  ('Old Boot Race', 'Бистрина «Старий Чобіт»', 'Old Boot Race'),
  ('Old Boot Reach', 'Плесо «Старий Чобіт»', 'Old Boot Reach'),
  ('Old Captain Deep', 'Глибочінь «Старий Капітан»', 'Old Captain Deep'),
  ('Old Captain Fetch', 'Простір «Старий Капітан»', 'Old Captain Fetch'),
  ('Old Captain Heave', 'Хвилі «Старий Капітан»', 'Old Captain Heave'),
  ('Old Captain Run', 'Розгін «Старий Капітан»', 'Old Captain Run'),
  ('Old Captain Swell', 'Бриж «Старий Капітан»', 'Old Captain Swell'),
  ('Old Map Brink', 'Край «Стара Мапа»', 'Old Map Brink'),
  ('Old Map Fall', 'Обрив «Стара Мапа»', 'Old Map Fall'),
  ('Old Map Maw', 'Паща «Стара Мапа»', 'Old Map Maw'),
  ('Old Map Verge', 'Межа «Стара Мапа»', 'Old Map Verge'),
  ('Old Rope Banks', 'Обмілина «Стара Линва»', 'Old Rope Banks'),
  ('Old Rope Bight', 'Лука «Стара Линва»', 'Old Rope Bight'),
  ('Old Rope Channel', 'Протока «Стара Линва»', 'Old Rope Channel'),
  ('Old Rope Narrows', 'Вузина «Стара Линва»', 'Old Rope Narrows'),
  ('Old Rope Race', 'Бистрина «Стара Линва»', 'Old Rope Race'),
  ('Old Thunder Expanse', 'Широчінь «Старий Грім»', 'Old Thunder Expanse'),
  ('Old Thunder Run', 'Розгін «Старий Грім»', 'Old Thunder Run'),
  ('Otter Bight', 'Лука «Видра»', 'Otter Bight'),
  ('Otter Narrows', 'Вузина «Видра»', 'Otter Narrows'),
  ('Otter Reach', 'Плесо «Видра»', 'Otter Reach'),
  ('Otter Shallows', 'Мілини «Видра»', 'Otter Shallows'),
  ('Oyster Banks', 'Обмілина «Устриця»', 'Oyster Banks'),
  ('Oyster Bight', 'Лука «Устриця»', 'Oyster Bight'),
  ('Oyster Narrows', 'Вузина «Устриця»', 'Oyster Narrows'),
  ('Oyster Race', 'Бистрина «Устриця»', 'Oyster Race'),
  ('Oyster Reach', 'Плесо «Устриця»', 'Oyster Reach'),
  ('Pale Eye Dark', 'Темрява «Бліде Око»', 'Pale Eye Dark'),
  ('Pale Eye Gloaming', 'Сутінь «Бліде Око»', 'Pale Eye Gloaming'),
  ('Pale Eye Gulf', 'Безодня «Бліде Око»', 'Pale Eye Gulf'),
  ('Pale Eye Hush', 'Тиша «Бліде Око»', 'Pale Eye Hush'),
  ('Parley Rock Bight', 'Лука «Скеля Перемовин»', 'Parley Rock Bight'),
  ('Parley Rock Channel', 'Протока «Скеля Перемовин»', 'Parley Rock Channel'),
  ('Penny Narrows', 'Вузина «Мідяк»', 'Penny Narrows'),
  ('Petrel Deep', 'Глибочінь «Буревісник»', 'Petrel Deep'),
  ('Petrel Heave', 'Хвилі «Буревісник»', 'Petrel Heave'),
  ('Petrel Rolls', 'Вали «Буревісник»', 'Petrel Rolls'),
  ('Petrel Run', 'Розгін «Буревісник»', 'Petrel Run'),
  ('Petrel Swell', 'Бриж «Буревісник»', 'Petrel Swell'),
  ('Pilot''s Banks', 'Обмілина «Лоцман»', 'Pilot''s Banks'),
  ('Pilot''s Channel', 'Протока «Лоцман»', 'Pilot''s Channel'),
  ('Pilot''s Narrows', 'Вузина «Лоцман»', 'Pilot''s Narrows'),
  ('Pilot''s Race', 'Бистрина «Лоцман»', 'Pilot''s Race'),
  ('Pilot''s Shallows', 'Мілини «Лоцман»', 'Pilot''s Shallows'),
  ('Plaice Banks', 'Обмілина «Камбала»', 'Plaice Banks'),
  ('Plaice Channel', 'Протока «Камбала»', 'Plaice Channel'),
  ('Plaice Narrows', 'Вузина «Камбала»', 'Plaice Narrows'),
  ('Plaice Race', 'Бистрина «Камбала»', 'Plaice Race'),
  ('Plaice Reach', 'Плесо «Камбала»', 'Plaice Reach'),
  ('Puffin Banks', 'Обмілина «Іпатка»', 'Puffin Banks'),
  ('Quiet Friday Deep', 'Глибочінь «Тиха П''ятниця»', 'Quiet Friday Deep'),
  ('Quiet Friday Swell', 'Бриж «Тиха П''ятниця»', 'Quiet Friday Swell'),
  ('Red Buoy Narrows', 'Вузина «Червоний Буй»', 'Red Buoy Narrows'),
  ('Red Buoy Reach', 'Плесо «Червоний Буй»', 'Red Buoy Reach'),
  ('Red Dawn Deep', 'Глибочінь «Червоний Світанок»', 'Red Dawn Deep'),
  ('Red Dawn Expanse', 'Широчінь «Червоний Світанок»', 'Red Dawn Expanse'),
  ('Red Dawn Fetch', 'Простір «Червоний Світанок»', 'Red Dawn Fetch'),
  ('Red Dawn Heave', 'Хвилі «Червоний Світанок»', 'Red Dawn Heave'),
  ('Red Dawn Rolls', 'Вали «Червоний Світанок»', 'Red Dawn Rolls'),
  ('Ribcage Reef Bight', 'Лука «Риф Ребра»', 'Ribcage Reef Bight'),
  ('Ribcage Reef Reach', 'Плесо «Риф Ребра»', 'Ribcage Reef Reach'),
  ('Ribcage Reef Shallows', 'Мілини «Риф Ребра»', 'Ribcage Reef Shallows'),
  ('Rodholm Swell', 'Бриж «Прутів Острів»', 'Rodholm Swell'),
  ('Rope''s End Deep', 'Глибочінь «Кінець Линви»', 'Rope''s End Deep'),
  ('Rope''s End Fetch', 'Простір «Кінець Линви»', 'Rope''s End Fetch'),
  ('Rope''s End Heave', 'Хвилі «Кінець Линви»', 'Rope''s End Heave'),
  ('Rope''s End Run', 'Розгін «Кінець Линви»', 'Rope''s End Run'),
  ('Rope''s End Swell', 'Бриж «Кінець Линви»', 'Rope''s End Swell'),
  ('Rowan Bight', 'Лука «Горобина»', 'Rowan Bight'),
  ('Rowan Narrows', 'Вузина «Горобина»', 'Rowan Narrows'),
  ('Rowan Reach', 'Плесо «Горобина»', 'Rowan Reach'),
  ('Rowan Shallows', 'Мілини «Горобина»', 'Rowan Shallows'),
  ('Rumhollow Banks', 'Обмілина «Ромова Западина»', 'Rumhollow Banks'),
  ('Rumhollow Reach', 'Плесо «Ромова Западина»', 'Rumhollow Reach'),
  ('Saltcellar Channel', 'Протока «Сільничка»', 'Saltcellar Channel'),
  ('Saltcellar Reach', 'Плесо «Сільничка»', 'Saltcellar Reach'),
  ('Saltlick Banks', 'Обмілина «Солонець»', 'Saltlick Banks'),
  ('Salt Prayer Expanse', 'Широчінь «Солона Молитва»', 'Salt Prayer Expanse'),
  ('Salt Prayer Fetch', 'Простір «Солона Молитва»', 'Salt Prayer Fetch'),
  ('Salt Prayer Heave', 'Хвилі «Солона Молитва»', 'Salt Prayer Heave'),
  ('Salt Prayer Rolls', 'Вали «Солона Молитва»', 'Salt Prayer Rolls'),
  ('Salt Prayer Swell', 'Бриж «Солона Молитва»', 'Salt Prayer Swell'),
  ('Sandpiper Banks', 'Обмілина «Кулик»', 'Sandpiper Banks'),
  ('Sandpiper Channel', 'Протока «Кулик»', 'Sandpiper Channel'),
  ('Sandpiper Narrows', 'Вузина «Кулик»', 'Sandpiper Narrows'),
  ('Sandpiper Race', 'Бистрина «Кулик»', 'Sandpiper Race'),
  ('Sandpiper Reach', 'Плесо «Кулик»', 'Sandpiper Reach'),
  ('Sea Cow Deep', 'Глибочінь «Морська Корова»', 'Sea Cow Deep'),
  ('Sea Cow Heave', 'Хвилі «Морська Корова»', 'Sea Cow Heave'),
  ('Sea Cow Swell', 'Бриж «Морська Корова»', 'Sea Cow Swell'),
  ('Seal Parliament Bight', 'Лука «Тюленячий Парламент»', 'Seal Parliament Bight'),
  ('Seal Parliament Heave', 'Хвилі «Тюленячий Парламент»', 'Seal Parliament Heave'),
  ('Second Step Bight', 'Лука «Другий Крок»', 'Second Step Bight'),
  ('Seven Knots Banks', 'Обмілина «Сім Вузлів»', 'Seven Knots Banks'),
  ('Seven Knots Bight', 'Лука «Сім Вузлів»', 'Seven Knots Bight'),
  ('Seven Knots Channel', 'Протока «Сім Вузлів»', 'Seven Knots Channel'),
  ('Seven Knots Narrows', 'Вузина «Сім Вузлів»', 'Seven Knots Narrows'),
  ('Seven Knots Reach', 'Плесо «Сім Вузлів»', 'Seven Knots Reach'),
  ('Ship''s Bread Race', 'Бистрина «Корабельний Хліб»', 'Ship''s Bread Race'),
  ('Shrimp Bight', 'Лука «Креветка»', 'Shrimp Bight'),
  ('Shrimp Channel', 'Протока «Креветка»', 'Shrimp Channel'),
  ('Shrimp Narrows', 'Вузина «Креветка»', 'Shrimp Narrows'),
  ('Shrimp Race', 'Бистрина «Креветка»', 'Shrimp Race'),
  ('Shrimp Shallows', 'Мілини «Креветка»', 'Shrimp Shallows'),
  ('Silver Whale Heave', 'Хвилі «Срібний Кит»', 'Silver Whale Heave'),
  ('Silver Whale Run', 'Розгін «Срібний Кит»', 'Silver Whale Run'),
  ('Skua Deep', 'Глибочінь «Поморник»', 'Skua Deep'),
  ('Skua Fetch', 'Простір «Поморник»', 'Skua Fetch'),
  ('Skua Heave', 'Хвилі «Поморник»', 'Skua Heave'),
  ('Skua Run', 'Розгін «Поморник»', 'Skua Run'),
  ('Skua Swell', 'Бриж «Поморник»', 'Skua Swell'),
  ('Sleeping Eel Dark', 'Темрява «Сонний Вугор»', 'Sleeping Eel Dark'),
  ('Sleeping Eel Gulf', 'Безодня «Сонний Вугор»', 'Sleeping Eel Gulf'),
  ('Sleeping Eel Hush', 'Тиша «Сонний Вугор»', 'Sleeping Eel Hush'),
  ('Sleeping Eel Murk', 'Морок «Сонний Вугор»', 'Sleeping Eel Murk'),
  ('Sleepless Deep', 'Глибочінь «Безсоння»', 'Sleepless Deep'),
  ('Sleepless Expanse', 'Широчінь «Безсоння»', 'Sleepless Expanse'),
  ('Sleepless Fetch', 'Простір «Безсоння»', 'Sleepless Fetch'),
  ('Sleepless Heave', 'Хвилі «Безсоння»', 'Sleepless Heave'),
  ('Sleepless Swell', 'Бриж «Безсоння»', 'Sleepless Swell'),
  ('Slow Floe Deep', 'Глибочінь «Повільна Крига»', 'Slow Floe Deep'),
  ('Slow Floe Run', 'Розгін «Повільна Крига»', 'Slow Floe Run'),
  ('Smoked Fish Banks', 'Обмілина «Копчена Риба»', 'Smoked Fish Banks'),
  ('Smoked Fish Channel', 'Протока «Копчена Риба»', 'Smoked Fish Channel'),
  ('Smoked Fish Narrows', 'Вузина «Копчена Риба»', 'Smoked Fish Narrows'),
  ('Smoked Fish Race', 'Бистрина «Копчена Риба»', 'Smoked Fish Race'),
  ('Smoked Fish Reach', 'Плесо «Копчена Риба»', 'Smoked Fish Reach'),
  ('Smuggler''s Yawn Narrows', 'Вузина «Позіх Контрабандиста»', 'Smuggler''s Yawn Narrows'),
  ('Snuffed Light Channel', 'Протока «Згасле Світло»', 'Snuffed Light Channel'),
  ('Snuffed Light Shallows', 'Мілини «Згасле Світло»', 'Snuffed Light Shallows'),
  ('Squawk Cay Banks', 'Обмілина «Острівець Крику»', 'Squawk Cay Banks'),
  ('Squawk Cay Reach', 'Плесо «Острівець Крику»', 'Squawk Cay Reach'),
  ('Squawk Cay Shallows', 'Мілини «Острівець Крику»', 'Squawk Cay Shallows'),
  ('Starfish Bight', 'Лука «Морська Зірка»', 'Starfish Bight'),
  ('Starfish Channel', 'Протока «Морська Зірка»', 'Starfish Channel'),
  ('Starfish Narrows', 'Вузина «Морська Зірка»', 'Starfish Narrows'),
  ('Starfish Reach', 'Плесо «Морська Зірка»', 'Starfish Reach'),
  ('Starfish Shallows', 'Мілини «Морська Зірка»', 'Starfish Shallows'),
  ('Storm Glass Deep', 'Глибочінь «Штормове Скло»', 'Storm Glass Deep'),
  ('Storm Glass Expanse', 'Широчінь «Штормове Скло»', 'Storm Glass Expanse'),
  ('Storm Glass Fetch', 'Простір «Штормове Скло»', 'Storm Glass Fetch'),
  ('Storm Glass Rolls', 'Вали «Штормове Скло»', 'Storm Glass Rolls'),
  ('Storm Glass Run', 'Розгін «Штормове Скло»', 'Storm Glass Run'),
  ('Stumble Channel', 'Протока «Спотик»', 'Stumble Channel'),
  ('Sunken Crown Deep', 'Глибочінь «Затонула Корона»', 'Sunken Crown Deep'),
  ('Sunken Crown Expanse', 'Широчінь «Затонула Корона»', 'Sunken Crown Expanse'),
  ('Sunken Crown Heave', 'Хвилі «Затонула Корона»', 'Sunken Crown Heave'),
  ('Sunken Crown Rolls', 'Вали «Затонула Корона»', 'Sunken Crown Rolls'),
  ('Sunken Crown Swell', 'Бриж «Затонула Корона»', 'Sunken Crown Swell'),
  ('Swordfish Expanse', 'Широчінь «Меч-риба»', 'Swordfish Expanse'),
  ('Swordfish Fetch', 'Простір «Меч-риба»', 'Swordfish Fetch'),
  ('Swordfish Heave', 'Хвилі «Меч-риба»', 'Swordfish Heave'),
  ('Swordfish Rolls', 'Вали «Меч-риба»', 'Swordfish Rolls'),
  ('Swordfish Run', 'Розгін «Меч-риба»', 'Swordfish Run'),
  ('Talking Shore Channel', 'Протока «Балакучий Берег»', 'Talking Shore Channel'),
  ('Talking Shore Race', 'Бистрина «Балакучий Берег»', 'Talking Shore Race'),
  ('Tallow Head Bight', 'Лука «Лоєва Голова»', 'Tallow Head Bight'),
  ('Tanglefoot Bight', 'Лука «Плутаниця»', 'Tanglefoot Bight'),
  ('Tar Barrel Banks', 'Обмілина «Діжка Смоли»', 'Tar Barrel Banks'),
  ('Tar Barrel Bight', 'Лука «Діжка Смоли»', 'Tar Barrel Bight'),
  ('Tar Barrel Channel', 'Протока «Діжка Смоли»', 'Tar Barrel Channel'),
  ('Tar Barrel Narrows', 'Вузина «Діжка Смоли»', 'Tar Barrel Narrows'),
  ('Tar Barrel Shallows', 'Мілини «Діжка Смоли»', 'Tar Barrel Shallows'),
  ('Tern Bight', 'Лука «Крячок»', 'Tern Bight'),
  ('Tern Channel', 'Протока «Крячок»', 'Tern Channel'),
  ('Tern Narrows', 'Вузина «Крячок»', 'Tern Narrows'),
  ('Tern Reach', 'Плесо «Крячок»', 'Tern Reach'),
  ('Tern Shallows', 'Мілини «Крячок»', 'Tern Shallows'),
  ('Thimble Banks', 'Обмілина «Наперсток»', 'Thimble Banks'),
  ('Thimble Narrows', 'Вузина «Наперсток»', 'Thimble Narrows'),
  ('Thimble Reach', 'Плесо «Наперсток»', 'Thimble Reach'),
  ('Thin Ice Expanse', 'Широчінь «Тонка Крига»', 'Thin Ice Expanse'),
  ('Thin Ice Run', 'Розгін «Тонка Крига»', 'Thin Ice Run'),
  ('Thin Ice Swell', 'Бриж «Тонка Крига»', 'Thin Ice Swell'),
  ('Thirst Bight', 'Лука «Спрага»', 'Thirst Bight'),
  ('Thirst Narrows', 'Вузина «Спрага»', 'Thirst Narrows'),
  ('Thirst Reach', 'Плесо «Спрага»', 'Thirst Reach'),
  ('Thunderhead Deep', 'Глибочінь «Грозова Хмара»', 'Thunderhead Deep'),
  ('Thunderhead Fetch', 'Простір «Грозова Хмара»', 'Thunderhead Fetch'),
  ('Thunderhead Heave', 'Хвилі «Грозова Хмара»', 'Thunderhead Heave'),
  ('Thunderhead Run', 'Розгін «Грозова Хмара»', 'Thunderhead Run'),
  ('Thunderhead Swell', 'Бриж «Грозова Хмара»', 'Thunderhead Swell'),
  ('Thunder Molar Fetch', 'Простір «Громовий Моляр»', 'Thunder Molar Fetch'),
  ('Thunder Stair Brink', 'Край «Громові Сходи»', 'Thunder Stair Brink'),
  ('Thunder Stair Fall', 'Обрив «Громові Сходи»', 'Thunder Stair Fall'),
  ('Thunder Stair Plunge', 'Прірва «Громові Сходи»', 'Thunder Stair Plunge'),
  ('Thunder Stair Verge', 'Межа «Громові Сходи»', 'Thunder Stair Verge'),
  ('Titan''s Step Verge', 'Межа «Крок Титана»', 'Titan''s Step Verge'),
  ('Toe Rock Narrows', 'Вузина «Скеля-Палець»', 'Toe Rock Narrows'),
  ('Torn Flag Expanse', 'Широчінь «Порваний Прапор»', 'Torn Flag Expanse'),
  ('Torn Flag Fetch', 'Простір «Порваний Прапор»', 'Torn Flag Fetch'),
  ('Torn Flag Heave', 'Хвилі «Порваний Прапор»', 'Torn Flag Heave'),
  ('Torn Flag Run', 'Розгін «Порваний Прапор»', 'Torn Flag Run'),
  ('Torn Flag Swell', 'Бриж «Порваний Прапор»', 'Torn Flag Swell'),
  ('Torn Sky Brink', 'Край «Порване Небо»', 'Torn Sky Brink'),
  ('Torn Sky Plunge', 'Прірва «Порване Небо»', 'Torn Sky Plunge'),
  ('Tortoise Expanse', 'Широчінь «Черепаха»', 'Tortoise Expanse'),
  ('Tortoise Fetch', 'Простір «Черепаха»', 'Tortoise Fetch'),
  ('Tortoise Heave', 'Хвилі «Черепаха»', 'Tortoise Heave'),
  ('Tortoise Rolls', 'Вали «Черепаха»', 'Tortoise Rolls'),
  ('Tortoise Swell', 'Бриж «Черепаха»', 'Tortoise Swell'),
  ('Turning Tide Deep', 'Глибочінь «Зворотний Приплив»', 'Turning Tide Deep'),
  ('Turning Tide Expanse', 'Широчінь «Зворотний Приплив»', 'Turning Tide Expanse'),
  ('Turning Tide Fetch', 'Простір «Зворотний Приплив»', 'Turning Tide Fetch'),
  ('Turning Tide Rolls', 'Вали «Зворотний Приплив»', 'Turning Tide Rolls'),
  ('Turning Tide Run', 'Розгін «Зворотний Приплив»', 'Turning Tide Run'),
  ('Two Brothers Bight', 'Лука «Два Брати»', 'Two Brothers Bight'),
  ('Two Brothers Channel', 'Протока «Два Брати»', 'Two Brothers Channel'),
  ('Two Brothers Narrows', 'Вузина «Два Брати»', 'Two Brothers Narrows'),
  ('Two Brothers Reach', 'Плесо «Два Брати»', 'Two Brothers Reach'),
  ('Two Brothers Shallows', 'Мілини «Два Брати»', 'Two Brothers Shallows'),
  ('Under-Choir Dark', 'Темрява «Підводний Хор»', 'Under-Choir Dark'),
  ('Under-Choir Gloaming', 'Сутінь «Підводний Хор»', 'Under-Choir Gloaming'),
  ('Under-Choir Gulf', 'Безодня «Підводний Хор»', 'Under-Choir Gulf'),
  ('Under-Choir Hush', 'Тиша «Підводний Хор»', 'Under-Choir Hush'),
  ('Unfinished Verge', 'Межа «Недороблене»', 'Unfinished Verge'),
  ('Upside-Down Maw', 'Паща «Догори Дриґом»', 'Upside-Down Maw'),
  ('Upside-Down Plunge', 'Прірва «Догори Дриґом»', 'Upside-Down Plunge'),
  ('Upside-Down Verge', 'Межа «Догори Дриґом»', 'Upside-Down Verge'),
  ('Varrow Landing Roads', 'Рейд «Варровська Пристань»', 'Varrow Landing Roads'),
  ('Wailing Fang Deep', 'Глибочінь «Ікло Плачу»', 'Wailing Fang Deep'),
  ('Wailing Fang Fetch', 'Простір «Ікло Плачу»', 'Wailing Fang Fetch'),
  ('Wailing Fang Swell', 'Бриж «Ікло Плачу»', 'Wailing Fang Swell'),
  ('Weathercock Bight', 'Лука «Флюгер»', 'Weathercock Bight'),
  ('Weathercock Race', 'Бистрина «Флюгер»', 'Weathercock Race'),
  ('Weathercock Reach', 'Плесо «Флюгер»', 'Weathercock Reach'),
  ('Weeping Sail Swell', 'Бриж «Заплакане Вітрило»', 'Weeping Sail Swell'),
  ('Wet Gum Channel', 'Протока «Мокрі Ясна»', 'Wet Gum Channel'),
  ('Wet Sleeve Shallows', 'Мілини «Мокрий Рукав»', 'Wet Sleeve Shallows'),
  ('Whalebone Deep', 'Глибочінь «Китова Кістка»', 'Whalebone Deep'),
  ('Whalebone Expanse', 'Широчінь «Китова Кістка»', 'Whalebone Expanse'),
  ('Whalebone Heave', 'Хвилі «Китова Кістка»', 'Whalebone Heave'),
  ('Whalebone Rolls', 'Вали «Китова Кістка»', 'Whalebone Rolls'),
  ('Whalebone Swell', 'Бриж «Китова Кістка»', 'Whalebone Swell'),
  ('Whisper Dark', 'Темрява «Шепіт»', 'Whisper Dark'),
  ('Whisper Gloaming', 'Сутінь «Шепіт»', 'Whisper Gloaming'),
  ('Whisper Gulf', 'Безодня «Шепіт»', 'Whisper Gulf'),
  ('Whisper Hush', 'Тиша «Шепіт»', 'Whisper Hush'),
  ('Whistle Bight', 'Лука «Свисток»', 'Whistle Bight'),
  ('Whistle Channel', 'Протока «Свисток»', 'Whistle Channel'),
  ('Whistle Narrows', 'Вузина «Свисток»', 'Whistle Narrows'),
  ('Whistle Reach', 'Плесо «Свисток»', 'Whistle Reach'),
  ('Whistle Shallows', 'Мілини «Свисток»', 'Whistle Shallows'),
  ('White Horses Expanse', 'Широчінь «Білі Коні»', 'White Horses Expanse'),
  ('White Horses Heave', 'Хвилі «Білі Коні»', 'White Horses Heave'),
  ('White Horses Rolls', 'Вали «Білі Коні»', 'White Horses Rolls'),
  ('Whitepan Channel', 'Протока «Біла Сковорода»', 'Whitepan Channel'),
  ('Widow''s Banks', 'Обмілина «Вдова»', 'Widow''s Banks'),
  ('Widow''s Bight', 'Лука «Вдова»', 'Widow''s Bight'),
  ('Widow''s Narrows', 'Вузина «Вдова»', 'Widow''s Narrows'),
  ('Widow''s Reach', 'Плесо «Вдова»', 'Widow''s Reach'),
  ('Widow''s Shallows', 'Мілини «Вдова»', 'Widow''s Shallows')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
