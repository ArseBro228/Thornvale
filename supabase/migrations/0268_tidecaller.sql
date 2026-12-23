-- v0.35.8 "The Tidecaller": the seventeenth class, and the second that is on no list.
--   secret    a very rare fish (ing_golden_fish) bites only in the sea, and only for a hero who has none and does not know the secret. It is worth a small fortune. Whoever throws
--             it back into the sea has found the class (throw_back). Every other catch can be thrown back too, so that nothing gives the secret away.
--   crest     w_start_tidecaller lies outside, past the Turning Glass, behind two small nodes that everybody can see.
--   tide      every fight has a tide that turns every 4 turns. At low tide attacks and physical skills hit harder; at high tide spells hit and heal more and the foe hits softer.
--             What fits the tide gathers Swell. When the water comes in, a wave with all of it breaks over the foe; when it goes out, it takes the wounds of the hero along.
--             A Tidecaller can also call the tide: it turns at once, for no turn, every 4 turns.
--   subclass  Shorewalker: whenever the water goes out (and when a fight starts), two things lie on the beach, and one of them may be taken, for no turn. The Sea Steps Back.
--             Moonherd: the Moon grows every turn; when it is full, Spring Tide: for 3 turns it is high tide and low tide at once.
-- New keys in skills.fx: low: x, high: x, swell: n, moon: n, find: 1, ebbs: 1; for the two skills at hand: shoal: 1, spring: 1.
-- New keys on the mechanic (h_state.cm): wa ('l' low tide, 'h' high tide), wl (turns until it turns, this one included), wc (turn of the last call), bc (what lies on the beach),
--   bt (how many of it may still be taken), pk (things taken in this fight), mo (Moon), st (turns of Spring Tide that are left), n (Swell), rg (1: in the ring).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/tidecaller.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A seventeenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''deathless''::text%' and pg_get_constraintdef(oid) not like '%''tidecaller''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''deathless''::text', '''deathless''::text, ''tidecaller''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', '''stop'', ''repay'', ''recall'', ''redeal'', ''cross'']', '''stop'', ''repay'', ''recall'', ''redeal'', ''cross'', ''shoal'', ''spring'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------

