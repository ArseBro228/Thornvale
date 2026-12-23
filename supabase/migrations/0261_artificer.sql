-- v0.35.1 "The Artificer": the tenth class.
--   Pressure   0 to 10, +1 a turn and +1 with every skill. Every point makes machines and mixtures stronger; at the top the boiler
--              bursts, over the foe and over the hero. Defending lets 2 out, "Vent the Boiler" all of it in one blow.
--   machines   creatures of a skill with fx.machine. The same skill again adds a part. A Siegewright's stay until they are destroyed.
--   mixtures   a Flaskmaster throws two of four reagents together: ten mixtures, one vial fills up every turn.
--   kit        skills (scope 'kit') every hero of the class (or subclass) has, in no slot: the vent and the mixtures.
-- New keys in skills.fx: machine: 1, fuse: 1, fit: 1, work: 1, scrap: x, all: 1, steam: n, cool: n, brew: n, wind: n, burst: 1, vent: 1, mix: 'eh'.
-- New keys on the mechanic (h_state.cm): v {e, h, b, q} (vials), mx [mixtures thrown in this fight]. On a pet: part, p1, h1.
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/artificer.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A tenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''mimic''::text%' and pg_get_constraintdef(oid) not like '%''artificer''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''mimic''::text', '''mimic''::text, ''artificer''::text'));
  end loop;
