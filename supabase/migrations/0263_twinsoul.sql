-- v0.35.3 "The Twinsoul": the twelfth class.
--   souls    the Day and the Night share one body. Each of them has a health bar of its own, as long as the hero's; one is out and fights, the other
--            one is inside. Changing places is free, once a turn. The one inside heals a little every turn, and its bleeding, burning and poison wait
--            with it. A skill may belong to the Day (fx.soul 'd') or to the Night ('n').
--   hour     the Day hits harder, the Night takes less; whichever hour of the world it is, that one of them is twice as good at it and starts the fight.
--   fallen   when the one who is out falls, the other one stands up at once and fights alone: harder, and with half of the skills.
--   subclass Kindred: whoever rested comes out stronger (Rest), and whoever goes in leaves a shield or mana behind. Riven: the one inside counts insults
--            (Grudge) and strikes with all of them when it comes out, or breaks out by itself when it has six.
-- New keys in skills.fx: soul: 'd' | 'n', change: 1, tend: x, wake: n, chorus: x, twin: x, side: n, provoke: n.
-- New keys on the mechanic (h_state.cm): a (who is out: d | n), oh (health of the one inside), oa (afflictions that wait inside), om (health of a soul),
--   n (Rest or Grudge of the one inside), f (Rest that came out and is not used yet), cg (the turn of the last change), al (1 = alone), sd (turns side by side),
--   tm (whose hour it is), dd (what the Day adds), nn (what the Night takes off), rs (how much of a heal counts, in the ring), hg (Grudge for a blow, once a turn).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/twinsoul.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A twelfth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''oathsworn''::text%' and pg_get_constraintdef(oid) not like '%''twinsoul''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''oathsworn''::text', '''oathsworn''::text, ''twinsoul''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', 's.fx ? ''sworn'' then', '(s.fx ? ''sworn'' or s.fx ? ''side'') then');
select pg_temp.patch('public.skill_tags(public.skills)', 'when s.crit or s.buff_k in (''crit'', ''atk'')', 'when s.crit or s.buff_k in (''crit'', ''atk'') or s.fx ?| array[''side'', ''provoke'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('kindred', 'twinsoul', 'Kindred', 'Two as one', 'You share the body like a good coat. Whoever has rested comes back stronger, and whoever goes in leaves something warm behind.', '{"hp_pct":0.06,"heal_pow":0.12,"dmg_pct":0.04}', 23),
('riven', 'twinsoul', 'Riven', 'Two at odds', 'One body, and two people who want it. The one inside counts every insult, and when the door opens, it opens hard.', '{"dmg_pct":0.1,"crit":0.03,"tenacity":0.04}', 24)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('lamplighter', 'twinsoul', 'Lamplighter', 'You go down the street before dark and light them all. It is a long street. You have never seen the end of it.', 1, 'kindred'),
('gardener', 'twinsoul', 'Gardener', 'Things grow under your hands, and at night somebody waters them. The two of you have never met.', 2, 'kindred'),
('gobetween', 'twinsoul', 'Go-Between', 'You live in the ten minutes when nobody can say if it is day or night. It is crowded in there.', 3, 'kindred'),
('nightporter', 'twinsoul', 'Night Porter', 'Somebody has to stay up. You have a bell, a stick and a long list of noises that are nothing.', 4, 'kindred'),
('dreamer', 'twinsoul', 'Dreamer', 'While one of you fights, the other one dreams about it. In the dream it usually goes better.', 5, 'kindred'),
('firebrand', 'twinsoul', 'Firebrand', 'You say it out loud, and you say it first. Somebody else wakes up in what happens next.', 1, 'riven'),
('rival', 'twinsoul', 'Rival', 'Everything is a contest. You have never lost one. Neither has the other one.', 2, 'riven'),
('quarreller', 'twinsoul', 'Quarreller', 'You change places four times in one sentence. The foe keeps answering the wrong one.', 3, 'riven'),
('cutthroat', 'twinsoul', 'Cutthroat', 'By day you shake hands and ask about the children. Then it gets dark.', 4, 'riven'),
('lodger', 'twinsoul', 'Lodger', 'You only came for one night. That was years ago. You have changed the locks.', 5, 'riven')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (60)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('four_hands', 'twinsoul', 'Four Hands', 'You only have two. It feels like more. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('good_morning', 'twinsoul', 'Good Morning', 'You mean it. It is also very bright. Only the Day can do it. 160% fire damage.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d"}'),
('cold_side_of_the_bed', 'twinsoul', 'Cold Side of the Bed', 'Somebody was lying there a minute ago. You do not ask who. Only the Night can do it. 140% frost damage. The foe hits 20% softer for 3 turns.', 10, 6, 10, 'class', null, 'physical', 20, 597, false, 1.4, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"soul":"n"}'),
('now_you', 'twinsoul', 'Now You', 'You say it at the same time. You gain a shield of 18% of max HP. Then you change places.', 15, 6, 15, 'class', null, 'support', 24, 1142, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.18, 1, 'arcane', null, false, null, 0, 0, null, '{"change":1}'),
('broad_daylight', 'twinsoul', 'Broad Daylight', 'Everybody saw it. Nobody will say so. Only the Day can do it. 170% fire damage. Then 35% more every turn for 3 turns.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d"}'),
('lights_out', 'twinsoul', 'Lights Out', 'The lamp was your idea. So was this. Only the Night can do it. 200% shadow damage. The foe misses its next attack.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"soul":"n"}'),
('breakfast_in_bed', 'twinsoul', 'Breakfast in Bed', 'You carry it up yourself. There is nobody else to carry it, and nobody else to eat it. Only the Day can do it. You heal 24% of max HP. The one inside heals 15% too. It sheds your bleeding, burning and poison.', 38, 9, 38, 'class', null, 'support', 45, 5055, true, 0, 1, false, false, 0.24, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"soul":"d","tend":0.15,"cleanse":1}'),
('what_you_did_yesterday', 'twinsoul', 'What You Did Yesterday', 'You do not remember. It is all written down, in your own hand. Only the Night can do it. 210% shadow damage. +14% for each Rest or Grudge of the one inside.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"soul":"n","chorus":0.14}'),
('two_against_one', 'twinsoul', 'Two Against One', 'It did look like a fair fight. 200% damage. The other one strikes too, for 100% of your attack.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"twin":1}'),
('noon_at_midnight', 'twinsoul', 'Noon at Midnight', 'For one minute you stand in the same place. Nobody should look. 230% arcane damage. The other one strikes too, for 140% of your attack. +2 Rest or Grudge for the one inside.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"twin":1.4,"wake":2}'),
('left_you_some', 'twinsoul', 'Left You Some', 'It is the good half. Only the Day can do it. You heal 14% of max HP. The one inside heals 14% too.', 10, 6, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'kindred', '{"soul":"d","tend":0.14}'),
('hold_my_coat', 'twinsoul', 'Hold My Coat', 'It only takes a moment. The foe waits politely. 170% damage. Then you change places.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'kindred', '{"change":1}'),
('walking_you_home', 'twinsoul', 'Walking You Home', 'It is the same home. You still like to be asked. Only the Night can do it. 160% frost damage. You gain a shield of 12% of max HP.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.12, 1, 'frost', null, false, null, 0, 0, 'kindred', '{"soul":"n"}'),
('the_same_dream', 'twinsoul', 'The Same Dream', 'You compare it in the morning. There is a goose in both. 150% arcane damage. +16% for each Rest of the one inside.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'kindred', '{"chorus":0.16}'),
('red_morning', 'twinsoul', 'Red Morning', 'You did not sleep well. Somebody made sure of it. Only the Day can do it. 160% fire damage. Then 30% more every turn for 3 turns.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, 'riven', '{"soul":"d"}'),
('get_out_of_the_way', 'twinsoul', 'Get Out of the Way', 'You push. You are also the one who falls over. 150% damage. Then you change places.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'riven', '{"change":1}'),
('left_the_plate', 'twinsoul', 'Left the Plate', 'You ate in the dark and did not wash up. It will be noticed. Only the Night can do it. You heal 15% of max HP. +2 Grudge for the one inside.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'riven', '{"soul":"n","wake":2}'),
('elbow_from_inside', 'twinsoul', 'Elbow from Inside', 'You were not going to hit that hard. You had help. 140% damage. +16% for each Grudge of the one inside.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'riven', '{"chorus":0.16}'),
('long_match', null, 'Long Match', 'It has to reach. Only the Day can do it. 160% fire damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'lamplighter', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d"}'),
('a_light_in_the_window', null, 'A Light in the Window', 'Somebody is still up. You wave. Only the Day can do it. The one inside heals 10% too. You hit 20% harder for 3 turns.', 26, 6, 126, 'subclass', 'lamplighter', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.2, 3, null, '{"soul":"d","tend":0.1}'),
('moths', null, 'Moths', 'You did not call them. You only held the lamp. Only the Night can do it. 4 hits of 60% arcane.', 33, 7, 133, 'subclass', 'lamplighter', 'physical', 46, 4034, false, 0.6, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"soul":"n"}'),
('the_whole_street', null, 'The Whole Street', 'One after another, all the way down. 220% fire damage. Then 45% more every turn for 4 turns.', 40, 9, 140, 'subclass', 'lamplighter', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 4, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{}'),
('dirt_under_the_nails', null, 'Dirt Under the Nails', 'You could wash them. It would not help. Only the Day can do it. You heal 18% of max HP. It sheds your bleeding, burning and poison.', 20, 5, 120, 'subclass', 'gardener', 'support', 22, 1810, false, 0, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"soul":"d","cleanse":1}'),
('pruning', null, 'Pruning', 'It grows back better. Most things do. Only the Day can do it. 180% damage. You drain 35% of the damage as HP.', 26, 6, 126, 'subclass', 'gardener', 'physical', 34, 2755, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 1, 'physical', null, false, null, 0, 0, null, '{"soul":"d"}'),
('night_dew', null, 'Night Dew', 'Nobody sees who does it. The roses know. Only the Night can do it. You heal 12% of max HP. The one inside heals 16% too. You gain a shield of 12% of max HP.', 33, 7, 133, 'subclass', 'gardener', 'support', 46, 4034, false, 0, 1, false, false, 0.12, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.12, 1, 'frost', null, false, null, 0, 0, null, '{"soul":"n","tend":0.16}'),
('all_in_bloom', null, 'All in Bloom', 'One night, and nobody planted half of it. 220% arcane damage. +12% for each Rest of the one inside. You heal 18% of max HP.', 40, 9, 140, 'subclass', 'gardener', 'physical', 65, 5488, true, 2.2, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"chorus":0.12}'),
('shift_change', null, 'Shift Change', 'One hat, two people, no words. 140% damage. The other one strikes too, for 70% of your attack.', 20, 5, 120, 'subclass', 'gobetween', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"twin":0.7}'),
('meet_me_halfway', null, 'Meet Me Halfway', 'You both came early. 190% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.', 26, 6, 126, 'subclass', 'gobetween', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"change":1}'),
('ten_minutes', null, 'Ten Minutes', 'It is enough, if nobody talks. You get +12% critical hit chance for 3 turns. +2 Rest for the one inside.', 33, 7, 133, 'subclass', 'gobetween', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.12, 3, null, '{"wake":2}'),
('neither_day_nor_night', null, 'Neither Day nor Night', 'The cocks do not know what to do about it. 210% arcane damage. The other one strikes too, for 130% of your attack.', 40, 9, 140, 'subclass', 'gobetween', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"twin":1.3}'),
('all_is_well', null, 'All Is Well', 'You shout it every hour. It helps you, too. Only the Night can do it. You gain a shield of 20% of max HP. You get +12% to every resistance for 3 turns.', 20, 5, 120, 'subclass', 'nightporter', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'frost', null, false, 'ward', 0.12, 3, null, '{"soul":"n"}'),
('the_bell_and_the_stick', null, 'The Bell and the Stick', 'First the bell. It is only fair. Only the Night can do it. 160% damage. The foe misses its next attack.', 26, 6, 126, 'subclass', 'nightporter', 'physical', 34, 2755, false, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"soul":"n"}'),
('day_shift', null, 'Day Shift', 'You sign the book. The page is still warm. Only the Day can do it. 200% fire damage. +10% for each Rest of the one inside.', 33, 7, 133, 'subclass', 'nightporter', 'physical', 46, 4034, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d","chorus":0.1}'),
('not_on_my_watch', null, 'Not on My Watch', 'It is always somebody''s watch. Only the Night can do it. 210% frost damage. The foe hits 20% softer for 3 turns. You gain a shield of 24% of max HP.', 40, 9, 140, 'subclass', 'nightporter', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0.24, 2, 'frost', null, false, null, 0, 0, null, '{"soul":"n"}'),
('counting_sheep', null, 'Counting Sheep', 'One of them has teeth. Only the Night can do it. 150% arcane damage. The foe misses its next attack.', 20, 5, 120, 'subclass', 'dreamer', 'physical', 22, 1810, false, 1.5, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"soul":"n"}'),
('falling', null, 'Falling', 'You wake up just before the ground. It does not. Only the Night can do it. 190% frost damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'dreamer', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"soul":"n"}'),
('nap_in_the_sun', null, 'Nap in the Sun', 'Five minutes. The cat joins you. Only the Day can do it. You heal 12% of max HP. You recover 6% of mana. +3 Rest for the one inside.', 33, 7, 133, 'subclass', 'dreamer', 'support', 46, 4034, false, 0, 1, false, false, 0.12, 0.06, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d","wake":3}'),
('the_same_room_again', null, 'The Same Room Again', 'The door is where it always is. You never get to it. 200% arcane damage. +24% for each Rest of the one inside.', 40, 9, 140, 'subclass', 'dreamer', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"chorus":0.24}'),
('loud_and_clear', null, 'Loud and Clear', 'The birds left. You had more to say. Only the Day can do it. 190% fire damage.', 20, 5, 120, 'subclass', 'firebrand', 'physical', 22, 1810, false, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d"}'),
('shirt_on_fire', null, 'Shirt on Fire', 'It is not your shirt. It is not only your shirt. Only the Day can do it. 180% fire damage. It costs you 5% of your max HP. Then 50% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'firebrand', 'physical', 34, 2755, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d","hp_cost":0.05}'),
('bucket_of_water', null, 'Bucket of Water', 'It was meant for you. Only the Night can do it. 180% frost damage. The foe hits 20% softer for 2 turns. Then you change places.', 33, 7, 133, 'subclass', 'firebrand', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"soul":"n","change":1}'),
('burn_the_bridge', null, 'Burn the Bridge', 'You were still on it. Only the Day can do it. 230% fire damage. +20% for each Grudge of the one inside.', 40, 9, 140, 'subclass', 'firebrand', 'physical', 65, 5488, true, 2.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"soul":"d","chorus":0.2}'),
('race_you', null, 'Race You', 'There is one pair of legs. It is close every time. Only the Day can do it. 2 hits of 95%.', 20, 5, 120, 'subclass', 'rival', 'physical', 22, 1810, false, 0.95, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"soul":"d"}'),
('watch_this', null, 'Watch This', 'Nobody asked. You show it anyway. Only the Day can do it. You get +14% critical hit chance for 3 turns. +2 Grudge for the one inside.', 26, 6, 126, 'subclass', 'rival', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'crit', 0.14, 3, null, '{"soul":"d","wake":2}'),
('i_did_it_better', null, 'I Did It Better', 'You do it again, in the dark, with one hand. Only the Night can do it. 200% shadow damage. The foe hits 20% softer for 2 turns.', 33, 7, 133, 'subclass', 'rival', 'physical', 46, 4034, false, 2, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"soul":"n"}'),
('sore_winner', null, 'Sore Winner', 'You bow. It takes longer than the fight did. Only the Day can do it. 220% damage. 340% on a foe under 35% HP. +10% for each Grudge of the one inside.', 40, 9, 140, 'subclass', 'rival', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0.35, 3.4, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"soul":"d","chorus":0.1}'),
('i_was_talking', null, 'I Was Talking', 'So was I. 150% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.', 20, 5, 120, 'subclass', 'quarreller', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"change":1}'),
('give_it_back', null, 'Give It Back', 'You pull it from both ends. It is a sword. 3 hits of 80%.', 26, 6, 126, 'subclass', 'quarreller', 'physical', 34, 2755, false, 0.8, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('that_old_story', null, 'That Old Story', 'It was nine years ago and it was only soup. You hit 20% harder for 3 turns. +3 Grudge for the one inside.', 33, 7, 133, 'subclass', 'quarreller', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'atk', 0.2, 3, null, '{"wake":3}'),
('who_started_it', null, 'Who Started It', 'You both point. 210% arcane damage. +16% for each Grudge of the one inside. Then you change places.', 40, 9, 140, 'subclass', 'quarreller', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"chorus":0.16,"change":1}'),
('a_thin_smile', null, 'A Thin Smile', 'It is not on your face. Only the Night can do it. 160% damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'cutthroat', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"soul":"n"}'),
('behind_the_door', null, 'Behind the Door', 'You had been standing there since supper. Only the Night can do it. 200% shadow damage. Ignores resistances.', 26, 6, 126, 'subclass', 'cutthroat', 'physical', 34, 2755, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"soul":"n","pierce":1}'),
('forty_witnesses', null, 'Forty Witnesses', 'You were at the market all day. You were charming. Only the Day can do it. You gain a shield of 16% of max HP. You get +10% to every resistance for 3 turns. +2 Grudge for the one inside.', 33, 7, 133, 'subclass', 'cutthroat', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.16, 1, 'fire', null, false, 'ward', 0.1, 3, null, '{"soul":"d","wake":2}'),
('nobody_heard_a_thing', null, 'Nobody Heard a Thing', 'You ask around in the morning. You are very worried. Only the Night can do it. 210% shadow damage. 330% on a foe under 40% HP. +10% for each Grudge of the one inside.', 40, 9, 140, 'subclass', 'cutthroat', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0.4, 3.3, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"soul":"n","chorus":0.1}'),
('borrowed_spoon', null, 'Borrowed Spoon', 'You will give it back. You say so every time. Only the Night can do it. 170% shadow damage. You drain 50% of the damage as HP.', 20, 5, 120, 'subclass', 'lodger', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"soul":"n"}'),
('rent_is_due', null, 'Rent Is Due', 'Not yours. Only the Night can do it. 190% damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'lodger', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"soul":"n"}'),
('good_neighbours', null, 'Good Neighbours', 'You left soup by the door. You do not ask who ate it. Only the Day can do it. You heal 10% of max HP. The one inside heals 16% too. +1 Grudge for the one inside.', 33, 7, 133, 'subclass', 'lodger', 'support', 46, 4034, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"soul":"d","tend":0.16,"wake":1}'),
('the_locks_are_changed', null, 'The Locks Are Changed', 'It knocks. It lives here. You are not sure it does. Only the Night can do it. 220% shadow damage. +12% for each Grudge of the one inside. You drain 40% of the damage as HP.', 40, 9, 140, 'subclass', 'lodger', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.4, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"soul":"n","chorus":0.12}'),
('side_by_side', 'twinsoul', 'Side by Side', 'There is not much room. You manage. For this turn and the next both of you are out: every skill is open, the damage you take is shared, and after each of your blows the other one strikes too, for 40% of your attack. It takes both of you on your feet, no mana and no turn.', 10, 8, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'kindred', '{"side":2}'),
('say_that_again', 'twinsoul', 'Say That Again', 'You heard it the first time. You say something the other one will not forgive: +3 Grudge at once. It costs you 6% of your max HP, no mana and no turn.', 10, 3, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, 'riven', '{"provoke":3,"hp_cost":0.06}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_both_good_hands', 'twinsoul', null, 'Both Good Hands', '{"atk_pct":0.12,"skill_pct":0.1}', 0),
('m_eats_for_two', 'twinsoul', null, 'Eats for Two', '{"hp_pct":0.15,"regen":0.01}', 1),
('m_sleeps_for_nobody', 'twinsoul', null, 'Sleeps for Nobody', '{"crit":0.06,"crit_dmg":0.3,"hp_pct":-0.06}', 2),
('m_two_purses', 'twinsoul', null, 'Two Purses', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_soot_on_the_cuffs', 'twinsoul', 'lamplighter', 'Soot on the Cuffs', '{"skill_pct":0.12,"dmg_fire":0.1}', 4),
('m_knows_every_door', 'twinsoul', 'lamplighter', 'Knows Every Door', '{"atk_pct":0.08,"crit":0.03}', 5),
('m_patient_hands', 'twinsoul', 'gardener', 'Patient Hands', '{"heal_power":0.2,"hp_pct":0.06}', 6),
('m_straw_hat', 'twinsoul', 'gardener', 'Straw Hat', '{"hp_pct":0.12,"regen":0.01}', 7),
('m_two_watches', 'twinsoul', 'gobetween', 'Two Watches', '{"double_strike":0.06,"crit":0.03}', 8),
('m_reads_lips', 'twinsoul', 'gobetween', 'Reads Lips', '{"skill_pct":0.1,"atk_pct":0.05}', 9),
('m_thick_socks', 'twinsoul', 'nightporter', 'Thick Socks', '{"def_pct":0.12,"hp_pct":0.06}', 10),
('m_knows_the_third_stair', 'twinsoul', 'nightporter', 'Knows the Third Stair', '{"res_all":0.06,"tenacity":0.1}', 11),
('m_sleeps_anywhere', 'twinsoul', 'dreamer', 'Sleeps Anywhere', '{"mana_pct":0.2,"skill_pct":0.08}', 12),
('m_pencil_by_the_pillow', 'twinsoul', 'dreamer', 'Pencil by the Pillow', '{"skill_pct":0.12,"res_all":0.04}', 13),
('m_hoarse_by_noon', 'twinsoul', 'firebrand', 'Hoarse by Noon', '{"atk_pct":0.12,"crit_dmg":0.08}', 14),
('m_no_eyebrows', 'twinsoul', 'firebrand', 'No Eyebrows', '{"crit_dmg":0.25,"dmg_fire":0.1}', 15),
('m_trophy_shelf', 'twinsoul', 'rival', 'Trophy Shelf', '{"crit":0.05,"atk_pct":0.05}', 16),
('m_double_or_nothing', 'twinsoul', 'rival', 'Double or Nothing', '{"crit_dmg":0.25,"crit":0.02}', 17),
('m_talks_over_itself', 'twinsoul', 'quarreller', 'Talks Over Itself', '{"double_strike":0.06,"atk_pct":0.05}', 18),
('m_never_forgets_soup', 'twinsoul', 'quarreller', 'Never Forgets Soup', '{"crit_dmg":0.2,"skill_pct":0.06}', 19),
('m_soft_shoes', 'twinsoul', 'cutthroat', 'Soft Shoes', '{"pen":0.05,"dodge":0.03}', 20),
('m_clean_cuffs', 'twinsoul', 'cutthroat', 'Clean Cuffs', '{"crit":0.05,"dmg_shadow":0.08}', 21),
('m_eats_from_your_plate', 'twinsoul', 'lodger', 'Eats from Your Plate', '{"lifesteal":0.03,"hp_pct":0.06}', 22),
('m_keeps_the_curtains_shut', 'twinsoul', 'lodger', 'Keeps the Curtains Shut', '{"weaken":0.08,"res_all":0.04}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_kindred_root', null, 1, 0, 'Kindred', 'You share the body like a good coat. Whoever has rested comes back stronger, and whoever goes in leaves something warm behind.', 'multi', 0, 1, 'branch', 'Kindred', 'start', 0, 905, '{}', null, 10, null, 'kindred', '{}', null, null, null, null, null, null),
('b_kindred_t1', null, 1, 1, 'Kindred', null, 'multi', 0, 1, 'branch', 'Kindred', 'minor', 0, 745, '{b_kindred_root}', null, 10, null, 'kindred', '{"hp_pct":0.03}', null, null, null, null, null, null),
('b_kindred_t2', null, 1, 2, 'Both Good Hands', null, 'multi', 0, 1, 'branch', 'Kindred', 'notable', 0, 625, '{b_kindred_t1}', null, 10, null, 'kindred', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_both_good_hands', null, null, null, null, null),
('b_kindred_fork_a', null, 1, 3, 'Warm Pillow', 'Somebody was here a moment ago.', 'multi', 0, 1, 'branch', 'Kindred', 'fork', -33, 475, '{b_kindred_t2}', null, 12, null, 'kindred', '{"soul:rest":0.015}', null, null, null, null, 'b_kindred_fork', null),
('b_kindred_fork_b', null, 1, 4, 'Early Riser', 'Up before the body is.', 'multi', 0, 1, 'branch', 'Kindred', 'fork', 33, 475, '{b_kindred_t2}', null, 12, null, 'kindred', '{"soul:fresh":0.3}', null, null, null, null, 'b_kindred_fork', null),
('b_kindred_fork', null, 1, 5, 'Kindred', null, 'multi', 0, 1, 'branch', 'Kindred', 'minor', 0, 335, '{b_kindred_t2,b_kindred_fork_a,b_kindred_fork_b}', null, 10, null, 'kindred', '{"res_all":0.02,"hp_pct":0.04}', null, null, null, null, null, null),
('b_kindred_m_eats_for_two', null, 1, 6, 'Eats for Two', null, 'multi', 0, 1, 'branch', 'Kindred', 'notable', -350, 635, '{b_kindred_t1}', null, 10, null, 'kindred', '{"hp_pct":0.075,"regen":0.005}', 'm_eats_for_two', null, null, null, null, null),
('b_kindred_m_sleeps_for_nobody', null, 1, 7, 'Sleeps for Nobody', null, 'multi', 0, 1, 'branch', 'Kindred', 'curse', 355, 530, '{b_kindred_t2}', null, 15, null, 'kindred', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_sleeps_for_nobody', null, null, null, null, null),
('b_kindred_m_two_purses', null, 1, 8, 'Two Purses', null, 'multi', 0, 1, 'branch', 'Kindred', 'notable', -355, 390, '{b_kindred_t2}', null, 25, null, 'kindred', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_two_purses', null, null, null, null, null),
('b_kindred_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Kindred', 'graft', 350, 370, '{b_kindred_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'kindred', '{}', null, null, null, null, null, null),
('b_kindred_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Kindred', 'minor', 0, 1090, '{b_kindred_root}', null, 40, null, 'kindred', '{"hp_pct":0.03}', null, null, null, null, null, null),
('b_kindred_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Kindred', 'notable', -270, 1190, '{b_kindred_d1}', null, 44, null, 'kindred', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_kindred_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Kindred', 'minor', -450, 1262, '{b_kindred_d2}', null, 48, null, 'kindred', '{"hp_pct":0.03}', null, null, null, null, null, null),
('b_kindred_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Kindred', 'notable', -640, 1300, '{b_kindred_d3}', null, 55, null, 'kindred', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_kindred_combo', null, 1, 14, 'Finishing Each Other''s', 'Sentences.', 'multi', 0, 1, 'branch', 'Kindred', 'combo', 270, 1190, '{b_kindred_d1}', null, 40, null, 'kindred', '{"combo:shield":0.03,"soul:gift":0.15}', null, null, null, null, null, null),
('b_kindred_curse', null, 1, 15, 'One Heart Between You', 'It works for two. You can hear it.', 'multi', 0, 1, 'branch', 'Kindred', 'curse', 620, 1290, '{b_kindred_combo}', null, 50, null, 'kindred', '{"soul:day":0.1,"soul:night":0.05,"hp_pct":-0.12}', null, null, null, null, null, null),
('lamplighter_fork_a', 'lamplighter', 1, 16, 'Wick', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'fork', -511, 320, '{b_kindred_fork}', 'lamplighter', 20, null, 'kindred', '{"dot:power":0.25}', null, null, null, null, 'lamplighter_fork', null),
('lamplighter_fork_b', 'lamplighter', 1, 17, 'Glass', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'fork', -445, 320, '{b_kindred_fork}', 'lamplighter', 20, null, 'kindred', '{"early:dmg":0.14}', null, null, null, null, 'lamplighter_fork', null),
('lamplighter_n0', 'lamplighter', 1, 18, 'Lamplighter', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -814, 247, '{b_kindred_fork,lamplighter_fork_a,lamplighter_fork_b}', 'lamplighter', 20, null, 'kindred', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lamplighter_k0', 'lamplighter', 1, 19, 'Lamplighter', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'notable', -1010, 110, '{lamplighter_n0}', 'lamplighter', 20, null, 'kindred', '{"skill_pct":0.15}', null, 'lamplighter_cap', null, null, null, null),
('lamplighter_n1', 'lamplighter', 1, 20, 'Lamplighter', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -1116, 66, '{lamplighter_k0}', 'lamplighter', 22, null, 'kindred', '{"skill_pct":0.038}', null, 'lamplighter_cap', null, null, null, null),
('lamplighter_m1', 'lamplighter', 1, 21, 'Soot on the Cuffs', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'notable', -1160, -40, '{lamplighter_n1}', 'lamplighter', 20, null, 'kindred', '{"skill_pct":0.06,"dmg_fire":0.05}', 'm_soot_on_the_cuffs', 'lamplighter_cap', null, null, null, null),
('lamplighter_x1', 'lamplighter', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -1116, -146, '{lamplighter_m1}', 'lamplighter', 28, null, 'kindred', '{"skill_pct":0.06}', null, 'lamplighter_cap', null, null, null, null),
('lamplighter_grow', 'lamplighter', 1, 23, 'Lamps Lit', 'You count them from the far end. It feels shorter.', 'multi', 0, 1, 'branch', 'Lamplighter', 'grow', -1010, -190, '{lamplighter_x1}', 'lamplighter', 30, null, 'kindred', '{"skill_pct":0.09}', null, 'lamplighter_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('lamplighter_x2', 'lamplighter', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -904, -146, '{lamplighter_grow}', 'lamplighter', 32, null, 'kindred', '{"atk_pct":0.04}', null, 'lamplighter_cap', null, null, null, null),
('lamplighter_m2', 'lamplighter', 1, 25, 'Knows Every Door', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'notable', -860, -40, '{lamplighter_x2}', 'lamplighter', 25, null, 'kindred', '{"atk_pct":0.04,"crit":0.015}', 'm_knows_every_door', 'lamplighter_cap', null, null, null, null),
('lamplighter_n2', 'lamplighter', 1, 26, 'Lamplighter', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -904, 66, '{lamplighter_m2,lamplighter_k0}', 'lamplighter', 25, null, 'kindred', '{"atk_pct":0.038}', null, 'lamplighter_cap', null, null, null, null),
('lamplighter_cap', 'lamplighter', 1, 27, 'Nobody Goes Home in the Dark', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'keystone', -1010, -40, '{lamplighter_k0,lamplighter_grow}', 'lamplighter', 35, null, 'kindred', '{"atk_pct":0.15}', null, null, '{"soul:day":0.05}', 8, null, null),
('lamplighter_x3', 'lamplighter', 1, 28, 'One Is Still Burning', 'You know which. You go past it on purpose.', 'multi', 0, 1, 'branch', 'Lamplighter', 'notable', -1010, -308, '{lamplighter_grow}', 'lamplighter', 50, null, 'kindred', '{"skill_pct":0.08,"atk_pct":0.06}', null, null, null, null, null, null),
('lamplighter_x4', 'lamplighter', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -1076, -392, '{lamplighter_x3}', 'lamplighter', 55, null, 'kindred', '{"skill_pct":0.06}', null, null, null, null, null, null),
('lamplighter_x5', 'lamplighter', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lamplighter', 'minor', -944, -392, '{lamplighter_x3}', 'lamplighter', 60, null, 'kindred', '{"atk_pct":0.04}', null, null, null, null, null, null),
('lamplighter_x6', 'lamplighter', 1, 31, 'Dawn Does It for Free', 'You try not to take it personally.', 'multi', 0, 1, 'branch', 'Lamplighter', 'keystone', -1010, -482, '{lamplighter_x4,lamplighter_x5}', 'lamplighter', 65, null, 'kindred', '{"atk_pct":0.112,"soul:day":0.06,"dot:burst":0.2}', null, null, null, null, null, null),
('gardener_fork_a', 'gardener', 1, 32, 'Roots', null, 'multi', 0, 1, 'branch', 'Gardener', 'fork', -314, 58, '{b_kindred_fork}', 'gardener', 20, null, 'kindred', '{"soul:both":0.4}', null, null, null, null, 'gardener_fork', null),
('gardener_fork_b', 'gardener', 1, 33, 'Fruit', null, 'multi', 0, 1, 'branch', 'Gardener', 'fork', -248, 58, '{b_kindred_fork}', 'gardener', 20, null, 'kindred', '{"heal:shield":0.3}', null, null, null, null, 'gardener_fork', null),
('gardener_n0', 'gardener', 1, 34, 'Gardener', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -476, -231, '{b_kindred_fork,gardener_fork_a,gardener_fork_b}', 'gardener', 20, null, 'kindred', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gardener_k0', 'gardener', 1, 35, 'Gardener', null, 'multi', 0, 1, 'branch', 'Gardener', 'notable', -590, -490, '{gardener_n0}', 'gardener', 20, null, 'kindred', '{"heal_power":0.2}', null, 'gardener_cap', null, null, null, null),
('gardener_n1', 'gardener', 1, 36, 'Gardener', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -696, -534, '{gardener_k0}', 'gardener', 22, null, 'kindred', '{"heal_power":0.05}', null, 'gardener_cap', null, null, null, null),
('gardener_m1', 'gardener', 1, 37, 'Patient Hands', null, 'multi', 0, 1, 'branch', 'Gardener', 'notable', -740, -640, '{gardener_n1}', 'gardener', 20, null, 'kindred', '{"heal_power":0.1,"hp_pct":0.03}', 'm_patient_hands', 'gardener_cap', null, null, null, null),
('gardener_x1', 'gardener', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -696, -746, '{gardener_m1}', 'gardener', 28, null, 'kindred', '{"heal_power":0.08}', null, 'gardener_cap', null, null, null, null),
('gardener_grow', 'gardener', 1, 39, 'Rings in the Stump', 'You sit on it every evening. It was a good tree.', 'multi', 0, 1, 'branch', 'Gardener', 'grow', -590, -790, '{gardener_x1}', 'gardener', 30, null, 'kindred', '{"hp_pct":0.1}', null, 'gardener_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('gardener_x2', 'gardener', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -484, -746, '{gardener_grow}', 'gardener', 32, null, 'kindred', '{"hp_pct":0.06}', null, 'gardener_cap', null, null, null, null),
('gardener_m2', 'gardener', 1, 41, 'Straw Hat', null, 'multi', 0, 1, 'branch', 'Gardener', 'notable', -440, -640, '{gardener_x2}', 'gardener', 25, null, 'kindred', '{"hp_pct":0.06,"regen":0.005}', 'm_straw_hat', 'gardener_cap', null, null, null, null),
('gardener_n2', 'gardener', 1, 42, 'Gardener', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -484, -534, '{gardener_m2,gardener_k0}', 'gardener', 25, null, 'kindred', '{"hp_pct":0.05}', null, 'gardener_cap', null, null, null, null),
('gardener_cap', 'gardener', 1, 43, 'Something Is Always in Flower', null, 'multi', 0, 1, 'branch', 'Gardener', 'keystone', -590, -640, '{gardener_k0,gardener_grow}', 'gardener', 35, null, 'kindred', '{"hp_pct":0.2}', null, null, '{"soul:both":0.2}', 8, null, null),
('gardener_x3', 'gardener', 1, 44, 'Someone Moved the Bench', 'It is better there. You would have done the same.', 'multi', 0, 1, 'branch', 'Gardener', 'notable', -590, -908, '{gardener_grow}', 'gardener', 50, null, 'kindred', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('gardener_x4', 'gardener', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -656, -992, '{gardener_x3}', 'gardener', 55, null, 'kindred', '{"heal_power":0.08}', null, null, null, null, null, null),
('gardener_x5', 'gardener', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Gardener', 'minor', -524, -992, '{gardener_x3}', 'gardener', 60, null, 'kindred', '{"hp_pct":0.06}', null, null, null, null, null, null),
('gardener_x6', 'gardener', 1, 47, 'The Gate Was Left Open', 'On purpose. You both do it.', 'multi', 0, 1, 'branch', 'Gardener', 'keystone', -590, -1082, '{gardener_x4,gardener_x5}', 'gardener', 65, null, 'kindred', '{"hp_pct":0.15,"soul:last":0.25}', null, null, null, null, null, null),
('gobetween_fork_a', 'gobetween', 1, 48, 'Day First', null, 'multi', 0, 1, 'branch', 'Go-Between', 'fork', -33, -64, '{b_kindred_fork}', 'gobetween', 20, null, 'kindred', '{"soul:day":0.08}', null, null, null, null, 'gobetween_fork', null),
('gobetween_fork_b', 'gobetween', 1, 49, 'Night First', null, 'multi', 0, 1, 'branch', 'Go-Between', 'fork', 33, -64, '{b_kindred_fork}', 'gobetween', 20, null, 'kindred', '{"soul:night":0.05}', null, null, null, null, 'gobetween_fork', null),
('gobetween_n0', 'gobetween', 1, 50, 'Go-Between', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', 0, -420, '{b_kindred_fork,gobetween_fork_a,gobetween_fork_b}', 'gobetween', 20, null, 'kindred', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gobetween_k0', 'gobetween', 1, 51, 'Go-Between', null, 'multi', 0, 1, 'branch', 'Go-Between', 'notable', 0, -700, '{gobetween_n0}', 'gobetween', 20, null, 'kindred', '{"double_strike":0.12}', null, 'gobetween_cap', null, null, null, null),
('gobetween_n1', 'gobetween', 1, 52, 'Go-Between', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', -106, -744, '{gobetween_k0}', 'gobetween', 22, null, 'kindred', '{"double_strike":0.03}', null, 'gobetween_cap', null, null, null, null),
('gobetween_m1', 'gobetween', 1, 53, 'Two Watches', null, 'multi', 0, 1, 'branch', 'Go-Between', 'notable', -150, -850, '{gobetween_n1}', 'gobetween', 20, null, 'kindred', '{"double_strike":0.03,"crit":0.015}', 'm_two_watches', 'gobetween_cap', null, null, null, null),
('gobetween_x1', 'gobetween', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', -106, -956, '{gobetween_m1}', 'gobetween', 28, null, 'kindred', '{"double_strike":0.045}', null, 'gobetween_cap', null, null, null, null),
('gobetween_grow', 'gobetween', 1, 55, 'Notes on the Table', 'Milk, candles, sorry about the boot.', 'multi', 0, 1, 'branch', 'Go-Between', 'grow', 0, -1000, '{gobetween_x1}', 'gobetween', 30, null, 'kindred', '{"skill_pct":0.09}', null, 'gobetween_cap', null, null, null, '{"deed":"combos","goal":120,"steps":8}'),
('gobetween_x2', 'gobetween', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', 106, -956, '{gobetween_grow}', 'gobetween', 32, null, 'kindred', '{"skill_pct":0.06}', null, 'gobetween_cap', null, null, null, null),
('gobetween_m2', 'gobetween', 1, 57, 'Reads Lips', null, 'multi', 0, 1, 'branch', 'Go-Between', 'notable', 150, -850, '{gobetween_x2}', 'gobetween', 25, null, 'kindred', '{"skill_pct":0.05,"atk_pct":0.025}', 'm_reads_lips', 'gobetween_cap', null, null, null, null),
('gobetween_n2', 'gobetween', 1, 58, 'Go-Between', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', 106, -744, '{gobetween_m2,gobetween_k0}', 'gobetween', 25, null, 'kindred', '{"skill_pct":0.05}', null, 'gobetween_cap', null, null, null, null),
('gobetween_cap', 'gobetween', 1, 59, 'The Same Minute', null, 'multi', 0, 1, 'branch', 'Go-Between', 'keystone', 0, -850, '{gobetween_k0,gobetween_grow}', 'gobetween', 35, null, 'kindred', '{"skill_pct":0.2}', null, null, '{"soul:twin":0.2}', 8, null, null),
('gobetween_x3', 'gobetween', 1, 60, 'You Shook Hands Once', 'It was awkward. You used both hands.', 'multi', 0, 1, 'branch', 'Go-Between', 'notable', 0, -1118, '{gobetween_grow}', 'gobetween', 50, null, 'kindred', '{"double_strike":0.08,"skill_pct":0.08}', null, null, null, null, null, null),
('gobetween_x4', 'gobetween', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', -66, -1202, '{gobetween_x3}', 'gobetween', 55, null, 'kindred', '{"double_strike":0.045}', null, null, null, null, null, null),
('gobetween_x5', 'gobetween', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Go-Between', 'minor', 66, -1202, '{gobetween_x3}', 'gobetween', 60, null, 'kindred', '{"skill_pct":0.06}', null, null, null, null, null, null),
('gobetween_x6', 'gobetween', 1, 63, 'Nobody Went In', 'You stood in the doorway until it got cold.', 'multi', 0, 1, 'branch', 'Go-Between', 'keystone', 0, -1292, '{gobetween_x4,gobetween_x5}', 'gobetween', 65, null, 'kindred', '{"skill_pct":0.15,"soul:side":1,"soul:twin":0.1}', null, null, null, null, null, null),
('nightporter_fork_a', 'nightporter', 1, 64, 'Lantern', null, 'multi', 0, 1, 'branch', 'Night Porter', 'fork', 248, 58, '{b_kindred_fork}', 'nightporter', 20, null, 'kindred', '{"soul:night":0.06}', null, null, null, null, 'nightporter_fork', null),
('nightporter_fork_b', 'nightporter', 1, 65, 'Dog', null, 'multi', 0, 1, 'branch', 'Night Porter', 'fork', 314, 58, '{b_kindred_fork}', 'nightporter', 20, null, 'kindred', '{"thorns":0.35}', null, null, null, null, 'nightporter_fork', null),
('nightporter_n0', 'nightporter', 1, 66, 'Night Porter', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 476, -231, '{b_kindred_fork,nightporter_fork_a,nightporter_fork_b}', 'nightporter', 20, null, 'kindred', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('nightporter_k0', 'nightporter', 1, 67, 'Night Porter', null, 'multi', 0, 1, 'branch', 'Night Porter', 'notable', 590, -490, '{nightporter_n0}', 'nightporter', 20, null, 'kindred', '{"def_pct":0.14}', null, 'nightporter_cap', null, null, null, null),
('nightporter_n1', 'nightporter', 1, 68, 'Night Porter', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 484, -534, '{nightporter_k0}', 'nightporter', 22, null, 'kindred', '{"def_pct":0.035}', null, 'nightporter_cap', null, null, null, null),
('nightporter_m1', 'nightporter', 1, 69, 'Thick Socks', null, 'multi', 0, 1, 'branch', 'Night Porter', 'notable', 440, -640, '{nightporter_n1}', 'nightporter', 20, null, 'kindred', '{"def_pct":0.06,"hp_pct":0.03}', 'm_thick_socks', 'nightporter_cap', null, null, null, null),
('nightporter_x1', 'nightporter', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 484, -746, '{nightporter_m1}', 'nightporter', 28, null, 'kindred', '{"def_pct":0.05}', null, 'nightporter_cap', null, null, null, null),
('nightporter_grow', 'nightporter', 1, 71, 'Quiet Nights', 'You write "nothing" in the book. You are proud of every one.', 'multi', 0, 1, 'branch', 'Night Porter', 'grow', 590, -790, '{nightporter_x1}', 'nightporter', 30, null, 'kindred', '{"def_pct":0.14}', null, 'nightporter_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('nightporter_x2', 'nightporter', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 696, -746, '{nightporter_grow}', 'nightporter', 32, null, 'kindred', '{"hp_pct":0.06}', null, 'nightporter_cap', null, null, null, null),
('nightporter_m2', 'nightporter', 1, 73, 'Knows the Third Stair', null, 'multi', 0, 1, 'branch', 'Night Porter', 'notable', 740, -640, '{nightporter_x2}', 'nightporter', 25, null, 'kindred', '{"res_all":0.03,"tenacity":0.05}', 'm_knows_the_third_stair', 'nightporter_cap', null, null, null, null),
('nightporter_n2', 'nightporter', 1, 74, 'Night Porter', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 696, -534, '{nightporter_m2,nightporter_k0}', 'nightporter', 25, null, 'kindred', '{"hp_pct":0.05}', null, 'nightporter_cap', null, null, null, null),
('nightporter_cap', 'nightporter', 1, 75, 'Four in the Morning', null, 'multi', 0, 1, 'branch', 'Night Porter', 'keystone', 590, -640, '{nightporter_k0,nightporter_grow}', 'nightporter', 35, null, 'kindred', '{"hp_pct":0.2}', null, null, '{"soul:night":0.03}', 8, null, null),
('nightporter_x3', 'nightporter', 1, 76, 'The Kettle Is Always On', 'You fill it. You have never emptied it.', 'multi', 0, 1, 'branch', 'Night Porter', 'notable', 590, -908, '{nightporter_grow}', 'nightporter', 50, null, 'kindred', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('nightporter_x4', 'nightporter', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 524, -992, '{nightporter_x3}', 'nightporter', 55, null, 'kindred', '{"def_pct":0.05}', null, null, null, null, null, null),
('nightporter_x5', 'nightporter', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Night Porter', 'minor', 656, -992, '{nightporter_x3}', 'nightporter', 60, null, 'kindred', '{"hp_pct":0.06}', null, null, null, null, null, null),
('nightporter_x6', 'nightporter', 1, 79, 'Somebody Else Can Listen Now', 'You are asleep before you sit down.', 'multi', 0, 1, 'branch', 'Night Porter', 'keystone', 590, -1082, '{nightporter_x4,nightporter_x5}', 'nightporter', 65, null, 'kindred', '{"hp_pct":0.15,"turn:shield":0.02}', null, null, null, null, null, null),
('dreamer_fork_a', 'dreamer', 1, 80, 'Deep Sleep', null, 'multi', 0, 1, 'branch', 'Dreamer', 'fork', 445, 320, '{b_kindred_fork}', 'dreamer', 20, null, 'kindred', '{"soul:rest":0.015}', null, null, null, null, 'dreamer_fork', null),
('dreamer_fork_b', 'dreamer', 1, 81, 'Light Sleep', null, 'multi', 0, 1, 'branch', 'Dreamer', 'fork', 511, 320, '{b_kindred_fork}', 'dreamer', 20, null, 'kindred', '{"soul:fresh":0.3}', null, null, null, null, 'dreamer_fork', null),
('dreamer_n0', 'dreamer', 1, 82, 'Dreamer', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 814, 247, '{b_kindred_fork,dreamer_fork_a,dreamer_fork_b}', 'dreamer', 20, null, 'kindred', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('dreamer_k0', 'dreamer', 1, 83, 'Dreamer', null, 'multi', 0, 1, 'branch', 'Dreamer', 'notable', 1010, 110, '{dreamer_n0}', 'dreamer', 20, null, 'kindred', '{"skill_pct":0.15}', null, 'dreamer_cap', null, null, null, null),
('dreamer_n1', 'dreamer', 1, 84, 'Dreamer', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 904, 66, '{dreamer_k0}', 'dreamer', 22, null, 'kindred', '{"skill_pct":0.038}', null, 'dreamer_cap', null, null, null, null),
('dreamer_m1', 'dreamer', 1, 85, 'Sleeps Anywhere', null, 'multi', 0, 1, 'branch', 'Dreamer', 'notable', 860, -40, '{dreamer_n1}', 'dreamer', 20, null, 'kindred', '{"mana_pct":0.1,"skill_pct":0.04}', 'm_sleeps_anywhere', 'dreamer_cap', null, null, null, null),
('dreamer_x1', 'dreamer', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 904, -146, '{dreamer_m1}', 'dreamer', 28, null, 'kindred', '{"skill_pct":0.06}', null, 'dreamer_cap', null, null, null, null),
('dreamer_grow', 'dreamer', 1, 87, 'Pages of Dreams', 'Mostly stairs.', 'multi', 0, 1, 'branch', 'Dreamer', 'grow', 1010, -190, '{dreamer_x1}', 'dreamer', 30, null, 'kindred', '{"skill_pct":0.09}', null, 'dreamer_cap', null, null, null, '{"deed":"night","goal":60,"steps":6}'),
('dreamer_x2', 'dreamer', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 1116, -146, '{dreamer_grow}', 'dreamer', 32, null, 'kindred', '{"res_all":0.048}', null, 'dreamer_cap', null, null, null, null),
('dreamer_m2', 'dreamer', 1, 89, 'Pencil by the Pillow', null, 'multi', 0, 1, 'branch', 'Dreamer', 'notable', 1160, -40, '{dreamer_x2}', 'dreamer', 25, null, 'kindred', '{"skill_pct":0.06,"res_all":0.02}', 'm_pencil_by_the_pillow', 'dreamer_cap', null, null, null, null),
('dreamer_n2', 'dreamer', 1, 90, 'Dreamer', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 1116, 66, '{dreamer_m2,dreamer_k0}', 'dreamer', 25, null, 'kindred', '{"res_all":0.03}', null, 'dreamer_cap', null, null, null, null),
('dreamer_cap', 'dreamer', 1, 91, 'You Can Fly Here', null, 'multi', 0, 1, 'branch', 'Dreamer', 'keystone', 1010, -40, '{dreamer_k0,dreamer_grow}', 'dreamer', 35, null, 'kindred', '{"res_all":0.12}', null, null, '{"soul:fresh":0.2}', 8, null, null),
('dreamer_x3', 'dreamer', 1, 92, 'It Followed You Out', 'Small, grey, friendly. It does not like mirrors.', 'multi', 0, 1, 'branch', 'Dreamer', 'notable', 1010, -308, '{dreamer_grow}', 'dreamer', 50, null, 'kindred', '{"skill_pct":0.08,"res_all":0.08}', null, null, null, null, null, null),
('dreamer_x4', 'dreamer', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 944, -392, '{dreamer_x3}', 'dreamer', 55, null, 'kindred', '{"skill_pct":0.06}', null, null, null, null, null, null),
('dreamer_x5', 'dreamer', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Dreamer', 'minor', 1076, -392, '{dreamer_x3}', 'dreamer', 60, null, 'kindred', '{"res_all":0.048}', null, null, null, null, null, null),
('dreamer_x6', 'dreamer', 1, 95, 'Do Not Wake Them', 'Whoever is outside, please be quiet about it.', 'multi', 0, 1, 'branch', 'Dreamer', 'keystone', 1010, -482, '{dreamer_x4,dreamer_x5}', 'dreamer', 65, null, 'kindred', '{"res_all":0.09,"skill:free":0.1}', null, null, null, null, null, null),
('b_riven_root', null, 1, 0, 'Riven', 'One body, and two people who want it. The one inside counts every insult, and when the door opens, it opens hard.', 'multi', 0, 1, 'branch', 'Riven', 'start', 0, 905, '{}', null, 10, null, 'riven', '{}', null, null, null, null, null, null),
('b_riven_t1', null, 1, 1, 'Riven', null, 'multi', 0, 1, 'branch', 'Riven', 'minor', 0, 745, '{b_riven_root}', null, 10, null, 'riven', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_riven_t2', null, 1, 2, 'Both Good Hands', null, 'multi', 0, 1, 'branch', 'Riven', 'notable', 0, 625, '{b_riven_t1}', null, 10, null, 'riven', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_both_good_hands', null, null, null, null, null),
('b_riven_fork_a', null, 1, 3, 'Keeping Score', 'There is a notebook. There are two notebooks.', 'multi', 0, 1, 'branch', 'Riven', 'fork', -33, 475, '{b_riven_t2}', null, 12, null, 'riven', '{"soul:grudge":0.25}', null, null, null, null, 'b_riven_fork', null),
('b_riven_fork_b', null, 1, 4, 'Short Fuse', 'It was a long evening.', 'multi', 0, 1, 'branch', 'Riven', 'fork', 33, 475, '{b_riven_t2}', null, 12, null, 'riven', '{"soul:start":3}', null, null, null, null, 'b_riven_fork', null),
('b_riven_fork', null, 1, 5, 'Riven', null, 'multi', 0, 1, 'branch', 'Riven', 'minor', 0, 335, '{b_riven_t2,b_riven_fork_a,b_riven_fork_b}', null, 10, null, 'riven', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_riven_m_eats_for_two', null, 1, 6, 'Eats for Two', null, 'multi', 0, 1, 'branch', 'Riven', 'notable', -350, 635, '{b_riven_t1}', null, 10, null, 'riven', '{"hp_pct":0.075,"regen":0.005}', 'm_eats_for_two', null, null, null, null, null),
('b_riven_m_sleeps_for_nobody', null, 1, 7, 'Sleeps for Nobody', null, 'multi', 0, 1, 'branch', 'Riven', 'curse', 355, 530, '{b_riven_t2}', null, 15, null, 'riven', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_sleeps_for_nobody', null, null, null, null, null),
('b_riven_m_two_purses', null, 1, 8, 'Two Purses', null, 'multi', 0, 1, 'branch', 'Riven', 'notable', -355, 390, '{b_riven_t2}', null, 25, null, 'riven', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_two_purses', null, null, null, null, null),
('b_riven_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Riven', 'graft', 350, 370, '{b_riven_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'riven', '{}', null, null, null, null, null, null),
('b_riven_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Riven', 'minor', 0, 1090, '{b_riven_root}', null, 40, null, 'riven', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_riven_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Riven', 'notable', -270, 1190, '{b_riven_d1}', null, 44, null, 'riven', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_riven_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Riven', 'minor', -450, 1262, '{b_riven_d2}', null, 48, null, 'riven', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_riven_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Riven', 'notable', -640, 1300, '{b_riven_d3}', null, 55, null, 'riven', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_riven_combo', null, 1, 14, 'The Last Word', 'You both want it. So far nobody has had it.', 'multi', 0, 1, 'branch', 'Riven', 'combo', 270, 1190, '{b_riven_d1}', null, 40, null, 'riven', '{"combo:mana":0.03,"soul:grudge":0.1}', null, null, null, null, null, null),
('b_riven_curse', null, 1, 15, 'Chalk Line on the Floor', 'This half is yours. The door is in the other half.', 'multi', 0, 1, 'branch', 'Riven', 'curse', 620, 1290, '{b_riven_combo}', null, 50, null, 'riven', '{"soul:alone":0.35,"res_all":-0.1}', null, null, null, null, null, null),
('firebrand_fork_a', 'firebrand', 1, 16, 'Spark', null, 'multi', 0, 1, 'branch', 'Firebrand', 'fork', -511, 320, '{b_riven_fork}', 'firebrand', 20, null, 'riven', '{"dot:power":0.25}', null, null, null, null, 'firebrand_fork', null),
('firebrand_fork_b', 'firebrand', 1, 17, 'Blaze', null, 'multi', 0, 1, 'branch', 'Firebrand', 'fork', -445, 320, '{b_riven_fork}', 'firebrand', 20, null, 'riven', '{"hi:dmg":0.12}', null, null, null, null, 'firebrand_fork', null),
('firebrand_n0', 'firebrand', 1, 18, 'Firebrand', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -814, 247, '{b_riven_fork,firebrand_fork_a,firebrand_fork_b}', 'firebrand', 20, null, 'riven', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('firebrand_k0', 'firebrand', 1, 19, 'Firebrand', null, 'multi', 0, 1, 'branch', 'Firebrand', 'notable', -1010, 110, '{firebrand_n0}', 'firebrand', 20, null, 'riven', '{"atk_pct":0.1}', null, 'firebrand_cap', null, null, null, null),
('firebrand_n1', 'firebrand', 1, 20, 'Firebrand', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -1116, 66, '{firebrand_k0}', 'firebrand', 22, null, 'riven', '{"atk_pct":0.025}', null, 'firebrand_cap', null, null, null, null),
('firebrand_m1', 'firebrand', 1, 21, 'Hoarse by Noon', null, 'multi', 0, 1, 'branch', 'Firebrand', 'notable', -1160, -40, '{firebrand_n1}', 'firebrand', 20, null, 'riven', '{"atk_pct":0.06,"crit_dmg":0.04}', 'm_hoarse_by_noon', 'firebrand_cap', null, null, null, null),
('firebrand_x1', 'firebrand', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -1116, -146, '{firebrand_m1}', 'firebrand', 28, null, 'riven', '{"atk_pct":0.04}', null, 'firebrand_cap', null, null, null, null),
('firebrand_grow', 'firebrand', 1, 23, 'Inns That Banned You', 'Both of you. It is not fair, and it is never the same reason.', 'multi', 0, 1, 'branch', 'Firebrand', 'grow', -1010, -190, '{firebrand_x1}', 'firebrand', 30, null, 'riven', '{"atk_pct":0.09}', null, 'firebrand_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('firebrand_x2', 'firebrand', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -904, -146, '{firebrand_grow}', 'firebrand', 32, null, 'riven', '{"crit_dmg":0.12}', null, 'firebrand_cap', null, null, null, null),
('firebrand_m2', 'firebrand', 1, 25, 'No Eyebrows', null, 'multi', 0, 1, 'branch', 'Firebrand', 'notable', -860, -40, '{firebrand_x2}', 'firebrand', 25, null, 'riven', '{"crit_dmg":0.125,"dmg_fire":0.05}', 'm_no_eyebrows', 'firebrand_cap', null, null, null, null),
('firebrand_n2', 'firebrand', 1, 26, 'Firebrand', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -904, 66, '{firebrand_m2,firebrand_k0}', 'firebrand', 25, null, 'riven', '{"crit_dmg":0.088}', null, 'firebrand_cap', null, null, null, null),
('firebrand_cap', 'firebrand', 1, 27, 'High Noon', null, 'multi', 0, 1, 'branch', 'Firebrand', 'keystone', -1010, -40, '{firebrand_k0,firebrand_grow}', 'firebrand', 35, null, 'riven', '{"crit_dmg":0.35}', null, null, '{"soul:day":0.05}', 8, null, null),
('firebrand_x3', 'firebrand', 1, 28, 'The Ash Is Still Talking', 'You answer it.', 'multi', 0, 1, 'branch', 'Firebrand', 'notable', -1010, -308, '{firebrand_grow}', 'firebrand', 50, null, 'riven', '{"atk_pct":0.06,"crit_dmg":0.14}', null, null, null, null, null, null),
('firebrand_x4', 'firebrand', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -1076, -392, '{firebrand_x3}', 'firebrand', 55, null, 'riven', '{"atk_pct":0.04}', null, null, null, null, null, null),
('firebrand_x5', 'firebrand', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Firebrand', 'minor', -944, -392, '{firebrand_x3}', 'firebrand', 60, null, 'riven', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('firebrand_x6', 'firebrand', 1, 31, 'You Would Say It Again', 'You have. Twice, on the way here.', 'multi', 0, 1, 'branch', 'Firebrand', 'keystone', -1010, -482, '{firebrand_x4,firebrand_x5}', 'firebrand', 65, null, 'riven', '{"crit_dmg":0.262,"soul:grudge":0.2,"soul:day":0.05}', null, null, null, null, null, null),
('rival_fork_a', 'rival', 1, 32, 'First Place', null, 'multi', 0, 1, 'branch', 'Rival', 'fork', -314, 58, '{b_riven_fork}', 'rival', 20, null, 'riven', '{"hi:dmg":0.12}', null, null, null, null, 'rival_fork', null),
('rival_fork_b', 'rival', 1, 33, 'Rematch', null, 'multi', 0, 1, 'branch', 'Rival', 'fork', -248, 58, '{b_riven_fork}', 'rival', 20, null, 'riven', '{"lo:dmg":0.12}', null, null, null, null, 'rival_fork', null),
('rival_n0', 'rival', 1, 34, 'Rival', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -476, -231, '{b_riven_fork,rival_fork_a,rival_fork_b}', 'rival', 20, null, 'riven', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('rival_k0', 'rival', 1, 35, 'Rival', null, 'multi', 0, 1, 'branch', 'Rival', 'notable', -590, -490, '{rival_n0}', 'rival', 20, null, 'riven', '{"crit":0.06}', null, 'rival_cap', null, null, null, null),
('rival_n1', 'rival', 1, 36, 'Rival', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -696, -534, '{rival_k0}', 'rival', 22, null, 'riven', '{"crit":0.015}', null, 'rival_cap', null, null, null, null),
('rival_m1', 'rival', 1, 37, 'Trophy Shelf', null, 'multi', 0, 1, 'branch', 'Rival', 'notable', -740, -640, '{rival_n1}', 'rival', 20, null, 'riven', '{"crit":0.025,"atk_pct":0.025}', 'm_trophy_shelf', 'rival_cap', null, null, null, null),
('rival_x1', 'rival', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -696, -746, '{rival_m1}', 'rival', 28, null, 'riven', '{"crit":0.024}', null, 'rival_cap', null, null, null, null),
('rival_grow', 'rival', 1, 39, 'Marks on the Wall', 'Two rows. Somebody has been adding to both.', 'multi', 0, 1, 'branch', 'Rival', 'grow', -590, -790, '{rival_x1}', 'rival', 30, null, 'riven', '{"crit":0.05}', null, 'rival_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('rival_x2', 'rival', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -484, -746, '{rival_grow}', 'rival', 32, null, 'riven', '{"atk_pct":0.04}', null, 'rival_cap', null, null, null, null),
('rival_m2', 'rival', 1, 41, 'Double or Nothing', null, 'multi', 0, 1, 'branch', 'Rival', 'notable', -440, -640, '{rival_x2}', 'rival', 25, null, 'riven', '{"crit_dmg":0.125,"crit":0.01}', 'm_double_or_nothing', 'rival_cap', null, null, null, null),
('rival_n2', 'rival', 1, 42, 'Rival', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -484, -534, '{rival_m2,rival_k0}', 'rival', 25, null, 'riven', '{"atk_pct":0.038}', null, 'rival_cap', null, null, null, null),
('rival_cap', 'rival', 1, 43, 'Nobody Kept Count', null, 'multi', 0, 1, 'branch', 'Rival', 'keystone', -590, -640, '{rival_k0,rival_grow}', 'rival', 35, null, 'riven', '{"atk_pct":0.15}', null, null, '{"crit:mana":0.03}', 8, null, null),
('rival_x3', 'rival', 1, 44, 'The Other Cup', 'It is the same cup. You turn it round when you pass.', 'multi', 0, 1, 'branch', 'Rival', 'notable', -590, -908, '{rival_grow}', 'rival', 50, null, 'riven', '{"crit":0.04,"atk_pct":0.06}', null, null, null, null, null, null),
('rival_x4', 'rival', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -656, -992, '{rival_x3}', 'rival', 55, null, 'riven', '{"crit":0.024}', null, null, null, null, null, null),
('rival_x5', 'rival', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Rival', 'minor', -524, -992, '{rival_x3}', 'rival', 60, null, 'riven', '{"atk_pct":0.04}', null, null, null, null, null, null),
('rival_x6', 'rival', 1, 47, 'It Was a Draw', 'You both asked to see the rules.', 'multi', 0, 1, 'branch', 'Rival', 'keystone', -590, -1082, '{rival_x4,rival_x5}', 'rival', 65, null, 'riven', '{"atk_pct":0.112,"skill:again":0.08}', null, null, null, null, null, null),
('quarreller_fork_a', 'quarreller', 1, 48, 'Louder', null, 'multi', 0, 1, 'branch', 'Quarreller', 'fork', -33, -64, '{b_riven_fork}', 'quarreller', 20, null, 'riven', '{"soul:grudge":0.3}', null, null, null, null, 'quarreller_fork', null),
('quarreller_fork_b', 'quarreller', 1, 49, 'Sooner', null, 'multi', 0, 1, 'branch', 'Quarreller', 'fork', 33, -64, '{b_riven_fork}', 'quarreller', 20, null, 'riven', '{"soul:start":2,"early:dmg":0.08}', null, null, null, null, 'quarreller_fork', null),
('quarreller_n0', 'quarreller', 1, 50, 'Quarreller', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', 0, -420, '{b_riven_fork,quarreller_fork_a,quarreller_fork_b}', 'quarreller', 20, null, 'riven', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('quarreller_k0', 'quarreller', 1, 51, 'Quarreller', null, 'multi', 0, 1, 'branch', 'Quarreller', 'notable', 0, -700, '{quarreller_n0}', 'quarreller', 20, null, 'riven', '{"double_strike":0.12}', null, 'quarreller_cap', null, null, null, null),
('quarreller_n1', 'quarreller', 1, 52, 'Quarreller', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', -106, -744, '{quarreller_k0}', 'quarreller', 22, null, 'riven', '{"double_strike":0.03}', null, 'quarreller_cap', null, null, null, null),
('quarreller_m1', 'quarreller', 1, 53, 'Talks Over Itself', null, 'multi', 0, 1, 'branch', 'Quarreller', 'notable', -150, -850, '{quarreller_n1}', 'quarreller', 20, null, 'riven', '{"double_strike":0.03,"atk_pct":0.025}', 'm_talks_over_itself', 'quarreller_cap', null, null, null, null),
('quarreller_x1', 'quarreller', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', -106, -956, '{quarreller_m1}', 'quarreller', 28, null, 'riven', '{"double_strike":0.045}', null, 'quarreller_cap', null, null, null, null),
('quarreller_grow', 'quarreller', 1, 55, 'Doors You Have Slammed', 'The good ones echo.', 'multi', 0, 1, 'branch', 'Quarreller', 'grow', 0, -1000, '{quarreller_x1}', 'quarreller', 30, null, 'riven', '{"crit_dmg":0.3}', null, 'quarreller_cap', null, null, null, '{"deed":"combos","goal":120,"steps":8}'),
('quarreller_x2', 'quarreller', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', 106, -956, '{quarreller_grow}', 'quarreller', 32, null, 'riven', '{"crit_dmg":0.12}', null, 'quarreller_cap', null, null, null, null),
('quarreller_m2', 'quarreller', 1, 57, 'Never Forgets Soup', null, 'multi', 0, 1, 'branch', 'Quarreller', 'notable', 150, -850, '{quarreller_x2}', 'quarreller', 25, null, 'riven', '{"crit_dmg":0.1,"skill_pct":0.03}', 'm_never_forgets_soup', 'quarreller_cap', null, null, null, null),
('quarreller_n2', 'quarreller', 1, 58, 'Quarreller', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', 106, -744, '{quarreller_m2,quarreller_k0}', 'quarreller', 25, null, 'riven', '{"crit_dmg":0.088}', null, 'quarreller_cap', null, null, null, null),
('quarreller_cap', 'quarreller', 1, 59, 'You Are Both Right', null, 'multi', 0, 1, 'branch', 'Quarreller', 'keystone', 0, -850, '{quarreller_k0,quarreller_grow}', 'quarreller', 35, null, 'riven', '{"crit_dmg":0.35}', null, null, '{"soul:grudge":0.2}', 8, null, null),
('quarreller_x3', 'quarreller', 1, 60, 'The Neighbours Moved', 'They said it was the damp.', 'multi', 0, 1, 'branch', 'Quarreller', 'notable', 0, -1118, '{quarreller_grow}', 'quarreller', 50, null, 'riven', '{"double_strike":0.08,"crit_dmg":0.14}', null, null, null, null, null, null),
('quarreller_x4', 'quarreller', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', -66, -1202, '{quarreller_x3}', 'quarreller', 55, null, 'riven', '{"double_strike":0.045}', null, null, null, null, null, null),
('quarreller_x5', 'quarreller', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Quarreller', 'minor', 66, -1202, '{quarreller_x3}', 'quarreller', 60, null, 'riven', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('quarreller_x6', 'quarreller', 1, 63, 'And Another Thing', 'It is three in the morning. It is always three in the morning.', 'multi', 0, 1, 'branch', 'Quarreller', 'keystone', 0, -1292, '{quarreller_x4,quarreller_x5}', 'quarreller', 65, null, 'riven', '{"crit_dmg":0.262,"soul:grudge":0.15,"kill:cds":1}', null, null, null, null, null, null),
('cutthroat_fork_a', 'cutthroat', 1, 64, 'Slowly Now', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'fork', 248, 58, '{b_riven_fork}', 'cutthroat', 20, null, 'riven', '{"dot:power":0.25}', null, null, null, null, 'cutthroat_fork', null),
('cutthroat_fork_b', 'cutthroat', 1, 65, 'One Move', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'fork', 314, 58, '{b_riven_fork}', 'cutthroat', 20, null, 'riven', '{"single:dmg":0.12}', null, null, null, null, 'cutthroat_fork', null),
('cutthroat_n0', 'cutthroat', 1, 66, 'Cutthroat', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 476, -231, '{b_riven_fork,cutthroat_fork_a,cutthroat_fork_b}', 'cutthroat', 20, null, 'riven', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('cutthroat_k0', 'cutthroat', 1, 67, 'Cutthroat', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'notable', 590, -490, '{cutthroat_n0}', 'cutthroat', 20, null, 'riven', '{"pen":0.1}', null, 'cutthroat_cap', null, null, null, null),
('cutthroat_n1', 'cutthroat', 1, 68, 'Cutthroat', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 484, -534, '{cutthroat_k0}', 'cutthroat', 22, null, 'riven', '{"pen":0.025}', null, 'cutthroat_cap', null, null, null, null),
('cutthroat_m1', 'cutthroat', 1, 69, 'Soft Shoes', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'notable', 440, -640, '{cutthroat_n1}', 'cutthroat', 20, null, 'riven', '{"pen":0.025,"dodge":0.015}', 'm_soft_shoes', 'cutthroat_cap', null, null, null, null),
('cutthroat_x1', 'cutthroat', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 484, -746, '{cutthroat_m1}', 'cutthroat', 28, null, 'riven', '{"pen":0.035}', null, 'cutthroat_cap', null, null, null, null),
('cutthroat_grow', 'cutthroat', 1, 71, 'Dark Windows', 'They put a lamp out for you. It does not help.', 'multi', 0, 1, 'branch', 'Cutthroat', 'grow', 590, -790, '{cutthroat_x1}', 'cutthroat', 30, null, 'riven', '{"crit":0.05}', null, 'cutthroat_cap', null, null, null, '{"deed":"night","goal":60,"steps":6}'),
('cutthroat_x2', 'cutthroat', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 696, -746, '{cutthroat_grow}', 'cutthroat', 32, null, 'riven', '{"crit":0.024}', null, 'cutthroat_cap', null, null, null, null),
('cutthroat_m2', 'cutthroat', 1, 73, 'Clean Cuffs', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'notable', 740, -640, '{cutthroat_x2}', 'cutthroat', 25, null, 'riven', '{"crit":0.025,"dmg_shadow":0.04}', 'm_clean_cuffs', 'cutthroat_cap', null, null, null, null),
('cutthroat_n2', 'cutthroat', 1, 74, 'Cutthroat', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 696, -534, '{cutthroat_m2,cutthroat_k0}', 'cutthroat', 25, null, 'riven', '{"crit":0.02}', null, 'cutthroat_cap', null, null, null, null),
('cutthroat_cap', 'cutthroat', 1, 75, 'The Candle Was Still Warm', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'keystone', 590, -640, '{cutthroat_k0,cutthroat_grow}', 'cutthroat', 35, null, 'riven', '{"crit":0.08}', null, null, '{"lo:dmg":0.1}', 8, null, null),
('cutthroat_x3', 'cutthroat', 1, 76, 'Mud on Your Boots', 'You have not been anywhere. You look at them for a while.', 'multi', 0, 1, 'branch', 'Cutthroat', 'notable', 590, -908, '{cutthroat_grow}', 'cutthroat', 50, null, 'riven', '{"pen":0.06,"crit":0.04}', null, null, null, null, null, null),
('cutthroat_x4', 'cutthroat', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 524, -992, '{cutthroat_x3}', 'cutthroat', 55, null, 'riven', '{"pen":0.035}', null, null, null, null, null, null),
('cutthroat_x5', 'cutthroat', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Cutthroat', 'minor', 656, -992, '{cutthroat_x3}', 'cutthroat', 60, null, 'riven', '{"crit":0.024}', null, null, null, null, null, null),
('cutthroat_x6', 'cutthroat', 1, 79, 'Good Day to You', 'You tip your hat. It is not your hat.', 'multi', 0, 1, 'branch', 'Cutthroat', 'keystone', 590, -1082, '{cutthroat_x4,cutthroat_x5}', 'cutthroat', 65, null, 'riven', '{"crit":0.06,"soul:night":0.04,"exec:dmg":0.2}', null, null, null, null, null, null),
('lodger_fork_a', 'lodger', 1, 80, 'Guest', null, 'multi', 0, 1, 'branch', 'Lodger', 'fork', 445, 320, '{b_riven_fork}', 'lodger', 20, null, 'riven', '{"drain:more":0.3}', null, null, null, null, 'lodger_fork', null),
('lodger_fork_b', 'lodger', 1, 81, 'Owner', null, 'multi', 0, 1, 'branch', 'Lodger', 'fork', 511, 320, '{b_riven_fork}', 'lodger', 20, null, 'riven', '{"weak:dmg":0.14}', null, null, null, null, 'lodger_fork', null),
('lodger_n0', 'lodger', 1, 82, 'Lodger', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 814, 247, '{b_riven_fork,lodger_fork_a,lodger_fork_b}', 'lodger', 20, null, 'riven', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lodger_k0', 'lodger', 1, 83, 'Lodger', null, 'multi', 0, 1, 'branch', 'Lodger', 'notable', 1010, 110, '{lodger_n0}', 'lodger', 20, null, 'riven', '{"lifesteal":0.05}', null, 'lodger_cap', null, null, null, null),
('lodger_n1', 'lodger', 1, 84, 'Lodger', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 904, 66, '{lodger_k0}', 'lodger', 22, null, 'riven', '{"lifesteal":0.013}', null, 'lodger_cap', null, null, null, null),
('lodger_m1', 'lodger', 1, 85, 'Eats from Your Plate', null, 'multi', 0, 1, 'branch', 'Lodger', 'notable', 860, -40, '{lodger_n1}', 'lodger', 20, null, 'riven', '{"lifesteal":0.015,"hp_pct":0.03}', 'm_eats_from_your_plate', 'lodger_cap', null, null, null, null),
('lodger_x1', 'lodger', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 904, -146, '{lodger_m1}', 'lodger', 28, null, 'riven', '{"lifesteal":0.02}', null, 'lodger_cap', null, null, null, null),
('lodger_grow', 'lodger', 1, 87, 'Things That Have Moved', 'The chair. The clock. You.', 'multi', 0, 1, 'branch', 'Lodger', 'grow', 1010, -190, '{lodger_x1}', 'lodger', 30, null, 'riven', '{"hp_pct":0.1}', null, 'lodger_cap', null, null, null, '{"deed":"close","goal":40,"steps":8}'),
('lodger_x2', 'lodger', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 1116, -146, '{lodger_grow}', 'lodger', 32, null, 'riven', '{"weaken":0.048}', null, 'lodger_cap', null, null, null, null),
('lodger_m2', 'lodger', 1, 89, 'Keeps the Curtains Shut', null, 'multi', 0, 1, 'branch', 'Lodger', 'notable', 1160, -40, '{lodger_x2}', 'lodger', 25, null, 'riven', '{"weaken":0.04,"res_all":0.02}', 'm_keeps_the_curtains_shut', 'lodger_cap', null, null, null, null),
('lodger_n2', 'lodger', 1, 90, 'Lodger', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 1116, 66, '{lodger_m2,lodger_k0}', 'lodger', 25, null, 'riven', '{"weaken":0.04}', null, 'lodger_cap', null, null, null, null),
('lodger_cap', 'lodger', 1, 91, 'Whose House Is This', null, 'multi', 0, 1, 'branch', 'Lodger', 'keystone', 1010, -40, '{lodger_k0,lodger_grow}', 'lodger', 35, null, 'riven', '{"weaken":0.16}', null, null, '{"soul:night":0.03}', 8, null, null),
('lodger_x3', 'lodger', 1, 92, 'Two Names on the Door', 'One of them has been scratched. Not very well.', 'multi', 0, 1, 'branch', 'Lodger', 'notable', 1010, -308, '{lodger_grow}', 'lodger', 50, null, 'riven', '{"lifesteal":0.04,"weaken":0.08}', null, null, null, null, null, null),
('lodger_x4', 'lodger', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 944, -392, '{lodger_x3}', 'lodger', 55, null, 'riven', '{"lifesteal":0.02}', null, null, null, null, null, null),
('lodger_x5', 'lodger', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lodger', 'minor', 1076, -392, '{lodger_x3}', 'lodger', 60, null, 'riven', '{"weaken":0.048}', null, null, null, null, null, null),
('lodger_x6', 'lodger', 1, 95, 'The Day Did Not Come', 'You waited up for it. You did wait.', 'multi', 0, 1, 'branch', 'Lodger', 'keystone', 1010, -482, '{lodger_x4,lodger_x5}', 'lodger', 65, null, 'riven', '{"weaken":0.12,"soul:alone":0.3,"soul:last":0.2}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('wrong_one', 'twinsoul', 1, 'Not Me', 'a blow wounds you', 'You strike back for 70% of your attack and leave the foe Cursed.', 'It hit the wrong one. The right one hits back.', '{hit}', false, 12, 4, 'shadow', '{"hit":0.7,"opens":"cursed"}'),
('we_saw_that', 'twinsoul', 2, 'Four Eyes', 'an announced blow comes', 'The blow is halved, a shield worth 10% of your health goes up and your skills are ready one turn sooner.', 'One pair watches the blade, the other one the feet.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"shield":0.1,"cds":1}'),
('sit_down_a_minute', 'twinsoul', 3, 'Sit Down a Minute', 'you fall below 35% health', 'You recover 15% of your health, and a shield worth 12% goes up.', 'There is always somebody to say it.', '{low}', false, 24, 10, 'arcane', '{"heal":0.15,"shield":0.12}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'twinsoul_'), 'twinsoul', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('twinsoul_role_kindred', 'twinsoul', 'class', 'One Blanket', 'Kindred only. More health.', 'hp_pct', 0.02, 8, 450, 10, 4, 'kindred', null, 19),
('twinsoul_role_riven', 'twinsoul', 'class', 'Shouting at a Mirror', 'Riven only. More damage.', 'atk_pct', 0.02, 8, 450, 10, 4, 'riven', null, 20),
('study_m_both_good_hands', 'twinsoul', 'class', 'Study: Both Good Hands', 'The bonuses of the Both Good Hands mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_both_good_hands', 20),
('study_m_eats_for_two', 'twinsoul', 'class', 'Study: Eats for Two', 'The bonuses of the Eats for Two mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_eats_for_two', 21),
('study_m_sleeps_for_nobody', 'twinsoul', 'class', 'Study: Sleeps for Nobody', 'The bonuses of the Sleeps for Nobody mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_sleeps_for_nobody', 22),
('study_m_two_purses', 'twinsoul', 'class', 'Study: Two Purses', 'The bonuses of the Two Purses mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_two_purses', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('twinsoul', 'class', 'Kindred'),
('twinsoul', 'class2', 'Riven')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('twinsoul_a', 5, 'mend', null, null, 0.1, null, 'Brings Both Slippers'),
('twinsoul_b', 5, 'blow', 2, 1, null, null, 'Bites Whoever Is Out')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_twinsoul_a_0', 'class', 'twinsoul', 0, 'Sleeps in Both Beds', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_twinsoul_a_1', 'class', 'twinsoul', 1, 'Fed Twice', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_twinsoul_a_2', 'class', 'twinsoul', 2, 'Knows You Both', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_twinsoul_a_3', 'class', 'twinsoul', 3, 'Waits Up', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_twinsoul_a_4', 'class', 'twinsoul', 4, 'Good Morning, Good Night', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_twinsoul_a_5', 'class', 'twinsoul', 5, 'Brings Both Slippers', 'Skill, every 5 turns: brings you something warm and heals you for 10%.', 1, 'skill', '{"sk_twinsoul_a":1}'),
('cls_twinsoul_a_6', 'class', 'twinsoul', 6, 'One of the Family', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_twinsoul_b_0', 'class2', 'twinsoul', 0, 'Growls at One of You', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_twinsoul_b_1', 'class2', 'twinsoul', 1, 'Will Not Say Which', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_twinsoul_b_2', 'class2', 'twinsoul', 2, 'Two Collars', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_twinsoul_b_3', 'class2', 'twinsoul', 3, 'Hides Under the Table', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_twinsoul_b_4', 'class2', 'twinsoul', 4, 'Picks a Side', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_twinsoul_b_5', 'class2', 'twinsoul', 5, 'Bites Whoever Is Out', 'Skill, every 5 turns: it has had enough, and bites for 200% damage.', 1, 'skill', '{"sk_twinsoul_b":1}'),
('cls_twinsoul_b_6', 'class2', 'twinsoul', 6, 'Only Its Own', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('stray_shadow', 'Stray Shadow', '👤', 'fighter', 'shadow', 'reaches for', 0.5, 0.55, 0.4, 0, false, 14, 3000, 580, 'It came loose from somebody at a fair. It will walk behind you until it finds them. It is not looking very hard.', 9, 'twinsoul')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_twinsoul'), s.city, 'Twinsoul trainer', s.kind, 'twinsoul', s.area, s.x + -12, s.y + 0, null, s.sort + 4, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'twinsoul', 'Twinsoul trainer', f.kind, 'twinsoul', f.area, 30, 32, 'A small house with two front doors. Knock on the right one for the time of day.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 41, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_twinsoul', 'twinsoul', 'Two and Two', 'There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.', 1, 'kill', 'moss_beetle', 4, 1, 15, 30, true, 1, 'twinsoul')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('twinblade', 'Twinblade', 'twinblade', 2, true, false, 0, 0.05, 0.02, 0, 0, 1, 2, 'Two-handed: one handle with a blade at each end, one bright and one dark. It hits with your Spirit and half of your Agility, strikes twice 5% more often and gives 2% dodge. Reach 2.', 22, 'spirit', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('twinblades', 'Twinblades', 'weapon', 'Twinblades, for the Twinsoul.', 31)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_twinblade_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'twinblade', t.armor_type, 'twinblades', t.prof_level,
       0, t.spirit, 0, 0, 0, t.dex, 0, 0, t.req_dex, 0, 0, t.spell_power
  from (values (1, 'Crooked Twinblade'), (2, 'Mended Twinblade'), (3, 'Even Twinblade'), (4, 'Turning Twinblade'), (5, 'Dusk Twinblade'), (6, 'Mirrored Twinblade'), (7, 'Restless Twinblade'), (8, 'Solstice Twinblade'), (9, 'Unparted Twinblade'), (10, 'Midnight Noon Twinblade')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_twohood_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'Light on one side, dark on the other. Both sides are the inside.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, t.spirit, 0, 0, 0, t.dex, 0, 0, round(t.req_dex * 0.5)::int, 0, 0, t.spell_power
  from (values (1, 'Patched Two-Sided Hood'), (2, 'Linen Two-Sided Hood'), (3, 'Woollen Two-Sided Hood'), (4, 'Felt Two-Sided Hood'), (5, 'Quilted Two-Sided Hood'), (6, 'Waxed Two-Sided Hood'), (7, 'Velvet Two-Sided Hood'), (8, 'Starched Two-Sided Hood'), (9, 'Brocade Two-Sided Hood'), (10, 'Seamless Two-Sided Hood')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, spirit, value, flavor, wtype, prof) values
('split_twinblade', 'Split Twinblade', 'weapon', 'trash', 1, 4, 1, 2, 'It was one sword. Then there was an argument.', 'twinblade', 'twinblades') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, spirit, agi, value, flavor, wtype, prof, prof_level, req_agi) values
('spare_key', 'Spare Key', 'weapon', 'common', 6, 16, 3, 0, 39, 'Under the mat, for whoever comes home.', 'twinblade', 'twinblades', 5, 3),
('heads_and_tails', 'Heads and Tails', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'Thrown four hundred times. It always lands on the edge.', 'twinblade', 'twinblades', 10, 6),
('two_spoons', 'Two Spoons', 'weapon', 'common', 16, 40, 4, 1, 224, 'The set had twelve. These two would not lie next to the others.', 'twinblade', 'twinblades', 20, 9),
('see_you_tomorrow', 'See You Tomorrow', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'Said at the door every evening. So far it has been true.', 'twinblade', 'twinblades', 30, 12),
('crumbs', 'Crumbs', 'weapon', 'common', 26, 64, 5, 1, 559, 'Somebody eats over it. Somebody else sharpens it.', 'twinblade', 'twinblades', 40, 14),
('the_other_half_of_the_story', 'The Other Half of the Story', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'You have only ever heard the first half. It was you telling it.', 'twinblade', 'twinblades', 50, 17),
('late_supper_early_breakfast', 'Late Supper, Early Breakfast', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'The same plate. It is still warm.', 'twinblade', 'twinblades', 50, 20),
('two_graves_one_name', 'Two Graves, One Name', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'The dates do not match. The stonecutter asked twice.', 'twinblade', 'twinblades', 60, 23),
('sunrise_over_sunset', 'Sunrise over Sunset', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'Forged in one night by two smiths who never spoke.', 'twinblade', 'twinblades', 60, 26),
('do_not_disturb', 'Do Not Disturb', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It hangs on the inside of the door. That is what worries people.', 'twinblade', 'twinblades', 70, 30),
('whoever_is_left', 'Whoever Is Left', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'There was always one of them left. There still is.', 'twinblade', 'twinblades', 70, 33),
('you_first', 'You First', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'Two of them stood at the last door, being polite.', 'twinblade', 'twinblades', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, spirit = excluded.spirit, agi = excluded.agi, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_agi = excluded.req_agi;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_aurelis', 'spare_key', 0.02),
('kp_gallmoor', 'heads_and_tails', 0.02),
('kp_heathwall', 'two_spoons', 0.02),
('kp_grey_fogmarsh', 'see_you_tomorrow', 0.02),
('glasswater', 'crumbs', 0.02),
('ruined_abbey_place', 'the_other_half_of_the_story', 0.02),
('kp_paleglow', 'late_supper_early_breakfast', 0.02),
('cp_pale_barrows', 'two_graves_one_name', 0.02),
('cp_legionspire', 'sunrise_over_sunset', 0.02),
('cp_dunehollow', 'do_not_disturb', 0.02),
('cp_obsidpit', 'whoever_is_left', 0.02),
('cp_firstheart', 'you_first', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_twinblade'), 'shop_featherhat', 'shop_twohood'), s.price, s.sort + 4
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2), r.gold, r.tier, 460 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_twinblade') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 55, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_twohood') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_twinblade'), 'shop_featherhat', 'shop_twohood') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_twinblade'), 'shop_featherhat', 'shop_twohood'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''oathsworn'' then array[5,2,2,7,3,3,8]', 'when ''oathsworn'' then array[5,2,2,7,3,3,8] when ''twinsoul'' then array[3,5,3,6,3,8,3]');
select pg_temp.patch('public.class_name(text)', 'when ''oathsworn'' then ''Oathsworn''', 'when ''oathsworn'' then ''Oathsworn'' when ''twinsoul'' then ''Twinsoul''');
select pg_temp.patch('public.class_weapon(text)', 'when ''oathsworn'' then ''notched_vowblade''', 'when ''oathsworn'' then ''notched_vowblade'' when ''twinsoul'' then ''split_twinblade''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''oathsworn'' then 10', 'when ''oathsworn'' then 10 when ''twinsoul'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''oathsworn'' then 10', 'when ''oathsworn'' then 10 when ''twinsoul'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''oathsworn'' then 15 + c.level * 4', 'when ''oathsworn'' then 15 + c.level * 4 when ''twinsoul'' then 10 + c.level * 3');
-- A blade that hits with Spirit and half of the Agility behind it.
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''resolve'' then e_res + e_str * 0.5', 'when ''resolve'' then e_res + e_str * 0.5 when ''spirit'' then e_spi + e_agi * 0.5');
insert into public.class_balance (class, dmg, hp) values ('twinsoul', 1.6, 0.7) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('soul_day', 0.1, 'how much harder the Day hits; twice that in its own hour'),
  ('soul_night', 0.1, 'how much less the Night takes; twice that in its own hour'),
  ('soul_rest', 0.03, 'part of its health that the soul inside heals every turn'),
  ('soul_rest_kindred', 0.01, 'and that much more for a Kindred'),
  ('soul_fresh', 0.1, 'damage that each Rest adds to the first blow of the soul that comes out'),
  ('soul_gift_shield', 0.06, 'the shield that the Day of a Kindred leaves behind, in health'),
  ('soul_gift_mana', 0.05, 'the mana that the Night of a Kindred leaves behind'),
  ('soul_grudge', 0.18, 'what each Grudge does to the foe when a soul of a Riven comes out, in attacks'),
  ('soul_burst', 1.5, 'how much harder that is when it breaks out by itself'),
  ('soul_push', 0.05, 'part of its health that this costs the soul that is pushed in'),
  ('soul_alone', 0.15, 'how much harder the last soul hits'),
  ('soul_side', 0.4, 'what the other soul adds to every blow while both are out, in attacks'),
  ('soul_ring', 0.75, 'the strike of a Grudge and of the other soul in the ring'),
  ('soul_ring_hp', 0.8, 'the health of a Twinsoul in the ring, up to level 20'),
  ('soul_ring_hp_level', 0.014, 'and what every level after it adds')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Two souls: pure arithmetic on the mechanic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''vowkeeper'' then ''vow''', 'when ''kindred'' then ''kindred'' when ''riven'' then ''riven''   /* v0353 */
    when ''vowkeeper'' then ''vow''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''oathsworn'' then ''vow'' end', 'when cls = ''oathsworn'' then ''vow'' when cls = ''twinsoul'' then ''souls'' end');
select pg_temp.patch('public.cm_top(jsonb)', 'case cm ->> ''k'' when ''vow'' then 10', 'case cm ->> ''k'' when ''riven'' then 6 /* v0353 */ when ''vow'' then 10');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''vow'' then jsonb_build_object', '    when ''souls'' then jsonb_build_object(''name'', ''Rest'', ''n'', public.cm_i(cm, ''n''), ''max'', 5)
    when ''kindred'' then jsonb_build_object(''name'', ''Rest'', ''n'', public.cm_i(cm, ''n''), ''max'', 5)
    when ''riven'' then jsonb_build_object(''name'', ''Grudge'', ''n'', public.cm_i(cm, ''n''), ''max'', 6)
    when ''vow'' then jsonb_build_object');

/* What the two of them are worth: the Day adds damage, the Night takes some off, and the hour of the world doubles one of the two. */
create or replace function public.soul_sum(cm jsonb) returns jsonb language plpgsql stable set search_path = public as $$
begin
  return cm || jsonb_build_object('dd', round(public.ct('soul_day') * case when cm ->> 'tm' = 'd' then 2 else 1 end + public.cm_x(cm, 'soul:day'), 4),
                                  'nn', round(public.ct('soul_night') * case when cm ->> 'tm' = 'n' then 2 else 1 end + public.cm_x(cm, 'soul:night'), 4));
end $$;
/* Both of them walk in; the one whose hour it is goes first. */
create or replace function public.soul_new(cm jsonb, p_hp numeric, p_max numeric, p_night boolean, p_scale numeric default 1) returns jsonb language plpgsql stable set search_path = public as $$
begin
  return public.soul_sum(cm || jsonb_build_object('a', case when p_night then 'n' else 'd' end, 'tm', case when p_night then 'n' else 'd' end,
    'oh', greatest(1, round(p_hp))::int, 'om', greatest(1, round(p_max))::int, 'rs', p_scale));
end $$;
/* Can they change places now? null when they can. */
create or replace function public.soul_refuse(cm jsonb, turn int) returns text language plpgsql immutable set search_path = public as $$
begin
  if cm is null or not cm ? 'oh' then return 'none'; end if;
  if public.cm_i(cm, 'al') > 0 or public.cm_i(cm, 'oh') <= 0 then return 'alone'; end if;
  if (cm ->> 'cg')::int = turn then return 'done'; end if;
  return null;
end $$;
/* They have changed places. p_hp is the health of the one that goes in, p_turn the turn that is used up (null when it was free). */
create or replace function public.soul_flip(cm jsonb, p_hp numeric, p_turn int) returns jsonb language plpgsql immutable set search_path = public as $$
declare n int := public.cm_i(cm, 'n');
begin
  cm := (cm - 'f') || jsonb_build_object('a', case when cm ->> 'a' = 'd' then 'n' else 'd' end, 'oh', greatest(0, round(p_hp))::int, 'n', 0);
  if p_turn is not null then cm := cm || jsonb_build_object('cg', p_turn); end if;
  if cm ->> 'k' <> 'riven' and n > 0 then cm := cm || jsonb_build_object('f', n); end if;
  return cm;
end $$;
/* The one who is out has fallen: the other one is all that is left. */
create or replace function public.soul_last(cm jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return (public.soul_flip(cm, 0, null) - 'sd' - 'oa') || '{"al": 1}';
end $$;
/* What a soul that comes out does to the foe with its Grudge, in attacks. */
create or replace function public.soul_blow(cm jsonb, p_force boolean) returns numeric language plpgsql stable set search_path = public as $$
begin
  return public.ct('soul_grudge') * public.cm_i(cm, 'n') * (1 + public.cm_x(cm, 'soul:grudge')) * case when p_force then public.ct('soul_burst') else 1 end;
end $$;
/* The end of a turn: the one inside heals and rests, or remembers. */
create or replace function public.soul_tick(cm jsonb) returns jsonb language plpgsql stable set search_path = public as $$
declare mx numeric := public.cm_i(cm, 'om');
begin
  cm := cm - 'hg';
  if public.cm_i(cm, 'al') > 0 then return cm; end if;
  return cm || jsonb_build_object('n', least(public.cm_top(cm), public.cm_i(cm, 'n') + 1),
    'oh', least(mx, public.cm_i(cm, 'oh') + round(mx * coalesce((cm ->> 'rs')::numeric, 1) * (public.ct('soul_rest') + case when cm ->> 'k' = 'kindred' then public.ct('soul_rest_kindred') else 0 end + public.cm_x(cm, 'soul:rest'))))::int);
end $$;
/* Is this skill a thing that only the one inside can do? */
create or replace function public.soul_other(cm jsonb, sk public.skills) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return coalesce(cm ? 'oh' and sk.fx ->> 'soul' <> cm ->> 'a' and public.cm_i(cm, 'sd') = 0, false);
end $$;
/* The mechanic as Auto-Battle should see it: a skill of the one inside can be chosen when they can still change places and the one inside is well enough. */
create or replace function public.soul_open(b public.battles) returns jsonb language plpgsql stable set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if cm ? 'oh' and public.soul_refuse(cm, b.turn) is null and public.cm_i(cm, 'oh') >= least(b.hero_max_hp * 0.3, b.hero_hp) then return cm || '{"sd": 1}'; end if;
  return cm;
end $$;

select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''vial'', ''mix'', ''oath'', ''forbid'']', '''vial'', ''mix'', ''oath'', ''forbid'', ''soul'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''', '  if cm ? ''oh'' then   /* v0353 */
    cm := public.soul_sum(cm);
    if x ? ''soul:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + (x ->> ''soul:start'')::int)); end if;
  end if;
  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''');
select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if k = ''hunger'' then', '  if cm ? ''oh'' then   /* v0353 */
    if cm ->> ''a'' = ''d'' or public.cm_i(cm, ''sd'') > 0 then m := m * (1 + (cm ->> ''dd'')::numeric); end if;
    if cm ? ''f'' then m := m * (1 + public.ct(''soul_fresh'') * public.cm_i(cm, ''f'') * (1 + public.cm_x(cm, ''soul:fresh''))); end if;
    if public.cm_i(cm, ''al'') > 0 then m := m * (1 + public.ct(''soul_alone'') + public.cm_x(cm, ''soul:alone'')); end if;
  end if;
  if k = ''hunger'' then');
select pg_temp.patch('public.cm_taken(jsonb)', '(case when cm ->> ''k'' = ''vow''', '(case when cm ? ''oh'' then (case when cm ->> ''a'' = ''n'' or public.cm_i(cm, ''sd'') > 0 then greatest(0.5, 1 - (cm ->> ''nn'')::numeric) else 1 end) * (case when public.cm_i(cm, ''sd'') > 0 then 0.5 else 1 end) /* v0353 */ when cm ->> ''k'' = ''vow''');
select pg_temp.patch('public.cm_hurt(jsonb, numeric, numeric, boolean)', '  if k = ''grit'' and (taken > 0 or blk) then', '  if cm ? ''oh'' and taken > 0 and public.cm_i(cm, ''al'') = 0 then   /* v0353 */
    if public.cm_i(cm, ''sd'') > 0 then cm := cm || jsonb_build_object(''oh'', greatest(1, public.cm_i(cm, ''oh'') - round(taken))::int); end if;   -- the other half
    if k = ''riven'' and not cm ? ''hg'' then cm := cm || jsonb_build_object(''hg'', 1, ''n'', least(public.cm_top(cm), n + 1)); end if;
  end if;
  if k = ''grit'' and (taken > 0 or blk) then');
select pg_temp.patch('public.cm_refuse(jsonb, public.skills, integer, numeric, numeric)', '  if sk.fx ? ''snap'' and', '  if public.soul_other(cm, sk) then return case when sk.fx ->> ''soul'' = ''d'' then format(''Only the Day can do it: %s'', sk.name) else format(''Only the Night can do it: %s'', sk.name) end; end if;   /* v0353 */
  if sk.fx ?| array[''side'', ''provoke''] and (not cm ? ''oh'' or public.cm_i(cm, ''al'') > 0) then return format(''%s needs both of you on your feet'', sk.name); end if;
  if sk.fx ? ''snap'' and');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ? ''kn'' and dmg then   /* v0352 */', '  if cm ? ''oh'' and dmg and sk.fx ? ''chorus'' and n > 0 and public.cm_i(cm, ''al'') = 0 then   /* v0353 */
    m := m * (1 + (sk.fx ->> ''chorus'')::numeric * n / (sk.mult * greatest(1, sk.hits)));
  end if;
  if cm ? ''kn'' and dmg then   /* v0352 */');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ? ''kn'' and kind = ''skill'' then   /* v0352 */', '  if cm ? ''oh'' then   /* v0353 */
    if dmg then cm := cm - ''f''; end if;
    if public.cm_i(cm, ''al'') = 0 then
      if public.cm_i(cm, ''sd'') > 0 and dmg and landed > 0 then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''twin'', ''m'', public.ct(''soul_side''))); end if;
      if kind = ''skill'' then
        if sk.fx ? ''tend'' then cm := cm || jsonb_build_object(''oh'', least(public.cm_i(cm, ''om''), public.cm_i(cm, ''oh'') + round(public.cm_i(cm, ''om'') * (sk.fx ->> ''tend'')::numeric * coalesce((cm ->> ''rs'')::numeric, 1)))::int); end if;
        if sk.fx ? ''wake'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + (sk.fx ->> ''wake'')::int)); end if;
        if sk.fx ? ''twin'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''twin'', ''m'', sk.fx -> ''twin'')); end if;
        if sk.fx ? ''change'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''change'')); end if;
      end if;
    end if;
  end if;
  if cm ? ''kn'' and kind = ''skill'' then   /* v0352 */');
select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  if cm ? ''kn'' then   /* v0352 */', '  if cm ? ''oh'' then   /* v0353 */
    if k = ''riven'' and n >= public.cm_top(cm) and public.cm_i(cm, ''al'') = 0 and public.cm_i(cm, ''sd'') = 0 then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''change'', ''force'', true));
    else cm := public.soul_tick(cm); end if;
  end if;
  if cm ? ''kn'' then   /* v0352 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when sk.fx ? ''breaks'' then case', '    when sk.fx ? ''chorus'' and cm ? ''oh'' and public.cm_i(cm, ''n'') >= 4 then 62   /* v0353 */
    when sk.fx ? ''breaks'' then case');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* They change places. p_why: turn (the free change), skill, force (a Grudge that would not wait). */
create or replace function public.soul_change(b public.battles, p_why text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); hp int := b.hero_hp; day boolean := cm ->> 'a' = 'd'; blow numeric; oa jsonb := cm -> 'oa'; d int; hm numeric := 1 + public.hn(b, 'heal_pow');
begin
  if public.cm_i(cm, 'al') > 0 or public.cm_i(cm, 'oh') <= 0 or hp <= 0 then return b; end if;
  blow := case when cm ->> 'k' = 'riven' then public.soul_blow(cm, p_why = 'force') else 0 end;
  if p_why = 'force' then hp := greatest(1, hp - round(b.hero_max_hp * public.ct('soul_push')))::int; end if;
  b.hero_hp := public.cm_i(cm, 'oh');
  select jsonb_object_agg(key, value) into cm from jsonb_each(b.h_state) where key in ('bleed', 'burn', 'poison');   -- what hurts one of them waits with it
  cm := (public.soul_flip(public.b_cm(b), hp, case when p_why = 'turn' then b.turn end) - 'oa') || case when cm is null then '{}'::jsonb else jsonb_build_object('oa', cm) end;
  b.h_state := ((b.h_state - 'bleed' - 'burn' - 'poison') || coalesce(oa, '{}'::jsonb)) || jsonb_build_object('cm', cm);
  b.log := b.log || case when p_why = 'force' then case when day then public.log_ev(b.turn, 'hero', 'l_soul_night_tears', '[]'::jsonb, 'The Night has heard enough. It tears its way out.')
                                                         else public.log_ev(b.turn, 'hero', 'l_soul_day_tears', '[]'::jsonb, 'The Day has heard enough. It tears its way out.') end
                         when day then public.log_ev(b.turn, 'hero', 'l_soul_night_out', '[]'::jsonb, 'The Day steps back, and the Night takes the body.')
                         else public.log_ev(b.turn, 'hero', 'l_soul_day_out', '[]'::jsonb, 'The Night steps back, and the Day takes the body.') end;
  if cm ->> 'k' = 'kindred' then
    if day then
      d := round(b.hero_max_hp * public.ct('soul_gift_shield') * (1 + public.cm_x(cm, 'soul:gift')) * hm)::int;
      b.shield := least(1000000000, b.shield::bigint + d)::int;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_soul_gift_shield', jsonb_build_array(d), format('The Day leaves something warm behind: a shield of %s.', d));
    else
      d := least(b.max_mana - b.mana, round(b.max_mana * public.ct('soul_gift_mana') * (1 + public.cm_x(cm, 'soul:gift'))))::int;
      if d > 0 then b.mana := b.mana + d; b.log := b.log || public.log_ev(b.turn, 'hero', 'l_soul_gift_mana', jsonb_build_array(d), format('The Night leaves a cool head behind: +%s mana.', d)); end if;
    end if;
  elsif blow > 0 then
    b := public.cm_m_dmg(b, public.hn(b, 'atk') * blow, case when day then 'shadow' else 'fire' end, case when day then 'The Night comes out swinging' else 'The Day comes out swinging' end);
  end if;
  return b;
end $$;
/* The one who is out has fallen. Is there anybody left? The line in the log waits until the blow is written (h_state.sf). */
create or replace function public.soul_fall(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if b.hero_hp > 0 or b.status <> 'active' or cm is null or not cm ? 'oh' or public.cm_i(cm, 'al') > 0 or public.cm_i(cm, 'oh') <= 0 then return b; end if;
  b.hero_hp := least(b.hero_max_hp, public.cm_i(cm, 'oh') + round(b.hero_max_hp * public.cm_x(cm, 'soul:last')))::int;
  b.h_state := ((b.h_state - 'bleed' - 'burn' - 'poison') || coalesce(cm -> 'oa', '{}'::jsonb)) || jsonb_build_object('cm', public.soul_last(cm), 'sf', cm -> 'a');
  return b;
end $$;
create or replace function public.soul_fell(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(b.h_state ? 'sf', false) then return b; end if;
  b.log := b.log || case when b.h_state ->> 'sf' = 'd' then public.log_ev(b.turn, 'monster', 'l_soul_day_fell', '[]'::jsonb, 'The Day falls. The Night stands up in its place, alone.')
                         else public.log_ev(b.turn, 'monster', 'l_soul_night_fell', '[]'::jsonb, 'The Night falls. The Day stands up in its place, alone.') end;
  b.h_state := b.h_state - 'sf';
  return b;
end $$;
/* The blow of the other soul. */
create or replace function public.soul_twin(b public.battles, p_x numeric) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); night boolean := cm ->> 'a' = 'd';
begin
  if b.status <> 'active' or b.monster_hp <= 0 or public.cm_i(cm, 'al') > 0 then return b; end if;
  return public.battle_hit(b, p_x * (1 + public.cm_x(cm, 'soul:twin')), false, case when night then 'The Night joins in and hits' else 'The Day joins in and hits' end, case when night then 'shadow' else 'fire' end);
end $$;
/* The health a hero takes home: what the two of them have left between them. */
create or replace function public.soul_hp(b public.battles) returns int language plpgsql immutable set search_path = public as $$
begin
  if b.h_state -> 'cm' ? 'oh' and b.hero_hp > 0 then return greatest(1, round((b.hero_hp + (b.h_state -> 'cm' ->> 'oh')::numeric) / 2))::int; end if;
  return b.hero_hp;
end $$;
/* The two things that take no turn: Side by Side of a Kindred, Say That Again of a Riven. */
create or replace function public.soul_kit(b public.battles, p_id text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s public.skills; no text;
begin
  select * into s from public.battle_skills(b) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  no := public.cm_refuse(cm, s, b.turn, b.hero_hp, b.hero_max_hp);
  if no is not null then raise exception '%', no; end if;
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  if s.fx ? 'side' then
    b := public.b_cm_set(b, cm || jsonb_build_object('sd', (s.fx ->> 'side')::int + public.cm_x(cm, 'soul:side')::int));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_soul_side', '[]'::jsonb, 'You both step out. For a moment there are two of you.');
  else
    b := public.cm_apply(b, jsonb_build_array(jsonb_build_object('t', 'hp_cost', 'p', s.fx -> 'hp_cost')));
    b := public.b_cm_set(b, cm || jsonb_build_object('n', least(public.cm_top(cm), public.cm_i(cm, 'n') + (s.fx ->> 'provoke')::int)));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_soul_provoke', jsonb_build_array(s.fx ->> 'provoke'), format('That will not be forgiven: +%s Grudge.', s.fx ->> 'provoke'));
  end if;
  return b;
end $$;

do $$ begin
  if to_regprocedure('public.battle_act_v0352(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0352; end if;
  if to_regprocedure('public.battle_use_skill_v0352(public.battles, public.skills)') is null then alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0352; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb; sk public.skills; no text; h numeric; o numeric; n int; lvl int; go boolean := false;
begin
  if b.hero ->> 'class' is distinct from 'twinsoul' then return public.battle_act_v0352(b, act); end if;
  cm := public.b_cm(b);
  if act = 'swap' then   -- takes no turn, once a turn
    if b.status <> 'active' then return b; end if;
    no := public.soul_refuse(cm, b.turn);
    if no is null then return public.soul_change(b, 'turn'); end if;
    if no = 'done' then raise exception 'You have changed places this turn already' using detail = public.err_ev('e_soul_done', '[]'::jsonb); end if;
    raise exception 'There is nobody left to change places with' using detail = public.err_ev('e_soul_alone', '[]'::jsonb);
  end if;
  if b.status <> 'active' or cm is null or not cm ? 'oh' or act like '%@%' or act like 'target:%' then return public.battle_act_v0352(b, act); end if;
  if act in ('skill:side_by_side', 'skill:say_that_again') then return public.soul_kit(b, substr(act, 7)); end if;
  if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
  if act like 'skill:%' then select * into sk from public.battle_skills(b) s where s.id = substr(act, 7); end if;

  if b.mode = 'auto' and act <> 'flee' and public.cm_i(cm, 'al') = 0 then   -- on instinct
    h := b.hero_hp::numeric / greatest(1, b.hero_max_hp); o := public.cm_i(cm, 'oh')::numeric / greatest(1, b.hero_max_hp); n := public.cm_i(cm, 'n'); lvl := coalesce((b.hero ->> 'level')::int, 1);
    if b.hero ->> 'role' = 'kindred' and lvl >= 10 and h > 0.15 and coalesce((b.skill_cds ->> 'side_by_side')::int, 0) = 0 and b.monster_hp > public.hn(b, 'atk') * 3 then
      b := public.soul_kit(b, 'side_by_side'); cm := public.b_cm(b);
    elsif b.hero ->> 'role' = 'riven' and lvl >= 10 and h > 0.5 and n <= 3 and coalesce((b.skill_cds ->> 'say_that_again')::int, 0) = 0 and b.monster_hp > public.hn(b, 'atk') then
      b := public.soul_kit(b, 'say_that_again'); cm := public.b_cm(b); n := public.cm_i(cm, 'n');
    end if;
    if public.soul_refuse(cm, b.turn) is null and not public.soul_other(cm, sk) then
      if h < 0.35 and o > h + 0.15 then
        go := true;   -- the one who is out has had enough, whatever it wanted to do
        if sk.fx ? 'soul' and public.cm_i(cm, 'sd') = 0 then act := 'attack'; sk := null; end if;
      elsif not coalesce(sk.fx ? 'soul', false) and not coalesce(sk.fx ? 'change', false) and act not in ('bandage', 'potion') then
        go := o > 0.35 and (n >= 3 or (n >= 1 and cm ->> 'k' = 'kindred' and act = 'attack') or (cm ->> 'a' = 'd' and public.m_heavy_now(b) and o > h - 0.1));
      end if;
    end if;
    if go then b := public.soul_change(b, 'turn'); cm := public.b_cm(b); if b.status <> 'active' then return b; end if; end if;
  end if;
  -- A skill of the one inside: they change places first.
  if sk.id is not null and public.soul_other(cm, sk) then
    no := public.soul_refuse(cm, b.turn);
    if no is null and coalesce((b.skill_cds ->> sk.id)::int, 0) = 0 and b.mana >= sk.mana and (b.group_id is not null or public.skill_in_reach(b, sk.kind)) then
      b := public.soul_change(b, 'turn'); if b.status <> 'active' then return b; end if;
    end if;
  end if;
  return public.battle_act_v0352(b, act);
end $$;
/* What heals the one who is out may reach the one inside as well. */
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); hp int := b.hero_hp; x numeric := public.cm_x(cm, 'soul:both'); a text := cm ->> 'a';
begin
  b := public.battle_use_skill_v0352(b, sk);
  if x > 0 and (sk.heal_pct > 0 or sk.drain_pct > 0) then
    cm := public.b_cm(b);
    if cm ->> 'a' = a and public.cm_i(cm, 'al') = 0 and b.hero_hp > hp then b := public.b_cm_set(b, cm || jsonb_build_object('oh', least(public.cm_i(cm, 'om'), public.cm_i(cm, 'oh') + round((b.hero_hp - hp) * x))::int)); end if;
  end if;
  return b;
end $$;
select pg_temp.patch('public.battle_hurt_v0345(public.battles, numeric, text, boolean)', '  -- Undying (Necromancer)', '  if b.hero_hp <= 0 and cm ? ''oh'' then b := public.soul_fall(b); end if;   /* v0353 */
  -- Undying (Necromancer)');
select pg_temp.patch('public.battle_h_tick(public.battles)', '      if b.hero_hp <= 0 then
        b.status := ''lost'';', '      if b.hero_hp <= 0 and hs -> ''cm'' ? ''oh'' then   /* v0353 */
        b.h_state := hs; b := public.soul_fell(public.soul_fall(b)); hs := b.h_state;
        exit when b.hero_hp > 0;
      end if;
      if b.hero_hp <= 0 then
        b.status := ''lost'';');
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.h_state -> ''cm'' ? ''ob'' and b.turn > 0', '  if b.h_state ? ''sf'' then b := public.soul_fell(b); end if;   /* v0353 */
  if b.h_state -> ''cm'' ? ''sd'' then b := public.b_cm_set(b, case when public.cm_i(public.b_cm(b), ''sd'') > 1 then public.b_cm(b) || jsonb_build_object(''sd'', public.cm_i(public.b_cm(b), ''sd'') - 1) else public.b_cm(b) - ''sd'' end); end if;
  if b.h_state -> ''cm'' ? ''ob'' and b.turn > 0');
select pg_temp.patch('public.battle_monster_strike(public.battles)', '  if done and b.status = ''active'' and (b.m_state -> ''fb''', '  if b.h_state ? ''sf'' then b := public.soul_fell(b); end if;   /* v0353 */
  if done and b.status = ''active'' and (b.m_state -> ''fb''');
select pg_temp.patch('public.battle_conclude(public.battles)', 'perform public.set_hp(c.id, b.hero_hp);', 'perform public.set_hp(c.id, public.soul_hp(b));');
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamp with time zone, timestamp with time zone, jsonb)', '''hp'', greatest(b.hero_hp, 0)', '''hp'', greatest(public.soul_hp(b), 0)');
select pg_temp.patch('public.fight_action_v0177(text)', 'p_action not like ''swear:%'' /* v0352 */', 'p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''unsworn'' then', '    elsif t = ''change'' then b := public.soul_change(b, case when x ? ''force'' then ''force'' else ''skill'' end);   /* v0353 */
    elsif t = ''twin'' then b := public.soul_twin(b, (x ->> ''m'')::numeric);
    elsif t = ''unsworn'' then');
-- Two people walk into every fight.
select pg_temp.patch('public.battle_cm_on_insert()', '  if c.class = ''oathsworn'' then   /* v0352 */', '  if c.class = ''twinsoul'' then   /* v0353 */
    new.h_state := new.h_state || jsonb_build_object(''cm'', public.soul_new(new.h_state -> ''cm'', new.hero_hp, new.hero_max_hp, public.world_night(coalesce(new.started_at, now()))));
  end if;
  if c.class = ''oathsworn'' then   /* v0352 */');

/* Is this the moment for a skill of a Twinsoul? */
create or replace function public.soul_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
declare cm jsonb; o numeric;
begin
  if b.hero ->> 'class' is distinct from 'twinsoul' then return true; end if;
  if s.fx ?| array['side', 'provoke'] then return false; end if;   -- done for free (battle_act)
  cm := public.b_cm(b); o := public.cm_i(cm, 'oh')::numeric / greatest(1, b.hero_max_hp);
  if s.fx ? 'change' then return public.cm_i(cm, 'al') > 0 or o > 0.3 or o > b.hero_hp::numeric / greatest(1, b.hero_max_hp); end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', 'public.cm_refuse(public.b_cm(b), s, b.turn', 'public.cm_refuse(public.soul_open(b) /* v0353 */, s, b.turn');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'public.cm_refuse(public.b_cm(b), x, b.turn', 'public.cm_refuse(public.soul_open(b) /* v0353 */, x, b.turn');
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.oath_wise(b, s)   /* v0352 */', '     and public.oath_wise(b, s)   /* v0352 */
     and public.soul_wise(b, s)   /* v0353 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''vowkeeper'' then 1.2', 'when ''kindred'' then 1.0 when ''riven'' then 1.0 /* v0353 */ when ''vowkeeper'' then 1.2');
create or replace function public.soul_ring_hp(lvl int) returns numeric language plpgsql stable set search_path = public as $$
begin
  return public.ct('soul_ring_hp') + public.ct('soul_ring_hp_level') * greatest(0, lvl - 20);
end $$;
create or replace function public.soul_change_p(p public.pvp_fights, i int, ti int, p_why text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; hp numeric := public.pvp_fn(f, 'hp'); day boolean := cm ->> 'a' = 'd'; blow numeric; d int; inn text; outt text;
begin
  if public.cm_i(cm, 'al') > 0 or public.cm_i(cm, 'oh') <= 0 or hp <= 0 or f ->> 'out' is not null then return p; end if;
  blow := case when cm ->> 'k' = 'riven' then public.soul_blow(cm, p_why = 'force') * public.ct('soul_ring') else 0 end;
  if p_why = 'force' then hp := greatest(1, hp - round(public.pvp_fn(f, 'max') * public.ct('soul_push'))); end if;
  p := public.pvp_put(p, i, jsonb_build_object('hp', public.cm_i(cm, 'oh'), 'dots', coalesce(cm -> 'oa' -> 'dots', '[]'::jsonb),
         'cm', public.soul_flip(cm, hp, case when p_why = 'turn' then (p.state ->> 'round')::int end) || jsonb_build_object('oa', jsonb_build_object('dots', coalesce(f -> 'dots', '[]'::jsonb)))));
  p := public.pvp_say(p, f ->> 'side', case when p_why = 'force' then case when day then format('%s: the Night tears its way out.', f ->> 'name') else format('%s: the Day tears its way out.', f ->> 'name') end
         else case when day then format('%s: the Day steps back, and the Night takes the body.', f ->> 'name') else format('%s: the Night steps back, and the Day takes the body.', f ->> 'name') end end);
  if cm ->> 'k' = 'kindred' then
    if day then p := public.cm_apply_p(p, i, ti, jsonb_build_array(jsonb_build_object('t', 'shield', 'p', public.ct('soul_gift_shield') * (1 + public.cm_x(cm, 'soul:gift')))));
    else p := public.cm_apply_p(p, i, ti, jsonb_build_array(jsonb_build_object('t', 'mana', 'p', public.ct('soul_gift_mana') * (1 + public.cm_x(cm, 'soul:gift'))))); end if;
  elsif blow > 0 and ti is not null and p.state -> 'f' -> ti ->> 'out' is null then
    p := public.pvp_hit(p, i, ti, blow, false, case when day then format('The Night of %s comes out swinging and hits', f ->> 'name') else format('The Day of %s comes out swinging and hits', f ->> 'name') end, case when day then 'shadow' else 'fire' end, true);
    p := public.pvp_check_end(p);
  end if;
  return p;
end $$;
create or replace function public.soul_fall_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm';
begin
  if cm is null or not cm ? 'oh' or public.cm_i(cm, 'al') > 0 or public.cm_i(cm, 'oh') <= 0 or public.pvp_fn(f, 'hp') > 0 then return p; end if;
  p := public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', least(public.pvp_fn(f, 'max'), public.cm_i(cm, 'oh') + round(public.pvp_fn(f, 'max') * public.cm_x(cm, 'soul:last') * public.pvp_heal_scale())),
         'dots', coalesce(cm -> 'oa' -> 'dots', '[]'::jsonb), 'cm', public.soul_last(cm)));
  return public.pvp_say(p, f ->> 'side', case when cm ->> 'a' = 'd' then format('%s: the Day falls. The Night stands up in its place, alone.', f ->> 'name') else format('%s: the Night falls. The Day stands up in its place, alone.', f ->> 'name') end);
end $$;
create or replace function public.soul_twin_p(p public.pvp_fights, ai int, ti int, p_x numeric) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; cm jsonb := f -> 'cm'; night boolean := cm ->> 'a' = 'd';
begin
  if ti is null or p.status <> 'active' or p.state -> 'f' -> ti ->> 'out' is not null or f ->> 'out' is not null or public.cm_i(cm, 'al') > 0 then return p; end if;
  p := public.pvp_hit(p, ai, ti, p_x * (1 + public.cm_x(cm, 'soul:twin')) * public.ct('soul_ring'), false, case when night then format('The Night of %s joins in and hits', f ->> 'name') else format('The Day of %s joins in and hits', f ->> 'name') end, case when night then 'shadow' else 'fire' end, true);
  return public.pvp_check_end(p);
end $$;
create or replace function public.soul_kit_p(p public.pvp_fights, i int, p_id text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; s public.skills; no text;
begin
  select * into s from public.pvp_skills((f ->> 'id')::uuid) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  no := public.cm_refuse(cm, s, (p.state ->> 'round')::int, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max'));
  if no is not null then raise exception '%', no; end if;
  p := public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  if s.fx ? 'side' then
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('sd', (s.fx ->> 'side')::int + public.cm_x(cm, 'soul:side')::int)));
    return public.pvp_say(p, f ->> 'side', format('%s: both of them step out. For a moment there are two.', f ->> 'name'));
  end if;
  p := public.cm_apply_p(p, i, null, jsonb_build_array(jsonb_build_object('t', 'hp_cost', 'p', s.fx -> 'hp_cost')));
  p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', least(public.cm_top(cm), public.cm_i(cm, 'n') + (s.fx ->> 'provoke')::int))));
  return public.pvp_say(p, f ->> 'side', format('%s says something that will not be forgiven: +%s Grudge.', f ->> 'name', s.fx ->> 'provoke'));
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0352(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0352; end if;
  if to_regprocedure('public.pvp_use_skill_v0352(public.pvp_fights, integer, integer, public.skills)') is null then alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0352; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; cm jsonb := f -> 'cm'; sk public.skills; no text; ti int; rd int := (p.state ->> 'round')::int; h numeric; o numeric; n int;
begin
  if p.status <> 'active' or cm is null or not cm ? 'oh' or act = 'yield' then return public.pvp_do_v0352(p, ai, act, p_target); end if;
  ti := public.pvp_target(p, ai, coalesce(p_target, -1));
  if act = 'swap' then
    no := public.soul_refuse(cm, rd);
    if no is null then return public.soul_change_p(p, ai, ti, 'turn'); end if;
    if no = 'done' then raise exception 'You have changed places this turn already' using detail = public.err_ev('e_soul_done', '[]'::jsonb); end if;
    raise exception 'There is nobody left to change places with' using detail = public.err_ev('e_soul_alone', '[]'::jsonb);
  end if;
  if act in ('skill:side_by_side', 'skill:say_that_again') then return public.soul_kit_p(p, ai, substr(act, 7)); end if;
  if act like 'skill:%' then select * into sk from public.pvp_skills((f ->> 'id')::uuid) s where s.id = substr(act, 7); end if;
  if coalesce((f ->> 'ai')::boolean, false) and public.cm_i(cm, 'al') = 0 then   -- on instinct
    h := public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max')); o := public.cm_i(cm, 'oh') / greatest(1, public.pvp_fn(f, 'max')); n := public.cm_i(cm, 'n');
    if f ->> 'role' = 'kindred' and public.pvp_fn(f, 'level') >= 10 and coalesce((f -> 'cds' ->> 'side_by_side')::int, 0) = 0 then p := public.soul_kit_p(p, ai, 'side_by_side');
    elsif f ->> 'role' = 'riven' and public.pvp_fn(f, 'level') >= 10 and h > 0.4 and n <= 3 and coalesce((f -> 'cds' ->> 'say_that_again')::int, 0) = 0 then p := public.soul_kit_p(p, ai, 'say_that_again'); n := n + 3; end if;
    if public.soul_refuse(cm, rd) is null and not coalesce(sk.fx ? 'soul', false) and not coalesce(sk.fx ? 'change', false) and ((h < 0.35 and o > h + 0.15) or (o > 0.35 and n >= 3)) then
      p := public.soul_change_p(p, ai, ti, 'turn'); if p.status <> 'active' then return p; end if;
    end if;
    cm := p.state -> 'f' -> ai -> 'cm';
  end if;
  if sk.id is not null and public.soul_other(cm, sk) and public.soul_refuse(cm, rd) is null and coalesce((f -> 'cds' ->> sk.id)::int, 0) = 0 and public.pvp_fn(p.state -> 'f' -> ai, 'mana') >= sk.mana
     and public.pvp_skill_reach(p, p.state -> 'f' -> ai, sk.kind) then
    p := public.soul_change_p(p, ai, ti, 'turn'); if p.status <> 'active' then return p; end if;
  end if;
  return public.pvp_do_v0352(p, ai, act, p_target);
end $$;
create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; x numeric := public.cm_x(f -> 'cm', 'soul:both'); f1 jsonb; g numeric;
begin
  p := public.pvp_use_skill_v0352(p, ai, ti, sk);
  if x > 0 and (sk.heal_pct > 0 or sk.drain_pct > 0) then
    f1 := p.state -> 'f' -> ai; g := public.pvp_fn(f1, 'hp') - public.pvp_fn(f, 'hp');
    if g > 0 and f1 -> 'cm' ->> 'a' = f -> 'cm' ->> 'a' and public.cm_i(f1 -> 'cm', 'al') = 0 then
      p := public.pvp_put(p, ai, jsonb_build_object('cm', (f1 -> 'cm') || jsonb_build_object('oh', least(public.cm_i(f1 -> 'cm', 'om'), public.cm_i(f1 -> 'cm', 'oh') + round(g * x))::int)));
    end if;
  end if;
  return p;
end $$;
select pg_temp.patch('public.pvp_act(bigint, text, integer)', 'if p_action not like ''swear:%'' /* v0352 */', 'if p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */');
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''unsworn'' then', '    elsif tx = ''change'' then p := public.soul_change_p(p, ai, ti, case when x ? ''force'' then ''force'' else ''skill'' end);   /* v0353 */
    elsif tx = ''twin'' then p := public.soul_twin_p(p, ai, ti, (x ->> ''m'')::numeric);
    elsif tx = ''unsworn'' then');
select pg_temp.patch('public.pvp_hit_v0185(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  -- Undying (Necromancer).', '  if p.state -> ''f'' -> ti ->> ''out'' = ''ko'' then p := public.soul_fall_p(p, ti); end if;   /* v0353 */
  -- Undying (Necromancer).');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    p := public.pvp_put(p, i, jsonb_build_object(''dots'', keep));', '    p := public.pvp_put(p, i, jsonb_build_object(''dots'', keep));
    if public.pvp_fn(p.state -> ''f'' -> i, ''hp'') <= 0 then p := public.soul_fall_p(p, i); end if;   /* v0353 */');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    if f -> ''cm'' ? ''ob'' then p := public.oath_watch_p(p, i);', '    if f -> ''cm'' ? ''sd'' then   /* v0353 */
      p := public.pvp_put(p, i, jsonb_build_object(''cm'', case when public.cm_i(f -> ''cm'', ''sd'') > 1 then (f -> ''cm'') || jsonb_build_object(''sd'', public.cm_i(f -> ''cm'', ''sd'') - 1) else (f -> ''cm'') - ''sd'' end)); f := p.state -> ''f'' -> i;
    end if;
    if f -> ''cm'' ? ''ob'' then p := public.oath_watch_p(p, i);');
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', '    if c.class = ''oathsworn'' then   /* v0352', '    if c.class = ''twinsoul'' then   /* v0353: short fights at high levels leave the second soul no time to rest, long ones at low levels leave it plenty */
      f := f || jsonb_build_object(''hp'', round(public.pvp_fn(f, ''hp'') * public.soul_ring_hp(public.pvp_fn(f, ''level'')::int)), ''max'', round(public.pvp_fn(f, ''max'') * public.soul_ring_hp(public.pvp_fn(f, ''level'')::int)));
      f := f || jsonb_build_object(''cm'', public.soul_new(f -> ''cm'', public.pvp_fn(f, ''hp''), public.pvp_fn(f, ''max''), public.world_night(now()), public.pvp_heal_scale()));
    end if;
    if c.class = ''oathsworn'' then   /* v0352');
/* The part of their health a fighter has left, when the sand runs out: both souls count. */
create or replace function public.ring_left(f jsonb) returns numeric language plpgsql immutable set search_path = public as $$
begin
  if f -> 'cm' ? 'oh' then return (public.pvp_fn(f, 'hp') + public.cm_i(f -> 'cm', 'oh')) / (2 * greatest(1, public.pvp_fn(f, 'max'))); end if;
  return public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max'));
end $$;
select pg_temp.patch('public.pvp_time_up(public.pvp_fights)', 'avg(public.pvp_fn(f, ''hp'') / greatest(1, public.pvp_fn(f, ''max'')))', 'avg(public.ring_left(f))');
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)', 'public.cm_refuse(f -> ''cm'', s,', 'public.cm_refuse(case when f -> ''cm'' ? ''oh'' and public.soul_refuse(f -> ''cm'', (p.state ->> ''round'')::int) is null then (f -> ''cm'') || ''{"sd": 1}'' else f -> ''cm'' end /* v0353 */, s,');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when s.fx ? ''vent'' then', '       + case when f -> ''cm'' ? ''oh'' then case when s.fx ?| array[''side'', ''provoke''] then -500 when s.fx ? ''change'' and s.mult = 0 then -60 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0353 */
       + case when s.fx ? ''vent'' then');
-- ---- Ukrainian (written by scripts/l10n0263/gen.mjs) ----
-- Interface, patch notes and journal lines (148)
with t(k, uk, src) as (values
  ('only the Night can do it', 'це вміє лише Ніч', 'only the Night can do it'),
  ('only the Day can do it', 'це вміє лише День', 'only the Day can do it'),
  ('⇄ the Night comes out for it', '⇄ для цього вийде Ніч', '⇄ the Night comes out for it'),
  ('⇄ the Day comes out for it', '⇄ для цього вийде День', '⇄ the Day comes out for it'),
  ('+{0}% of attack from the Grudge', '+{0}% атаки від Образи', '+{0}% of attack from the Grudge'),
  ('+{0}% of attack from the Rest', '+{0}% атаки від Спочинку', '+{0}% of attack from the Rest'),
  ('the other one adds {0}% of attack', 'друга душа додає {0}% атаки', 'the other one adds {0}% of attack'),
  ('⇄ you change places after it', '⇄ після цього ви міняєтеся місцями', '⇄ you change places after it'),
  ('it takes both of you', 'потрібні ви обоє', 'it takes both of you'),
  ('🌗 Two souls: the Day and the Night', '🌗 Дві душі: День і Ніч', '🌗 Two souls: the Day and the Night'),
  ('<strong>One body, two people.</strong> A Twinsoul is the Day and the Night. Each of them has a health bar of its own, as long as yours. One is out and fights, the other one is inside. You fall only when both have fallen.', '<strong>Одне тіло, двоє людей.</strong> У Двоєдушцеві живуть День і Ніч. У кожної душі своя смуга здоров''я, така сама довга, як ваша. Одна назовні й б''ється, друга всередині. Ви падаєте лише тоді, коли впали обидві.', '<strong>One body, two people.</strong> A Twinsoul is the Day and the Night. Each of them has a health bar of its own, as long as yours. One is out and fights, the other one is inside. You fall only when both have fallen.'),
  ('<strong>Changing places</strong> (key C) takes no turn. You can do it once a turn. Bleeding, burning and poison stay with the one who caught them: inside, they wait.', '<strong>Помінятися місцями</strong> (клавіша C) можна раз на хід, і хід на це не йде. Кровотеча, горіння й отрута лишаються з тією душею, яка їх дістала: всередині вони чекають.', '<strong>Changing places</strong> (key C) takes no turn. You can do it once a turn. Bleeding, burning and poison stay with the one who caught them: inside, they wait.'),
  ('<strong>The Day</strong> hits 10% harder. <strong>The Night</strong> takes 10% less damage. By day the first number doubles, by night the second, and the one whose hour it is starts the fight.', '<strong>День</strong> б''є на 10% дужче. <strong>Ніч</strong> отримує на 10% менше шкоди. Удень подвоюється перше число, уночі друге, а бій починає та душа, чия зараз пора.', '<strong>The Day</strong> hits 10% harder. <strong>The Night</strong> takes 10% less damage. By day the first number doubles, by night the second, and the one whose hour it is starts the fight.'),
  ('<strong>Whose skill it is.</strong> A sun means that only the Day can do it, a moon that only the Night can. Press a skill of the one inside, and they change places for it. If they have changed places this turn already, the skill is closed until the next one.', '<strong>Чиє це вміння.</strong> Сонце на вмінні: його вміє лише День. Місяць: лише Ніч. Натисніть уміння душі, яка всередині, і вони поміняються місцями заради нього. Якщо цього ходу вони вже мінялися, вміння закрите до наступного.', '<strong>Whose skill it is.</strong> A sun means that only the Day can do it, a moon that only the Night can. Press a skill of the one inside, and they change places for it. If they have changed places this turn already, the skill is closed until the next one.'),
  ('<strong>Inside.</strong> The one inside heals 3% of your max HP every turn and gains 1 <strong>Rest</strong>, 5 at most. When it comes out, its first blow is 10% stronger for each.', '<strong>Усередині.</strong> Душа всередині щоходу відновлює 3% ваших макс. ОЗ і отримує 1 <strong>Спочинку</strong>, щонайбільше 5. Коли вона виходить, її перший удар на 10% сильніший за кожну одиницю.', '<strong>Inside.</strong> The one inside heals 3% of your max HP every turn and gains 1 <strong>Rest</strong>, 5 at most. When it comes out, its first blow is 10% stronger for each.'),
  ('<strong>Kindred.</strong> The one inside heals 4%. Whoever goes in leaves something behind: the Day a shield of 6% of your max HP, the Night 5% of your mana. <strong>Side by Side</strong> (key V, level 10) brings both of you out for two turns: every skill is open, the damage you take is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn and no mana.', '<strong>Злагода.</strong> Душа всередині відновлює 4%. Хто йде всередину, лишає щось по собі: від Дня зостається щит у 6% ваших макс. ОЗ, від Ночі 5% вашої мани. <strong>Пліч-о-пліч</strong> (клавіша V, рівень 10) виводить вас обох назовні на два ходи: відкриті всі вміння, отримана шкода ділиться навпіл, а друга душа додає 40% вашої атаки до кожного вашого удару. Ні ходу, ні мани це не коштує.', '<strong>Kindred.</strong> The one inside heals 4%. Whoever goes in leaves something behind: the Day a shield of 6% of your max HP, the Night 5% of your mana. <strong>Side by Side</strong> (key V, level 10) brings both of you out for two turns: every skill is open, the damage you take is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn and no mana.'),
  ('<strong>Riven.</strong> The one inside gathers <strong>Grudge</strong> instead of Rest: 1 a turn, and 1 more in a turn when you are hit, 6 at most. When it comes out, it strikes at once for 18% of your attack for each: fire from the Day, shadow from the Night. At 6 it breaks out by itself, half again as hard, and pushes the other one in, which costs 5% of your max HP. <strong>Say That Again</strong> (key V, level 10) adds 3 Grudge for 6% of your max HP, and takes no turn.', '<strong>Розбрат.</strong> Душа всередині збирає не Спочинок, а <strong>Образу</strong>: 1 за хід і ще 1 за хід, коли по вас влучили, щонайбільше 6. Коли вона виходить, то одразу б''є на 18% вашої атаки за кожну одиницю: День вогнем, Ніч темрявою. На 6 вона виривається сама, в півтора раза дужче, і заштовхує другу душу всередину, а це коштує 5% ваших макс. ОЗ. <strong>Ану повтори</strong> (клавіша V, рівень 10) додає 3 Образи за 6% ваших макс. ОЗ, і хід на це не йде.', '<strong>Riven.</strong> The one inside gathers <strong>Grudge</strong> instead of Rest: 1 a turn, and 1 more in a turn when you are hit, 6 at most. When it comes out, it strikes at once for 18% of your attack for each: fire from the Day, shadow from the Night. At 6 it breaks out by itself, half again as hard, and pushes the other one in, which costs 5% of your max HP. <strong>Say That Again</strong> (key V, level 10) adds 3 Grudge for 6% of your max HP, and takes no turn.'),
  ('<strong>The last one.</strong> When one of them falls, the other stands up at once. It fights alone: 15% harder, but there is nobody to change places with, nobody rests, and half of the skills are gone. After the fight both are there again, and your health is what the two of them had left between them.', '<strong>Остання.</strong> Коли одна душа падає, друга одразу встає. Вона б''ється сама: на 15% дужче, але мінятися місцями вже ні з ким, ніхто не відпочиває, а половини вмінь немає. Після бою обидві знову на місці, а ваше здоров''я дорівнює тому, що лишилося в них на двох.', '<strong>The last one.</strong> When one of them falls, the other stands up at once. It fights alone: 15% harder, but there is nobody to change places with, nobody rests, and half of the skills are gone. After the fight both are there again, and your health is what the two of them had left between them.'),
  ('<strong>In the ring</strong> your rival sees who is out and how the one inside is doing. When the time runs out, the health of both counts.', '<strong>На арені</strong> суперник бачить, хто назовні і як ведеться душі всередині. Коли час спливає, рахується здоров''я обох.', '<strong>In the ring</strong> your rival sees who is out and how the one inside is doing. When the time runs out, the health of both counts.'),
  ('<strong>Auto-Battle</strong> changes places for a skill it wants, to use up Rest or Grudge, when a heavy blow is coming, and when the one who is out is badly hurt.', '<strong>Автобій</strong> міняє душі місцями заради потрібного вміння, щоб використати Спочинок чи Образу, перед важким ударом і тоді, коли душі назовні вже зовсім зле.', '<strong>Auto-Battle</strong> changes places for a skill it wants, to use up Rest or Grudge, when a heavy blow is coming, and when the one who is out is badly hurt.'),
  ('<strong>Twinblade and two-sided hood.</strong> The twinblade is the Twinsoul''s: two-handed, one handle with a blade at each end. It hits with Spirit, and with half of your Agility on top. Reach 2, strikes twice 5% more often, +2% dodge. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The hood is light headgear with Spirit and Agility, in all ten tiers.', '<strong>Двоклинок і двобічний каптур.</strong> Двоклинок належить Двоєдушцям: дворучний, одне руків''я й по клинку з кожного кінця. Б''є Духом, а на додачу й половиною вашої Спритності. Дальність 2, на 5% частіше б''є двічі, +2% ухилення. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Каптур належить до легких головних уборів, дає Дух і Спритність і має всі десять ступенів.', '<strong>Twinblade and two-sided hood.</strong> The twinblade is the Twinsoul''s: two-handed, one handle with a blade at each end. It hits with Spirit, and with half of your Agility on top. Reach 2, strikes twice 5% more often, +2% dodge. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The hood is light headgear with Spirit and Agility, in all ten tiers.'),
  ('<strong>Twinsoul:</strong> Spirit for everything: your twinblade hits with it, and it brings mana and stronger heals. Then Vitality, which counts for both of you, and Agility where your armor asks for it. Carry skills of the Day and of the Night in equal parts, so there is always a reason to change. A Kindred changes every three turns or so; a Riven lets the Grudge grow to five, and never forgets that at six nobody will ask.', '<strong>Двоєдушець:</strong> Дух для всього: ним б''є ваш двоклинок, він дає ману й сильніше лікування. Далі Живучість, бо вона рахується для обох душ, і Спритність, коли її просить броня. Беріть уміння Дня й уміння Ночі порівну, щоб завжди була причина помінятися. Злагода міняється десь раз на три ходи; Розбрат дає Образі вирости до п''яти й не забуває, що на шести вже ніхто не питатиме.', '<strong>Twinsoul:</strong> Spirit for everything: your twinblade hits with it, and it brings mana and stronger heals. Then Vitality, which counts for both of you, and Agility where your armor asks for it. Carry skills of the Day and of the Night in equal parts, so there is always a reason to change. A Kindred changes every three turns or so; a Riven lets the Grudge grow to five, and never forgets that at six nobody will ask.'),
  ('Two-handed swords, vowblades, twinblades, mauls and warpicks; short spears and quarterstaves; scythes and totems', 'Дворучні мечі, мечі клятви, двоклинки, кувалди й бойові кирки; короткі списи й бойові палиці; коси й тотеми', 'Two-handed swords, vowblades, twinblades, mauls and warpicks; short spears and quarterstaves; scythes and totems'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2) and twinblades (two-handed, Spirit, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2) і двоклинки (дворучні, Дух, дальність 2). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2) and twinblades (two-handed, Spirit, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades and twinblades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви й двоклинки), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades and twinblades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades and twinblades, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви й двоклинки, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades and twinblades, heavy and medium armor, every shield (spiked ones too).'),
  ('Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade.', 'Запас мани, її повернення щоходу в бою, сильніші лікування й щити. Атака двоклинком.', 'Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade.'),
  ('Priest, Bard, Twinsoul, casters', 'Жрець, Бард, Двоєдушець, усі, хто чаклує', 'Priest, Bard, Twinsoul, casters'),
  ('Two souls', 'Дві душі', 'Two souls'),
  ('The Day and the Night share your body. Each has a health bar of its own, and you only fall when both have fallen. Once a turn they can change places, and it takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it.', 'День і Ніч ділять ваше тіло. У кожної душі своя смуга здоров''я, і ви падаєте лише тоді, коли впали обидві. Раз на хід вони можуть помінятися місцями, і хід на це не йде. Душа всередині лікується, а її кровотеча, горіння й отрута чекають разом з нею.', 'The Day and the Night share your body. Each has a health bar of its own, and you only fall when both have fallen. Once a turn they can change places, and it takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it.'),
  ('A skill with a sun belongs to the Day, one with a moon to the Night. Press a skill of the one inside and they change places for it.', 'Уміння із сонцем належить Дню, з місяцем Ночі. Натисніть уміння душі, яка всередині, і вони поміняються місцями заради нього.', 'A skill with a sun belongs to the Day, one with a moon to the Night. Press a skill of the one inside and they change places for it.'),
  ('The one inside gathers Rest, and its first blow is 10% stronger for each. Inside a Riven it gathers Grudge instead, one more for every turn in which you are hit, and strikes with all of it when it comes out. At 6 it breaks out by itself, half again as hard, and the one it pushes in loses 5% of its health.', 'Душа всередині збирає Спочинок, і її перший удар на 10% сильніший за кожну одиницю. У Розбрату вона збирає натомість Образу, на одну більше за кожен хід, коли по вас влучили, і б''є всією Образою, щойно вийде. На 6 вона виривається сама, в півтора раза дужче, а заштовхнута душа втрачає 5% здоров''я.', 'The one inside gathers Rest, and its first blow is 10% stronger for each. Inside a Riven it gathers Grudge instead, one more for every turn in which you are hit, and strikes with all of it when it comes out. At 6 it breaks out by itself, half again as hard, and the one it pushes in loses 5% of its health.'),
  ('The Day', 'День', 'The Day'),
  ('The Night', 'Ніч', 'The Night'),
  ('has fallen', 'душа впала', 'has fallen'),
  ('is out', 'назовні', 'is out'),
  ('inside', 'всередині', 'inside'),
  ('you have changed places this turn', 'цього ходу ви вже мінялися', 'you have changed places this turn'),
  ('a blow of {0}% of attack', 'удар на {0}% атаки', 'a blow of {0}% of attack'),
  ('no Grudge, no blow', 'без Образи нема й удару', 'no Grudge, no blow'),
  ('its first blow +{0}%', 'перший удар +{0}%', 'its first blow +{0}%'),
  ('not rested yet', 'ще без спочинку', 'not rested yet'),
  ('leaves a shield of {0}% HP', 'лишає щит у {0}% ОЗ', 'leaves a shield of {0}% HP'),
  ('leaves {0}% mana', 'лишає {0}% мани', 'leaves {0}% mana'),
  ('{0} of {1} HP', '{0} з {1} ОЗ', '{0} of {1} HP'),
  ('It will be there again after the fight.', 'Після бою вона знову буде тут.', 'It will be there again after the fight.'),
  ('−{0}% damage taken', '−{0}% отриманої шкоди', '−{0}% damage taken'),
  ('In its own hour of the world it is twice as good', 'У свою пору доби вона вдвічі сильніша', 'In its own hour of the world it is twice as good'),
  ('its hour', 'зараз пора', 'its hour'),
  ('Grudge', 'Образа', 'Grudge'),
  ('Rest', 'Спочинок', 'Rest'),
  ('+{0}% HP a turn', '+{0}% ОЗ за хід', '+{0}% HP a turn'),
  ('its wounds wait', 'рани чекають', 'its wounds wait'),
  ('Alone', 'Наодинці', 'Alone'),
  ('Side by Side', 'Пліч-о-пліч', 'Side by Side'),
  ('+{0}% damage, and half of the skills', '+{0}% шкоди й половина вмінь', '+{0}% damage, and half of the skills'),
  ('Every skill is open, the damage is shared, and the other one adds {0}% of attack to each blow. {1} left.', 'Відкриті всі вміння, шкода ділиться навпіл, а друга душа додає {0}% атаки до кожного удару. Лишилося: {1}.', 'Every skill is open, the damage is shared, and the other one adds {0}% of attack to each blow. {1} left.'),
  ('Rested: the next blow +{0}%', 'Спочинок позаду: наступний удар +{0}%', 'Rested: the next blow +{0}%'),
  ('It will not wait any longer: it breaks out at the end of this turn.', 'Вона більше не чекатиме: вирветься наприкінці цього ходу.', 'It will not wait any longer: it breaks out at the end of this turn.'),
  ('The Day is out. The Night is listening.', 'День назовні. Ніч слухає.', 'The Day is out. The Night is listening.'),
  ('The Night is out. The Day is asleep, or says so.', 'Ніч назовні. День спить, принаймні так каже.', 'The Night is out. The Day is asleep, or says so.'),
  ('Key C. Takes no turn, once a turn.', 'Клавіша C. Раз на хід, самого ходу не забирає.', 'Key C. Takes no turn, once a turn.'),
  ('Let the Night out', 'Випустити Ніч', 'Let the Night out'),
  ('Let the Day out', 'Випустити День', 'Let the Day out'),
  ('+{0} Grudge for {1}% HP', '+{0} Образи за {1}% ОЗ', '+{0} Grudge for {1}% HP'),
  ('both of you, takes no turn', 'обидві душі, без ходу', 'both of you, takes no turn'),
  ('the Day', 'День', 'the Day'),
  ('the Night', 'Ніч', 'the Night'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades and twinblades. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви й двоклинки. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades and twinblades. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Ilse and Otto', 'Ільза й Отто', 'Ilse and Otto'),
  ('Otto until dark, Ilse after it. They share a house, a chair and a pair of boots, and leave each other notes about the crumbs.', 'До темряви Отто, після неї Ільза. У них один дім, один стілець і одні чоботи на двох, а ще вони лишають одне одному записки про крихти.', 'Otto until dark, Ilse after it. They share a house, a chair and a pair of boots, and leave each other notes about the crumbs.'),
  ('Twinblades; light armor, the two-sided hood', 'Двоклинки; легка броня, двобічний каптур', 'Twinblades; light armor, the two-sided hood'),
  ('Whoever has rested comes out stronger; whoever goes in leaves something for the other.', 'Хто відпочине, виходить сильнішим; хто йде всередину, лишає щось для іншого.', 'Whoever has rested comes out stronger; whoever goes in leaves something for the other.'),
  ('The soul inside gains 1 Rest every turn (max 5) and heals 4% of your max HP. When you change places, the first blow of the one who comes out is 10% stronger for each Rest. The Day leaves a shield of 6% of your max HP behind, the Night 5% of your mana. Side by Side (level 10) brings both of you out for two turns: every skill is open, the damage is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn.', 'Душа всередині щоходу отримує 1 Спочинку (макс. 5) і відновлює 4% ваших макс. ОЗ. Коли ви міняєтеся місцями, перший удар душі, що вийшла, на 10% сильніший за кожну одиницю Спочинку. Від Дня зостається щит у 6% ваших макс. ОЗ, від Ночі 5% вашої мани. Пліч-о-пліч (рівень 10) виводить вас обох на два ходи: відкриті всі вміння, шкода ділиться навпіл, а друга душа додає 40% вашої атаки до кожного вашого удару. Хід на це не йде.', 'The soul inside gains 1 Rest every turn (max 5) and heals 4% of your max HP. When you change places, the first blow of the one who comes out is 10% stronger for each Rest. The Day leaves a shield of 6% of your max HP behind, the Night 5% of your mana. Side by Side (level 10) brings both of you out for two turns: every skill is open, the damage is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn.'),
  ('The one inside counts every insult and comes out swinging.', 'Душа всередині лічить кожну образу й виходить з кулаками.', 'The one inside counts every insult and comes out swinging.'),
  ('The soul inside gains 1 Grudge every turn, and 1 more in a turn when you are hit (max 6). When you change places, it strikes at once: 18% of your attack for each Grudge, fire from the Day, shadow from the Night. At 6 it does not wait to be asked: at the end of the turn it breaks out by itself, half again as hard, and the one it pushes in loses 5% of your max HP. Say That Again (level 10) adds 3 Grudge at once for 6% of your max HP, and takes no turn. The one inside heals 3% of your max HP a turn.', 'Душа всередині щоходу отримує 1 Образи і ще 1 за хід, коли по вас влучили (макс. 6). Коли ви міняєтеся місцями, вона одразу б''є: 18% вашої атаки за кожну одиницю Образи, День вогнем, Ніч темрявою. На 6 вона не чекає запрошення: наприкінці ходу виривається сама, в півтора раза дужче, а заштовхнута душа втрачає 5% ваших макс. ОЗ. Ану повтори (рівень 10) одразу додає 3 Образи за 6% ваших макс. ОЗ, і хід на це не йде. Душа всередині відновлює 3% ваших макс. ОЗ за хід.', 'The soul inside gains 1 Grudge every turn, and 1 more in a turn when you are hit (max 6). When you change places, it strikes at once: 18% of your attack for each Grudge, fire from the Day, shadow from the Night. At 6 it does not wait to be asked: at the end of the turn it breaks out by itself, half again as hard, and the one it pushes in loses 5% of your max HP. Say That Again (level 10) adds 3 Grudge at once for 6% of your max HP, and takes no turn. The one inside heals 3% of your max HP a turn.'),
  ('Side by Side · {0}', 'Пліч-о-пліч · {0}', 'Side by Side · {0}'),
  ('Both souls are out: every skill is open, the damage is shared and the other one strikes too', 'Обидві душі назовні: відкриті всі вміння, шкода ділиться навпіл, і друга душа теж б''є', 'Both souls are out: every skill is open, the damage is shared and the other one strikes too'),
  ('the Night is out', 'Ніч назовні', 'the Night is out'),
  ('the Day is out', 'День назовні', 'the Day is out'),
  ('The other soul has fallen: this one hits harder, but it is the last', 'Друга душа впала: ця б''є дужче, але вона остання', 'The other soul has fallen: this one hits harder, but it is the last'),
  ('inside: {0}% HP', 'всередині: {0}% ОЗ', 'inside: {0}% HP'),
  ('Health of the soul inside. When the one who is out falls, this one stands up', 'Здоров''я душі всередині. Коли впаде та, що назовні, встане ця', 'Health of the soul inside. When the one who is out falls, this one stands up'),
  ('Grudge {0}/{1}', 'Образа {0}/{1}', 'Grudge {0}/{1}'),
  ('Rest {0}/{1}', 'Спочинок {0}/{1}', 'Rest {0}/{1}'),
  ('The Day and the Night share your body, each with a health bar of its own. Once a turn they change places.', 'День і Ніч ділять ваше тіло, і в кожної душі своя смуга здоров''я. Раз на хід вони міняються місцями.', 'The Day and the Night share your body, each with a health bar of its own. Once a turn they change places.'),
  ('Two people live in you. The Day hits 10% harder, the Night takes 10% less damage, and in its own hour of the world each of them is twice as good at it. Each has a health bar as long as yours. Once a turn they can change places, and it takes no turn; the one inside heals 3% of your max HP a turn, gains 1 Rest (max 5), and its bleeding, burning and poison wait with it. The first blow after a change is 10% stronger for each Rest. Some skills belong to the Day, some to the Night: press one and they change places for it. When one of them falls, the other stands up at once and fights alone, 15% harder, with no more changes. You fall when both have fallen.', 'У вас живуть двоє. День б''є на 10% дужче, Ніч отримує на 10% менше шкоди, а у свою пору доби кожна душа вміє це вдвічі краще. У кожної смуга здоров''я завдовжки з вашу. Раз на хід вони можуть помінятися місцями, і хід на це не йде; душа всередині відновлює 3% ваших макс. ОЗ за хід, отримує 1 Спочинку (макс. 5), а її кровотеча, горіння й отрута чекають разом з нею. Перший удар після зміни на 10% сильніший за кожну одиницю Спочинку. Одні вміння належать Дню, інші Ночі: натисніть, і вони поміняються місцями заради вміння. Коли одна душа падає, друга одразу встає й б''ється сама, на 15% дужче, але мінятися вже ні з ким. Ви падаєте, коли впали обидві.', 'Two people live in you. The Day hits 10% harder, the Night takes 10% less damage, and in its own hour of the world each of them is twice as good at it. Each has a health bar as long as yours. Once a turn they can change places, and it takes no turn; the one inside heals 3% of your max HP a turn, gains 1 Rest (max 5), and its bleeding, burning and poison wait with it. The first blow after a change is 10% stronger for each Rest. Some skills belong to the Day, some to the Night: press one and they change places for it. When one of them falls, the other stands up at once and fights alone, 15% harder, with no more changes. You fall when both have fallen.'),
  ('the Twinsoul trainer', 'наставника Двоєдушців', 'the Twinsoul trainer'),
  ('The Twinsoul', 'Двоєдушець', 'The Twinsoul'),
  ('A twelfth class: the Twinsoul. Two people live in one body, the Day and the Night, and each of them has a health bar of its own. It fights with Spirit and a twinblade, in light armor. Its trainers, Ilse and Otto, wait in the Class Masters district, and in every city that has class trainers. You will only ever meet one of them.', 'Дванадцятий клас: Двоєдушець. В одному тілі живуть двоє, День і Ніч, і в кожної душі своя смуга здоров''я. Він б''ється Духом і двоклинком, у легкій броні. Його наставники, Ільза й Отто, чекають у кварталі майстрів класів і в кожному місті, де є наставники. Зустріти можна лише когось одного з них.', 'A twelfth class: the Twinsoul. Two people live in one body, the Day and the Night, and each of them has a health bar of its own. It fights with Spirit and a twinblade, in light armor. Its trainers, Ilse and Otto, wait in the Class Masters district, and in every city that has class trainers. You will only ever meet one of them.'),
  ('Changing places: once a turn the one inside can step out. It takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it. You fall only when both have fallen.', 'Помінятися місцями: раз на хід душа всередині може вийти назовні. Хід на це не йде. Усередині вона лікується, а її кровотеча, горіння й отрута чекають разом з нею. Ви падаєте лише тоді, коли впали обидві.', 'Changing places: once a turn the one inside can step out. It takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it. You fall only when both have fallen.'),
  ('The Day hits harder, the Night takes less. The world knows what time it is: by day the Day is twice as good at it, by night the Night is.', 'День б''є дужче, Ніч отримує менше. Світ знає, котра година: удень удвічі кращий День, уночі Ніч.', 'The Day hits harder, the Night takes less. The world knows what time it is: by day the Day is twice as good at it, by night the Night is.'),
  ('Skills with a sun and skills with a moon: some things only one of them can do. Press such a skill, and they change places for it.', 'Уміння із сонцем і вміння з місяцем: дещо вміє лише одна душа. Натисніть таке вміння, і вони поміняються місцями заради нього.', 'Skills with a sun and skills with a moon: some things only one of them can do. Press such a skill, and they change places for it.'),
  ('The Kindred take turns kindly. Whoever has rested comes out stronger, and whoever goes in leaves a shield or some mana behind. Side by Side brings both of them out for two turns.', 'Злагода міняється по-доброму. Хто відпочине, виходить сильнішим, а хто йде всередину, лишає щит або трохи мани. Пліч-о-пліч виводить обидві душі на два ходи.', 'The Kindred take turns kindly. Whoever has rested comes out stronger, and whoever goes in leaves a shield or some mana behind. Side by Side brings both of them out for two turns.'),
  ('The Riven do not. The one inside counts every insult and strikes with all of them when the door opens. At six it opens the door by itself.', 'Розбрат по-доброму не вміє. Душа всередині лічить кожну образу й б''є всіма одразу, щойно відчиняться двері. На шостій вона відчиняє їх сама.', 'The Riven do not. The one inside counts every insult and strikes with all of them when the door opens. At six it opens the door by itself.'),
  ('When one of them falls, the other stands up at once and fights alone, harder than before.', 'Коли одна душа падає, друга одразу встає й б''ється сама, дужче, ніж досі.', 'When one of them falls, the other stands up at once and fights alone, harder than before.'),
  ('Ten specializations: Lamplighter, Gardener, Go-Between, Night Porter and Dreamer; Firebrand, Rival, Quarreller, Cutthroat and Lodger. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Ліхтарник, Садівник, Посередник, Нічний сторож і Сновидець; Баламут, Суперник, Сварливець, Головоріз і Квартирант. У кожної свої вміння, крона й листя на двох нових деревах підкласів зі 192 вузлами.', 'Ten specializations: Lamplighter, Gardener, Go-Between, Night Porter and Dreamer; Firebrand, Rival, Quarreller, Cutthroat and Lodger. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('In a fight you see both of them, a sun and a moon, with the health of each and what it would mean to change places now.', 'У бою ви бачите обидві душі, сонце й місяць, здоров''я кожної і що саме дасть зміна місць просто зараз.', 'In a fight you see both of them, a sun and a moon, with the health of each and what it would mean to change places now.'),
  ('Two souls work in the ring, in party fights and in battles for a land too. Auto-Battle knows when to change.', 'Дві душі діють і на арені, і в боях загоном, і в битвах за землю. Автобій знає, коли мінятися.', 'Two souls work in the ring, in party fights and in battles for a land too. Auto-Battle knows when to change.'),
  ('New gear: twinblades and two-sided hoods in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve twinblades with a name of their own wait in the wild.', 'Нове спорядження: двоклинки й двобічні каптури всіх десяти ступенів, у Зброяра, Бронника й Майстерні ближнього бою. Дванадцять двоклинків із власними іменами чекають у диких землях.', 'New gear: twinblades and two-sided hoods in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve twinblades with a name of their own wait in the wild.'),
  ('Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the two souls in the guide.', 'Також нове: три відповіді, супутник для найму в таверні з власним деревом, уроки в наставника й розділ про дві душі в посібнику.', 'Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the two souls in the guide.'),
  ('The Twinsoul''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Двоєдушця на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Twinsoul''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('From inside', 'Зсередини', 'From inside'),
  ('+{0} of attack for each Rest or Grudge of the other one, and none of it is spent', '+{0} атаки за кожну одиницю Спочинку чи Образи другої душі, і нічого не витрачається', '+{0} of attack for each Rest or Grudge of the other one, and none of it is spent'),
  ('Together', 'Разом', 'Together'),
  ('the other one strikes too, {0} of attack', 'друга душа теж б''є, {0} атаки', 'the other one strikes too, {0} of attack'),
  ('heals the one inside for {0} of max HP', 'лікує душу всередині на {0} макс. ОЗ', 'heals the one inside for {0} of max HP'),
  ('+{0} Rest or Grudge for the one inside', '+{0} Спочинку чи Образи для душі всередині', '+{0} Rest or Grudge for the one inside'),
  ('After it', 'Після цього', 'After it'),
  ('you change places, and it does not count as the change of this turn', 'ви міняєтеся місцями, і це не рахується як зміна цього ходу', 'you change places, and it does not count as the change of this turn'),
  ('Both', 'Обидві', 'Both'),
  ('are out for {0} turns: every skill is open and the damage is shared', 'назовні стільки ходів: {0}. Відкриті всі вміння, шкода ділиться навпіл', 'are out for {0} turns: every skill is open and the damage is shared'),
  ('+{0} at once', '+{0} одразу', '+{0} at once'),
  ('Twinblades', 'Двоклинки', 'Twinblades'),
  ('Two people in one body, the Day and the Night, each with a health bar of its own. Spirit and a twinblade; let whoever is needed step out, and fall only when both have fallen.', 'Двоє в одному тілі, День і Ніч, у кожної душі своя смуга здоров''я. Дух і двоклинок; випускайте ту, яка зараз потрібна, і падайте лише тоді, коли впали обидві.', 'Two people in one body, the Day and the Night, each with a health bar of its own. Spirit and a twinblade; let whoever is needed step out, and fall only when both have fallen.'),
  ('Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade in hand it is your attack too: +1.5 a point, with a twinblade half of that.', 'Кожне очко: +0,3% ухилення, +0,6% швидкості атаки та +0,25% шансу вдарити двічі. З ланцюговим лезом у руках це ще й ваша атака: +1,5 за очко, з двоклинком удвічі менше.', 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade in hand it is your attack too: +1.5 a point, with a twinblade half of that.'),
  ('Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade in hand it is your attack too: +1.5 a point.', 'Кожне очко: +4 мани, +0,05% вашої мани назад щоходу в бою, а ваші власні лікування й щити сильніші на 0,4%. З двоклинком у руках це ще й ваша атака: +1,5 за очко.', 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade in hand it is your attack too: +1.5 a point.'),
  ('the Day hits {0} harder', 'День б''є на {0} дужче', 'the Day hits {0} harder'),
  ('the Night takes {0} less damage', 'Ніч отримує на {0} менше шкоди', 'the Night takes {0} less damage'),
  ('the one inside heals {0} of max HP more every turn', 'душа всередині щоходу відновлює на {0} макс. ОЗ більше', 'the one inside heals {0} of max HP more every turn'),
  ('every Rest adds {0} more to the first blow of the one who comes out', 'кожна одиниця Спочинку додає на {0} більше до першого удару душі, що виходить', 'every Rest adds {0} more to the first blow of the one who comes out'),
  ('what a soul leaves behind when it goes in is {0} larger', 'те, що душа лишає по собі, йдучи всередину, на {0} більше', 'what a soul leaves behind when it goes in is {0} larger'),
  ('a Grudge that comes out hits {0} harder', 'Образа, що виходить назовні, б''є на {0} дужче', 'a Grudge that comes out hits {0} harder'),
  ('the last soul standing deals {0} more damage', 'остання душа завдає на {0} більше шкоди', 'the last soul standing deals {0} more damage'),
  ('the one inside starts a fight with {0} Rest or Grudge', 'душа всередині починає бій з {0} Спочинку чи Образи', 'the one inside starts a fight with {0} Rest or Grudge'),
  ('{0} of what your skills heal goes to the one inside as well', '{0} того, що лікують ваші вміння, дістається й душі всередині', '{0} of what your skills heal goes to the one inside as well'),
  ('Side by Side: +{0} turn', 'Пліч-о-пліч: +{0} хід', 'Side by Side: +{0} turn'),
  ('when both of you strike, the other one hits {0} harder', 'коли ви б''єте обоє, друга душа б''є на {0} дужче', 'when both of you strike, the other one hits {0} harder'),
  ('when one falls, the other stands up with {0} of max HP more', 'коли одна душа падає, друга встає з додатковими {0} макс. ОЗ', 'when one falls, the other stands up with {0} of max HP more'),
  ('{0} needs both of you on your feet', '«{0}»: потрібно, щоб обидві душі стояли на ногах', '{0} needs both of you on your feet'),
  ('{0} says something that will not be forgiven: +{1} Grudge.', '{0} каже те, чого не пробачать: +{1} Образи.', '{0} says something that will not be forgiven: +{1} Grudge.'),
  ('{0}: both of them step out. For a moment there are two.', '{0}: виходять обидві душі. На якусь мить їх двоє.', '{0}: both of them step out. For a moment there are two.'),
  ('{0}: the Day falls. The Night stands up in its place, alone.', '{0}: День падає. На його місце сама встає Ніч.', '{0}: the Day falls. The Night stands up in its place, alone.'),
  ('{0}: the Day steps back, and the Night takes the body.', '{0}: День відступає, і тіло бере Ніч.', '{0}: the Day steps back, and the Night takes the body.'),
  ('{0}: the Day tears its way out.', '{0}: День виривається назовні.', '{0}: the Day tears its way out.'),
  ('{0}: the Night falls. The Day stands up in its place, alone.', '{0}: Ніч падає. На її місце сам встає День.', '{0}: the Night falls. The Day stands up in its place, alone.'),
  ('{0}: the Night steps back, and the Day takes the body.', '{0}: Ніч відступає, і тіло бере День.', '{0}: the Night steps back, and the Day takes the body.'),
  ('{0}: the Night tears its way out.', '{0}: Ніч виривається назовні.', '{0}: the Night tears its way out.'),
  ('Only the Day can do it: {0}', 'Це вміє лише День: {0}', 'Only the Day can do it: {0}'),
  ('Only the Night can do it: {0}', 'Це вміє лише Ніч: {0}', 'Only the Night can do it: {0}'),
  ('The Day comes out swinging', 'День виходить з кулаками й б''є', 'The Day comes out swinging'),
  ('The Day joins in and hits', 'День долучається й б''є', 'The Day joins in and hits'),
  ('The Day of {0} comes out swinging and hits', '{0}: День виходить з кулаками й б''є', 'The Day of {0} comes out swinging and hits'),
  ('The Day of {0} joins in and hits', '{0}: День долучається й б''є', 'The Day of {0} joins in and hits'),
  ('The Night comes out swinging', 'Ніч виходить з кулаками й б''є', 'The Night comes out swinging'),
  ('The Night joins in and hits', 'Ніч долучається й б''є', 'The Night joins in and hits'),
  ('The Night of {0} comes out swinging and hits', '{0}: Ніч виходить з кулаками й б''є', 'The Night of {0} comes out swinging and hits'),
  ('The Night of {0} joins in and hits', '{0}: Ніч долучається й б''є', 'The Night of {0} joins in and hits')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (12)
with t(k, uk, src) as (values
  ('e_soul_alone', 'Мінятися місцями вже ні з ким', 'There is nobody left to change places with'),
  ('e_soul_done', 'Цього ходу ви вже мінялися місцями', 'You have changed places this turn already'),
  ('l_soul_day_fell', 'День падає. На його місце сама встає Ніч.', 'The Day falls. The Night stands up in its place, alone.'),
  ('l_soul_day_out', 'Ніч відступає, і тіло бере День.', 'The Night steps back, and the Day takes the body.'),
  ('l_soul_day_tears', 'День почув досить. Він виривається назовні.', 'The Day has heard enough. It tears its way out.'),
  ('l_soul_gift_mana', 'Ніч лишає по собі холодну голову: +{0} мани.', 'The Night leaves a cool head behind: +{0} mana.'),
  ('l_soul_gift_shield', 'День лишає по собі щось тепле: щит на {0}.', 'The Day leaves something warm behind: a shield of {0}.'),
  ('l_soul_night_fell', 'Ніч падає. На її місце сам встає День.', 'The Night falls. The Day stands up in its place, alone.'),
  ('l_soul_night_out', 'День відступає, і тіло бере Ніч.', 'The Day steps back, and the Night takes the body.'),
  ('l_soul_night_tears', 'Ніч почула досить. Вона виривається назовні.', 'The Night has heard enough. It tears its way out.'),
  ('l_soul_provoke', 'Цього не пробачать: +{0} Образи.', 'That will not be forgiven: +{0} Grudge.'),
  ('l_soul_side', 'Ви виходите обоє. На якусь мить вас двоє.', 'You both step out. For a moment there are two of you.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (370)
with t(k, uk, src) as (values
  ('Four Hands', 'У чотири руки', 'Four Hands'),
  ('You only have two. It feels like more. 150% damage.', 'Рук у вас дві. А здається, що більше. 150% шкоди.', 'You only have two. It feels like more. 150% damage.'),
  ('Good Morning', 'Доброго ранку', 'Good Morning'),
  ('You mean it. It is also very bright. Only the Day can do it. 160% fire damage.', 'Ви щиро. А ще дуже яскраво. Це вміє лише День. 160% шкоди вогнем.', 'You mean it. It is also very bright. Only the Day can do it. 160% fire damage.'),
  ('Cold Side of the Bed', 'Холодний бік ліжка', 'Cold Side of the Bed'),
  ('Somebody was lying there a minute ago. You do not ask who. Only the Night can do it. 140% frost damage. The foe hits 20% softer for 3 turns.', 'Щойно там хтось лежав. Ви не питаєте хто. Це вміє лише Ніч. 140% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'Somebody was lying there a minute ago. You do not ask who. Only the Night can do it. 140% frost damage. The foe hits 20% softer for 3 turns.'),
  ('Now You', 'Тепер ти', 'Now You'),
  ('You say it at the same time. You gain a shield of 18% of max HP. Then you change places.', 'Ви кажете це одночасно. Ви отримуєте щит у 18% макс. ОЗ. Потім ви міняєтеся місцями.', 'You say it at the same time. You gain a shield of 18% of max HP. Then you change places.'),
  ('Broad Daylight', 'Серед білого дня', 'Broad Daylight'),
  ('Everybody saw it. Nobody will say so. Only the Day can do it. 170% fire damage. Then 35% more every turn for 3 turns.', 'Усі це бачили. Ніхто не зізнається. Це вміє лише День. 170% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'Everybody saw it. Nobody will say so. Only the Day can do it. 170% fire damage. Then 35% more every turn for 3 turns.'),
  ('Lights Out', 'Гасимо світло', 'Lights Out'),
  ('The lamp was your idea. So was this. Only the Night can do it. 200% shadow damage. The foe misses its next attack.', 'Лампу придумали ви. Це теж ви. Це вміє лише Ніч. 200% шкоди темрявою. Ворог пропускає наступну атаку.', 'The lamp was your idea. So was this. Only the Night can do it. 200% shadow damage. The foe misses its next attack.'),
  ('Breakfast in Bed', 'Сніданок у ліжко', 'Breakfast in Bed'),
  ('You carry it up yourself. There is nobody else to carry it, and nobody else to eat it. Only the Day can do it. You heal 24% of max HP. The one inside heals 15% too. It sheds your bleeding, burning and poison.', 'Ви самі його й несете. Нести більше нікому, їсти теж. Це вміє лише День. Ви відновлюєте 24% макс. ОЗ. Душа всередині теж відновлює 15%. Знімає з вас кровотечу, горіння й отруту.', 'You carry it up yourself. There is nobody else to carry it, and nobody else to eat it. Only the Day can do it. You heal 24% of max HP. The one inside heals 15% too. It sheds your bleeding, burning and poison.'),
  ('What You Did Yesterday', 'Що ви робили вчора', 'What You Did Yesterday'),
  ('You do not remember. It is all written down, in your own hand. Only the Night can do it. 210% shadow damage. +14% for each Rest or Grudge of the one inside.', 'Ви не пам''ятаєте. Усе записано, і почерк ваш. Це вміє лише Ніч. 210% шкоди темрявою. +14% за кожну одиницю Спочинку чи Образи душі всередині.', 'You do not remember. It is all written down, in your own hand. Only the Night can do it. 210% shadow damage. +14% for each Rest or Grudge of the one inside.'),
  ('Two Against One', 'Двоє на одного', 'Two Against One'),
  ('It did look like a fair fight. 200% damage. The other one strikes too, for 100% of your attack.', 'Збоку здавалося, що все чесно. 200% шкоди. Друга душа теж б''є, на 100% вашої атаки.', 'It did look like a fair fight. 200% damage. The other one strikes too, for 100% of your attack.'),
  ('Noon at Midnight', 'Полудень опівночі', 'Noon at Midnight'),
  ('For one minute you stand in the same place. Nobody should look. 230% arcane damage. The other one strikes too, for 140% of your attack. +2 Rest or Grudge for the one inside.', 'На одну хвилину ви стаєте в тому самому місці. Дивитися не варто. 230% шкоди таємною магією. Друга душа теж б''є, на 140% вашої атаки. +2 Спочинку чи Образи душі всередині.', 'For one minute you stand in the same place. Nobody should look. 230% arcane damage. The other one strikes too, for 140% of your attack. +2 Rest or Grudge for the one inside.'),
  ('Left You Some', 'Лишилося й тобі', 'Left You Some'),
  ('It is the good half. Only the Day can do it. You heal 14% of max HP. The one inside heals 14% too.', 'Це краща половина. Це вміє лише День. Ви відновлюєте 14% макс. ОЗ. Душа всередині теж відновлює 14%.', 'It is the good half. Only the Day can do it. You heal 14% of max HP. The one inside heals 14% too.'),
  ('Hold My Coat', 'Потримай плащ', 'Hold My Coat'),
  ('It only takes a moment. The foe waits politely. 170% damage. Then you change places.', 'Це лише на мить. Ворог чемно чекає. 170% шкоди. Потім ви міняєтеся місцями.', 'It only takes a moment. The foe waits politely. 170% damage. Then you change places.'),
  ('Walking You Home', 'Проведу додому', 'Walking You Home'),
  ('It is the same home. You still like to be asked. Only the Night can do it. 160% frost damage. You gain a shield of 12% of max HP.', 'Дім у вас один. Але приємно, коли питають. Це вміє лише Ніч. 160% шкоди холодом. Ви отримуєте щит у 12% макс. ОЗ.', 'It is the same home. You still like to be asked. Only the Night can do it. 160% frost damage. You gain a shield of 12% of max HP.'),
  ('The Same Dream', 'Той самий сон', 'The Same Dream'),
  ('You compare it in the morning. There is a goose in both. 150% arcane damage. +16% for each Rest of the one inside.', 'Уранці ви звіряєтеся. В обох снах є гуска. 150% шкоди таємною магією. +16% за кожну одиницю Спочинку душі всередині.', 'You compare it in the morning. There is a goose in both. 150% arcane damage. +16% for each Rest of the one inside.'),
  ('Red Morning', 'Червоний ранок', 'Red Morning'),
  ('You did not sleep well. Somebody made sure of it. Only the Day can do it. 160% fire damage. Then 30% more every turn for 3 turns.', 'Ви погано спали. Хтось про це подбав. Це вміє лише День. 160% шкоди вогнем. Потім ще 30% щоходу протягом 3 ходів.', 'You did not sleep well. Somebody made sure of it. Only the Day can do it. 160% fire damage. Then 30% more every turn for 3 turns.'),
  ('Get Out of the Way', 'Відійди', 'Get Out of the Way'),
  ('You push. You are also the one who falls over. 150% damage. Then you change places.', 'Ви штовхаєте. Падаєте теж ви. 150% шкоди. Потім ви міняєтеся місцями.', 'You push. You are also the one who falls over. 150% damage. Then you change places.'),
  ('Left the Plate', 'Тарілка лишилася', 'Left the Plate'),
  ('You ate in the dark and did not wash up. It will be noticed. Only the Night can do it. You heal 15% of max HP. +2 Grudge for the one inside.', 'Ви поїли потемки й не помили за собою. Це помітять. Це вміє лише Ніч. Ви відновлюєте 15% макс. ОЗ. +2 Образи душі всередині.', 'You ate in the dark and did not wash up. It will be noticed. Only the Night can do it. You heal 15% of max HP. +2 Grudge for the one inside.'),
  ('Elbow from Inside', 'Ліктем ізсередини', 'Elbow from Inside'),
  ('You were not going to hit that hard. You had help. 140% damage. +16% for each Grudge of the one inside.', 'Ви не хотіли бити так сильно. Вам допомогли. 140% шкоди. +16% за кожну одиницю Образи душі всередині.', 'You were not going to hit that hard. You had help. 140% damage. +16% for each Grudge of the one inside.'),
  ('Long Match', 'Довгий сірник', 'Long Match'),
  ('It has to reach. Only the Day can do it. 160% fire damage. Then 35% more every turn for 3 turns.', 'Щоб дістав. Це вміє лише День. 160% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'It has to reach. Only the Day can do it. 160% fire damage. Then 35% more every turn for 3 turns.'),
  ('A Light in the Window', 'Світло у вікні', 'A Light in the Window'),
  ('Somebody is still up. You wave. Only the Day can do it. The one inside heals 10% too. You hit 20% harder for 3 turns.', 'Там іще не сплять. Ви махаєте рукою. Це вміє лише День. Душа всередині теж відновлює 10%. Ви б''єте на 20% сильніше протягом 3 ходів.', 'Somebody is still up. You wave. Only the Day can do it. The one inside heals 10% too. You hit 20% harder for 3 turns.'),
  ('Moths', 'Нічні метелики', 'Moths'),
  ('You did not call them. You only held the lamp. Only the Night can do it. 4 hits of 60% arcane.', 'Ви їх не кликали. Ви лише тримали лампу. Це вміє лише Ніч. 4 удари по 60% таємною магією.', 'You did not call them. You only held the lamp. Only the Night can do it. 4 hits of 60% arcane.'),
  ('The Whole Street', 'Уся вулиця', 'The Whole Street'),
  ('One after another, all the way down. 220% fire damage. Then 45% more every turn for 4 turns.', 'Один за одним, до самого низу. 220% шкоди вогнем. Потім ще 45% щоходу протягом 4 ходів.', 'One after another, all the way down. 220% fire damage. Then 45% more every turn for 4 turns.'),
  ('Dirt Under the Nails', 'Земля під нігтями', 'Dirt Under the Nails'),
  ('You could wash them. It would not help. Only the Day can do it. You heal 18% of max HP. It sheds your bleeding, burning and poison.', 'Можна й помити. Не допоможе. Це вміє лише День. Ви відновлюєте 18% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту.', 'You could wash them. It would not help. Only the Day can do it. You heal 18% of max HP. It sheds your bleeding, burning and poison.'),
  ('Pruning', 'Обрізка', 'Pruning'),
  ('It grows back better. Most things do. Only the Day can do it. 180% damage. You drain 35% of the damage as HP.', 'Відросте краще. Майже все так відростає. Це вміє лише День. 180% шкоди. Ви поглинаєте 35% шкоди як ОЗ.', 'It grows back better. Most things do. Only the Day can do it. 180% damage. You drain 35% of the damage as HP.'),
  ('Night Dew', 'Нічна роса', 'Night Dew'),
  ('Nobody sees who does it. The roses know. Only the Night can do it. You heal 12% of max HP. The one inside heals 16% too. You gain a shield of 12% of max HP.', 'Ніхто не бачить, хто це робить. Троянди знають. Це вміє лише Ніч. Ви відновлюєте 12% макс. ОЗ. Душа всередині теж відновлює 16%. Ви отримуєте щит у 12% макс. ОЗ.', 'Nobody sees who does it. The roses know. Only the Night can do it. You heal 12% of max HP. The one inside heals 16% too. You gain a shield of 12% of max HP.'),
  ('All in Bloom', 'Усе зацвіло', 'All in Bloom'),
  ('One night, and nobody planted half of it. 220% arcane damage. +12% for each Rest of the one inside. You heal 18% of max HP.', 'За одну ніч, і половини ніхто не садив. 220% шкоди таємною магією. +12% за кожну одиницю Спочинку душі всередині. Ви відновлюєте 18% макс. ОЗ.', 'One night, and nobody planted half of it. 220% arcane damage. +12% for each Rest of the one inside. You heal 18% of max HP.'),
  ('Shift Change', 'Передача зміни', 'Shift Change'),
  ('One hat, two people, no words. 140% damage. The other one strikes too, for 70% of your attack.', 'Капелюх один, вас двоє, слів жодного. 140% шкоди. Друга душа теж б''є, на 70% вашої атаки.', 'One hat, two people, no words. 140% damage. The other one strikes too, for 70% of your attack.'),
  ('Meet Me Halfway', 'Зустріньмося посередині', 'Meet Me Halfway'),
  ('You both came early. 190% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.', 'Ви обоє прийшли зарано. 190% шкоди таємною магією. Ворог б''є на 15% слабше протягом 2 ходів. Потім ви міняєтеся місцями.', 'You both came early. 190% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.'),
  ('Ten Minutes', 'Десять хвилин', 'Ten Minutes'),
  ('It is enough, if nobody talks. You get +12% critical hit chance for 3 turns. +2 Rest for the one inside.', 'Досить, якщо не балакати. Ви отримуєте +12% до шансу критичного удару протягом 3 ходів. +2 Спочинку душі всередині.', 'It is enough, if nobody talks. You get +12% critical hit chance for 3 turns. +2 Rest for the one inside.'),
  ('Neither Day nor Night', 'Ні день ні ніч', 'Neither Day nor Night'),
  ('The cocks do not know what to do about it. 210% arcane damage. The other one strikes too, for 130% of your attack.', 'Півні не знають, що з цим робити. 210% шкоди таємною магією. Друга душа теж б''є, на 130% вашої атаки.', 'The cocks do not know what to do about it. 210% arcane damage. The other one strikes too, for 130% of your attack.'),
  ('All Is Well', 'Усе спокійно', 'All Is Well'),
  ('You shout it every hour. It helps you, too. Only the Night can do it. You gain a shield of 20% of max HP. You get +12% to every resistance for 3 turns.', 'Ви гукаєте це щогодини. Вам теж легшає. Це вміє лише Ніч. Ви отримуєте щит у 20% макс. ОЗ. Ви отримуєте +12% до кожного опору протягом 3 ходів.', 'You shout it every hour. It helps you, too. Only the Night can do it. You gain a shield of 20% of max HP. You get +12% to every resistance for 3 turns.'),
  ('The Bell and the Stick', 'Калатало й палиця', 'The Bell and the Stick'),
  ('First the bell. It is only fair. Only the Night can do it. 160% damage. The foe misses its next attack.', 'Спершу калатало. Так чесно. Це вміє лише Ніч. 160% шкоди. Ворог пропускає наступну атаку.', 'First the bell. It is only fair. Only the Night can do it. 160% damage. The foe misses its next attack.'),
  ('Day Shift', 'Денна зміна', 'Day Shift'),
  ('You sign the book. The page is still warm. Only the Day can do it. 200% fire damage. +10% for each Rest of the one inside.', 'Ви розписуєтеся в книзі. Сторінка ще тепла. Це вміє лише День. 200% шкоди вогнем. +10% за кожну одиницю Спочинку душі всередині.', 'You sign the book. The page is still warm. Only the Day can do it. 200% fire damage. +10% for each Rest of the one inside.'),
  ('Not on My Watch', 'Не в мою зміну', 'Not on My Watch'),
  ('It is always somebody''s watch. Only the Night can do it. 210% frost damage. The foe hits 20% softer for 3 turns. You gain a shield of 24% of max HP.', 'Це завжди чиясь зміна. Це вміє лише Ніч. 210% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів. Ви отримуєте щит у 24% макс. ОЗ.', 'It is always somebody''s watch. Only the Night can do it. 210% frost damage. The foe hits 20% softer for 3 turns. You gain a shield of 24% of max HP.'),
  ('Counting Sheep', 'Лічити овець', 'Counting Sheep'),
  ('One of them has teeth. Only the Night can do it. 150% arcane damage. The foe misses its next attack.', 'В однієї є ікла. Це вміє лише Ніч. 150% шкоди таємною магією. Ворог пропускає наступну атаку.', 'One of them has teeth. Only the Night can do it. 150% arcane damage. The foe misses its next attack.'),
  ('Falling', 'Падіння', 'Falling'),
  ('You wake up just before the ground. It does not. Only the Night can do it. 190% frost damage. The foe hits 20% softer for 3 turns.', 'Ви прокидаєтеся перед самою землею. Воно ні. Це вміє лише Ніч. 190% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'You wake up just before the ground. It does not. Only the Night can do it. 190% frost damage. The foe hits 20% softer for 3 turns.'),
  ('Nap in the Sun', 'Подрімати на сонечку', 'Nap in the Sun'),
  ('Five minutes. The cat joins you. Only the Day can do it. You heal 12% of max HP. You recover 6% of mana. +3 Rest for the one inside.', 'П''ять хвилин. Кіт приєднується. Це вміє лише День. Ви відновлюєте 12% макс. ОЗ. Ви відновлюєте 6% мани. +3 Спочинку душі всередині.', 'Five minutes. The cat joins you. Only the Day can do it. You heal 12% of max HP. You recover 6% of mana. +3 Rest for the one inside.'),
  ('The Same Room Again', 'Знову та сама кімната', 'The Same Room Again'),
  ('The door is where it always is. You never get to it. 200% arcane damage. +24% for each Rest of the one inside.', 'Двері там, де й завжди. Ви до них ніколи не доходите. 200% шкоди таємною магією. +24% за кожну одиницю Спочинку душі всередині.', 'The door is where it always is. You never get to it. 200% arcane damage. +24% for each Rest of the one inside.'),
  ('Loud and Clear', 'Голосно і ясно', 'Loud and Clear'),
  ('The birds left. You had more to say. Only the Day can do it. 190% fire damage.', 'Птахи полетіли. А ви ще не закінчили. Це вміє лише День. 190% шкоди вогнем.', 'The birds left. You had more to say. Only the Day can do it. 190% fire damage.'),
  ('Shirt on Fire', 'Сорочка горить', 'Shirt on Fire'),
  ('It is not your shirt. It is not only your shirt. Only the Day can do it. 180% fire damage. It costs you 5% of your max HP. Then 50% more every turn for 3 turns.', 'Сорочка не ваша. Не лише ваша. Це вміє лише День. 180% шкоди вогнем. Це коштує вам 5% макс. ОЗ. Потім ще 50% щоходу протягом 3 ходів.', 'It is not your shirt. It is not only your shirt. Only the Day can do it. 180% fire damage. It costs you 5% of your max HP. Then 50% more every turn for 3 turns.'),
  ('Bucket of Water', 'Відро води', 'Bucket of Water'),
  ('It was meant for you. Only the Night can do it. 180% frost damage. The foe hits 20% softer for 2 turns. Then you change places.', 'Призначалося воно вам. Це вміє лише Ніч. 180% шкоди холодом. Ворог б''є на 20% слабше протягом 2 ходів. Потім ви міняєтеся місцями.', 'It was meant for you. Only the Night can do it. 180% frost damage. The foe hits 20% softer for 2 turns. Then you change places.'),
  ('Burn the Bridge', 'Спалити міст', 'Burn the Bridge'),
  ('You were still on it. Only the Day can do it. 230% fire damage. +20% for each Grudge of the one inside.', 'Ви ще стояли на ньому. Це вміє лише День. 230% шкоди вогнем. +20% за кожну одиницю Образи душі всередині.', 'You were still on it. Only the Day can do it. 230% fire damage. +20% for each Grudge of the one inside.'),
  ('Race You', 'Хто швидше', 'Race You'),
  ('There is one pair of legs. It is close every time. Only the Day can do it. 2 hits of 95%.', 'Ноги одні на двох. Щоразу майже нарівно. Це вміє лише День. 2 удари по 95%.', 'There is one pair of legs. It is close every time. Only the Day can do it. 2 hits of 95%.'),
  ('Watch This', 'Дивись, як треба', 'Watch This'),
  ('Nobody asked. You show it anyway. Only the Day can do it. You get +14% critical hit chance for 3 turns. +2 Grudge for the one inside.', 'Ніхто не просив. Ви все одно показуєте. Це вміє лише День. Ви отримуєте +14% до шансу критичного удару протягом 3 ходів. +2 Образи душі всередині.', 'Nobody asked. You show it anyway. Only the Day can do it. You get +14% critical hit chance for 3 turns. +2 Grudge for the one inside.'),
  ('I Did It Better', 'У мене вийшло краще', 'I Did It Better'),
  ('You do it again, in the dark, with one hand. Only the Night can do it. 200% shadow damage. The foe hits 20% softer for 2 turns.', 'Ви робите те саме ще раз, потемки й однією рукою. Це вміє лише Ніч. 200% шкоди темрявою. Ворог б''є на 20% слабше протягом 2 ходів.', 'You do it again, in the dark, with one hand. Only the Night can do it. 200% shadow damage. The foe hits 20% softer for 2 turns.'),
  ('Sore Winner', 'Переможців не судять', 'Sore Winner'),
  ('You bow. It takes longer than the fight did. Only the Day can do it. 220% damage. 340% on a foe under 35% HP. +10% for each Grudge of the one inside.', 'Ви вклоняєтеся. Це довше, ніж сам бій. Це вміє лише День. 220% шкоди. 340% по ворогові, у якого менш ніж 35% ОЗ. +10% за кожну одиницю Образи душі всередині.', 'You bow. It takes longer than the fight did. Only the Day can do it. 220% damage. 340% on a foe under 35% HP. +10% for each Grudge of the one inside.'),
  ('I Was Talking', 'Я ще говорю', 'I Was Talking'),
  ('So was I. 150% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.', 'І я. 150% шкоди таємною магією. Ворог б''є на 15% слабше протягом 2 ходів. Потім ви міняєтеся місцями.', 'So was I. 150% arcane damage. The foe hits 15% softer for 2 turns. Then you change places.'),
  ('Give It Back', 'Віддай', 'Give It Back'),
  ('You pull it from both ends. It is a sword. 3 hits of 80%.', 'Ви тягнете з обох кінців. Це меч. 3 удари по 80%.', 'You pull it from both ends. It is a sword. 3 hits of 80%.'),
  ('That Old Story', 'Стара пісня', 'That Old Story'),
  ('It was nine years ago and it was only soup. You hit 20% harder for 3 turns. +3 Grudge for the one inside.', 'Відтоді минуло дев''ять років, і то була просто юшка. Ви б''єте на 20% сильніше протягом 3 ходів. +3 Образи душі всередині.', 'It was nine years ago and it was only soup. You hit 20% harder for 3 turns. +3 Grudge for the one inside.'),
  ('Who Started It', 'Хто перший почав', 'Who Started It'),
  ('You both point. 210% arcane damage. +16% for each Grudge of the one inside. Then you change places.', 'Ви обоє показуєте пальцем. 210% шкоди таємною магією. +16% за кожну одиницю Образи душі всередині. Потім ви міняєтеся місцями.', 'You both point. 210% arcane damage. +16% for each Grudge of the one inside. Then you change places.'),
  ('A Thin Smile', 'Тонка усмішка', 'A Thin Smile'),
  ('It is not on your face. Only the Night can do it. 160% damage. Then 35% more every turn for 3 turns.', 'Вона не у вас на обличчі. Це вміє лише Ніч. 160% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'It is not on your face. Only the Night can do it. 160% damage. Then 35% more every turn for 3 turns.'),
  ('Behind the Door', 'За дверима', 'Behind the Door'),
  ('You had been standing there since supper. Only the Night can do it. 200% shadow damage. Ignores resistances.', 'Ви стояли там ще від вечері. Це вміє лише Ніч. 200% шкоди темрявою. Ігнорує опори.', 'You had been standing there since supper. Only the Night can do it. 200% shadow damage. Ignores resistances.'),
  ('Forty Witnesses', 'Сорок свідків', 'Forty Witnesses'),
  ('You were at the market all day. You were charming. Only the Day can do it. You gain a shield of 16% of max HP. You get +10% to every resistance for 3 turns. +2 Grudge for the one inside.', 'Увесь день ви були на ринку. Були дуже милі. Це вміє лише День. Ви отримуєте щит у 16% макс. ОЗ. Ви отримуєте +10% до кожного опору протягом 3 ходів. +2 Образи душі всередині.', 'You were at the market all day. You were charming. Only the Day can do it. You gain a shield of 16% of max HP. You get +10% to every resistance for 3 turns. +2 Grudge for the one inside.'),
  ('Nobody Heard a Thing', 'Ніхто нічого не чув', 'Nobody Heard a Thing'),
  ('You ask around in the morning. You are very worried. Only the Night can do it. 210% shadow damage. 330% on a foe under 40% HP. +10% for each Grudge of the one inside.', 'Уранці ви всіх розпитуєте. Ви дуже занепокоєні. Це вміє лише Ніч. 210% шкоди темрявою. 330% по ворогові, у якого менш ніж 40% ОЗ. +10% за кожну одиницю Образи душі всередині.', 'You ask around in the morning. You are very worried. Only the Night can do it. 210% shadow damage. 330% on a foe under 40% HP. +10% for each Grudge of the one inside.'),
  ('Borrowed Spoon', 'Позичена ложка', 'Borrowed Spoon'),
  ('You will give it back. You say so every time. Only the Night can do it. 170% shadow damage. You drain 50% of the damage as HP.', 'Ви її повернете. Ви щоразу так кажете. Це вміє лише Ніч. 170% шкоди темрявою. Ви поглинаєте 50% шкоди як ОЗ.', 'You will give it back. You say so every time. Only the Night can do it. 170% shadow damage. You drain 50% of the damage as HP.'),
  ('Rent Is Due', 'Час платити', 'Rent Is Due'),
  ('Not yours. Only the Night can do it. 190% damage. The foe hits 20% softer for 3 turns.', 'Не вам. Це вміє лише Ніч. 190% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'Not yours. Only the Night can do it. 190% damage. The foe hits 20% softer for 3 turns.'),
  ('Good Neighbours', 'Добрі сусіди', 'Good Neighbours'),
  ('You left soup by the door. You do not ask who ate it. Only the Day can do it. You heal 10% of max HP. The one inside heals 16% too. +1 Grudge for the one inside.', 'Ви лишили юшку під дверима. І не питаєте, хто її з''їв. Це вміє лише День. Ви відновлюєте 10% макс. ОЗ. Душа всередині теж відновлює 16%. +1 Образи душі всередині.', 'You left soup by the door. You do not ask who ate it. Only the Day can do it. You heal 10% of max HP. The one inside heals 16% too. +1 Grudge for the one inside.'),
  ('The Locks Are Changed', 'Замки вже інші', 'The Locks Are Changed'),
  ('It knocks. It lives here. You are not sure it does. Only the Night can do it. 220% shadow damage. +12% for each Grudge of the one inside. You drain 40% of the damage as HP.', 'Воно стукає. Воно тут живе. Ви вже не певні. Це вміє лише Ніч. 220% шкоди темрявою. +12% за кожну одиницю Образи душі всередині. Ви поглинаєте 40% шкоди як ОЗ.', 'It knocks. It lives here. You are not sure it does. Only the Night can do it. 220% shadow damage. +12% for each Grudge of the one inside. You drain 40% of the damage as HP.'),
  ('Side by Side', 'Пліч-о-пліч', 'Side by Side'),
  ('There is not much room. You manage. For this turn and the next both of you are out: every skill is open, the damage you take is shared, and after each of your blows the other one strikes too, for 40% of your attack. It takes both of you on your feet, no mana and no turn.', 'Місця небагато. Ви якось вміщаєтеся. Цього й наступного ходу назовні ви обоє: відкриті всі вміння, отримана шкода ділиться навпіл, а після кожного вашого удару б''є й друга душа, на 40% вашої атаки. Потрібно, щоб обидві стояли на ногах. Не забирає ні мани, ні ходу.', 'There is not much room. You manage. For this turn and the next both of you are out: every skill is open, the damage you take is shared, and after each of your blows the other one strikes too, for 40% of your attack. It takes both of you on your feet, no mana and no turn.'),
  ('Say That Again', 'Ану повтори', 'Say That Again'),
  ('You heard it the first time. You say something the other one will not forgive: +3 Grudge at once. It costs you 6% of your max HP, no mana and no turn.', 'Ви й першого разу почули. Ви кажете те, чого друга душа не пробачить: одразу +3 Образи. Коштує 6% макс. ОЗ, не забирає ні мани, ні ходу.', 'You heard it the first time. You say something the other one will not forgive: +3 Grudge at once. It costs you 6% of your max HP, no mana and no turn.'),
  ('Kindred', 'Злагода', 'Kindred'),
  ('Two as one', 'Двоє як одне', 'Two as one'),
  ('You share the body like a good coat. Whoever has rested comes back stronger, and whoever goes in leaves something warm behind.', 'Ви ділите тіло, як добрий кожух. Хто відпочине, повертається з новою силою, а хто йде всередину, лишає по собі щось тепле.', 'You share the body like a good coat. Whoever has rested comes back stronger, and whoever goes in leaves something warm behind.'),
  ('Riven', 'Розбрат', 'Riven'),
  ('Two at odds', 'Двоє у сварці', 'Two at odds'),
  ('One body, and two people who want it. The one inside counts every insult, and when the door opens, it opens hard.', 'Тіло одне, а охочих двоє. Хто сидить усередині, лічить кожну образу, і коли двері відчиняються, то з гуркотом.', 'One body, and two people who want it. The one inside counts every insult, and when the door opens, it opens hard.'),
  ('Lamplighter', 'Ліхтарник', 'Lamplighter'),
  ('You go down the street before dark and light them all. It is a long street. You have never seen the end of it.', 'Ви йдете вулицею ще завидна й запалюєте всі ліхтарі. Вулиця довга. Кінця її ви ще не бачили.', 'You go down the street before dark and light them all. It is a long street. You have never seen the end of it.'),
  ('Gardener', 'Садівник', 'Gardener'),
  ('Things grow under your hands, and at night somebody waters them. The two of you have never met.', 'Під вашими руками все росте, а вночі хтось поливає. Ви одне одного ніколи не бачили.', 'Things grow under your hands, and at night somebody waters them. The two of you have never met.'),
  ('Go-Between', 'Посередник', 'Go-Between'),
  ('You live in the ten minutes when nobody can say if it is day or night. It is crowded in there.', 'Ви живете в тих десяти хвилинах, коли ніхто не скаже, день зараз чи ніч. Там тісно.', 'You live in the ten minutes when nobody can say if it is day or night. It is crowded in there.'),
  ('Night Porter', 'Нічний сторож', 'Night Porter'),
  ('Somebody has to stay up. You have a bell, a stick and a long list of noises that are nothing.', 'Комусь треба не спати. У вас є калатало, палиця й довгий список звуків, які нічого не означають.', 'Somebody has to stay up. You have a bell, a stick and a long list of noises that are nothing.'),
  ('Dreamer', 'Сновидець', 'Dreamer'),
  ('While one of you fights, the other one dreams about it. In the dream it usually goes better.', 'Поки одна душа б''ється, другій це сниться. Уві сні зазвичай виходить краще.', 'While one of you fights, the other one dreams about it. In the dream it usually goes better.'),
  ('Firebrand', 'Баламут', 'Firebrand'),
  ('You say it out loud, and you say it first. Somebody else wakes up in what happens next.', 'Ви кажете це вголос і першим ділом. А прокидається серед наслідків уже хтось інший.', 'You say it out loud, and you say it first. Somebody else wakes up in what happens next.'),
  ('Rival', 'Суперник', 'Rival'),
  ('Everything is a contest. You have never lost one. Neither has the other one.', 'Усе на світі змагання. Ви ще жодного не програли. Друга душа теж.', 'Everything is a contest. You have never lost one. Neither has the other one.'),
  ('Quarreller', 'Сперечальник', 'Quarreller'),
  ('You change places four times in one sentence. The foe keeps answering the wrong one.', 'За одне речення ви міняєтеся місцями чотири рази. Ворог щоразу відповідає не тій душі.', 'You change places four times in one sentence. The foe keeps answering the wrong one.'),
  ('Cutthroat', 'Горлоріз', 'Cutthroat'),
  ('By day you shake hands and ask about the children. Then it gets dark.', 'Удень ви тиснете руки й питаєте про дітей. Потім темніє.', 'By day you shake hands and ask about the children. Then it gets dark.'),
  ('Lodger', 'Квартирант', 'Lodger'),
  ('You only came for one night. That was years ago. You have changed the locks.', 'Ви прийшли лише на одну ніч. Відтоді минули роки. Замки вже інші.', 'You only came for one night. That was years ago. You have changed the locks.'),
  ('Both Good Hands', 'Обидві руки добрі', 'Both Good Hands'),
  ('Eats for Two', 'Їсть за двох', 'Eats for Two'),
  ('Sleeps for Nobody', 'Не спить ні за кого', 'Sleeps for Nobody'),
  ('Two Purses', 'Два гаманці', 'Two Purses'),
  ('Soot on the Cuffs', 'Сажа на манжетах', 'Soot on the Cuffs'),
  ('Knows Every Door', 'Знає всі двері', 'Knows Every Door'),
  ('Patient Hands', 'Терплячі руки', 'Patient Hands'),
  ('Straw Hat', 'Солом''яний бриль', 'Straw Hat'),
  ('Two Watches', 'Два годинники', 'Two Watches'),
  ('Reads Lips', 'Читає з губ', 'Reads Lips'),
  ('Thick Socks', 'Теплі шкарпетки', 'Thick Socks'),
  ('Knows the Third Stair', 'Знає третю сходинку', 'Knows the Third Stair'),
  ('Sleeps Anywhere', 'Спить де завгодно', 'Sleeps Anywhere'),
  ('Pencil by the Pillow', 'Олівець біля подушки', 'Pencil by the Pillow'),
  ('Hoarse by Noon', 'До обіду без голосу', 'Hoarse by Noon'),
  ('No Eyebrows', 'Без брів', 'No Eyebrows'),
  ('Trophy Shelf', 'Полиця з кубками', 'Trophy Shelf'),
  ('Double or Nothing', 'Подвійно або нічого', 'Double or Nothing'),
  ('Talks Over Itself', 'Перебиває саме себе', 'Talks Over Itself'),
  ('Never Forgets Soup', 'Юшки не забуває', 'Never Forgets Soup'),
  ('Soft Shoes', 'М''які черевики', 'Soft Shoes'),
  ('Clean Cuffs', 'Чисті манжети', 'Clean Cuffs'),
  ('Eats from Your Plate', 'Їсть із вашої тарілки', 'Eats from Your Plate'),
  ('Keeps the Curtains Shut', 'Завіс не відслоняє', 'Keeps the Curtains Shut'),
  ('Warm Pillow', 'Тепла подушка', 'Warm Pillow'),
  ('Somebody was here a moment ago.', 'Щойно тут хтось був.', 'Somebody was here a moment ago.'),
  ('Early Riser', 'Рання пташка', 'Early Riser'),
  ('Up before the body is.', 'На ногах раніше, ніж саме тіло.', 'Up before the body is.'),
  ('Finishing Each Other''s', 'Договорювати одне за', 'Finishing Each Other''s'),
  ('Sentences.', 'Одного.', 'Sentences.'),
  ('One Heart Between You', 'Одне серце на двох', 'One Heart Between You'),
  ('It works for two. You can hear it.', 'Воно працює за двох. Його чути.', 'It works for two. You can hear it.'),
  ('Wick', 'Ґніт', 'Wick'),
  ('Glass', 'Скло', 'Glass'),
  ('Lamps Lit', 'Запалені ліхтарі', 'Lamps Lit'),
  ('You count them from the far end. It feels shorter.', 'Ви лічите їх від дальнього кінця. Так здається ближче.', 'You count them from the far end. It feels shorter.'),
  ('Nobody Goes Home in the Dark', 'Ніхто не йде додому потемки', 'Nobody Goes Home in the Dark'),
  ('One Is Still Burning', 'Один горить і досі', 'One Is Still Burning'),
  ('You know which. You go past it on purpose.', 'Ви знаєте який. І щоразу йдете повз нього навмисно.', 'You know which. You go past it on purpose.'),
  ('Dawn Does It for Free', 'Світанок робить це задарма', 'Dawn Does It for Free'),
  ('You try not to take it personally.', 'Ви намагаєтеся не ображатися.', 'You try not to take it personally.'),
  ('Roots', 'Коріння', 'Roots'),
  ('Fruit', 'Плоди', 'Fruit'),
  ('Rings in the Stump', 'Кільця на пеньку', 'Rings in the Stump'),
  ('You sit on it every evening. It was a good tree.', 'Щовечора ви на ньому сидите. Добре було дерево.', 'You sit on it every evening. It was a good tree.'),
  ('Something Is Always in Flower', 'Щось завжди цвіте', 'Something Is Always in Flower'),
  ('Someone Moved the Bench', 'Хтось пересунув лавку', 'Someone Moved the Bench'),
  ('It is better there. You would have done the same.', 'Там їй краще. Ви б зробили так само.', 'It is better there. You would have done the same.'),
  ('The Gate Was Left Open', 'Хвіртку лишили відчиненою', 'The Gate Was Left Open'),
  ('On purpose. You both do it.', 'Навмисно. Ви обоє так робите.', 'On purpose. You both do it.'),
  ('Day First', 'Спершу День', 'Day First'),
  ('Night First', 'Спершу Ніч', 'Night First'),
  ('Notes on the Table', 'Записки на столі', 'Notes on the Table'),
  ('Milk, candles, sorry about the boot.', 'Молоко, свічки, вибач за чобіт.', 'Milk, candles, sorry about the boot.'),
  ('The Same Minute', 'Та сама хвилина', 'The Same Minute'),
  ('You Shook Hands Once', 'Якось ви потиснули руки', 'You Shook Hands Once'),
  ('It was awkward. You used both hands.', 'Вийшло незграбно. Руки були обидві ваші.', 'It was awkward. You used both hands.'),
  ('Nobody Went In', 'Ніхто не пішов усередину', 'Nobody Went In'),
  ('You stood in the doorway until it got cold.', 'Ви стояли на порозі, доки не змерзли.', 'You stood in the doorway until it got cold.'),
  ('Lantern', 'Ліхтар', 'Lantern'),
  ('Dog', 'Пес', 'Dog'),
  ('Quiet Nights', 'Тихі ночі', 'Quiet Nights'),
  ('You write "nothing" in the book. You are proud of every one.', 'У книзі ви пишете «нічого». І кожним таким записом пишаєтеся.', 'You write "nothing" in the book. You are proud of every one.'),
  ('Four in the Morning', 'Четверта ранку', 'Four in the Morning'),
  ('The Kettle Is Always On', 'Чайник завжди гарячий', 'The Kettle Is Always On'),
  ('You fill it. You have never emptied it.', 'Ви його наповнюєте. А спорожняє хтось інший.', 'You fill it. You have never emptied it.'),
  ('Somebody Else Can Listen Now', 'Тепер хай слухає хтось інший', 'Somebody Else Can Listen Now'),
  ('You are asleep before you sit down.', 'Ви засинаєте раніше, ніж сідаєте.', 'You are asleep before you sit down.'),
  ('Deep Sleep', 'Міцний сон', 'Deep Sleep'),
  ('Light Sleep', 'Чуткий сон', 'Light Sleep'),
  ('Pages of Dreams', 'Сторінки снів', 'Pages of Dreams'),
  ('Mostly stairs.', 'Переважно сходи.', 'Mostly stairs.'),
  ('You Can Fly Here', 'Тут ви літаєте', 'You Can Fly Here'),
  ('It Followed You Out', 'Воно вийшло за вами', 'It Followed You Out'),
  ('Small, grey, friendly. It does not like mirrors.', 'Мале, сіре, приязне. Дзеркал не любить.', 'Small, grey, friendly. It does not like mirrors.'),
  ('Do Not Wake Them', 'Не будіть', 'Do Not Wake Them'),
  ('Whoever is outside, please be quiet about it.', 'Хто там зараз назовні, будь ласка, тихіше.', 'Whoever is outside, please be quiet about it.'),
  ('Keeping Score', 'Рахунок ведеться', 'Keeping Score'),
  ('There is a notebook. There are two notebooks.', 'Є зошит. Є два зошити.', 'There is a notebook. There are two notebooks.'),
  ('Short Fuse', 'Короткий ґніт', 'Short Fuse'),
  ('It was a long evening.', 'Вечір був довгий.', 'It was a long evening.'),
  ('The Last Word', 'Останнє слово', 'The Last Word'),
  ('You both want it. So far nobody has had it.', 'Його хочете ви обоє. Досі нікому не дісталося.', 'You both want it. So far nobody has had it.'),
  ('Chalk Line on the Floor', 'Крейдяна лінія на підлозі', 'Chalk Line on the Floor'),
  ('This half is yours. The door is in the other half.', 'Ця половина ваша. Двері в іншій.', 'This half is yours. The door is in the other half.'),
  ('Spark', 'Іскра', 'Spark'),
  ('Blaze', 'Пожежа', 'Blaze'),
  ('Inns That Banned You', 'Корчми, куди вас не пускають', 'Inns That Banned You'),
  ('Both of you. It is not fair, and it is never the same reason.', 'Вас обох. Це нечесно, і причина щоразу інша.', 'Both of you. It is not fair, and it is never the same reason.'),
  ('High Noon', 'Рівно опівдні', 'High Noon'),
  ('The Ash Is Still Talking', 'Попіл досі балакає', 'The Ash Is Still Talking'),
  ('You answer it.', 'Ви йому відповідаєте.', 'You answer it.'),
  ('You Would Say It Again', 'Ви б сказали це знову', 'You Would Say It Again'),
  ('You have. Twice, on the way here.', 'Уже й сказали. Двічі, поки йшли сюди.', 'You have. Twice, on the way here.'),
  ('First Place', 'Перше місце', 'First Place'),
  ('Rematch', 'Реванш', 'Rematch'),
  ('Marks on the Wall', 'Риски на стіні', 'Marks on the Wall'),
  ('Two rows. Somebody has been adding to both.', 'Два ряди. Хтось дописує в обидва.', 'Two rows. Somebody has been adding to both.'),
  ('Nobody Kept Count', 'Ніхто не рахував', 'Nobody Kept Count'),
  ('The Other Cup', 'Другий кубок', 'The Other Cup'),
  ('It is the same cup. You turn it round when you pass.', 'Кубок той самий. Проходячи повз, ви його перевертаєте.', 'It is the same cup. You turn it round when you pass.'),
  ('It Was a Draw', 'Була нічия', 'It Was a Draw'),
  ('You both asked to see the rules.', 'Ви обоє попросили показати правила.', 'You both asked to see the rules.'),
  ('Louder', 'Голосніше', 'Louder'),
  ('Sooner', 'Раніше', 'Sooner'),
  ('Doors You Have Slammed', 'Двері, якими грюкнули', 'Doors You Have Slammed'),
  ('The good ones echo.', 'Добрі двері ще довго гудуть.', 'The good ones echo.'),
  ('You Are Both Right', 'Ви обоє праві', 'You Are Both Right'),
  ('The Neighbours Moved', 'Сусіди виїхали', 'The Neighbours Moved'),
  ('They said it was the damp.', 'Сказали, що через вогкість.', 'They said it was the damp.'),
  ('And Another Thing', 'І це ще не все', 'And Another Thing'),
  ('It is three in the morning. It is always three in the morning.', 'Третя ночі. Воно завжди о третій ночі.', 'It is three in the morning. It is always three in the morning.'),
  ('Slowly Now', 'Без поспіху', 'Slowly Now'),
  ('One Move', 'Один рух', 'One Move'),
  ('Dark Windows', 'Темні вікна', 'Dark Windows'),
  ('They put a lamp out for you. It does not help.', 'Для вас виставляють лампу. Не допомагає.', 'They put a lamp out for you. It does not help.'),
  ('The Candle Was Still Warm', 'Свічка була ще тепла', 'The Candle Was Still Warm'),
  ('Mud on Your Boots', 'Болото на чоботях', 'Mud on Your Boots'),
  ('You have not been anywhere. You look at them for a while.', 'Ви нікуди не виходили. Ви довго на них дивитеся.', 'You have not been anywhere. You look at them for a while.'),
  ('Good Day to You', 'І вам доброго дня', 'Good Day to You'),
  ('You tip your hat. It is not your hat.', 'Ви піднімаєте капелюха. Капелюх не ваш.', 'You tip your hat. It is not your hat.'),
  ('Guest', 'Гість', 'Guest'),
  ('Owner', 'Господар', 'Owner'),
  ('Things That Have Moved', 'Речі не на місці', 'Things That Have Moved'),
  ('The chair. The clock. You.', 'Стілець. Годинник. Ви.', 'The chair. The clock. You.'),
  ('Whose House Is This', 'Чия це хата', 'Whose House Is This'),
  ('Two Names on the Door', 'Два імені на дверях', 'Two Names on the Door'),
  ('One of them has been scratched. Not very well.', 'Одне подряпане. Не дуже старанно.', 'One of them has been scratched. Not very well.'),
  ('The Day Did Not Come', 'День не настав', 'The Day Did Not Come'),
  ('You waited up for it. You did wait.', 'Ви чекали на нього. Справді чекали.', 'You waited up for it. You did wait.'),
  ('Not Me', 'Це не я', 'Not Me'),
  ('You strike back for 70% of your attack and leave the foe Cursed.', 'Ви б''єте у відповідь на 70% вашої атаки й лишаєте на ворогові Прокляття.', 'You strike back for 70% of your attack and leave the foe Cursed.'),
  ('It hit the wrong one. The right one hits back.', 'Удар прийшов не за адресою. Відповідь прийде за адресою.', 'It hit the wrong one. The right one hits back.'),
  ('Four Eyes', 'Чотири ока', 'Four Eyes'),
  ('The blow is halved, a shield worth 10% of your health goes up and your skills are ready one turn sooner.', 'Удар удвічі слабший, здіймається щит у 10% вашого здоров''я, а ваші вміння готові на хід раніше.', 'The blow is halved, a shield worth 10% of your health goes up and your skills are ready one turn sooner.'),
  ('One pair watches the blade, the other one the feet.', 'Одна пара стежить за лезом, друга за ногами.', 'One pair watches the blade, the other one the feet.'),
  ('Sit Down a Minute', 'Присядь на хвильку', 'Sit Down a Minute'),
  ('You recover 15% of your health, and a shield worth 12% goes up.', 'Ви відновлюєте 15% здоров''я, і здіймається щит у 12%.', 'You recover 15% of your health, and a shield worth 12% goes up.'),
  ('There is always somebody to say it.', 'Завжди є кому це сказати.', 'There is always somebody to say it.'),
  ('One Blanket', 'Одна ковдра на двох', 'One Blanket'),
  ('Kindred only. More health.', 'Лише для Злагоди. Більше здоров''я.', 'Kindred only. More health.'),
  ('Shouting at a Mirror', 'Кричати на дзеркало', 'Shouting at a Mirror'),
  ('Riven only. More damage.', 'Лише для Розбрату. Більше шкоди.', 'Riven only. More damage.'),
  ('Study: Both Good Hands', 'Вивчення: Обидві руки добрі', 'Study: Both Good Hands'),
  ('The bonuses of the Both Good Hands mastery grow while you wear it.', 'Бонуси майстерності «Обидві руки добрі» зростають, поки ви її носите.', 'The bonuses of the Both Good Hands mastery grow while you wear it.'),
  ('Study: Eats for Two', 'Вивчення: Їсть за двох', 'Study: Eats for Two'),
  ('The bonuses of the Eats for Two mastery grow while you wear it.', 'Бонуси майстерності «Їсть за двох» зростають, поки ви її носите.', 'The bonuses of the Eats for Two mastery grow while you wear it.'),
  ('Study: Sleeps for Nobody', 'Вивчення: Не спить ні за кого', 'Study: Sleeps for Nobody'),
  ('The bonuses of the Sleeps for Nobody mastery grow while you wear it.', 'Бонуси майстерності «Не спить ні за кого» зростають, поки ви її носите.', 'The bonuses of the Sleeps for Nobody mastery grow while you wear it.'),
  ('Study: Two Purses', 'Вивчення: Два гаманці', 'Study: Two Purses'),
  ('The bonuses of the Two Purses mastery grow while you wear it.', 'Бонуси майстерності «Два гаманці» зростають, поки ви її носите.', 'The bonuses of the Two Purses mastery grow while you wear it.'),
  ('Sleeps in Both Beds', 'Спить в обох ліжках', 'Sleeps in Both Beds'),
  ('Fed Twice', 'Годується двічі', 'Fed Twice'),
  ('Knows You Both', 'Знає вас обох', 'Knows You Both'),
  ('Waits Up', 'Чекає допізна', 'Waits Up'),
  ('Good Morning, Good Night', 'Добрий ранок, добра ніч', 'Good Morning, Good Night'),
  ('Brings Both Slippers', 'Несе обидва капці', 'Brings Both Slippers'),
  ('Skill, every 5 turns: brings you something warm and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить щось тепле й зцілює вас на 10%.', 'Skill, every 5 turns: brings you something warm and heals you for 10%.'),
  ('One of the Family', 'Свій у родині', 'One of the Family'),
  ('Growls at One of You', 'Гарчить на одне з вас', 'Growls at One of You'),
  ('Will Not Say Which', 'На кого, не каже', 'Will Not Say Which'),
  ('Two Collars', 'Два нашийники', 'Two Collars'),
  ('Hides Under the Table', 'Ховається під стіл', 'Hides Under the Table'),
  ('Picks a Side', 'Стає на чийсь бік', 'Picks a Side'),
  ('Bites Whoever Is Out', 'Кусає того, хто назовні', 'Bites Whoever Is Out'),
  ('Skill, every 5 turns: it has had enough, and bites for 200% damage.', 'Уміння, кожні 5 ходів: терпець уривається, укус на 200% шкоди.', 'Skill, every 5 turns: it has had enough, and bites for 200% damage.'),
  ('Only Its Own', 'Сама по собі', 'Only Its Own'),
  ('Stray Shadow', 'Приблудна Тінь', 'Stray Shadow'),
  ('It came loose from somebody at a fair. It will walk behind you until it finds them. It is not looking very hard.', 'На якомусь ярмарку вона від когось відчепилася. Ходитиме за вами, доки не знайде господаря. Шукає не дуже старанно.', 'It came loose from somebody at a fair. It will walk behind you until it finds them. It is not looking very hard.'),
  ('Twinsoul trainer', 'Наставник двоєдушців', 'Twinsoul trainer'),
  ('A small house with two front doors. Knock on the right one for the time of day.', 'Маленька хатина з двома дверима. Стукайте в ті, що годяться для цієї пори доби.', 'A small house with two front doors. Knock on the right one for the time of day.'),
  ('Two and Two', 'Два й два', 'Two and Two'),
  ('There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.', 'Стілець тут один, і сидимо ми на ньому по черзі. До вечора його займає Отто й лишає крихти. А я Ільза. Ні, це не фокус, і ні, поговорити з обома не вийде. Під підлогою завелися мохові жуки. З двома впорайтеся так, як завжди. А ще з двома так, як ніколи б не стали. А тоді зверніть увагу, хто це зробив. Якщо обидва рази та сама душа, приходьте, я відправлю вас до Вартових. Їм завжди бракує людей.', 'There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.'),
  ('Twinblade', 'Двоклинок', 'Twinblade'),
  ('Two-handed: one handle with a blade at each end, one bright and one dark. It hits with your Spirit and half of your Agility, strikes twice 5% more often and gives 2% dodge. Reach 2.', 'Дворучний: одне руків''я й по клинку з кожного кінця, світлий і темний. Б''є вашим Духом і половиною вашої Спритності, на 5% частіше завдає подвійного удару й дає 2% ухилення. Досяжність 2.', 'Two-handed: one handle with a blade at each end, one bright and one dark. It hits with your Spirit and half of your Agility, strikes twice 5% more often and gives 2% dodge. Reach 2.'),
  ('Twinblades', 'Двоклинки', 'Twinblades'),
  ('Twinblades, for the Twinsoul.', 'Двоклинки, для Двоєдушця.', 'Twinblades, for the Twinsoul.'),
  ('Crooked Twinblade', 'Кривий двоклинок', 'Crooked Twinblade'),
  ('Mended Twinblade', 'Латаний двоклинок', 'Mended Twinblade'),
  ('Even Twinblade', 'Рівний двоклинок', 'Even Twinblade'),
  ('Turning Twinblade', 'Обертовий двоклинок', 'Turning Twinblade'),
  ('Dusk Twinblade', 'Присмерковий двоклинок', 'Dusk Twinblade'),
  ('Mirrored Twinblade', 'Дзеркальний двоклинок', 'Mirrored Twinblade'),
  ('Restless Twinblade', 'Невсипущий двоклинок', 'Restless Twinblade'),
  ('Solstice Twinblade', 'Сонцеворотний двоклинок', 'Solstice Twinblade'),
  ('Unparted Twinblade', 'Нерозлучний двоклинок', 'Unparted Twinblade'),
  ('Midnight Noon Twinblade', 'Опівнічно-полудневий двоклинок', 'Midnight Noon Twinblade'),
  ('Light on one side, dark on the other. Both sides are the inside.', 'З одного боку світлий, з другого темний. І обидва боки виворітні.', 'Light on one side, dark on the other. Both sides are the inside.'),
  ('Patched Two-Sided Hood', 'Латаний двобічний каптур', 'Patched Two-Sided Hood'),
  ('Linen Two-Sided Hood', 'Лляний двобічний каптур', 'Linen Two-Sided Hood'),
  ('Woollen Two-Sided Hood', 'Вовняний двобічний каптур', 'Woollen Two-Sided Hood'),
  ('Felt Two-Sided Hood', 'Повстяний двобічний каптур', 'Felt Two-Sided Hood'),
  ('Quilted Two-Sided Hood', 'Стьобаний двобічний каптур', 'Quilted Two-Sided Hood'),
  ('Waxed Two-Sided Hood', 'Вощений двобічний каптур', 'Waxed Two-Sided Hood'),
  ('Velvet Two-Sided Hood', 'Оксамитовий двобічний каптур', 'Velvet Two-Sided Hood'),
  ('Starched Two-Sided Hood', 'Накрохмалений двобічний каптур', 'Starched Two-Sided Hood'),
  ('Brocade Two-Sided Hood', 'Парчевий двобічний каптур', 'Brocade Two-Sided Hood'),
  ('Seamless Two-Sided Hood', 'Безшовний двобічний каптур', 'Seamless Two-Sided Hood'),
  ('Split Twinblade', 'Розколотий двоклинок', 'Split Twinblade'),
  ('It was one sword. Then there was an argument.', 'Це був один меч. Потім сталася суперечка.', 'It was one sword. Then there was an argument.'),
  ('Spare Key', 'Запасний ключ', 'Spare Key'),
  ('Under the mat, for whoever comes home.', 'Під килимком, для того, хто прийде додому.', 'Under the mat, for whoever comes home.'),
  ('Heads and Tails', 'Орел і решка', 'Heads and Tails'),
  ('Thrown four hundred times. It always lands on the edge.', 'Кидали чотири сотні разів. Щоразу стає на ребро.', 'Thrown four hundred times. It always lands on the edge.'),
  ('Two Spoons', 'Дві ложки', 'Two Spoons'),
  ('The set had twelve. These two would not lie next to the others.', 'У наборі було дванадцять. Ці дві не хотіли лежати поруч з рештою.', 'The set had twelve. These two would not lie next to the others.'),
  ('See You Tomorrow', 'До завтра', 'See You Tomorrow'),
  ('Said at the door every evening. So far it has been true.', 'Кажуть на порозі щовечора. Досі це була правда.', 'Said at the door every evening. So far it has been true.'),
  ('Crumbs', 'Крихти', 'Crumbs'),
  ('Somebody eats over it. Somebody else sharpens it.', 'Хтось над ним їсть. Хтось інший його гострить.', 'Somebody eats over it. Somebody else sharpens it.'),
  ('The Other Half of the Story', 'Друга половина історії', 'The Other Half of the Story'),
  ('You have only ever heard the first half. It was you telling it.', 'Ви чули лише першу половину. Самі ж її й розповідали.', 'You have only ever heard the first half. It was you telling it.'),
  ('Late Supper, Early Breakfast', 'Пізня вечеря, ранній сніданок', 'Late Supper, Early Breakfast'),
  ('The same plate. It is still warm.', 'Тарілка та сама. Вона ще тепла.', 'The same plate. It is still warm.'),
  ('Two Graves, One Name', 'Дві могили, одне ім''я', 'Two Graves, One Name'),
  ('The dates do not match. The stonecutter asked twice.', 'Дати не сходяться. Каменяр двічі перепитав.', 'The dates do not match. The stonecutter asked twice.'),
  ('Sunrise over Sunset', 'Схід над заходом', 'Sunrise over Sunset'),
  ('Forged in one night by two smiths who never spoke.', 'Його скували за одну ніч двоє ковалів, що не розмовляли.', 'Forged in one night by two smiths who never spoke.'),
  ('Do Not Disturb', 'Не турбувати', 'Do Not Disturb'),
  ('It hangs on the inside of the door. That is what worries people.', 'Висить із внутрішнього боку дверей. Це й непокоїть.', 'It hangs on the inside of the door. That is what worries people.'),
  ('Whoever Is Left', 'Хто лишиться', 'Whoever Is Left'),
  ('There was always one of them left. There still is.', 'Когось одного завжди лишало живим. І досі лишає.', 'There was always one of them left. There still is.'),
  ('You First', 'Спершу ти', 'You First'),
  ('Two of them stood at the last door, being polite.', 'Двоє стояли біля останніх дверей і поступалися одне одному.', 'Two of them stood at the last door, being polite.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