-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('shorewalker', 'tidecaller', 'Shorewalker', 'Picks up what the sea leaves', 'The sea takes a lot. It also puts things back, and it never looks where.', '{"dmg_pct":0.1,"hp_pct":0.03,"crit":0.02}', 33),
('moonherd', 'tidecaller', 'Moonherd', 'Brings the moon home', 'Somebody has to bring it home in the morning. It does not come by itself.', '{"dmg_pct":0.06,"heal_pow":0.08,"spen":0.03}', 34)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('harpooner', 'tidecaller', 'Harpooner', 'You never miss. Sometimes you hit something else.', 1, 'shorewalker'),
('castaway', 'tidecaller', 'Castaway', 'Eleven years on a rock. You had it very comfortable in the end.', 2, 'shorewalker'),
('crabber', 'tidecaller', 'Crabber', 'You and the crabs have an agreement. They read it differently.', 3, 'shorewalker'),
('smuggler', 'tidecaller', 'Smuggler', 'There is nothing in the barrel. There is nothing in the second barrel either.', 4, 'shorewalker'),
('pearldiver', 'tidecaller', 'Pearl Diver', 'You can hold your breath longer than most people can hold a thought.', 5, 'shorewalker'),
('fogkeeper', 'tidecaller', 'Fogkeeper', 'You keep it in jars. The big one is for Sundays.', 1, 'moonherd'),
('lightkeeper', 'tidecaller', 'Lightkeeper', 'Two hundred and twelve steps. You have never met anybody at the top, and still you say good evening.', 2, 'moonherd'),
('jellyherd', 'tidecaller', 'Jellyherd', 'They have no brain and no bones, and they always know where they are going. You follow.', 3, 'moonherd'),
('deepspeaker', 'tidecaller', 'Deepspeaker', 'There is something at the bottom. You write to each other.', 4, 'moonherd'),
('saltmender', 'tidecaller', 'Saltmender', 'Everything heals in the sea. Some of it heals into something else.', 5, 'moonherd')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (60)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('three_points', 'tidecaller', 'Three Points', 'You make all of them at once. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('cold_feet', 'tidecaller', 'Cold Feet', 'The water is up to the knees already. Not to yours. 140% frost damage. The foe hits 20% softer for 3 turns.', 5, 5, 5, 'class', null, 'magic', 15, 197, false, 1.4, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('sea_air', 'tidecaller', 'Sea Air', 'The doctor recommended it. Then he was washed away. You heal 20% of max HP. It sheds your bleeding, burning and poison.', 10, 7, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"cleanse":1}'),
('salt_in_the_wound', 'tidecaller', 'Salt in the Wound', 'It is very healthy. You have read that on a barrel. 140% damage. Then 35% more every turn for 3 turns. +50% at low tide.', 15, 6, 15, 'class', null, 'physical', 24, 1142, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"low":0.5}'),
('the_water_comes_back', 'tidecaller', 'The Water Comes Back', 'It always does. It had only forgotten something here. 160% frost damage. +1 Swell.', 22, 7, 22, 'class', null, 'magic', 30, 2108, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"swell":1}'),
('haul_it_in', 'tidecaller', 'Haul It In', 'Something heavy. It swears. 170% damage. The foe misses its next attack.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('something_under_the_keel', 'tidecaller', 'Something Under the Keel', 'It is very long, and it is still going past. 170% shadow damage. +80% at high tide.', 38, 9, 38, 'class', null, 'magic', 45, 5055, true, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"high":0.8}'),
('everything_that_floats', 'tidecaller', 'Everything That Floats', 'You throw it. You are in luck, a lot of things float. 160% damage. All your Swell goes into the blow: +35% for each.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"pour":0.35}'),
('the_seventh_wave', 'tidecaller', 'The Seventh Wave', 'The first six were only looking around. 3 hits of 65% frost. +15% for each Swell you hold.', 55, 9, 48, 'class', null, 'magic', 65, 10500, false, 0.65, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'frost', null, false, null, 0, 0, null, '{"held":0.15}'),
('the_whole_sea_please', 'tidecaller', 'The Whole Sea, Please', 'You asked nicely. It is on its way. 220% frost damage. The foe misses its next attack. Then the tide turns.', 65, 10, 49, 'class', null, 'magic', 95, 15000, false, 2.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'frost', null, false, null, 0, 0, null, '{"ebbs":1}'),
('mine_now', 'tidecaller', 'Mine Now', 'It is the oldest law of the sea. You wrote it down this morning. 150% damage. +40% at low tide.', 10, 5, 70, 'role', null, 'physical', 20, 597, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'shorewalker', '{"low":0.4}'),
('rope_and_tar', 'tidecaller', 'Rope and Tar', 'It holds ships together. It holds people together, too, but not in a good way. 140% damage. The foe hits 25% softer for 3 turns.', 13, 5, 73, 'role', null, 'physical', 20, 909, false, 1.4, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'shorewalker', '{}'),
('look_what_i_found', 'tidecaller', 'Look What I Found', 'You are holding it by the wrong end. It works anyway. 140% damage. The sea leaves something more on the beach, whatever the tide is.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'shorewalker', '{"find":1}'),
('somebodys_rudder', 'tidecaller', 'Somebody''s Rudder', 'They will notice. It takes them a while to turn round, though. 170% damage. The foe misses its next attack.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'shorewalker', '{}'),
('moonmilk', 'tidecaller', 'Moonmilk', 'It is cold and it glows. You have stopped asking the moon about it. You heal 14% of max HP. +1 Moon.', 10, 5, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, 'moonherd', '{"lune":1}'),
('whistle_for_it', 'tidecaller', 'Whistle for It', 'It is far away, and it is not good at listening. Then it comes. 150% arcane damage. +50% at high tide.', 13, 5, 73, 'role', null, 'magic', 20, 909, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'moonherd', '{"high":0.5}'),
('the_dark_side', 'tidecaller', 'The Dark Side', 'It is just the side where you keep the shovel. 150% shadow damage. Then 35% more every turn for 3 turns.', 16, 6, 76, 'role', null, 'magic', 24, 1267, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'moonherd', '{}'),
('it_falls_a_little', 'tidecaller', 'It Falls a Little', 'Only a little. You catch it nearly every time. 160% frost damage. The foe hits 20% softer for 3 turns. +1 Moon.', 19, 7, 79, 'role', null, 'magic', 26, 1668, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, 'moonherd', '{"lune":1}'),
('line_and_all', null, 'Line and All', 'You had meant to let go of it. 160% damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'harpooner', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('reel', null, 'Reel', 'It is coming closer. This was a better idea from far away. 160% damage. The foe hits 20% softer for 3 turns. +50% at low tide.', 26, 6, 126, 'subclass', 'harpooner', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"low":0.5}'),
('between_the_third_and_fourth_rib', null, 'Between the Third and Fourth Rib', 'You count aloud. It makes them nervous. 170% damage. Always a critical hit.', 33, 7, 133, 'subclass', 'harpooner', 'physical', 46, 4034, false, 1.7, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('the_white_one', null, 'The White One', 'You have been after it for years. It turned out to be this one. 180% damage. 300% on a foe under 30% HP.', 40, 9, 140, 'subclass', 'harpooner', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0.3, 3, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('house_of_planks', null, 'House of Planks', 'Four walls and a door. You lock it. It is a principle. You defend this turn. You gain a shield of 18% of max HP.', 20, 5, 120, 'subclass', 'castaway', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.18, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('talking_to_a_coconut', null, 'Talking to a Coconut', 'It agrees with you. It did not always. You heal 16% of max HP. +1 Swell.', 26, 6, 126, 'subclass', 'castaway', 'support', 34, 2755, false, 0, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"swell":1}'),
('mark_on_the_wall', null, 'Mark on the Wall', 'One for every day. Today gets a big one. 170% damage. The foe hits 25% softer for 3 turns.', 33, 7, 133, 'subclass', 'castaway', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('a_ship_a_ship', null, 'A Ship! A Ship!', 'It does not stop. So you go to it. With the rock. 190% damage. The foe misses its next attack. The sea leaves something more on the beach, whatever the tide is.', 40, 9, 140, 'subclass', 'castaway', 'physical', 65, 5488, true, 1.9, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"find":1}'),
('pinch', null, 'Pinch', 'It is friendly. It also takes a finger. 3 hits of 60%.', 20, 5, 120, 'subclass', 'crabber', 'physical', 22, 1810, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('sideways', null, 'Sideways', 'Nobody expects it. You do not expect it either. You defend this turn. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 50% of your attack.', 26, 6, 126, 'subclass', 'crabber', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.14, 1, 'physical', null, false, null, 0, 0, null, '{"counter":0.5}'),
('boiling_water', null, 'Boiling Water', 'It was meant for dinner. Dinner can wait. 160% fire damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'crabber', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('the_pot_is_full', null, 'The Pot Is Full', 'You tip it over. All of them have had a bad day. 4 hits of 60%. +60% at low tide.', 40, 9, 140, 'subclass', 'crabber', 'physical', 65, 5488, true, 0.6, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"low":0.6}'),
('nothing_to_see', null, 'Nothing to See', 'You say it before anybody has looked. 150% shadow damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'smuggler', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('two_lanterns_for_the_sea', null, 'Two Lanterns for the Sea', 'It was three this time. That was a mistake, and it is burning. 160% fire damage. +1 Swell.', 26, 6, 126, 'subclass', 'smuggler', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"swell":1}'),
('false_bottom', null, 'False Bottom', 'They fall through it. It is what it is for. 170% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'smuggler', 'physical', 46, 4034, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('the_customs_officer_is_asleep', null, 'The Customs Officer Is Asleep', 'You have checked. You check once more, a bit harder. 4 hits of 65% shadow.', 40, 9, 140, 'subclass', 'smuggler', 'physical', 65, 5488, true, 0.65, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('one_long_breath', null, 'One Long Breath', 'You take all of it. Nobody else gets any. You get +18% critical hit chance for 3 turns. +1 Swell.', 20, 5, 120, 'subclass', 'pearldiver', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'crit', 0.18, 3, null, '{"swell":1}'),
('pressure', null, 'Pressure', 'It is only water. There is just a lot of it, and it is all above them. 160% frost damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'pearldiver', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('the_oyster_objects', null, 'The Oyster Objects', 'You had a knife ready for that argument. 170% damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'pearldiver', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('black_pearl', null, 'Black Pearl', 'There is one in every hundred. You show them the other ninety-nine first. 200% shadow damage. All your Swell goes into the blow: +25% for each.', 40, 9, 140, 'subclass', 'pearldiver', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"pour":0.25}'),
('where_are_you', null, 'Where Are You?', 'Here. No, here. This goes on for a while. 150% frost damage. The foe hits 25% softer for 3 turns.', 20, 5, 120, 'subclass', 'fogkeeper', 'magic', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('the_lid_comes_off', null, 'The Lid Comes Off', 'It was a good vintage. It smells of ships. 150% frost damage. Then 35% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'fogkeeper', 'magic', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('foghorn', null, 'Foghorn', 'It means: here is a rock. You are holding the rock. 170% lightning damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'fogkeeper', 'magic', 46, 4034, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('nobody_saw_the_coast', null, 'Nobody Saw the Coast', 'It was where it always is. That is the sad part. 200% shadow damage. The foe hits 30% softer for 3 turns. +1 Moon.', 40, 9, 140, 'subclass', 'fogkeeper', 'magic', 65, 5488, true, 2, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"lune":1}'),
('the_beam_comes_round', null, 'The Beam Comes Round', 'It comes round every nine seconds. Nobody has ever been ready. 160% arcane damage. +50% at high tide.', 20, 5, 120, 'subclass', 'lightkeeper', 'magic', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"high":0.5}'),
('lamp_oil', null, 'Lamp Oil', 'You carry it up. It comes down much faster. 150% fire damage. Then 35% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'lightkeeper', 'magic', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('three_short_three_long', null, 'Three Short, Three Long', 'It is a signal. It means that this will hurt. 4 hits of 55% arcane.', 33, 7, 133, 'subclass', 'lightkeeper', 'magic', 46, 4034, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_lamp_goes_out', null, 'The Lamp Goes Out', 'Only for a moment. You wanted to see what it does. 200% shadow damage. The foe misses its next attack. +1 Moon.', 40, 9, 140, 'subclass', 'lightkeeper', 'magic', 65, 5488, true, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"lune":1}'),
('do_not_rub_it', null, 'Do Not Rub It', 'They rub it. Everybody rubs it. 140% poison damage. Then 40% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'jellyherd', 'magic', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('a_long_pink_arm', null, 'A Long Pink Arm', 'Whose arm it is, nobody has found out in time. 160% poison damage. You drain 25% of the damage as HP.', 26, 6, 126, 'subclass', 'jellyherd', 'magic', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('soft_parade', null, 'Soft Parade', 'Two thousand of them. They glow in time. 4 hits of 55% lightning.', 33, 7, 133, 'subclass', 'jellyherd', 'magic', 46, 4034, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('it_was_not_a_balloon', null, 'It Was Not a Balloon', 'You had said so. Twice. 190% poison damage. Then 45% more every turn for 3 turns. +40% at high tide.', 40, 9, 140, 'subclass', 'jellyherd', 'magic', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 3, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{"high":0.4}'),
('dear_friend', null, 'Dear Friend', 'You read the letter aloud. The foe understands more of it than you do. 150% shadow damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'deepspeaker', 'magic', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('it_waves', null, 'It Waves', 'With all of them. You wave back. 4 hits of 55%.', 26, 6, 126, 'subclass', 'deepspeaker', 'magic', 34, 2755, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('forty_fathoms', null, 'Forty Fathoms', 'You let them have a look. They did not ask to. 170% frost damage. The foe hits 25% softer for 3 turns. +50% at high tide.', 33, 7, 133, 'subclass', 'deepspeaker', 'magic', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"high":0.5}'),
('it_is_coming_up', null, 'It Is Coming Up', 'It has bought a hat for the occasion. 210% shadow damage. +12% for each Swell you hold.', 40, 9, 140, 'subclass', 'deepspeaker', 'magic', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"held":0.12}'),
('a_pinch_of_it', null, 'A Pinch of It', 'On the tongue, over the shoulder, into the wound. In that order. You heal 18% of max HP. +1 Moon.', 20, 5, 120, 'subclass', 'saltmender', 'support', 22, 1810, false, 0, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"lune":1}'),
('bathing_day', null, 'Bathing Day', 'Everybody in. The water is dreadful. You gain a shield of 20% of max HP. It sheds your bleeding, burning and poison. +1 Swell.', 26, 6, 126, 'subclass', 'saltmender', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'frost', null, false, null, 0, 0, null, '{"cleanse":1,"swell":1}'),
('dried_out', null, 'Dried Out', 'It keeps for years that way. You did not say what does. 160% frost damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'saltmender', 'magic', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('good_for_the_joints', null, 'Good for the Joints', 'Yours, mainly. 180% frost damage. You drain 30% of the damage as HP. +40% at high tide.', 40, 9, 140, 'subclass', 'saltmender', 'magic', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'frost', null, false, null, 0, 0, null, '{"high":0.4}'),
('sea_steps_back', 'tidecaller', 'The Sea Steps Back', 'Much too far. It wants to show you something. The water goes out at once, whatever the tide was, and low tide starts anew. Three things lie on the beach instead of two, and you may take two of them. It costs no turn.', 10, 8, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, 'shorewalker', '{"shoal":1}'),
('spring_tide', 'tidecaller', 'Spring Tide', 'It has nothing to do with spring. It has a lot to do with you. Only with a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the Moon is new again. It costs no turn.', 10, 0, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, 'moonherd', '{"spring":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_walks_like_on_a_deck', 'tidecaller', null, 'Walks Like on a Deck', '{"atk_pct":0.08,"skill_pct":0.08}', 0),
('m_never_quite_dry', 'tidecaller', null, 'Never Quite Dry', '{"hp_pct":0.12,"heal_power":0.08}', 1),
('m_knows_when_to_duck', 'tidecaller', null, 'Knows When to Duck', '{"skill_pct":0.14,"dodge":0.03,"def_pct":-0.06}', 2),
('m_nets_full_of_other_things', 'tidecaller', null, 'Nets Full of Other Things', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_eye_of_the_needle', 'tidecaller', 'harpooner', 'Eye of the Needle', '{"pen":0.06,"crit":0.02}', 4),
('m_strong_back_short_temper', 'tidecaller', 'harpooner', 'Strong Back, Short Temper', '{"atk_pct":0.1,"hp_pct":0.05}', 5),
('m_eats_anything', 'tidecaller', 'castaway', 'Eats Anything', '{"hp_pct":0.1,"regen":0.004}', 6),
('m_shirt_of_sailcloth', 'tidecaller', 'castaway', 'Shirt of Sailcloth', '{"def_pct":0.1,"hp_pct":0.05}', 7),
('m_hard_outside', 'tidecaller', 'crabber', 'Hard Outside', '{"def_pct":0.1,"thorns":0.08}', 8),
('m_soft_inside', 'tidecaller', 'crabber', 'Soft Inside', '{"hp_pct":0.1,"res_all":0.03}', 9),
('m_knows_every_cave', 'tidecaller', 'smuggler', 'Knows Every Cave', '{"dodge":0.04,"loot_pct":0.1}', 10),
('m_a_coat_with_forty_pockets', 'tidecaller', 'smuggler', 'A Coat with Forty Pockets', '{"double_strike":0.04,"atk_pct":0.05}', 11),
('m_eyes_open_under_water', 'tidecaller', 'pearldiver', 'Eyes Open Under Water', '{"crit":0.04,"acc":0.03}', 12),
('m_shining_things', 'tidecaller', 'pearldiver', 'Shining Things', '{"crit_dmg":0.25,"gold_pct":0.08}', 13),
('m_walks_around_corners', 'tidecaller', 'fogkeeper', 'Walks Around Corners', '{"dodge":0.04,"hp_pct":0.05}', 14),
('m_speaks_quietly', 'tidecaller', 'fogkeeper', 'Speaks Quietly', '{"weaken":0.08,"skill_pct":0.05}', 15),
('m_never_sleeps_before_dawn', 'tidecaller', 'lightkeeper', 'Never Sleeps Before Dawn', '{"skill_pct":0.1,"mregen":0.01}', 16),
('m_polished_glass', 'tidecaller', 'lightkeeper', 'Polished Glass', '{"crit":0.04,"crit_dmg":0.08}', 17),
('m_no_bones_about_it', 'tidecaller', 'jellyherd', 'No Bones About It', '{"hp_pct":0.1,"res_all":0.04}', 18),
('m_drinks_through_the_skin', 'tidecaller', 'jellyherd', 'Drinks Through the Skin', '{"lifesteal":0.04,"hp_pct":0.05}', 19),
('m_reads_between_the_bubbles', 'tidecaller', 'deepspeaker', 'Reads Between the Bubbles', '{"spen":0.05,"skill_pct":0.05}', 20),
('m_pressure_in_the_ears', 'tidecaller', 'deepspeaker', 'Pressure in the Ears', '{"skill_pct":0.1,"res_all":0.03}', 21),
('m_white_hands', 'tidecaller', 'saltmender', 'White Hands', '{"heal_power":0.1,"hp_pct":0.05}', 22),
('m_nothing_goes_bad', 'tidecaller', 'saltmender', 'Nothing Goes Bad', '{"hp_pct":0.1,"res_all":0.03}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_shorewalker_root', null, 1, 0, 'Shorewalker', 'The sea takes a lot. It also puts things back, and it never looks where.', 'multi', 0, 1, 'branch', 'Shorewalker', 'start', 0, 905, '{}', null, 10, null, 'shorewalker', '{}', null, null, null, null, null, null),
('b_shorewalker_t1', null, 1, 1, 'Shorewalker', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'minor', 0, 745, '{b_shorewalker_root}', null, 10, null, 'shorewalker', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_shorewalker_t2', null, 1, 2, 'Walks Like on a Deck', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'notable', 0, 625, '{b_shorewalker_t1}', null, 10, null, 'shorewalker', '{"atk_pct":0.04,"skill_pct":0.04}', 'm_walks_like_on_a_deck', null, null, null, null, null),
('b_shorewalker_fork_a', null, 1, 3, 'Both Eyes on the Sand', 'You have not seen the sky for a week. It was probably still there.', 'multi', 0, 1, 'branch', 'Shorewalker', 'fork', -33, 475, '{b_shorewalker_t2}', null, 12, null, 'shorewalker', '{"beach:more":1}', null, null, null, null, 'b_shorewalker_fork', null),
('b_shorewalker_fork_b', null, 1, 4, 'A Good Arm', 'Everything is a stone if you are quick enough.', 'multi', 0, 1, 'branch', 'Shorewalker', 'fork', 33, 475, '{b_shorewalker_t2}', null, 12, null, 'shorewalker', '{"beach:dmg":0.4}', null, null, null, null, 'b_shorewalker_fork', null),
('b_shorewalker_fork', null, 1, 5, 'Shorewalker', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'minor', 0, 335, '{b_shorewalker_t2,b_shorewalker_fork_a,b_shorewalker_fork_b}', null, 10, null, 'shorewalker', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_shorewalker_m_never_quite_dry', null, 1, 6, 'Never Quite Dry', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'notable', -350, 635, '{b_shorewalker_t1}', null, 10, null, 'shorewalker', '{"hp_pct":0.06,"heal_power":0.04}', 'm_never_quite_dry', null, null, null, null, null),
('b_shorewalker_m_knows_when_to_duck', null, 1, 7, 'Knows When to Duck', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'curse', 355, 530, '{b_shorewalker_t2}', null, 15, null, 'shorewalker', '{"skill_pct":0.07,"dodge":0.015,"def_pct":-0.03}', 'm_knows_when_to_duck', null, null, null, null, null),
('b_shorewalker_m_nets_full_of_other_things', null, 1, 8, 'Nets Full of Other Things', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'notable', -355, 390, '{b_shorewalker_t2}', null, 25, null, 'shorewalker', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_nets_full_of_other_things', null, null, null, null, null),
('b_shorewalker_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Shorewalker', 'graft', 350, 370, '{b_shorewalker_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'shorewalker', '{}', null, null, null, null, null, null),
('b_shorewalker_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'minor', 0, 1090, '{b_shorewalker_root}', null, 40, null, 'shorewalker', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_shorewalker_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Shorewalker', 'notable', -270, 1190, '{b_shorewalker_d1}', null, 44, null, 'shorewalker', '{"atk_pct":0.032,"skill_pct":0.032}', null, null, null, null, null, null),
('b_shorewalker_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Shorewalker', 'minor', -450, 1262, '{b_shorewalker_d2}', null, 48, null, 'shorewalker', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_shorewalker_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Shorewalker', 'notable', -640, 1300, '{b_shorewalker_d3}', null, 55, null, 'shorewalker', '{"atk_pct":0.04,"skill_pct":0.04}', null, null, null, null, null, null),
('b_shorewalker_combo', null, 1, 14, 'It Goes with the Other One', 'Nobody has seen the other one. You are sure of it.', 'multi', 0, 1, 'branch', 'Shorewalker', 'combo', 270, 1190, '{b_shorewalker_d1}', null, 40, null, 'shorewalker', '{"combo:dmg":0.05,"pocket:dmg":0.01}', null, null, null, null, null, null),
('b_shorewalker_curse', null, 1, 15, 'Something That Wants to Go Back', 'It is in your left pocket. It pulls to the south.', 'multi', 0, 1, 'branch', 'Shorewalker', 'curse', 620, 1290, '{b_shorewalker_combo}', null, 50, null, 'shorewalker', '{"pocket:dmg":0.03,"beach:dmg":0.3,"hp_pct":-0.12}', null, null, null, null, null, null),
('harpooner_fork_a', 'harpooner', 1, 16, 'A Longer Line', null, 'multi', 0, 1, 'branch', 'Harpooner', 'fork', -511, 320, '{b_shorewalker_fork}', 'harpooner', 20, null, 'shorewalker', '{"tide:long":1}', null, null, null, null, 'harpooner_fork', null),
('harpooner_fork_b', 'harpooner', 1, 17, 'A Sharper Hook', null, 'multi', 0, 1, 'branch', 'Harpooner', 'fork', -445, 320, '{b_shorewalker_fork}', 'harpooner', 20, null, 'shorewalker', '{"tide:low":0.12}', null, null, null, null, 'harpooner_fork', null),
('harpooner_n0', 'harpooner', 1, 18, 'Harpooner', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -814, 247, '{b_shorewalker_fork,harpooner_fork_a,harpooner_fork_b}', 'harpooner', 20, null, 'shorewalker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('harpooner_k0', 'harpooner', 1, 19, 'Harpooner', null, 'multi', 0, 1, 'branch', 'Harpooner', 'notable', -1010, 110, '{harpooner_n0}', 'harpooner', 20, null, 'shorewalker', '{"atk_pct":0.1}', null, 'harpooner_cap', null, null, null, null),
('harpooner_n1', 'harpooner', 1, 20, 'Harpooner', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -1116, 66, '{harpooner_k0}', 'harpooner', 22, null, 'shorewalker', '{"atk_pct":0.025}', null, 'harpooner_cap', null, null, null, null),
('harpooner_m1', 'harpooner', 1, 21, 'Eye of the Needle', null, 'multi', 0, 1, 'branch', 'Harpooner', 'notable', -1160, -40, '{harpooner_n1}', 'harpooner', 20, null, 'shorewalker', '{"pen":0.03,"crit":0.01}', 'm_eye_of_the_needle', 'harpooner_cap', null, null, null, null),
('harpooner_x1', 'harpooner', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -1116, -146, '{harpooner_m1}', 'harpooner', 28, null, 'shorewalker', '{"atk_pct":0.04}', null, 'harpooner_cap', null, null, null, null),
('harpooner_grow', 'harpooner', 1, 23, 'Notches on the Shaft', 'One of them is for a door. It moved.', 'multi', 0, 1, 'branch', 'Harpooner', 'grow', -1010, -190, '{harpooner_x1}', 'harpooner', 30, null, 'shorewalker', '{"atk_pct":0.08}', null, 'harpooner_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('harpooner_x2', 'harpooner', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -904, -146, '{harpooner_grow}', 'harpooner', 32, null, 'shorewalker', '{"pen":0.035}', null, 'harpooner_cap', null, null, null, null),
('harpooner_m2', 'harpooner', 1, 25, 'Strong Back, Short Temper', null, 'multi', 0, 1, 'branch', 'Harpooner', 'notable', -860, -40, '{harpooner_x2}', 'harpooner', 25, null, 'shorewalker', '{"atk_pct":0.05,"hp_pct":0.025}', 'm_strong_back_short_temper', 'harpooner_cap', null, null, null, null),
('harpooner_n2', 'harpooner', 1, 26, 'Harpooner', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -904, 66, '{harpooner_m2,harpooner_k0}', 'harpooner', 25, null, 'shorewalker', '{"pen":0.025}', null, 'harpooner_cap', null, null, null, null),
('harpooner_cap', 'harpooner', 1, 27, 'The One That Did Not Get Away', null, 'multi', 0, 1, 'branch', 'Harpooner', 'keystone', -1010, -40, '{harpooner_k0,harpooner_grow}', 'harpooner', 35, null, 'shorewalker', '{"pen":0.1}', null, null, '{"tide:low":0.05}', 8, null, null),
('harpooner_x3', 'harpooner', 1, 28, 'It Was This Big', 'You need longer arms to tell it properly.', 'multi', 0, 1, 'branch', 'Harpooner', 'notable', -1010, -308, '{harpooner_grow}', 'harpooner', 50, null, 'shorewalker', '{"atk_pct":0.06,"pen":0.06}', null, null, null, null, null, null),
('harpooner_x4', 'harpooner', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -1076, -392, '{harpooner_x3}', 'harpooner', 55, null, 'shorewalker', '{"atk_pct":0.04}', null, null, null, null, null, null),
('harpooner_x5', 'harpooner', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Harpooner', 'minor', -944, -392, '{harpooner_x3}', 'harpooner', 60, null, 'shorewalker', '{"pen":0.035}', null, null, null, null, null, null),
('harpooner_x6', 'harpooner', 1, 31, 'The End of the Line', 'Something is holding the other end. It is polite about it.', 'multi', 0, 1, 'branch', 'Harpooner', 'keystone', -1010, -482, '{harpooner_x4,harpooner_x5}', 'harpooner', 65, null, 'shorewalker', '{"pen":0.075,"tide:low":0.1,"swell:cap":1}', null, null, null, null, null, null),
('castaway_fork_a', 'castaway', 1, 32, 'Good Neighbour', null, 'multi', 0, 1, 'branch', 'Castaway', 'fork', -314, 58, '{b_shorewalker_fork}', 'castaway', 20, null, 'shorewalker', '{"beach:heal":0.04}', null, null, null, null, 'castaway_fork', null),
('castaway_fork_b', 'castaway', 1, 33, 'No Neighbours', null, 'multi', 0, 1, 'branch', 'Castaway', 'fork', -248, 58, '{b_shorewalker_fork}', 'castaway', 20, null, 'shorewalker', '{"tide:calm":0.08}', null, null, null, null, 'castaway_fork', null),
('castaway_n0', 'castaway', 1, 34, 'Castaway', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -476, -231, '{b_shorewalker_fork,castaway_fork_a,castaway_fork_b}', 'castaway', 20, null, 'shorewalker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('castaway_k0', 'castaway', 1, 35, 'Castaway', null, 'multi', 0, 1, 'branch', 'Castaway', 'notable', -590, -490, '{castaway_n0}', 'castaway', 20, null, 'shorewalker', '{"hp_pct":0.2}', null, 'castaway_cap', null, null, null, null),
('castaway_n1', 'castaway', 1, 36, 'Castaway', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -696, -534, '{castaway_k0}', 'castaway', 22, null, 'shorewalker', '{"hp_pct":0.05}', null, 'castaway_cap', null, null, null, null),
('castaway_m1', 'castaway', 1, 37, 'Eats Anything', null, 'multi', 0, 1, 'branch', 'Castaway', 'notable', -740, -640, '{castaway_n1}', 'castaway', 20, null, 'shorewalker', '{"hp_pct":0.05,"regen":0.002}', 'm_eats_anything', 'castaway_cap', null, null, null, null),
('castaway_x1', 'castaway', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -696, -746, '{castaway_m1}', 'castaway', 28, null, 'shorewalker', '{"hp_pct":0.06}', null, 'castaway_cap', null, null, null, null),
('castaway_grow', 'castaway', 1, 39, 'Days on the Rock', 'You go back there sometimes. To rest from people.', 'multi', 0, 1, 'branch', 'Castaway', 'grow', -590, -790, '{castaway_x1}', 'castaway', 30, null, 'shorewalker', '{"hp_pct":0.09}', null, 'castaway_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('castaway_x2', 'castaway', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -484, -746, '{castaway_grow}', 'castaway', 32, null, 'shorewalker', '{"def_pct":0.05}', null, 'castaway_cap', null, null, null, null),
('castaway_m2', 'castaway', 1, 41, 'Shirt of Sailcloth', null, 'multi', 0, 1, 'branch', 'Castaway', 'notable', -440, -640, '{castaway_x2}', 'castaway', 25, null, 'shorewalker', '{"def_pct":0.05,"hp_pct":0.025}', 'm_shirt_of_sailcloth', 'castaway_cap', null, null, null, null),
('castaway_n2', 'castaway', 1, 42, 'Castaway', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -484, -534, '{castaway_m2,castaway_k0}', 'castaway', 25, null, 'shorewalker', '{"def_pct":0.038}', null, 'castaway_cap', null, null, null, null),
('castaway_cap', 'castaway', 1, 43, 'King of a Small Island', null, 'multi', 0, 1, 'branch', 'Castaway', 'keystone', -590, -640, '{castaway_k0,castaway_grow}', 'castaway', 35, null, 'shorewalker', '{"def_pct":0.15}', null, null, '{"beach:heal":0.01}', 8, null, null),
('castaway_x3', 'castaway', 1, 44, 'The Goat Remembers You', 'It was a hard goodbye. The goat was quite cheerful.', 'multi', 0, 1, 'branch', 'Castaway', 'notable', -590, -908, '{castaway_grow}', 'castaway', 50, null, 'shorewalker', '{"hp_pct":0.08,"def_pct":0.08}', null, null, null, null, null, null),
('castaway_x4', 'castaway', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -656, -992, '{castaway_x3}', 'castaway', 55, null, 'shorewalker', '{"hp_pct":0.06}', null, null, null, null, null, null),
('castaway_x5', 'castaway', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Castaway', 'minor', -524, -992, '{castaway_x3}', 'castaway', 60, null, 'shorewalker', '{"def_pct":0.05}', null, null, null, null, null, null),
('castaway_x6', 'castaway', 1, 47, 'Message in a Bottle', 'You threw it in years ago. It says: do not come, it is lovely.', 'multi', 0, 1, 'branch', 'Castaway', 'keystone', -590, -1082, '{castaway_x4,castaway_x5}', 'castaway', 65, null, 'shorewalker', '{"def_pct":0.112,"beach:more":1,"beach:heal":0.03}', null, null, null, null, null, null),
('crabber_fork_a', 'crabber', 1, 48, 'Two Big Claws', null, 'multi', 0, 1, 'branch', 'Crabber', 'fork', -33, -64, '{b_shorewalker_fork}', 'crabber', 20, null, 'shorewalker', '{"beach:dmg":0.35}', null, null, null, null, 'crabber_fork', null),
('crabber_fork_b', 'crabber', 1, 49, 'Eight Small Legs', null, 'multi', 0, 1, 'branch', 'Crabber', 'fork', 33, -64, '{b_shorewalker_fork}', 'crabber', 20, null, 'shorewalker', '{"tide:call":1}', null, null, null, null, 'crabber_fork', null),
('crabber_n0', 'crabber', 1, 50, 'Crabber', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', 0, -420, '{b_shorewalker_fork,crabber_fork_a,crabber_fork_b}', 'crabber', 20, null, 'shorewalker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('crabber_k0', 'crabber', 1, 51, 'Crabber', null, 'multi', 0, 1, 'branch', 'Crabber', 'notable', 0, -700, '{crabber_n0}', 'crabber', 20, null, 'shorewalker', '{"def_pct":0.14}', null, 'crabber_cap', null, null, null, null),
('crabber_n1', 'crabber', 1, 52, 'Crabber', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', -106, -744, '{crabber_k0}', 'crabber', 22, null, 'shorewalker', '{"def_pct":0.035}', null, 'crabber_cap', null, null, null, null),
('crabber_m1', 'crabber', 1, 53, 'Hard Outside', null, 'multi', 0, 1, 'branch', 'Crabber', 'notable', -150, -850, '{crabber_n1}', 'crabber', 20, null, 'shorewalker', '{"def_pct":0.05,"thorns":0.04}', 'm_hard_outside', 'crabber_cap', null, null, null, null),
('crabber_x1', 'crabber', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', -106, -956, '{crabber_m1}', 'crabber', 28, null, 'shorewalker', '{"def_pct":0.05}', null, 'crabber_cap', null, null, null, null),
('crabber_grow', 'crabber', 1, 55, 'Shells Outgrown', 'You keep them all. The small one has a curtain.', 'multi', 0, 1, 'branch', 'Crabber', 'grow', 0, -1000, '{crabber_x1}', 'crabber', 30, null, 'shorewalker', '{"def_pct":0.08}', null, 'crabber_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('crabber_x2', 'crabber', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', 106, -956, '{crabber_grow}', 'crabber', 32, null, 'shorewalker', '{"thorns":0.13}', null, 'crabber_cap', null, null, null, null),
('crabber_m2', 'crabber', 1, 57, 'Soft Inside', null, 'multi', 0, 1, 'branch', 'Crabber', 'notable', 150, -850, '{crabber_x2}', 'crabber', 25, null, 'shorewalker', '{"hp_pct":0.05,"res_all":0.015}', 'm_soft_inside', 'crabber_cap', null, null, null, null),
('crabber_n2', 'crabber', 1, 58, 'Crabber', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', 106, -744, '{crabber_m2,crabber_k0}', 'crabber', 25, null, 'shorewalker', '{"thorns":0.125}', null, 'crabber_cap', null, null, null, null),
('crabber_cap', 'crabber', 1, 59, 'Nobody Moves House Like You', null, 'multi', 0, 1, 'branch', 'Crabber', 'keystone', 0, -850, '{crabber_k0,crabber_grow}', 'crabber', 35, null, 'shorewalker', '{"thorns":0.5}', null, null, '{"tide:calm":0.02}', 8, null, null),
('crabber_x3', 'crabber', 1, 60, 'An Old Score with a Lobster', 'It was about a rock. It is still about the rock.', 'multi', 0, 1, 'branch', 'Crabber', 'notable', 0, -1118, '{crabber_grow}', 'crabber', 50, null, 'shorewalker', '{"def_pct":0.08,"thorns":0.28}', null, null, null, null, null, null),
('crabber_x4', 'crabber', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', -66, -1202, '{crabber_x3}', 'crabber', 55, null, 'shorewalker', '{"def_pct":0.05}', null, null, null, null, null, null),
('crabber_x5', 'crabber', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Crabber', 'minor', 66, -1202, '{crabber_x3}', 'crabber', 60, null, 'shorewalker', '{"thorns":0.13}', null, null, null, null, null, null),
('crabber_x6', 'crabber', 1, 63, 'The Big One Under the Pier', 'It has a name. The harbour does not say it after dark.', 'multi', 0, 1, 'branch', 'Crabber', 'keystone', 0, -1292, '{crabber_x4,crabber_x5}', 'crabber', 65, null, 'shorewalker', '{"thorns":0.375,"tide:calm":0.08,"pocket:max":1}', null, null, null, null, null, null),
('smuggler_fork_a', 'smuggler', 1, 64, 'Deep Pockets', null, 'multi', 0, 1, 'branch', 'Smuggler', 'fork', 248, 58, '{b_shorewalker_fork}', 'smuggler', 20, null, 'shorewalker', '{"pocket:max":1}', null, null, null, null, 'smuggler_fork', null),
('smuggler_fork_b', 'smuggler', 1, 65, 'Quick Hands', null, 'multi', 0, 1, 'branch', 'Smuggler', 'fork', 314, 58, '{b_shorewalker_fork}', 'smuggler', 20, null, 'shorewalker', '{"pocket:dmg":0.012}', null, null, null, null, 'smuggler_fork', null),
('smuggler_n0', 'smuggler', 1, 66, 'Smuggler', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 476, -231, '{b_shorewalker_fork,smuggler_fork_a,smuggler_fork_b}', 'smuggler', 20, null, 'shorewalker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('smuggler_k0', 'smuggler', 1, 67, 'Smuggler', null, 'multi', 0, 1, 'branch', 'Smuggler', 'notable', 590, -490, '{smuggler_n0}', 'smuggler', 20, null, 'shorewalker', '{"dodge":0.06}', null, 'smuggler_cap', null, null, null, null),
('smuggler_n1', 'smuggler', 1, 68, 'Smuggler', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 484, -534, '{smuggler_k0}', 'smuggler', 22, null, 'shorewalker', '{"dodge":0.015}', null, 'smuggler_cap', null, null, null, null),
('smuggler_m1', 'smuggler', 1, 69, 'Knows Every Cave', null, 'multi', 0, 1, 'branch', 'Smuggler', 'notable', 440, -640, '{smuggler_n1}', 'smuggler', 20, null, 'shorewalker', '{"dodge":0.02,"loot_pct":0.05}', 'm_knows_every_cave', 'smuggler_cap', null, null, null, null),
('smuggler_x1', 'smuggler', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 484, -746, '{smuggler_m1}', 'smuggler', 28, null, 'shorewalker', '{"dodge":0.024}', null, 'smuggler_cap', null, null, null, null),
('smuggler_grow', 'smuggler', 1, 71, 'Nights Without a Moon', 'You asked it to stay away. It owed you something.', 'multi', 0, 1, 'branch', 'Smuggler', 'grow', 590, -790, '{smuggler_x1}', 'smuggler', 30, null, 'shorewalker', '{"dodge":0.05}', null, 'smuggler_cap', null, null, null, '{"deed":"night","goal":60,"steps":10}'),
('smuggler_x2', 'smuggler', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 696, -746, '{smuggler_grow}', 'smuggler', 32, null, 'shorewalker', '{"double_strike":0.045}', null, 'smuggler_cap', null, null, null, null),
('smuggler_m2', 'smuggler', 1, 73, 'A Coat with Forty Pockets', null, 'multi', 0, 1, 'branch', 'Smuggler', 'notable', 740, -640, '{smuggler_x2}', 'smuggler', 25, null, 'shorewalker', '{"double_strike":0.02,"atk_pct":0.025}', 'm_a_coat_with_forty_pockets', 'smuggler_cap', null, null, null, null),
('smuggler_n2', 'smuggler', 1, 74, 'Smuggler', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 696, -534, '{smuggler_m2,smuggler_k0}', 'smuggler', 25, null, 'shorewalker', '{"double_strike":0.038}', null, 'smuggler_cap', null, null, null, null),
('smuggler_cap', 'smuggler', 1, 75, 'Fell off a Ship', null, 'multi', 0, 1, 'branch', 'Smuggler', 'keystone', 590, -640, '{smuggler_k0,smuggler_grow}', 'smuggler', 35, null, 'shorewalker', '{"double_strike":0.15}', null, null, '{"pocket:dmg":0.004}', 8, null, null),
('smuggler_x3', 'smuggler', 1, 76, 'The Tunnel Under the Church', 'The priest knows. The priest likes the brandy.', 'multi', 0, 1, 'branch', 'Smuggler', 'notable', 590, -908, '{smuggler_grow}', 'smuggler', 50, null, 'shorewalker', '{"dodge":0.04,"double_strike":0.08}', null, null, null, null, null, null),
('smuggler_x4', 'smuggler', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 524, -992, '{smuggler_x3}', 'smuggler', 55, null, 'shorewalker', '{"dodge":0.024}', null, null, null, null, null, null),
('smuggler_x5', 'smuggler', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Smuggler', 'minor', 656, -992, '{smuggler_x3}', 'smuggler', 60, null, 'shorewalker', '{"double_strike":0.045}', null, null, null, null, null, null),
('smuggler_x6', 'smuggler', 1, 79, 'Everybody''s Cousin', 'You have eleven surnames. Three of them are wanted.', 'multi', 0, 1, 'branch', 'Smuggler', 'keystone', 590, -1082, '{smuggler_x4,smuggler_x5}', 'smuggler', 65, null, 'shorewalker', '{"double_strike":0.112,"pocket:max":1,"pocket:dmg":0.01}', null, null, null, null, null, null),
('pearldiver_fork_a', 'pearldiver', 1, 80, 'Deeper', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'fork', 445, 320, '{b_shorewalker_fork}', 'pearldiver', 20, null, 'shorewalker', '{"swell:cap":1}', null, null, null, null, 'pearldiver_fork', null),
('pearldiver_fork_b', 'pearldiver', 1, 81, 'Longer', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'fork', 511, 320, '{b_shorewalker_fork}', 'pearldiver', 20, null, 'shorewalker', '{"tide:long":1}', null, null, null, null, 'pearldiver_fork', null),
('pearldiver_n0', 'pearldiver', 1, 82, 'Pearl Diver', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 814, 247, '{b_shorewalker_fork,pearldiver_fork_a,pearldiver_fork_b}', 'pearldiver', 20, null, 'shorewalker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('pearldiver_k0', 'pearldiver', 1, 83, 'Pearl Diver', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'notable', 1010, 110, '{pearldiver_n0}', 'pearldiver', 20, null, 'shorewalker', '{"crit":0.06}', null, 'pearldiver_cap', null, null, null, null),
('pearldiver_n1', 'pearldiver', 1, 84, 'Pearl Diver', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 904, 66, '{pearldiver_k0}', 'pearldiver', 22, null, 'shorewalker', '{"crit":0.015}', null, 'pearldiver_cap', null, null, null, null),
('pearldiver_m1', 'pearldiver', 1, 85, 'Eyes Open Under Water', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'notable', 860, -40, '{pearldiver_n1}', 'pearldiver', 20, null, 'shorewalker', '{"crit":0.02,"acc":0.015}', 'm_eyes_open_under_water', 'pearldiver_cap', null, null, null, null),
('pearldiver_x1', 'pearldiver', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 904, -146, '{pearldiver_m1}', 'pearldiver', 28, null, 'shorewalker', '{"crit":0.024}', null, 'pearldiver_cap', null, null, null, null),
('pearldiver_grow', 'pearldiver', 1, 87, 'Pearls on a String', 'One is not a pearl. You have not told the others.', 'multi', 0, 1, 'branch', 'Pearl Diver', 'grow', 1010, -190, '{pearldiver_x1}', 'pearldiver', 30, null, 'shorewalker', '{"crit":0.05}', null, 'pearldiver_cap', null, null, null, '{"deed":"crits","goal":500,"steps":10}'),
('pearldiver_x2', 'pearldiver', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 1116, -146, '{pearldiver_grow}', 'pearldiver', 32, null, 'shorewalker', '{"crit_dmg":0.12}', null, 'pearldiver_cap', null, null, null, null),
('pearldiver_m2', 'pearldiver', 1, 89, 'Shining Things', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'notable', 1160, -40, '{pearldiver_x2}', 'pearldiver', 25, null, 'shorewalker', '{"crit_dmg":0.125,"gold_pct":0.04}', 'm_shining_things', 'pearldiver_cap', null, null, null, null),
('pearldiver_n2', 'pearldiver', 1, 90, 'Pearl Diver', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 1116, 66, '{pearldiver_m2,pearldiver_k0}', 'pearldiver', 25, null, 'shorewalker', '{"crit_dmg":0.088}', null, 'pearldiver_cap', null, null, null, null),
('pearldiver_cap', 'pearldiver', 1, 91, 'Where the Light Stops', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'keystone', 1010, -40, '{pearldiver_k0,pearldiver_grow}', 'pearldiver', 35, null, 'shorewalker', '{"crit_dmg":0.35}', null, null, '{"swell:start":1}', 8, null, null),
('pearldiver_x3', 'pearldiver', 1, 92, 'Something Smiled Back', 'It had very good teeth. You came up slowly, as one should.', 'multi', 0, 1, 'branch', 'Pearl Diver', 'notable', 1010, -308, '{pearldiver_grow}', 'pearldiver', 50, null, 'shorewalker', '{"crit":0.04,"crit_dmg":0.14}', null, null, null, null, null, null),
('pearldiver_x4', 'pearldiver', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 944, -392, '{pearldiver_x3}', 'pearldiver', 55, null, 'shorewalker', '{"crit":0.024}', null, null, null, null, null, null),
('pearldiver_x5', 'pearldiver', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Pearl Diver', 'minor', 1076, -392, '{pearldiver_x3}', 'pearldiver', 60, null, 'shorewalker', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('pearldiver_x6', 'pearldiver', 1, 95, 'The Bottom of It', 'There is a chair. Somebody had been waiting a while.', 'multi', 0, 1, 'branch', 'Pearl Diver', 'keystone', 1010, -482, '{pearldiver_x4,pearldiver_x5}', 'pearldiver', 65, null, 'shorewalker', '{"crit_dmg":0.262,"tide:low":0.08,"swell:cap":1}', null, null, null, null, null, null),
('b_moonherd_root', null, 1, 0, 'Moonherd', 'Somebody has to bring it home in the morning. It does not come by itself.', 'multi', 0, 1, 'branch', 'Moonherd', 'start', 0, 905, '{}', null, 10, null, 'moonherd', '{}', null, null, null, null, null, null),
('b_moonherd_t1', null, 1, 1, 'Moonherd', null, 'multi', 0, 1, 'branch', 'Moonherd', 'minor', 0, 745, '{b_moonherd_root}', null, 10, null, 'moonherd', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_moonherd_t2', null, 1, 2, 'Walks Like on a Deck', null, 'multi', 0, 1, 'branch', 'Moonherd', 'notable', 0, 625, '{b_moonherd_t1}', null, 10, null, 'moonherd', '{"atk_pct":0.04,"skill_pct":0.04}', 'm_walks_like_on_a_deck', null, null, null, null, null),
('b_moonherd_fork_a', null, 1, 3, 'Half Full Already', 'You began last week. It was a quiet week.', 'multi', 0, 1, 'branch', 'Moonherd', 'fork', -33, 475, '{b_moonherd_t2}', null, 12, null, 'moonherd', '{"moon:start":2}', null, null, null, null, 'b_moonherd_fork', null),
('b_moonherd_fork_b', null, 1, 4, 'A Long Night', 'Nobody has complained. They were asleep.', 'multi', 0, 1, 'branch', 'Moonherd', 'fork', 33, 475, '{b_moonherd_t2}', null, 12, null, 'moonherd', '{"moon:long":1}', null, null, null, null, 'b_moonherd_fork', null),
('b_moonherd_fork', null, 1, 5, 'Moonherd', null, 'multi', 0, 1, 'branch', 'Moonherd', 'minor', 0, 335, '{b_moonherd_t2,b_moonherd_fork_a,b_moonherd_fork_b}', null, 10, null, 'moonherd', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_moonherd_m_never_quite_dry', null, 1, 6, 'Never Quite Dry', null, 'multi', 0, 1, 'branch', 'Moonherd', 'notable', -350, 635, '{b_moonherd_t1}', null, 10, null, 'moonherd', '{"hp_pct":0.06,"heal_power":0.04}', 'm_never_quite_dry', null, null, null, null, null),
('b_moonherd_m_knows_when_to_duck', null, 1, 7, 'Knows When to Duck', null, 'multi', 0, 1, 'branch', 'Moonherd', 'curse', 355, 530, '{b_moonherd_t2}', null, 15, null, 'moonherd', '{"skill_pct":0.07,"dodge":0.015,"def_pct":-0.03}', 'm_knows_when_to_duck', null, null, null, null, null),
('b_moonherd_m_nets_full_of_other_things', null, 1, 8, 'Nets Full of Other Things', null, 'multi', 0, 1, 'branch', 'Moonherd', 'notable', -355, 390, '{b_moonherd_t2}', null, 25, null, 'moonherd', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_nets_full_of_other_things', null, null, null, null, null),
('b_moonherd_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Moonherd', 'graft', 350, 370, '{b_moonherd_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'moonherd', '{}', null, null, null, null, null, null),
('b_moonherd_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Moonherd', 'minor', 0, 1090, '{b_moonherd_root}', null, 40, null, 'moonherd', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_moonherd_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Moonherd', 'notable', -270, 1190, '{b_moonherd_d1}', null, 44, null, 'moonherd', '{"atk_pct":0.032,"skill_pct":0.032}', null, null, null, null, null, null),
('b_moonherd_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Moonherd', 'minor', -450, 1262, '{b_moonherd_d2}', null, 48, null, 'moonherd', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_moonherd_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Moonherd', 'notable', -640, 1300, '{b_moonherd_d3}', null, 55, null, 'moonherd', '{"atk_pct":0.04,"skill_pct":0.04}', null, null, null, null, null, null),
('b_moonherd_combo', null, 1, 14, 'Two Shadows', 'One of them is yours. You take turns.', 'multi', 0, 1, 'branch', 'Moonherd', 'combo', 270, 1190, '{b_moonherd_d1}', null, 40, null, 'moonherd', '{"combo:dmg":0.05,"moon:dmg":0.005}', null, null, null, null, null, null),
('b_moonherd_curse', null, 1, 15, 'It Bites', 'Only when it is thin. That is when you have to feed it.', 'multi', 0, 1, 'branch', 'Moonherd', 'curse', 620, 1290, '{b_moonherd_combo}', null, 50, null, 'moonherd', '{"moon:dmg":0.015,"wave:dmg":0.25,"def_pct":-0.12}', null, null, null, null, null, null),
('fogkeeper_fork_a', 'fogkeeper', 1, 16, 'Thick Fog', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'fork', -511, 320, '{b_moonherd_fork}', 'fogkeeper', 20, null, 'moonherd', '{"tide:calm":0.08}', null, null, null, null, 'fogkeeper_fork', null),
('fogkeeper_fork_b', 'fogkeeper', 1, 17, 'Thin Fog', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'fork', -445, 320, '{b_moonherd_fork}', 'fogkeeper', 20, null, 'moonherd', '{"moon:dmg":0.008}', null, null, null, null, 'fogkeeper_fork', null),
('fogkeeper_n0', 'fogkeeper', 1, 18, 'Fogkeeper', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -814, 247, '{b_moonherd_fork,fogkeeper_fork_a,fogkeeper_fork_b}', 'fogkeeper', 20, null, 'moonherd', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('fogkeeper_k0', 'fogkeeper', 1, 19, 'Fogkeeper', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'notable', -1010, 110, '{fogkeeper_n0}', 'fogkeeper', 20, null, 'moonherd', '{"weaken":0.12}', null, 'fogkeeper_cap', null, null, null, null),
('fogkeeper_n1', 'fogkeeper', 1, 20, 'Fogkeeper', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -1116, 66, '{fogkeeper_k0}', 'fogkeeper', 22, null, 'moonherd', '{"weaken":0.03}', null, 'fogkeeper_cap', null, null, null, null),
('fogkeeper_m1', 'fogkeeper', 1, 21, 'Walks Around Corners', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'notable', -1160, -40, '{fogkeeper_n1}', 'fogkeeper', 20, null, 'moonherd', '{"dodge":0.02,"hp_pct":0.025}', 'm_walks_around_corners', 'fogkeeper_cap', null, null, null, null),
('fogkeeper_x1', 'fogkeeper', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -1116, -146, '{fogkeeper_m1}', 'fogkeeper', 28, null, 'moonherd', '{"weaken":0.048}', null, 'fogkeeper_cap', null, null, null, null),
('fogkeeper_grow', 'fogkeeper', 1, 23, 'Ships That Asked the Way', 'You told them the truth. Slowly, and with pauses.', 'multi', 0, 1, 'branch', 'Fogkeeper', 'grow', -1010, -190, '{fogkeeper_x1}', 'fogkeeper', 30, null, 'moonherd', '{"weaken":0.07}', null, 'fogkeeper_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('fogkeeper_x2', 'fogkeeper', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -904, -146, '{fogkeeper_grow}', 'fogkeeper', 32, null, 'moonherd', '{"dodge":0.024}', null, 'fogkeeper_cap', null, null, null, null),
('fogkeeper_m2', 'fogkeeper', 1, 25, 'Speaks Quietly', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'notable', -860, -40, '{fogkeeper_x2}', 'fogkeeper', 25, null, 'moonherd', '{"weaken":0.04,"skill_pct":0.025}', 'm_speaks_quietly', 'fogkeeper_cap', null, null, null, null),
('fogkeeper_n2', 'fogkeeper', 1, 26, 'Fogkeeper', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -904, 66, '{fogkeeper_m2,fogkeeper_k0}', 'fogkeeper', 25, null, 'moonherd', '{"dodge":0.02}', null, 'fogkeeper_cap', null, null, null, null),
('fogkeeper_cap', 'fogkeeper', 1, 27, 'White on Every Side', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'keystone', -1010, -40, '{fogkeeper_k0,fogkeeper_grow}', 'fogkeeper', 35, null, 'moonherd', '{"dodge":0.08}', null, null, '{"tide:calm":0.02}', 8, null, null),
('fogkeeper_x3', 'fogkeeper', 1, 28, 'A Bell with No Buoy', 'You have looked for the buoy. The bell has looked for you.', 'multi', 0, 1, 'branch', 'Fogkeeper', 'notable', -1010, -308, '{fogkeeper_grow}', 'fogkeeper', 50, null, 'moonherd', '{"weaken":0.08,"dodge":0.04}', null, null, null, null, null, null),
('fogkeeper_x4', 'fogkeeper', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -1076, -392, '{fogkeeper_x3}', 'fogkeeper', 55, null, 'moonherd', '{"weaken":0.048}', null, null, null, null, null, null),
('fogkeeper_x5', 'fogkeeper', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Fogkeeper', 'minor', -944, -392, '{fogkeeper_x3}', 'fogkeeper', 60, null, 'moonherd', '{"dodge":0.024}', null, null, null, null, null, null),
('fogkeeper_x6', 'fogkeeper', 1, 31, 'The Morning It Did Not Lift', 'People got used to it. They are nicer to each other now.', 'multi', 0, 1, 'branch', 'Fogkeeper', 'keystone', -1010, -482, '{fogkeeper_x4,fogkeeper_x5}', 'fogkeeper', 65, null, 'moonherd', '{"dodge":0.06,"tide:calm":0.07,"moon:start":1}', null, null, null, null, null, null),
('lightkeeper_fork_a', 'lightkeeper', 1, 32, 'Clear Light', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'fork', -314, 58, '{b_moonherd_fork}', 'lightkeeper', 20, null, 'moonherd', '{"tide:high":0.12}', null, null, null, null, 'lightkeeper_fork', null),
('lightkeeper_fork_b', 'lightkeeper', 1, 33, 'Red Light', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'fork', -248, 58, '{b_moonherd_fork}', 'lightkeeper', 20, null, 'moonherd', '{"wave:dmg":0.5}', null, null, null, null, 'lightkeeper_fork', null),
('lightkeeper_n0', 'lightkeeper', 1, 34, 'Lightkeeper', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -476, -231, '{b_moonherd_fork,lightkeeper_fork_a,lightkeeper_fork_b}', 'lightkeeper', 20, null, 'moonherd', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lightkeeper_k0', 'lightkeeper', 1, 35, 'Lightkeeper', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'notable', -590, -490, '{lightkeeper_n0}', 'lightkeeper', 20, null, 'moonherd', '{"skill_pct":0.15}', null, 'lightkeeper_cap', null, null, null, null),
('lightkeeper_n1', 'lightkeeper', 1, 36, 'Lightkeeper', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -696, -534, '{lightkeeper_k0}', 'lightkeeper', 22, null, 'moonherd', '{"skill_pct":0.038}', null, 'lightkeeper_cap', null, null, null, null),
('lightkeeper_m1', 'lightkeeper', 1, 37, 'Never Sleeps Before Dawn', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'notable', -740, -640, '{lightkeeper_n1}', 'lightkeeper', 20, null, 'moonherd', '{"skill_pct":0.05,"mregen":0.005}', 'm_never_sleeps_before_dawn', 'lightkeeper_cap', null, null, null, null),
('lightkeeper_x1', 'lightkeeper', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -696, -746, '{lightkeeper_m1}', 'lightkeeper', 28, null, 'moonherd', '{"skill_pct":0.06}', null, 'lightkeeper_cap', null, null, null, null),
('lightkeeper_grow', 'lightkeeper', 1, 39, 'Nights on Duty', 'The logbook says: nothing. Every night, in a different hand.', 'multi', 0, 1, 'branch', 'Lightkeeper', 'grow', -590, -790, '{lightkeeper_x1}', 'lightkeeper', 30, null, 'moonherd', '{"skill_pct":0.08}', null, 'lightkeeper_cap', null, null, null, '{"deed":"night","goal":60,"steps":10}'),
('lightkeeper_x2', 'lightkeeper', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -484, -746, '{lightkeeper_grow}', 'lightkeeper', 32, null, 'moonherd', '{"crit":0.024}', null, 'lightkeeper_cap', null, null, null, null),
('lightkeeper_m2', 'lightkeeper', 1, 41, 'Polished Glass', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'notable', -440, -640, '{lightkeeper_x2}', 'lightkeeper', 25, null, 'moonherd', '{"crit":0.02,"crit_dmg":0.04}', 'm_polished_glass', 'lightkeeper_cap', null, null, null, null),
('lightkeeper_n2', 'lightkeeper', 1, 42, 'Lightkeeper', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -484, -534, '{lightkeeper_m2,lightkeeper_k0}', 'lightkeeper', 25, null, 'moonherd', '{"crit":0.02}', null, 'lightkeeper_cap', null, null, null, null),
('lightkeeper_cap', 'lightkeeper', 1, 43, 'Two Hundred and Thirteen', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'keystone', -590, -640, '{lightkeeper_k0,lightkeeper_grow}', 'lightkeeper', 35, null, 'moonherd', '{"crit":0.08}', null, null, '{"tide:high":0.05}', 8, null, null),
('lightkeeper_x3', 'lightkeeper', 1, 44, 'A Moth the Size of a Cat', 'You have given it a name and a chair.', 'multi', 0, 1, 'branch', 'Lightkeeper', 'notable', -590, -908, '{lightkeeper_grow}', 'lightkeeper', 50, null, 'moonherd', '{"skill_pct":0.08,"crit":0.04}', null, null, null, null, null, null),
('lightkeeper_x4', 'lightkeeper', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -656, -992, '{lightkeeper_x3}', 'lightkeeper', 55, null, 'moonherd', '{"skill_pct":0.06}', null, null, null, null, null, null),
('lightkeeper_x5', 'lightkeeper', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lightkeeper', 'minor', -524, -992, '{lightkeeper_x3}', 'lightkeeper', 60, null, 'moonherd', '{"crit":0.024}', null, null, null, null, null, null),
('lightkeeper_x6', 'lightkeeper', 1, 47, 'The Last Lamp on the Coast', 'The ships are gone. You leave it on for the moon.', 'multi', 0, 1, 'branch', 'Lightkeeper', 'keystone', -590, -1082, '{lightkeeper_x4,lightkeeper_x5}', 'lightkeeper', 65, null, 'moonherd', '{"crit":0.06,"tide:high":0.1,"moon:long":1}', null, null, null, null, null, null),
('jellyherd_fork_a', 'jellyherd', 1, 48, 'Warm Current', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'fork', -33, -64, '{b_moonherd_fork}', 'jellyherd', 20, null, 'moonherd', '{"ebb:heal":0.015}', null, null, null, null, 'jellyherd_fork', null),
('jellyherd_fork_b', 'jellyherd', 1, 49, 'Icy Current', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'fork', 33, -64, '{b_moonherd_fork}', 'jellyherd', 20, null, 'moonherd', '{"wave:dmg":0.5}', null, null, null, null, 'jellyherd_fork', null),
('jellyherd_n0', 'jellyherd', 1, 50, 'Jellyherd', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', 0, -420, '{b_moonherd_fork,jellyherd_fork_a,jellyherd_fork_b}', 'jellyherd', 20, null, 'moonherd', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('jellyherd_k0', 'jellyherd', 1, 51, 'Jellyherd', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'notable', 0, -700, '{jellyherd_n0}', 'jellyherd', 20, null, 'moonherd', '{"lifesteal":0.05}', null, 'jellyherd_cap', null, null, null, null),
('jellyherd_n1', 'jellyherd', 1, 52, 'Jellyherd', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', -106, -744, '{jellyherd_k0}', 'jellyherd', 22, null, 'moonherd', '{"lifesteal":0.013}', null, 'jellyherd_cap', null, null, null, null),
('jellyherd_m1', 'jellyherd', 1, 53, 'No Bones About It', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'notable', -150, -850, '{jellyherd_n1}', 'jellyherd', 20, null, 'moonherd', '{"hp_pct":0.05,"res_all":0.02}', 'm_no_bones_about_it', 'jellyherd_cap', null, null, null, null),
('jellyherd_x1', 'jellyherd', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', -106, -956, '{jellyherd_m1}', 'jellyherd', 28, null, 'moonherd', '{"lifesteal":0.02}', null, 'jellyherd_cap', null, null, null, null),
('jellyherd_grow', 'jellyherd', 1, 55, 'The Herd', 'You count them every evening. It is always the wrong number.', 'multi', 0, 1, 'branch', 'Jellyherd', 'grow', 0, -1000, '{jellyherd_x1}', 'jellyherd', 30, null, 'moonherd', '{"hp_pct":0.09}', null, 'jellyherd_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('jellyherd_x2', 'jellyherd', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', 106, -956, '{jellyherd_grow}', 'jellyherd', 32, null, 'moonherd', '{"hp_pct":0.06}', null, 'jellyherd_cap', null, null, null, null),
('jellyherd_m2', 'jellyherd', 1, 57, 'Drinks Through the Skin', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'notable', 150, -850, '{jellyherd_x2}', 'jellyherd', 25, null, 'moonherd', '{"lifesteal":0.02,"hp_pct":0.025}', 'm_drinks_through_the_skin', 'jellyherd_cap', null, null, null, null),
('jellyherd_n2', 'jellyherd', 1, 58, 'Jellyherd', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', 106, -744, '{jellyherd_m2,jellyherd_k0}', 'jellyherd', 25, null, 'moonherd', '{"hp_pct":0.05}', null, 'jellyherd_cap', null, null, null, null),
('jellyherd_cap', 'jellyherd', 1, 59, 'See-Through', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'keystone', 0, -850, '{jellyherd_k0,jellyherd_grow}', 'jellyherd', 35, null, 'moonherd', '{"hp_pct":0.2}', null, null, '{"ebb:heal":0.004}', 8, null, null),
('jellyherd_x3', 'jellyherd', 1, 60, 'Older Than Fish', 'They mention it whenever they can.', 'multi', 0, 1, 'branch', 'Jellyherd', 'notable', 0, -1118, '{jellyherd_grow}', 'jellyherd', 50, null, 'moonherd', '{"lifesteal":0.04,"hp_pct":0.08}', null, null, null, null, null, null),
('jellyherd_x4', 'jellyherd', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', -66, -1202, '{jellyherd_x3}', 'jellyherd', 55, null, 'moonherd', '{"lifesteal":0.02}', null, null, null, null, null, null),
('jellyherd_x5', 'jellyherd', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Jellyherd', 'minor', 66, -1202, '{jellyherd_x3}', 'jellyherd', 60, null, 'moonherd', '{"hp_pct":0.06}', null, null, null, null, null, null),
('jellyherd_x6', 'jellyherd', 1, 63, 'One of Them Glows Back', 'You have been practising. It was three short, one long.', 'multi', 0, 1, 'branch', 'Jellyherd', 'keystone', 0, -1292, '{jellyherd_x4,jellyherd_x5}', 'jellyherd', 65, null, 'moonherd', '{"hp_pct":0.15,"ebb:heal":0.01,"swell:start":1}', null, null, null, null, null, null),
('deepspeaker_fork_a', 'deepspeaker', 1, 64, 'A Reply', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'fork', 248, 58, '{b_moonherd_fork}', 'deepspeaker', 20, null, 'moonherd', '{"moon:dmg":0.008}', null, null, null, null, 'deepspeaker_fork', null),
('deepspeaker_fork_b', 'deepspeaker', 1, 65, 'No Reply', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'fork', 314, 58, '{b_moonherd_fork}', 'deepspeaker', 20, null, 'moonherd', '{"swell:cap":1}', null, null, null, null, 'deepspeaker_fork', null),
('deepspeaker_n0', 'deepspeaker', 1, 66, 'Deepspeaker', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 476, -231, '{b_moonherd_fork,deepspeaker_fork_a,deepspeaker_fork_b}', 'deepspeaker', 20, null, 'moonherd', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('deepspeaker_k0', 'deepspeaker', 1, 67, 'Deepspeaker', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'notable', 590, -490, '{deepspeaker_n0}', 'deepspeaker', 20, null, 'moonherd', '{"spen":0.08}', null, 'deepspeaker_cap', null, null, null, null),
('deepspeaker_n1', 'deepspeaker', 1, 68, 'Deepspeaker', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 484, -534, '{deepspeaker_k0}', 'deepspeaker', 22, null, 'moonherd', '{"spen":0.02}', null, 'deepspeaker_cap', null, null, null, null),
('deepspeaker_m1', 'deepspeaker', 1, 69, 'Reads Between the Bubbles', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'notable', 440, -640, '{deepspeaker_n1}', 'deepspeaker', 20, null, 'moonherd', '{"spen":0.025,"skill_pct":0.025}', 'm_reads_between_the_bubbles', 'deepspeaker_cap', null, null, null, null),
('deepspeaker_x1', 'deepspeaker', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 484, -746, '{deepspeaker_m1}', 'deepspeaker', 28, null, 'moonherd', '{"spen":0.03}', null, 'deepspeaker_cap', null, null, null, null),
('deepspeaker_grow', 'deepspeaker', 1, 71, 'Letters Sent', 'It answers all of them. In one letter, once a year, in the dark.', 'multi', 0, 1, 'branch', 'Deepspeaker', 'grow', 590, -790, '{deepspeaker_x1}', 'deepspeaker', 30, null, 'moonherd', '{"skill_pct":0.08}', null, 'deepspeaker_cap', null, null, null, '{"deed":"combos","goal":300,"steps":10}'),
('deepspeaker_x2', 'deepspeaker', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 696, -746, '{deepspeaker_grow}', 'deepspeaker', 32, null, 'moonherd', '{"skill_pct":0.06}', null, 'deepspeaker_cap', null, null, null, null),
('deepspeaker_m2', 'deepspeaker', 1, 73, 'Pressure in the Ears', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'notable', 740, -640, '{deepspeaker_x2}', 'deepspeaker', 25, null, 'moonherd', '{"skill_pct":0.05,"res_all":0.015}', 'm_pressure_in_the_ears', 'deepspeaker_cap', null, null, null, null),
('deepspeaker_n2', 'deepspeaker', 1, 74, 'Deepspeaker', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 696, -534, '{deepspeaker_m2,deepspeaker_k0}', 'deepspeaker', 25, null, 'moonherd', '{"skill_pct":0.05}', null, 'deepspeaker_cap', null, null, null, null),
('deepspeaker_cap', 'deepspeaker', 1, 75, 'Best Regards from Below', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'keystone', 590, -640, '{deepspeaker_k0,deepspeaker_grow}', 'deepspeaker', 35, null, 'moonherd', '{"skill_pct":0.2}', null, null, '{"moon:dmg":0.003}', 8, null, null),
('deepspeaker_x3', 'deepspeaker', 1, 76, 'You Have Seen Its Handwriting', 'It is lovely. It goes on for miles.', 'multi', 0, 1, 'branch', 'Deepspeaker', 'notable', 590, -908, '{deepspeaker_grow}', 'deepspeaker', 50, null, 'moonherd', '{"spen":0.05,"skill_pct":0.08}', null, null, null, null, null, null),
('deepspeaker_x4', 'deepspeaker', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 524, -992, '{deepspeaker_x3}', 'deepspeaker', 55, null, 'moonherd', '{"spen":0.03}', null, null, null, null, null, null),
('deepspeaker_x5', 'deepspeaker', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Deepspeaker', 'minor', 656, -992, '{deepspeaker_x3}', 'deepspeaker', 60, null, 'moonherd', '{"skill_pct":0.06}', null, null, null, null, null, null),
('deepspeaker_x6', 'deepspeaker', 1, 79, 'Come and Visit', 'You have packed. You unpack every morning.', 'multi', 0, 1, 'branch', 'Deepspeaker', 'keystone', 590, -1082, '{deepspeaker_x4,deepspeaker_x5}', 'deepspeaker', 65, null, 'moonherd', '{"skill_pct":0.15,"moon:long":1,"moon:dmg":0.005}', null, null, null, null, null, null),
('saltmender_fork_a', 'saltmender', 1, 80, 'Coarse Salt', null, 'multi', 0, 1, 'branch', 'Saltmender', 'fork', 445, 320, '{b_moonherd_fork}', 'saltmender', 20, null, 'moonherd', '{"ebb:heal":0.015}', null, null, null, null, 'saltmender_fork', null),
('saltmender_fork_b', 'saltmender', 1, 81, 'Fine Salt', null, 'multi', 0, 1, 'branch', 'Saltmender', 'fork', 511, 320, '{b_moonherd_fork}', 'saltmender', 20, null, 'moonherd', '{"tide:high":0.1}', null, null, null, null, 'saltmender_fork', null),
('saltmender_n0', 'saltmender', 1, 82, 'Saltmender', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 814, 247, '{b_moonherd_fork,saltmender_fork_a,saltmender_fork_b}', 'saltmender', 20, null, 'moonherd', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('saltmender_k0', 'saltmender', 1, 83, 'Saltmender', null, 'multi', 0, 1, 'branch', 'Saltmender', 'notable', 1010, 110, '{saltmender_n0}', 'saltmender', 20, null, 'moonherd', '{"heal_power":0.2}', null, 'saltmender_cap', null, null, null, null),
('saltmender_n1', 'saltmender', 1, 84, 'Saltmender', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 904, 66, '{saltmender_k0}', 'saltmender', 22, null, 'moonherd', '{"heal_power":0.05}', null, 'saltmender_cap', null, null, null, null),
('saltmender_m1', 'saltmender', 1, 85, 'White Hands', null, 'multi', 0, 1, 'branch', 'Saltmender', 'notable', 860, -40, '{saltmender_n1}', 'saltmender', 20, null, 'moonherd', '{"heal_power":0.05,"hp_pct":0.025}', 'm_white_hands', 'saltmender_cap', null, null, null, null),
('saltmender_x1', 'saltmender', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 904, -146, '{saltmender_m1}', 'saltmender', 28, null, 'moonherd', '{"heal_power":0.08}', null, 'saltmender_cap', null, null, null, null),
('saltmender_grow', 'saltmender', 1, 87, 'Sacks Emptied', 'The sea sends you a bill for it. It is always the same sum: a little.', 'multi', 0, 1, 'branch', 'Saltmender', 'grow', 1010, -190, '{saltmender_x1}', 'saltmender', 30, null, 'moonherd', '{"heal_power":0.08}', null, 'saltmender_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('saltmender_x2', 'saltmender', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 1116, -146, '{saltmender_grow}', 'saltmender', 32, null, 'moonherd', '{"hp_pct":0.06}', null, 'saltmender_cap', null, null, null, null),
('saltmender_m2', 'saltmender', 1, 89, 'Nothing Goes Bad', null, 'multi', 0, 1, 'branch', 'Saltmender', 'notable', 1160, -40, '{saltmender_x2}', 'saltmender', 25, null, 'moonherd', '{"hp_pct":0.05,"res_all":0.015}', 'm_nothing_goes_bad', 'saltmender_cap', null, null, null, null),
('saltmender_n2', 'saltmender', 1, 90, 'Saltmender', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 1116, 66, '{saltmender_m2,saltmender_k0}', 'saltmender', 25, null, 'moonherd', '{"hp_pct":0.05}', null, 'saltmender_cap', null, null, null, null),
('saltmender_cap', 'saltmender', 1, 91, 'The Dead Sea Was Only Tired', null, 'multi', 0, 1, 'branch', 'Saltmender', 'keystone', 1010, -40, '{saltmender_k0,saltmender_grow}', 'saltmender', 35, null, 'moonherd', '{"hp_pct":0.2}', null, null, '{"ebb:heal":0.004}', 8, null, null),
('saltmender_x3', 'saltmender', 1, 92, 'Tears Are the Same Stuff', 'You have weighed them. You have weighed a lot of them.', 'multi', 0, 1, 'branch', 'Saltmender', 'notable', 1010, -308, '{saltmender_grow}', 'saltmender', 50, null, 'moonherd', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('saltmender_x4', 'saltmender', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 944, -392, '{saltmender_x3}', 'saltmender', 55, null, 'moonherd', '{"heal_power":0.08}', null, null, null, null, null, null),
('saltmender_x5', 'saltmender', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Saltmender', 'minor', 1076, -392, '{saltmender_x3}', 'saltmender', 60, null, 'moonherd', '{"hp_pct":0.06}', null, null, null, null, null, null),
('saltmender_x6', 'saltmender', 1, 95, 'Back to the Water', 'We all came from there. You left the door open.', 'multi', 0, 1, 'branch', 'Saltmender', 'keystone', 1010, -482, '{saltmender_x4,saltmender_x5}', 'saltmender', 65, null, 'moonherd', '{"hp_pct":0.15,"ebb:heal":0.01,"tide:long":1}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('wet_but_alive', 'tidecaller', 1, 'Wet, but Alive', 'a blow wounds you', 'You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'A Tidecaller shakes off the water, and the shaking hurts.', '{hit}', false, 12, 4, 'frost', '{"hit":0.6,"shield":0.06}'),
('under_the_wave', 'tidecaller', 2, 'Under the Wave', 'an announced blow comes', 'The blow is halved, the foe is left Off balance and you recover 5% of your health.', 'Nobody dives in the middle of a field. That is why it works.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"heal":0.05,"opens":"offbalance"}'),
('washed_ashore', 'tidecaller', 3, 'Washed Ashore', 'a blow would kill you', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'The sea has a look at this one and puts it back.', '{death}', false, 24, 999, 'frost', '{"save":0.12,"mana":0.1}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'tidecaller_'), 'tidecaller', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('tidecaller_role_shorewalker', 'tidecaller', 'class', 'Wet Sand Every Morning', 'Shorewalker only. More attack.', 'atk_pct', 0.02, 8, 450, 10, 4, 'shorewalker', null, 19),
('tidecaller_role_moonherd', 'tidecaller', 'class', 'Counting It Every Night', 'Moonherd only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'moonherd', null, 20),
('study_m_walks_like_on_a_deck', 'tidecaller', 'class', 'Study: Walks Like on a Deck', 'The bonuses of the Walks Like on a Deck mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_walks_like_on_a_deck', 20),
('study_m_never_quite_dry', 'tidecaller', 'class', 'Study: Never Quite Dry', 'The bonuses of the Never Quite Dry mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_never_quite_dry', 21),
('study_m_knows_when_to_duck', 'tidecaller', 'class', 'Study: Knows When to Duck', 'The bonuses of the Knows When to Duck mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_knows_when_to_duck', 22),
('study_m_nets_full_of_other_things', 'tidecaller', 'class', 'Study: Nets Full of Other Things', 'The bonuses of the Nets Full of Other Things mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_nets_full_of_other_things', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('tidecaller', 'class', 'Shorewalker'),
('tidecaller', 'class2', 'Moonherd')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('tidecaller_a', 5, 'mend', null, null, 0.1, null, 'Brings You a Shell'),
('tidecaller_b', 5, 'blow', 2, 1, null, null, 'Rides the Wave')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_tidecaller_a_0', 'class', 'tidecaller', 0, 'Lives in a Helmet', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_tidecaller_a_1', 'class', 'tidecaller', 1, 'Picks Up Everything', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_tidecaller_a_2', 'class', 'tidecaller', 2, 'Holds the Other End', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_tidecaller_a_3', 'class', 'tidecaller', 3, 'Digs for Water', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_tidecaller_a_4', 'class', 'tidecaller', 4, 'Three Pinches and a Bite', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_tidecaller_a_5', 'class', 'tidecaller', 5, 'Brings You a Shell', 'Skill, every 5 turns: brings you a shell to listen to and heals you for 10%.', 1, 'skill', '{"sk_tidecaller_a":1}'),
('cls_tidecaller_a_6', 'class', 'tidecaller', 6, 'Moved into a Bigger House', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_tidecaller_b_0', 'class2', 'tidecaller', 0, 'Looks at the Moon', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_tidecaller_b_1', 'class2', 'tidecaller', 1, 'Glows in the Dark', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_tidecaller_b_2', 'class2', 'tidecaller', 2, 'Left, Then Right', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_tidecaller_b_3', 'class2', 'tidecaller', 3, 'Taps on the Glass', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_tidecaller_b_4', 'class2', 'tidecaller', 4, 'Will Not Let Go', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_tidecaller_b_5', 'class2', 'tidecaller', 5, 'Rides the Wave', 'Skill, every 5 turns: comes in on a wave for 200% damage.', 1, 'skill', '{"sk_tidecaller_b":1}'),
('cls_tidecaller_b_6', 'class2', 'tidecaller', 6, 'The Tide Knows Its Name', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('teacup_crab', 'Crab in a Teacup', '🦀', 'fighter', 'physical', 'pinches', 0.5, 0.55, 0.55, 0, false, 13, 2900, 570, 'It could not find a shell. It says that it was not looking for one.', 14, 'tidecaller')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_tidecaller'), s.city, 'The upturned boat', s.kind, 'tidecaller', s.area, s.x + 16, s.y + 5, null, s.sort + 9, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'tidecaller', 'The upturned boat', f.kind, 'tidecaller', f.area, 22, 90, 'An old boat with its keel to the sky, and a chimney in it. Nan Saltmarrow lives inside and still says "below deck" about the pantry.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 46, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('trident', 'Trident', 'trident', 2, true, false, 0.02, 0, 0, 0, 0, 1, 3, 'Two-handed: three points on a long shaft, for blows and for calling the water. It hits with your Agility and half of your Intellect. +2% critical chance. Reach 3.', 27, 'agi', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('tridents', 'Tridents', 'weapon', 'Tridents. The Weaponsmith forges them as forks and does not ask.', 37)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_trident_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'trident', t.armor_type, 'tridents', t.prof_level,
       0, t.dex, t.spirit, 0, 0, 0, 0, 0, round(t.req_dex * 0.9)::int, 0, 0, t.spell_power
  from (values (1, 'Fisher''s Trident'), (2, 'Harbour Trident'), (3, 'Barnacled Trident'), (4, 'Eel-Tooth Trident'), (5, 'Coral Trident'), (6, 'Stormglass Trident'), (7, 'Drowned Trident'), (8, 'Moonsilver Trident'), (9, 'Admiral''s Trident'), (10, 'Abyssal Trident')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_souwester_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'The rain runs off it at the back. That was the whole idea.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, t.dex, t.spirit, 0, 0, 0, 0, 0, round(t.req_dex * 0.5)::int, 0, 0, t.spell_power
  from (values (1, 'Patched Sou''wester'), (2, 'Oiled Sou''wester'), (3, 'Yellow Sou''wester'), (4, 'Salt-Stiff Sou''wester'), (5, 'Pilot''s Sou''wester'), (6, 'Whaler''s Sou''wester'), (7, 'Sealskin Sou''wester'), (8, 'Stormproof Sou''wester'), (9, 'Captain''s Sou''wester'), (10, 'Never-Wet Sou''wester')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, agi, value, flavor, wtype, prof) values
('pitchfork_of_the_sea', 'Pitchfork of the Sea', 'weapon', 'trash', 1, 4, 1, 2, 'It came in with the tide and stood up in the sand by itself. You looked around. There was nobody else.', 'trident', 'tridents') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, agi, intellect, value, flavor, wtype, prof, prof_level, req_agi) values
('something_for_the_hay', 'Something for the Hay', 'weapon', 'common', 7, 19, 3, 0, 51, 'The farmer has asked for it back. He did not say how it got into the sea.', 'trident', 'tridents', 5, 4),
('fork_for_a_very_large_dish', 'Fork for a Very Large Dish', 'weapon', 'uncommon', 12, 33, 5, 0, 149, 'Somebody has already set the table. It is under water.', 'trident', 'tridents', 10, 7),
('not_for_import', 'Not for Import', 'weapon', 'common', 16, 40, 4, 1, 224, 'It is written on it in four languages. The fifth one says please.', 'trident', 'tridents', 20, 9),
('dry_end_up', 'Dry End Up', 'weapon', 'uncommon', 20, 53, 6, 1, 384, 'That is the whole manual.', 'trident', 'tridents', 30, 11),
('kelp_rake', 'Kelp Rake', 'weapon', 'common', 26, 64, 5, 1, 559, 'The kelp raked back.', 'trident', 'tridents', 40, 14),
('signed_in_ink', 'Signed in Ink', 'weapon', 'rare', 30, 84, 10, 1, 1323, 'You cannot read the name. It has eight handles.', 'trident', 'tridents', 50, 17),
('long_conversation_with_an_eel', 'Long Conversation with an Eel', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'It is still warm where the eel made its point.', 'trident', 'tridents', 50, 20),
('the_spare_harpoon', 'The Spare Harpoon', 'weapon', 'uncommon', 41, 109, 10, 2, 1517, 'The first one is in a whale. The whale is doing well.', 'trident', 'tridents', 50, 23),
('crabs_opinion', 'Crab''s Opinion', 'weapon', 'rare', 46, 132, 13, 2, 3022, 'It was a strong opinion. It took two men to lift it out.', 'trident', 'tridents', 60, 25),
('caught_the_storm', 'Caught the Storm', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It was not the plan. You hold it away from your hair.', 'trident', 'tridents', 70, 30),
('the_sea_was_here', 'The Sea Was Here', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'It says so on the shaft. All around is desert.', 'trident', 'tridents', 70, 33),
('last_fish_in_the_world', 'Last Fish in the World', 'weapon', 'rare', 67, 194, 17, 3, 6301, 'There is one more. It has asked you not to say where.', 'trident', 'tridents', 80, 37)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, agi = excluded.agi, intellect = excluded.intellect, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_agi = excluded.req_agi;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_saltgrave', 'something_for_the_hay', 0.02),
('wreckers_strand', 'fork_for_a_very_large_dish', 0.02),
('smugglers_cove_place', 'not_for_import', 0.02),
('salt_pans_place', 'dry_end_up', 0.02),
('kp_greymere', 'kelp_rake', 0.02),
('kp_saltabyss', 'signed_in_ink', 0.02),
('kp_greytrench', 'long_conversation_with_an_eel', 0.02),
('cp_legion_wreck_coast', 'the_spare_harpoon', 0.02),
('cp_cairn_wreck_coast', 'crabs_opinion', 0.02),
('cp_glass_thunder_mesas', 'caught_the_storm', 0.02),
('cp_saltpit', 'the_sea_was_here', 0.02),
('cp_bramblecrown', 'last_fish_in_the_world', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_trident'), 'shop_featherhat', 'shop_souwester'), s.price, s.sort + 9
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2), r.gold, r.tier, 620 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_trident') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 90, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_souwester') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_trident'), 'shop_featherhat', 'shop_souwester') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_trident'), 'shop_featherhat', 'shop_souwester'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''deathless'' then array[6,3,2,9,3,3,4]', 'when ''deathless'' then array[6,3,2,9,3,3,4] when ''tidecaller'' then array[3,8,5,5,3,4,2]');
select pg_temp.patch('public.class_name(text)', 'when ''deathless'' then ''Deathless''', 'when ''deathless'' then ''Deathless'' when ''tidecaller'' then ''Tidecaller''');
select pg_temp.patch('public.class_weapon(text)', 'when ''deathless'' then ''borrowed_spade''', 'when ''deathless'' then ''borrowed_spade'' when ''tidecaller'' then ''pitchfork_of_the_sea''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''deathless'' then 12 else 0 end', 'when ''deathless'' then 12 when ''tidecaller'' then 15 else 0 end');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''deathless'' then 12 else 0 end', 'when ''deathless'' then 12 when ''tidecaller'' then 15 else 0 end');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''deathless'' then 12 + c.level * 4', 'when ''deathless'' then 12 + c.level * 4 when ''tidecaller'' then 11 + c.level * 4');
-- A trident hits with Agility and half of Intellect.
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''agi'' then e_agi when ''dex''', 'when ''agi'' then e_agi + case when wt = ''trident'' then e_int * 0.5 else 0 end /* v0358 */ when ''dex''');
insert into public.class_balance (class, dmg, hp) values ('tidecaller', 1.4, 0.9) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('tide_len', 4, 'turns until the tide turns'),
  ('tide_ring', 2, 'the same in the ring'),
  ('tide_call', 4, 'turns until a Tidecaller can call the tide again'),
  ('tide_low', 0.2, 'low tide: damage added to attacks and physical skills'),
  ('tide_high', 0.2, 'high tide: damage added to spells'),
  ('tide_heal', 0.3, 'high tide: healing and shields added'),
  ('tide_calm', 0.1, 'high tide: how much softer the foe hits'),
  ('swell_cap', 5, 'Swell a Tidecaller can gather'),
  ('swell_wave', 0.25, 'the water comes in: part of the attack that every Swell hits with'),
  ('swell_heal', 0.035, 'the water goes out: health that every Swell takes back'),
  ('beach_anchor', 1.2, 'An Anchor: part of the attack'),
  ('beach_rum', 0.15, 'A Barrel of Rum: health'),
  ('beach_net', 0.3, 'An Old Net: how much softer the foe hits for 2 turns'),
  ('beach_chest', 0.25, 'A Locked Chest: mana'),
  ('beach_boot', 0.5, 'One Boot: part of the attack'),
  ('beach_powder', 0.4, 'Wet Gunpowder: part of the attack every turn for 3 turns'),
  ('pocket_dmg', 0.03, 'Shorewalker: damage that everything they have taken in this fight adds'),
  ('pocket_max', 5, 'things that count'),
  ('moon_full', 6, 'Moonherd: a full Moon'),
  ('moon_ring', 3, 'the same in the ring'),
  ('moon_dmg', 0.02, 'damage that every Moon adds'),
  ('spring_len', 3, 'turns of Spring Tide'),
  ('spring_wave', 0.4, 'part of the attack that breaks over the foe every turn of it'),
  ('tide_fish', 0.0009, 'chance that a catch in the sea (tier 2 and up) is the golden fish')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The tide, the beach and the Moon: arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''revenant'' then ''breath''', 'when ''shorewalker'' then ''beach'' when ''moonherd'' then ''moon''   /* v0358 */
    when ''revenant'' then ''breath''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''deathless'' then ''ghost''', 'when cls = ''deathless'' then ''ghost'' when cls = ''tidecaller'' then ''tide''');
select pg_temp.patch('public.cm_new(text, text)', '''wk'', case when cls = ''deathless''', '''wa'', case when cls = ''tidecaller'' then ''l'' end /* v0358 */, ''wk'', case when cls = ''deathless''');
select pg_temp.patch('public.cm_top(jsonb)', 'case cm ->> ''k'' when ''breath'' then 100', 'case cm ->> ''k'' when ''tide'' then public.swell_top(cm) when ''beach'' then public.swell_top(cm) when ''moon'' then public.swell_top(cm) /* v0358 */ when ''breath'' then 100');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''breath'' then jsonb_build_object', '    when ''tide'' then jsonb_build_object(''name'', ''Swell'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''beach'' then jsonb_build_object(''name'', ''Swell'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''moon'' then jsonb_build_object(''name'', ''Swell'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''breath'' then jsonb_build_object');
create or replace function public.swell_top(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct('swell_cap')::int + public.cm_x(cm, 'swell:cap')::int;
end $$;
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''ghost'', ''breath'', ''scar'', ''tear'', ''coin'']', '''ghost'', ''breath'', ''scar'', ''tear'', ''coin'', ''tide'', ''swell'', ''wave'', ''ebb'', ''beach'', ''pocket'', ''moon'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''tear:dmg'', ''coin:dmg'')', '''tear:dmg'', ''coin:dmg'', ''wave:dmg'', ''beach:dmg'', ''pocket:dmg'', ''moon:dmg'')');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ? ''wk'' then   /* v0357: in the ring no more', '  if cm ? ''wa'' then   /* v0358 */
    if x ? ''swell:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), (x ->> ''swell:start'')::int)); end if;
    if cm ->> ''k'' = ''moon'' and x ? ''moon:start'' then cm := cm || jsonb_build_object(''mo'', case when cm ? ''rg'' then 1 else least(public.moon_full(cm), (x ->> ''moon:start'')::int) end); end if;
  end if;
  if cm ? ''wk'' then   /* v0357: in the ring no more');
select pg_temp.patch('public.tune_map(uuid)', '''coin:cap'', ''ghost:heal'']', '''coin:cap'', ''ghost:heal'', ''tide:low'', ''tide:high'', ''tide:calm'', ''tide:long'', ''tide:call'', ''swell:cap'', ''wave:dmg'', ''ebb:heal'', ''beach:dmg'', ''beach:heal'', ''beach:more'', ''pocket:dmg'', ''pocket:max'', ''moon:dmg'', ''moon:long'']');
select pg_temp.patch('public.act_free(text)', '''skill:tear_loose'', ''skill:the_crossing'',', '''skill:tear_loose'', ''skill:the_crossing'', ''skill:sea_steps_back'', ''skill:spring_tide'',');
select pg_temp.patch('public.act_free(text)', 'act like ''omen:%''', 'act like ''omen:%'' or act like ''take:%''');

/* Is it low tide (attacks, physical skills), is it high tide (spells, healing)? During Spring Tide it is both. */
create or replace function public.tide_low(cm jsonb) returns boolean language plpgsql immutable as $$
begin
  return cm ? 'st' or cm ->> 'wa' = 'l';
end $$;
create or replace function public.tide_high(cm jsonb) returns boolean language plpgsql immutable as $$
begin
  return cm ? 'st' or cm ->> 'wa' = 'h';
end $$;
create or replace function public.tide_len(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct(case when cm ? 'rg' then 'tide_ring' else 'tide_len' end)::int + public.cm_x(cm, 'tide:long')::int;
end $$;
create or replace function public.moon_full(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct(case when cm ? 'rg' then 'moon_ring' else 'moon_full' end)::int;
end $$;
/* Does this fit the tide? What does gathers Swell. sk is null for an attack. */
create or replace function public.tide_fits(cm jsonb, sk public.skills) returns boolean language plpgsql immutable set search_path = public as $$
begin
  if sk.id is null then return public.tide_low(cm); end if;
  if sk.mult > 0 then return case when sk.kind = 'magic' then public.tide_high(cm) else public.tide_low(cm) end; end if;
  return public.tide_high(cm) and (sk.heal_pct > 0 or sk.shield_pct > 0 or sk.buff_k is not null);
end $$;
/* How much harder a skill hits because of the water. */
create or replace function public.tide_gain(cm jsonb, sk public.skills) returns numeric language plpgsql stable set search_path = public as $$
declare m numeric := 1;
begin
  if cm is null or not cm ? 'wa' or sk.mult <= 0 then return 1; end if;
  if public.tide_fits(cm, sk) then m := 1 + case when sk.kind = 'magic' then public.ct('tide_high') + public.cm_x(cm, 'tide:high') else public.ct('tide_low') + public.cm_x(cm, 'tide:low') end; end if;
  if sk.fx ? 'low' and public.tide_low(cm) then m := m * (1 + (sk.fx ->> 'low')::numeric / (sk.mult * greatest(1, sk.hits))); end if;
  if sk.fx ? 'high' and public.tide_high(cm) then m := m * (1 + (sk.fx ->> 'high')::numeric / (sk.mult * greatest(1, sk.hits))); end if;
  return m;
end $$;
create or replace function public.tide_heal(cm jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  return case when public.tide_high(cm) then public.ct('tide_heal') + public.cm_x(cm, 'tide:high') else 0 end;
end $$;
create or replace function public.tide_calm(cm jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  return case when public.tide_high(cm) then greatest(0.5, 1 - public.ct('tide_calm') - public.cm_x(cm, 'tide:calm')) else 1 end;
end $$;
/* Why the tide cannot be called now. */
create or replace function public.tide_refuse(cm jsonb, turn int) returns text language plpgsql stable set search_path = public as $$
begin
  if cm is null or not cm ? 'wa' then return 'none'; end if;
  if cm ? 'st' then return 'spring'; end if;
  if cm ? 'wc' and public.cm_i(cm, 'wc') + greatest(1, public.ct('tide_call') - public.cm_x(cm, 'tide:call')) > turn then return 'early'; end if;
  return null;
end $$;
/* The water is on the other side now: Swell is spent, the Moon has moved, and what lay on the beach is gone. */
create or replace function public.tide_put(cm jsonb, p_to text) returns jsonb language plpgsql stable set search_path = public as $$
begin
  cm := (cm - array['bc', 'bt', 'st']) || jsonb_build_object('wa', p_to, 'wl', public.tide_len(cm), 'n', 0);
  if cm ->> 'k' = 'moon' then cm := public.moon_add(cm, 1); end if;
  return cm;
end $$;
create or replace function public.moon_add(cm jsonb, p_n int) returns jsonb language plpgsql stable set search_path = public as $$
begin
  return cm || jsonb_build_object('mo', greatest(0, least(public.moon_full(cm), public.cm_i(cm, 'mo') + p_n)));
end $$;
/* The sea leaves p_n more things on the beach, and p_take more of them may be taken. */
create or replace function public.beach_add(cm jsonb, p_n int, p_take int) returns jsonb language plpgsql volatile set search_path = public as $$
declare have text[] := public.jarr(cm -> 'bc'); more text[];
begin
  if cm ->> 'k' is distinct from 'beach' then return cm; end if;
  more := array(select x from unnest(array['anchor', 'barrel', 'bell', 'net', 'chest', 'boot', 'bottle', 'powder']) x where not x = any(have) order by public.rnd() limit p_n);
  have := have || more;
  return cm || jsonb_build_object('bc', to_jsonb(have), 'bt', least(cardinality(have), public.cm_i(cm, 'bt') + p_take));
end $$;
create or replace function public.beach_took(cm jsonb, p_id text) returns jsonb language plpgsql stable set search_path = public as $$
declare k int := public.cm_i(cm, 'bt') - 1;
begin
  cm := cm || jsonb_build_object('bc', (cm -> 'bc') - p_id, 'bt', k, 'pk', least(public.ct('pocket_max')::int + public.cm_x(cm, 'pocket:max')::int, public.cm_i(cm, 'pk') + 1));
  if k <= 0 then cm := cm - array['bc', 'bt']; end if;
  if p_id = 'boot' then cm := cm || jsonb_build_object('n', least(public.cm_top(cm), public.cm_i(cm, 'n') + 2)); end if;
  return cm;
end $$;
/* With one of these in the hand, every skill but the one that brought it is ready two turns sooner. */
create or replace function public.bottle_cds(cds jsonb) returns jsonb language plpgsql immutable as $$
begin
  return coalesce((select jsonb_object_agg(e.key, case when e.key = 'sea_steps_back' then e.value::int else greatest(0, e.value::int - 2) end) from jsonb_each_text(coalesce(cds, '{}'::jsonb)) e), '{}'::jsonb);
end $$;

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ? ''wk'' then   /* v0357 */', '  if cm ? ''wa'' then   /* v0358 */
    if cur is null and public.tide_low(cm) then m := m * (1 + public.ct(''tide_low'') + public.cm_x(cm, ''tide:low'')); end if;
    if k = ''beach'' then m := m * (1 + (public.ct(''pocket_dmg'') + public.cm_x(cm, ''pocket:dmg'')) * public.cm_i(cm, ''pk'')); end if;
    if k = ''moon'' then m := m * (1 + (public.ct(''moon_dmg'') + public.cm_x(cm, ''moon:dmg'')) * public.cm_i(cm, ''mo'')); end if;
  end if;
  if cm ? ''wk'' then   /* v0357 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ? ''wk'' and dmg then   /* v0357 */', '  if cm ? ''wa'' and dmg then   /* v0358 */
    m := m * public.tide_gain(cm, sk);
    if sk.fx ? ''pour'' and n > 0 then
      m := m * (1 + (sk.fx ->> ''pour'')::numeric * n / (sk.mult * greatest(1, sk.hits)));
      lg := lg || to_jsonb(format(''All the Swell goes into the blow: %s.'', n));
      cm := cm || ''{"n": 0}''; n := 0;
    end if;
    if sk.fx ? ''held'' then m := m * (1 + (sk.fx ->> ''held'')::numeric * n / (sk.mult * greatest(1, sk.hits))); end if;
  end if;
  if cm ? ''wk'' and dmg then   /* v0357 */');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ? ''wk'' then   /* v0357 */', '  if cm ? ''wa'' then   /* v0358 */
    if (kind = ''basic'' and landed > 0 and public.tide_low(cm)) or (kind = ''skill'' and public.tide_fits(cm, sk)) then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + 1)); end if;
    if kind = ''skill'' then
      if sk.fx ? ''swell'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + (sk.fx ->> ''swell'')::int)); end if;
      if sk.fx ? ''lune'' and k = ''moon'' then cm := public.moon_add(cm, (sk.fx ->> ''lune'')::int); end if;
      if sk.fx ? ''find'' then rid := rid || ''[{"t": "find"}]''::jsonb; end if;
      if sk.fx ? ''ebbs'' then rid := rid || ''[{"t": "ebbs"}]''::jsonb; end if;
    end if;
  end if;
  if cm ? ''wk'' then   /* v0357 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ? ''wk'' and sk.fx ? ''toll''', '    when cm ? ''wa'' and sk.fx ? ''pour'' and public.cm_i(cm, ''n'') >= 4 then 64   /* v0358 */
    when cm ? ''wa'' and sk.fx ? ''held'' and public.cm_i(cm, ''n'') >= 4 then 60
    when cm ? ''wa'' and sk.fx ? ''find'' and public.cm_i(cm, ''bt'') = 0 then 58
    when cm ? ''wk'' and sk.fx ? ''toll''');
select pg_temp.patch('public.cm_taken(jsonb)', '(case when cm ? ''gh''', '(case when cm ? ''wa'' then public.tide_calm(cm) /* v0358 */ when cm ? ''gh''');
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', '= ''tree'' then hm := hm * 1.3; end if;', '= ''tree'' then hm := hm * 1.3; end if;
    if cm ? ''wa'' then hm := hm + public.tide_heal(cm); end if;   /* v0358 */');
-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* The tide turns, to 'h' or to 'l'. p_why: 'turn' by itself, 'call' somebody called it. */
create or replace function public.tide_go(b public.battles, p_to text, p_why text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); h int; blow numeric;
begin
  blow := public.hn(b, 'atk') * public.ct('swell_wave') * (1 + public.cm_x(cm, 'wave:dmg')) * n;
  cm := public.tide_put(cm, p_to);
  if p_to = 'h' then
    b := public.b_cm_set(b, cm);
    b.log := b.log || case p_why when 'call' then public.log_ev(b.turn, 'hero', 'l_tide_call_in', '[]'::jsonb, 'You call, and the water comes. It is high tide.')
                                 else public.log_ev(b.turn, 'info', 'l_tide_in', '[]'::jsonb, 'The water comes in. It is high tide.') end;
    if n > 0 then b := public.cm_m_dmg(b, blow, 'frost', 'The wave breaks over the foe'); end if;
    return b;
  end if;
  b := public.b_cm_set(b, public.beach_add(cm, 2 + public.cm_x(cm, 'beach:more')::int, 1));
  b.log := b.log || case p_why when 'call' then public.log_ev(b.turn, 'hero', 'l_tide_call_out', '[]'::jsonb, 'You wave it away, and the water goes. It is low tide.')
                               else public.log_ev(b.turn, 'info', 'l_tide_out', '[]'::jsonb, 'The water goes out. It is low tide.') end;
  if n > 0 then
    h := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * n * (public.ct('swell_heal') + public.cm_x(cm, 'ebb:heal')) * (1 + public.hn(b, 'heal_pow'))))::int;
    b.h_state := b.h_state - 'bleed' - 'burn' - 'poison';
    if h > 0 then
      b.hero_hp := b.hero_hp + h;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_tide_heal', jsonb_build_array(h), format('It takes your wounds along (+%s HP).', h));
    end if;
  end if;
  return b;
end $$;
create or replace function public.tide_wave(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  return public.cm_m_dmg(b, public.hn(b, 'atk') * public.ct('spring_wave') * (1 + public.cm_x(public.b_cm(b), 'wave:dmg')), 'frost', 'The wave breaks over the foe');
end $$;
/* A turn begins. */
create or replace function public.tide_begin(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); k int;
begin
  if not cm ? 'wl' then   -- the first turn: it is low tide, and something lies on the beach
    return public.b_cm_set(b, public.beach_add(cm || jsonb_build_object('wl', public.tide_len(cm)), 2 + public.cm_x(cm, 'beach:more')::int, 1));
  end if;
  if cm ->> 'k' = 'moon' and not cm ? 'st' then
    k := public.cm_i(cm, 'mo'); cm := public.moon_add(cm, 1);
    if k < public.moon_full(cm) and public.cm_i(cm, 'mo') >= public.moon_full(cm) then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_moon_full', '[]'::jsonb, 'The Moon is full. It looks at you and waits.'); end if;
  end if;
  if cm ? 'st' then
    k := public.cm_i(cm, 'st') - 1;
    if k <= 0 then return public.tide_go(public.b_cm_set(b, cm - 'st'), 'l', 'turn'); end if;
    return public.tide_wave(public.b_cm_set(b, cm || jsonb_build_object('st', k)));
  end if;
  k := public.cm_i(cm, 'wl') - 1;
  if k <= 0 then return public.tide_go(public.b_cm_set(b, cm), case when cm ->> 'wa' = 'l' then 'h' else 'l' end, 'turn'); end if;
  return public.b_cm_set(b, cm || jsonb_build_object('wl', k));
end $$;
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.h_state -> ''cm'' ? ''wk'' then b := public.ghost_begin(b);', '  if b.h_state -> ''cm'' ? ''wa'' then b := public.tide_begin(b); if b.status <> ''active'' then return b; end if; end if;   /* v0358 */
  if b.h_state -> ''cm'' ? ''wk'' then b := public.ghost_begin(b);');
create or replace function public.tide_call(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); no text := public.tide_refuse(cm, b.turn);
begin
  if no is null then return public.tide_go(public.b_cm_set(b, cm || jsonb_build_object('wc', b.turn)), case when cm ->> 'wa' = 'l' then 'h' else 'l' end, 'call'); end if;
  if no = 'early' then raise exception 'The sea does not like to be called twice in a row' using detail = public.err_ev('e_tide_early', '[]'::jsonb); end if;
  if no = 'spring' then raise exception 'It is high tide and low tide already' using detail = public.err_ev('e_tide_spring', '[]'::jsonb); end if;
  raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb);
end $$;
/* Something from the beach, for no turn. */
create or replace function public.beach_take(b public.battles, p_id text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); h int; atk numeric := public.hn(b, 'atk') * (1 + public.cm_x(public.b_cm(b), 'beach:dmg'));
begin
  if not coalesce(cm -> 'bc' ? p_id, false) then raise exception 'That does not lie on the beach' using detail = public.err_ev('e_beach_none', '[]'::jsonb); end if;
  b := public.b_cm_set(b, public.beach_took(cm, p_id));
  h := round(b.hero_max_hp * (public.cm_x(cm, 'beach:heal') + case when p_id = 'barrel' then public.ct('beach_rum') else 0 end) * (1 + public.hn(b, 'heal_pow')))::int;
  h := least(b.hero_max_hp - b.hero_hp, h);
  b.log := b.log || case p_id
    when 'anchor' then public.log_ev(b.turn, 'hero', 'l_take_anchor', '[]'::jsonb, 'You pick up an anchor. Then you let go of it, in a high arc.')
    when 'barrel' then public.log_ev(b.turn, 'hero', 'l_take_barrel', '[]'::jsonb, 'You open the barrel. It is rum. It was rum.')
    when 'bell' then public.log_ev(b.turn, 'hero', 'l_take_bell', jsonb_build_array(public.mthe(b)), format('You ring the ship''s bell. %s forgets what it was about to do and looks for the ship.', public.mthe(b)))
    when 'net' then public.log_ev(b.turn, 'hero', 'l_take_net', jsonb_build_array(public.mthe(b)), format('You throw the old net. %s hits softer for 2 turns.', public.mthe(b)))
    when 'chest' then public.log_ev(b.turn, 'hero', 'l_take_chest', '[]'::jsonb, 'The chest is locked. You open it anyway. It is full of something blue, and you feel much better.')
    when 'boot' then public.log_ev(b.turn, 'hero', 'l_take_boot', '[]'::jsonb, 'One boot. You throw it. The sea laughs and swells a little.')
    when 'bottle' then public.log_ev(b.turn, 'hero', 'l_take_bottle', '[]'::jsonb, 'There is a message in the bottle. It says: hurry up. Your skills are ready 2 turns sooner.')
    else public.log_ev(b.turn, 'hero', 'l_take_powder', '[]'::jsonb, 'The gunpowder is wet. It burns all the same, only slowly.') end;
  if h > 0 then
    b.hero_hp := b.hero_hp + h;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_recover_hp', jsonb_build_array(h), format('You recover %s HP.', h));
  end if;
  if p_id = 'anchor' then return public.cm_m_dmg(b, atk * public.ct('beach_anchor'), 'physical', 'The anchor comes down'); end if;
  if p_id = 'boot' then return public.cm_m_dmg(b, atk * public.ct('beach_boot'), 'physical', 'The boot hits'); end if;
  if p_id = 'net' then
    b.m_weak_pct := greatest(case when b.m_weak_turns > 0 then b.m_weak_pct else 0 end, public.ct('beach_net')); b.m_weak_turns := greatest(b.m_weak_turns, 2);
  elsif p_id = 'chest' then b.mana := least(b.max_mana, b.mana + round(b.max_mana * public.ct('beach_chest')))::int;
  elsif p_id = 'bottle' then b.skill_cds := public.bottle_cds(b.skill_cds);
  elsif p_id = 'bell' and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    b.m_state := (coalesce(b.m_state, '{}'::jsonb) - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', b.turn);
  elsif p_id = 'powder' then
    b.dot_dmg := greatest(case when b.dot_turns > 0 then b.dot_dmg else 1 end, round(least(1e9, atk * public.ct('beach_powder'))))::int; b.dot_turns := greatest(b.dot_turns, 3); b.dot_type := 'fire';
  end if;
  return b;
end $$;
/* The Sea Steps Back and Spring Tide: no turn. */
create or replace function public.tide_kit(b public.battles, p_id text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s public.skills;
begin
  select * into s from public.battle_skills(b) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  if s.fx ? 'spring' then
    if cm ? 'st' then raise exception 'It is high tide and low tide already' using detail = public.err_ev('e_tide_spring', '[]'::jsonb); end if;
    if public.cm_i(cm, 'mo') < public.moon_full(cm) then raise exception 'The Moon is not full yet' using detail = public.err_ev('e_moon_thin', '[]'::jsonb); end if;
    b := public.b_cm_set(b, cm || jsonb_build_object('mo', 0, 'wa', 'h', 'wl', public.tide_len(cm), 'st', public.ct('spring_len')::int + public.cm_x(cm, 'moon:long')::int));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_tide_spring', '[]'::jsonb, 'You open the gate, and the Moon pulls. The water stands higher than it is allowed to.');
    return public.tide_wave(b);
  end if;
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  b := public.tide_go(b, 'l', 'call');
  cm := public.b_cm(b);
  return public.b_cm_set(b, public.beach_add(cm, 1, 1));
end $$;
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''rise'' then b := public.ghost_rise(b, ''breath'');   /* v0357 */', '    elsif t = ''find'' then   /* v0358 */
      if b.status = ''active'' then
        b := public.b_cm_set(b, public.beach_add(public.b_cm(b), 1, 1));
        b.log := b.log || public.log_ev(b.turn, ''hero'', ''l_beach_more'', ''[]''::jsonb, ''Something new lies on the beach.'');
      end if;
    elsif t = ''ebbs'' then if b.status = ''active'' and not public.b_cm(b) ? ''st'' then b := public.tide_go(b, case when public.b_cm(b) ->> ''wa'' = ''l'' then ''h'' else ''l'' end, ''turn''); end if;
    elsif t = ''rise'' then b := public.ghost_rise(b, ''breath'');   /* v0357 */');

/* What a Tidecaller on instinct may play now, and how much the water adds to it. */
create or replace function public.tide_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'tidecaller' then return true; end if;
  if s.scope = 'kit' then return false; end if;   -- done for free (tide_instinct)
  if s.fx ? 'pour' then return public.cm_i(public.b_cm(b), 'n') >= 3 or b.monster_hp < public.hn(b, 'atk') * s.mult; end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.ghost_wise(b, s)   /* v0357 */', '     and public.ghost_wise(b, s)   /* v0357 */
     and public.tide_wise(b, s)   /* v0358 */');
select pg_temp.patch('public.pick_skill(public.battles)', ' * public.combo_gain(b.m_state -> ''cs''', ' * case when b.h_state -> ''cm'' ? ''wa'' then public.tide_gain(b.h_state -> ''cm'', s) else 1 end /* v0358 */ * public.combo_gain(b.m_state -> ''cs''');
/* What of the beach is worth most now. */
create or replace function public.beach_best(cm jsonb, p_hp numeric, p_mana numeric, p_heavy boolean) returns text language plpgsql stable set search_path = public as $$
begin
  return (select x from unnest(public.jarr(cm -> 'bc')) x
           order by case x when 'bell' then case when p_heavy then 100 else 10 end when 'barrel' then case when p_hp < 0.6 then 90 when p_hp < 0.8 then 45 else 5 end
                           when 'chest' then case when p_mana < 0.3 then 80 else 8 end when 'net' then case when p_heavy then 70 when p_hp < 0.7 then 55 else 30 end
                           when 'anchor' then 60 when 'powder' then 58 when 'boot' then 50 else 20 end desc, x limit 1);
end $$;
/* A Tidecaller on instinct: takes what lies there, rides the water to the end and turns it when a full Swell is worth more than another turn. */
create or replace function public.tide_instinct(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); lvl int := coalesce((b.hero ->> 'level')::int, 1); h numeric; n int; x text; hard boolean := public.m_heavy_now(b) and (b.m_state ->> 'cl')::int is distinct from b.turn;
        atk numeric := greatest(1, public.hn(b, 'atk'));
begin
  for i in 1 .. 3 loop
    exit when not cm ? 'bc';
    x := public.beach_best(cm, b.hero_hp::numeric / greatest(1, b.hero_max_hp), b.mana::numeric / greatest(1, b.max_mana), hard);
    exit when x is null or (x in ('bell', 'barrel', 'chest', 'bottle') and public.cm_i(cm, 'wl') > 1 and not (hard or b.hero_hp < b.hero_max_hp * 0.8) and b.monster_hp > atk);
    b := public.beach_take(b, x); if b.status <> 'active' then return b; end if;
    cm := public.b_cm(b);
  end loop;
  h := b.hero_hp::numeric / greatest(1, b.hero_max_hp); n := public.cm_i(cm, 'n');
  if b.monster_hp < atk * 1.2 then return b; end if;
  if cm ->> 'k' = 'beach' and lvl >= 10 and coalesce((b.skill_cds ->> 'sea_steps_back')::int, 0) = 0 and not cm ? 'bc' and (cm ->> 'wa' = 'h' or public.cm_i(cm, 'wl') <= 2 or h < 0.4) then return public.tide_kit(b, 'sea_steps_back'); end if;
  if cm ->> 'k' = 'moon' and lvl >= 10 and not cm ? 'st' and public.cm_i(cm, 'mo') >= public.moon_full(cm) and b.monster_hp > atk * 2 then return public.tide_kit(b, 'spring_tide'); end if;
  if public.tide_refuse(cm, b.turn) is not null then return b; end if;
  if cm ->> 'wa' = 'l' then
    if (n >= public.cm_top(cm) and public.cm_i(cm, 'wl') > 1) or public.ct('swell_wave') * n * atk > b.monster_hp or (cm ->> 'k' = 'moon' and public.cm_i(cm, 'wl') >= 3) then return public.tide_call(b); end if;
  elsif (n >= 2 and h < 0.55) or (n >= public.cm_top(cm) and h < 0.8 and public.cm_i(cm, 'wl') > 1) or (cm ->> 'k' is distinct from 'moon' and public.cm_i(cm, 'wl') >= 3) then return public.tide_call(b); end if;
  return b;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0357(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0357; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'tidecaller' or b.status <> 'active' or public.b_cm(b) is null or act like 'target:%' then return public.battle_act_v0357(b, act); end if;
  if act = 'swap' then return public.tide_call(b); end if;
  if act like 'take:%' then return public.beach_take(b, substr(act, 6)); end if;
  if act in ('skill:sea_steps_back', 'skill:spring_tide') then return public.tide_kit(b, substr(act, 7)); end if;
  if b.mode = 'auto' and act not like '%@%' and act <> 'flee' then
    b := public.tide_instinct(b);
    if b.status <> 'active' then return b; end if;
  end if;
  return public.battle_act_v0357(b, act);
end $$;
-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
-- Everybody in the ring sees the water. It turns every 2 rounds there, and the Moon is full after 3.
-- What a Tidecaller is worth in the ring, where a fight is over before the water has turned often. Found with practice duels at levels 25, 40 and 60.
create or replace function public.tide_ring_part(p_role text, p_level int, p_what text) returns numeric language plpgsql immutable set search_path = public as $$
begin
  if p_what = 'atk' then return case p_role when 'moonherd' then greatest(0.8, least(1.6, 0.5 + 0.02 * p_level)) else greatest(0.75, least(1, 0.6 + 0.01 * p_level)) end; end if;
  return case p_role when 'moonherd' then least(2.5, 1.15 + 0.0265 * p_level) else greatest(0.7, least(1.45, 0.1 + 0.029 * p_level)) end;
end $$;
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', '    if c.class = ''deathless'' then   /* v0357 */', '    if c.class = ''tidecaller'' then   /* v0358 */
      hm := public.tide_ring_part(c.role, public.pvp_fn(f, ''level'')::int, ''hp'');
      f := f || jsonb_build_object(''hp'', round(public.pvp_fn(f, ''hp'') * hm), ''max'', round(public.pvp_fn(f, ''max'') * hm), ''atk'', round(public.pvp_fn(f, ''atk'') * public.tide_ring_part(c.role, public.pvp_fn(f, ''level'')::int, ''atk'')),
        ''cm'', (f -> ''cm'') || ''{"rg": 1}'');
    end if;
    if c.class = ''deathless'' then   /* v0357 */');
create or replace function public.tide_go_p(p public.pvp_fights, i int, ti int, p_to text, p_why text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(f -> 'cm', 'n'); blow numeric; heal numeric;
begin
  blow := public.ct('swell_wave') * (1 + public.cm_x(cm, 'wave:dmg')) * n;
  heal := (public.ct('swell_heal') + public.cm_x(cm, 'ebb:heal')) * n * (1 + public.pvp_fn(f, 'healpow'));
  cm := public.tide_put(cm, p_to);
  if p_to = 'h' then
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm));
    if p_why = 'call' then p := public.pvp_say(p, f ->> 'side', format('%s calls, and the water comes. It is high tide.', f ->> 'name'));
    else p := public.pvp_say(p, f ->> 'side', format('The water comes in around %s. It is high tide.', f ->> 'name')); end if;
    if n > 0 and ti is not null and p.state -> 'f' -> ti ->> 'out' is null then
      p := public.pvp_check_end(public.pvp_hit(p, i, ti, blow, false, format('The wave of %s breaks and hits', f ->> 'name'), 'frost', true));
    end if;
    return p;
  end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.beach_add(cm, 2 + public.cm_x(cm, 'beach:more')::int, 1)) || case when n > 0 then '{"dots": []}'::jsonb else '{}'::jsonb end);
  if p_why = 'call' then p := public.pvp_say(p, f ->> 'side', format('%s waves the water away. It is low tide.', f ->> 'name'));
  else p := public.pvp_say(p, f ->> 'side', format('The water goes out around %s. It is low tide.', f ->> 'name')); end if;
  if heal > 0 then p := public.pvp_heal(p, i, heal); end if;
  return p;
end $$;
create or replace function public.tide_wave_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i;
begin
  if ti is null or p.state -> 'f' -> ti ->> 'out' is not null then return p; end if;
  return public.pvp_check_end(public.pvp_hit(p, i, ti, public.ct('spring_wave') * (1 + public.cm_x(f -> 'cm', 'wave:dmg')), false, format('The wave of %s breaks and hits', f ->> 'name'), 'frost', true));
end $$;
create or replace function public.tide_begin_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; k int; ti int := public.pvp_target(p, i, -1);
begin
  if f ->> 'out' is not null then return p; end if;
  if not cm ? 'wl' then return public.pvp_put(p, i, jsonb_build_object('cm', public.beach_add(cm || jsonb_build_object('wl', public.tide_len(cm)), 2 + public.cm_x(cm, 'beach:more')::int, 1))); end if;
  if cm ->> 'k' = 'moon' and not cm ? 'st' then cm := public.moon_add(cm, 1); end if;
  if cm ? 'st' then
    k := public.cm_i(cm, 'st') - 1;
    if k <= 0 then return public.tide_go_p(public.pvp_put(p, i, jsonb_build_object('cm', cm - 'st')), i, ti, 'l', 'turn'); end if;
    return public.tide_wave_p(public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('st', k))), i, ti);
  end if;
  k := public.cm_i(cm, 'wl') - 1;
  if k <= 0 then return public.tide_go_p(public.pvp_put(p, i, jsonb_build_object('cm', cm)), i, ti, case when cm ->> 'wa' = 'l' then 'h' else 'l' end, 'turn'); end if;
  return public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('wl', k)));
end $$;
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    if p.state -> ''f'' -> i -> ''cm'' ? ''gh'' then p := public.ghost_begin_p(p, i); end if;   /* v0357 */', '    if p.state -> ''f'' -> i -> ''cm'' ? ''gh'' then p := public.ghost_begin_p(p, i); end if;   /* v0357 */
    if p.state -> ''f'' -> i -> ''cm'' ? ''wa'' and public.pvp_fn(p.state -> ''f'' -> i, ''hp'') > 0 then p := public.tide_begin_p(p, i); exit when p.status <> ''active''; end if;   /* v0358 */');
create or replace function public.tide_call_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare cm jsonb := p.state -> 'f' -> i -> 'cm'; turn int := (p.state ->> 'round')::int; no text := public.tide_refuse(p.state -> 'f' -> i -> 'cm', (p.state ->> 'round')::int);
begin
  if no is null then return public.tide_go_p(public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('wc', turn))), i, ti, case when cm ->> 'wa' = 'l' then 'h' else 'l' end, 'call'); end if;
  if no = 'early' then raise exception 'The sea does not like to be called twice in a row' using detail = public.err_ev('e_tide_early', '[]'::jsonb); end if;
  raise exception 'It is high tide and low tide already' using detail = public.err_ev('e_tide_spring', '[]'::jsonb);
end $$;
create or replace function public.beach_take_p(p public.pvp_fights, i int, ti int, p_id text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; t jsonb := case when ti is not null then p.state -> 'f' -> ti end; k numeric := 1 + public.cm_x(f -> 'cm', 'beach:dmg'); h numeric; r numeric; nm text := f ->> 'name'; w numeric;
begin
  if not coalesce(cm -> 'bc' ? p_id, false) then raise exception 'That does not lie on the beach' using detail = public.err_ev('e_beach_none', '[]'::jsonb); end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.beach_took(cm, p_id)));
  h := (public.cm_x(cm, 'beach:heal') + case when p_id = 'barrel' then public.ct('beach_rum') else 0 end) * (1 + public.pvp_fn(f, 'healpow'));
  if p_id = 'barrel' then p := public.pvp_say(p, f ->> 'side', format('%s finds a barrel of rum on the beach.', nm)); end if;
  if h > 0 then p := public.pvp_heal(p, i, h); end if;
  if p_id = 'chest' then
    p := public.pvp_put(p, i, jsonb_build_object('mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(f, 'mana') + round(public.pvp_fn(f, 'mmax') * public.ct('beach_chest')))));
    return public.pvp_say(p, f ->> 'side', format('%s finds a locked chest on the beach and opens it anyway.', nm));
  elsif p_id = 'bottle' then
    p := public.pvp_put(p, i, jsonb_build_object('cds', public.bottle_cds(p.state -> 'f' -> i -> 'cds')));
    return public.pvp_say(p, f ->> 'side', format('%s reads a message from a bottle: hurry up.', nm));
  end if;
  if t is null or t ->> 'out' is not null then return p; end if;
  if p_id = 'anchor' then return public.pvp_check_end(public.pvp_hit(p, i, ti, public.ct('beach_anchor') * k, false, format('An anchor from the beach, thrown by %s, hits', nm), 'physical', true)); end if;
  if p_id = 'boot' then return public.pvp_check_end(public.pvp_hit(p, i, ti, public.ct('beach_boot') * k, false, format('A boot from the beach, thrown by %s, hits', nm), 'physical', true)); end if;
  if p_id in ('net', 'bell') then
    w := public.ct(case p_id when 'net' then 'beach_net' else 'void_ring' end);
    if coalesce((case when jsonb_typeof(t -> 'weak') = 'object' then t -> 'weak' ->> 'p' end)::numeric, 0) <= w then p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', w, 't', case p_id when 'net' then 2 else 1 end))); end if;
    if p_id = 'net' then return public.pvp_say(p, f ->> 'side', format('%s throws an old net over %s.', nm, t ->> 'name')); end if;
    return public.pvp_say(p, f ->> 'side', format('%s rings a ship''s bell, and %s looks for the ship.', nm, t ->> 'name'));
  elsif p_id = 'powder' then
    r := greatest(-1, public.soft_up(coalesce((t -> 'res' ->> 'fire')::numeric, 0), 0.75));
    p := public.pvp_put(p, ti, jsonb_build_object('dots', coalesce((select jsonb_agg(z) from jsonb_array_elements(t -> 'dots') z where z ->> 'id' <> 'powder'), '[]'::jsonb)
           || jsonb_build_array(jsonb_build_object('id', 'powder', 'name', 'Wet Gunpowder', 'd', greatest(1, round(public.pvp_fn(f, 'atk') * public.ct('beach_powder') * k * public.pvp_dmg_scale(public.pvp_fn(f, 'level')) * (1 - r))), 't', 3, 'ty', 'fire', 'side', f ->> 'side'))));
    return public.pvp_say(p, f ->> 'side', format('%s throws wet gunpowder at %s. It burns all the same.', nm, t ->> 'name'));
  end if;
  return p;
end $$;
create or replace function public.tide_kit_p(p public.pvp_fights, i int, ti int, p_id text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; s public.skills;
begin
  select * into s from public.pvp_skills((f ->> 'id')::uuid) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  if s.fx ? 'spring' then
    if cm ? 'st' then raise exception 'It is high tide and low tide already' using detail = public.err_ev('e_tide_spring', '[]'::jsonb); end if;
    if public.cm_i(cm, 'mo') < public.moon_full(cm) then raise exception 'The Moon is not full yet' using detail = public.err_ev('e_moon_thin', '[]'::jsonb); end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('mo', 0, 'wa', 'h', 'wl', public.tide_len(cm), 'st', public.ct('spring_len')::int + public.cm_x(cm, 'moon:long')::int)));
    p := public.pvp_say(p, f ->> 'side', format('%s opens the gate, and the Moon pulls. The water stands higher than it is allowed to.', f ->> 'name'));
    return public.tide_wave_p(p, i, ti);
  end if;
  p := public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  p := public.tide_go_p(p, i, ti, 'l', 'call');
  return public.pvp_put(p, i, jsonb_build_object('cm', public.beach_add(p.state -> 'f' -> i -> 'cm', 1, 1)));
end $$;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''rise'' then p := public.ghost_rise_p(p, ai, ''breath'');   /* v0357 */', '    elsif tx = ''find'' then   /* v0358 */
      p := public.pvp_put(p, ai, jsonb_build_object(''cm'', public.beach_add(p.state -> ''f'' -> ai -> ''cm'', 1, 1)));
    elsif tx = ''ebbs'' then if not p.state -> ''f'' -> ai -> ''cm'' ? ''st'' then p := public.tide_go_p(p, ai, ti, case when p.state -> ''f'' -> ai -> ''cm'' ->> ''wa'' = ''l'' then ''h'' else ''l'' end, ''turn''); end if;
    elsif tx = ''rise'' then p := public.ghost_rise_p(p, ai, ''breath'');   /* v0357 */');
/* A Tidecaller on instinct in the battle for a land. */
create or replace function public.tide_instinct_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; lvl int := public.pvp_fn(f, 'level')::int; h numeric; n int; x text;
begin
  if ti is null then return p; end if;
  h := public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max'));
  for j in 1 .. 3 loop
    exit when not cm ? 'bc';
    x := public.beach_best(cm, h, public.pvp_fn(f, 'mana') / greatest(1, public.pvp_fn(f, 'mmax')), false);
    p := public.beach_take_p(p, i, ti, x); if p.status <> 'active' then return p; end if;
    f := p.state -> 'f' -> i; cm := f -> 'cm';
  end loop;
  ti := public.pvp_target(p, i, ti); n := public.cm_i(cm, 'n');
  if cm ->> 'k' = 'beach' and lvl >= 10 and coalesce((f -> 'cds' ->> 'sea_steps_back')::int, 0) = 0 and not cm ? 'bc' then return public.tide_kit_p(p, i, ti, 'sea_steps_back'); end if;
  if cm ->> 'k' = 'moon' and lvl >= 10 and not cm ? 'st' and public.cm_i(cm, 'mo') >= public.moon_full(cm) then return public.tide_kit_p(p, i, ti, 'spring_tide'); end if;
  if public.tide_refuse(cm, (p.state ->> 'round')::int) is not null then return p; end if;
  if cm ->> 'wa' = 'l' then
    if cm ->> 'k' = 'moon' or n >= 3 then return public.tide_call_p(p, i, ti); end if;
  elsif cm ->> 'k' = 'beach' or (n >= 2 and h < 0.6) then return public.tide_call_p(p, i, ti); end if;
  return p;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0357(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0357; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; ti int; hp0 numeric; k numeric;
begin
  if f ->> 'class' is distinct from 'tidecaller' or p.status <> 'active' or jsonb_typeof(f -> 'cm') is distinct from 'object' or act = 'yield' then return public.pvp_do_v0357(p, ai, act, p_target); end if;
  ti := public.pvp_target(p, ai, coalesce(p_target, -1));
  if act = 'swap' then return public.tide_call_p(p, ai, ti); end if;
  if act like 'take:%' then return public.beach_take_p(p, ai, ti, substr(act, 6)); end if;
  if act in ('skill:sea_steps_back', 'skill:spring_tide') then return public.tide_kit_p(p, ai, ti, substr(act, 7)); end if;
  if coalesce((f ->> 'ai')::boolean, false) then
    p := public.tide_instinct_p(p, ai, ti); if p.status <> 'active' then return p; end if;
    ti := public.pvp_target(p, ai, coalesce(p_target, -1));
  end if;
  -- At high tide what heals and shields does more.
  k := public.tide_heal(p.state -> 'f' -> ai -> 'cm'); hp0 := public.pvp_fn(p.state -> 'f' -> ai, 'healpow');
  if k > 0 and act like 'skill:%' then p := public.pvp_put(p, ai, jsonb_build_object('healpow', hp0 + k)); end if;
  p := public.pvp_do_v0357(p, ai, act, coalesce(p_target, ti));
  if k > 0 and act like 'skill:%' then p := public.pvp_put(p, ai, jsonb_build_object('healpow', hp0)); end if;
  return p;
end $$;
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ? ''wk'' then', '       + case when f -> ''cm'' ? ''wa'' then case when s.scope = ''kit'' then -500 else greatest(0, public.cm_priority(f -> ''cm'', s)) + 40 * (public.tide_gain(f -> ''cm'', s) - 1) end else 0 end   /* v0358 */
       + case when f -> ''cm'' ? ''wk'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The fish, and the crest behind the Turning Glass
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.hidden_classes() returns text[] language plpgsql immutable as $$
begin
  return array['deathless', 'tidecaller'];
end $$;
-- What a device keeps depends on which of them a hero has found, not only on how many.
select pg_temp.patch('public.content_revs()', '''_h'', cardinality(public.hidden_from_me()) /* v0357 */', '''_h'', hashtext(array_to_string(public.hidden_from_me(), '','')) /* v0358 */');

insert into public.resources (id, name, kind, tier, value, sort, trade_grp) values ('ing_golden_fish', 'A Small Golden Fish', 'food', 10, 1500, 399, null)
on conflict (id) do update set name = excluded.name, value = excluded.value, sort = excluded.sort;
/* It bites in the sea and nowhere else, and never twice in the same bag. */
create or replace function public.golden_fish(cid uuid, z public.zones, p_hits int, res jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if z.gather is distinct from 'water' or z.water is distinct from 'sea' or z.gather_tier < 2 or coalesce(p_hits, 0) <= 0 or public.rnd() >= 1 - power(1 - public.ct('tide_fish'), least(p_hits, 5000)) then return res; end if;
  if exists (select 1 from public.characters c where c.id = cid and ('tidecaller' = any(c.secrets) or c.class = 'tidecaller')) or exists (select 1 from public.character_resources r where r.character_id = cid and r.resource_id = 'ing_golden_fish') then return res; end if;
  if public.res_add(cid, 'ing_golden_fish', 1) > 0 then
    res := jsonb_set(res, '{ing_golden_fish}', '1');
    perform public.write_log(cid, 'loot', 'Something small and golden is in the net. It clears its throat. You decide that you did not hear that.');
  end if;
  return res;
end $$;
revoke all on function public.golden_fish(uuid, public.zones, int, jsonb) from public, anon, authenticated;
select pg_temp.patch('public.gather_finish_v0206(uuid)', '  res := public.gather_food(cid, z, main, hits, res);', '  res := public.gather_food(cid, z, main, hits, res);
  if hits > 0 and z.water = ''sea'' then res := public.golden_fish(cid, z, hits, res); end if;   /* v0358 */');

/* A catch goes back into the water. Nothing is gained by it. Nearly nothing. */
create or replace function public.throw_back(p_res text) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); r public.resources; z public.zones; sea boolean;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select x.* into r from public.resources x where x.id = p_res and (x.id = 'ing_golden_fish' or exists (select 1 from public.ingredients g where g.id = x.id and g.source = 'fishing' and g.family in ('fish', 'shellfish')));
  if r.id is null then raise exception 'That did not come out of the water' using detail = public.err_ev('e_throw_what', '[]'::jsonb); end if;
  select * into z from public.zones where id = c.location;
  if z.gather is distinct from 'water' then raise exception 'There is no water here. Go to a place where you can fish' using detail = public.err_ev('e_throw_where', '[]'::jsonb); end if;
  sea := z.water = 'sea';
  if r.id = 'ing_golden_fish' and not sea then
    if not exists (select 1 from public.character_resources x where x.character_id = c.id and x.resource_id = r.id and x.qty > 0) then perform public.res_take(c.id, r.id, 1); end if;
    perform public.write_log(c.id, 'info', 'The small golden fish looks at the water, then at you. "Salt," it says. "It has to be salt." It climbs back into the bag.');
    return;
  end if;
  perform public.res_take(c.id, r.id, 1);
  if r.id = 'ing_golden_fish' then
    perform public.write_log(c.id, 'win', 'It turns round once. "Everybody asks for a house first," says the small golden fish. "You did not ask at all. Have the sea. Mind the tide." Then it is gone.');
    perform public.secret_find(c.id, 'tidecaller');
    return;
  end if;
  perform public.write_log(c.id, 'info', format('You throw it back: %s. It swims off and does not look round.', r.name));
end $$;
revoke all on function public.throw_back(text) from public, anon;
grant execute on function public.throw_back(text) to authenticated;
insert into public.play_rules (fn, kind) values ('throw_back', 'act') on conflict (fn) do nothing;

insert into public.perks (id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_level, tags, fx, start_class, req_start) values
  ('w_wet_1', 1, 1206, 'Wet Footprints', 'They come out of a dry wall and go on for a while. The left one is smaller.', 'multi', 0, 1, 'web', 'The End of the Path', 'minor', -724, 1749, '{w_turning_glass_1}', 1, '{Dodge}', '{"dodge": 0.01}', null, null),
  ('w_wet_2', 1, 1207, 'A Shell That Listens', 'You hold it to your ear. It holds you to its own.', 'multi', 0, 1, 'web', 'The End of the Path', 'minor', -749, 1808, '{w_wet_1}', 1, '{Frost}', '{"dmg_frost": 0.05}', null, null),
  ('w_start_tidecaller', 1, 364, 'Tidecaller', null, 'multi', 0, 1, 'web', 'Start', 'start', -779, 1881, '{w_wet_2,w_o_stopped_clock_3,w_o_sands_of_ages_5}', 1, '{}', '{}', 'tidecaller', null),
  ('w_tidecaller_1', 1, 1208, 'Skill', null, 'multi', 0, 1, 'web', 'Low Water Mark', 'minor', -692, 1975, '{w_start_tidecaller}', 1, '{Physical}', '{"dmg_physical": 0.05, "dmg_frost": 0.05}', null, 'tidecaller'),
  ('w_tidecaller_2', 1, 1209, 'Recovery', null, 'multi', 0, 1, 'web', 'Low Water Mark', 'minor', -868, 1970, '{w_start_tidecaller}', 1, '{Recovery}', '{"heal_power": 0.05, "hp_pct": 0.02}', null, 'tidecaller'),
  ('w_tidecaller_n', 2, 1210, 'Low Water Mark', 'It is cut into the stone, with your initials. The water has never been that low.', 'multi', 0, 1, 'web', 'Low Water Mark', 'notable', -783, 2030, '{w_tidecaller_1,w_tidecaller_2}', 1, '{Physical,Frost}', '{"atk_pct": 0.05, "skill_pct": 0.08, "hp_pct": 0.04}', null, 'tidecaller')
on conflict (id) do update set tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y,
  links = excluded.links, req_level = excluded.req_level, tags = excluded.tags, fx = excluded.fx, start_class = excluded.start_class, req_start = excluded.req_start;
-- The two circles beside it move apart to make room for it.
update public.perks p set x = v.x, y = v.y from (values
  ('w_o_sands_of_ages', -950, 1775),
  ('w_o_sands_of_ages_1', -983, 1839),
  ('w_o_sands_of_ages_2', -1022, 1779),
  ('w_o_sands_of_ages_3', -989, 1715),
  ('w_o_sands_of_ages_4', -917, 1711),
  ('w_o_sands_of_ages_5', -878, 1772),
  ('w_o_sands_of_ages_6', -911, 1836),
  ('w_o_stopped_clock', -551, 1934),
  ('w_o_stopped_clock_1', -573, 2002),
  ('w_o_stopped_clock_2', -621, 1949),
  ('w_o_stopped_clock_3', -600, 1881),
  ('w_o_stopped_clock_4', -529, 1865),
  ('w_o_stopped_clock_5', -481, 1919),
  ('w_o_stopped_clock_6', -503, 1987),
  ('w_p165', -742, 2122),
  ('w_p166', -916, 2055),
  ('w_o_key_no_tomorrow', -880, 2180)
) v(id, x, y) where p.id = v.id;
-- ---- Ukrainian (written by scripts/l10n0268/gen.mjs) ----
-- Interface, patch notes and journal lines (173)
with t(k, uk, src) as (values
  ('Ask her something else', 'Спитати про щось інше', 'Ask her something else'),
  ('The small ones go back into the water. Everybody knows that. Nobody does it.', 'Малих відпускають назад у воду. Це всі знають. Ніхто так не робить.', 'The small ones go back into the water. Everybody knows that. Nobody does it.'),
  ('A pond is no good. A pond never wrote to anybody.', 'Ставок не годиться. Ставок ще нікому не писав.', 'A pond is no good. A pond never wrote to anybody.'),
  ('There was one that shone. I had it with butter. That was forty years ago, and I am still sorry.', 'Була одна, що світилася. Пішла з маслом. Сорок років минуло, а мені й досі соромно.', 'There was one that shone. I had it with butter. That was forty years ago, and I am still sorry.'),
  ('The sea keeps accounts. It is bad at it, but it never throws a page away.', 'Море веде облік. Виходить у нього кепсько, але жодної сторінки воно не викидає.', 'The sea keeps accounts. It is bad at it, but it never throws a page away.'),
  ('If it clears its throat, it is not for the pan.', 'Якщо воно прокашлюється, то це не на сковорідку.', 'If it clears its throat, it is not for the pan.'),
  ('Follow the wet footprints. They are yours, only from later.', 'Ідіть за мокрими слідами. Вони ваші, тільки з майбутнього.', 'Follow the wet footprints. They are yours, only from later.'),
  ('You will want a trident. Ask for a fork, and mind your face while you say it.', 'Вам знадобиться тризуб. Просіть вила, і стежте за своїм обличчям, коли проситимете.', 'You will want a trident. Ask for a fork, and mind your face while you say it.'),
  ('It goes out and it comes in. That is all I know, and I have been at it for sixty years.', 'Вода йде і вода приходить. Більше я нічого не знаю, а дивлюся на це шістдесят років.', 'It goes out and it comes in. That is all I know, and I have been at it for sixty years.'),
  ('fits the tide: +{0}% damage', 'пасує до води: +{0}% шкоди', 'fits the tide: +{0}% damage'),
  ('fits the tide', 'пасує до води', 'fits the tide'),
  ('and all the Swell is gone', 'і вся Хвиля зникає', 'and all the Swell is gone'),
  ('the Moon is not full', 'Місяць ще не повний', 'the Moon is not full'),
  ('🌊 The tide, the Swell and what the sea leaves', '🌊 Приплив, відплив, Хвиля і що лишає море', '🌊 The tide, the Swell and what the sea leaves'),
  ('The tide.', 'Приплив і відплив.', 'The tide.'),
  ('A Tidecaller starts a fight at low tide, and the tide turns by itself every 4 turns. The card above your actions shows the shore and how long it stays that way.', 'Хвилеклич починає бій під час відпливу, а далі вода повертає сама кожні 4 ходи. Картка над вашими діями показує берег і те, скільки ще так буде.', 'A Tidecaller starts a fight at low tide, and the tide turns by itself every 4 turns. The card above your actions shows the shore and how long it stays that way.'),
  ('Low tide', 'Відплив', 'Low tide'),
  ('your attacks and physical skills hit 20% harder', 'ваші атаки та фізичні вміння б''ють на 20% сильніше', 'your attacks and physical skills hit 20% harder'),
  ('High tide', 'Приплив', 'High tide'),
  ('your spells hit 20% harder, your healing and shields are 30% stronger, and foes hit you 10% softer', 'ваші чари б''ють на 20% сильніше, ваше лікування та щити на 30% більші, а вороги б''ють вас на 10% слабше', 'your spells hit 20% harder, your healing and shields are 30% stronger, and foes hit you 10% softer'),
  ('<strong>Swell.</strong> Whatever you do that fits the tide gathers 1 Swell, 5 at most: an attack that lands at low tide, a spell or a skill that helps you at high tide. The skill list marks what fits with 🌊.', '<strong>Хвиля.</strong> Усе, що пасує до води, дає 1 Хвилі, щонайбільше 5: у відплив це атака, що влучає, у приплив чари або вміння, що допомагає вам. У списку вмінь те, що пасує, має позначку 🌊.', '<strong>Swell.</strong> Whatever you do that fits the tide gathers 1 Swell, 5 at most: an attack that lands at low tide, a spell or a skill that helps you at high tide. The skill list marks what fits with 🌊.'),
  ('<strong>When the water comes in</strong>, all the Swell breaks over the foe as a wave: 25% of your attack for each. <strong>When it goes out</strong>, it takes your wounds along: 3.5% of your max HP for each, and bleeding, burning and poison with it. Then you gather it anew.', '<strong>Коли вода приходить</strong>, уся Хвиля падає на ворога валом: 25% вашої атаки за кожну одиницю. <strong>Коли вода йде</strong>, вона забирає ваші рани: 3,5% макс. ОЗ за кожну одиницю, а разом із ними кровотечу, горіння й отруту. Потім ви збираєте Хвилю знову.', '<strong>When the water comes in</strong>, all the Swell breaks over the foe as a wave: 25% of your attack for each. <strong>When it goes out</strong>, it takes your wounds along: 3.5% of your max HP for each, and bleeding, burning and poison with it. Then you gather it anew.'),
  ('<strong>Calling the tide</strong> (key C) turns it at once. It takes no turn, and you can do it every 4 turns.', '<strong>Покликати воду</strong> (клавіша C): вона повертає одразу. Це не забирає ходу, і так можна робити кожні 4 ходи.', '<strong>Calling the tide</strong> (key C) turns it at once. It takes no turn, and you can do it every 4 turns.'),
  ('Shorewalker: the beach.', 'Берегоброд: берег.', 'Shorewalker: the beach.'),
  ('At the start of a fight and whenever the water goes out, two things lie there, and you may take one of them for no turn (keys X, F, G). What you leave goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most.', 'На початку бою і щоразу, коли вода йде, на березі лежать дві речі, і одну з них ви можете взяти, не витрачаючи ходу (клавіші X, F, G). Що ви лишите, те забере вода. Кожна взята річ додає 3% шкоди до кінця бою, рахуються щонайбільше 5.', 'At the start of a fight and whenever the water goes out, two things lie there, and you may take one of them for no turn (keys X, F, G). What you leave goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most.'),
  ('An Anchor', 'Якір', 'An Anchor'),
  ('120% of your attack', '120% вашої атаки', '120% of your attack'),
  ('A Barrel of Rum', 'Барильце рому', 'A Barrel of Rum'),
  ('15% of your max HP', '15% вашого макс. ОЗ', '15% of your max HP'),
  ('The Ship''s Bell', 'Судновий дзвін', 'The Ship''s Bell'),
  ('the foe forgets the move it has announced; in the ring your rival hits softer in their next turn', 'ворог забуває оголошений прийом; на арені суперник б''є слабше у свій наступний хід', 'the foe forgets the move it has announced; in the ring your rival hits softer in their next turn'),
  ('An Old Net', 'Стара сіть', 'An Old Net'),
  ('the foe hits 30% softer for 2 turns', 'ворог б''є на 30% слабше протягом 2 ходів', 'the foe hits 30% softer for 2 turns'),
  ('A Locked Chest', 'Замкнена скриня', 'A Locked Chest'),
  ('25% of your mana', '25% вашої мани', '25% of your mana'),
  ('One Boot', 'Один чобіт', 'One Boot'),
  ('50% of your attack, and 2 Swell', '50% вашої атаки і 2 Хвилі', '50% of your attack, and 2 Swell'),
  ('A Message in a Bottle', 'Лист у пляшці', 'A Message in a Bottle'),
  ('your skills are ready 2 turns sooner', 'ваші вміння готові на 2 ходи раніше', 'your skills are ready 2 turns sooner'),
  ('Wet Gunpowder', 'Мокрий порох', 'Wet Gunpowder'),
  ('burns for 40% of your attack every turn, 3 turns', 'горить на 40% вашої атаки щоходу, 3 ходи', 'burns for 40% of your attack every turn, 3 turns'),
  ('<strong>The Sea Steps Back</strong> (key V, level 10): the water goes out at once and low tide starts anew. Three things lie on the beach, and you may take two. No turn, ready again 7 turns later.', '<strong>Море відступає</strong> (клавіша V, рівень 10): вода йде одразу, і відплив починається заново. На березі лежать три речі, і дві з них ви можете взяти. Не забирає ходу, знову готове через 7 ходів.', '<strong>The Sea Steps Back</strong> (key V, level 10): the water goes out at once and low tide starts anew. Three things lie on the beach, and you may take two. No turn, ready again 7 turns later.'),
  ('<strong>Moonherd: the Moon.</strong> It grows by 1 every turn and by 1 more whenever the tide turns. It is full at 6. Each step adds 2% damage.', '<strong>Місяцепас: Місяць.</strong> Він росте на 1 щоходу і ще на 1, коли вода повертає. Повний він на 6. Кожен крок додає 2% шкоди.', '<strong>Moonherd: the Moon.</strong> It grows by 1 every turn and by 1 more whenever the tide turns. It is full at 6. Each step adds 2% damage.'),
  ('<strong>Spring Tide</strong> (key V, level 10) needs a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again. No turn.', '<strong>Велика вода</strong> (клавіша V, рівень 10) потребує повного Місяця. Протягом 3 ходів приплив і відплив тривають водночас: усе, що ви робите, пасує до води, і щоходу на ворога падає вал на 40% вашої атаки. Потім вода йде, а Місяць знову молодий. Не забирає ходу.', '<strong>Spring Tide</strong> (key V, level 10) needs a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again. No turn.'),
  ('<strong>In the ring</strong> the tide turns every 2 rounds, and the Moon is full at 3. Everybody sees how your water stands.', '<strong>На арені</strong> вода повертає кожні 2 раунди, а Місяць повний уже на 3. Усі бачать, яка у вас вода.', '<strong>In the ring</strong> the tide turns every 2 rounds, and the Moon is full at 3. Everybody sees how your water stands.'),
  ('<strong>Auto-Battle</strong> takes what lies on the beach, keeps the rum for when it is needed, and calls the tide when the Swell is full or your wounds are deep.', '<strong>Автобій</strong> бере те, що лежить на березі, береже ром на потім і кличе воду, коли Хвиля повна або рани глибокі.', '<strong>Auto-Battle</strong> takes what lies on the beach, keeps the rum for when it is needed, and calls the tide when the Swell is full or your wounds are deep.'),
  ('<strong>Trident and sou''wester.</strong> The trident is two-handed and hits with Agility, and with half of your Intellect on top. Reach 3, +2% critical chance. The Weaponsmith forges it as a fork and does not ask, and it is crafted by Smithing at the Melee Workshop. The sou''wester belongs to the light armor and carries Agility and Intellect, in all ten tiers, at the Armorer.', '<strong>Тризуб і зюйдвестка.</strong> Тризуб дворучний, б''є від Спритності, а зверху додає половину вашого Інтелекту. Дальність 3, +2% до шансу критичного удару. Зброяр кує його як вила й нічого не питає, а виготовляють його Ковальством у Майстерні ближнього бою. Зюйдвестка належить до легкої броні й має Спритність та Інтелект, вона є в усіх десяти тирах у Бронника.', '<strong>Trident and sou''wester.</strong> The trident is two-handed and hits with Agility, and with half of your Intellect on top. Reach 3, +2% critical chance. The Weaponsmith forges it as a fork and does not ask, and it is crafted by Smithing at the Melee Workshop. The sou''wester belongs to the light armor and carries Agility and Intellect, in all ten tiers, at the Armorer.'),
  ('<strong>Tidecaller:</strong> Agility first, then Intellect where your trident asks for it: it hits with both. Bring blows and spells, half and half, and do what fits the water. Call the tide when your Swell is full, or when you are hurt and it is high. A Shorewalker keeps the bell and the net for the blow that has been announced. A Moonherd calls the tide as often as possible, because the Moon grows with it, and saves the big skills for Spring Tide.', '<strong>Хвилеклич:</strong> спершу Спритність, далі Інтелект, скільки просить тризуб: він б''є від обох. Беріть і удари, і чари, пів на пів, і робіть те, що пасує до води. Кличте воду, коли Хвиля повна або коли вас поранено, а вода стоїть високо. Берегоброд береже дзвін і сіть для оголошеного удару. Місяцепас кличе воду якнайчастіше, бо від цього росте Місяць, і тримає великі вміння для Великої води.', '<strong>Tidecaller:</strong> Agility first, then Intellect where your trident asks for it: it hits with both. Bring blows and spells, half and half, and do what fits the water. Call the tide when your Swell is full, or when you are hurt and it is high. A Shorewalker keeps the bell and the net for the blow that has been announced. A Moonherd calls the tide as often as possible, because the Moon grows with it, and saves the big skills for Spring Tide.'),
  ('Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,195 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.', 'Усі класи мають <strong>одне велике пасивне дерево, Тернову Мережу</strong>: 1195 вузлів, на сторінці «Уміння» у вкладці «Дерево навичок». Кожен клас має на кільці <strong>власний герб</strong>. Ви починаєте звідти й можете брати лише вузли, що торкаються вже ваших, тож ростете куди забажаєте, навіть углиб земель іншого класу.', 'Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,195 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. Out past the Turning Glass there are wet footprints. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Далеко за Могильним легіоном два малі вузли ведуть у нікуди. Хтось же їх там поставив. Далеко за «Перевернутим склом» видно мокрі сліди. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. Out past the Turning Glass there are wet footprints. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('Halberds, glaives, chain blades and tridents', 'Алебарди, глефи, ланцюгові леза й тризуби', 'Halberds, glaives, chain blades and tridents'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2), годинникові стрілки (дворучні, Інтелект, дальність 2), заступи (дворучні, Живучість, дальність 2), тризуби (дворучні, Спритність, дальність 3) і колоди карт (дворучні, Дух, дальність 4). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents, heavy and medium armor, every shield (spiked ones too).'),
  ('Dodge, attack speed and double strikes. A chain blade and a trident also strike with it.', 'Ухилення, швидкість атаки й подвійні удари. Нею ж б''ють ланцюгове лезо й тризуб.', 'Dodge, attack speed and double strikes. A chain blade and a trident also strike with it.'),
  ('throw one back', 'відпустити одну', 'throw one back'),
  ('It looks at the water.', 'Дивиться на воду.', 'It looks at the water.'),
  ('It clears its throat.', 'Прокашлюється.', 'It clears its throat.'),
  ('The sea has written back. Wet footprints lead away from the last circle of your tree, and a crest stands where they end. The name on it is not on any list in Hearthmoor.', 'Море відписало. Від останнього кола вашого дерева ведуть мокрі сліди, а там, де вони кінчаються, стоїть герб. Такого імені немає в жодному списку Гартмура.', 'The sea has written back. Wet footprints lead away from the last circle of your tree, and a crest stands where they end. The name on it is not on any list in Hearthmoor.'),
  ('The tide', 'Вода', 'The tide'),
  ('The tide turns by itself, and you can call it (key C) for no turn. At low tide your attacks and physical skills hit harder. At high tide your spells hit harder, healing and shields are stronger, and foes hit you softer.', 'Вода повертає сама, а ще її можна покликати (клавіша C), не витрачаючи ходу. У відплив ваші атаки та фізичні вміння б''ють сильніше. У приплив сильніше б''ють ваші чари, лікування та щити більші, а вороги б''ють вас слабше.', 'The tide turns by itself, and you can call it (key C) for no turn. At low tide your attacks and physical skills hit harder. At high tide your spells hit harder, healing and shields are stronger, and foes hit you softer.'),
  ('Everything you do that fits the tide gathers Swell. When the water comes in, the Swell breaks over the foe. When it goes out, it heals you and washes off bleeding, burning and poison. Then you gather it anew.', 'Усе, що пасує до води, збирає Хвилю. Коли вода приходить, Хвиля падає на ворога. Коли йде, вона лікує вас і змиває кровотечу, горіння й отруту. Потім ви збираєте її знову.', 'Everything you do that fits the tide gathers Swell. When the water comes in, the Swell breaks over the foe. When it goes out, it heals you and washes off bleeding, burning and poison. Then you gather it anew.'),
  ('Spring Tide', 'Велика вода', 'Spring Tide'),
  ('Everything you do fits the tide, and every turn a wave breaks over the foe.', 'Усе, що ви робите, пасує до води, і щоходу на ворога падає вал.', 'Everything you do fits the tide, and every turn a wave breaks over the foe.'),
  ('Attacks and physical skills hit {0}% harder.', 'Атаки та фізичні вміння б''ють на {0}% сильніше.', 'Attacks and physical skills hit {0}% harder.'),
  ('Spells hit {0}% harder, healing and shields are {1}% stronger, and foes hit you {2}% softer.', 'Чари б''ють на {0}% сильніше, лікування та щити на {1}% більші, а вороги б''ють вас на {2}% слабше.', 'Spells hit {0}% harder, healing and shields are {1}% stronger, and foes hit you {2}% softer.'),
  ('no Swell yet, it only turns', 'Хвилі ще немає, вода лише поверне', 'no Swell yet, it only turns'),
  ('the Swell hits for {0}% of attack', 'Хвиля б''є на {0}% атаки', 'the Swell hits for {0}% of attack'),
  ('the Swell heals {0}% HP', 'Хвиля лікує {0}% ОЗ', 'the Swell heals {0}% HP'),
  ('In {0} the water goes out.', 'Вода піде через {0}.', 'In {0} the water goes out.'),
  ('In {0} the water comes in.', 'Вода прийде через {0}.', 'In {0} the water comes in.'),
  ('the foe forgets its next move', 'ворог забуде наступний прийом', 'the foe forgets its next move'),
  ('it hits {0}% softer, 2 turns', 'б''є на {0}% слабше, 2 ходи', 'it hits {0}% softer, 2 turns'),
  ('{0}% of attack, +2 Swell', '{0}% атаки, +2 Хвилі', '{0}% of attack, +2 Swell'),
  ('skills ready 2 turns sooner', 'вміння готові на 2 ходи раніше', 'skills ready 2 turns sooner'),
  ('burns: {0}% a turn, 3 turns', 'горить: {0}% щоходу, 3 ходи', 'burns: {0}% a turn, 3 turns'),
  ('Swell', 'Хвиля', 'Swell'),
  ('The Moon pulls', 'Місяць тягне воду', 'The Moon pulls'),
  ('The Moon is full', 'Місяць повний', 'The Moon is full'),
  ('Moon: {0} of {1}', 'Місяць: {0} з {1}', 'Moon: {0} of {1}'),
  ('Key C. Takes no turn, every {0} turns.', 'Клавіша C. Не забирає ходу, раз на стільки ходів: {0}.', 'Key C. Takes no turn, every {0} turns.'),
  ('Send it back', 'Відіслати воду', 'Send it back'),
  ('Call the tide', 'Покликати воду', 'Call the tide'),
  ('both tides are here', 'обидві води вже тут', 'both tides are here'),
  ('three things lie there, take two', 'там лежать три речі, візьміть дві', 'three things lie there, take two'),
  ('{0} of both tides, a wave of {1}% each', '{0} обох вод, щоходу вал на {1}%', '{0} of both tides, a wave of {1}% each'),
  ('On the beach', 'На березі', 'On the beach'),
  ('take {0} of them, for no turn', 'можна взяти {0}, ходу це не забирає', 'take {0} of them, for no turn'),
  ('take one of them, for no turn', 'можна взяти одну, ходу це не забирає', 'take one of them, for no turn'),
  ('each heals {0}% HP', 'кожна лікує {0}% ОЗ', 'each heals {0}% HP'),
  ('Key {0}', 'Клавіша {0}', 'Key {0}'),
  ('thing from the beach|things from the beach', 'річ із берега|речі з берега|речей із берега|речі з берега', 'thing from the beach|things from the beach'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Nan Saltmarrow', 'Нен Солонокіст', 'Nan Saltmarrow'),
  ('She lives in a boat that lies upside down, so that it cannot leave without her. There is always tea, and always a wet floor.', 'Вона живе в човні, що лежить догори дном, щоб не поплив без неї. Чай є завжди, і підлога завжди мокра.', 'She lives in a boat that lies upside down, so that it cannot leave without her. There is always tea, and always a wet floor.'),
  ('Tridents; light armor, the sou''wester', 'Тризуби; легка броня, зюйдвестка', 'Tridents; light armor, the sou''wester'),
  ('+11, +4 a level', '+11, +4 за рівень', '+11, +4 a level'),
  ('The beach', 'Берег', 'The beach'),
  ('Every low tide leaves two things on the beach. You take one, and it is never a shell.', 'Кожен відплив лишає на березі дві речі. Ви берете одну, і це ніколи не мушля.', 'Every low tide leaves two things on the beach. You take one, and it is never a shell.'),
  ('When a fight begins and every time the water goes out, two things lie on the beach, and you may take one of them for no turn: an anchor (120% of your attack), a barrel of rum (15% of your max HP), the ship''s bell (the foe forgets the move it has announced), an old net (it hits 30% softer for 2 turns), a locked chest (25% of your mana), one boot (50% of your attack and 2 Swell), a message in a bottle (your skills are ready 2 turns sooner) or wet gunpowder (burns for 40% of your attack every turn for 3 turns). What you leave there goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most. The Sea Steps Back (level 10) takes no turn: the water goes out at once, three things lie there, and you may take two. It is ready again 7 turns later.', 'Коли починається бій і щоразу, коли вода йде, на березі лежать дві речі, і одну з них ви можете взяти, не витрачаючи ходу: якір (120% вашої атаки), барильце рому (15% макс. ОЗ), судновий дзвін (ворог забуває оголошений прийом), стара сіть (ворог б''є на 30% слабше протягом 2 ходів), замкнена скриня (25% вашої мани), один чобіт (50% вашої атаки і 2 Хвилі), лист у пляшці (вміння готові на 2 ходи раніше) або мокрий порох (горить на 40% вашої атаки щоходу, 3 ходи). Що ви лишите, те забере вода. Кожна взята річ додає 3% шкоди до кінця бою, рахуються щонайбільше 5. Море відступає (рівень 10) не забирає ходу: вода йде одразу, на березі лежать три речі, і дві з них ви можете взяти. Знову готове через 7 ходів.', 'When a fight begins and every time the water goes out, two things lie on the beach, and you may take one of them for no turn: an anchor (120% of your attack), a barrel of rum (15% of your max HP), the ship''s bell (the foe forgets the move it has announced), an old net (it hits 30% softer for 2 turns), a locked chest (25% of your mana), one boot (50% of your attack and 2 Swell), a message in a bottle (your skills are ready 2 turns sooner) or wet gunpowder (burns for 40% of your attack every turn for 3 turns). What you leave there goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most. The Sea Steps Back (level 10) takes no turn: the water goes out at once, three things lie there, and you may take two. It is ready again 7 turns later.'),
  ('The Moon', 'Місяць', 'The Moon'),
  ('The Moon grows every turn. When it is full, you open the gate, and it is high tide and low tide at once.', 'Місяць росте щоходу. Коли він повний, ви відчиняєте шлюз, і приплив із відпливом тривають водночас.', 'The Moon grows every turn. When it is full, you open the gate, and it is high tide and low tide at once.'),
  ('The Moon grows by 1 every turn and by 1 more whenever the tide turns, and it is full at 6 (at 3 in the ring). Each step adds 2% damage. With a full Moon you may use Spring Tide (level 10), for no turn: for 3 turns it is high tide and low tide at once, so everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again.', 'Місяць росте на 1 щоходу і ще на 1, коли вода повертає, а повний він на 6 (на арені на 3). Кожен крок додає 2% шкоди. З повним Місяцем можна закликати Велику воду (рівень 10), не витрачаючи ходу: протягом 3 ходів приплив і відплив тривають водночас, тож усе, що ви робите, пасує до води, і щоходу на ворога падає вал на 40% вашої атаки. Потім вода йде, а Місяць знову молодий.', 'The Moon grows by 1 every turn and by 1 more whenever the tide turns, and it is full at 6 (at 3 in the ring). Each step adds 2% damage. With a full Moon you may use Spring Tide (level 10), for no turn: for 3 turns it is high tide and low tide at once, so everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again.'),
  ('It is high tide and low tide at once', 'Приплив і відплив водночас', 'It is high tide and low tide at once'),
  ('Swell {0}/{1}', 'Хвиля {0}/{1}', 'Swell {0}/{1}'),
  ('Breaks over the foe when the water comes in, and heals them when it goes out', 'Падає на ворога, коли вода приходить, і лікує, коли вона йде', 'Breaks over the foe when the water comes in, and heals them when it goes out'),
  ('from the beach: {0}', 'з берега: {0}', 'from the beach: {0}'),
  ('Moon {0}/{1}', 'Місяць {0}/{1}', 'Moon {0}/{1}'),
  ('The water comes and goes by itself. Do what fits it, gather Swell, and be there when it turns.', 'Вода приходить і йде сама. Робіть те, що до неї пасує, збирайте Хвилю й будьте напоготові, коли вода поверне.', 'The water comes and goes by itself. Do what fits it, gather Swell, and be there when it turns.'),
  ('A fight begins at low tide, and the tide turns every 4 turns (every 2 in the ring). At low tide your attacks and physical skills hit 20% harder. At high tide your spells hit 20% harder, your healing and your shields are 30% stronger, and foes hit you 10% softer. Whatever you do that fits the tide gathers 1 Swell, up to 5. When the water comes in, the Swell breaks over the foe: 25% of your attack for each. When it goes out, it takes your wounds along: 3.5% of your max HP for each, and no bleeding, burning or poison stays on you. Call the tide (key C) turns it at once and takes no turn. You can do that every 4 turns.', 'Бій починається у відплив, а вода повертає кожні 4 ходи (на арені кожні 2). У відплив ваші атаки та фізичні вміння б''ють на 20% сильніше. У приплив ваші чари б''ють на 20% сильніше, лікування та щити на 30% більші, а вороги б''ють вас на 10% слабше. Усе, що пасує до води, дає 1 Хвилі, до 5. Коли вода приходить, Хвиля падає на ворога: 25% вашої атаки за кожну одиницю. Коли йде, вона забирає ваші рани: 3,5% макс. ОЗ за кожну одиницю, і з вас сходять кровотеча, горіння й отрута. Покликати воду (клавіша C): вона повертає одразу, ходу це не забирає. Так можна робити кожні 4 ходи.', 'A fight begins at low tide, and the tide turns every 4 turns (every 2 in the ring). At low tide your attacks and physical skills hit 20% harder. At high tide your spells hit 20% harder, your healing and your shields are 30% stronger, and foes hit you 10% softer. Whatever you do that fits the tide gathers 1 Swell, up to 5. When the water comes in, the Swell breaks over the foe: 25% of your attack for each. When it goes out, it takes your wounds along: 3.5% of your max HP for each, and no bleeding, burning or poison stays on you. Call the tide (key C) turns it at once and takes no turn. You can do that every 4 turns.'),
  ('Every old fisherman has had one on the hook. All of them say that they threw it back.', 'Кожному старому рибалці така колись бралася. Усі вони кажуть, що відпустили.', 'Every old fisherman has had one on the hook. All of them say that they threw it back.'),
  ('The Sea Keeps Accounts', 'Море веде облік', 'The Sea Keeps Accounts'),
  ('There is a second class in Thornvale that is on no list. We say as much about it as we did about the first one. It is for you to find, with a hero of any class, and it has nothing to do with the first.', 'У Торнвейлі є другий клас, якого немає в жодному списку. Скажемо про нього стільки ж, скільки й про перший. Знайти його маєте ви, героєм будь-якого класу, і з першим він ніяк не пов''язаний.', 'There is a second class in Thornvale that is on no list. We say as much about it as we did about the first one. It is for you to find, with a hero of any class, and it has nothing to do with the first.'),
  ('What we can say: far out on the Thornweb, past the Turning Glass, somebody has left wet footprints. There is a shell at the end of them. It is listening.', 'Що ми можемо сказати: далеко на Терновій Мережі, за вузлом «Перевернуте скло», хтось лишив мокрі сліди. Наприкінці лежить мушля. Вона слухає.', 'What we can say: far out on the Thornweb, past the Turning Glass, somebody has left wet footprints. There is a shell at the end of them. It is listening.'),
  ('An old boat lies keel up at the edge of the Class Masters district, with smoke coming out of it. Nan Saltmarrow lives there. There is always tea, and she has opinions about fish.', 'Скраю кварталу майстрів класів лежить догори дном старий човен, і з нього йде дим. Там живе Нен Солонокіст. Чай у неї є завжди, і про рибу вона має свою думку.', 'An old boat lies keel up at the edge of the Class Masters district, with smoke coming out of it. Nan Saltmarrow lives there. There is always tea, and she has opinions about fish.'),
  ('What you have caught you can put back. Wherever you can fish, the Resource Bag has a button for it next to every fish and shellfish. Most of them only swim off.', 'Що зловили, те можна відпустити. Усюди, де можна рибалити, у торбі ресурсів біля кожної риби й кожного молюска є для цього кнопка. Більшість просто пливе собі геть.', 'What you have caught you can put back. Wherever you can fish, the Resource Bag has a button for it next to every fish and shellfish. Most of them only swim off.'),
  ('The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.', 'Першого героя Торнвейлу, який знайде цей клас, назвуть перед усіма. Узяти його не коштує золота: витрачені очки повертаються, а рівень і спорядження лишаються.', 'The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.'),
  ('The Weaponsmith sells tridents in all ten tiers. They hit with Agility and with half of your Intellect, reach 3. The Armorer has sou''westers, light hats for people who expect rain. Twelve tridents with a name of their own lie about in the wild, and not all of them near water.', 'Зброяр продає тризуби в усіх десяти тирах. Вони б''ють від Спритності й половини вашого Інтелекту, дальність 3. У Бронника є зюйдвестки, легкі капелюхи для тих, хто чекає на дощ. Дванадцять тризубів із власними іменами лежать десь у диких землях, і не всі біля води.', 'The Weaponsmith sells tridents in all ten tiers. They hit with Agility and with half of your Intellect, reach 3. The Armorer has sou''westers, light hats for people who expect rain. Twelve tridents with a name of their own lie about in the wild, and not all of them near water.'),
  ('A crab in a teacup has moved into the tavern. It is for hire. Do not ask about the teacup.', 'У таверні оселився краб у чашці. Його можна найняти. Про чашку не питайте.', 'A crab in a teacup has moved into the tavern. It is for hire. Do not ask about the teacup.'),
  ('The guide counts the classes that are on no list: there are two of them now.', 'Посібник рахує класи поза списком: тепер їх два.', 'The guide counts the classes that are on no list: there are two of them now.'),
  ('+{0} of attack', '+{0} атаки', '+{0} of attack'),
  ('+{0}, whatever the tide is', '+{0} за будь-якої води', '+{0}, whatever the tide is'),
  ('one more thing lies there, and you may take it', 'там лежить ще одна річ, і її можна взяти', 'one more thing lies there, and you may take it'),
  ('the tide turns', 'вода повертає', 'the tide turns'),
  ('at once, and it starts anew', 'одразу, і відплив починається заново', 'at once, and it starts anew'),
  ('three things, and you may take two', 'три речі, дві можна взяти', 'three things, and you may take two'),
  ('a full Moon', 'повний Місяць', 'a full Moon'),
  ('Both tides at once', 'Приплив і відплив водночас', 'Both tides at once'),
  ('Every turn', 'Щоходу', 'Every turn'),
  ('a wave for {0} of attack', 'вал на {0} атаки', 'a wave for {0} of attack'),
  ('Tridents', 'Тризуби', 'Tridents'),
  ('Tidecaller', 'Хвилеклич', 'Tidecaller'),
  ('Gave the sea a small fish back, and the sea has kept in touch. Agility and a trident; the water comes and goes by itself, and you fight with the one that is there: blows on the wet sand, spells when it is deep.', 'Одного разу повертає морю малу рибку, і відтоді море пише. Спритність і тризуб; вода приходить і йде сама, а битися треба тією, яка є: ударами на мокрому піску, чарами на глибині.', 'Gave the sea a small fish back, and the sea has kept in touch. Agility and a trident; the water comes and goes by itself, and you fight with the one that is there: blows on the wet sand, spells when it is deep.'),
  ('Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade or a trident in hand it is your attack too: +1.5 a point, with a twinblade half of that.', 'Кожне очко: +0,3% ухилення, +0,6% швидкості атаки та +0,25% шансу вдарити двічі. З ланцюговим лезом або тризубом у руках це ще й ваша атака: +1,5 за очко, з двоклинком удвічі менше.', 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade or a trident in hand it is your attack too: +1.5 a point, with a twinblade half of that.'),
  ('at low tide your attacks and physical skills hit {0} harder still', 'у відплив ваші атаки та фізичні вміння б''ють ще на {0} сильніше', 'at low tide your attacks and physical skills hit {0} harder still'),
  ('at high tide your spells, healing and shields are {0} stronger still', 'у приплив ваші чари, лікування та щити ще на {0} сильніші', 'at high tide your spells, healing and shields are {0} stronger still'),
  ('at high tide foes hit you {0} softer still', 'у приплив вороги б''ють вас ще на {0} слабше', 'at high tide foes hit you {0} softer still'),
  ('every tide lasts {0} turn longer', 'приплив і відплив тривають довше: +{0} хід', 'every tide lasts {0} turn longer'),
  ('you can call the tide {0} turn sooner', 'воду можна кликати раніше: на {0} хід', 'you can call the tide {0} turn sooner'),
  ('you can gather {0} Swell more', 'можна зібрати більше Хвилі: +{0}', 'you can gather {0} Swell more'),
  ('you start a fight with {0} Swell', 'ви починаєте бій із Хвилею: {0}', 'you start a fight with {0} Swell'),
  ('every wave hits {0} harder', 'кожен вал б''є на {0} сильніше', 'every wave hits {0} harder'),
  ('water that goes out heals {0} more of your max HP for each Swell', 'вода, що йде, лікує ще {0} вашого макс. ОЗ за кожну одиницю Хвилі', 'water that goes out heals {0} more of your max HP for each Swell'),
  ('what you throw from the beach hits {0} harder', 'речі, які ви кидаєте з берега, б''ють на {0} сильніше', 'what you throw from the beach hits {0} harder'),
  ('{0} thing more lies on the beach', 'речей на березі більше: +{0}', '{0} thing more lies on the beach'),
  ('everything you take from the beach heals {0} of your max HP', 'кожна річ, узята з берега, лікує {0} вашого макс. ОЗ', 'everything you take from the beach heals {0} of your max HP'),
  ('everything you have taken from the beach adds {0} more damage', 'кожна річ, узята з берега, додає ще {0} шкоди', 'everything you have taken from the beach adds {0} more damage'),
  ('{0} thing more from the beach counts', 'речей із берега рахується більше: +{0}', '{0} thing more from the beach counts'),
  ('each step of the Moon adds {0} more damage', 'кожен крок Місяця додає ще {0} шкоди', 'each step of the Moon adds {0} more damage'),
  ('you start a fight with {0} Moon', 'ви починаєте бій із Місяцем: {0}', 'you start a fight with {0} Moon'),
  ('Spring Tide lasts {0} turn longer', 'Велика вода триває довше: +{0} хід', 'Spring Tide lasts {0} turn longer'),
  ('{0} calls, and the water comes. It is high tide.', '{0} кличе, і вода приходить. Приплив.', '{0} calls, and the water comes. It is high tide.'),
  ('{0} finds a barrel of rum on the beach.', '{0} знаходить на березі барильце рому.', '{0} finds a barrel of rum on the beach.'),
  ('{0} finds a locked chest on the beach and opens it anyway.', '{0} знаходить на березі замкнену скриню й усе одно відчиняє.', '{0} finds a locked chest on the beach and opens it anyway.'),
  ('{0} opens the gate, and the Moon pulls. The water stands higher than it is allowed to.', '{0} відчиняє шлюз, і Місяць тягне. Вода стоїть вище, ніж їй дозволено.', '{0} opens the gate, and the Moon pulls. The water stands higher than it is allowed to.'),
  ('{0} reads a message from a bottle: hurry up.', '{0} читає листа з пляшки: поквапся.', '{0} reads a message from a bottle: hurry up.'),
  ('{0} rings a ship''s bell, and {1} looks for the ship.', '{0} б''є в судновий дзвін, і {1} шукає очима корабель.', '{0} rings a ship''s bell, and {1} looks for the ship.'),
  ('{0} throws an old net over {1}.', '{0} накидає стару сіть. Під сіттю {1}.', '{0} throws an old net over {1}.'),
  ('{0} throws wet gunpowder at {1}. It burns all the same.', '{0} кидає мокрий порох. Ціль: {1}. Він однаково горить.', '{0} throws wet gunpowder at {1}. It burns all the same.'),
  ('{0} waves the water away. It is low tide.', '{0} махає воді, щоб ішла. Відплив.', '{0} waves the water away. It is low tide.'),
  ('A boot from the beach, thrown by {0}, hits', '{0} кидає чобіт із берега, і той б''є', 'A boot from the beach, thrown by {0}, hits'),
  ('All the Swell goes into the blow: {0}.', 'Уся Хвиля йде в цей удар: {0}.', 'All the Swell goes into the blow: {0}.'),
  ('An anchor from the beach, thrown by {0}, hits', '{0} кидає якір із берега, і той б''є', 'An anchor from the beach, thrown by {0}, hits'),
  ('It turns round once. "Everybody asks for a house first," says the small golden fish. "You did not ask at all. Have the sea. Mind the tide." Then it is gone.', 'Вона обертається навколо себе. «Усі спершу просять хату, — каже золота рибка. — А ви взагалі нічого не просили. Беріть море. Обережно, там вода». І зникає.', 'It turns round once. "Everybody asks for a house first," says the small golden fish. "You did not ask at all. Have the sea. Mind the tide." Then it is gone.'),
  ('Something small and golden is in the net. It clears its throat. You decide that you did not hear that.', 'У сіті щось мале й золоте. Воно прокашлюється. Ви вирішуєте, що цього не чули.', 'Something small and golden is in the net. It clears its throat. You decide that you did not hear that.'),
  ('The anchor comes down', 'Якір падає і б''є', 'The anchor comes down'),
  ('The boot hits', 'Чобіт б''є', 'The boot hits'),
  ('The small golden fish looks at the water, then at you. "Salt," it says. "It has to be salt." It climbs back into the bag.', 'Золота рибка дивиться на воду, тоді на вас. «Солона, — каже вона. — Має бути солона». І лізе назад до торби.', 'The small golden fish looks at the water, then at you. "Salt," it says. "It has to be salt." It climbs back into the bag.'),
  ('The water comes in around {0}. It is high tide.', '{0}: вода прибуває. Приплив.', 'The water comes in around {0}. It is high tide.'),
  ('The water goes out around {0}. It is low tide.', '{0}: вода спадає. Відплив.', 'The water goes out around {0}. It is low tide.'),
  ('The wave breaks over the foe', 'Вал падає на ворога і б''є', 'The wave breaks over the foe'),
  ('The wave of {0} breaks and hits', '{0}: вал падає і б''є', 'The wave of {0} breaks and hits'),
  ('You throw it back: {0}. It swims off and does not look round.', 'Ви відпускаєте: {0}. Пливе геть і не озирається.', 'You throw it back: {0}. It swims off and does not look round.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (22)
with t(k, uk, src) as (values
  ('e_beach_none', 'Цього на березі немає', 'That does not lie on the beach'),
  ('e_moon_thin', 'Місяць ще не повний', 'The Moon is not full yet'),
  ('e_throw_what', 'Це не з води', 'That did not come out of the water'),
  ('e_throw_where', 'Тут немає води. Ідіть туди, де можна рибалити', 'There is no water here. Go to a place where you can fish'),
  ('e_tide_early', 'Море не любить, коли його кличуть двічі поспіль', 'The sea does not like to be called twice in a row'),
  ('e_tide_spring', 'Приплив і відплив уже тут, обидва', 'It is high tide and low tide already'),
  ('l_beach_more', 'На березі лежить щось нове.', 'Something new lies on the beach.'),
  ('l_moon_full', 'Місяць повний. Він дивиться на вас і чекає.', 'The Moon is full. It looks at you and waits.'),
  ('l_take_anchor', 'Ви берете якір. А тоді відпускаєте, високою дугою.', 'You pick up an anchor. Then you let go of it, in a high arc.'),
  ('l_take_barrel', 'Ви відкорковуєте барильце. Там ром. Був ром.', 'You open the barrel. It is rum. It was rum.'),
  ('l_take_bell', 'Ви б''єте в судновий дзвін. {0} забуває про свій намір і шукає очима корабель.', 'You ring the ship''s bell. {0} forgets what it was about to do and looks for the ship.'),
  ('l_take_boot', 'Один чобіт. Ви його кидаєте. Море сміється і трохи прибуває.', 'One boot. You throw it. The sea laughs and swells a little.'),
  ('l_take_bottle', 'У пляшці лист. Там написано: поквапся. Ваші вміння готові на 2 ходи раніше.', 'There is a message in the bottle. It says: hurry up. Your skills are ready 2 turns sooner.'),
  ('l_take_chest', 'Скриня замкнена. Ви однаково її відчиняєте. Там повно чогось синього, і вам одразу легшає.', 'The chest is locked. You open it anyway. It is full of something blue, and you feel much better.'),
  ('l_take_net', 'Ви кидаєте стару сіть. {0} б''є слабше протягом 2 ходів.', 'You throw the old net. {0} hits softer for 2 turns.'),
  ('l_take_powder', 'Порох мокрий. Він однаково горить, тільки повільно.', 'The gunpowder is wet. It burns all the same, only slowly.'),
  ('l_tide_call_in', 'Ви кличете, і вода приходить. Приплив.', 'You call, and the water comes. It is high tide.'),
  ('l_tide_call_out', 'Ви махаєте їй, щоб ішла, і вода йде. Відплив.', 'You wave it away, and the water goes. It is low tide.'),
  ('l_tide_heal', 'Вона забирає ваші рани (+{0} ОЗ).', 'It takes your wounds along (+{0} HP).'),
  ('l_tide_in', 'Вода приходить. Приплив.', 'The water comes in. It is high tide.'),
  ('l_tide_out', 'Вода йде. Відплив.', 'The water goes out. It is low tide.'),
  ('l_tide_spring', 'Ви відчиняєте шлюз, і Місяць тягне. Вода стоїть вище, ніж їй дозволено.', 'You open the gate, and the Moon pulls. The water stands higher than it is allowed to.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (375)
with t(k, uk, src) as (values
  ('Three Points', 'Три зубці', 'Three Points'),
  ('You make all of them at once. 150% damage.', 'Ви наводите всі три аргументи одразу. 150% шкоди.', 'You make all of them at once. 150% damage.'),
  ('Cold Feet', 'Холодні ноги', 'Cold Feet'),
  ('The water is up to the knees already. Not to yours. 140% frost damage. The foe hits 20% softer for 3 turns.', 'Вода вже по коліна. Не вам. 140% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'The water is up to the knees already. Not to yours. 140% frost damage. The foe hits 20% softer for 3 turns.'),
  ('Sea Air', 'Морське повітря', 'Sea Air'),
  ('The doctor recommended it. Then he was washed away. You heal 20% of max HP. It sheds your bleeding, burning and poison.', 'Його радив лікар. Потім лікаря змило. Ви відновлюєте 20% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту.', 'The doctor recommended it. Then he was washed away. You heal 20% of max HP. It sheds your bleeding, burning and poison.'),
  ('Salt in the Wound', 'Сіль на рану', 'Salt in the Wound'),
  ('It is very healthy. You have read that on a barrel. 140% damage. Then 35% more every turn for 3 turns. +50% at low tide.', 'Дуже корисно. Так написано на бочці. 140% шкоди. Потім ще 35% щоходу протягом 3 ходів. +50%, поки відплив.', 'It is very healthy. You have read that on a barrel. 140% damage. Then 35% more every turn for 3 turns. +50% at low tide.'),
  ('The Water Comes Back', 'Вода повертається', 'The Water Comes Back'),
  ('It always does. It had only forgotten something here. 160% frost damage. +1 Swell.', 'Вона завжди повертається. Просто щось тут забула. 160% шкоди холодом. +1 Хвилі.', 'It always does. It had only forgotten something here. 160% frost damage. +1 Swell.'),
  ('Haul It In', 'Тягніть!', 'Haul It In'),
  ('Something heavy. It swears. 170% damage. The foe misses its next attack.', 'Щось важке. Лається. 170% шкоди. Ворог пропускає наступну атаку.', 'Something heavy. It swears. 170% damage. The foe misses its next attack.'),
  ('Something Under the Keel', 'Щось під кілем', 'Something Under the Keel'),
  ('It is very long, and it is still going past. 170% shadow damage. +80% at high tide.', 'Воно дуже довге. І досі пропливає. 170% шкоди темрявою. +80%, поки приплив.', 'It is very long, and it is still going past. 170% shadow damage. +80% at high tide.'),
  ('Everything That Floats', 'Усе, що плаває', 'Everything That Floats'),
  ('You throw it. You are in luck, a lot of things float. 160% damage. All your Swell goes into the blow: +35% for each.', 'Ви цим кидаєтеся. На щастя, плаває чимало. 160% шкоди. У цей удар іде вся ваша Хвиля: +35% за кожну одиницю.', 'You throw it. You are in luck, a lot of things float. 160% damage. All your Swell goes into the blow: +35% for each.'),
  ('The Seventh Wave', 'Сьома хвиля', 'The Seventh Wave'),
  ('The first six were only looking around. 3 hits of 65% frost. +15% for each Swell you hold.', 'Перші шість лише роздивлялися. 3 удари по 65% холодом. +15% за кожну одиницю Хвилі.', 'The first six were only looking around. 3 hits of 65% frost. +15% for each Swell you hold.'),
  ('The Whole Sea, Please', 'Усе море, будь ласка', 'The Whole Sea, Please'),
  ('You asked nicely. It is on its way. 220% frost damage. The foe misses its next attack. Then the tide turns.', 'Ви чемно попросили. Воно вже йде. 220% шкоди холодом. Ворог пропускає наступну атаку. Потім вода повертає: приплив стає відпливом або навпаки.', 'You asked nicely. It is on its way. 220% frost damage. The foe misses its next attack. Then the tide turns.'),
  ('Mine Now', 'Тепер моє', 'Mine Now'),
  ('It is the oldest law of the sea. You wrote it down this morning. 150% damage. +40% at low tide.', 'Це найдавніший закон моря. Ви записали його сьогодні вранці. 150% шкоди. +40%, поки відплив.', 'It is the oldest law of the sea. You wrote it down this morning. 150% damage. +40% at low tide.'),
  ('Rope and Tar', 'Мотузка й смола', 'Rope and Tar'),
  ('It holds ships together. It holds people together, too, but not in a good way. 140% damage. The foe hits 25% softer for 3 turns.', 'Це тримає купи кораблі. Людей теж тримає, але їм не до душі. 140% шкоди. Ворог б''є на 25% слабше протягом 3 ходів.', 'It holds ships together. It holds people together, too, but not in a good way. 140% damage. The foe hits 25% softer for 3 turns.'),
  ('Look What I Found', 'Гляньте, що я маю', 'Look What I Found'),
  ('You are holding it by the wrong end. It works anyway. 140% damage. The sea leaves something more on the beach, whatever the tide is.', 'Ви тримаєте це не з того кінця. Але діє. 140% шкоди. Море лишає на березі ще щось, хоч би яка була вода.', 'You are holding it by the wrong end. It works anyway. 140% damage. The sea leaves something more on the beach, whatever the tide is.'),
  ('Somebody''s Rudder', 'Чиєсь кермо', 'Somebody''s Rudder'),
  ('They will notice. It takes them a while to turn round, though. 170% damage. The foe misses its next attack.', 'Вони помітять. Але розвертатися їм довго. 170% шкоди. Ворог пропускає наступну атаку.', 'They will notice. It takes them a while to turn round, though. 170% damage. The foe misses its next attack.'),
  ('Moonmilk', 'Місячне молоко', 'Moonmilk'),
  ('It is cold and it glows. You have stopped asking the moon about it. You heal 14% of max HP. +1 Moon.', 'Холодне і світиться. Місяць ви вже не розпитуєте. Ви відновлюєте 14% макс. ОЗ. +1 до Місяця.', 'It is cold and it glows. You have stopped asking the moon about it. You heal 14% of max HP. +1 Moon.'),
  ('Whistle for It', 'Свиснути йому', 'Whistle for It'),
  ('It is far away, and it is not good at listening. Then it comes. 150% arcane damage. +50% at high tide.', 'Воно далеко й не дуже слухається. А потім приходить. 150% шкоди таємною магією. +50%, поки приплив.', 'It is far away, and it is not good at listening. Then it comes. 150% arcane damage. +50% at high tide.'),
  ('The Dark Side', 'Темний бік', 'The Dark Side'),
  ('It is just the side where you keep the shovel. 150% shadow damage. Then 35% more every turn for 3 turns.', 'Просто там у вас стоїть лопата. 150% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'It is just the side where you keep the shovel. 150% shadow damage. Then 35% more every turn for 3 turns.'),
  ('It Falls a Little', 'Він трохи падає', 'It Falls a Little'),
  ('Only a little. You catch it nearly every time. 160% frost damage. The foe hits 20% softer for 3 turns. +1 Moon.', 'Лише трохи. Ви майже завжди ловите. 160% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів. +1 до Місяця.', 'Only a little. You catch it nearly every time. 160% frost damage. The foe hits 20% softer for 3 turns. +1 Moon.'),
  ('Line and All', 'Разом із линвою', 'Line and All'),
  ('You had meant to let go of it. 160% damage. Then 35% more every turn for 3 turns.', 'Линву ви збиралися відпустити. 160% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'You had meant to let go of it. 160% damage. Then 35% more every turn for 3 turns.'),
  ('Reel', 'Підтягнути', 'Reel'),
  ('It is coming closer. This was a better idea from far away. 160% damage. The foe hits 20% softer for 3 turns. +50% at low tide.', 'Воно ближчає. Здаля це здавалося кращою думкою. 160% шкоди. Ворог б''є на 20% слабше протягом 3 ходів. +50%, поки відплив.', 'It is coming closer. This was a better idea from far away. 160% damage. The foe hits 20% softer for 3 turns. +50% at low tide.'),
  ('Between the Third and Fourth Rib', 'Між третім і четвертим ребром', 'Between the Third and Fourth Rib'),
  ('You count aloud. It makes them nervous. 170% damage. Always a critical hit.', 'Ви рахуєте вголос. Їх це нервує. 170% шкоди. Завжди критичний удар.', 'You count aloud. It makes them nervous. 170% damage. Always a critical hit.'),
  ('The White One', 'Той білий', 'The White One'),
  ('You have been after it for years. It turned out to be this one. 180% damage. 300% on a foe under 30% HP.', 'Ви роками його шукали. Виявляється, це він. 180% шкоди. 300% по ворогові, у якого менш ніж 30% ОЗ.', 'You have been after it for years. It turned out to be this one. 180% damage. 300% on a foe under 30% HP.'),
  ('House of Planks', 'Хатка з дощок', 'House of Planks'),
  ('Four walls and a door. You lock it. It is a principle. You defend this turn. You gain a shield of 18% of max HP.', 'Чотири стіни й двері. Ви їх замикаєте. Це принципово. Цього ходу ви захищаєтеся. Ви отримуєте щит у 18% макс. ОЗ.', 'Four walls and a door. You lock it. It is a principle. You defend this turn. You gain a shield of 18% of max HP.'),
  ('Talking to a Coconut', 'Розмова з кокосом', 'Talking to a Coconut'),
  ('It agrees with you. It did not always. You heal 16% of max HP. +1 Swell.', 'Він із вами згоден. Не завжди так було. Ви відновлюєте 16% макс. ОЗ. +1 Хвилі.', 'It agrees with you. It did not always. You heal 16% of max HP. +1 Swell.'),
  ('Mark on the Wall', 'Позначка на стіні', 'Mark on the Wall'),
  ('One for every day. Today gets a big one. 170% damage. The foe hits 25% softer for 3 turns.', 'По одній на кожен день. Сьогоднішня велика. 170% шкоди. Ворог б''є на 25% слабше протягом 3 ходів.', 'One for every day. Today gets a big one. 170% damage. The foe hits 25% softer for 3 turns.'),
  ('A Ship! A Ship!', 'Корабель! Корабель!', 'A Ship! A Ship!'),
  ('It does not stop. So you go to it. With the rock. 190% damage. The foe misses its next attack. The sea leaves something more on the beach, whatever the tide is.', 'Він не спиняється. Тож ви йдете до нього. Зі скелею. 190% шкоди. Ворог пропускає наступну атаку. Море лишає на березі ще щось, хоч би яка була вода.', 'It does not stop. So you go to it. With the rock. 190% damage. The foe misses its next attack. The sea leaves something more on the beach, whatever the tide is.'),
  ('Pinch', 'Щипок', 'Pinch'),
  ('It is friendly. It also takes a finger. 3 hits of 60%.', 'Це дружньо. Але пальця нема. 3 удари по 60%.', 'It is friendly. It also takes a finger. 3 hits of 60%.'),
  ('Sideways', 'Бочком', 'Sideways'),
  ('Nobody expects it. You do not expect it either. You defend this turn. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 50% of your attack.', 'Ніхто такого не чекає. Ви самі не чекали. Цього ходу ви захищаєтеся. Ви отримуєте щит у 14% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 50% вашої атаки.', 'Nobody expects it. You do not expect it either. You defend this turn. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 50% of your attack.'),
  ('Boiling Water', 'Окріп', 'Boiling Water'),
  ('It was meant for dinner. Dinner can wait. 160% fire damage. Then 35% more every turn for 3 turns.', 'Він був на вечерю. Вечеря зачекає. 160% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'It was meant for dinner. Dinner can wait. 160% fire damage. Then 35% more every turn for 3 turns.'),
  ('The Pot Is Full', 'Повен кошик', 'The Pot Is Full'),
  ('You tip it over. All of them have had a bad day. 4 hits of 60%. +60% at low tide.', 'Ви його перекидаєте. У всіх там був поганий день. 4 удари по 60%. +60%, поки відплив.', 'You tip it over. All of them have had a bad day. 4 hits of 60%. +60% at low tide.'),
  ('Nothing to See', 'Тут нічого немає', 'Nothing to See'),
  ('You say it before anybody has looked. 150% shadow damage. Then 35% more every turn for 3 turns.', 'Ви кажете це, поки ніхто ще й не глянув. 150% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'You say it before anybody has looked. 150% shadow damage. Then 35% more every turn for 3 turns.'),
  ('Two Lanterns for the Sea', 'Два ліхтарі, якщо морем', 'Two Lanterns for the Sea'),
  ('It was three this time. That was a mistake, and it is burning. 160% fire damage. +1 Swell.', 'Цього разу їх три. Це помилка, і вона горить. 160% шкоди вогнем. +1 Хвилі.', 'It was three this time. That was a mistake, and it is burning. 160% fire damage. +1 Swell.'),
  ('False Bottom', 'Подвійне дно', 'False Bottom'),
  ('They fall through it. It is what it is for. 170% damage. The foe misses its next attack.', 'Вони провалюються. Для того воно й є. 170% шкоди. Ворог пропускає наступну атаку.', 'They fall through it. It is what it is for. 170% damage. The foe misses its next attack.'),
  ('The Customs Officer Is Asleep', 'Митник спить', 'The Customs Officer Is Asleep'),
  ('You have checked. You check once more, a bit harder. 4 hits of 65% shadow.', 'Ви перевіряли. Перевіряєте ще раз, трохи дужче. 4 удари по 65% темрявою.', 'You have checked. You check once more, a bit harder. 4 hits of 65% shadow.'),
  ('One Long Breath', 'Один довгий подих', 'One Long Breath'),
  ('You take all of it. Nobody else gets any. You get +18% critical hit chance for 3 turns. +1 Swell.', 'Ви берете все повітря. Іншим не лишається. Ви отримуєте +18% до шансу критичного удару протягом 3 ходів. +1 Хвилі.', 'You take all of it. Nobody else gets any. You get +18% critical hit chance for 3 turns. +1 Swell.'),
  ('Pressure', 'Тиск', 'Pressure'),
  ('It is only water. There is just a lot of it, and it is all above them. 160% frost damage. The foe hits 20% softer for 3 turns.', 'Це лише вода. Просто її багато, і вся вона згори. 160% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'It is only water. There is just a lot of it, and it is all above them. 160% frost damage. The foe hits 20% softer for 3 turns.'),
  ('The Oyster Objects', 'Устриця проти', 'The Oyster Objects'),
  ('You had a knife ready for that argument. 170% damage. Then 35% more every turn for 3 turns.', 'На такий аргумент ви мали ножа. 170% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'You had a knife ready for that argument. 170% damage. Then 35% more every turn for 3 turns.'),
  ('Black Pearl', 'Чорна перлина', 'Black Pearl'),
  ('There is one in every hundred. You show them the other ninety-nine first. 200% shadow damage. All your Swell goes into the blow: +25% for each.', 'Одна на сотню. Спершу ви показуєте ті дев''яносто дев''ять. 200% шкоди темрявою. У цей удар іде вся ваша Хвиля: +25% за кожну одиницю.', 'There is one in every hundred. You show them the other ninety-nine first. 200% shadow damage. All your Swell goes into the blow: +25% for each.'),
  ('Where Are You?', 'Де ви?', 'Where Are You?'),
  ('Here. No, here. This goes on for a while. 150% frost damage. The foe hits 25% softer for 3 turns.', 'Тут. Ні, тут. І так чималенько. 150% шкоди холодом. Ворог б''є на 25% слабше протягом 3 ходів.', 'Here. No, here. This goes on for a while. 150% frost damage. The foe hits 25% softer for 3 turns.'),
  ('The Lid Comes Off', 'Знімаємо кришку', 'The Lid Comes Off'),
  ('It was a good vintage. It smells of ships. 150% frost damage. Then 35% more every turn for 3 turns.', 'Добрий був рік. Пахне кораблями. 150% шкоди холодом. Потім ще 35% щоходу протягом 3 ходів.', 'It was a good vintage. It smells of ships. 150% frost damage. Then 35% more every turn for 3 turns.'),
  ('Foghorn', 'Туманний горн', 'Foghorn'),
  ('It means: here is a rock. You are holding the rock. 170% lightning damage. The foe misses its next attack.', 'Він каже: тут скеля. Скелю тримаєте ви. 170% шкоди блискавкою. Ворог пропускає наступну атаку.', 'It means: here is a rock. You are holding the rock. 170% lightning damage. The foe misses its next attack.'),
  ('Nobody Saw the Coast', 'Берега ніхто не бачив', 'Nobody Saw the Coast'),
  ('It was where it always is. That is the sad part. 200% shadow damage. The foe hits 30% softer for 3 turns. +1 Moon.', 'Він був там, де й завжди. Оце й сумно. 200% шкоди темрявою. Ворог б''є на 30% слабше протягом 3 ходів. +1 до Місяця.', 'It was where it always is. That is the sad part. 200% shadow damage. The foe hits 30% softer for 3 turns. +1 Moon.'),
  ('The Beam Comes Round', 'Промінь обертається', 'The Beam Comes Round'),
  ('It comes round every nine seconds. Nobody has ever been ready. 160% arcane damage. +50% at high tide.', 'Щодев''ять секунд. Ще ніхто не встигав приготуватися. 160% шкоди таємною магією. +50%, поки приплив.', 'It comes round every nine seconds. Nobody has ever been ready. 160% arcane damage. +50% at high tide.'),
  ('Lamp Oil', 'Лампова олія', 'Lamp Oil'),
  ('You carry it up. It comes down much faster. 150% fire damage. Then 35% more every turn for 3 turns.', 'Нагору її несете ви. Униз вона йде сама й куди швидше. 150% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'You carry it up. It comes down much faster. 150% fire damage. Then 35% more every turn for 3 turns.'),
  ('Three Short, Three Long', 'Три коротких, три довгих', 'Three Short, Three Long'),
  ('It is a signal. It means that this will hurt. 4 hits of 55% arcane.', 'Це сигнал. Він означає, що буде боляче. 4 удари по 55% таємною магією.', 'It is a signal. It means that this will hurt. 4 hits of 55% arcane.'),
  ('The Lamp Goes Out', 'Лампа гасне', 'The Lamp Goes Out'),
  ('Only for a moment. You wanted to see what it does. 200% shadow damage. The foe misses its next attack. +1 Moon.', 'Лише на мить. Вам було цікаво, що буде. 200% шкоди темрявою. Ворог пропускає наступну атаку. +1 до Місяця.', 'Only for a moment. You wanted to see what it does. 200% shadow damage. The foe misses its next attack. +1 Moon.'),
  ('Do Not Rub It', 'Тільки не терти', 'Do Not Rub It'),
  ('They rub it. Everybody rubs it. 140% poison damage. Then 40% more every turn for 3 turns.', 'Вони труть. Усі труть. 140% шкоди отрутою. Потім ще 40% щоходу протягом 3 ходів.', 'They rub it. Everybody rubs it. 140% poison damage. Then 40% more every turn for 3 turns.'),
  ('A Long Pink Arm', 'Довга рожева рука', 'A Long Pink Arm'),
  ('Whose arm it is, nobody has found out in time. 160% poison damage. You drain 25% of the damage as HP.', 'Чия то рука, ще ніхто не встиг дізнатися. 160% шкоди отрутою. Ви поглинаєте 25% шкоди як ОЗ.', 'Whose arm it is, nobody has found out in time. 160% poison damage. You drain 25% of the damage as HP.'),
  ('Soft Parade', 'М''який парад', 'Soft Parade'),
  ('Two thousand of them. They glow in time. 4 hits of 55% lightning.', 'Їх дві тисячі. Світяться в такт. 4 удари по 55% блискавкою.', 'Two thousand of them. They glow in time. 4 hits of 55% lightning.'),
  ('It Was Not a Balloon', 'То була не кулька', 'It Was Not a Balloon'),
  ('You had said so. Twice. 190% poison damage. Then 45% more every turn for 3 turns. +40% at high tide.', 'Ви ж казали. Двічі. 190% шкоди отрутою. Потім ще 45% щоходу протягом 3 ходів. +40%, поки приплив.', 'You had said so. Twice. 190% poison damage. Then 45% more every turn for 3 turns. +40% at high tide.'),
  ('Dear Friend', 'Дорогий друже', 'Dear Friend'),
  ('You read the letter aloud. The foe understands more of it than you do. 150% shadow damage. Then 35% more every turn for 3 turns.', 'Ви читаєте лист уголос. Ворог розуміє його краще за вас. 150% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'You read the letter aloud. The foe understands more of it than you do. 150% shadow damage. Then 35% more every turn for 3 turns.'),
  ('It Waves', 'Воно махає', 'It Waves'),
  ('With all of them. You wave back. 4 hits of 55%.', 'Усіма одразу. Ви махаєте у відповідь. 4 удари по 55%.', 'With all of them. You wave back. 4 hits of 55%.'),
  ('Forty Fathoms', 'Сорок сажнів', 'Forty Fathoms'),
  ('You let them have a look. They did not ask to. 170% frost damage. The foe hits 25% softer for 3 turns. +50% at high tide.', 'Ви даєте їм глянути. Вони не просили. 170% шкоди холодом. Ворог б''є на 25% слабше протягом 3 ходів. +50%, поки приплив.', 'You let them have a look. They did not ask to. 170% frost damage. The foe hits 25% softer for 3 turns. +50% at high tide.'),
  ('It Is Coming Up', 'Воно піднімається', 'It Is Coming Up'),
  ('It has bought a hat for the occasion. 210% shadow damage. +12% for each Swell you hold.', 'З такої нагоди воно купило капелюха. 210% шкоди темрявою. +12% за кожну одиницю Хвилі.', 'It has bought a hat for the occasion. 210% shadow damage. +12% for each Swell you hold.'),
  ('A Pinch of It', 'Дрібка', 'A Pinch of It'),
  ('On the tongue, over the shoulder, into the wound. In that order. You heal 18% of max HP. +1 Moon.', 'На язик, через плече, в рану. Саме так, по черзі. Ви відновлюєте 18% макс. ОЗ. +1 до Місяця.', 'On the tongue, over the shoulder, into the wound. In that order. You heal 18% of max HP. +1 Moon.'),
  ('Bathing Day', 'Купальний день', 'Bathing Day'),
  ('Everybody in. The water is dreadful. You gain a shield of 20% of max HP. It sheds your bleeding, burning and poison. +1 Swell.', 'Усі у воду. Вода жахлива. Ви отримуєте щит у 20% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту. +1 Хвилі.', 'Everybody in. The water is dreadful. You gain a shield of 20% of max HP. It sheds your bleeding, burning and poison. +1 Swell.'),
  ('Dried Out', 'Висушено', 'Dried Out'),
  ('It keeps for years that way. You did not say what does. 160% frost damage. Then 35% more every turn for 3 turns.', 'Так зберігається роками. Що саме, ви не кажете. 160% шкоди холодом. Потім ще 35% щоходу протягом 3 ходів.', 'It keeps for years that way. You did not say what does. 160% frost damage. Then 35% more every turn for 3 turns.'),
  ('Good for the Joints', 'Помагає суглобам', 'Good for the Joints'),
  ('Yours, mainly. 180% frost damage. You drain 30% of the damage as HP. +40% at high tide.', 'Здебільшого вашим. 180% шкоди холодом. Ви поглинаєте 30% шкоди як ОЗ. +40%, поки приплив.', 'Yours, mainly. 180% frost damage. You drain 30% of the damage as HP. +40% at high tide.'),
  ('The Sea Steps Back', 'Море відступає', 'The Sea Steps Back'),
  ('Much too far. It wants to show you something. The water goes out at once, whatever the tide was, and low tide starts anew. Three things lie on the beach instead of two, and you may take two of them. It costs no turn.', 'Аж надто далеко. Воно хоче вам щось показати. Вода негайно відходить, хоч би що було, і відплив починається спочатку. На березі лежать три речі, а не дві, і взяти можна дві. Не забирає ходу.', 'Much too far. It wants to show you something. The water goes out at once, whatever the tide was, and low tide starts anew. Three things lie on the beach instead of two, and you may take two of them. It costs no turn.'),
  ('Spring Tide', 'Велика вода', 'Spring Tide'),
  ('It has nothing to do with spring. It has a lot to do with you. Only with a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the Moon is new again. It costs no turn.', 'У календарі її немає. Зате є ви. Лише коли Місяць повний. 3 ходи тривають приплив і відплив водночас: усе, що ви робите, пасує до води, і щоходу на ворога падає вал на 40% вашої атаки. Потім Місяць знову молодий. Не забирає ходу.', 'It has nothing to do with spring. It has a lot to do with you. Only with a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the Moon is new again. It costs no turn.'),
  ('Shorewalker', 'Берегоброд', 'Shorewalker'),
  ('Picks up what the sea leaves', 'Підбирає, що лишило море', 'Picks up what the sea leaves'),
  ('The sea takes a lot. It also puts things back, and it never looks where.', 'Море багато забирає. А дещо повертає, і ніколи не дивиться куди.', 'The sea takes a lot. It also puts things back, and it never looks where.'),
  ('Moonherd', 'Місяцепас', 'Moonherd'),
  ('Brings the moon home', 'Приганяє місяць додому', 'Brings the moon home'),
  ('Somebody has to bring it home in the morning. It does not come by itself.', 'Хтось мусить зранку пригнати його додому. Сам він не йде.', 'Somebody has to bring it home in the morning. It does not come by itself.'),
  ('Harpooner', 'Гарпунник', 'Harpooner'),
  ('You never miss. Sometimes you hit something else.', 'Ви ніколи не хибите. Іноді влучаєте в щось інше.', 'You never miss. Sometimes you hit something else.'),
  ('Castaway', 'Робінзон', 'Castaway'),
  ('Eleven years on a rock. You had it very comfortable in the end.', 'Одинадцять років на скелі. Під кінець там було дуже затишно.', 'Eleven years on a rock. You had it very comfortable in the end.'),
  ('Crabber', 'Краболов', 'Crabber'),
  ('You and the crabs have an agreement. They read it differently.', 'У вас із крабами угода. Вони її читають інакше.', 'You and the crabs have an agreement. They read it differently.'),
  ('Smuggler', 'Перемитник', 'Smuggler'),
  ('There is nothing in the barrel. There is nothing in the second barrel either.', 'У бочці нічого немає. У другій бочці теж нічого.', 'There is nothing in the barrel. There is nothing in the second barrel either.'),
  ('Pearl Diver', 'Нирець', 'Pearl Diver'),
  ('You can hold your breath longer than most people can hold a thought.', 'Подих ви тримаєте довше, ніж інші думку.', 'You can hold your breath longer than most people can hold a thought.'),
  ('Fogkeeper', 'Туманник', 'Fogkeeper'),
  ('You keep it in jars. The big one is for Sundays.', 'Ви тримаєте його в банках. Велика на неділю.', 'You keep it in jars. The big one is for Sundays.'),
  ('Lightkeeper', 'Маячник', 'Lightkeeper'),
  ('Two hundred and twelve steps. You have never met anybody at the top, and still you say good evening.', 'Двісті дванадцять сходинок. Нагорі ще ніколи нікого не було, та ви щоразу вітаєтеся.', 'Two hundred and twelve steps. You have never met anybody at the top, and still you say good evening.'),
  ('Jellyherd', 'Медузник', 'Jellyherd'),
  ('They have no brain and no bones, and they always know where they are going. You follow.', 'У них нема ні мозку, ні кісток, а куди пливти, знають завжди. Ви йдете слідом.', 'They have no brain and no bones, and they always know where they are going. You follow.'),
  ('Deepspeaker', 'Глибинник', 'Deepspeaker'),
  ('There is something at the bottom. You write to each other.', 'На дні хтось є. Ви листуєтеся.', 'There is something at the bottom. You write to each other.'),
  ('Saltmender', 'Солезнай', 'Saltmender'),
  ('Everything heals in the sea. Some of it heals into something else.', 'У морі гоїться все. Дещо загоюється в щось інше.', 'Everything heals in the sea. Some of it heals into something else.'),
  ('Walks Like on a Deck', 'Хода, як на палубі', 'Walks Like on a Deck'),
  ('Never Quite Dry', 'Ніколи не сохне', 'Never Quite Dry'),
  ('Knows When to Duck', 'Знає, коли пригнутися', 'Knows When to Duck'),
  ('Nets Full of Other Things', 'У сітях усе, крім риби', 'Nets Full of Other Things'),
  ('Eye of the Needle', 'Голчане вушко', 'Eye of the Needle'),
  ('Strong Back, Short Temper', 'Міцна спина, коротка думка', 'Strong Back, Short Temper'),
  ('Eats Anything', 'Їсть усе', 'Eats Anything'),
  ('Shirt of Sailcloth', 'Сорочка з вітрила', 'Shirt of Sailcloth'),
  ('Hard Outside', 'Зовні твердо', 'Hard Outside'),
  ('Soft Inside', 'Усередині м''яко', 'Soft Inside'),
  ('Knows Every Cave', 'Знає кожну печеру', 'Knows Every Cave'),
  ('A Coat with Forty Pockets', 'Плащ на сорок кишень', 'A Coat with Forty Pockets'),
  ('Eyes Open Under Water', 'Очі розплющені й під водою', 'Eyes Open Under Water'),
  ('Shining Things', 'Усе, що блищить', 'Shining Things'),
  ('Walks Around Corners', 'Обходить кути', 'Walks Around Corners'),
  ('Speaks Quietly', 'Говорить тихо', 'Speaks Quietly'),
  ('Never Sleeps Before Dawn', 'Не спить до світанку', 'Never Sleeps Before Dawn'),
  ('Polished Glass', 'Протерте скло', 'Polished Glass'),
  ('No Bones About It', 'Без жодної кісточки', 'No Bones About It'),
  ('Drinks Through the Skin', 'П''є крізь шкіру', 'Drinks Through the Skin'),
  ('Reads Between the Bubbles', 'Читає між бульбашками', 'Reads Between the Bubbles'),
  ('Pressure in the Ears', 'Закладає вуха', 'Pressure in the Ears'),
  ('White Hands', 'Білі руки', 'White Hands'),
  ('Nothing Goes Bad', 'Ніщо не псується', 'Nothing Goes Bad'),
  ('Both Eyes on the Sand', 'Очі в пісок', 'Both Eyes on the Sand'),
  ('You have not seen the sky for a week. It was probably still there.', 'Неба ви не бачили тиждень. Мабуть, воно на місці.', 'You have not seen the sky for a week. It was probably still there.'),
  ('A Good Arm', 'Влучна рука', 'A Good Arm'),
  ('Everything is a stone if you are quick enough.', 'Усе на світі камінь, якщо швидко кинути.', 'Everything is a stone if you are quick enough.'),
  ('It Goes with the Other One', 'Пасує до тієї другої', 'It Goes with the Other One'),
  ('Nobody has seen the other one. You are sure of it.', 'Тієї другої ніхто не бачив. Але ви певні.', 'Nobody has seen the other one. You are sure of it.'),
  ('Something That Wants to Go Back', 'Те, що хоче назад', 'Something That Wants to Go Back'),
  ('It is in your left pocket. It pulls to the south.', 'Воно в лівій кишені. Тягне на південь.', 'It is in your left pocket. It pulls to the south.'),
  ('A Longer Line', 'Довша линва', 'A Longer Line'),
  ('A Sharper Hook', 'Гостріший гак', 'A Sharper Hook'),
  ('Notches on the Shaft', 'Зарубки на держаку', 'Notches on the Shaft'),
  ('One of them is for a door. It moved.', 'Одна з них за двері. Вони ворухнулися.', 'One of them is for a door. It moved.'),
  ('The One That Did Not Get Away', 'Та, що не втекла', 'The One That Did Not Get Away'),
  ('It Was This Big', 'Отака завбільшки', 'It Was This Big'),
  ('You need longer arms to tell it properly.', 'Щоб показати як слід, бракує рук.', 'You need longer arms to tell it properly.'),
  ('The End of the Line', 'Кінець линви', 'The End of the Line'),
  ('Something is holding the other end. It is polite about it.', 'Хтось тримає другий кінець. Дуже чемно.', 'Something is holding the other end. It is polite about it.'),
  ('Good Neighbour', 'Добрий сусід', 'Good Neighbour'),
  ('No Neighbours', 'Без сусідів', 'No Neighbours'),
  ('Days on the Rock', 'Дні на скелі', 'Days on the Rock'),
  ('You go back there sometimes. To rest from people.', 'Іноді ви туди повертаєтеся. Відпочити від людей.', 'You go back there sometimes. To rest from people.'),
  ('King of a Small Island', 'Король малого острова', 'King of a Small Island'),
  ('The Goat Remembers You', 'Коза вас пам''ятає', 'The Goat Remembers You'),
  ('It was a hard goodbye. The goat was quite cheerful.', 'Прощатися було важко. Коза, щоправда, раділа.', 'It was a hard goodbye. The goat was quite cheerful.'),
  ('Message in a Bottle', 'Лист у пляшці', 'Message in a Bottle'),
  ('You threw it in years ago. It says: do not come, it is lovely.', 'Ви кинули його ще тоді. Там написано: не приїздіть, тут чудово.', 'You threw it in years ago. It says: do not come, it is lovely.'),
  ('Two Big Claws', 'Дві великі клешні', 'Two Big Claws'),
  ('Eight Small Legs', 'Вісім малих ніг', 'Eight Small Legs'),
  ('Shells Outgrown', 'Тісні панцирі', 'Shells Outgrown'),
  ('You keep them all. The small one has a curtain.', 'Ви зберігаєте всі. На найменшому навіть завіска.', 'You keep them all. The small one has a curtain.'),
  ('Nobody Moves House Like You', 'Ніхто так не переїздить', 'Nobody Moves House Like You'),
  ('An Old Score with a Lobster', 'Рахунки з омаром', 'An Old Score with a Lobster'),
  ('It was about a rock. It is still about the rock.', 'Ішлося про камінь. І досі про нього.', 'It was about a rock. It is still about the rock.'),
  ('The Big One Under the Pier', 'Той великий під пірсом', 'The Big One Under the Pier'),
  ('It has a name. The harbour does not say it after dark.', 'Він має ім''я. У порту його не кажуть потемки.', 'It has a name. The harbour does not say it after dark.'),
  ('Deep Pockets', 'Глибокі кишені', 'Deep Pockets'),
  ('Quick Hands', 'Меткі пальці', 'Quick Hands'),
  ('Nights Without a Moon', 'Ночі без місяця', 'Nights Without a Moon'),
  ('You asked it to stay away. It owed you something.', 'Ви просили його не виходити. Він був вам винен.', 'You asked it to stay away. It owed you something.'),
  ('Fell off a Ship', 'Випало з корабля', 'Fell off a Ship'),
  ('The Tunnel Under the Church', 'Хід під церквою', 'The Tunnel Under the Church'),
  ('The priest knows. The priest likes the brandy.', 'Священник знає. Священникові смакує бренді.', 'The priest knows. The priest likes the brandy.'),
  ('Everybody''s Cousin', 'Усім кузен', 'Everybody''s Cousin'),
  ('You have eleven surnames. Three of them are wanted.', 'У вас одинадцять прізвищ. Три з них у розшуку.', 'You have eleven surnames. Three of them are wanted.'),
  ('Deeper', 'Глибше', 'Deeper'),
  ('Longer', 'Довше', 'Longer'),
  ('Pearls on a String', 'Перли на нитці', 'Pearls on a String'),
  ('One is not a pearl. You have not told the others.', 'Одна з них не перлина. Іншим ви не кажете.', 'One is not a pearl. You have not told the others.'),
  ('Where the Light Stops', 'Де кінчається світло', 'Where the Light Stops'),
  ('Something Smiled Back', 'Щось усміхнулося у відповідь', 'Something Smiled Back'),
  ('It had very good teeth. You came up slowly, as one should.', 'Зуби були чудові. Випливали ви повільно, як і годиться.', 'It had very good teeth. You came up slowly, as one should.'),
  ('The Bottom of It', 'На самому дні', 'The Bottom of It'),
  ('There is a chair. Somebody had been waiting a while.', 'Там стоїть стілець. Хтось довго чекав.', 'There is a chair. Somebody had been waiting a while.'),
  ('Half Full Already', 'Уже наполовину', 'Half Full Already'),
  ('You began last week. It was a quiet week.', 'Ви почали ще минулого тижня. Тиждень був спокійний.', 'You began last week. It was a quiet week.'),
  ('A Long Night', 'Довга ніч', 'A Long Night'),
  ('Nobody has complained. They were asleep.', 'Ніхто не скаржився. Усі спали.', 'Nobody has complained. They were asleep.'),
  ('Two Shadows', 'Дві тіні', 'Two Shadows'),
  ('One of them is yours. You take turns.', 'Одна з них ваша. Ви чергуєтеся.', 'One of them is yours. You take turns.'),
  ('It Bites', 'Кусається', 'It Bites'),
  ('Only when it is thin. That is when you have to feed it.', 'Лише коли тонкий. Саме тоді його й треба годувати.', 'Only when it is thin. That is when you have to feed it.'),
  ('Thick Fog', 'Густий туман', 'Thick Fog'),
  ('Thin Fog', 'Рідкий туман', 'Thin Fog'),
  ('Ships That Asked the Way', 'Кораблі, що питали дорогу', 'Ships That Asked the Way'),
  ('You told them the truth. Slowly, and with pauses.', 'Ви казали правду. Повільно й з паузами.', 'You told them the truth. Slowly, and with pauses.'),
  ('White on Every Side', 'Біло з усіх боків', 'White on Every Side'),
  ('A Bell with No Buoy', 'Дзвін без буя', 'A Bell with No Buoy'),
  ('You have looked for the buoy. The bell has looked for you.', 'Буй ви шукали. А дзвін шукав вас.', 'You have looked for the buoy. The bell has looked for you.'),
  ('The Morning It Did Not Lift', 'Ранок, коли він не розвіявся', 'The Morning It Did Not Lift'),
  ('People got used to it. They are nicer to each other now.', 'Люди звикли. І стали одне до одного чемніші.', 'People got used to it. They are nicer to each other now.'),
  ('Clear Light', 'Ясне світло', 'Clear Light'),
  ('Red Light', 'Червоне світло', 'Red Light'),
  ('Nights on Duty', 'Нічні чергування', 'Nights on Duty'),
  ('The logbook says: nothing. Every night, in a different hand.', 'У журналі: нічого. Щоночі іншим почерком.', 'The logbook says: nothing. Every night, in a different hand.'),
  ('Two Hundred and Thirteen', 'Двісті тринадцять', 'Two Hundred and Thirteen'),
  ('A Moth the Size of a Cat', 'Метелик завбільшки з кота', 'A Moth the Size of a Cat'),
  ('You have given it a name and a chair.', 'Він має ім''я і стілець.', 'You have given it a name and a chair.'),
  ('The Last Lamp on the Coast', 'Останній вогонь на березі', 'The Last Lamp on the Coast'),
  ('The ships are gone. You leave it on for the moon.', 'Кораблів уже нема. Ви світите місяцеві.', 'The ships are gone. You leave it on for the moon.'),
  ('Warm Current', 'Тепла течія', 'Warm Current'),
  ('Icy Current', 'Крижана течія', 'Icy Current'),
  ('The Herd', 'Отара', 'The Herd'),
  ('You count them every evening. It is always the wrong number.', 'Ви рахуєте їх щовечора. Число завжди не те.', 'You count them every evening. It is always the wrong number.'),
  ('See-Through', 'Наскрізь', 'See-Through'),
  ('Older Than Fish', 'Старші за рибу', 'Older Than Fish'),
  ('They mention it whenever they can.', 'І згадують про це за кожної нагоди.', 'They mention it whenever they can.'),
  ('One of Them Glows Back', 'Одна світить у відповідь', 'One of Them Glows Back'),
  ('You have been practising. It was three short, one long.', 'Ви довго вчилися. Три коротких, один довгий.', 'You have been practising. It was three short, one long.'),
  ('A Reply', 'Відповідь', 'A Reply'),
  ('No Reply', 'Без відповіді', 'No Reply'),
  ('Letters Sent', 'Надіслані листи', 'Letters Sent'),
  ('It answers all of them. In one letter, once a year, in the dark.', 'Воно відповідає на всі. Одним листом, раз на рік, потемки.', 'It answers all of them. In one letter, once a year, in the dark.'),
  ('Best Regards from Below', 'Вітання знизу', 'Best Regards from Below'),
  ('You Have Seen Its Handwriting', 'Ви бачили його почерк', 'You Have Seen Its Handwriting'),
  ('It is lovely. It goes on for miles.', 'Чудовий. І тягнеться на милі.', 'It is lovely. It goes on for miles.'),
  ('Come and Visit', 'Приїздіть у гості', 'Come and Visit'),
  ('You have packed. You unpack every morning.', 'Ви вже спакувалися. Щоранку розпаковуєтеся.', 'You have packed. You unpack every morning.'),
  ('Coarse Salt', 'Груба сіль', 'Coarse Salt'),
  ('Fine Salt', 'Дрібна сіль', 'Fine Salt'),
  ('Sacks Emptied', 'Спорожнені мішки', 'Sacks Emptied'),
  ('The sea sends you a bill for it. It is always the same sum: a little.', 'Море надсилає за це рахунок. Сума завжди та сама: трішки.', 'The sea sends you a bill for it. It is always the same sum: a little.'),
  ('The Dead Sea Was Only Tired', 'Мертве море просто втомилося', 'The Dead Sea Was Only Tired'),
  ('Tears Are the Same Stuff', 'Сльози з того самого', 'Tears Are the Same Stuff'),
  ('You have weighed them. You have weighed a lot of them.', 'Ви їх зважували. І чимало.', 'You have weighed them. You have weighed a lot of them.'),
  ('Back to the Water', 'Назад у воду', 'Back to the Water'),
  ('We all came from there. You left the door open.', 'Усі ми звідти. А двері ви лишили відчинені.', 'We all came from there. You left the door open.'),
  ('Wet, but Alive', 'Мокрі, та живі', 'Wet, but Alive'),
  ('You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'Ви б''єте у відповідь на 60% вашої атаки, і здіймається щит у 6% здоров''я.', 'You strike back for 60% of your attack, and a shield worth 6% of your health goes up.'),
  ('A Tidecaller shakes off the water, and the shaking hurts.', 'Хвилеклич обтрушується, і від цього теж боляче.', 'A Tidecaller shakes off the water, and the shaking hurts.'),
  ('Under the Wave', 'Під хвилю', 'Under the Wave'),
  ('The blow is halved, the foe is left Off balance and you recover 5% of your health.', 'Удар удвічі слабший, ворог лишається у стані «Втрата рівноваги», а ви відновлюєте 5% здоров''я.', 'The blow is halved, the foe is left Off balance and you recover 5% of your health.'),
  ('Nobody dives in the middle of a field. That is why it works.', 'Посеред поля ніхто не пірнає. Тому й діє.', 'Nobody dives in the middle of a field. That is why it works.'),
  ('Washed Ashore', 'Викинуло на берег', 'Washed Ashore'),
  ('Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров''я й відновлюєте 10% мани.', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.'),
  ('The sea has a look at this one and puts it back.', 'Море розглядає цю знахідку й кладе на місце.', 'The sea has a look at this one and puts it back.'),
  ('Wet Sand Every Morning', 'Щоранку по мокрому піску', 'Wet Sand Every Morning'),
  ('Shorewalker only. More attack.', 'Лише для Берегоброда. Більше атаки.', 'Shorewalker only. More attack.'),
  ('Counting It Every Night', 'Щоночі рахувати', 'Counting It Every Night'),
  ('Moonherd only. Stronger skills.', 'Лише для Місяцепаса. Сильніші вміння.', 'Moonherd only. Stronger skills.'),
  ('Study: Walks Like on a Deck', 'Вивчення: Хода, як на палубі', 'Study: Walks Like on a Deck'),
  ('The bonuses of the Walks Like on a Deck mastery grow while you wear it.', 'Бонуси майстерності «Хода, як на палубі» зростають, поки ви її носите.', 'The bonuses of the Walks Like on a Deck mastery grow while you wear it.'),
  ('Study: Never Quite Dry', 'Вивчення: Ніколи не сохне', 'Study: Never Quite Dry'),
  ('The bonuses of the Never Quite Dry mastery grow while you wear it.', 'Бонуси майстерності «Ніколи не сохне» зростають, поки ви її носите.', 'The bonuses of the Never Quite Dry mastery grow while you wear it.'),
  ('Study: Knows When to Duck', 'Вивчення: Знає, коли пригнутися', 'Study: Knows When to Duck'),
  ('The bonuses of the Knows When to Duck mastery grow while you wear it.', 'Бонуси майстерності «Знає, коли пригнутися» зростають, поки ви її носите.', 'The bonuses of the Knows When to Duck mastery grow while you wear it.'),
  ('Study: Nets Full of Other Things', 'Вивчення: У сітях усе, крім риби', 'Study: Nets Full of Other Things'),
  ('The bonuses of the Nets Full of Other Things mastery grow while you wear it.', 'Бонуси майстерності «У сітях усе, крім риби» зростають, поки ви її носите.', 'The bonuses of the Nets Full of Other Things mastery grow while you wear it.'),
  ('Lives in a Helmet', 'Живе в шоломі', 'Lives in a Helmet'),
  ('Picks Up Everything', 'Підбирає все', 'Picks Up Everything'),
  ('Holds the Other End', 'Тримає другий кінець', 'Holds the Other End'),
  ('Digs for Water', 'Докопується до води', 'Digs for Water'),
  ('Three Pinches and a Bite', 'Три щипки й один кусь', 'Three Pinches and a Bite'),
  ('Brings You a Shell', 'Приносить вам мушлю', 'Brings You a Shell'),
  ('Skill, every 5 turns: brings you a shell to listen to and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить мушлю, щоб ви послухали, і зцілює вас на 10%.', 'Skill, every 5 turns: brings you a shell to listen to and heals you for 10%.'),
  ('Moved into a Bigger House', 'Переїзд у більшу хату', 'Moved into a Bigger House'),
  ('Looks at the Moon', 'Дивиться на місяць', 'Looks at the Moon'),
  ('Glows in the Dark', 'Світиться в темряві', 'Glows in the Dark'),
  ('Left, Then Right', 'Ліворуч, тоді праворуч', 'Left, Then Right'),
  ('Taps on the Glass', 'Стукає по склу', 'Taps on the Glass'),
  ('Will Not Let Go', 'Не відпустить', 'Will Not Let Go'),
  ('Rides the Wave', 'Їде на хвилі', 'Rides the Wave'),
  ('Skill, every 5 turns: comes in on a wave for 200% damage.', 'Уміння, кожні 5 ходів: прибуває на хвилі на 200% шкоди.', 'Skill, every 5 turns: comes in on a wave for 200% damage.'),
  ('The Tide Knows Its Name', 'Вода знає його ім''я', 'The Tide Knows Its Name'),
  ('Crab in a Teacup', 'Краб у чашці', 'Crab in a Teacup'),
  ('It could not find a shell. It says that it was not looking for one.', 'Мушлі не знайшлося. Краб каже, що й не шукав.', 'It could not find a shell. It says that it was not looking for one.'),
  ('The upturned boat', 'Перевернутий човен', 'The upturned boat'),
  ('An old boat with its keel to the sky, and a chimney in it. Nan Saltmarrow lives inside and still says "below deck" about the pantry.', 'Старий човен кілем догори, а в ньому димар. Нен Солонокіст живе всередині й досі каже на комору «трюм».', 'An old boat with its keel to the sky, and a chimney in it. Nan Saltmarrow lives inside and still says "below deck" about the pantry.'),
  ('Trident', 'Тризуб', 'Trident'),
  ('Two-handed: three points on a long shaft, for blows and for calling the water. It hits with your Agility and half of your Intellect. +2% critical chance. Reach 3.', 'Дворучна: три вістря на довгому держаку, і бити, і кликати воду. Б''є вашою Спритністю й половиною Інтелекту. +2% до шансу критичного удару. Досяжність 3.', 'Two-handed: three points on a long shaft, for blows and for calling the water. It hits with your Agility and half of your Intellect. +2% critical chance. Reach 3.'),
  ('Tridents', 'Тризуби', 'Tridents'),
  ('Tridents. The Weaponsmith forges them as forks and does not ask.', 'Тризуби. Зброяр кує їх як вила й не питає навіщо.', 'Tridents. The Weaponsmith forges them as forks and does not ask.'),
  ('Fisher''s Trident', 'Рибальський тризуб', 'Fisher''s Trident'),
  ('Harbour Trident', 'Портовий тризуб', 'Harbour Trident'),
  ('Barnacled Trident', 'Оброслий тризуб', 'Barnacled Trident'),
  ('Eel-Tooth Trident', 'Вугровий тризуб', 'Eel-Tooth Trident'),
  ('Coral Trident', 'Кораловий тризуб', 'Coral Trident'),
  ('Stormglass Trident', 'Штормовий тризуб', 'Stormglass Trident'),
  ('Drowned Trident', 'Утоплений тризуб', 'Drowned Trident'),
  ('Moonsilver Trident', 'Місячний тризуб', 'Moonsilver Trident'),
  ('Admiral''s Trident', 'Адміральський тризуб', 'Admiral''s Trident'),
  ('Abyssal Trident', 'Безодній тризуб', 'Abyssal Trident'),
  ('The rain runs off it at the back. That was the whole idea.', 'Дощ стікає ззаду. Оце й увесь задум.', 'The rain runs off it at the back. That was the whole idea.'),
  ('Patched Sou''wester', 'Латана зюйдвестка', 'Patched Sou''wester'),
  ('Oiled Sou''wester', 'Промащена зюйдвестка', 'Oiled Sou''wester'),
  ('Yellow Sou''wester', 'Жовта зюйдвестка', 'Yellow Sou''wester'),
  ('Salt-Stiff Sou''wester', 'Солона зюйдвестка', 'Salt-Stiff Sou''wester'),
  ('Pilot''s Sou''wester', 'Лоцманська зюйдвестка', 'Pilot''s Sou''wester'),
  ('Whaler''s Sou''wester', 'Китобійна зюйдвестка', 'Whaler''s Sou''wester'),
  ('Sealskin Sou''wester', 'Тюленяча зюйдвестка', 'Sealskin Sou''wester'),
  ('Stormproof Sou''wester', 'Штормова зюйдвестка', 'Stormproof Sou''wester'),
  ('Captain''s Sou''wester', 'Капітанська зюйдвестка', 'Captain''s Sou''wester'),
  ('Never-Wet Sou''wester', 'Суха зюйдвестка', 'Never-Wet Sou''wester'),
  ('Pitchfork of the Sea', 'Морські вила', 'Pitchfork of the Sea'),
  ('It came in with the tide and stood up in the sand by itself. You looked around. There was nobody else.', 'Прибились із припливом і самі стали сторч у піску. Ви озирнулися. Більше нікого не було.', 'It came in with the tide and stood up in the sand by itself. You looked around. There was nobody else.'),
  ('Something for the Hay', 'Дещо для сіна', 'Something for the Hay'),
  ('The farmer has asked for it back. He did not say how it got into the sea.', 'Фермер просив повернути. Як воно опинилося в морі, він не сказав.', 'The farmer has asked for it back. He did not say how it got into the sea.'),
  ('Fork for a Very Large Dish', 'Виделка до великої страви', 'Fork for a Very Large Dish'),
  ('Somebody has already set the table. It is under water.', 'Хтось уже накрив стіл. Під водою.', 'Somebody has already set the table. It is under water.'),
  ('Not for Import', 'Не ввозити', 'Not for Import'),
  ('It is written on it in four languages. The fifth one says please.', 'Так на ньому написано чотирма мовами. П''ятою: будь ласка.', 'It is written on it in four languages. The fifth one says please.'),
  ('Dry End Up', 'Сухим кінцем догори', 'Dry End Up'),
  ('That is the whole manual.', 'Оце і вся інструкція.', 'That is the whole manual.'),
  ('Kelp Rake', 'Граблі на водорості', 'Kelp Rake'),
  ('The kelp raked back.', 'Водорості загребли у відповідь.', 'The kelp raked back.'),
  ('Signed in Ink', 'Підписано чорнилом', 'Signed in Ink'),
  ('You cannot read the name. It has eight handles.', 'Імені не розібрати. Зате видно вісім розчерків.', 'You cannot read the name. It has eight handles.'),
  ('Long Conversation with an Eel', 'Довга розмова з вугром', 'Long Conversation with an Eel'),
  ('It is still warm where the eel made its point.', 'Де вугор наводив аргументи, досі тепло.', 'It is still warm where the eel made its point.'),
  ('The Spare Harpoon', 'Запасний гарпун', 'The Spare Harpoon'),
  ('The first one is in a whale. The whale is doing well.', 'Основний у киті. Кит почувається добре.', 'The first one is in a whale. The whale is doing well.'),
  ('Crab''s Opinion', 'Думка краба', 'Crab''s Opinion'),
  ('It was a strong opinion. It took two men to lift it out.', 'Це була тверда думка. Витягали її вдвох.', 'It was a strong opinion. It took two men to lift it out.'),
  ('Caught the Storm', 'Спіймана буря', 'Caught the Storm'),
  ('It was not the plan. You hold it away from your hair.', 'Такого плану не було. Тримайте подалі від волосся.', 'It was not the plan. You hold it away from your hair.'),
  ('The Sea Was Here', 'Тут було море', 'The Sea Was Here'),
  ('It says so on the shaft. All around is desert.', 'Так вирізано на держаку. А довкола пустеля.', 'It says so on the shaft. All around is desert.'),
  ('Last Fish in the World', 'Остання риба на світі', 'Last Fish in the World'),
  ('There is one more. It has asked you not to say where.', 'Є ще одна. Вона просила не казати де.', 'There is one more. It has asked you not to say where.'),
  ('A Shell That Listens', 'Мушля, що слухає', 'A Shell That Listens'),
  ('You hold it to your ear. It holds you to its own.', 'Ви прикладаєте її до вуха. Вона вас до свого.', 'You hold it to your ear. It holds you to its own.'),
  ('Wet Footprints', 'Мокрі сліди', 'Wet Footprints'),
  ('They come out of a dry wall and go on for a while. The left one is smaller.', 'Виходять із сухої стіни й тягнуться кудись далі. Лівий менший.', 'They come out of a dry wall and go on for a while. The left one is smaller.'),
  ('Low Water Mark', 'Позначка відпливу', 'Low Water Mark'),
  ('It is cut into the stone, with your initials. The water has never been that low.', 'Вирізана в камені, з вашими ініціалами. Так низько вода ще не спадала.', 'It is cut into the stone, with your initials. The water has never been that low.'),
  ('A Small Golden Fish', 'Мала золота рибка', 'A Small Golden Fish')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. The inner workings of a fight are for the server only
-- ---------------------------------------------------------------------------------------------------------------
/* A new function is open to every signed-in player until somebody closes it, and the wrappers around battle_act and pvp_do are new functions in every class since the Oathsworn.
   Whoever could call them could send in a fight that never took place. Nothing on the screen calls one of them: the game itself does, with its own rights. tests/db/locked.test.mjs keeps watch. */
do $$ declare f regprocedure; begin
  for f in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prosecdef
      and p.proargtypes::oid[] && array['public.battles'::regtype::oid, 'public.pvp_fights'::regtype::oid, 'public.party_fights'::regtype::oid] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
-- The book-keeping of a land's granary (v0.21.9) was closed to guests only.
revoke all on function public.granary_sync(text, jsonb, numeric, numeric) from public, anon, authenticated;

notify pgrst, 'reload schema';