end $$;
alter table public.skills drop constraint if exists skills_scope_check;
alter table public.skills add constraint skills_scope_check check (scope in ('universal', 'class', 'subclass', 'classless', 'wanderer', 'role', 'echo', 'kit'));
create index if not exists skills_kit on public.skills (class) where scope = 'kit';
alter table public.characters add column if not exists mixes text[] not null default '{}';   -- mixtures a Flaskmaster has found

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('siegewright', 'artificer', 'Siegewright', 'Machines', 'Your machines stay until somebody breaks them, and every part you add makes them stronger. Pressure drives all of them. Keep it high, and let the steam out before the boiler decides for you.', '{"dmg_pct":0.14,"def_pct":0.06,"pet":0.1}', 19),
('flaskmaster', 'artificer', 'Flaskmaster', 'Mixtures', 'Four reagents hang from your belt. Throw any two of them together: ten mixtures wait to be found, and one empty vial fills up again every turn. Pressure makes all of them stronger.', '{"dmg_pct":0.06,"mregen":0.01,"tenacity":0.06}', 20)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('turretmaster', 'artificer', 'Turretmaster', 'One turret is company. Three are an argument.', 1, 'siegewright'),
('ironclad', 'artificer', 'Ironclad', 'The best machine is the one you are standing in.', 2, 'siegewright'),
('clockmaker', 'artificer', 'Clockmaker', 'Small wheels, wound tight. Everything comes round again, and sooner than it should.', 3, 'siegewright'),
('saboteur', 'artificer', 'Saboteur', 'You build things so that they come apart. Preferably next to somebody.', 4, 'siegewright'),
('boilermaker', 'artificer', 'Boilermaker', 'Everyone else is afraid of the red part of the dial. You painted it.', 5, 'siegewright'),
('bombardier', 'artificer', 'Bombardier', 'If it is worth doing, it is worth doing from over there, with a bang.', 1, 'flaskmaster'),
('distiller', 'artificer', 'Distiller', 'Clear, strong and good for you. The whole party swears by it, and some of them at it.', 2, 'flaskmaster'),
('mutagenist', 'artificer', 'Mutagenist', 'You drink your own work. It has been going very well. It has been going out through the sleeves.', 3, 'flaskmaster'),
('smokemaker', 'artificer', 'Smokemaker', 'They cannot hit what they cannot see, and they cannot shout with a mouth full of smoke.', 4, 'flaskmaster'),
('gilder', 'artificer', 'Gilder', 'Lead into gold took years. Foes into gold was an accident, and it pays better.', 5, 'flaskmaster')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (69)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('bolt_turret', 'artificer', 'Bolt Turret', 'Three legs and one opinion. Bolt Turret works for you and strikes every turn. Use it again to add a part.', 1, 4, 1, 'class', null, 'support', 10, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 6, false, 0, 0, 1, 'physical', 'Bolt Turret', false, null, 0, 0, null, '{"machine":1}'),
('glowing_rivet', 'artificer', 'Glowing Rivet', 'It was still hot when you loaded it. 130% fire damage. Then 25% more every turn for 3 turns.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.25, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('folding_wall', 'artificer', 'Folding Wall', 'It was a door once. It still does not like visitors. Folding Wall works for you and strikes every turn. Use it again to add a part. You gain a shield of 8% of max HP.', 10, 6, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.15, 6, false, 0, 0.08, 1, 'physical', 'Folding Wall', false, null, 0, 0, null, '{"machine":1}'),
('pull_the_lever', 'artificer', 'Pull the Lever', 'Everybody says do not. Nobody says why. 200% damage. +2 Pressure.', 15, 6, 15, 'class', null, 'physical', 26, 1142, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"steam":2}'),
('oil_everything', 'artificer', 'Oil Everything', 'Including the parts that were fine. You recover 8% of mana. You hit 20% harder for 3 turns. Every machine of yours strikes at once.', 22, 7, 22, 'class', null, 'support', 30, 2108, false, 0, 1, false, false, 0, 0.08, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.2, 3, null, '{"work":1}'),
('hail_of_bolts', 'artificer', 'Hail of Bolts', 'You turned the handle. You kept turning it. 6 hits of 62%.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 0.62, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('emergency_valve', 'artificer', 'Emergency Valve', 'The one part you always build first. You gain a shield of 30% of max HP. -4 Pressure.', 38, 9, 38, 'class', null, 'support', 45, 5055, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 2, 'physical', null, false, null, 0, 0, null, '{"cool":4}'),
('lightning_coil', 'artificer', 'Lightning Coil', 'It hums. It hums louder when you walk away. Lightning Coil works for you and strikes every turn with lightning. Use it again to add a part.', 45, 7, 47, 'class', null, 'support', 60, 7000, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.75, 6, false, 0, 0, 2, 'lightning', 'Lightning Coil', false, null, 0, 0, null, '{"machine":1}'),
('past_the_last_number', 'artificer', 'Past the Last Number', 'The needle is not supposed to do that. 340% lightning damage. +3 Pressure.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 3.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{"steam":3}'),
('the_grand_contraption', 'artificer', 'The Grand Contraption', 'Nobody asked what it does. You would have had to lie. 220% damage. Grand Contraption works for you and strikes every turn. Use it again to add a part.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 1.2, 6, false, 0, 0, 2, 'physical', 'Grand Contraption', false, null, 0, 0, null, '{"machine":1}'),
('battering_ram', 'artificer', 'Battering Ram', 'You push it once. After that, stay out of its way. 110% damage. Battering Ram works for you and strikes every turn. Use it again to add a part.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 6, false, 0, 0, 1, 'physical', 'Battering Ram', false, null, 0, 0, 'siegewright', '{"machine":1}'),
('spare_parts', 'artificer', 'Spare Parts', 'You knew this box would be good for something. You gain a shield of 10% of max HP. Every machine of yours gets a part and is repaired.', 13, 6, 73, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.1, 1, 'physical', null, false, null, 0, 0, 'siegewright', '{"fit":1}'),
('double_shift', 'artificer', 'Double Shift', 'Nobody asked the turret. 100% damage. Every machine of yours strikes at once.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'siegewright', '{"work":1}'),
('noble_sacrifice', 'artificer', 'Noble Sacrifice', 'Some machines retire. This one will not. 170% fire damage. Blows up your best machine: +60% for each of its parts.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, 'siegewright', '{"scrap":0.6}'),
('shake_well', 'artificer', 'Shake Well', 'The label says so. You wrote the label. You get +10% critical hit chance for 3 turns. 3 vials fill up, the emptiest first.', 10, 6, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.1, 3, 'flaskmaster', '{"brew":3}'),
('rag_and_bottle', 'artificer', 'Rag and Bottle', 'Not every recipe is in the book. 140% fire damage. Then 30% more every turn for 3 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, 'flaskmaster', '{}'),
('taste_it_first', 'artificer', 'Taste It First', 'Somebody has to. You heal 14% of max HP. You hit 15% harder for 3 turns.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'atk', 0.15, 3, 'flaskmaster', '{}'),
('the_whole_shelf', 'artificer', 'The Whole Shelf', 'You will sort it later. 4 hits of 58% poison. 2 vials fill up, the emptiest first.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 0.58, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, 'flaskmaster', '{"brew":2}'),
('repeater', null, 'Repeater', 'It does not aim. It does not need to. Repeater works for you and strikes every turn. Use it again to add a part.', 20, 5, 120, 'subclass', 'turretmaster', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.68, 6, false, 0, 0, 1, 'physical', 'Repeater', false, null, 0, 0, null, '{"machine":1}'),
('range_finder', null, 'Range Finder', 'You lick a finger, hold it up, and write down a number. 150% damage. The foe takes 12% more damage for 3 turns.', 26, 6, 126, 'subclass', 'turretmaster', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"mark":[0.12,3],"opens":"marked"}'),
('crossfire', null, 'Crossfire', 'The left one first. Then the other left one. 3 hits of 60%. Every machine of yours strikes at once.', 33, 7, 133, 'subclass', 'turretmaster', 'physical', 46, 4034, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"work":1}'),
('siege_ballista', null, 'Siege Ballista', 'It was built for castles. There is no castle here. Pity. 190% damage. Siege Ballista works for you and strikes every turn. Use it again to add a part.', 40, 9, 140, 'subclass', 'turretmaster', 'physical', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 1.15, 6, false, 0, 0, 2, 'physical', 'Siege Ballista', false, null, 0, 0, null, '{"machine":1}'),
('bolt_yourself_in', null, 'Bolt Yourself In', 'It weighs more than you do. You have stopped arguing. You gain a shield of 28% of max HP. You get +10% to every resistance for 3 turns. +1 Pressure.', 20, 5, 120, 'subclass', 'ironclad', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.28, 1, 'physical', null, false, 'ward', 0.1, 3, null, '{"steam":1}'),
('piston_fist', null, 'Piston Fist', 'A short arm and a long hiss. 190% damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'ironclad', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('walking_fortress', null, 'Walking Fortress', 'You do not step. You arrive. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.', 33, 7, 133, 'subclass', 'ironclad', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.25, 1, 'physical', null, false, null, 0, 0, null, '{"counter":1}'),
('doors_open_inward', null, 'Doors Open Inward', 'You are not going around. 300% damage. You gain a shield of 30% of max HP. +2 Pressure.', 40, 9, 140, 'subclass', 'ironclad', 'physical', 65, 5488, true, 3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 2, 'physical', null, false, null, 0, 0, null, '{"steam":2}'),
('tin_soldiers', null, 'Tin Soldiers', 'Six of them. One walks in circles, and nobody has the heart to fix him. Tin Soldiers work for you and strike every turn. Use it again to add a part.', 20, 5, 120, 'subclass', 'clockmaker', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 6, false, 0, 0, 1, 'physical', 'Tin Soldiers', false, null, 0, 0, null, '{"machine":1}'),
('wind_it_again', null, 'Wind It Again', 'Click, click, click. You recover 8% of mana. Your other skills are ready 2 turns sooner.', 26, 6, 126, 'subclass', 'clockmaker', 'support', 34, 2755, false, 0, 1, false, false, 0, 0.08, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"wind":2}'),
('cuckoo', null, 'Cuckoo', 'It comes out on the hour. It is always the hour. 180% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'clockmaker', 'physical', 46, 4034, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('midnight', null, 'Midnight', 'Twelve times. You may count. 12 hits of 30%. Your other skills are ready 1 turn sooner.', 40, 9, 140, 'subclass', 'clockmaker', 'physical', 65, 5488, true, 0.3, 12, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"wind":1}'),
('powder_keg', null, 'Powder Keg', 'It says Flour on the side. Powder Keg works for you and strikes every turn with fire. Use it again to add a part. It counts as 2 parts more when it is blown up.', 20, 5, 120, 'subclass', 'saboteur', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 6, false, 0, 0, 1, 'fire', 'Powder Keg', false, null, 0, 0, null, '{"machine":1,"fuse":1}'),
('loose_screw', null, 'Loose Screw', 'You only took one. It was a good one. 150% damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 1 turn.', 26, 6, 126, 'subclass', 'saboteur', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"seal":1}'),
('cut_the_rope', null, 'Cut the Rope', 'It was holding something up. 160% fire damage. Blows up your best machine: +80% for each of its parts.', 33, 7, 133, 'subclass', 'saboteur', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"scrap":0.8}'),
('everything_must_go', null, 'Everything Must Go', 'You count to three. You skip two. 180% fire damage. Blows up every machine of yours: +70% for each part of each of them.', 40, 9, 140, 'subclass', 'saboteur', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"scrap":0.7,"all":1}'),
('stoke', null, 'Stoke', 'It can take more. It said so. You heal 12% of max HP. You hit 15% harder for 3 turns. +3 Pressure.', 20, 5, 120, 'subclass', 'boilermaker', 'support', 22, 1810, false, 0, 1, false, false, 0.12, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.15, 3, null, '{"steam":3}'),
('belly_burner', null, 'Belly Burner', 'You open the little door and point it at them. 150% fire damage. Then 40% more every turn for 3 turns. +1 Pressure.', 26, 6, 126, 'subclass', 'boilermaker', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"steam":1}'),
('sit_on_the_valve', null, 'Sit on the Valve', 'It wants out. You are heavier. You gain a shield of 35% of max HP. +3 Pressure.', 33, 7, 133, 'subclass', 'boilermaker', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 1, 'fire', null, false, null, 0, 0, null, '{"steam":3}'),
('let_it_blow', null, 'Let It Blow', 'You put your fingers in your ears. Nobody else knew to. 160% fire damage. The boiler bursts at once, whatever the dial says.', 40, 9, 140, 'subclass', 'boilermaker', 'physical', 65, 5488, true, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"burst":1}'),
('short_fuse', null, 'Short Fuse', 'You throw it a little early. This time. 180% fire damage. +1 Pressure.', 20, 5, 120, 'subclass', 'bombardier', 'physical', 22, 1810, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"steam":1}'),
('bigger_bottle', null, 'Bigger Bottle', 'The idea came to you in the night. You hit 20% harder for 3 turns. 2 vials fill up, the emptiest first.', 26, 6, 126, 'subclass', 'bombardier', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.2, 3, null, '{"brew":2}'),
('carpet_of_fire', null, 'Carpet of Fire', 'It does not go with the curtains. It goes with the curtains now. 3 hits of 85% fire. +1 Pressure.', 33, 7, 133, 'subclass', 'bombardier', 'physical', 46, 4034, false, 0.85, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"steam":1}'),
('the_last_bottle', null, 'The Last Bottle', 'You kept it for a special day. 350% fire damage. +3 Pressure.', 40, 9, 140, 'subclass', 'bombardier', 'physical', 65, 5488, true, 3.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"steam":3}'),
('house_spirit', null, 'House Spirit', 'Forty percent. It does not say of what. You and your party heal 15% of max HP.', 20, 5, 120, 'subclass', 'distiller', 'support', 22, 1810, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('second_run', null, 'Second Run', 'The first one was for the drains. You recover 10% of mana. 4 vials fill up, the emptiest first.', 26, 6, 126, 'subclass', 'distiller', 'support', 34, 2755, false, 0, 1, false, false, 0, 0.1, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"brew":4}'),
('clear_water', null, 'Clear Water', 'The hardest recipe there is. You and your party heal 14% of max HP. You and your party get +12% to every resistance for 3 turns. It sheds your bleeding, burning and poison.', 33, 7, 133, 'subclass', 'distiller', 'support', 46, 4034, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, 'ward', 0.12, 3, null, '{"cleanse":1}'),
('a_barrel_for_everyone', null, 'A Barrel for Everyone', 'You bring the barrel. They bring the reason. You and your party heal 20% of max HP. You and your party gain a shield of 16% of max HP. You and your party hit 12% harder for 3 turns.', 40, 9, 140, 'subclass', 'distiller', 'support', 65, 5488, true, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.16, 2, 'arcane', null, true, 'atk', 0.12, 3, null, '{}'),
('third_arm', null, 'Third Arm', 'It is not strong. It is very helpful. You heal 6% of max HP. You hit 25% harder for 3 turns.', 20, 5, 120, 'subclass', 'mutagenist', 'support', 22, 1810, false, 0, 1, false, false, 0.06, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, 'atk', 0.25, 3, null, '{}'),
('bitter_kiss', null, 'Bitter Kiss', 'You taste of something. It is not something nice. 150% poison damage. You drain 45% of the damage as HP.', 26, 6, 126, 'subclass', 'mutagenist', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.45, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('growth_spurt', null, 'Growth Spurt', 'You will need a new coat. And a new door. You heal 10% of max HP. You gain a shield of 25% of max HP. +1 Pressure.', 33, 7, 133, 'subclass', 'mutagenist', 'support', 46, 4034, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'poison', null, false, null, 0, 0, null, '{"steam":1}'),
('not_quite_you', null, 'Not Quite You', 'It will wear off. Some of it already has. 4 hits of 85% poison. You drain 35% of the damage as HP.', 40, 9, 140, 'subclass', 'mutagenist', 'physical', 65, 5488, true, 0.85, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('smoke_pot', null, 'Smoke Pot', 'You drop it. On purpose, this time. 120% shadow damage. The foe hits 30% softer for 2 turns.', 20, 5, 120, 'subclass', 'smokemaker', 'physical', 22, 1810, false, 1.2, 1, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('somewhere_in_there', null, 'Somewhere in There', 'You could be anywhere. You are mostly behind the barrel. You gain a shield of 16% of max HP. You get +15% critical hit chance for 3 turns.', 26, 6, 126, 'subclass', 'smokemaker', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.16, 1, 'shadow', null, false, 'crit', 0.15, 3, null, '{}'),
('choke', null, 'Choke', 'It breathes in. That was the plan. 120% poison damage. The foe cannot use special moves for 2 turns. Then 50% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'smokemaker', 'physical', 46, 4034, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"seal":2}'),
('black_weather', null, 'Black Weather', 'The town below asks what happened to noon. 260% shadow damage. The foe hits 30% softer for 3 turns. 2 vials fill up, the emptiest first.', 40, 9, 140, 'subclass', 'smokemaker', 'physical', 65, 5488, true, 2.6, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"brew":2}'),
('gold_leaf', null, 'Gold Leaf', 'Very thin. It sticks to everything. 140% arcane damage. The foe takes 12% more damage for 3 turns.', 20, 5, 120, 'subclass', 'gilder', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.12,3]}'),
('gilded_shell', null, 'Gilded Shell', 'Cheap underneath. Nobody has checked. You gain a shield of 30% of max HP. 1 vial fills up, the emptiest first.', 26, 6, 126, 'subclass', 'gilder', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, false, null, 0, 0, null, '{"brew":1}'),
('the_weight_of_it', null, 'The Weight of It', 'It is rich now. It can hardly move. 230% arcane damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'gilder', 'physical', 46, 4034, false, 2.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('everything_he_touched', null, 'Everything He Touched', 'The king asked for it to stop. The king was very specific the first time. 270% arcane damage. 440% on a foe under 35% HP. The foe takes 15% more damage for 3 turns.', 40, 9, 140, 'subclass', 'gilder', 'physical', 65, 5488, true, 2.7, 1, false, false, 0, 0, 0, 0, 0.35, 4.4, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.15,3]}'),
('vent', 'artificer', 'Vent the Boiler', 'You open the valve and step to the side. Lets all the steam out in one blow: 40% fire damage for each Pressure. It takes 3 Pressure at least, and it costs no mana.', 1, 2, 190, 'kit', null, 'physical', 0, 0, false, 0.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"vent":1}'),
('mix_ee', 'artificer', 'Dragon''s Cough', 'It clears the throat. It clears the room as well. 260% fire damage.', 10, 0, 200, 'kit', null, 'physical', 0, 0, false, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'fire', null, false, null, 0, 0, 'flaskmaster', '{"mix":"ee"}'),
('mix_hh', 'artificer', 'Deep Winter', 'One jar. Enough for a small lake. 180% frost damage. The foe hits 25% softer for 3 turns.', 10, 0, 201, 'kit', null, 'physical', 0, 0, false, 1.8, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, 'flaskmaster', '{"mix":"hh"}'),
('mix_bb', 'artificer', 'Slow Goodbye', 'It says it feels fine. Give it a moment. 80% poison damage. Then 60% more every turn for 4 turns.', 10, 0, 202, 'kit', null, 'physical', 0, 0, false, 0.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 4, false, 0, 0, 0, 'poison', null, false, null, 0, 0, 'flaskmaster', '{"mix":"bb"}'),
('mix_qq', 'artificer', 'Jar of Thunder', 'Keep it away from spoons. 4 hits of 62% lightning.', 10, 0, 203, 'kit', null, 'physical', 0, 0, false, 0.62, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'lightning', null, false, null, 0, 0, 'flaskmaster', '{"mix":"qq"}'),
('mix_eh', 'artificer', 'Steam Bath', 'Good for the skin, up to a point. 150% fire damage. The foe hits 20% softer for 2 turns. +2 Pressure.', 10, 0, 204, 'kit', null, 'physical', 0, 0, false, 1.5, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 0, 'fire', null, false, null, 0, 0, 'flaskmaster', '{"steam":2,"mix":"eh"}'),
('mix_eb', 'artificer', 'Marsh Lights', 'Everyone follows them. Once. 180% fire damage. 330% on a foe under 35% HP.', 10, 0, 205, 'kit', null, 'physical', 0, 0, false, 1.8, 1, false, false, 0, 0, 0, 0, 0.35, 3.3, 0, 0, false, 0, 0, 0, 'fire', null, false, null, 0, 0, 'flaskmaster', '{"mix":"eb"}'),
('mix_eq', 'artificer', 'Flash Powder', 'You close your eyes. You are the only one who knew to. 140% lightning damage. The foe misses its next attack.', 10, 0, 206, 'kit', null, 'physical', 0, 0, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'lightning', null, false, null, 0, 0, 'flaskmaster', '{"mix":"eq"}'),
('mix_hb', 'artificer', 'Cold Medicine', 'It tastes exactly the way it looks. You heal 24% of max HP. It sheds your bleeding, burning and poison.', 10, 0, 207, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0.24, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, 'flaskmaster', '{"cleanse":1,"mix":"hb"}'),
('mix_hq', 'artificer', 'Mirror Varnish', 'Two coats. Do not touch until dry. You gain a shield of 22% of max HP. You get +10% to every resistance for 3 turns.', 10, 0, 208, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.22, 0, 'frost', null, false, 'ward', 0.1, 3, 'flaskmaster', '{"mix":"hq"}'),
('mix_bq', 'artificer', 'Royal Water', 'It eats gold. It starts with everything else. 130% poison damage. Ignores resistances. The foe takes 12% more damage for 3 turns.', 10, 0, 209, 'kit', null, 'physical', 0, 0, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'poison', null, false, null, 0, 0, 'flaskmaster', '{"pierce":1,"mark":[0.12,3],"mix":"bq"}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_steady_hands', 'artificer', null, 'Steady Hands', '{"atk_pct":0.12,"skill_pct":0.1}', 0),
('m_leather_apron', 'artificer', null, 'Leather Apron', '{"hp_pct":0.15,"def_pct":0.06}', 1),
('m_singed_eyebrows', 'artificer', null, 'Singed Eyebrows', '{"crit":0.06,"crit_dmg":0.3,"hp_pct":-0.06}', 2),
('m_pockets_full_of_screws', 'artificer', null, 'Pockets Full of Screws', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_ammunition_belt', 'artificer', 'turretmaster', 'Ammunition Belt', '{"pet":0.25,"atk_pct":0.06}', 4),
('m_good_sight_lines', 'artificer', 'turretmaster', 'Good Sight Lines', '{"pet":0.15,"crit":0.04}', 5),
('m_double_riveting', 'artificer', 'ironclad', 'Double Riveting', '{"def_pct":0.15,"hp_pct":0.1}', 6),
('m_padded_inside', 'artificer', 'ironclad', 'Padded Inside', '{"res_all":0.08,"tenacity":0.1}', 7),
('m_fine_tweezers', 'artificer', 'clockmaker', 'Fine Tweezers', '{"skill_pct":0.16,"crit":0.04}', 8),
('m_always_on_time', 'artificer', 'clockmaker', 'Always on Time', '{"skill_pct":0.1,"pet":0.15}', 9),
('m_short_memory_for_faces', 'artificer', 'saboteur', 'Short Memory for Faces', '{"atk_pct":0.1,"crit_dmg":0.2}', 10),
('m_long_fuse', 'artificer', 'saboteur', 'Long Fuse', '{"crit":0.05,"dmg_fire":0.1}', 11),
('m_thick_boiler_skin', 'artificer', 'boilermaker', 'Thick Boiler Skin', '{"hp_pct":0.15,"dmg_fire":0.08}', 12),
('m_warm_to_the_touch', 'artificer', 'boilermaker', 'Warm to the Touch', '{"atk_pct":0.08,"regen":0.01}', 13),
('m_good_throwing_arm', 'artificer', 'bombardier', 'Good Throwing Arm', '{"skill_pct":0.14,"dmg_fire":0.1}', 14),
('m_ringing_ears', 'artificer', 'bombardier', 'Ringing Ears', '{"crit":0.05,"crit_dmg":0.2}', 15),
('m_copper_pipes', 'artificer', 'distiller', 'Copper Pipes', '{"heal_power":0.25,"hp_pct":0.06}', 16),
('m_aged_in_oak', 'artificer', 'distiller', 'Aged in Oak', '{"heal_power":0.12,"ally_hp":0.06}', 17),
('m_acquired_taste', 'artificer', 'mutagenist', 'Acquired Taste', '{"lifesteal":0.06,"dmg_poison":0.1}', 18),
('m_extra_stomach', 'artificer', 'mutagenist', 'Extra Stomach', '{"hp_pct":0.12,"lifesteal":0.03}', 19),
('m_soft_soles', 'artificer', 'smokemaker', 'Soft Soles', '{"dodge":0.05,"crit":0.03}', 20),
('m_soot_in_every_pocket', 'artificer', 'smokemaker', 'Soot in Every Pocket', '{"weaken":0.08,"dmg_shadow":0.1}', 21),
('m_assay_office', 'artificer', 'gilder', 'Assay Office', '{"skill_pct":0.14,"gold_pct":0.2}', 22),
('m_coin_under_the_tongue', 'artificer', 'gilder', 'Coin Under the Tongue', '{"def_pct":0.1,"res_all":0.06}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_siegewright_root', null, 1, 0, 'Siegewright', 'Your machines stay until somebody breaks them, and every part you add makes them stronger. Pressure drives all of them. Keep it high, and let the steam out before the boiler decides for you.', 'multi', 0, 1, 'branch', 'Siegewright', 'start', 0, 905, '{}', null, 10, null, 'siegewright', '{}', null, null, null, null, null, null),
('b_siegewright_t1', null, 1, 1, 'Siegewright', null, 'multi', 0, 1, 'branch', 'Siegewright', 'minor', 0, 745, '{b_siegewright_root}', null, 10, null, 'siegewright', '{"hp_pct":0.04,"pet":0.03}', null, null, null, null, null, null),
('b_siegewright_t2', null, 1, 2, 'Steady Hands', null, 'multi', 0, 1, 'branch', 'Siegewright', 'notable', 0, 625, '{b_siegewright_t1}', null, 10, null, 'siegewright', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_steady_hands', null, null, null, null, null),
('b_siegewright_fork_a', null, 1, 3, 'Room for One More', 'You move the chair. You did not need the chair.', 'multi', 0, 1, 'branch', 'Siegewright', 'fork', -33, 475, '{b_siegewright_t2}', null, 12, null, 'siegewright', '{"mach:count":1}', null, null, null, null, 'b_siegewright_fork', null),
('b_siegewright_fork_b', null, 1, 4, 'What Is This Bit For', 'It was left over. Now it is not.', 'multi', 0, 1, 'branch', 'Siegewright', 'fork', 33, 475, '{b_siegewright_t2}', null, 12, null, 'siegewright', '{"mach:parts":1}', null, null, null, null, 'b_siegewright_fork', null),
('b_siegewright_fork', null, 1, 5, 'Siegewright', null, 'multi', 0, 1, 'branch', 'Siegewright', 'minor', 0, 335, '{b_siegewright_t2,b_siegewright_fork_a,b_siegewright_fork_b}', null, 10, null, 'siegewright', '{"res_all":0.02,"pet":0.04}', null, null, null, null, null, null),
('b_siegewright_m_leather_apron', null, 1, 6, 'Leather Apron', null, 'multi', 0, 1, 'branch', 'Siegewright', 'notable', -350, 635, '{b_siegewright_t1}', null, 10, null, 'siegewright', '{"hp_pct":0.075,"def_pct":0.03}', 'm_leather_apron', null, null, null, null, null),
('b_siegewright_m_singed_eyebrows', null, 1, 7, 'Singed Eyebrows', null, 'multi', 0, 1, 'branch', 'Siegewright', 'curse', 355, 530, '{b_siegewright_t2}', null, 15, null, 'siegewright', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_singed_eyebrows', null, null, null, null, null),
('b_siegewright_m_pockets_full_of_screws', null, 1, 8, 'Pockets Full of Screws', null, 'multi', 0, 1, 'branch', 'Siegewright', 'notable', -355, 390, '{b_siegewright_t2}', null, 25, null, 'siegewright', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_pockets_full_of_screws', null, null, null, null, null),
('b_siegewright_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Siegewright', 'graft', 350, 370, '{b_siegewright_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'siegewright', '{}', null, null, null, null, null, null),
('b_siegewright_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Siegewright', 'minor', 0, 1090, '{b_siegewright_root}', null, 40, null, 'siegewright', '{"hp_pct":0.04,"pet":0.03}', null, null, null, null, null, null),
('b_siegewright_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Siegewright', 'notable', -270, 1190, '{b_siegewright_d1}', null, 44, null, 'siegewright', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_siegewright_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Siegewright', 'minor', -450, 1262, '{b_siegewright_d2}', null, 48, null, 'siegewright', '{"hp_pct":0.04,"pet":0.03}', null, null, null, null, null, null),
('b_siegewright_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Siegewright', 'notable', -640, 1300, '{b_siegewright_d3}', null, 55, null, 'siegewright', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_siegewright_combo', null, 1, 14, 'Measured Twice', 'Cut once. Hit twice.', 'multi', 0, 1, 'branch', 'Siegewright', 'combo', 270, 1190, '{b_siegewright_d1}', null, 40, null, 'siegewright', '{"combo:shield":0.03,"pet:dmg":0.04}', null, null, null, null, null, null),
('b_siegewright_curse', null, 1, 15, 'No Safety Rail', 'It was in the way.', 'multi', 0, 1, 'branch', 'Siegewright', 'curse', 620, 1290, '{b_siegewright_combo}', null, 50, null, 'siegewright', '{"mach:pow":0.25,"hp_pct":-0.12}', null, null, null, null, null, null),
('turretmaster_fork_a', 'turretmaster', 1, 16, 'More Barrels', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'fork', -511, 320, '{b_siegewright_fork}', 'turretmaster', 20, null, 'siegewright', '{"mach:pow":0.16}', null, null, null, null, 'turretmaster_fork', null),
('turretmaster_fork_b', 'turretmaster', 1, 17, 'Thicker Plate', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'fork', -445, 320, '{b_siegewright_fork}', 'turretmaster', 20, null, 'siegewright', '{"pet:taken":-0.1}', null, null, null, null, 'turretmaster_fork', null),
('turretmaster_n0', 'turretmaster', 1, 18, 'Turretmaster', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -814, 247, '{b_siegewright_fork,turretmaster_fork_a,turretmaster_fork_b}', 'turretmaster', 20, null, 'siegewright', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('turretmaster_k0', 'turretmaster', 1, 19, 'Turretmaster', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'notable', -1010, 110, '{turretmaster_n0}', 'turretmaster', 20, null, 'siegewright', '{"pet":0.3}', null, 'turretmaster_cap', null, null, null, null),
('turretmaster_n1', 'turretmaster', 1, 20, 'Turretmaster', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -1116, 66, '{turretmaster_k0}', 'turretmaster', 22, null, 'siegewright', '{"pet":0.075}', null, 'turretmaster_cap', null, null, null, null),
('turretmaster_m1', 'turretmaster', 1, 21, 'Ammunition Belt', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'notable', -1160, -40, '{turretmaster_n1}', 'turretmaster', 20, null, 'siegewright', '{"pet":0.125,"atk_pct":0.03}', 'm_ammunition_belt', 'turretmaster_cap', null, null, null, null),
('turretmaster_x1', 'turretmaster', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -1116, -146, '{turretmaster_m1}', 'turretmaster', 28, null, 'siegewright', '{"pet":0.09}', null, 'turretmaster_cap', null, null, null, null),
('turretmaster_grow', 'turretmaster', 1, 23, 'Notches on the Stock', 'You stopped counting. The turret did not.', 'multi', 0, 1, 'branch', 'Turretmaster', 'grow', -1010, -190, '{turretmaster_x1}', 'turretmaster', 30, null, 'siegewright', '{"pet":0.16}', null, 'turretmaster_cap', null, null, null, '{"deed":"wins","goal":200,"steps":10}'),
('turretmaster_x2', 'turretmaster', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -904, -146, '{turretmaster_grow}', 'turretmaster', 32, null, 'siegewright', '{"atk_pct":0.04}', null, 'turretmaster_cap', null, null, null, null),
('turretmaster_m2', 'turretmaster', 1, 25, 'Good Sight Lines', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'notable', -860, -40, '{turretmaster_x2}', 'turretmaster', 25, null, 'siegewright', '{"pet":0.075,"crit":0.02}', 'm_good_sight_lines', 'turretmaster_cap', null, null, null, null),
('turretmaster_n2', 'turretmaster', 1, 26, 'Turretmaster', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -904, 66, '{turretmaster_m2,turretmaster_k0}', 'turretmaster', 25, null, 'siegewright', '{"atk_pct":0.038}', null, 'turretmaster_cap', null, null, null, null),
('turretmaster_cap', 'turretmaster', 1, 27, 'Field of Fire', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'keystone', -1010, -40, '{turretmaster_k0,turretmaster_grow}', 'turretmaster', 35, null, 'siegewright', '{"atk_pct":0.15}', null, null, '{"pet:dmg":0.09}', 8, null, null),
('turretmaster_x3', 'turretmaster', 1, 28, 'It Turned to Look at You', 'Only for a second.', 'multi', 0, 1, 'branch', 'Turretmaster', 'notable', -1010, -308, '{turretmaster_grow}', 'turretmaster', 50, null, 'siegewright', '{"pet":0.12,"atk_pct":0.06}', null, null, null, null, null, null),
('turretmaster_x4', 'turretmaster', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -1076, -392, '{turretmaster_x3}', 'turretmaster', 55, null, 'siegewright', '{"pet":0.09}', null, null, null, null, null, null),
('turretmaster_x5', 'turretmaster', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Turretmaster', 'minor', -944, -392, '{turretmaster_x3}', 'turretmaster', 60, null, 'siegewright', '{"atk_pct":0.04}', null, null, null, null, null, null),
('turretmaster_x6', 'turretmaster', 1, 31, 'Lights in Every Window', 'There are no windows. There are only turrets.', 'multi', 0, 1, 'branch', 'Turretmaster', 'keystone', -1010, -482, '{turretmaster_x4,turretmaster_x5}', 'turretmaster', 65, null, 'siegewright', '{"atk_pct":0.112,"mach:pow":0.12,"start:shield":0.06}', null, null, null, null, null, null),
('ironclad_fork_a', 'ironclad', 1, 32, 'Heavier', null, 'multi', 0, 1, 'branch', 'Ironclad', 'fork', -314, 58, '{b_siegewright_fork}', 'ironclad', 20, null, 'siegewright', '{"shield:taken":-0.1}', null, null, null, null, 'ironclad_fork', null),
('ironclad_fork_b', 'ironclad', 1, 33, 'Hotter', null, 'multi', 0, 1, 'branch', 'Ironclad', 'fork', -248, 58, '{b_siegewright_fork}', 'ironclad', 20, null, 'siegewright', '{"thorns":0.35}', null, null, null, null, 'ironclad_fork', null),
('ironclad_n0', 'ironclad', 1, 34, 'Ironclad', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -476, -231, '{b_siegewright_fork,ironclad_fork_a,ironclad_fork_b}', 'ironclad', 20, null, 'siegewright', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('ironclad_k0', 'ironclad', 1, 35, 'Ironclad', null, 'multi', 0, 1, 'branch', 'Ironclad', 'notable', -590, -490, '{ironclad_n0}', 'ironclad', 20, null, 'siegewright', '{"def_pct":0.14}', null, 'ironclad_cap', null, null, null, null),
('ironclad_n1', 'ironclad', 1, 36, 'Ironclad', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -696, -534, '{ironclad_k0}', 'ironclad', 22, null, 'siegewright', '{"def_pct":0.035}', null, 'ironclad_cap', null, null, null, null),
('ironclad_m1', 'ironclad', 1, 37, 'Double Riveting', null, 'multi', 0, 1, 'branch', 'Ironclad', 'notable', -740, -640, '{ironclad_n1}', 'ironclad', 20, null, 'siegewright', '{"def_pct":0.075,"hp_pct":0.05}', 'm_double_riveting', 'ironclad_cap', null, null, null, null),
('ironclad_x1', 'ironclad', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -696, -746, '{ironclad_m1}', 'ironclad', 28, null, 'siegewright', '{"def_pct":0.05}', null, 'ironclad_cap', null, null, null, null),
('ironclad_grow', 'ironclad', 1, 39, 'Dents With Names', 'That one is Harold.', 'multi', 0, 1, 'branch', 'Ironclad', 'grow', -590, -790, '{ironclad_x1}', 'ironclad', 30, null, 'siegewright', '{"def_pct":0.14}', null, 'ironclad_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('ironclad_x2', 'ironclad', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -484, -746, '{ironclad_grow}', 'ironclad', 32, null, 'siegewright', '{"hp_pct":0.06}', null, 'ironclad_cap', null, null, null, null),
('ironclad_m2', 'ironclad', 1, 41, 'Padded Inside', null, 'multi', 0, 1, 'branch', 'Ironclad', 'notable', -440, -640, '{ironclad_x2}', 'ironclad', 25, null, 'siegewright', '{"res_all":0.04,"tenacity":0.05}', 'm_padded_inside', 'ironclad_cap', null, null, null, null),
('ironclad_n2', 'ironclad', 1, 42, 'Ironclad', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -484, -534, '{ironclad_m2,ironclad_k0}', 'ironclad', 25, null, 'siegewright', '{"hp_pct":0.05}', null, 'ironclad_cap', null, null, null, null),
('ironclad_cap', 'ironclad', 1, 43, 'Sealed Hatch', null, 'multi', 0, 1, 'branch', 'Ironclad', 'keystone', -590, -640, '{ironclad_k0,ironclad_grow}', 'ironclad', 35, null, 'siegewright', '{"hp_pct":0.2}', null, null, '{"shield:dmg":0.09}', 8, null, null),
('ironclad_x3', 'ironclad', 1, 44, 'You Can Hear Rain on It', 'It is the best part of the day.', 'multi', 0, 1, 'branch', 'Ironclad', 'notable', -590, -908, '{ironclad_grow}', 'ironclad', 50, null, 'siegewright', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('ironclad_x4', 'ironclad', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -656, -992, '{ironclad_x3}', 'ironclad', 55, null, 'siegewright', '{"def_pct":0.05}', null, null, null, null, null, null),
('ironclad_x5', 'ironclad', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Ironclad', 'minor', -524, -992, '{ironclad_x3}', 'ironclad', 60, null, 'siegewright', '{"hp_pct":0.06}', null, null, null, null, null, null),
('ironclad_x6', 'ironclad', 1, 47, 'The Door Is Decorative', 'Nobody has found the real one. That includes you.', 'multi', 0, 1, 'branch', 'Ironclad', 'keystone', -590, -1082, '{ironclad_x4,ironclad_x5}', 'ironclad', 65, null, 'siegewright', '{"hp_pct":0.15,"turn:shield":0.02}', null, null, null, null, null, null),
('clockmaker_fork_a', 'clockmaker', 1, 48, 'Runs Fast', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'fork', -33, -64, '{b_siegewright_fork}', 'clockmaker', 20, null, 'siegewright', '{"skill:again":0.1}', null, null, null, null, 'clockmaker_fork', null),
('clockmaker_fork_b', 'clockmaker', 1, 49, 'Runs Slow', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'fork', 33, -64, '{b_siegewright_fork}', 'clockmaker', 20, null, 'siegewright', '{"long:dmg":0.16}', null, null, null, null, 'clockmaker_fork', null),
('clockmaker_n0', 'clockmaker', 1, 50, 'Clockmaker', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', 0, -420, '{b_siegewright_fork,clockmaker_fork_a,clockmaker_fork_b}', 'clockmaker', 20, null, 'siegewright', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('clockmaker_k0', 'clockmaker', 1, 51, 'Clockmaker', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'notable', 0, -700, '{clockmaker_n0}', 'clockmaker', 20, null, 'siegewright', '{"skill_pct":0.15}', null, 'clockmaker_cap', null, null, null, null),
('clockmaker_n1', 'clockmaker', 1, 52, 'Clockmaker', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', -106, -744, '{clockmaker_k0}', 'clockmaker', 22, null, 'siegewright', '{"skill_pct":0.038}', null, 'clockmaker_cap', null, null, null, null),
('clockmaker_m1', 'clockmaker', 1, 53, 'Fine Tweezers', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'notable', -150, -850, '{clockmaker_n1}', 'clockmaker', 20, null, 'siegewright', '{"skill_pct":0.08,"crit":0.02}', 'm_fine_tweezers', 'clockmaker_cap', null, null, null, null),
('clockmaker_x1', 'clockmaker', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', -106, -956, '{clockmaker_m1}', 'clockmaker', 28, null, 'siegewright', '{"skill_pct":0.06}', null, 'clockmaker_cap', null, null, null, null),
('clockmaker_grow', 'clockmaker', 1, 55, 'Collected Seconds', 'People leave them everywhere.', 'multi', 0, 1, 'branch', 'Clockmaker', 'grow', 0, -1000, '{clockmaker_x1}', 'clockmaker', 30, null, 'siegewright', '{"skill_pct":0.09}', null, 'clockmaker_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('clockmaker_x2', 'clockmaker', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', 106, -956, '{clockmaker_grow}', 'clockmaker', 32, null, 'siegewright', '{"pet":0.09}', null, 'clockmaker_cap', null, null, null, null),
('clockmaker_m2', 'clockmaker', 1, 57, 'Always on Time', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'notable', 150, -850, '{clockmaker_x2}', 'clockmaker', 25, null, 'siegewright', '{"skill_pct":0.05,"pet":0.075}', 'm_always_on_time', 'clockmaker_cap', null, null, null, null),
('clockmaker_n2', 'clockmaker', 1, 58, 'Clockmaker', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', 106, -744, '{clockmaker_m2,clockmaker_k0}', 'clockmaker', 25, null, 'siegewright', '{"pet":0.088}', null, 'clockmaker_cap', null, null, null, null),
('clockmaker_cap', 'clockmaker', 1, 59, 'Perfect Movement', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'keystone', 0, -850, '{clockmaker_k0,clockmaker_grow}', 'clockmaker', 35, null, 'siegewright', '{"pet":0.35}', null, null, '{"multi:dmg":0.1}', 8, null, null),
('clockmaker_x3', 'clockmaker', 1, 60, 'It Ticks at Night', 'You would notice if it stopped.', 'multi', 0, 1, 'branch', 'Clockmaker', 'notable', 0, -1118, '{clockmaker_grow}', 'clockmaker', 50, null, 'siegewright', '{"skill_pct":0.08,"pet":0.12}', null, null, null, null, null, null),
('clockmaker_x4', 'clockmaker', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', -66, -1202, '{clockmaker_x3}', 'clockmaker', 55, null, 'siegewright', '{"skill_pct":0.06}', null, null, null, null, null, null),
('clockmaker_x5', 'clockmaker', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Clockmaker', 'minor', 66, -1202, '{clockmaker_x3}', 'clockmaker', 60, null, 'siegewright', '{"pet":0.09}', null, null, null, null, null, null),
('clockmaker_x6', 'clockmaker', 1, 63, 'Thirteen O''Clock', 'It is not on the dial. You put it in.', 'multi', 0, 1, 'branch', 'Clockmaker', 'keystone', 0, -1292, '{clockmaker_x4,clockmaker_x5}', 'clockmaker', 65, null, 'siegewright', '{"pet":0.262,"skill:again":0.08}', null, null, null, null, null, null),
('saboteur_fork_a', 'saboteur', 1, 64, 'Nails in the Mix', null, 'multi', 0, 1, 'branch', 'Saboteur', 'fork', 248, 58, '{b_siegewright_fork}', 'saboteur', 20, null, 'siegewright', '{"mach:scrap":0.25}', null, null, null, null, 'saboteur_fork', null),
('saboteur_fork_b', 'saboteur', 1, 65, 'Quiet Exit', null, 'multi', 0, 1, 'branch', 'Saboteur', 'fork', 314, 58, '{b_siegewright_fork}', 'saboteur', 20, null, 'siegewright', '{"single:dmg":0.14}', null, null, null, null, 'saboteur_fork', null),
('saboteur_n0', 'saboteur', 1, 66, 'Saboteur', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 476, -231, '{b_siegewright_fork,saboteur_fork_a,saboteur_fork_b}', 'saboteur', 20, null, 'siegewright', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('saboteur_k0', 'saboteur', 1, 67, 'Saboteur', null, 'multi', 0, 1, 'branch', 'Saboteur', 'notable', 590, -490, '{saboteur_n0}', 'saboteur', 20, null, 'siegewright', '{"atk_pct":0.1}', null, 'saboteur_cap', null, null, null, null),
('saboteur_n1', 'saboteur', 1, 68, 'Saboteur', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 484, -534, '{saboteur_k0}', 'saboteur', 22, null, 'siegewright', '{"atk_pct":0.025}', null, 'saboteur_cap', null, null, null, null),
('saboteur_m1', 'saboteur', 1, 69, 'Short Memory for Faces', null, 'multi', 0, 1, 'branch', 'Saboteur', 'notable', 440, -640, '{saboteur_n1}', 'saboteur', 20, null, 'siegewright', '{"atk_pct":0.05,"crit_dmg":0.1}', 'm_short_memory_for_faces', 'saboteur_cap', null, null, null, null),
('saboteur_x1', 'saboteur', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 484, -746, '{saboteur_m1}', 'saboteur', 28, null, 'siegewright', '{"atk_pct":0.04}', null, 'saboteur_cap', null, null, null, null),
('saboteur_grow', 'saboteur', 1, 71, 'Souvenirs', 'One small piece of each. You can name them all.', 'multi', 0, 1, 'branch', 'Saboteur', 'grow', 590, -790, '{saboteur_x1}', 'saboteur', 30, null, 'siegewright', '{"atk_pct":0.09}', null, 'saboteur_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('saboteur_x2', 'saboteur', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 696, -746, '{saboteur_grow}', 'saboteur', 32, null, 'siegewright', '{"crit":0.024}', null, 'saboteur_cap', null, null, null, null),
('saboteur_m2', 'saboteur', 1, 73, 'Long Fuse', null, 'multi', 0, 1, 'branch', 'Saboteur', 'notable', 740, -640, '{saboteur_x2}', 'saboteur', 25, null, 'siegewright', '{"crit":0.025,"dmg_fire":0.05}', 'm_long_fuse', 'saboteur_cap', null, null, null, null),
('saboteur_n2', 'saboteur', 1, 74, 'Saboteur', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 696, -534, '{saboteur_m2,saboteur_k0}', 'saboteur', 25, null, 'siegewright', '{"crit":0.02}', null, 'saboteur_cap', null, null, null, null),
('saboteur_cap', 'saboteur', 1, 75, 'Structural Weakness', null, 'multi', 0, 1, 'branch', 'Saboteur', 'keystone', 590, -640, '{saboteur_k0,saboteur_grow}', 'saboteur', 35, null, 'siegewright', '{"crit":0.08}', null, null, '{"hi:dmg":0.09}', 8, null, null),
('saboteur_x3', 'saboteur', 1, 76, 'You Were Never Here', 'There is a hole to prove it.', 'multi', 0, 1, 'branch', 'Saboteur', 'notable', 590, -908, '{saboteur_grow}', 'saboteur', 50, null, 'siegewright', '{"atk_pct":0.06,"crit":0.04}', null, null, null, null, null, null),
('saboteur_x4', 'saboteur', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 524, -992, '{saboteur_x3}', 'saboteur', 55, null, 'siegewright', '{"atk_pct":0.04}', null, null, null, null, null, null),
('saboteur_x5', 'saboteur', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Saboteur', 'minor', 656, -992, '{saboteur_x3}', 'saboteur', 60, null, 'siegewright', '{"crit":0.024}', null, null, null, null, null, null),
('saboteur_x6', 'saboteur', 1, 79, 'Load-Bearing', 'You know which one it is. You always know.', 'multi', 0, 1, 'branch', 'Saboteur', 'keystone', 590, -1082, '{saboteur_x4,saboteur_x5}', 'saboteur', 65, null, 'siegewright', '{"crit":0.06,"crit:mana":0.04,"mach:scrap":0.15}', null, null, null, null, null, null),
('boilermaker_fork_a', 'boilermaker', 1, 80, 'Stand Behind Me', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'fork', 445, 320, '{b_siegewright_fork}', 'boilermaker', 20, null, 'siegewright', '{"press:safe":0.5}', null, null, null, null, 'boilermaker_fork', null),
('boilermaker_fork_b', 'boilermaker', 1, 81, 'Stand Back', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'fork', 511, 320, '{b_siegewright_fork}', 'boilermaker', 20, null, 'siegewright', '{"press:burst":0.25}', null, null, null, null, 'boilermaker_fork', null),
('boilermaker_n0', 'boilermaker', 1, 82, 'Boilermaker', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 814, 247, '{b_siegewright_fork,boilermaker_fork_a,boilermaker_fork_b}', 'boilermaker', 20, null, 'siegewright', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('boilermaker_k0', 'boilermaker', 1, 83, 'Boilermaker', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'notable', 1010, 110, '{boilermaker_n0}', 'boilermaker', 20, null, 'siegewright', '{"hp_pct":0.2}', null, 'boilermaker_cap', null, null, null, null),
('boilermaker_n1', 'boilermaker', 1, 84, 'Boilermaker', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 904, 66, '{boilermaker_k0}', 'boilermaker', 22, null, 'siegewright', '{"hp_pct":0.05}', null, 'boilermaker_cap', null, null, null, null),
('boilermaker_m1', 'boilermaker', 1, 85, 'Thick Boiler Skin', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'notable', 860, -40, '{boilermaker_n1}', 'boilermaker', 20, null, 'siegewright', '{"hp_pct":0.075,"dmg_fire":0.04}', 'm_thick_boiler_skin', 'boilermaker_cap', null, null, null, null),
('boilermaker_x1', 'boilermaker', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 904, -146, '{boilermaker_m1}', 'boilermaker', 28, null, 'siegewright', '{"hp_pct":0.06}', null, 'boilermaker_cap', null, null, null, null),
('boilermaker_grow', 'boilermaker', 1, 87, 'Patches on the Boiler', 'There is more patch than boiler now.', 'multi', 0, 1, 'branch', 'Boilermaker', 'grow', 1010, -190, '{boilermaker_x1}', 'boilermaker', 30, null, 'siegewright', '{"hp_pct":0.1}', null, 'boilermaker_cap', null, null, null, '{"deed":"close","goal":40,"steps":8}'),
('boilermaker_x2', 'boilermaker', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 1116, -146, '{boilermaker_grow}', 'boilermaker', 32, null, 'siegewright', '{"atk_pct":0.04}', null, 'boilermaker_cap', null, null, null, null),
('boilermaker_m2', 'boilermaker', 1, 89, 'Warm to the Touch', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'notable', 1160, -40, '{boilermaker_x2}', 'boilermaker', 25, null, 'siegewright', '{"atk_pct":0.04,"regen":0.005}', 'm_warm_to_the_touch', 'boilermaker_cap', null, null, null, null),
('boilermaker_n2', 'boilermaker', 1, 90, 'Boilermaker', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 1116, 66, '{boilermaker_m2,boilermaker_k0}', 'boilermaker', 25, null, 'siegewright', '{"atk_pct":0.038}', null, 'boilermaker_cap', null, null, null, null),
('boilermaker_cap', 'boilermaker', 1, 91, 'Past the Red Line', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'keystone', 1010, -40, '{boilermaker_k0,boilermaker_grow}', 'boilermaker', 35, null, 'siegewright', '{"atk_pct":0.15}', null, null, '{"press:burst":0.2}', 8, null, null),
('boilermaker_x3', 'boilermaker', 1, 92, 'Everybody Moved Away', 'You have a whole table to yourself.', 'multi', 0, 1, 'branch', 'Boilermaker', 'notable', 1010, -308, '{boilermaker_grow}', 'boilermaker', 50, null, 'siegewright', '{"hp_pct":0.08,"atk_pct":0.06}', null, null, null, null, null, null),
('boilermaker_x4', 'boilermaker', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 944, -392, '{boilermaker_x3}', 'boilermaker', 55, null, 'siegewright', '{"hp_pct":0.06}', null, null, null, null, null, null),
('boilermaker_x5', 'boilermaker', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Boilermaker', 'minor', 1076, -392, '{boilermaker_x3}', 'boilermaker', 60, null, 'siegewright', '{"atk_pct":0.04}', null, null, null, null, null, null),
('boilermaker_x6', 'boilermaker', 1, 95, 'Hear It in the Next Valley', 'They thought it was a festival.', 'multi', 0, 1, 'branch', 'Boilermaker', 'keystone', 1010, -482, '{boilermaker_x4,boilermaker_x5}', 'boilermaker', 65, null, 'siegewright', '{"atk_pct":0.112,"press:safe":0.25,"press:burst":0.2}', null, null, null, null, null, null),
('b_flaskmaster_root', null, 1, 0, 'Flaskmaster', 'Four reagents hang from your belt. Throw any two of them together: ten mixtures wait to be found, and one empty vial fills up again every turn. Pressure makes all of them stronger.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'start', 0, 905, '{}', null, 10, null, 'flaskmaster', '{}', null, null, null, null, null, null),
('b_flaskmaster_t1', null, 1, 1, 'Flaskmaster', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'minor', 0, 745, '{b_flaskmaster_root}', null, 10, null, 'flaskmaster', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_flaskmaster_t2', null, 1, 2, 'Steady Hands', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'notable', 0, 625, '{b_flaskmaster_t1}', null, 10, null, 'flaskmaster', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_steady_hands', null, null, null, null, null),
('b_flaskmaster_fork_a', null, 1, 3, 'Deeper Pockets', 'One of them is on the inside. That one is for you.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'fork', -33, 475, '{b_flaskmaster_t2}', null, 12, null, 'flaskmaster', '{"vial:cap":1}', null, null, null, null, 'b_flaskmaster_fork', null),
('b_flaskmaster_fork_b', null, 1, 4, 'A Drop Is Enough', 'It was always enough. You just liked pouring.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'fork', 33, 475, '{b_flaskmaster_t2}', null, 12, null, 'flaskmaster', '{"vial:free":0.2}', null, null, null, null, 'b_flaskmaster_fork', null),
('b_flaskmaster_fork', null, 1, 5, 'Flaskmaster', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'minor', 0, 335, '{b_flaskmaster_t2,b_flaskmaster_fork_a,b_flaskmaster_fork_b}', null, 10, null, 'flaskmaster', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_flaskmaster_m_leather_apron', null, 1, 6, 'Leather Apron', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'notable', -350, 635, '{b_flaskmaster_t1}', null, 10, null, 'flaskmaster', '{"hp_pct":0.075,"def_pct":0.03}', 'm_leather_apron', null, null, null, null, null),
('b_flaskmaster_m_singed_eyebrows', null, 1, 7, 'Singed Eyebrows', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'curse', 355, 530, '{b_flaskmaster_t2}', null, 15, null, 'flaskmaster', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_singed_eyebrows', null, null, null, null, null),
('b_flaskmaster_m_pockets_full_of_screws', null, 1, 8, 'Pockets Full of Screws', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'notable', -355, 390, '{b_flaskmaster_t2}', null, 25, null, 'flaskmaster', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_pockets_full_of_screws', null, null, null, null, null),
('b_flaskmaster_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'graft', 350, 370, '{b_flaskmaster_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'flaskmaster', '{}', null, null, null, null, null, null),
('b_flaskmaster_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'minor', 0, 1090, '{b_flaskmaster_root}', null, 40, null, 'flaskmaster', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_flaskmaster_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'notable', -270, 1190, '{b_flaskmaster_d1}', null, 44, null, 'flaskmaster', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_flaskmaster_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Flaskmaster', 'minor', -450, 1262, '{b_flaskmaster_d2}', null, 48, null, 'flaskmaster', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_flaskmaster_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'notable', -640, 1300, '{b_flaskmaster_d3}', null, 55, null, 'flaskmaster', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_flaskmaster_combo', null, 1, 14, 'Chain Reaction', 'The first one was on purpose.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'combo', 270, 1190, '{b_flaskmaster_d1}', null, 40, null, 'flaskmaster', '{"combo:mana":0.03,"dot:dmg":0.06}', null, null, null, null, null, null),
('b_flaskmaster_curse', null, 1, 15, 'Fumes', 'You stopped smelling them years ago. Other people have not.', 'multi', 0, 1, 'branch', 'Flaskmaster', 'curse', 620, 1290, '{b_flaskmaster_combo}', null, 50, null, 'flaskmaster', '{"skill_pct":0.24,"res_all":-0.1}', null, null, null, null, null, null),
('bombardier_fork_a', 'bombardier', 1, 16, 'Bigger Hole', null, 'multi', 0, 1, 'branch', 'Bombardier', 'fork', -511, 320, '{b_flaskmaster_fork}', 'bombardier', 20, null, 'flaskmaster', '{"single:dmg":0.14}', null, null, null, null, 'bombardier_fork', null),
('bombardier_fork_b', 'bombardier', 1, 17, 'More Holes', null, 'multi', 0, 1, 'branch', 'Bombardier', 'fork', -445, 320, '{b_flaskmaster_fork}', 'bombardier', 20, null, 'flaskmaster', '{"multi:dmg":0.16}', null, null, null, null, 'bombardier_fork', null),
('bombardier_n0', 'bombardier', 1, 18, 'Bombardier', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -814, 247, '{b_flaskmaster_fork,bombardier_fork_a,bombardier_fork_b}', 'bombardier', 20, null, 'flaskmaster', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('bombardier_k0', 'bombardier', 1, 19, 'Bombardier', null, 'multi', 0, 1, 'branch', 'Bombardier', 'notable', -1010, 110, '{bombardier_n0}', 'bombardier', 20, null, 'flaskmaster', '{"skill_pct":0.15}', null, 'bombardier_cap', null, null, null, null),
('bombardier_n1', 'bombardier', 1, 20, 'Bombardier', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -1116, 66, '{bombardier_k0}', 'bombardier', 22, null, 'flaskmaster', '{"skill_pct":0.038}', null, 'bombardier_cap', null, null, null, null),
('bombardier_m1', 'bombardier', 1, 21, 'Good Throwing Arm', null, 'multi', 0, 1, 'branch', 'Bombardier', 'notable', -1160, -40, '{bombardier_n1}', 'bombardier', 20, null, 'flaskmaster', '{"skill_pct":0.07,"dmg_fire":0.05}', 'm_good_throwing_arm', 'bombardier_cap', null, null, null, null),
('bombardier_x1', 'bombardier', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -1116, -146, '{bombardier_m1}', 'bombardier', 28, null, 'flaskmaster', '{"skill_pct":0.06}', null, 'bombardier_cap', null, null, null, null),
('bombardier_grow', 'bombardier', 1, 23, 'Craters', 'Frogs live in the first one now.', 'multi', 0, 1, 'branch', 'Bombardier', 'grow', -1010, -190, '{bombardier_x1}', 'bombardier', 30, null, 'flaskmaster', '{"dmg_fire":0.12}', null, 'bombardier_cap', null, null, null, '{"deed":"wins","goal":160,"steps":8}'),
('bombardier_x2', 'bombardier', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -904, -146, '{bombardier_grow}', 'bombardier', 32, null, 'flaskmaster', '{"crit":0.024}', null, 'bombardier_cap', null, null, null, null),
('bombardier_m2', 'bombardier', 1, 25, 'Ringing Ears', null, 'multi', 0, 1, 'branch', 'Bombardier', 'notable', -860, -40, '{bombardier_x2}', 'bombardier', 25, null, 'flaskmaster', '{"crit":0.025,"crit_dmg":0.1}', 'm_ringing_ears', 'bombardier_cap', null, null, null, null),
('bombardier_n2', 'bombardier', 1, 26, 'Bombardier', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -904, 66, '{bombardier_m2,bombardier_k0}', 'bombardier', 25, null, 'flaskmaster', '{"crit":0.02}', null, 'bombardier_cap', null, null, null, null),
('bombardier_cap', 'bombardier', 1, 27, 'Loudest in the Guild', null, 'multi', 0, 1, 'branch', 'Bombardier', 'keystone', -1010, -40, '{bombardier_k0,bombardier_grow}', 'bombardier', 35, null, 'flaskmaster', '{"crit":0.08}', null, null, '{"mix:pow":0.1}', 8, null, null),
('bombardier_x3', 'bombardier', 1, 28, 'What Did You Say', 'Never mind. You nod.', 'multi', 0, 1, 'branch', 'Bombardier', 'notable', -1010, -308, '{bombardier_grow}', 'bombardier', 50, null, 'flaskmaster', '{"skill_pct":0.08,"crit":0.04}', null, null, null, null, null, null),
('bombardier_x4', 'bombardier', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -1076, -392, '{bombardier_x3}', 'bombardier', 55, null, 'flaskmaster', '{"skill_pct":0.06}', null, null, null, null, null, null),
('bombardier_x5', 'bombardier', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Bombardier', 'minor', -944, -392, '{bombardier_x3}', 'bombardier', 60, null, 'flaskmaster', '{"crit":0.024}', null, null, null, null, null, null),
('bombardier_x6', 'bombardier', 1, 31, 'One for the Road', 'There is not much road left.', 'multi', 0, 1, 'branch', 'Bombardier', 'keystone', -1010, -482, '{bombardier_x4,bombardier_x5}', 'bombardier', 65, null, 'flaskmaster', '{"crit":0.06,"kill:cds":1,"mix:pow":0.06}', null, null, null, null, null, null),
('distiller_fork_a', 'distiller', 1, 32, 'Stronger', null, 'multi', 0, 1, 'branch', 'Distiller', 'fork', -314, 58, '{b_flaskmaster_fork}', 'distiller', 20, null, 'flaskmaster', '{"heal:shield":0.3}', null, null, null, null, 'distiller_fork', null),
('distiller_fork_b', 'distiller', 1, 33, 'Smoother', null, 'multi', 0, 1, 'branch', 'Distiller', 'fork', -248, 58, '{b_flaskmaster_fork}', 'distiller', 20, null, 'flaskmaster', '{"bless:taken":-0.08}', null, null, null, null, 'distiller_fork', null),
('distiller_n0', 'distiller', 1, 34, 'Distiller', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -476, -231, '{b_flaskmaster_fork,distiller_fork_a,distiller_fork_b}', 'distiller', 20, null, 'flaskmaster', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('distiller_k0', 'distiller', 1, 35, 'Distiller', null, 'multi', 0, 1, 'branch', 'Distiller', 'notable', -590, -490, '{distiller_n0}', 'distiller', 20, null, 'flaskmaster', '{"heal_power":0.2}', null, 'distiller_cap', null, null, null, null),
('distiller_n1', 'distiller', 1, 36, 'Distiller', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -696, -534, '{distiller_k0}', 'distiller', 22, null, 'flaskmaster', '{"heal_power":0.05}', null, 'distiller_cap', null, null, null, null),
('distiller_m1', 'distiller', 1, 37, 'Copper Pipes', null, 'multi', 0, 1, 'branch', 'Distiller', 'notable', -740, -640, '{distiller_n1}', 'distiller', 20, null, 'flaskmaster', '{"heal_power":0.125,"hp_pct":0.03}', 'm_copper_pipes', 'distiller_cap', null, null, null, null),
('distiller_x1', 'distiller', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -696, -746, '{distiller_m1}', 'distiller', 28, null, 'flaskmaster', '{"heal_power":0.08}', null, 'distiller_cap', null, null, null, null),
('distiller_grow', 'distiller', 1, 39, 'Dusty Labels', 'Every one of them is a year somebody remembers.', 'multi', 0, 1, 'branch', 'Distiller', 'grow', -590, -790, '{distiller_x1}', 'distiller', 30, null, 'flaskmaster', '{"heal_power":0.12,"ally_hp":0.05}', null, 'distiller_cap', null, null, null, '{"deed":"party","goal":60,"steps":6}'),
('distiller_x2', 'distiller', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -484, -746, '{distiller_grow}', 'distiller', 32, null, 'flaskmaster', '{"hp_pct":0.06}', null, 'distiller_cap', null, null, null, null),
('distiller_m2', 'distiller', 1, 41, 'Aged in Oak', null, 'multi', 0, 1, 'branch', 'Distiller', 'notable', -440, -640, '{distiller_x2}', 'distiller', 25, null, 'flaskmaster', '{"heal_power":0.06,"ally_hp":0.03}', 'm_aged_in_oak', 'distiller_cap', null, null, null, null),
('distiller_n2', 'distiller', 1, 42, 'Distiller', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -484, -534, '{distiller_m2,distiller_k0}', 'distiller', 25, null, 'flaskmaster', '{"hp_pct":0.05}', null, 'distiller_cap', null, null, null, null),
('distiller_cap', 'distiller', 1, 43, 'Angel''s Share', null, 'multi', 0, 1, 'branch', 'Distiller', 'keystone', -590, -640, '{distiller_k0,distiller_grow}', 'distiller', 35, null, 'flaskmaster', '{"hp_pct":0.2}', null, null, '{"vial:free":0.1}', 8, null, null),
('distiller_x3', 'distiller', 1, 44, 'The Recipe Is in Your Head', 'Both halves. They used to be in two heads.', 'multi', 0, 1, 'branch', 'Distiller', 'notable', -590, -908, '{distiller_grow}', 'distiller', 50, null, 'flaskmaster', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('distiller_x4', 'distiller', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -656, -992, '{distiller_x3}', 'distiller', 55, null, 'flaskmaster', '{"heal_power":0.08}', null, null, null, null, null, null),
('distiller_x5', 'distiller', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Distiller', 'minor', -524, -992, '{distiller_x3}', 'distiller', 60, null, 'flaskmaster', '{"hp_pct":0.06}', null, null, null, null, null, null),
('distiller_x6', 'distiller', 1, 47, 'Last Round', 'Nobody ever leaves after the last round.', 'multi', 0, 1, 'branch', 'Distiller', 'keystone', -590, -1082, '{distiller_x4,distiller_x5}', 'distiller', 65, null, 'flaskmaster', '{"hp_pct":0.15,"save:once":0.25}', null, null, null, null, null, null),
('mutagenist_fork_a', 'mutagenist', 1, 48, 'More Teeth', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'fork', -33, -64, '{b_flaskmaster_fork}', 'mutagenist', 20, null, 'flaskmaster', '{"drain:more":0.45}', null, null, null, null, 'mutagenist_fork', null),
('mutagenist_fork_b', 'mutagenist', 1, 49, 'More Skin', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'fork', 33, -64, '{b_flaskmaster_fork}', 'mutagenist', 20, null, 'flaskmaster', '{"any:taken":-0.05}', null, null, null, null, 'mutagenist_fork', null),
('mutagenist_n0', 'mutagenist', 1, 50, 'Mutagenist', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', 0, -420, '{b_flaskmaster_fork,mutagenist_fork_a,mutagenist_fork_b}', 'mutagenist', 20, null, 'flaskmaster', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('mutagenist_k0', 'mutagenist', 1, 51, 'Mutagenist', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'notable', 0, -700, '{mutagenist_n0}', 'mutagenist', 20, null, 'flaskmaster', '{"lifesteal":0.05}', null, 'mutagenist_cap', null, null, null, null),
('mutagenist_n1', 'mutagenist', 1, 52, 'Mutagenist', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', -106, -744, '{mutagenist_k0}', 'mutagenist', 22, null, 'flaskmaster', '{"lifesteal":0.013}', null, 'mutagenist_cap', null, null, null, null),
('mutagenist_m1', 'mutagenist', 1, 53, 'Acquired Taste', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'notable', -150, -850, '{mutagenist_n1}', 'mutagenist', 20, null, 'flaskmaster', '{"lifesteal":0.03,"dmg_poison":0.05}', 'm_acquired_taste', 'mutagenist_cap', null, null, null, null),
('mutagenist_x1', 'mutagenist', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', -106, -956, '{mutagenist_m1}', 'mutagenist', 28, null, 'flaskmaster', '{"lifesteal":0.02}', null, 'mutagenist_cap', null, null, null, null),
('mutagenist_grow', 'mutagenist', 1, 55, 'Shoe Sizes', 'You keep the old pairs. You may shrink.', 'multi', 0, 1, 'branch', 'Mutagenist', 'grow', 0, -1000, '{mutagenist_x1}', 'mutagenist', 30, null, 'flaskmaster', '{"hp_pct":0.1}', null, 'mutagenist_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('mutagenist_x2', 'mutagenist', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', 106, -956, '{mutagenist_grow}', 'mutagenist', 32, null, 'flaskmaster', '{"hp_pct":0.06}', null, 'mutagenist_cap', null, null, null, null),
('mutagenist_m2', 'mutagenist', 1, 57, 'Extra Stomach', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'notable', 150, -850, '{mutagenist_x2}', 'mutagenist', 25, null, 'flaskmaster', '{"hp_pct":0.06,"lifesteal":0.015}', 'm_extra_stomach', 'mutagenist_cap', null, null, null, null),
('mutagenist_n2', 'mutagenist', 1, 58, 'Mutagenist', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', 106, -744, '{mutagenist_m2,mutagenist_k0}', 'mutagenist', 25, null, 'flaskmaster', '{"hp_pct":0.05}', null, 'mutagenist_cap', null, null, null, null),
('mutagenist_cap', 'mutagenist', 1, 59, 'Improved Model', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'keystone', 0, -850, '{mutagenist_k0,mutagenist_grow}', 'mutagenist', 35, null, 'flaskmaster', '{"hp_pct":0.2}', null, null, '{"crit:heal":0.02}', 8, null, null),
('mutagenist_x3', 'mutagenist', 1, 60, 'It Answers to Your Name', 'So do you. Usually first.', 'multi', 0, 1, 'branch', 'Mutagenist', 'notable', 0, -1118, '{mutagenist_grow}', 'mutagenist', 50, null, 'flaskmaster', '{"lifesteal":0.04,"hp_pct":0.08}', null, null, null, null, null, null),
('mutagenist_x4', 'mutagenist', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', -66, -1202, '{mutagenist_x3}', 'mutagenist', 55, null, 'flaskmaster', '{"lifesteal":0.02}', null, null, null, null, null, null),
('mutagenist_x5', 'mutagenist', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Mutagenist', 'minor', 66, -1202, '{mutagenist_x3}', 'mutagenist', 60, null, 'flaskmaster', '{"hp_pct":0.06}', null, null, null, null, null, null),
('mutagenist_x6', 'mutagenist', 1, 63, 'New and Different', 'The mirror has asked you to stop.', 'multi', 0, 1, 'branch', 'Mutagenist', 'keystone', 0, -1292, '{mutagenist_x4,mutagenist_x5}', 'mutagenist', 65, null, 'flaskmaster', '{"hp_pct":0.15,"low:shield":0.2,"hurt:dmg":0.1}', null, null, null, null, null, null),
('smokemaker_fork_a', 'smokemaker', 1, 64, 'Thicker', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'fork', 248, 58, '{b_flaskmaster_fork}', 'smokemaker', 20, null, 'flaskmaster', '{"weak:taken":-0.09}', null, null, null, null, 'smokemaker_fork', null),
('smokemaker_fork_b', 'smokemaker', 1, 65, 'Thinner', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'fork', 314, 58, '{b_flaskmaster_fork}', 'smokemaker', 20, null, 'flaskmaster', '{"evade:dmg":0.25}', null, null, null, null, 'smokemaker_fork', null),
('smokemaker_n0', 'smokemaker', 1, 66, 'Smokemaker', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 476, -231, '{b_flaskmaster_fork,smokemaker_fork_a,smokemaker_fork_b}', 'smokemaker', 20, null, 'flaskmaster', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('smokemaker_k0', 'smokemaker', 1, 67, 'Smokemaker', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'notable', 590, -490, '{smokemaker_n0}', 'smokemaker', 20, null, 'flaskmaster', '{"dodge":0.06}', null, 'smokemaker_cap', null, null, null, null),
('smokemaker_n1', 'smokemaker', 1, 68, 'Smokemaker', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 484, -534, '{smokemaker_k0}', 'smokemaker', 22, null, 'flaskmaster', '{"dodge":0.015}', null, 'smokemaker_cap', null, null, null, null),
('smokemaker_m1', 'smokemaker', 1, 69, 'Soft Soles', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'notable', 440, -640, '{smokemaker_n1}', 'smokemaker', 20, null, 'flaskmaster', '{"dodge":0.025,"crit":0.015}', 'm_soft_soles', 'smokemaker_cap', null, null, null, null),
('smokemaker_x1', 'smokemaker', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 484, -746, '{smokemaker_m1}', 'smokemaker', 28, null, 'flaskmaster', '{"dodge":0.024}', null, 'smokemaker_cap', null, null, null, null),
('smokemaker_grow', 'smokemaker', 1, 71, 'Quiet Exits', 'Three doors, two windows and a chimney.', 'multi', 0, 1, 'branch', 'Smokemaker', 'grow', 590, -790, '{smokemaker_x1}', 'smokemaker', 30, null, 'flaskmaster', '{"dodge":0.05}', null, 'smokemaker_cap', null, null, null, '{"deed":"clean","goal":60,"steps":6}'),
('smokemaker_x2', 'smokemaker', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 696, -746, '{smokemaker_grow}', 'smokemaker', 32, null, 'flaskmaster', '{"weaken":0.048}', null, 'smokemaker_cap', null, null, null, null),
('smokemaker_m2', 'smokemaker', 1, 73, 'Soot in Every Pocket', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'notable', 740, -640, '{smokemaker_x2}', 'smokemaker', 25, null, 'flaskmaster', '{"weaken":0.04,"dmg_shadow":0.05}', 'm_soot_in_every_pocket', 'smokemaker_cap', null, null, null, null),
('smokemaker_n2', 'smokemaker', 1, 74, 'Smokemaker', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 696, -534, '{smokemaker_m2,smokemaker_k0}', 'smokemaker', 25, null, 'flaskmaster', '{"weaken":0.04}', null, 'smokemaker_cap', null, null, null, null),
('smokemaker_cap', 'smokemaker', 1, 75, 'Nobody There', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'keystone', 590, -640, '{smokemaker_k0,smokemaker_grow}', 'smokemaker', 35, null, 'flaskmaster', '{"weaken":0.16}', null, null, '{"evade:shield":0.04}', 8, null, null),
('smokemaker_x3', 'smokemaker', 1, 76, 'They Hit the Coat Rack', 'It had it coming.', 'multi', 0, 1, 'branch', 'Smokemaker', 'notable', 590, -908, '{smokemaker_grow}', 'smokemaker', 50, null, 'flaskmaster', '{"dodge":0.04,"weaken":0.08}', null, null, null, null, null, null),
('smokemaker_x4', 'smokemaker', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 524, -992, '{smokemaker_x3}', 'smokemaker', 55, null, 'flaskmaster', '{"dodge":0.024}', null, null, null, null, null, null),
('smokemaker_x5', 'smokemaker', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Smokemaker', 'minor', 656, -992, '{smokemaker_x3}', 'smokemaker', 60, null, 'flaskmaster', '{"weaken":0.048}', null, null, null, null, null, null),
('smokemaker_x6', 'smokemaker', 1, 79, 'Smoke Without Fire', 'People say there is no such thing. You sell it by the jar.', 'multi', 0, 1, 'branch', 'Smokemaker', 'keystone', 590, -1082, '{smokemaker_x4,smokemaker_x5}', 'smokemaker', 65, null, 'flaskmaster', '{"weaken":0.12,"first:taken":-0.4,"weak:dmg":0.08}', null, null, null, null, null, null),
('gilder_fork_a', 'gilder', 1, 80, 'Pure', null, 'multi', 0, 1, 'branch', 'Gilder', 'fork', 445, 320, '{b_flaskmaster_fork}', 'gilder', 20, null, 'flaskmaster', '{"full:dmg":0.12}', null, null, null, null, 'gilder_fork', null),
('gilder_fork_b', 'gilder', 1, 81, 'Plated', null, 'multi', 0, 1, 'branch', 'Gilder', 'fork', 511, 320, '{b_flaskmaster_fork}', 'gilder', 20, null, 'flaskmaster', '{"shield:taken":-0.09}', null, null, null, null, 'gilder_fork', null),
('gilder_n0', 'gilder', 1, 82, 'Gilder', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 814, 247, '{b_flaskmaster_fork,gilder_fork_a,gilder_fork_b}', 'gilder', 20, null, 'flaskmaster', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gilder_k0', 'gilder', 1, 83, 'Gilder', null, 'multi', 0, 1, 'branch', 'Gilder', 'notable', 1010, 110, '{gilder_n0}', 'gilder', 20, null, 'flaskmaster', '{"skill_pct":0.15}', null, 'gilder_cap', null, null, null, null),
('gilder_n1', 'gilder', 1, 84, 'Gilder', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 904, 66, '{gilder_k0}', 'gilder', 22, null, 'flaskmaster', '{"skill_pct":0.038}', null, 'gilder_cap', null, null, null, null),
('gilder_m1', 'gilder', 1, 85, 'Assay Office', null, 'multi', 0, 1, 'branch', 'Gilder', 'notable', 860, -40, '{gilder_n1}', 'gilder', 20, null, 'flaskmaster', '{"skill_pct":0.07,"gold_pct":0.1}', 'm_assay_office', 'gilder_cap', null, null, null, null),
('gilder_x1', 'gilder', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 904, -146, '{gilder_m1}', 'gilder', 28, null, 'flaskmaster', '{"skill_pct":0.06}', null, 'gilder_cap', null, null, null, null),
('gilder_grow', 'gilder', 1, 87, 'A Purse for Each Year', 'You have not opened them. You like the sound.', 'multi', 0, 1, 'branch', 'Gilder', 'grow', 1010, -190, '{gilder_x1}', 'gilder', 30, null, 'flaskmaster', '{"gold_pct":0.3,"skill_pct":0.05}', null, 'gilder_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('gilder_x2', 'gilder', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 1116, -146, '{gilder_grow}', 'gilder', 32, null, 'flaskmaster', '{"def_pct":0.05}', null, 'gilder_cap', null, null, null, null),
('gilder_m2', 'gilder', 1, 89, 'Coin Under the Tongue', null, 'multi', 0, 1, 'branch', 'Gilder', 'notable', 1160, -40, '{gilder_x2}', 'gilder', 25, null, 'flaskmaster', '{"def_pct":0.05,"res_all":0.03}', 'm_coin_under_the_tongue', 'gilder_cap', null, null, null, null),
('gilder_n2', 'gilder', 1, 90, 'Gilder', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 1116, 66, '{gilder_m2,gilder_k0}', 'gilder', 25, null, 'flaskmaster', '{"def_pct":0.038}', null, 'gilder_cap', null, null, null, null),
('gilder_cap', 'gilder', 1, 91, 'Royal Warrant', null, 'multi', 0, 1, 'branch', 'Gilder', 'keystone', 1010, -40, '{gilder_k0,gilder_grow}', 'gilder', 35, null, 'flaskmaster', '{"def_pct":0.15}', null, null, '{"start:shield":0.1}', 8, null, null),
('gilder_x3', 'gilder', 1, 92, 'Even the Spoons', 'Soup has been difficult.', 'multi', 0, 1, 'branch', 'Gilder', 'notable', 1010, -308, '{gilder_grow}', 'gilder', 50, null, 'flaskmaster', '{"skill_pct":0.08,"def_pct":0.08}', null, null, null, null, null, null),
('gilder_x4', 'gilder', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 944, -392, '{gilder_x3}', 'gilder', 55, null, 'flaskmaster', '{"skill_pct":0.06}', null, null, null, null, null, null),
('gilder_x5', 'gilder', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Gilder', 'minor', 1076, -392, '{gilder_x3}', 'gilder', 60, null, 'flaskmaster', '{"def_pct":0.05}', null, null, null, null, null, null),
('gilder_x6', 'gilder', 1, 95, 'Statue Garden', 'They look so surprised.', 'multi', 0, 1, 'branch', 'Gilder', 'keystone', 1010, -482, '{gilder_x4,gilder_x5}', 'gilder', 65, null, 'flaskmaster', '{"def_pct":0.112,"kill:shield":0.1,"mix:pow":0.08}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

update public.perks set fx = '{"a_dex":4}', name = 'Dexterity' where id = 'w_p30';

update public.perks set fx = '{"a_dex":4}', name = 'Dexterity' where id = 'w_p31';

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('loose_steam', 'artificer', 1, 'Loose Steam', 'a blow wounds you', 'A jet of steam hits back for 65% of your attack and leaves the foe Burning.', 'Something was going to give. It gave.', '{hit}', false, 12, 4, 'fire', '{"hit":0.65,"opens":"burning"}'),
('behind_the_machine', 'artificer', 2, 'Behind the Machine', 'an announced blow comes', 'The blow is halved and a shield worth 16% of your health goes up.', 'The machine is insured. The rest is not.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"shield":0.16}'),
('the_red_button', 'artificer', 3, 'The Red Button', 'you fall below 35% health', 'Everything goes off at once: 150% of your attack, and a shield worth 10% of your health.', 'There was a note next to it. Too late for the note.', '{low}', false, 24, 10, 'fire', '{"hit":1.5,"shield":0.1}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'artificer_'), 'artificer', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('artificer_role_siegewright', 'artificer', 'class', 'Blueprints', 'Siegewright only. Your machines and creatures hit harder.', 'pet', 0.05, 8, 450, 10, 4, 'siegewright', null, 19),
('artificer_role_flaskmaster', 'artificer', 'class', 'Clean Glass', 'Flaskmaster only. More skill damage.', 'skill_dmg', 0.03, 8, 450, 10, 4, 'flaskmaster', null, 20),
('study_m_steady_hands', 'artificer', 'class', 'Study: Steady Hands', 'The bonuses of the Steady Hands mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_steady_hands', 20),
('study_m_leather_apron', 'artificer', 'class', 'Study: Leather Apron', 'The bonuses of the Leather Apron mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_leather_apron', 21),
('study_m_singed_eyebrows', 'artificer', 'class', 'Study: Singed Eyebrows', 'The bonuses of the Singed Eyebrows mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_singed_eyebrows', 22),
('study_m_pockets_full_of_screws', 'artificer', 'class', 'Study: Pockets Full of Screws', 'The bonuses of the Pockets Full of Screws mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_pockets_full_of_screws', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('artificer', 'class', 'Siegewright'),
('artificer', 'class2', 'Flaskmaster')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('artificer_a', 5, 'blow', 2, 1, null, null, 'Spring in the Step'),
('artificer_b', 5, 'mend', null, null, 0.1, null, 'Little Barrel')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_artificer_a_0', 'class', 'artificer', 0, 'Bolted Collar', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_artificer_a_1', 'class', 'artificer', 1, 'Carries the Toolbox', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_artificer_a_2', 'class', 'artificer', 2, 'Steel Teeth', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_artificer_a_3', 'class', 'artificer', 3, 'Fetches the Hammer', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_artificer_a_4', 'class', 'artificer', 4, 'Knows the Weak Rivet', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_artificer_a_5', 'class', 'artificer', 5, 'Spring in the Step', 'Skill, every 5 turns: a pounce off a spring for 200% damage.', 1, 'skill', '{"sk_artificer_a":1}'),
('cls_artificer_a_6', 'class', 'artificer', 6, 'Mostly Original Parts', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_artificer_b_0', 'class2', 'artificer', 0, 'Tested on It First', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_artificer_b_1', 'class2', 'artificer', 1, 'It Liked the Green One', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_artificer_b_2', 'class2', 'artificer', 2, 'Glows a Little', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_artificer_b_3', 'class2', 'artificer', 3, 'Smells the Wrong Bottle', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_artificer_b_4', 'class2', 'artificer', 4, 'Licks the Spoon', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_artificer_b_5', 'class2', 'artificer', 5, 'Little Barrel', 'Skill, every 5 turns: brings the little barrel and heals you for 10%.', 1, 'skill', '{"sk_artificer_b":1}'),
('cls_artificer_b_6', 'class2', 'artificer', 6, 'Nobody Knows What It Was', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('brass_porter', 'Brass Porter', '🤖', 'guardian', 'physical', 'thumps', 0.95, 0.3, 1, 0, true, 9, 2100, 440, 'Somebody left it at the inn to pay for a room. It carries bags, opens doors and stands in front of people.', 6, 'artificer')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_artificer'), s.city, 'Artificer trainer', s.kind, 'artificer', s.area, s.x + -6, s.y + 6, null, s.sort + 2, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'artificer', 'Artificer trainer', f.kind, 'artificer', f.area, 75, 80, 'A workshop with thick walls and a thin roof. The roof is cheaper to replace.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 39, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_artificer', 'artificer', 'Three Good Springs', 'There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.', 1, 'kill', 'moss_beetle', 3, 1, 15, 30, true, 1, 'artificer')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('crossbow', 'Crossbow', 'crossbow', 2, true, false, 0, 0, 0, 0.2, 0, 0.95, 4, 'Two-handed, with bolts of its own. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%.', 20, 'dex', 0, 0, 0, 1, 0.5)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('crossbows', 'Crossbows', 'weapon', 'Crossbows, for the Artificer.', 29)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_crossbow_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'crossbow', t.armor_type, 'crossbows', t.prof_level,
       0, 0, t.spirit, t.dex, 0, 0, 0, 0, 0, 0, t.req_dex, t.spell_power
  from (values (1, 'Willow Crossbow'), (2, 'Yew Crossbow'), (3, 'Ironwood Crossbow'), (4, 'Bogoak Crossbow'), (5, 'Emberwood Crossbow'), (6, 'Stormwood Crossbow'), (7, 'Thornwood Crossbow'), (8, 'Ghostbark Crossbow'), (9, 'Skyroot Crossbow'), (10, 'Heartwood Crossbow')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_goggles_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'Everything looks a little better through them. Mostly further away.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, 0, t.spirit, t.dex, 0, 0, 0, 0, 0, 0, t.req_dex, t.spell_power
  from (values (1, 'Tin Goggles'), (2, 'Copper Goggles'), (3, 'Brass Goggles'), (4, 'Smoked Goggles'), (5, 'Riveted Goggles'), (6, 'Stormglass Goggles'), (7, 'Quartz Goggles'), (8, 'Obsidian Goggles'), (9, 'Skyglass Goggles'), (10, 'Starlens Goggles')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, dex, value, flavor, wtype, prof) values
('cracked_crossbow', 'Cracked Crossbow', 'weapon', 'trash', 1, 4, 1, 2, 'The crack is where the good ideas get in.', 'crossbow', 'crossbows') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, dex, intellect, value, flavor, wtype, prof, prof_level, req_dex) values
('scarecrows_argument', 'Scarecrow''s Argument', 'weapon', 'common', 6, 16, 3, 0, 39, 'The crows did not believe the hat.', 'crossbow', 'crossbows', 5, 6),
('cellar_door_opener', 'Cellar Door Opener', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'Knocking is slower.', 'crossbow', 'crossbows', 10, 12),
('tax_collector', 'Tax Collector', 'weapon', 'common', 16, 40, 4, 1, 224, 'It asks once, from forty paces.', 'crossbow', 'crossbows', 20, 17),
('second_opinion', 'Second Opinion', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'It usually agrees with the first.', 'crossbow', 'crossbows', 30, 23),
('widows_doorbell', 'Widow''s Doorbell', 'weapon', 'common', 26, 64, 5, 1, 559, 'He came home late. She had been practising.', 'crossbow', 'crossbows', 40, 28),
('saint_of_small_holes', 'Saint of Small Holes', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'Patron of sieves, colanders and people who stood too close.', 'crossbow', 'crossbows', 50, 33),
('letter_of_dismissal', 'Letter of Dismissal', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'Short, clear, effective at once.', 'crossbow', 'crossbows', 50, 39),
('harbourmasters_no', 'Harbourmaster''s No', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'The ship did not dock.', 'crossbow', 'crossbows', 60, 45),
('argument_against_wings', 'Argument Against Wings', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'So far nobody has come down to discuss it.', 'crossbow', 'crossbows', 60, 52),
('kiln_sister', 'Kiln Sister', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'The stock is warm. It is always warm.', 'crossbow', 'crossbows', 70, 58),
('patience_of_the_deep', 'Patience of the Deep', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'It was loaded before the mountain was.', 'crossbow', 'crossbows', 70, 65),
('final_draft', 'Final Draft', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'All the earlier versions exploded.', 'crossbow', 'crossbows', 80, 71)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, dex = excluded.dex, intellect = excluded.intellect, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_dex = excluded.req_dex;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_ashcross', 'scarecrows_argument', 0.02),
('hh_ash_cellars', 'cellar_door_opener', 0.02),
('briar_downs_place', 'tax_collector', 0.02),
('dune_sea', 'second_opinion', 0.02),
('echo_caves', 'widows_doorbell', 0.02),
('kp_honey_firesands', 'saint_of_small_holes', 0.02),
('kp_marlabbey', 'letter_of_dismissal', 0.02),
('cp_drowncove', 'harbourmasters_no', 0.02),
('cp_sunkcrag', 'argument_against_wings', 0.02),
('cp_salt_fire_pits', 'kiln_sister', 0.02),
('cp_saltpit', 'patience_of_the_deep', 0.02),
('cp_motherbarb', 'final_draft', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'fletcher' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_crossbow'), 'shop_featherhat', 'shop_goggles'), s.price, s.sort + 2
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('plank_' || r.tier, 2, 'ingot_' || r.tier, 1), r.gold, r.tier, 1000 + r.tier, 'woodworking', r.prof_level, 'ranged'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_crossbow') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 40, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_goggles') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_crossbow'), 'shop_featherhat', 'shop_goggles') item_id, z.chance
    from public.zone_loot z where z.item_id like 'shop\_lute\_%' or z.item_id like 'shop\_featherhat\_%'
), fresh as (
  select n.* from n where not exists (select 1 from public.zone_loot z where z.zone_id = n.zone_id and z.item_id = n.item_id)
), k as (
  select f.zone_id, s.t / (s.t + sum(f.chance)) k from fresh f
    join (select zone_id, sum(chance) t from public.zone_loot where item_id like 'shop\_%' group by 1) s using (zone_id) group by f.zone_id, s.t
), cut as (
  update public.zone_loot z set chance = round(z.chance * k.k, 5) from k where k.zone_id = z.zone_id and z.item_id like 'shop\_%' returning 1
)
insert into public.zone_loot (zone_id, item_id, chance) select f.zone_id, f.item_id, round(f.chance * k.k, 5) from fresh f join k using (zone_id);
insert into public.monster_loot (monster_id, item_id, chance)
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_crossbow'), 'shop_featherhat', 'shop_goggles'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''mimic'' then array[3,7,3,6,6,2,3]', 'when ''mimic'' then array[3,7,3,6,6,2,3] when ''artificer'' then array[3,3,6,7,6,2,3]');
select pg_temp.patch('public.class_name(text)', 'when ''mimic'' then ''Mimic''', 'when ''mimic'' then ''Mimic'' when ''artificer'' then ''Artificer''');
select pg_temp.patch('public.class_weapon(text)', 'when ''mimic'' then ''dock_chain''', 'when ''mimic'' then ''dock_chain'' when ''artificer'' then ''cracked_crossbow''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''mimic'' then 15', 'when ''mimic'' then 15 when ''artificer'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''mimic'' then 15', 'when ''mimic'' then 15 when ''artificer'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''mimic'' then 10 + c.level * 3', 'when ''mimic'' then 10 + c.level * 3 when ''artificer'' then 10 + c.level * 3');
select pg_temp.patch('public.summon_shape(text)', 'when p_name in (''Hatchlings'')', 'when p_name in (''Bolt Turret'', ''Repeater'') then ''{"hpf":0.12,"reach":4}''
    when p_name in (''Siege Ballista'') then ''{"hpf":0.16,"reach":6}''
    when p_name in (''Lightning Coil'') then ''{"hpf":0.12,"reach":3}''
    when p_name in (''Folding Wall'') then ''{"hpf":0.30,"reach":1,"taunt":true}''
    when p_name in (''Battering Ram'') then ''{"hpf":0.18,"reach":1}''
    when p_name in (''Tin Soldiers'') then ''{"hpf":0.18,"reach":1,"taunt":true}''
    when p_name in (''Powder Keg'') then ''{"hpf":0.10,"reach":1}''
    when p_name in (''Grand Contraption'') then ''{"hpf":0.30,"reach":3,"taunt":true}''
    when p_name in (''Hatchlings'')');
select pg_temp.patch('public.recipe_station(public.recipes)', 't.wtype = ''bow'' then ''ranged''', 't.wtype in (''bow'', ''crossbow'') then ''ranged''');
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', '''totem'', ''lute'') then mat := ''plank''', '''totem'', ''lute'', ''crossbow'') then mat := ''plank''');
insert into public.class_balance (class, dmg, hp) values ('artificer', 1, 1) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('press_mach', 0.08, 'how much stronger each Pressure makes a machine'),
  ('press_mix', 0.05, 'how much stronger each Pressure makes a mixture'),
  ('press_min', 3, 'the least Pressure that can be vented'),
  ('burst_x', 0.5, 'the blow of a bursting boiler, in attacks for each Pressure'),
  ('burst_self', 0.18, 'the part of max HP a bursting boiler takes from its hero'),
  ('mach_siege', 1, 'how much harder the machines of a Siegewright hit'),
  ('part_x', 0.5, 'how much stronger each part after the first makes a machine')
on conflict (key) do nothing;

-- Skills in no slot: they belong to the class (or the subclass) and nobody learns or wears them.
select pg_temp.patch('public.skill_open(public.characters, public.skills)', '(s.scope in (''class'', ''echo'') and s.class = c.class)', '(s.scope in (''class'', ''echo'') and s.class = c.class)
      or (s.scope = ''kit'' and s.class = c.class and (s.role is null or s.role = c.role))');
select pg_temp.patch('public.learn_skill(text)', '  if s.scope = ''echo'' then   /* v0350 */', '  if s.scope = ''kit'' then   /* v0351 */
    raise exception ''You carry this one already'' using detail = public.err_ev(''e_kit_yours'', ''[]''::jsonb);
  end if;
  if s.scope = ''echo'' then   /* v0350 */');
select pg_temp.patch('public.battle_skills(public.battles)', 'from public.character_skills cs
    join public.skills s', 'from (select x.character_id, x.skill_id, x.sigils, x.equipped from public.character_skills x where x.character_id = b.character_id
          union all select b.character_id, k.id, ''{}'', true from public.skills k where k.scope = ''kit'' and k.class = b.hero ->> ''class'') cs   /* v0351 */
    join public.skills s');
select pg_temp.patch('public.pvp_skills(uuid)', 'from o cross join public.character_skills cs', 'from o cross join (select x.character_id, x.skill_id, x.sigils, x.equipped from public.character_skills x where x.character_id = cid
          union all select h.id, k.id, ''{}'', true from public.characters h join public.skills k on k.class = h.class and k.scope = ''kit'' where h.id = cid) cs   /* v0351 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The boiler, the vials
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''ravener'' then ''hunger''', 'when ''siegewright'' then ''steam'' when ''flaskmaster'' then ''flask''   /* v0351 */
    when ''ravener'' then ''hunger''');
select pg_temp.patch('public.cm_kind(text, text)', '    else null end', '    else case when cls = ''artificer'' then ''steam'' end /* v0351: the boiler is there from the first level */ end');
select pg_temp.patch('public.cm_new(text, text)', 'jsonb_strip_nulls(jsonb_build_object(''k'', public.cm_kind(cls, p_role), ''c'', cls, ''n'', 0))',
  'jsonb_strip_nulls(jsonb_build_object(''k'', public.cm_kind(cls, p_role), ''c'', cls, ''n'', 0, ''v'', case when p_role = ''flaskmaster'' then ''{"e":2,"h":2,"b":2,"q":2}''::jsonb end /* v0351 */))');
select pg_temp.patch('public.cm_top(jsonb)', 'case cm ->> ''k'' when ''hunger''', 'case cm ->> ''k'' when ''steam'' then 10 + public.cm_x(cm, ''press:cap'')::int when ''flask'' then 10 + public.cm_x(cm, ''press:cap'')::int /* v0351 */ when ''hunger''');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''hunger'' then jsonb_build_object', '    when ''steam'' then jsonb_build_object(''name'', ''Pressure'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''flask'' then jsonb_build_object(''name'', ''Pressure'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''hunger'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''hunger'', ''likeness'']', '''hunger'', ''likeness'', ''press'', ''mach'', ''vial'', ''mix'']');

/* n vials fill up, always the emptiest one first. */
create or replace function public.vial_fill(cm jsonb, p_n int) returns jsonb language plpgsql immutable set search_path = public as $$
declare k text; v jsonb := cm -> 'v'; top int := 3 + public.cm_x(cm, 'vial:cap')::int;
begin
  if v is null then return cm; end if;
  for i in 1 .. p_n loop
    select e.key into k from jsonb_each_text(v) e where e.value::int < top order by e.value::int, position(e.key in 'ehbq') limit 1;
    exit when k is null;
    v := v || jsonb_build_object(k, (v ->> k)::int + 1);
  end loop;
  return cm || jsonb_build_object('v', v);
end $$;
/* Are both reagents of a mixture there? */
create or replace function public.vial_has(cm jsonb, p_mix text) returns boolean language plpgsql immutable set search_path = public as $$
declare a text := left(p_mix, 1); z text := right(p_mix, 1);
begin
  return coalesce(case when a = z then (cm -> 'v' ->> a)::int >= 2 else (cm -> 'v' ->> a)::int >= 1 and (cm -> 'v' ->> z)::int >= 1 end, false);
end $$;
create or replace function public.vial_spend(cm jsonb, p_mix text) returns jsonb language plpgsql immutable set search_path = public as $$
declare v jsonb := cm -> 'v'; k text;
begin
  foreach k in array array[left(p_mix, 1), right(p_mix, 1)] loop v := v || jsonb_build_object(k, greatest(0, (v ->> k)::int - 1)); end loop;
  return cm || jsonb_build_object('v', v);
end $$;

select pg_temp.patch('public.cm_refuse(jsonb, public.skills, integer, numeric, numeric)', '  if sk.fx ? ''finale'' and (cm -> ''song'') is null', '  if sk.fx ? ''vent'' and public.cm_i(cm, ''n'') < 3 then return format(''%s needs 3 Pressure'', sk.name); end if;   /* v0351 */
  if sk.fx ? ''mix'' and not public.vial_has(cm, sk.fx ->> ''mix'') then return format(''There is not enough left in your vials for %s'', sk.name); end if;
  if sk.fx ? ''finale'' and (cm -> ''song'') is null');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  case k
    when ''grit'' then', '  if k in (''steam'', ''flask'') then   /* v0351 */
    if sk.fx ? ''vent'' then
      m := m * n;
      lg := lg || to_jsonb(format(''You let the steam out: %s Pressure in one blow.'', n));
    elsif sk.fx ? ''mix'' then
      if public.rnd() < public.cm_x(cm, ''vial:free'') then lg := lg || to_jsonb(''A drop was enough: your vials stay full.''::text);
      else cm := public.vial_spend(cm, sk.fx ->> ''mix''); end if;
      cm := cm || jsonb_build_object(''mx'', public.seen_with(cm -> ''mx'', sk.fx ->> ''mix''));
    end if;
  end if;
  case k
    when ''grit'' then');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  case k
    when ''grit'' then', '  if k in (''steam'', ''flask'') then   /* v0351: defending lets some out, everything else heats it up */
    if kind = ''guard'' or (kind = ''skill'' and sk.guard) then n := greatest(0, n - 2 + coalesce((sk.fx ->> ''steam'')::int, 0));
    elsif kind = ''skill'' and sk.fx ? ''vent'' then n := least(n, public.cm_x(cm, ''press:keep'')::int);
    elsif kind = ''skill'' and sk.fx ? ''cool'' then n := greatest(0, n - (sk.fx ->> ''cool'')::int);
    elsif kind = ''skill'' then n := least(public.cm_top(cm), n + 1 + coalesce((sk.fx ->> ''steam'')::int, 0)); end if;
    cm := cm || jsonb_build_object(''n'', n);
    if kind = ''skill'' and sk.fx ? ''brew'' then cm := public.vial_fill(cm, (sk.fx ->> ''brew'')::int); end if;
  end if;
  case k
    when ''grit'' then');
select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  cm := public.cm_feed(cm, 1);', '  if k in (''steam'', ''flask'') then   /* v0351 */
    cm := public.vial_fill(cm, 1);
    if n + 1 >= public.cm_top(cm) then
      rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''burst'', ''n'', public.cm_top(cm))); cm := cm || ''{"n": 0}'';
    else cm := cm || jsonb_build_object(''n'', n + 1); end if;
  end if;
  cm := public.cm_feed(cm, 1);');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ->> ''k'' = ''likeness'' and sk.fx ? ''echo''', '    when sk.fx ? ''vent'' then case when public.cm_i(cm, ''n'') + 2 >= public.cm_top(cm) and public.cm_x(cm, ''press:safe'') < 0.5 then 93 else 0 end   /* v0351 */
    when cm ->> ''k'' = ''likeness'' and sk.fx ? ''echo''');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Machines
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.mach_top(cm jsonb) returns int language plpgsql immutable set search_path = public as $$ begin return 3 + public.cm_x(cm, 'mach:parts')::int; end $$;
create or replace function public.mach_room(cm jsonb) returns int language plpgsql immutable set search_path = public as $$ begin return 2 + public.cm_x(cm, 'mach:count')::int; end $$;
/* How much Pressure (and the tree) adds to what a machine does. */
create or replace function public.mach_x(cm jsonb, p jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  if not p ? 'part' or cm is null then return 1; end if;
  return (1 + public.ct('press_mach') * case when cm ->> 'k' in ('steam', 'flask') then public.cm_i(cm, 'n') else 0 end)
    * (1 + public.cm_x(cm, 'mach:pow') + case when p ? 'turns' then 0 else public.ct('mach_siege') end);   -- the ones that never run down are a Siegewright's
end $$;
/* A machine with this many parts, freshly repaired. */
create or replace function public.mach_part(p jsonb, p_parts int) returns jsonb language plpgsql stable set search_path = public as $$
declare p1 numeric := coalesce((p ->> 'p1')::numeric, (p ->> 'power')::numeric); h1 numeric := coalesce((p ->> 'h1')::numeric, (p ->> 'max_hp')::numeric); h int;
begin
  p := p || jsonb_build_object('part', p_parts, 'p1', p1, 'power', round(p1 * (1 + public.ct('part_x') * (p_parts - 1)), 4), 'icon', '⚙');
  if h1 is not null then
    h := least(1000000000, round(h1 * (1 + 0.15 * (p_parts - 1))))::int;
    p := p || jsonb_build_object('h1', h1, 'max_hp', h, 'hp', h);
  end if;
  return p;
end $$;
/* The parts of the machine a skill builds: 0 while it does not stand. */
create or replace function public.mach_n(pets jsonb, p_skill text) returns int language sql immutable as $$
  select coalesce((select (e.p ->> 'part')::int from jsonb_array_elements(coalesce(pets, '[]'::jsonb)) e(p)
                    where e.p ->> 'id' = 'summon_' || p_skill and e.p ? 'part' and coalesce((e.p ->> 'hp')::numeric, 1) > 0), 0)
$$;
create or replace function public.mach_count(pets jsonb) returns int language sql immutable as $$
  select count(*)::int from jsonb_array_elements(coalesce(pets, '[]'::jsonb)) e(p) where e.p ? 'part' and coalesce((e.p ->> 'hp')::numeric, 1) > 0
$$;
/* What a list of creatures looks like once a machine was built: {pets, part, gone: names taken apart for lack of room}. */
create or replace function public.mach_built(pets jsonb, p_skill text, p_had int, cm jsonb, p_stays boolean) returns jsonb language plpgsql stable set search_path = public as $$
declare i int; n int := least(public.mach_top(cm), p_had + 1); p jsonb; gone jsonb := '[]'::jsonb; k int;
begin
  select (e.i - 1)::int into i from jsonb_array_elements(coalesce(pets, '[]'::jsonb)) with ordinality e(p, i) where e.p ->> 'id' = 'summon_' || p_skill limit 1;
  if i is null then return null; end if;
  p := public.mach_part(pets -> i, n);
  if p_stays then p := p - 'turns' - 'max_turns'; end if;
  pets := jsonb_set(pets, array[i::text], p);
  while public.mach_count(pets) > public.mach_room(cm) loop
    select (e.i - 1)::int into k from jsonb_array_elements(pets) with ordinality e(p, i) where e.p ? 'part' and e.p ->> 'id' <> 'summon_' || p_skill order by e.i limit 1;
    exit when k is null;
    gone := gone || jsonb_build_array(pets -> k ->> 'name'); pets := pets - k;
  end loop;
  return jsonb_build_object('pets', pets, 'part', n, 'gone', gone);
end $$;
/* What blowing machines up adds to a blow: {pets, x: attacks, names}. The best one, or all of them. */
create or replace function public.mach_scrap(pets jsonb, p_x numeric, p_all boolean, cm jsonb) returns jsonb language plpgsql stable set search_path = public as $$
declare e record; n int := 0; names text[] := '{}'; ids text[] := '{}';
begin
  for e in select z.p, (z.p ->> 'part')::int + case when z.p ->> 'fuse' is not null then 2 else 0 end parts from jsonb_array_elements(coalesce(pets, '[]'::jsonb)) z(p)
            where z.p ? 'part' and coalesce((z.p ->> 'hp')::numeric, 1) > 0 order by 2 desc, (z.p ->> 'power')::numeric desc limit case when p_all then 9 else 1 end loop
    n := n + e.parts; names := names || (e.p ->> 'name'); ids := ids || (e.p ->> 'id');
  end loop;
  if n = 0 then return null; end if;
  return jsonb_build_object('x', round(p_x * n * (1 + public.cm_x(cm, 'mach:scrap')), 3), 'names', array_to_string(names, ', '),
    'pets', coalesce((select jsonb_agg(z.p order by z.i) from jsonb_array_elements(pets) with ordinality z(p, i) where not z.p ->> 'id' = any (ids)), '[]'::jsonb));
end $$;

select pg_temp.patch('public.battle_pets_act(public.battles)', '* public.foe_marked(b.m_state, b.turn) /* v0350 */;', '* public.foe_marked(b.m_state, b.turn) /* v0350 */ * public.mach_x(public.b_cm(b), p) /* v0351 */;');
select pg_temp.patch('public.battle_pets_act(public.battles)', '        gone := gone || (p ->> ''name'');', '        if p ? ''part'' then   /* v0351 */
          if b.status = ''active'' then b.log := b.log || public.log_ev(b.turn, ''pet'', ''l_machine_stops'', jsonb_build_array(p ->> ''name''), format(''%s: the last wheel stops turning.'', p ->> ''name'')); end if;
          continue;
        end if;
        gone := gone || (p ->> ''name'');');
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)', '      bits := bits || format(''%s %s to fight for %s turns (%s HP)'', sk.summon, public.summon_verb(sk.summon, ''rises'', ''rise''), sk.dot_turns, sm ->> ''hp'');',
  '      bits := bits || case when sk.fx ? ''machine'' then format(''%s is built (%s HP)'', sk.summon, sm ->> ''hp'') /* v0351 */ else format(''%s %s to fight for %s turns (%s HP)'', sk.summon, public.summon_verb(sk.summon, ''rises'', ''rise''), sk.dot_turns, sm ->> ''hp'') end;');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights, integer, integer, public.skills)', 'tb := tb || format(''%s rise to fight for %s for %s turns'', sk.summon, a ->> ''name'', sk.dot_turns);', 'tb := tb || case when sk.fx ? ''machine'' then format(''%s is built for %s'', sk.summon, a ->> ''name'') /* v0351 */ else format(''%s rise to fight for %s for %s turns'', sk.summon, a ->> ''name'', sk.dot_turns) end;');

/* Every machine strikes once, now. */
create or replace function public.machines_work(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare keep jsonb := b.pets; k text;
begin
  if b.status <> 'active' or public.mach_count(keep) = 0 then return b; end if;
  k := b.monster_id;
  b.pets := (select jsonb_agg(e.p - 'turns' order by e.i) from jsonb_array_elements(keep) with ordinality e(p, i) where e.p ? 'part');
  b := public.battle_pets_act(b);
  b.pets := (select jsonb_agg(case when z.p ? 'eng' then e.p || jsonb_build_object('eng', z.p -> 'eng') else e.p end order by e.i)
               from jsonb_array_elements(keep) with ordinality e(p, i) left join jsonb_array_elements(b.pets) z(p) on z.p ->> 'id' = e.p ->> 'id' and e.p ? 'part');
  return b;
end $$;

/* The boiler bursts: over the foe, over the hero (never to death) and over the machines. */
create or replace function public.boiler_burst(b public.battles, p_n int) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); h int;
begin
  if b.status <> 'active' then return b; end if;
  h := least(b.hero_hp - 1, round(b.hero_max_hp * public.ct('burst_self') * greatest(0, 1 - public.cm_x(cm, 'press:safe'))))::int;
  b := public.b_cm_set(b, cm || '{"n": 0}');
  if h > 0 then b.hero_hp := b.hero_hp - h; end if;
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_boiler_bursts', jsonb_build_array(greatest(0, h)), format('The boiler bursts! It costs you %s HP.', greatest(0, h)));
  b.pets := coalesce((select jsonb_agg(case when e.p ? 'part' and e.p ? 'hp' then e.p || jsonb_build_object('hp', greatest(1, round((e.p ->> 'hp')::numeric - (e.p ->> 'max_hp')::numeric * 0.35))) else e.p end order by e.i)
                        from jsonb_array_elements(b.pets) with ordinality e(p, i)), '[]'::jsonb);
  return public.cm_m_dmg(b, public.hn(b, 'atk') * public.ct('burst_x') * p_n * (1 + public.cm_x(cm, 'press:burst')), 'fire', 'The boiler');
end $$;
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''cleanse'' then', '    elsif t = ''burst'' then b := public.boiler_burst(b, (x ->> ''n'')::int);   /* v0351 */
    elsif t = ''cleanse'' then');

do $$ begin
  if to_regprocedure('public.battle_use_skill_v0350(public.battles, public.skills)') is null then
    alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0350;
  end if;
  if to_regprocedure('public.pvp_use_skill_v0350(public.pvp_fights, integer, integer, public.skills)') is null then
    alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0350;
  end if;
end $$;
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare fx jsonb := coalesce(sk.fx, '{}'::jsonb); cm jsonb := public.b_cm(b); had int; r jsonb; nm text; n int; tn int := b.turn;
begin
  if b.status <> 'active' or not fx ?| array['machine', 'fit', 'work', 'scrap', 'burst', 'wind', 'mix'] then return public.battle_use_skill_v0350(b, sk); end if;
  if fx ? 'mix' then sk := public.skill_scaled(sk, 1 + public.ct('press_mix') * public.cm_i(cm, 'n') + public.cm_x(cm, 'mix:pow')); end if;
  if fx ? 'machine' then had := public.mach_n(b.pets, sk.id); end if;
  if fx ? 'scrap' then
    r := public.mach_scrap(b.pets, (fx ->> 'scrap')::numeric, fx ? 'all', cm);
    if r is not null then
      b.pets := r -> 'pets'; sk.mult := sk.mult + (r ->> 'x')::numeric;
      b.log := b.log || public.log_ev(tn, 'hero', 'l_machine_scrap', jsonb_build_array(r ->> 'names', round((r ->> 'x')::numeric * 100)), format('%s goes up with the blow: +%s%% damage.', r ->> 'names', round((r ->> 'x')::numeric * 100)));
    end if;
    r := null;
  end if;

  b := public.battle_use_skill_v0350(b, sk);

  cm := public.b_cm(b);
  if fx ? 'machine' then r := public.mach_built(b.pets, sk.id, had, cm, b.hero ->> 'role' = 'siegewright'); end if;
  if r is not null then
    b.pets := r -> 'pets';
    if fx ? 'fuse' then b.pets := (select jsonb_agg(case when e.p ->> 'id' = 'summon_' || sk.id then e.p || '{"fuse": 1}' else e.p end order by e.i) from jsonb_array_elements(b.pets) with ordinality e(p, i)); end if;
    if (r ->> 'part')::int > 1 then
      b.log := b.log || public.log_ev(tn, 'pet', 'l_machine_part', jsonb_build_array(sk.summon, r ->> 'part', public.mach_top(cm)), format('%s has %s parts of %s now.', sk.summon, r ->> 'part', public.mach_top(cm)));
    end if;
    for nm in select jsonb_array_elements_text(r -> 'gone') loop
      b.log := b.log || public.log_ev(tn, 'pet', 'l_machine_room', jsonb_build_array(nm), format('There is no room for more: %s is taken apart.', nm));
    end loop;
  end if;
  if fx ? 'fit' and public.mach_count(b.pets) > 0 then
    b.pets := (select jsonb_agg(case when e.p ? 'part' then public.mach_part(e.p, least(public.mach_top(cm), (e.p ->> 'part')::int + 1)) else e.p end order by e.i) from jsonb_array_elements(b.pets) with ordinality e(p, i));
    b.log := b.log || public.log_ev(tn, 'pet', 'l_machine_fit', '[]'::jsonb, 'Your machines get a part each, and all their dents are out.');
  end if;
  if fx ? 'wind' then
    n := (fx ->> 'wind')::int;
    b.skill_cds := coalesce((select jsonb_object_agg(key, case when key = sk.id then value::int else greatest(0, value::int - n) end) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  end if;
  if fx ? 'work' then b := public.machines_work(b); end if;
  if fx ? 'burst' then b := public.boiler_burst(b, greatest(6, public.cm_i(cm, 'n'))); end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. What Auto-Battle does with all of it
-- ---------------------------------------------------------------------------------------------------------------
/* Is this the moment for a skill of an Artificer? */
create or replace function public.mach_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
declare cm jsonb; n int; low boolean := b.monster_hp < b.monster_max_hp * 0.35;
begin
  if b.hero ->> 'class' is distinct from 'artificer' then return true; end if;
  cm := public.b_cm(b);
  if s.fx ? 'vent' then
    n := public.cm_i(cm, 'n');
    return (n + 2 >= public.cm_top(cm) and public.cm_x(cm, 'press:safe') < 0.5) or b.monster_hp < public.hn(b, 'atk') * s.mult * n * 0.7;
  elsif s.fx ? 'machine' then
    n := public.mach_n(b.pets, s.id);
    return case when n > 0 then n < public.mach_top(cm) and (not low or s.mult > 0) else s.mult > 0 or (public.mach_count(b.pets) < public.mach_room(cm) and not low) end;
  elsif s.fx ? 'fit' then return exists (select 1 from jsonb_array_elements(b.pets) e(p) where e.p ? 'part' and ((e.p ->> 'part')::int < public.mach_top(cm) or (e.p ->> 'hp')::numeric < (e.p ->> 'max_hp')::numeric * 0.5));
  elsif s.fx ? 'scrap' then return low or b.monster_hp < public.hn(b, 'atk') * 5 or exists (select 1 from jsonb_array_elements(b.pets) e(p) where e.p ? 'fuse');
  elsif s.fx ? 'burst' then return public.cm_i(cm, 'n') >= 6 and (b.hero_hp > b.hero_max_hp * 0.35 or low);
  elsif s.fx ? 'brew' and s.mult = 0 then return (select sum(e.value::int) from jsonb_each_text(coalesce(cm -> 'v', '{"e":0}')) e) <= 6;
  end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and (s.summon is null or not exists (select 1 from jsonb_array_elements(b.pets) p where p ->> ''id'' = ''summon_'' || s.id))',
  '     and (s.summon is null or s.fx ? ''machine'' or not exists (select 1 from jsonb_array_elements(b.pets) p where p ->> ''id'' = ''summon_'' || s.id))
     and public.mach_wise(b, s)   /* v0351 */');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when s.summon is not null and not exists', '       + case when s.fx ? ''vent'' then case when public.cm_priority(f -> ''cm'', s) > 0 then 90 else 0 end   /* v0351 */
              when s.fx ? ''machine'' and f -> ''cm'' ->> ''k'' = ''flask'' then 0   -- a Flaskmaster throws, it does not build
              when s.fx ? ''machine'' and public.mach_n(f -> ''pets'', s.id) = 1 then 30
              when s.summon is not null and not exists');
-- A heal for a friend looks at the vials too.
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)', '         where s.heal_pct > 0 and public.skill_for_one(s::public.skills)', '         where s.heal_pct > 0 and s.scope <> ''kit'' /* v0351 */ and public.skill_for_one(s::public.skills)');
do $$ declare src text := pg_get_functiondef('public.party_auto_pick(public.battles, public.party_fights, jsonb)'::regprocedure); begin
  if position('v0351' in src) = 0 then
    src := replace(src, 'coalesce((b.skill_cds ->> k.id)::int, 0) = 0', 'public.cm_refuse(public.b_cm(b), k, b.turn, b.hero_hp, b.hero_max_hp) is null and coalesce((b.skill_cds ->> k.id)::int, 0) = 0');
    execute replace(src, E'\nbegin\n', E'\nbegin   -- v0351: vials can be empty\n');
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Mixtures that were found
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.mix_learn(cid uuid, p_mixes text[]) returns int language plpgsql security definer set search_path = public as $$
declare s record; n int := 0;
begin
  for s in select k.fx ->> 'mix' m, k.name from public.skills k join public.characters c on c.id = cid
            where k.scope = 'kit' and k.fx ->> 'mix' = any (p_mixes) and not k.fx ->> 'mix' = any (c.mixes) order by k.sort loop
    update public.characters set mixes = mixes || s.m where id = cid;
    perform public.write_log(cid, 'level', format('A new page in your recipe book: %s.', s.name));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.mix_learn(uuid, text[]) from public, anon, authenticated;
-- The fight is closed in one write and the last throw saved in the next, so both are looked at.
create or replace function public.battle_mixes() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.character_id is not null then
    perform public.mix_learn(new.character_id, array(select jsonb_array_elements_text(new.h_state -> 'cm' -> 'mx')));
  end if;
  return null;
end $$;
drop trigger if exists zz_battle_mixes on public.battles;
create trigger zz_battle_mixes after update on public.battles for each row
  when (new.status = 'won' and new.h_state -> 'cm' ? 'mx' and (old.status <> 'won' or old.h_state is distinct from new.h_state)) execute function public.battle_mixes();

-- ---------------------------------------------------------------------------------------------------------------
-- 8. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''ravener'' then 1.35', 'when ''siegewright'' then 1.7 when ''flaskmaster'' then 2.2 /* v0351 */ when ''ravener'' then 1.35');
/* A machine in the ring; in the battle for a land they stand on good ground. */
create or replace function public.mach_ring(p public.pvp_fights, f jsonb, x jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  return public.mach_x(f -> 'cm', x) * case when x ? 'part' and p.siege_id is not null then 1.25 else 1 end;
end $$;
select pg_temp.patch('public.pvp_turn_over_v0170(public.pvp_fights, integer)', 'p := public.pvp_hit(p, i, ti, (x ->> ''power'')::numeric, false,', 'p := public.pvp_hit(p, i, ti, (x ->> ''power'')::numeric * public.mach_ring(p, f, x) /* v0351 */, false,');
select pg_temp.patch('public.pvp_turn_over_v0170(public.pvp_fights, integer)', 'p := public.pvp_say(p, ''info'', format(''%s''''s %s fade away.'', f ->> ''name'', x ->> ''name''));', 'p := public.pvp_say(p, ''info'', case when x ? ''part'' then format(''%s''''s %s stops working.'', f ->> ''name'', x ->> ''name'') /* v0351 */ else format(''%s''''s %s fade away.'', f ->> ''name'', x ->> ''name'') end);');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', 'jsonb_build_object(''name'', x -> ''name'', ''turns'', x -> ''turns'')', 'jsonb_build_object(''name'', x -> ''name'', ''turns'', x -> ''turns'', ''part'', x -> ''part'' /* v0351 */)');
create or replace function public.boiler_burst_p(p public.pvp_fights, ai int, ti int, p_n int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; cm jsonb := a -> 'cm'; d int;
begin
  if p.status <> 'active' then return p; end if;
  d := least(public.pvp_fn(a, 'hp') - 1, round(public.pvp_fn(a, 'max') * public.ct('burst_self') * greatest(0, 1 - public.cm_x(cm, 'press:safe'))))::int;
  p := public.pvp_put(p, ai, jsonb_build_object('cm', cm || '{"n": 0}', 'hp', public.pvp_fn(a, 'hp') - greatest(0, d)));
  p := public.pvp_say(p, a ->> 'side', format('The boiler of %s bursts! It costs them %s HP.', a ->> 'name', greatest(0, d)));
  if ti is not null and p.state -> 'f' -> ti ->> 'out' is null and p.state -> 'f' -> ti ->> 'side' <> a ->> 'side' then
    p := public.pvp_hit(p, ai, ti, public.ct('burst_x') * p_n * (1 + public.cm_x(cm, 'press:burst')), false, format('The boiler of %s hits', a ->> 'name'), 'fire', true);
  end if;
  return p;
end $$;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''cleanse'' then', '    elsif tx = ''burst'' then p := public.boiler_burst_p(p, ai, ti, (x ->> ''n'')::int);   /* v0351 */
    elsif tx = ''cleanse'' then');
create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; fx jsonb := coalesce(sk.fx, '{}'::jsonb); cm jsonb := a -> 'cm'; side text := a ->> 'side'; nm text := a ->> 'name'; foe boolean; had int; r jsonb; x jsonb; n int; w text;
begin
  if p.status <> 'active' or not fx ?| array['machine', 'fit', 'work', 'scrap', 'burst', 'wind', 'mix'] then return public.pvp_use_skill_v0350(p, ai, ti, sk); end if;
  if fx ? 'mix' then sk := public.skill_scaled(sk, 1 + public.ct('press_mix') * public.cm_i(cm, 'n') + public.cm_x(cm, 'mix:pow')); end if;
  if fx ? 'machine' then had := public.mach_n(a -> 'pets', sk.id); end if;
  if fx ? 'scrap' then
    r := public.mach_scrap(a -> 'pets', (fx ->> 'scrap')::numeric, fx ? 'all', cm);
    if r is not null then
      p := public.pvp_put(p, ai, jsonb_build_object('pets', r -> 'pets')); sk.mult := sk.mult + (r ->> 'x')::numeric;
      p := public.pvp_say(p, side, format('%s blows up %s: +%s%% damage.', nm, r ->> 'names', round((r ->> 'x')::numeric * 100)));
    end if;
    r := null;
  end if;

  p := public.pvp_use_skill_v0350(p, ai, ti, sk);

  if p.status <> 'active' then return p; end if;
  a := p.state -> 'f' -> ai; cm := a -> 'cm';
  if fx ? 'machine' then r := public.mach_built(a -> 'pets', sk.id, had, cm, a ->> 'role' = 'siegewright'); end if;
  if r is not null then
    x := r -> 'pets';
    if fx ? 'fuse' then x := (select jsonb_agg(case when e.p ->> 'id' = 'summon_' || sk.id then e.p || '{"fuse": 1}' else e.p end order by e.i) from jsonb_array_elements(x) with ordinality e(p, i)); end if;
    p := public.pvp_put(p, ai, jsonb_build_object('pets', x));
    if (r ->> 'part')::int > 1 then p := public.pvp_say(p, side, format('%s adds a part to %s: %s of %s.', nm, sk.summon, r ->> 'part', public.mach_top(cm))); end if;
  end if;
  if fx ? 'fit' and public.mach_count(a -> 'pets') > 0 then
    p := public.pvp_put(p, ai, jsonb_build_object('pets', (select jsonb_agg(case when e.p ? 'part' then public.mach_part(e.p, least(public.mach_top(cm), (e.p ->> 'part')::int + 1)) else e.p end order by e.i) from jsonb_array_elements(a -> 'pets') with ordinality e(p, i))));
    p := public.pvp_say(p, side, format('%s adds a part to every machine.', nm));
  end if;
  if fx ? 'wind' then
    n := (fx ->> 'wind')::int;
    p := public.pvp_put(p, ai, jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, case when key = sk.id then value::int else greatest(0, value::int - n) end) from jsonb_each_text(a -> 'cds')), '{}'::jsonb)));
  end if;
  foe := ti is not null and p.state -> 'f' -> ti ->> 'side' <> side;
  if fx ? 'work' then
    n := case when foe then ti else public.pvp_target(p, ai, -1) end;
    for x in select e from jsonb_array_elements(coalesce(p.state -> 'f' -> ai -> 'pets', '[]'::jsonb)) e where e ? 'part' loop
      exit when p.status <> 'active' or n is null or p.state -> 'f' -> n ->> 'out' is not null;
      w := format('%s''s %s %s', nm, x ->> 'name', coalesce(x ->> 'verb', 'strikes'));
      p := public.pvp_hit(p, ai, n, (x ->> 'power')::numeric * public.mach_ring(p, p.state -> 'f' -> ai, x), false, w, coalesce(x ->> 'dtype', 'physical'), true);
    end loop;
    p := public.pvp_check_end(p);
  end if;
  if fx ? 'burst' and p.status = 'active' then
    p := public.boiler_burst_p(p, ai, case when foe then ti else public.pvp_target(p, ai, -1) end, greatest(6, public.cm_i(cm, 'n')));
    p := public.pvp_check_end(p);
  end if;
  return p;
end $$;

-- ---- Ukrainian (written by scripts/l10n0261/gen.mjs) ----
-- Interface, patch notes and journal lines (152)
with t(k, uk, src) as (values
  ('Pressure', 'Тиск', 'Pressure'),
  ('Every turn adds 1 Pressure, and so does every skill. Each point makes your machines 8% stronger and your mixtures 5%.', 'Кожен хід додає 1 Тиску, і кожне вміння теж. Кожна одиниця робить ваші машини на 8% сильнішими, а суміші на 5%.', 'Every turn adds 1 Pressure, and so does every skill. Each point makes your machines 8% stronger and your mixtures 5%.'),
  ('When it reaches the top, the boiler bursts at the start of your turn: a hard blow to the foe, 18% of your own max HP, and dents in every machine. Defending lets 2 out. The valve lets out everything in one blow.', 'Коли стрілка доходить до краю, котел вибухає на початку вашого ходу: важкий удар по ворогові, 18% ваших власних макс. ОЗ і вм''ятини в кожній машині. Захист випускає 2. Клапан випускає все одним ударом.', 'When it reaches the top, the boiler bursts at the start of your turn: a hard blow to the foe, 18% of your own max HP, and dents in every machine. Defending lets 2 out. The valve lets out everything in one blow.'),
  ('Your reagents', 'Ваші реагенти', 'Your reagents'),
  ('Tap two reagents, or the same one twice.', 'Торкніться двох реагентів або одного двічі.', 'Tap two reagents, or the same one twice.'),
  ('Put it back', 'Покласти назад', 'Put it back'),
  ('Recipes you know', 'Відомі вам рецепти', 'Recipes you know'),
  ('It bursts when your next turn begins. Let the steam out, or defend.', 'Він вибухне, щойно почнеться ваш наступний хід. Випустіть пару або захищайтеся.', 'It bursts when your next turn begins. Let the steam out, or defend.'),
  ('One more skill and it bursts.', 'Ще одне вміння, і він вибухне.', 'One more skill and it bursts.'),
  ('The needle is in the red.', 'Стрілка в червоному.', 'The needle is in the red.'),
  ('The steam is up.', 'Пара піднялася.', 'The steam is up.'),
  ('Still cold.', 'Ще холодний.', 'Still cold.'),
  ('Pressure {0} of {1}', 'Тиск: {0} з {1}', 'Pressure {0} of {1}'),
  ('Mixtures +{0}%', 'Суміші +{0}%', 'Mixtures +{0}%'),
  ('Machines +{0}%', 'Машини +{0}%', 'Machines +{0}%'),
  ('needs 3 Pressure', 'потрібно 3 Тиску', 'needs 3 Pressure'),
  ('{0}% fire damage', '{0}% шкоди вогнем', '{0}% fire damage'),
  ('{0} of {1} mixtures found.', 'Знайдено сумішей: {0} з {1}.', '{0} of {1} mixtures found.'),
  ('{0} and…', '{0} і…', '{0} and…'),
  ('Never mixed before', 'Такого ви ще не змішували', 'Never mixed before'),
  ('Only one way to find out.', 'Дізнатися можна лише в один спосіб.', 'Only one way to find out.'),
  ('Throw it', 'Кинути', 'Throw it'),
  ('part|parts', 'деталь|деталі|деталей', 'part|parts'),
  ('{0} {1}: use its skill again to add one and repair it', '{0} {1}: застосуйте її вміння знову, щоб додати ще одну й полагодити машину', '{0} {1}: use its skill again to add one and repair it'),
  ('on Hearthmoor Isle. Its story teaches you the game step by step, up to level 6; then a ship takes you to the banner you choose, one way. Next you choose your race. Your class comes in the town, from one of its class trainers.', 'на острові Гартмур. Його історія крок за кроком навчить вас грати, до 6 рівня; потім корабель відвезе вас до обраного прапора, в один бік. Далі ви обираєте расу. Клас ви отримаєте в місті, в одного з наставників класів.', 'on Hearthmoor Isle. Its story teaches you the game step by step, up to level 6; then a ship takes you to the banner you choose, one way. Next you choose your race. Your class comes in the town, from one of its class trainers.'),
  ('The classes', 'Класи гри', 'The classes'),
  ('you are dazed', 'ви приголомшені', 'you are dazed'),
  ('skills are sealed', 'уміння запечатано', 'skills are sealed'),
  ('not enough in the vials', 'у склянках замало', 'not enough in the vials'),
  ('⚙ all {0} parts are on: this repairs it', '⚙ усі деталі ({0}) на місці: це її полагодить', '⚙ all {0} parts are on: this repairs it'),
  ('⚙ adds part {0} of {1} and repairs it', '⚙ додає деталь {0} з {1} і лагодить машину', '⚙ adds part {0} of {1} and repairs it'),
  ('⚙ no room: your oldest machine is taken apart', '⚙ немає місця: найстарішу машину буде розібрано', '⚙ no room: your oldest machine is taken apart'),
  ('⚙ no machine stands: only the blow itself', '⚙ жодна машина не стоїть: буде лише сам удар', '⚙ no machine stands: only the blow itself'),
  ('Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to join a class (see the Classes category).', 'Кожен герой починає <strong>без класу</strong>: море викинуло його біля Уламків «Чайки» під Гартмуром. Уже з 1 рівня виконайте завдання посвяти в наставника у кварталі майстрів класів, щоб здобути клас (див. розділ «Класи»).', 'Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to join a class (see the Classes category).'),
  ('🎭 The classes', '🎭 Класи гри', '🎭 The classes'),
  ('A <strong>specialization</strong> is the family of skills you master inside your subclass: every subclass has <strong>five</strong> to choose from, each with its own way to fight (they are listed below, and the picker on the Skill tree shows their skills). Each has <strong>8 specialist skills</strong> (levels 20, 22, 24, 27, 30, 33, 36 and 40; the classes added since the Mimic have 4, because their own mechanics do the rest) and a crown of its own on the subclass branch, with 2 masteries and 2 keystones. A hero follows <strong>one</strong> specialization; the old second specialization is gone.', '<strong>Спеціалізація</strong> це родина умінь, яку ви опановуєте у своєму підкласі. Кожен підклас має <strong>п''ять</strong> на вибір, і кожна б''ється по-своєму (їх перелічено нижче, а вибір на вкладці дерева навичок показує їхні вміння). Кожна має <strong>8 умінь спеціаліста</strong> (рівні 20, 22, 24, 27, 30, 33, 36 і 40; у класів, доданих починаючи з Міміка, їх 4, бо решту роблять їхні власні механіки) та власну крону на гілці підкласу, з 2 майстерностями й 2 ключовими каменями. Герой іде <strong>однією</strong> спеціалізацією; колишньої другої більше немає.', 'A <strong>specialization</strong> is the family of skills you master inside your subclass: every subclass has <strong>five</strong> to choose from, each with its own way to fight (they are listed below, and the picker on the Skill tree shows their skills). Each has <strong>8 specialist skills</strong> (levels 20, 22, 24, 27, 30, 33, 36 and 40; the classes added since the Mimic have 4, because their own mechanics do the rest) and a crown of its own on the subclass branch, with 2 masteries and 2 keystones. A hero follows <strong>one</strong> specialization; the old second specialization is gone.'),
  ('⚙ The boiler, machines and mixtures', '⚙ Котел, машини й суміші', '⚙ The boiler, machines and mixtures'),
  ('<strong>Pressure.</strong> Every Artificer carries a boiler, from level 1. It gains 1 Pressure every turn and 1 for every skill, some skills add more. Every point makes machines 8% stronger and mixtures 5%. The dial above your actions shows it, with the last three points in red.', '<strong>Тиск.</strong> Кожен Механік носить котел, з 1 рівня. Він набирає 1 Тиску щоходу й 1 за кожне вміння, деякі вміння додають більше. Кожна одиниця робить машини на 8% сильнішими, а суміші на 5%. Тиск показує циферблат над вашими діями, останні три поділки червоні.', '<strong>Pressure.</strong> Every Artificer carries a boiler, from level 1. It gains 1 Pressure every turn and 1 for every skill, some skills add more. Every point makes machines 8% stronger and mixtures 5%. The dial above your actions shows it, with the last three points in red.'),
  ('<strong>The burst.</strong> When the needle reaches the top (10), the boiler bursts at the start of your next turn: 50% of your attack for every point as fire damage to the foe, 18% of your own max HP to you, though never the last of it, and a third of its health off every machine. Then it is cold again.', '<strong>Вибух.</strong> Коли стрілка доходить до краю (10), котел вибухає на початку вашого наступного ходу: ворог отримує шкоду вогнем, 50% вашої атаки за кожну одиницю, ви втрачаєте 18% власних макс. ОЗ, хоча останнього він не забере, а кожна машина втрачає третину здоров''я. Потім він знову холодний.', '<strong>The burst.</strong> When the needle reaches the top (10), the boiler bursts at the start of your next turn: 50% of your attack for every point as fire damage to the foe, 18% of your own max HP to you, though never the last of it, and a third of its health off every machine. Then it is cold again.'),
  ('<strong>Letting it out.</strong> Defending lets out 2. <strong>Vent the Boiler</strong> (key V) is always with you, takes no slot and costs no mana: from 3 Pressure up it lets out everything in one blow of 40% for every point. It rests for a turn after that.', '<strong>Випустити пару.</strong> Захист випускає 2. Уміння <strong>Випустити пару</strong> (клавіша V) завжди з вами, не займає слота й не коштує мани: від 3 Тиску воно випускає все одним ударом, 40% за кожну одиницю. Потім хід відпочиває.', '<strong>Letting it out.</strong> Defending lets out 2. <strong>Vent the Boiler</strong> (key V) is always with you, takes no slot and costs no mana: from 3 Pressure up it lets out everything in one blow of 40% for every point. It rests for a turn after that.'),
  ('<strong>Machines</strong> are creatures you build with skills: they have health of their own, foes strike at them, and they strike after you. Use the same skill again and the machine gets another <strong>part</strong>, up to 3: 50% more damage and 15% more health for each, and it is repaired. Two machines stand at once; a third takes the place of the oldest. They run down after 6 turns, except those of a <strong>Siegewright</strong>: those stay until they are broken, and hit twice as hard.', '<strong>Машини</strong> це істоти, яких ви будуєте вміннями: вони мають власне здоров''я, вороги б''ють по них, а вони б''ють після вас. Застосуйте те саме вміння знову, і машина отримає ще одну <strong>деталь</strong>, до 3: кожна дає на 50% більше шкоди й на 15% більше здоров''я, а машину полагоджено. Водночас стоять дві машини; третя стає на місце найстарішої. За 6 ходів вони зупиняються, крім машин <strong>Облогового майстра</strong>: ті стоять, доки їх не зламають, і б''ють удвічі сильніше.', '<strong>Machines</strong> are creatures you build with skills: they have health of their own, foes strike at them, and they strike after you. Use the same skill again and the machine gets another <strong>part</strong>, up to 3: 50% more damage and 15% more health for each, and it is repaired. Two machines stand at once; a third takes the place of the oldest. They run down after 6 turns, except those of a <strong>Siegewright</strong>: those stay until they are broken, and hit twice as hard.'),
  ('<strong>Blowing them up.</strong> Some skills blow up your best machine, or all of them, for more damage with every part they had. In the battle for a land machines stand on good ground and hit 25% harder.', '<strong>Підривання.</strong> Деякі вміння підривають вашу найкращу машину або всі одразу: що більше на них було деталей, то більше шкоди. У битві за землю машини стоять на доброму ґрунті й б''ють на 25% сильніше.', '<strong>Blowing them up.</strong> Some skills blow up your best machine, or all of them, for more damage with every part they had. In the battle for a land machines stand on good ground and hit 25% harder.'),
  ('<strong>Mixtures.</strong> A <strong>Flaskmaster</strong> carries four reagents: Ember Salt, Hoar Glass, Bogwater and Quicksilver, up to 3 vials of each. Tap two of them in a fight, or the same one twice, and throw: ten mixtures in all. They cost two vials and nothing else. One vial fills up every turn, always the emptiest.', '<strong>Суміші.</strong> <strong>Зіллєвар</strong> носить чотири реагенти: Жарку сіль, Інеєве скло, Болотяну воду й Живе срібло, до 3 склянок кожного. У бою торкніться двох або одного двічі й кидайте: усього десять сумішей. Вони коштують дві склянки й більше нічого. Щоходу наповнюється одна склянка, завжди найпорожніша.', '<strong>Mixtures.</strong> A <strong>Flaskmaster</strong> carries four reagents: Ember Salt, Hoar Glass, Bogwater and Quicksilver, up to 3 vials of each. Tap two of them in a fight, or the same one twice, and throw: ten mixtures in all. They cost two vials and nothing else. One vial fills up every turn, always the emptiest.'),
  ('<strong>The recipe book</strong> on the Skills page is empty at first. Nobody tells you what a mixture does: throw it, win the fight, and it gets its page. Known mixtures have a button of their own in fights.', '<strong>Книга рецептів</strong> на сторінці «Уміння» спершу порожня. Ніхто не скаже вам, що робить суміш: киньте її, виграйте бій, і вона отримає свою сторінку. Відомі суміші мають у бою власну кнопку.', '<strong>The recipe book</strong> on the Skills page is empty at first. Nobody tells you what a mixture does: throw it, win the fight, and it gets its page. Known mixtures have a button of their own in fights.'),
  ('<strong>Auto-Battle</strong> builds, adds parts, mixes, and lets the steam out in time.', '<strong>Автобій</strong> будує, додає деталі, змішує і вчасно випускає пару.', '<strong>Auto-Battle</strong> builds, adds parts, mixes, and lets the steam out in time.'),
  ('<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most, needs no quiver. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all ten tiers.', '<strong>Арбалет і окуляри.</strong> Арбалет належить Механікові: дворучний, б''є Вправністю з 4 кроків (тож у загоні стоїть у задньому ряду), ігнорує 20% фізичного опору, на 5% повільніший за більшість, сагайдака не потребує. Бій ви починаєте на крок далі, а відступаючи, пускаєте прощальний болт на 50%. Його продає Лучник, а виготовляють його Обробкою деревини у Стрілецькій майстерні. Окуляри це легкий головний убір із Вправністю та Інтелектом, у всіх десяти тирах.', '<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most, needs no quiver. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all ten tiers.'),
  ('<strong>Artificer:</strong> Dexterity for everything, then Vitality, because the boiler takes its share of your health when it bursts. Watch the needle: build and mix while it climbs, and let the steam out two or three points before the top. A Siegewright wants two machines on the field as early as possible and then a part for each; a Flaskmaster learns the whole recipe book first, it takes ten throws.', '<strong>Механік:</strong> Вправність для всього, потім Живучість, бо котел, вибухаючи, забирає свою частку вашого здоров''я. Стежте за стрілкою: будуйте й змішуйте, доки вона повзе вгору, і випускайте пару за дві-три поділки до краю. Облоговому майстрові потрібні дві машини на полі якомога раніше, а тоді по деталі для кожної; Зіллєвар спершу вивчає всю книгу рецептів, на це йде десять кидків.', '<strong>Artificer:</strong> Dexterity for everything, then Vitality, because the boiler takes its share of your health when it bursts. Watch the needle: build and mix while it climbs, and let the steam out two or three points before the top. A Siegewright wants two machines on the field as early as possible and then a part for each; a Flaskmaster learns the whole recipe book first, it takes ten throws.'),
  ('Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (the table under Classes, Joining a class).', 'Найбільше ОЗ: 40 + 8 за рівень + 10 за кожне очко Живучості, плюс класовий бонус (таблиця в розділі «Класи», де йдеться про здобуття класу).', 'Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (the table under Classes, Joining a class).'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. The crests of the classes that are still to come are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Герби класів, які ще попереду, зачинені, а їхні землі відкриті для всіх. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. The crests of the classes that are still to come are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus (the table under Classes, Joining a class). Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.', '<strong>Мана</strong> (права половина вашої смуги) оплачує вміння. Найбільше мани: 30, плюс 2 за рівень, плюс 4 за кожне очко Духу, плюс класовий бонус (таблиця в розділі «Класи», де йдеться про здобуття класу). Мана <strong>не</strong> поповнюється після бою: наступний бій ви починаєте з тим, що лишилося. У бою вона відновлюється на 4% щоходу (більше з Духом і спорядженням), рахуючи смугу лише до 100 + 5 за рівень (150 на 10 рівні, 450 на 70): більша смуга це запас, який можна витратити, а не швидше джерело. Удар, що влучає у вас, дає 4% тієї самої смуги. Між боями мана повільно відновлюється, від нуля до повної за 5 хвилин (здоров''я за 2). Зілля мани, Зосередження, Медитація й тоніки з пояса відновлюють ману, а новий рівень заповнює її.', '<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus (the table under Classes, Joining a class). Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.'),
  ('Lutes and crossbows', 'Лютні й арбалети', 'Lutes and crossbows'),
  ('<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the second branch of its class from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.', '<strong>Дерево супутника</strong>: кожен супутник має власне дерево і власні очки, 1 за кожен рівень після першого (вкладка Герой › Супутники або таверна › Дерево). Гілки: перша гілка його класу і Захист для всіх; Міць із незвичайної; Узи (бонуси для вас, поки він б''ється поруч) із рідкісної; друга гілка його класу з епічної; Чуття з легендарної; Піднесений для міфічної. З рідкісністю гілки глибшають: визначні вузли на 4-му вузлі (незвичайна), уміння супутника на 6-му (епічна, він сам застосовує їх раз на кілька ходів), ключові вузли на 7-му (легендарна). Вузол відкривається, коли вузол над ним має ранг. Звільнити всі очки в таверні коштує 10 золота за рівень супутника.', '<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the second branch of its class from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3) and crossbows (two-handed, Dexterity, reach 4, with bolts of their own). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3) і арбалети (дворучні, Вправність, дальність 4, болти мають свої). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3) and crossbows (two-handed, Dexterity, reach 4, with bolts of their own). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes and chain blades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси й ланцюгові леза), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes and chain blades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Ranged Workshop</strong> (Ysolde Quill): bows, crossbows, lutes, arrows and light armor (with the light headgear of the classes).', '<strong>Стрілецька майстерня</strong> (Ізольда Квілл): луки, арбалети, лютні, стріли й легка броня (разом із легкими головними уборами класів).', '<strong>Ranged Workshop</strong> (Ysolde Quill): bows, crossbows, lutes, arrows and light armor (with the light headgear of the classes).'),
  ('Every class, its two subclasses and their ten specializations: what each one does and how to grow into it.', 'Кожен клас, два його підкласи та десять їхніх спеціалізацій: що вміє кожна і як до неї дорости.', 'Every class, its two subclasses and their ten specializations: what each one does and how to grow into it.'),
  ('Recipe book', 'Книга рецептів', 'Recipe book'),
  ('Always with you', 'Завжди з вами', 'Always with you'),
  ('These take no slot and nobody has to teach them to you.', 'Це не займає слотів, і вчити вас цьому нікому не треба.', 'These take no slot and nobody has to teach them to you.'),
  ('Two reagents make a mixture. In a fight, tap both and throw. A mixture gets its page here once you have won a fight in which you threw it.', 'Два реагенти дають суміш. У бою торкніться обох і кидайте. Суміш отримає тут свою сторінку, щойно ви виграєте бій, у якому її кинули.', 'Two reagents make a mixture. In a fight, tap both and throw. A mixture gets its page here once you have won a fight in which you threw it.'),
  ('3 Pressure or more', 'від 3 Тиску', '3 Pressure or more'),
  ('{0} and {1}: never mixed', '{0} і {1}: ще не змішували', '{0} and {1}: never mixed'),
  ('not now', 'не зараз', 'not now'),
  ('{0} parts', 'деталей: {0}', '{0} parts'),
  ('Attack with bows, crossbows, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.', 'Атака луками, арбалетами, кинджалами, кулаками, бойовими палицями й лютнями. Шанс критичного удару та влучність.', 'Attack with bows, crossbows, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.'),
  ('Ranger, Monk, Bard, Artificer', 'Рейнджер, Монах, Бард, Механік', 'Ranger, Monk, Bard, Artificer'),
  ('Bows, crossbows and lutes of every tier, with a rolled quality and rarity.', 'Луки, арбалети й лютні всіх тирів, із випадковою якістю та рідкісністю.', 'Bows, crossbows and lutes of every tier, with a rolled quality and rarity.'),
  ('Ember Salt', 'Жарка сіль', 'Ember Salt'),
  ('Hoar Glass', 'Інеєве скло', 'Hoar Glass'),
  ('Bogwater', 'Болотяна вода', 'Bogwater'),
  ('Quicksilver', 'Живе срібло', 'Quicksilver'),
  ('Odile Brasswick', 'Оділія Латунь', 'Odile Brasswick'),
  ('She waves before you are close enough to be waved at. Something behind her is hissing. She says it is meant to do that.', 'Вона махає вам ще до того, як ви підійшли достатньо близько. Позаду неї щось сичить. Вона каже, що так і має бути.', 'She waves before you are close enough to be waved at. Something behind her is hissing. She says it is meant to do that.'),
  ('Crossbows; light armor, the goggles', 'Арбалети; легка броня, окуляри', 'Crossbows; light armor, the goggles'),
  ('Machines that stay until they are broken and grow part by part; Pressure drives them.', 'Машини, що стоять, доки їх не зламають, і ростуть деталь за деталлю; рухає їх Тиск.', 'Machines that stay until they are broken and grow part by part; Pressure drives them.'),
  ('Your machines hit twice as hard as those of other Artificers and never run down: they stand until the foe breaks them. Use the skill of a machine again and it gets another part (up to 3): 50% stronger, 15% tougher, and repaired. Two machines stand at once. Every point of Pressure makes all of them 8% stronger.', 'Ваші машини б''ють удвічі сильніше за машини інших Механіків і ніколи не зупиняються: вони стоять, доки ворог їх не зламає. Застосуйте вміння машини знову, і вона отримає ще одну деталь (до 3): на 50% сильніша, на 15% міцніша й полагоджена. Водночас стоять дві машини. Кожна одиниця Тиску робить усі на 8% сильнішими.', 'Your machines hit twice as hard as those of other Artificers and never run down: they stand until the foe breaks them. Use the skill of a machine again and it gets another part (up to 3): 50% stronger, 15% tougher, and repaired. Two machines stand at once. Every point of Pressure makes all of them 8% stronger.'),
  ('Throw two of four reagents together: ten mixtures to find, no mana needed; Pressure makes them stronger.', 'Кидайте разом два з чотирьох реагентів: десять сумішей, які треба знайти, мана не потрібна; Тиск їх посилює.', 'Throw two of four reagents together: ten mixtures to find, no mana needed; Pressure makes them stronger.'),
  ('You carry four reagents, up to 3 vials of each. Any two of them, or the same one twice, make a mixture: ten of them, and nobody tells you what they do until you have thrown one and won. A mixture costs no mana and has no cooldown, only the two vials. One vial fills up every turn, always the emptiest. Every point of Pressure makes mixtures 5% stronger.', 'Ви носите чотири реагенти, до 3 склянок кожного. Будь-які два або один двічі дають суміш: їх десять, і ніхто не скаже, що вони роблять, доки ви не кинете суміш і не переможете. Суміш не коштує мани й не має перезарядки, лише дві склянки. Щоходу наповнюється одна склянка, завжди найпорожніша. Кожна одиниця Тиску робить суміші на 5% сильнішими.', 'You carry four reagents, up to 3 vials of each. Any two of them, or the same one twice, make a mixture: ten of them, and nobody tells you what they do until you have thrown one and won. A mixture costs no mana and has no cooldown, only the two vials. One vial fills up every turn, always the emptiest. Every point of Pressure makes mixtures 5% stronger.'),
  ('Pressure {0}/{1}', 'Тиск {0}/{1}', 'Pressure {0}/{1}'),
  ('The boiler heats up with every turn and every skill. Let the steam out in time, or it lets itself out.', 'Котел розігрівається з кожним ходом і кожним умінням. Випустіть пару вчасно, бо інакше вона вийде сама.', 'The boiler heats up with every turn and every skill. Let the steam out in time, or it lets itself out.'),
  ('You gain 1 Pressure every turn and 1 more for every skill (max 10). Every point makes your machines 8% stronger and your mixtures 5%. When it reaches the top, the boiler bursts at the start of your turn: 50% of your attack for every point to the foe, 18% of your own max HP to you (never the last of it), and dents in every machine. Defending lets 2 out. Vent the Boiler lets out all of it in one blow, from 3 Pressure up. Machines are creatures you build with skills; use the same skill again and the machine gets another part.', 'Щоходу ви отримуєте 1 Тиску і ще 1 за кожне вміння (до 10). Кожна одиниця робить ваші машини на 8% сильнішими, а суміші на 5%. Коли стрілка доходить до краю, котел вибухає на початку вашого ходу: ворогові 50% вашої атаки за кожну одиницю, вам 18% власних макс. ОЗ (останнього він не забере), а кожній машині вм''ятини. Захист випускає 2. «Випустити пару» випускає все одним ударом, від 3 Тиску. Машини це істоти, яких ви будуєте вміннями; застосуйте те саме вміння знову, і машина отримає ще одну деталь.', 'You gain 1 Pressure every turn and 1 more for every skill (max 10). Every point makes your machines 8% stronger and your mixtures 5%. When it reaches the top, the boiler bursts at the start of your turn: 50% of your attack for every point to the foe, 18% of your own max HP to you (never the last of it), and dents in every machine. Defending lets 2 out. Vent the Boiler lets out all of it in one blow, from 3 Pressure up. Machines are creatures you build with skills; use the same skill again and the machine gets another part.'),
  ('the Artificer trainer', 'наставниці механіків', 'the Artificer trainer'),
  ('🎭 Compare the classes', '🎭 Порівняти класи', '🎭 Compare the classes'),
  ('This decides how you fight. Look at all of them, pick one, and its trainer gives you a few easy fights to prove yourself.', 'Від цього залежить, як ви б''єтеся. Подивіться на всі, оберіть один, і його наставник дасть вам кілька легких боїв, щоб ви себе показали.', 'This decides how you fight. Look at all of them, pick one, and its trainer gives you a few easy fights to prove yourself.'),
  ('New in your recipe book: {0}.', 'Нове у вашій книзі рецептів: {0}.', 'New in your recipe book: {0}.'),
  ('The Artificer', 'Механік', 'The Artificer'),
  ('A tenth class: the Artificer. It shoots with Dexterity and a crossbow, and it carries a boiler on its back. Its trainer, Odile Brasswick, waits in the Class Masters district, and in every city that has class trainers.', 'Десятий клас: Механік. Він стріляє Вправністю з арбалета й носить на спині котел. Його наставниця, Оділія Латунь, чекає у кварталі майстрів класів і в кожному місті, де є наставники класів.', 'A tenth class: the Artificer. It shoots with Dexterity and a crossbow, and it carries a boiler on its back. Its trainer, Odile Brasswick, waits in the Class Masters district, and in every city that has class trainers.'),
  ('Pressure: the boiler heats up every turn and with every skill, and the hotter it is, the harder your machines and mixtures hit. At 10 it bursts over everyone, you included. Defend to let some steam out, or vent all of it at the foe.', 'Тиск: котел розігрівається щоходу й від кожного вміння, і що він гарячіший, то сильніше б''ють ваші машини й суміші. На 10 він вибухає на всіх, і на вас теж. Захищайтеся, щоб випустити трохи пари, або випустіть усю на ворога.', 'Pressure: the boiler heats up every turn and with every skill, and the hotter it is, the harder your machines and mixtures hit. At 10 it bursts over everyone, you included. Defend to let some steam out, or vent all of it at the foe.'),
  ('The Siegewright builds machines in the middle of a fight: a turret, a wall, a coil, a battering ram. Use the same skill again and the machine gets another part, up to three. A Siegewright''s machines never run down. They stand until somebody breaks them.', 'Облоговий майстер будує машини просто посеред бою: турель, стіну, котушку, таран. Застосуйте те саме вміння знову, і машина отримає ще одну деталь, до трьох. Машини Облогового майстра ніколи не зупиняються. Вони стоять, доки їх хтось не зламає.', 'The Siegewright builds machines in the middle of a fight: a turret, a wall, a coil, a battering ram. Use the same skill again and the machine gets another part, up to three. A Siegewright''s machines never run down. They stand until somebody breaks them.'),
  ('The Flaskmaster carries four reagents. Tap any two and throw. There are ten mixtures, nobody tells you what they do, and each one gets its page in your recipe book after a fight you win with it.', 'Зіллєвар носить чотири реагенти. Торкніться будь-яких двох і кидайте. Сумішей десять, ніхто не каже, що вони роблять, і кожна отримує сторінку у вашій книзі рецептів після бою, який ви з нею виграли.', 'The Flaskmaster carries four reagents. Tap any two and throw. There are ten mixtures, nobody tells you what they do, and each one gets its page in your recipe book after a fight you win with it.'),
  ('Mixtures cost no mana and have no cooldown. You can throw one every turn for as long as the vials last, and one vial fills up again each turn.', 'Суміші не коштують мани й не мають перезарядки. Кидати їх можна щоходу, доки вистачає склянок, а щоходу одна склянка наповнюється знову.', 'Mixtures cost no mana and have no cooldown. You can throw one every turn for as long as the vials last, and one vial fills up again each turn.'),
  ('Ten specializations: Turretmaster, Ironclad, Clockmaker, Saboteur and Boilermaker; Bombardier, Distiller, Mutagenist, Smokemaker and Gilder. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Турельник, Панцерник, Годинникар, Диверсант і Котляр; Бомбардир, Винокур, Мутагеніст, Димороб і Позолотник. Кожна має власні вміння, крону й листя на двох нових деревах підкласів зі 192 вузлами.', 'Ten specializations: Turretmaster, Ironclad, Clockmaker, Saboteur and Boilermaker; Bombardier, Distiller, Mutagenist, Smokemaker and Gilder. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('Machines, mixtures and the burst work in the ring and in battles for a land too. Auto-Battle builds, mixes and opens the valve in time.', 'Машини, суміші й вибух працюють і на арені, і в битвах за землю. Автобій будує, змішує і вчасно відкручує клапан.', 'Machines, mixtures and the burst work in the ring and in battles for a land too. Auto-Battle builds, mixes and opens the valve in time.'),
  ('New gear: crossbows, which reach 4 steps and go through part of the armor, and goggles, in all ten tiers, at the Fletcher, the Armorer and the workshops. Twelve crossbows with a name of their own wait in the wild.', 'Нове спорядження: арбалети, що б''ють на 4 кроки й пробивають частину броні, та окуляри, у всіх десяти тирах, у Лучника, Бронника й майстернях. Дванадцять арбалетів із власним ім''ям чекають у дикому краї.', 'New gear: crossbows, which reach 4 steps and go through part of the armor, and goggles, in all ten tiers, at the Fletcher, the Armorer and the workshops. Twelve crossbows with a name of their own wait in the wild.'),
  ('Also new: three answers, the Brass Porter for hire at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide about the boiler, the machines and the mixtures.', 'Також нове: три відповіді, Латунний носій, якого можна найняти в таверні, дерево супутника, уроки в наставниці та розділ посібника про котел, машини й суміші.', 'Also new: three answers, the Brass Porter for hire at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide about the boiler, the machines and the mixtures.'),
  ('The Artificer''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Механіка на Терновій Мережі відчинено. Його портрети ще малюють.', 'The Artificer''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('Machine', 'Машина', 'Machine'),
  ('{0} of attack each turn until it is broken', '{0} атаки щоходу, доки її не зламають', '{0} of attack each turn until it is broken'),
  ('{0} of attack each turn, for {1} turns', '{0} атаки щоходу (ходів: {1})', '{0} of attack each turn, for {1} turns'),
  ('Parts', 'Деталі', 'Parts'),
  ('use it again to add a part: 50% stronger, tougher and repaired', 'застосуйте знову, щоб додати деталь: на 50% сильніша, міцніша й полагоджена', 'use it again to add a part: 50% stronger, tougher and repaired'),
  ('Powder', 'Порох', 'Powder'),
  ('counts as two parts more when it is blown up', 'коли її підривають, рахується за дві деталі більше', 'counts as two parts more when it is blown up'),
  ('every machine gets one and is repaired', 'кожна машина отримує одну, і її полагоджено', 'every machine gets one and is repaired'),
  ('all your machines strike once more, at once', 'усі ваші машини одразу б''ють ще раз', 'all your machines strike once more, at once'),
  ('Blow up', 'Підрив', 'Blow up'),
  ('all your machines, +{0} damage for every part', 'усі ваші машини, +{0} шкоди за кожну деталь', 'all your machines, +{0} damage for every part'),
  ('your best machine, +{0} damage for every part', 'ваша найкраща машина, +{0} шкоди за кожну деталь', 'your best machine, +{0} damage for every part'),
  ('Burst', 'Вибух', 'Burst'),
  ('the boiler bursts at once, as if at 6 Pressure or more', 'котел вибухає одразу, ніби на 6 Тиску або вище', 'the boiler bursts at once, as if at 6 Pressure or more'),
  ('Steam', 'Пара', 'Steam'),
  ('+{0} Pressure more', 'ще +{0} Тиску', '+{0} Pressure more'),
  ('lets {0} Pressure out', 'випускає {0} Тиску', 'lets {0} Pressure out'),
  ('Vials', 'Склянки', 'Vials'),
  ('fills {0} of them, the emptiest first', 'наповнює {0}, найпорожніші першими', 'fills {0} of them, the emptiest first'),
  ('Clockwork', 'Годинниковий хід', 'Clockwork'),
  ('your other skills are ready {0} {1} sooner', 'інші ваші вміння готові на {0} {1} раніше', 'your other skills are ready {0} {1} sooner'),
  ('uses all your Pressure, 3 at least', 'витрачає весь ваш Тиск, щонайменше 3', 'uses all your Pressure, 3 at least'),
  ('Crossbows', 'Арбалети', 'Crossbows'),
  ('Builds things that hit for you. Dexterity and a crossbow; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.', 'Будує речі, що б''ють замість вас. Вправність і арбалет; машини, що ростуть деталь за деталлю, або склянки з усім, що лишилося, і котел, якому до «забагато» завжди бракує одного вміння.', 'Builds things that hit for you. Dexterity and a crossbow; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.'),
  ('Each point: +1.5 attack with bows, crossbows, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.', 'Кожне очко: +1,5 атаки луками, арбалетами, кинджалами, кастетами, лютнями й бойовими палицями (і голими кулаками Монаха), +0,25% шансу критичного удару та +0,1% влучності.', 'Each point: +1.5 attack with bows, crossbows, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.'),
  ('the boiler holds {0} more Pressure before it bursts', 'котел витримує на {0} більше Тиску, перш ніж вибухнути', 'the boiler holds {0} more Pressure before it bursts'),
  ('after you let the steam out, {0} Pressure stays', 'коли ви випускаєте пару, {0} Тиску лишається', 'after you let the steam out, {0} Pressure stays'),
  ('a bursting boiler hits the foe {0} harder', 'вибух котла б''є ворога на {0} сильніше', 'a bursting boiler hits the foe {0} harder'),
  ('a bursting boiler hurts you {0} less', 'вибух котла шкодить вам на {0} менше', 'a bursting boiler hurts you {0} less'),
  ('your machines are {0} stronger', 'ваші машини на {0} сильніші', 'your machines are {0} stronger'),
  ('a machine can have {0} more parts', 'машина може мати на {0} більше деталей', 'a machine can have {0} more parts'),
  ('{0} more machine can stand at once', 'водночас може стояти ще {0} машина', '{0} more machine can stand at once'),
  ('blown up, your machines do {0} more damage', 'підірвані машини завдають на {0} більше шкоди', 'blown up, your machines do {0} more damage'),
  ('you carry {0} more vial of every reagent', 'ви носите ще {0} склянку кожного реагенту', 'you carry {0} more vial of every reagent'),
  ('a mixture has a {0} chance to use no vials', 'суміш має шанс {0} не витратити склянок', 'a mixture has a {0} chance to use no vials'),
  ('your mixtures are {0} stronger', 'ваші суміші на {0} сильніші', 'your mixtures are {0} stronger'),
  ('{0} adds a part to {1}: {2} of {3}.', '{0} додає деталь: {1}, {2} з {3}.', '{0} adds a part to {1}: {2} of {3}.'),
  ('{0} adds a part to every machine.', '{0} додає деталь кожній машині.', '{0} adds a part to every machine.'),
  ('{0} blows up {1}: +{2}% damage.', '{0} підриває машину: {1}, +{2}% шкоди.', '{0} blows up {1}: +{2}% damage.'),
  ('{0} is built ({1} HP)', '{0} на місці ({1} ОЗ)', '{0} is built ({1} HP)'),
  ('{0} is built for {1}', '{0} на місці, господар: {1}', '{0} is built for {1}'),
  ('{0}''s {1} stops working.', '{1} зупиняється, господар: {0}.', '{0}''s {1} stops working.'),
  ('A drop was enough: your vials stay full.', 'Вистачило краплі: ваші склянки лишаються повними.', 'A drop was enough: your vials stay full.'),
  ('A new page in your recipe book: {0}.', 'Нова сторінка у вашій книзі рецептів: {0}.', 'A new page in your recipe book: {0}.'),
  ('Bolt Turret', 'Стрілкова турель', 'Bolt Turret'),
  ('Folding Wall', 'Розкладна стіна', 'Folding Wall'),
  ('Grand Contraption', 'Велика штукенція', 'Grand Contraption'),
  ('Lightning Coil', 'Громова котушка', 'Lightning Coil'),
  ('Powder Keg', 'Бочка пороху', 'Powder Keg'),
  ('Siege Ballista', 'Облогова баліста', 'Siege Ballista'),
  ('Tin Soldiers', 'Олов''яні солдатики', 'Tin Soldiers'),
  ('The boiler', 'Котел', 'The boiler'),
  ('The boiler of {0} bursts! It costs them {1} HP.', 'Котел вибухає, господар: {0}! Це коштує {1} ОЗ.', 'The boiler of {0} bursts! It costs them {1} HP.'),
  ('The boiler of {0} hits', 'Котел, що його носить {0}, б''є', 'The boiler of {0} hits'),
  ('There is not enough left in your vials for {0}', 'У ваших склянках замало, щоб зробити: {0}', 'There is not enough left in your vials for {0}'),
  ('You let the steam out: {0} Pressure in one blow.', 'Ви випускаєте пару: {0} Тиску одним ударом.', 'You let the steam out: {0} Pressure in one blow.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (7)
with t(k, uk, src) as (values
  ('l_boiler_bursts', 'Котел вибухає! Це коштує вам {0} ОЗ.', 'The boiler bursts! It costs you {0} HP.'),
  ('l_machine_fit', 'Ваші машини отримують по деталі, і всі вм''ятини вирівняно.', 'Your machines get a part each, and all their dents are out.'),
  ('l_machine_part', '{0}: тепер деталей {1} з {2}.', '{0} has {1} parts of {2} now.'),
  ('l_machine_room', 'Більше місця немає: {0} іде на запчастини.', 'There is no room for more: {0} is taken apart.'),
  ('l_machine_scrap', '{0} злітає в повітря разом з ударом: +{1}% шкоди.', '{0} goes up with the blow: +{1}% damage.'),
  ('l_machine_stops', '{0}: останнє коліщатко зупиняється.', '{0}: the last wheel stops turning.'),
  ('e_kit_yours', 'Це вже з вами', 'You carry this one already')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (390)
with t(k, uk, src) as (values
  ('Bolt Turret', 'Стрілкова турель', 'Bolt Turret'),
  ('Three legs and one opinion. Bolt Turret works for you and strikes every turn. Use it again to add a part.', 'Три ноги й одна думка. Стрілкова турель працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь.', 'Three legs and one opinion. Bolt Turret works for you and strikes every turn. Use it again to add a part.'),
  ('Glowing Rivet', 'Розпечена заклепка', 'Glowing Rivet'),
  ('It was still hot when you loaded it. 130% fire damage. Then 25% more every turn for 3 turns.', 'Вона ще не охолола, коли ви її зарядили. 130% шкоди вогнем. Потім ще 25% щоходу протягом 3 ходів.', 'It was still hot when you loaded it. 130% fire damage. Then 25% more every turn for 3 turns.'),
  ('Folding Wall', 'Розкладна стіна', 'Folding Wall'),
  ('It was a door once. It still does not like visitors. Folding Wall works for you and strikes every turn. Use it again to add a part. You gain a shield of 8% of max HP.', 'Колись це були двері. Гостей вони не люблять і досі. Розкладна стіна працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь. Ви отримуєте щит у 8% макс. ОЗ.', 'It was a door once. It still does not like visitors. Folding Wall works for you and strikes every turn. Use it again to add a part. You gain a shield of 8% of max HP.'),
  ('Pull the Lever', 'Смикнути важіль', 'Pull the Lever'),
  ('Everybody says do not. Nobody says why. 200% damage. +2 Pressure.', 'Усі кажуть не чіпати. Ніхто не каже чому. 200% шкоди. +2 Тиску.', 'Everybody says do not. Nobody says why. 200% damage. +2 Pressure.'),
  ('Oil Everything', 'Змастити все', 'Oil Everything'),
  ('Including the parts that were fine. You recover 8% of mana. You hit 20% harder for 3 turns. Every machine of yours strikes at once.', 'Навіть те, що й так працювало. Ви відновлюєте 8% мани. Ви б''єте на 20% сильніше протягом 3 ходів. Кожна ваша машина негайно б''є ще раз.', 'Including the parts that were fine. You recover 8% of mana. You hit 20% harder for 3 turns. Every machine of yours strikes at once.'),
  ('Hail of Bolts', 'Град болтів', 'Hail of Bolts'),
  ('You turned the handle. You kept turning it. 6 hits of 62%.', 'Ви крутнули ручку. І крутите досі. 6 ударів по 62%.', 'You turned the handle. You kept turning it. 6 hits of 62%.'),
  ('Emergency Valve', 'Аварійний клапан', 'Emergency Valve'),
  ('The one part you always build first. You gain a shield of 30% of max HP. -4 Pressure.', 'Єдина деталь, яку ви завжди робите першою. Ви отримуєте щит у 30% макс. ОЗ. -4 Тиску.', 'The one part you always build first. You gain a shield of 30% of max HP. -4 Pressure.'),
  ('Lightning Coil', 'Громова котушка', 'Lightning Coil'),
  ('It hums. It hums louder when you walk away. Lightning Coil works for you and strikes every turn with lightning. Use it again to add a part.', 'Вона гуде. Коли ви відходите, вона гуде гучніше. Громова котушка працює на вас і щоходу б''є блискавкою. Застосуйте знову, щоб додати деталь.', 'It hums. It hums louder when you walk away. Lightning Coil works for you and strikes every turn with lightning. Use it again to add a part.'),
  ('Past the Last Number', 'За останньою поділкою', 'Past the Last Number'),
  ('The needle is not supposed to do that. 340% lightning damage. +3 Pressure.', 'Стрілка так робити не повинна. 340% шкоди блискавкою. +3 Тиску.', 'The needle is not supposed to do that. 340% lightning damage. +3 Pressure.'),
  ('The Grand Contraption', 'Велика штукенція', 'The Grand Contraption'),
  ('Nobody asked what it does. You would have had to lie. 220% damage. Grand Contraption works for you and strikes every turn. Use it again to add a part.', 'Ніхто не спитав, що вона робить. Довелося б збрехати. 220% шкоди. Велика штукенція працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь.', 'Nobody asked what it does. You would have had to lie. 220% damage. Grand Contraption works for you and strikes every turn. Use it again to add a part.'),
  ('Grand Contraption', 'Велика штукенція', 'Grand Contraption'),
  ('Battering Ram', 'Таран', 'Battering Ram'),
  ('You push it once. After that, stay out of its way. 110% damage. Battering Ram works for you and strikes every turn. Use it again to add a part.', 'Ви штовхаєте його раз. Далі просто не стійте на дорозі. 110% шкоди. Таран працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь.', 'You push it once. After that, stay out of its way. 110% damage. Battering Ram works for you and strikes every turn. Use it again to add a part.'),
  ('Spare Parts', 'Запасні деталі', 'Spare Parts'),
  ('You knew this box would be good for something. You gain a shield of 10% of max HP. Every machine of yours gets a part and is repaired.', 'Ви знали, що ця коробка колись згодиться. Ви отримуєте щит у 10% макс. ОЗ. Кожна ваша машина отримує деталь і повний ремонт.', 'You knew this box would be good for something. You gain a shield of 10% of max HP. Every machine of yours gets a part and is repaired.'),
  ('Double Shift', 'Подвійна зміна', 'Double Shift'),
  ('Nobody asked the turret. 100% damage. Every machine of yours strikes at once.', 'Турелі ніхто не питав. 100% шкоди. Кожна ваша машина негайно б''є ще раз.', 'Nobody asked the turret. 100% damage. Every machine of yours strikes at once.'),
  ('Noble Sacrifice', 'Шляхетна жертва', 'Noble Sacrifice'),
  ('Some machines retire. This one will not. 170% fire damage. Blows up your best machine: +60% for each of its parts.', 'Деякі машини йдуть на спочинок. Ця не піде. 170% шкоди вогнем. Підриває вашу найкращу машину: +60% за кожну її деталь.', 'Some machines retire. This one will not. 170% fire damage. Blows up your best machine: +60% for each of its parts.'),
  ('Shake Well', 'Добре збовтати', 'Shake Well'),
  ('The label says so. You wrote the label. You get +10% critical hit chance for 3 turns. 3 vials fill up, the emptiest first.', 'Так написано на етикетці. Етикетку писали ви. Ви отримуєте +10% до шансу критичного удару протягом 3 ходів. Наповнюються 3 склянки, спершу найпорожніші.', 'The label says so. You wrote the label. You get +10% critical hit chance for 3 turns. 3 vials fill up, the emptiest first.'),
  ('Rag and Bottle', 'Ганчірка й пляшка', 'Rag and Bottle'),
  ('Not every recipe is in the book. 140% fire damage. Then 30% more every turn for 3 turns.', 'Не кожен рецепт є в книжці. 140% шкоди вогнем. Потім ще 30% щоходу протягом 3 ходів.', 'Not every recipe is in the book. 140% fire damage. Then 30% more every turn for 3 turns.'),
  ('Taste It First', 'Спершу скуштувати', 'Taste It First'),
  ('Somebody has to. You heal 14% of max HP. You hit 15% harder for 3 turns.', 'Хтось же мусить. Ви відновлюєте 14% макс. ОЗ. Ви б''єте на 15% сильніше протягом 3 ходів.', 'Somebody has to. You heal 14% of max HP. You hit 15% harder for 3 turns.'),
  ('The Whole Shelf', 'Уся полиця', 'The Whole Shelf'),
  ('You will sort it later. 4 hits of 58% poison. 2 vials fill up, the emptiest first.', 'Розберете потім. 4 удари по 58% отрутою. Наповнюються 2 склянки, спершу найпорожніші.', 'You will sort it later. 4 hits of 58% poison. 2 vials fill up, the emptiest first.'),
  ('Repeater', 'Скоростріл', 'Repeater'),
  ('It does not aim. It does not need to. Repeater works for you and strikes every turn. Use it again to add a part.', 'Він не цілиться. Йому це ні до чого. Скоростріл працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь.', 'It does not aim. It does not need to. Repeater works for you and strikes every turn. Use it again to add a part.'),
  ('Range Finder', 'Далекомір', 'Range Finder'),
  ('You lick a finger, hold it up, and write down a number. 150% damage. The foe takes 12% more damage for 3 turns.', 'Ви слините палець, підносите його вгору й записуєте число. 150% шкоди. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'You lick a finger, hold it up, and write down a number. 150% damage. The foe takes 12% more damage for 3 turns.'),
  ('Crossfire', 'Перехресний вогонь', 'Crossfire'),
  ('The left one first. Then the other left one. 3 hits of 60%. Every machine of yours strikes at once.', 'Спершу ліва. Потім друга ліва. 3 удари по 60%. Кожна ваша машина негайно б''є ще раз.', 'The left one first. Then the other left one. 3 hits of 60%. Every machine of yours strikes at once.'),
  ('Siege Ballista', 'Облогова баліста', 'Siege Ballista'),
  ('It was built for castles. There is no castle here. Pity. 190% damage. Siege Ballista works for you and strikes every turn. Use it again to add a part.', 'Її будували для замків. Замку тут немає. Шкода. 190% шкоди. Облогова баліста працює на вас і щоходу б''є. Застосуйте знову, щоб додати деталь.', 'It was built for castles. There is no castle here. Pity. 190% damage. Siege Ballista works for you and strikes every turn. Use it again to add a part.'),
  ('Bolt Yourself In', 'Загвинтитися зсередини', 'Bolt Yourself In'),
  ('It weighs more than you do. You have stopped arguing. You gain a shield of 28% of max HP. You get +10% to every resistance for 3 turns. +1 Pressure.', 'Воно важче за вас. Ви вже не сперечаєтеся. Ви отримуєте щит у 28% макс. ОЗ. Ви отримуєте +10% до кожного опору протягом 3 ходів. +1 Тиску.', 'It weighs more than you do. You have stopped arguing. You gain a shield of 28% of max HP. You get +10% to every resistance for 3 turns. +1 Pressure.'),
  ('Piston Fist', 'Поршневий кулак', 'Piston Fist'),
  ('A short arm and a long hiss. 190% damage. The foe hits 20% softer for 3 turns.', 'Короткий замах і довге шипіння. 190% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'A short arm and a long hiss. 190% damage. The foe hits 20% softer for 3 turns.'),
  ('Walking Fortress', 'Рухома фортеця', 'Walking Fortress'),
  ('You do not step. You arrive. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.', 'Ви не ступаєте. Ви прибуваєте. Цього ходу ви захищаєтеся. Ви отримуєте щит у 25% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 100% вашої атаки.', 'You do not step. You arrive. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.'),
  ('Doors Open Inward', 'Двері відчиняються досередини', 'Doors Open Inward'),
  ('You are not going around. 300% damage. You gain a shield of 30% of max HP. +2 Pressure.', 'Обходити ви не збираєтеся. 300% шкоди. Ви отримуєте щит у 30% макс. ОЗ. +2 Тиску.', 'You are not going around. 300% damage. You gain a shield of 30% of max HP. +2 Pressure.'),
  ('Tin Soldiers', 'Олов''яні солдатики', 'Tin Soldiers'),
  ('Six of them. One walks in circles, and nobody has the heart to fix him. Tin Soldiers work for you and strike every turn. Use it again to add a part.', 'Їх шестеро. Один ходить колами, і лагодити його ні в кого не стає духу. Олов''яні солдатики працюють на вас і щоходу б''ють. Застосуйте знову, щоб додати деталь.', 'Six of them. One walks in circles, and nobody has the heart to fix him. Tin Soldiers work for you and strike every turn. Use it again to add a part.'),
  ('Wind It Again', 'Накрутити ще', 'Wind It Again'),
  ('Click, click, click. You recover 8% of mana. Your other skills are ready 2 turns sooner.', 'Клац, клац, клац. Ви відновлюєте 8% мани. Ваші інші вміння готові на 2 ходи раніше.', 'Click, click, click. You recover 8% of mana. Your other skills are ready 2 turns sooner.'),
  ('Cuckoo', 'Зозуля', 'Cuckoo'),
  ('It comes out on the hour. It is always the hour. 180% damage. The foe misses its next attack.', 'Вона вискакує щогодини. Година завжди саме та. 180% шкоди. Ворог пропускає наступну атаку.', 'It comes out on the hour. It is always the hour. 180% damage. The foe misses its next attack.'),
  ('Midnight', 'Північ', 'Midnight'),
  ('Twelve times. You may count. 12 hits of 30%. Your other skills are ready 1 turn sooner.', 'Дванадцять разів. Можете лічити. 12 ударів по 30%. Ваші інші вміння готові на 1 хід раніше.', 'Twelve times. You may count. 12 hits of 30%. Your other skills are ready 1 turn sooner.'),
  ('Powder Keg', 'Бочка пороху', 'Powder Keg'),
  ('It says Flour on the side. Powder Keg works for you and strikes every turn with fire. Use it again to add a part. It counts as 2 parts more when it is blown up.', 'Збоку написано «Борошно». Бочка пороху працює на вас і щоходу б''є вогнем. Застосуйте знову, щоб додати деталь. Коли її підривають, вона рахується так, ніби має на 2 деталі більше.', 'It says Flour on the side. Powder Keg works for you and strikes every turn with fire. Use it again to add a part. It counts as 2 parts more when it is blown up.'),
  ('Loose Screw', 'Відкручений гвинт', 'Loose Screw'),
  ('You only took one. It was a good one. 150% damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 1 turn.', 'Ви взяли лише один. Зате важливий. 150% шкоди. Ворог б''є на 20% слабше протягом 2 ходів. Ворог не може вдаватися до особливих прийомів протягом 1 ходу.', 'You only took one. It was a good one. 150% damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 1 turn.'),
  ('Cut the Rope', 'Перерізати мотузку', 'Cut the Rope'),
  ('It was holding something up. 160% fire damage. Blows up your best machine: +80% for each of its parts.', 'Вона щось тримала. 160% шкоди вогнем. Підриває вашу найкращу машину: +80% за кожну її деталь.', 'It was holding something up. 160% fire damage. Blows up your best machine: +80% for each of its parts.'),
  ('Everything Must Go', 'Геть усе', 'Everything Must Go'),
  ('You count to three. You skip two. 180% fire damage. Blows up every machine of yours: +70% for each part of each of them.', 'Ви лічите до трьох. Двійку пропускаєте. 180% шкоди вогнем. Підриває всі ваші машини: +70% за кожну деталь кожної з них.', 'You count to three. You skip two. 180% fire damage. Blows up every machine of yours: +70% for each part of each of them.'),
  ('Stoke', 'Підкинути вугілля', 'Stoke'),
  ('It can take more. It said so. You heal 12% of max HP. You hit 15% harder for 3 turns. +3 Pressure.', 'Він витримає ще. Він сам сказав. Ви відновлюєте 12% макс. ОЗ. Ви б''єте на 15% сильніше протягом 3 ходів. +3 Тиску.', 'It can take more. It said so. You heal 12% of max HP. You hit 15% harder for 3 turns. +3 Pressure.'),
  ('Belly Burner', 'Жар із топки', 'Belly Burner'),
  ('You open the little door and point it at them. 150% fire damage. Then 40% more every turn for 3 turns. +1 Pressure.', 'Ви відчиняєте маленькі дверцята й повертаєте їх до ворога. 150% шкоди вогнем. Потім ще 40% щоходу протягом 3 ходів. +1 Тиску.', 'You open the little door and point it at them. 150% fire damage. Then 40% more every turn for 3 turns. +1 Pressure.'),
  ('Sit on the Valve', 'Сісти на клапан', 'Sit on the Valve'),
  ('It wants out. You are heavier. You gain a shield of 35% of max HP. +3 Pressure.', 'Воно проситься назовні. Ви важчі. Ви отримуєте щит у 35% макс. ОЗ. +3 Тиску.', 'It wants out. You are heavier. You gain a shield of 35% of max HP. +3 Pressure.'),
  ('Let It Blow', 'Хай вибухає', 'Let It Blow'),
  ('You put your fingers in your ears. Nobody else knew to. 160% fire damage. The boiler bursts at once, whatever the dial says.', 'Ви затуляєте вуха. Більше ніхто не здогадався. 160% шкоди вогнем. Котел вибухає негайно, що б не показував циферблат.', 'You put your fingers in your ears. Nobody else knew to. 160% fire damage. The boiler bursts at once, whatever the dial says.'),
  ('Short Fuse', 'Короткий гніт', 'Short Fuse'),
  ('You throw it a little early. This time. 180% fire damage. +1 Pressure.', 'Ви кидаєте трохи зарано. Цього разу. 180% шкоди вогнем. +1 Тиску.', 'You throw it a little early. This time. 180% fire damage. +1 Pressure.'),
  ('Bigger Bottle', 'Більша пляшка', 'Bigger Bottle'),
  ('The idea came to you in the night. You hit 20% harder for 3 turns. 2 vials fill up, the emptiest first.', 'Ідея прийшла до вас уночі. Ви б''єте на 20% сильніше протягом 3 ходів. Наповнюються 2 склянки, спершу найпорожніші.', 'The idea came to you in the night. You hit 20% harder for 3 turns. 2 vials fill up, the emptiest first.'),
  ('Carpet of Fire', 'Вогняний килим', 'Carpet of Fire'),
  ('It does not go with the curtains. It goes with the curtains now. 3 hits of 85% fire. +1 Pressure.', 'До штор він не пасував. Тепер пасує. 3 удари по 85% вогнем. +1 Тиску.', 'It does not go with the curtains. It goes with the curtains now. 3 hits of 85% fire. +1 Pressure.'),
  ('The Last Bottle', 'Остання пляшка', 'The Last Bottle'),
  ('You kept it for a special day. 350% fire damage. +3 Pressure.', 'Ви берегли її для особливого дня. 350% шкоди вогнем. +3 Тиску.', 'You kept it for a special day. 350% fire damage. +3 Pressure.'),
  ('House Spirit', 'Домашній міцний', 'House Spirit'),
  ('Forty percent. It does not say of what. You and your party heal 15% of max HP.', 'Сорок відсотків. Чого саме, не сказано. Ви й ваш загін відновлюєте 15% макс. ОЗ.', 'Forty percent. It does not say of what. You and your party heal 15% of max HP.'),
  ('Second Run', 'Друга перегонка', 'Second Run'),
  ('The first one was for the drains. You recover 10% of mana. 4 vials fill up, the emptiest first.', 'Перша пішла в канаву. Ви відновлюєте 10% мани. Наповнюються 4 склянки, спершу найпорожніші.', 'The first one was for the drains. You recover 10% of mana. 4 vials fill up, the emptiest first.'),
  ('Clear Water', 'Чиста вода', 'Clear Water'),
  ('The hardest recipe there is. You and your party heal 14% of max HP. You and your party get +12% to every resistance for 3 turns. It sheds your bleeding, burning and poison.', 'Найскладніший з усіх рецептів. Ви й ваш загін відновлюєте 14% макс. ОЗ. Ви й ваш загін отримуєте +12% до кожного опору протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту.', 'The hardest recipe there is. You and your party heal 14% of max HP. You and your party get +12% to every resistance for 3 turns. It sheds your bleeding, burning and poison.'),
  ('A Barrel for Everyone', 'Бочка на всіх', 'A Barrel for Everyone'),
  ('You bring the barrel. They bring the reason. You and your party heal 20% of max HP. You and your party gain a shield of 16% of max HP. You and your party hit 12% harder for 3 turns.', 'З вас бочка. З них привід. Ви й ваш загін відновлюєте 20% макс. ОЗ. Ви й ваш загін отримуєте щит у 16% макс. ОЗ. Ви й ваш загін б''єте на 12% сильніше протягом 3 ходів.', 'You bring the barrel. They bring the reason. You and your party heal 20% of max HP. You and your party gain a shield of 16% of max HP. You and your party hit 12% harder for 3 turns.'),
  ('Third Arm', 'Третя рука', 'Third Arm'),
  ('It is not strong. It is very helpful. You heal 6% of max HP. You hit 25% harder for 3 turns.', 'Вона не дуже сильна. Зате дуже помічна. Ви відновлюєте 6% макс. ОЗ. Ви б''єте на 25% сильніше протягом 3 ходів.', 'It is not strong. It is very helpful. You heal 6% of max HP. You hit 25% harder for 3 turns.'),
  ('Bitter Kiss', 'Гіркий цілунок', 'Bitter Kiss'),
  ('You taste of something. It is not something nice. 150% poison damage. You drain 45% of the damage as HP.', 'Ви маєте присмак. Не з приємних. 150% шкоди отрутою. Ви поглинаєте 45% шкоди як ОЗ.', 'You taste of something. It is not something nice. 150% poison damage. You drain 45% of the damage as HP.'),
  ('Growth Spurt', 'Ви підросли', 'Growth Spurt'),
  ('You will need a new coat. And a new door. You heal 10% of max HP. You gain a shield of 25% of max HP. +1 Pressure.', 'Вам потрібне нове пальто. І нові двері. Ви відновлюєте 10% макс. ОЗ. Ви отримуєте щит у 25% макс. ОЗ. +1 Тиску.', 'You will need a new coat. And a new door. You heal 10% of max HP. You gain a shield of 25% of max HP. +1 Pressure.'),
  ('Not Quite You', 'Не зовсім ви', 'Not Quite You'),
  ('It will wear off. Some of it already has. 4 hits of 85% poison. You drain 35% of the damage as HP.', 'Це мине. Дещо вже минуло. 4 удари по 85% отрутою. Ви поглинаєте 35% шкоди як ОЗ.', 'It will wear off. Some of it already has. 4 hits of 85% poison. You drain 35% of the damage as HP.'),
  ('Smoke Pot', 'Димовий горщик', 'Smoke Pot'),
  ('You drop it. On purpose, this time. 120% shadow damage. The foe hits 30% softer for 2 turns.', 'Ви його впускаєте. Цього разу навмисно. 120% шкоди темрявою. Ворог б''є на 30% слабше протягом 2 ходів.', 'You drop it. On purpose, this time. 120% shadow damage. The foe hits 30% softer for 2 turns.'),
  ('Somewhere in There', 'Десь отам', 'Somewhere in There'),
  ('You could be anywhere. You are mostly behind the barrel. You gain a shield of 16% of max HP. You get +15% critical hit chance for 3 turns.', 'Ви можете бути де завгодно. Здебільшого ви за бочкою. Ви отримуєте щит у 16% макс. ОЗ. Ви отримуєте +15% до шансу критичного удару протягом 3 ходів.', 'You could be anywhere. You are mostly behind the barrel. You gain a shield of 16% of max HP. You get +15% critical hit chance for 3 turns.'),
  ('Choke', 'Задуха', 'Choke'),
  ('It breathes in. That was the plan. 120% poison damage. The foe cannot use special moves for 2 turns. Then 50% more every turn for 3 turns.', 'Воно вдихає. Такий і був задум. 120% шкоди отрутою. Ворог не може вдаватися до особливих прийомів протягом 2 ходів. Потім ще 50% щоходу протягом 3 ходів.', 'It breathes in. That was the plan. 120% poison damage. The foe cannot use special moves for 2 turns. Then 50% more every turn for 3 turns.'),
  ('Black Weather', 'Чорна негода', 'Black Weather'),
  ('The town below asks what happened to noon. 260% shadow damage. The foe hits 30% softer for 3 turns. 2 vials fill up, the emptiest first.', 'Містечко внизу питає, що сталося з полуднем. 260% шкоди темрявою. Ворог б''є на 30% слабше протягом 3 ходів. Наповнюються 2 склянки, спершу найпорожніші.', 'The town below asks what happened to noon. 260% shadow damage. The foe hits 30% softer for 3 turns. 2 vials fill up, the emptiest first.'),
  ('Gold Leaf', 'Сусальне золото', 'Gold Leaf'),
  ('Very thin. It sticks to everything. 140% arcane damage. The foe takes 12% more damage for 3 turns.', 'Дуже тонке. Липне до всього. 140% шкоди таємною магією. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'Very thin. It sticks to everything. 140% arcane damage. The foe takes 12% more damage for 3 turns.'),
  ('Gilded Shell', 'Позолочена шкаралупа', 'Gilded Shell'),
  ('Cheap underneath. Nobody has checked. You gain a shield of 30% of max HP. 1 vial fills up, the emptiest first.', 'Під нею дешеве. Ніхто не перевіряв. Ви отримуєте щит у 30% макс. ОЗ. Наповнюється 1 склянка, спершу найпорожніші.', 'Cheap underneath. Nobody has checked. You gain a shield of 30% of max HP. 1 vial fills up, the emptiest first.'),
  ('The Weight of It', 'Тягар золота', 'The Weight of It'),
  ('It is rich now. It can hardly move. 230% arcane damage. The foe misses its next attack.', 'Тепер воно багате. Ледве ворушиться. 230% шкоди таємною магією. Ворог пропускає наступну атаку.', 'It is rich now. It can hardly move. 230% arcane damage. The foe misses its next attack.'),
  ('Everything He Touched', 'Усе, чого він торкнувся', 'Everything He Touched'),
  ('The king asked for it to stop. The king was very specific the first time. 270% arcane damage. 440% on a foe under 35% HP. The foe takes 15% more damage for 3 turns.', 'Король просив припинити. А спершу король висловився дуже точно. 270% шкоди таємною магією. 440% по ворогові, у якого менш ніж 35% ОЗ. Ворог зазнає на 15% більше шкоди протягом 3 ходів.', 'The king asked for it to stop. The king was very specific the first time. 270% arcane damage. 440% on a foe under 35% HP. The foe takes 15% more damage for 3 turns.'),
  ('Vent the Boiler', 'Випустити пару', 'Vent the Boiler'),
  ('You open the valve and step to the side. Lets all the steam out in one blow: 40% fire damage for each Pressure. It takes 3 Pressure at least, and it costs no mana.', 'Ви відкручуєте клапан і відступаєте вбік. Випускає всю пару одним ударом: 40% шкоди вогнем за кожну одиницю Тиску. Потрібно щонайменше 3 Тиску, мана не витрачається.', 'You open the valve and step to the side. Lets all the steam out in one blow: 40% fire damage for each Pressure. It takes 3 Pressure at least, and it costs no mana.'),
  ('Dragon''s Cough', 'Кашель дракона', 'Dragon''s Cough'),
  ('It clears the throat. It clears the room as well. 260% fire damage.', 'Прочищає горло. Кімнату теж прочищає. 260% шкоди вогнем.', 'It clears the throat. It clears the room as well. 260% fire damage.'),
  ('Deep Winter', 'Глуха зима', 'Deep Winter'),
  ('One jar. Enough for a small lake. 180% frost damage. The foe hits 25% softer for 3 turns.', 'Одна склянка. На невелике озеро вистачить. 180% шкоди холодом. Ворог б''є на 25% слабше протягом 3 ходів.', 'One jar. Enough for a small lake. 180% frost damage. The foe hits 25% softer for 3 turns.'),
  ('Slow Goodbye', 'Повільне прощання', 'Slow Goodbye'),
  ('It says it feels fine. Give it a moment. 80% poison damage. Then 60% more every turn for 4 turns.', 'Воно каже, що почувається добре. Заждіть трохи. 80% шкоди отрутою. Потім ще 60% щоходу протягом 4 ходів.', 'It says it feels fine. Give it a moment. 80% poison damage. Then 60% more every turn for 4 turns.'),
  ('Jar of Thunder', 'Грім у склянці', 'Jar of Thunder'),
  ('Keep it away from spoons. 4 hits of 62% lightning.', 'Тримати подалі від ложок. 4 удари по 62% блискавкою.', 'Keep it away from spoons. 4 hits of 62% lightning.'),
  ('Steam Bath', 'Парова лазня', 'Steam Bath'),
  ('Good for the skin, up to a point. 150% fire damage. The foe hits 20% softer for 2 turns. +2 Pressure.', 'Корисно для шкіри. До певної межі. 150% шкоди вогнем. Ворог б''є на 20% слабше протягом 2 ходів. +2 Тиску.', 'Good for the skin, up to a point. 150% fire damage. The foe hits 20% softer for 2 turns. +2 Pressure.'),
  ('Marsh Lights', 'Болотяні вогники', 'Marsh Lights'),
  ('Everyone follows them. Once. 180% fire damage. 330% on a foe under 35% HP.', 'За ними йдуть усі. Один раз. 180% шкоди вогнем. 330% по ворогові, у якого менш ніж 35% ОЗ.', 'Everyone follows them. Once. 180% fire damage. 330% on a foe under 35% HP.'),
  ('Flash Powder', 'Сліпучий порошок', 'Flash Powder'),
  ('You close your eyes. You are the only one who knew to. 140% lightning damage. The foe misses its next attack.', 'Ви заплющуєте очі. Про це знали тільки ви. 140% шкоди блискавкою. Ворог пропускає наступну атаку.', 'You close your eyes. You are the only one who knew to. 140% lightning damage. The foe misses its next attack.'),
  ('Cold Medicine', 'Холодні ліки', 'Cold Medicine'),
  ('It tastes exactly the way it looks. You heal 24% of max HP. It sheds your bleeding, burning and poison.', 'На смак точнісінько таке, як на вигляд. Ви відновлюєте 24% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту.', 'It tastes exactly the way it looks. You heal 24% of max HP. It sheds your bleeding, burning and poison.'),
  ('Mirror Varnish', 'Лак для дзеркал', 'Mirror Varnish'),
  ('Two coats. Do not touch until dry. You gain a shield of 22% of max HP. You get +10% to every resistance for 3 turns.', 'У два шари. Не торкатися, доки не висохне. Ви отримуєте щит у 22% макс. ОЗ. Ви отримуєте +10% до кожного опору протягом 3 ходів.', 'Two coats. Do not touch until dry. You gain a shield of 22% of max HP. You get +10% to every resistance for 3 turns.'),
  ('Royal Water', 'Царська вода', 'Royal Water'),
  ('It eats gold. It starts with everything else. 130% poison damage. Ignores resistances. The foe takes 12% more damage for 3 turns.', 'Вона їсть золото. Починає з усього іншого. 130% шкоди отрутою. Ігнорує опори. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'It eats gold. It starts with everything else. 130% poison damage. Ignores resistances. The foe takes 12% more damage for 3 turns.'),
  ('Siegewright', 'Облоговий майстер', 'Siegewright'),
  ('Machines', 'Машини', 'Machines'),
  ('Your machines stay until somebody breaks them, and every part you add makes them stronger. Pressure drives all of them. Keep it high, and let the steam out before the boiler decides for you.', 'Ваші машини стоять, доки їх хтось не зламає, і кожна додана деталь робить їх сильнішими. Усі вони працюють від Тиску. Тримайте його високим і випускайте пару, доки котел не вирішив за вас.', 'Your machines stay until somebody breaks them, and every part you add makes them stronger. Pressure drives all of them. Keep it high, and let the steam out before the boiler decides for you.'),
  ('Flaskmaster', 'Зіллєвар', 'Flaskmaster'),
  ('Mixtures', 'Суміші', 'Mixtures'),
  ('Four reagents hang from your belt. Throw any two of them together: ten mixtures wait to be found, and one empty vial fills up again every turn. Pressure makes all of them stronger.', 'На вашому поясі чотири реагенти. Кидайте будь-які два разом: на вас чекають десять сумішей, а одна порожня склянка щоходу наповнюється знову. Тиск робить їх усі сильнішими.', 'Four reagents hang from your belt. Throw any two of them together: ten mixtures wait to be found, and one empty vial fills up again every turn. Pressure makes all of them stronger.'),
  ('Turretmaster', 'Турельник', 'Turretmaster'),
  ('One turret is company. Three are an argument.', 'Одна турель це товариство. Три це вже аргумент.', 'One turret is company. Three are an argument.'),
  ('Ironclad', 'Панцерник', 'Ironclad'),
  ('The best machine is the one you are standing in.', 'Найкраща машина та, в якій ви стоїте.', 'The best machine is the one you are standing in.'),
  ('Clockmaker', 'Годинникар', 'Clockmaker'),
  ('Small wheels, wound tight. Everything comes round again, and sooner than it should.', 'Маленькі коліщата, туго накручені. Усе повертається, і швидше, ніж мало б.', 'Small wheels, wound tight. Everything comes round again, and sooner than it should.'),
  ('Saboteur', 'Диверсант', 'Saboteur'),
  ('You build things so that they come apart. Preferably next to somebody.', 'Ви будуєте речі, щоб вони розліталися. Бажано біля когось.', 'You build things so that they come apart. Preferably next to somebody.'),
  ('Boilermaker', 'Котляр', 'Boilermaker'),
  ('Everyone else is afraid of the red part of the dial. You painted it.', 'Усі бояться червоної частини циферблата. Її намалювали ви.', 'Everyone else is afraid of the red part of the dial. You painted it.'),
  ('Bombardier', 'Бомбардир', 'Bombardier'),
  ('If it is worth doing, it is worth doing from over there, with a bang.', 'Якщо щось варто робити, то здалеку й з гуркотом.', 'If it is worth doing, it is worth doing from over there, with a bang.'),
  ('Distiller', 'Винокур', 'Distiller'),
  ('Clear, strong and good for you. The whole party swears by it, and some of them at it.', 'Прозоре, міцне й корисне. Увесь загін ним присягається, а дехто через нього лається.', 'Clear, strong and good for you. The whole party swears by it, and some of them at it.'),
  ('Mutagenist', 'Мутагеніст', 'Mutagenist'),
  ('You drink your own work. It has been going very well. It has been going out through the sleeves.', 'Ви п''єте власні вироби. Справи йдуть чудово. Вони вже лізуть із рукавів.', 'You drink your own work. It has been going very well. It has been going out through the sleeves.'),
  ('Smokemaker', 'Димороб', 'Smokemaker'),
  ('They cannot hit what they cannot see, and they cannot shout with a mouth full of smoke.', 'Не влучиш у те, чого не видно, і не гукнеш, коли повен рот диму.', 'They cannot hit what they cannot see, and they cannot shout with a mouth full of smoke.'),
  ('Gilder', 'Позолотник', 'Gilder'),
  ('Lead into gold took years. Foes into gold was an accident, and it pays better.', 'Свинець на золото забрав роки. Вороги на золото вийшли випадково, і платять за них краще.', 'Lead into gold took years. Foes into gold was an accident, and it pays better.'),
  ('Steady Hands', 'Тверда рука', 'Steady Hands'),
  ('Leather Apron', 'Шкіряний фартух', 'Leather Apron'),
  ('Singed Eyebrows', 'Обсмалені брови', 'Singed Eyebrows'),
  ('Pockets Full of Screws', 'Повні кишені гвинтів', 'Pockets Full of Screws'),
  ('Ammunition Belt', 'Патронташ', 'Ammunition Belt'),
  ('Good Sight Lines', 'Добрий огляд', 'Good Sight Lines'),
  ('Double Riveting', 'Подвійне клепання', 'Double Riveting'),
  ('Padded Inside', 'М''яко зсередини', 'Padded Inside'),
  ('Fine Tweezers', 'Тонкий пінцет', 'Fine Tweezers'),
  ('Always on Time', 'Завжди вчасно', 'Always on Time'),
  ('Short Memory for Faces', 'Погана пам''ять на обличчя', 'Short Memory for Faces'),
  ('Long Fuse', 'Довгий гніт', 'Long Fuse'),
  ('Thick Boiler Skin', 'Груба котельна шкіра', 'Thick Boiler Skin'),
  ('Warm to the Touch', 'Теплий на дотик', 'Warm to the Touch'),
  ('Good Throwing Arm', 'Добрий замах', 'Good Throwing Arm'),
  ('Ringing Ears', 'Дзвін у вухах', 'Ringing Ears'),
  ('Copper Pipes', 'Мідні труби', 'Copper Pipes'),
  ('Aged in Oak', 'Витримано в дубі', 'Aged in Oak'),
  ('Acquired Taste', 'Справа смаку', 'Acquired Taste'),
  ('Extra Stomach', 'Запасний шлунок', 'Extra Stomach'),
  ('Soft Soles', 'М''які підошви', 'Soft Soles'),
  ('Soot in Every Pocket', 'Сажа в кожній кишені', 'Soot in Every Pocket'),
  ('Assay Office', 'Пробірна палата', 'Assay Office'),
  ('Coin Under the Tongue', 'Монета під язиком', 'Coin Under the Tongue'),
  ('Room for One More', 'Ще одна стане', 'Room for One More'),
  ('You move the chair. You did not need the chair.', 'Ви відсуваєте стілець. Стілець вам і не був потрібен.', 'You move the chair. You did not need the chair.'),
  ('What Is This Bit For', 'А це для чого', 'What Is This Bit For'),
  ('It was left over. Now it is not.', 'Деталь була зайва. Тепер уже ні.', 'It was left over. Now it is not.'),
  ('Measured Twice', 'Відміряно двічі', 'Measured Twice'),
  ('Cut once. Hit twice.', 'Відріж один раз. Удар двічі.', 'Cut once. Hit twice.'),
  ('No Safety Rail', 'Без поруччя', 'No Safety Rail'),
  ('It was in the way.', 'Воно заважало.', 'It was in the way.'),
  ('More Barrels', 'Більше стволів', 'More Barrels'),
  ('Thicker Plate', 'Товстіша броня', 'Thicker Plate'),
  ('Notches on the Stock', 'Карби на ложі', 'Notches on the Stock'),
  ('You stopped counting. The turret did not.', 'Ви лічити перестали. Турель ні.', 'You stopped counting. The turret did not.'),
  ('Field of Fire', 'Сектор обстрілу', 'Field of Fire'),
  ('It Turned to Look at You', 'Вона обернулася на вас', 'It Turned to Look at You'),
  ('Only for a second.', 'Лише на мить.', 'Only for a second.'),
  ('Lights in Every Window', 'Світло в кожному вікні', 'Lights in Every Window'),
  ('There are no windows. There are only turrets.', 'Вікон немає. Є тільки турелі.', 'There are no windows. There are only turrets.'),
  ('Heavier', 'Важче', 'Heavier'),
  ('Hotter', 'Гарячіше', 'Hotter'),
  ('Dents With Names', 'Вм''ятини з іменами', 'Dents With Names'),
  ('That one is Harold.', 'Оця зветься Гарольд.', 'That one is Harold.'),
  ('Sealed Hatch', 'Задраєний люк', 'Sealed Hatch'),
  ('You Can Hear Rain on It', 'Чути, як по ньому дощ', 'You Can Hear Rain on It'),
  ('It is the best part of the day.', 'Це найкраще за весь день.', 'It is the best part of the day.'),
  ('The Door Is Decorative', 'Двері тут для краси', 'The Door Is Decorative'),
  ('Nobody has found the real one. That includes you.', 'Справжніх ще ніхто не знайшов. Ви теж.', 'Nobody has found the real one. That includes you.'),
  ('Runs Fast', 'Поспішає', 'Runs Fast'),
  ('Runs Slow', 'Відстає', 'Runs Slow'),
  ('Collected Seconds', 'Зібрані секунди', 'Collected Seconds'),
  ('People leave them everywhere.', 'Люди розкидають їх де завгодно.', 'People leave them everywhere.'),
  ('Perfect Movement', 'Досконалий хід', 'Perfect Movement'),
  ('It Ticks at Night', 'Воно цокає вночі', 'It Ticks at Night'),
  ('You would notice if it stopped.', 'Ви б помітили, якби воно стало.', 'You would notice if it stopped.'),
  ('Thirteen O''Clock', 'Тринадцята година', 'Thirteen O''Clock'),
  ('It is not on the dial. You put it in.', 'На циферблаті її немає. Її додали ви.', 'It is not on the dial. You put it in.'),
  ('Nails in the Mix', 'З цвяхами', 'Nails in the Mix'),
  ('Quiet Exit', 'Тихий відхід', 'Quiet Exit'),
  ('Souvenirs', 'Сувеніри', 'Souvenirs'),
  ('One small piece of each. You can name them all.', 'По шматочку від кожного. Ви назвете їх усі.', 'One small piece of each. You can name them all.'),
  ('Structural Weakness', 'Слабке місце', 'Structural Weakness'),
  ('You Were Never Here', 'Вас тут не було', 'You Were Never Here'),
  ('There is a hole to prove it.', 'Доказ цьому діра в стіні.', 'There is a hole to prove it.'),
  ('Load-Bearing', 'Тримальна стіна', 'Load-Bearing'),
  ('You know which one it is. You always know.', 'Ви знаєте, котра. Ви завжди знаєте.', 'You know which one it is. You always know.'),
  ('Stand Behind Me', 'Станьте за мною', 'Stand Behind Me'),
  ('Stand Back', 'Відійдіть', 'Stand Back'),
  ('Patches on the Boiler', 'Латки на котлі', 'Patches on the Boiler'),
  ('There is more patch than boiler now.', 'Латок уже більше, ніж котла.', 'There is more patch than boiler now.'),
  ('Past the Red Line', 'За червоною рискою', 'Past the Red Line'),
  ('Everybody Moved Away', 'Усі відсунулися', 'Everybody Moved Away'),
  ('You have a whole table to yourself.', 'Тепер увесь стіл ваш.', 'You have a whole table to yourself.'),
  ('Hear It in the Next Valley', 'Чути в сусідній долині', 'Hear It in the Next Valley'),
  ('They thought it was a festival.', 'Там подумали, що свято.', 'They thought it was a festival.'),
  ('Deeper Pockets', 'Глибші кишені', 'Deeper Pockets'),
  ('One of them is on the inside. That one is for you.', 'Одна з них ізсередини. Та для вас.', 'One of them is on the inside. That one is for you.'),
  ('A Drop Is Enough', 'Вистачить і краплі', 'A Drop Is Enough'),
  ('It was always enough. You just liked pouring.', 'Її завжди вистачало. Вам просто подобалося лити.', 'It was always enough. You just liked pouring.'),
  ('Chain Reaction', 'Ланцюгова реакція', 'Chain Reaction'),
  ('The first one was on purpose.', 'Перша була навмисна.', 'The first one was on purpose.'),
  ('Fumes', 'Випари', 'Fumes'),
  ('You stopped smelling them years ago. Other people have not.', 'Ви вже багато років їх не чуєте. Інші чують.', 'You stopped smelling them years ago. Other people have not.'),
  ('Bigger Hole', 'Більша яма', 'Bigger Hole'),
  ('More Holes', 'Більше ям', 'More Holes'),
  ('Craters', 'Кратери', 'Craters'),
  ('Frogs live in the first one now.', 'У першому тепер живуть жаби.', 'Frogs live in the first one now.'),
  ('Loudest in the Guild', 'Найгучніший у гільдії', 'Loudest in the Guild'),
  ('What Did You Say', 'Що ви сказали', 'What Did You Say'),
  ('Never mind. You nod.', 'Та нічого. Ви киваєте.', 'Never mind. You nod.'),
  ('One for the Road', 'На доріжку', 'One for the Road'),
  ('There is not much road left.', 'Доріжки лишилося небагато.', 'There is not much road left.'),
  ('Stronger', 'Міцніше', 'Stronger'),
  ('Smoother', 'М''якше', 'Smoother'),
  ('Dusty Labels', 'Запилені етикетки', 'Dusty Labels'),
  ('Every one of them is a year somebody remembers.', 'Кожна з них це рік, який хтось пам''ятає.', 'Every one of them is a year somebody remembers.'),
  ('Angel''s Share', 'Частка янголів', 'Angel''s Share'),
  ('The Recipe Is in Your Head', 'Рецепт у вас у голові', 'The Recipe Is in Your Head'),
  ('Both halves. They used to be in two heads.', 'Обидві половини. Раніше вони були у двох головах.', 'Both halves. They used to be in two heads.'),
  ('Last Round', 'Останнє коло', 'Last Round'),
  ('Nobody ever leaves after the last round.', 'Після останнього кола ще ніхто не йшов.', 'Nobody ever leaves after the last round.'),
  ('More Teeth', 'Більше зубів', 'More Teeth'),
  ('More Skin', 'Більше шкіри', 'More Skin'),
  ('Shoe Sizes', 'Розміри взуття', 'Shoe Sizes'),
  ('You keep the old pairs. You may shrink.', 'Старі пари ви бережете. Раптом зменшитеся.', 'You keep the old pairs. You may shrink.'),
  ('Improved Model', 'Покращена модель', 'Improved Model'),
  ('It Answers to Your Name', 'Воно відгукується на ваше ім''я', 'It Answers to Your Name'),
  ('So do you. Usually first.', 'Ви теж. Зазвичай першими.', 'So do you. Usually first.'),
  ('New and Different', 'Нове й інакше', 'New and Different'),
  ('The mirror has asked you to stop.', 'Дзеркало просило вас припинити.', 'The mirror has asked you to stop.'),
  ('Thicker', 'Густіше', 'Thicker'),
  ('Thinner', 'Рідше', 'Thinner'),
  ('Quiet Exits', 'Тихі виходи', 'Quiet Exits'),
  ('Three doors, two windows and a chimney.', 'Троє дверей, двоє вікон і димар.', 'Three doors, two windows and a chimney.'),
  ('Nobody There', 'Там нікого', 'Nobody There'),
  ('They Hit the Coat Rack', 'Вони вдарили вішак', 'They Hit the Coat Rack'),
  ('It had it coming.', 'Він сам напросився.', 'It had it coming.'),
  ('Smoke Without Fire', 'Дим без вогню', 'Smoke Without Fire'),
  ('People say there is no such thing. You sell it by the jar.', 'Кажуть, такого не буває. Ви торгуєте ним на розлив.', 'People say there is no such thing. You sell it by the jar.'),
  ('Pure', 'Чисте', 'Pure'),
  ('Plated', 'Позолота', 'Plated'),
  ('A Purse for Each Year', 'Гаманець на кожен рік', 'A Purse for Each Year'),
  ('You have not opened them. You like the sound.', 'Ви їх не відкривали. Вам подобається звук.', 'You have not opened them. You like the sound.'),
  ('Royal Warrant', 'Королівський патент', 'Royal Warrant'),
  ('Even the Spoons', 'Навіть ложки', 'Even the Spoons'),
  ('Soup has been difficult.', 'Із супом тепер непросто.', 'Soup has been difficult.'),
  ('Statue Garden', 'Сад статуй', 'Statue Garden'),
  ('They look so surprised.', 'У них такий здивований вигляд.', 'They look so surprised.'),
  ('Loose Steam', 'Гаряча пара', 'Loose Steam'),
  ('A jet of steam hits back for 65% of your attack and leaves the foe Burning.', 'Струмінь пари б''є у відповідь на 65% вашої атаки, і ворог лишається у стані «Горить».', 'A jet of steam hits back for 65% of your attack and leaves the foe Burning.'),
  ('Something was going to give. It gave.', 'Щось мало не витримати. Воно не витримало.', 'Something was going to give. It gave.'),
  ('Behind the Machine', 'За машину', 'Behind the Machine'),
  ('The blow is halved and a shield worth 16% of your health goes up.', 'Удар удвічі слабший, і здіймається щит у 16% вашого здоров''я.', 'The blow is halved and a shield worth 16% of your health goes up.'),
  ('The machine is insured. The rest is not.', 'Машина застрахована. Решта ні.', 'The machine is insured. The rest is not.'),
  ('The Red Button', 'Червона кнопка', 'The Red Button'),
  ('you fall below 35% health', 'ваше здоров''я падає нижче 35%', 'you fall below 35% health'),
  ('Everything goes off at once: 150% of your attack, and a shield worth 10% of your health.', 'Усе спрацьовує разом: 150% вашої атаки й щит у 10% вашого здоров''я.', 'Everything goes off at once: 150% of your attack, and a shield worth 10% of your health.'),
  ('There was a note next to it. Too late for the note.', 'Поруч була записка. Для записки вже пізно.', 'There was a note next to it. Too late for the note.'),
  ('Blueprints', 'Креслення', 'Blueprints'),
  ('Siegewright only. Your machines and creatures hit harder.', 'Лише для Облогового майстра. Ваші машини й істоти б''ють сильніше.', 'Siegewright only. Your machines and creatures hit harder.'),
  ('Clean Glass', 'Чисте скло', 'Clean Glass'),
  ('Flaskmaster only. More skill damage.', 'Лише для Зіллєвара. Більше шкоди від умінь.', 'Flaskmaster only. More skill damage.'),
  ('Study: Steady Hands', 'Вивчення: Тверда рука', 'Study: Steady Hands'),
  ('The bonuses of the Steady Hands mastery grow while you wear it.', 'Бонуси майстерності «Тверда рука» зростають, поки ви її носите.', 'The bonuses of the Steady Hands mastery grow while you wear it.'),
  ('Study: Leather Apron', 'Вивчення: Шкіряний фартух', 'Study: Leather Apron'),
  ('The bonuses of the Leather Apron mastery grow while you wear it.', 'Бонуси майстерності «Шкіряний фартух» зростають, поки ви її носите.', 'The bonuses of the Leather Apron mastery grow while you wear it.'),
  ('Study: Singed Eyebrows', 'Вивчення: Обсмалені брови', 'Study: Singed Eyebrows'),
  ('The bonuses of the Singed Eyebrows mastery grow while you wear it.', 'Бонуси майстерності «Обсмалені брови» зростають, поки ви її носите.', 'The bonuses of the Singed Eyebrows mastery grow while you wear it.'),
  ('Study: Pockets Full of Screws', 'Вивчення: Повні кишені гвинтів', 'Study: Pockets Full of Screws'),
  ('The bonuses of the Pockets Full of Screws mastery grow while you wear it.', 'Бонуси майстерності «Повні кишені гвинтів» зростають, поки ви її носите.', 'The bonuses of the Pockets Full of Screws mastery grow while you wear it.'),
  ('Bolted Collar', 'Нашийник на заклепках', 'Bolted Collar'),
  ('Carries the Toolbox', 'Носить скриньку', 'Carries the Toolbox'),
  ('Steel Teeth', 'Сталеві зуби', 'Steel Teeth'),
  ('Fetches the Hammer', 'Приносить молоток', 'Fetches the Hammer'),
  ('Knows the Weak Rivet', 'Знає слабку заклепку', 'Knows the Weak Rivet'),
  ('Spring in the Step', 'Пружина в кроці', 'Spring in the Step'),
  ('Skill, every 5 turns: a pounce off a spring for 200% damage.', 'Уміння, кожні 5 ходів: стрибок із пружини на 200% шкоди.', 'Skill, every 5 turns: a pounce off a spring for 200% damage.'),
  ('Mostly Original Parts', 'Деталі здебільшого рідні', 'Mostly Original Parts'),
  ('Tested on It First', 'Спершу випробувано на ньому', 'Tested on It First'),
  ('It Liked the Green One', 'Йому сподобалося зелене', 'It Liked the Green One'),
  ('Glows a Little', 'Трохи світиться', 'Glows a Little'),
  ('Smells the Wrong Bottle', 'Чує не ту пляшку', 'Smells the Wrong Bottle'),
  ('Licks the Spoon', 'Облизує ложку', 'Licks the Spoon'),
  ('Little Barrel', 'Барильце на шиї', 'Little Barrel'),
  ('Skill, every 5 turns: brings the little barrel and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить барильце й зцілює вас на 10%.', 'Skill, every 5 turns: brings the little barrel and heals you for 10%.'),
  ('Nobody Knows What It Was', 'Ніхто не знає, чим воно було', 'Nobody Knows What It Was'),
  ('Brass Porter', 'Латунний носій', 'Brass Porter'),
  ('Somebody left it at the inn to pay for a room. It carries bags, opens doors and stands in front of people.', 'Хтось лишив його в корчмі як плату за кімнату. Носить сумки, відчиняє двері й стає перед людьми.', 'Somebody left it at the inn to pay for a room. It carries bags, opens doors and stands in front of people.'),
  ('Artificer trainer', 'Наставник механіків', 'Artificer trainer'),
  ('A workshop with thick walls and a thin roof. The roof is cheaper to replace.', 'Майстерня з товстими стінами й тонким дахом. Дах дешевше міняти.', 'A workshop with thick walls and a thin roof. The roof is cheaper to replace.'),
  ('Three Good Springs', 'Три добрі пружини', 'Three Good Springs'),
  ('There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.', 'Усередині мохового жука є пружина. Ніхто не знає навіщо, а я вже й не питаю. Мені потрібні три. Ідіть по них і придивіться, як жук розбирається. Хто бачить, як річ розбирається, той бачить, як вона складається. Решта то гвинти.', 'There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.'),
  ('Crossbow', 'Арбалет', 'Crossbow'),
  ('Two-handed, with bolts of its own. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%.', 'Дворучний, болти має свої. Б''є Вправністю з 4 кроків й ігнорує 20% фізичного опору, на 5% повільніший. Кожен бій ви починаєте на крок далі, а відступаючи, пускаєте прощальний болт на 50%.', 'Two-handed, with bolts of its own. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%.'),
  ('Crossbows', 'Арбалети', 'Crossbows'),
  ('Crossbows, for the Artificer.', 'Арбалети, для Механіка.', 'Crossbows, for the Artificer.'),
  ('Willow Crossbow', 'Вербовий арбалет', 'Willow Crossbow'),
  ('Yew Crossbow', 'Тисовий арбалет', 'Yew Crossbow'),
  ('Ironwood Crossbow', 'Залізодеревний арбалет', 'Ironwood Crossbow'),
  ('Bogoak Crossbow', 'Моренодубовий арбалет', 'Bogoak Crossbow'),
  ('Emberwood Crossbow', 'Жарокорий арбалет', 'Emberwood Crossbow'),
  ('Stormwood Crossbow', 'Громобійний арбалет', 'Stormwood Crossbow'),
  ('Thornwood Crossbow', 'Терновий арбалет', 'Thornwood Crossbow'),
  ('Ghostbark Crossbow', 'Привидокорий арбалет', 'Ghostbark Crossbow'),
  ('Skyroot Crossbow', 'Небокореневий арбалет', 'Skyroot Crossbow'),
  ('Heartwood Crossbow', 'Серцевинний арбалет', 'Heartwood Crossbow'),
  ('Everything looks a little better through them. Mostly further away.', 'Крізь них усе трохи краще. Здебільшого тому, що далі.', 'Everything looks a little better through them. Mostly further away.'),
  ('Tin Goggles', 'Бляшані окуляри', 'Tin Goggles'),
  ('Copper Goggles', 'Мідні окуляри', 'Copper Goggles'),
  ('Brass Goggles', 'Латунні окуляри', 'Brass Goggles'),
  ('Smoked Goggles', 'Закопчені окуляри', 'Smoked Goggles'),
  ('Riveted Goggles', 'Клепані окуляри', 'Riveted Goggles'),
  ('Stormglass Goggles', 'Грозоскляні окуляри', 'Stormglass Goggles'),
  ('Quartz Goggles', 'Кварцові окуляри', 'Quartz Goggles'),
  ('Obsidian Goggles', 'Обсидіанові окуляри', 'Obsidian Goggles'),
  ('Skyglass Goggles', 'Небоскляні окуляри', 'Skyglass Goggles'),
  ('Starlens Goggles', 'Зорелінзові окуляри', 'Starlens Goggles'),
  ('Cracked Crossbow', 'Тріснутий арбалет', 'Cracked Crossbow'),
  ('The crack is where the good ideas get in.', 'Крізь тріщину заходять добрі ідеї.', 'The crack is where the good ideas get in.'),
  ('Scarecrow''s Argument', 'Аргумент опудала', 'Scarecrow''s Argument'),
  ('The crows did not believe the hat.', 'Капелюхові ворони не повірили.', 'The crows did not believe the hat.'),
  ('Cellar Door Opener', 'Відмикач льохів', 'Cellar Door Opener'),
  ('Knocking is slower.', 'Стукати довше.', 'Knocking is slower.'),
  ('Tax Collector', 'Збирач податків', 'Tax Collector'),
  ('It asks once, from forty paces.', 'Питає один раз, із сорока кроків.', 'It asks once, from forty paces.'),
  ('Second Opinion', 'Друга думка', 'Second Opinion'),
  ('It usually agrees with the first.', 'Зазвичай вона збігається з першою.', 'It usually agrees with the first.'),
  ('Widow''s Doorbell', 'Удовин дзвінок', 'Widow''s Doorbell'),
  ('He came home late. She had been practising.', 'Він прийшов пізно. Вона тренувалася.', 'He came home late. She had been practising.'),
  ('Saint of Small Holes', 'Святий малих дірок', 'Saint of Small Holes'),
  ('Patron of sieves, colanders and people who stood too close.', 'Покровитель сит, друшляків і тих, хто стояв заблизько.', 'Patron of sieves, colanders and people who stood too close.'),
  ('Letter of Dismissal', 'Лист про звільнення', 'Letter of Dismissal'),
  ('Short, clear, effective at once.', 'Короткий, ясний, чинний негайно.', 'Short, clear, effective at once.'),
  ('Harbourmaster''s No', 'Начальникове «ні»', 'Harbourmaster''s No'),
  ('The ship did not dock.', 'Корабель не причалив.', 'The ship did not dock.'),
  ('Argument Against Wings', 'Довід проти крил', 'Argument Against Wings'),
  ('So far nobody has come down to discuss it.', 'Обговорити це поки що ніхто не спустився.', 'So far nobody has come down to discuss it.'),
  ('Kiln Sister', 'Сестра печі', 'Kiln Sister'),
  ('The stock is warm. It is always warm.', 'Ложе тепле. Воно завжди тепле.', 'The stock is warm. It is always warm.'),
  ('Patience of the Deep', 'Терпіння глибин', 'Patience of the Deep'),
  ('It was loaded before the mountain was.', 'Його зарядили раніше, ніж насипали гору.', 'It was loaded before the mountain was.'),
  ('Final Draft', 'Остаточна редакція', 'Final Draft'),
  ('All the earlier versions exploded.', 'Усі попередні версії вибухнули.', 'All the earlier versions exploded.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
