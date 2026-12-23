-- v0.35.5 "The Hourkeeper": the fourteenth class.
--   Sand      0 to 6, one more every turn. It buys back time.
--   memory    the fight remembers the last three turns: the health at the start of each, the damage dealt in it, the blows that missed, the shield of the foe.
--             Take back 1, 2 or 3 of them (2, 3 or 4 Sand, no turn spent): 60% of the health lost since then comes back, with it goes whatever bleeds, burns or
--             poisons, a shield that the foe has put up since then is gone, and the blows that missed land. After that the memory is empty.
--   subclass  Remembrancer: the turns taken back also happen again: the damage dealt in them lands once more, at a part of it. Stop the Clock: for one turn the foe
--             does nothing. Spendthrift: borrows turns from the future. One more action now; the foe takes that turn back when it suits it (four turns later, or
--             once the hero is under half health). An owed turn makes every blow stronger, and it can be paid off in Sand. In the ring the rival decides when.
-- New keys in skills.fx: sand: n, pour: x, again: x, later: [x, turns], owe: x, borrow: 1, settle: n, recall: n; for the three skills at hand: stop: x, lend: 1, repay: 1.
-- New keys on the mechanic (h_state.cm): n (Sand), sg (part of a grain), mem (what is remembered, the oldest first: {t: turn, h: health at its start, s: shield of
--   the foe then, d: damage dealt in it, m: blows that missed in it, in attacks}), mh / ms / md / mm (the same for the turn that goes on), db (owed turns: the turn
--   in which each was borrowed), du (the foe takes one back in this turn), bt (the turn of the last loan), ub (the turn of the last way back), lt (blows that land
--   later: [{t: turns left + 1, m, dt}]), sp (the clock stands still: the bonus of this turn).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/hourkeeper.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A fourteenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''marshal''::text%' and pg_get_constraintdef(oid) not like '%''hourkeeper''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''marshal''::text', '''marshal''::text, ''hourkeeper''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', 'array[''side'', ''plant'', ''charge'', ''void'']', 'array[''side'', ''plant'', ''charge'', ''void'', ''stop'', ''repay'', ''recall'']');
select pg_temp.patch('public.skill_tags(public.skills)', '''charge'', ''cmd'', ''held'']', '''charge'', ''cmd'', ''held'', ''lend'', ''credit'', ''settle'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('remembrancer', 'hourkeeper', 'Remembrancer', 'Lives in the past', 'You remember everything that has happened here, and you do not agree with all of it.', '{"hp_pct":0.05,"dmg_pct":0.04,"mregen":0.01}', 27),
('spendthrift', 'hourkeeper', 'Spendthrift', 'Lives on borrowed time', 'There is plenty of time. You know, because you have been borrowing it.', '{"dmg_pct":0.06,"crit":0.03,"def_pct":0.03}', 28)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('mainspring', 'hourkeeper', 'Mainspring', 'You know how it works. It was working until you opened it.', 1, 'remembrancer'),
('archivist', 'hourkeeper', 'Archivist', 'Everything that has ever happened is in a box, and the box has a number.', 2, 'remembrancer'),
('bellringer', 'hourkeeper', 'Bellringer', 'You ring it every hour. Nobody has complained. You have not heard anybody at all for years.', 3, 'remembrancer'),
('nostalgist', 'hourkeeper', 'Nostalgist', 'It was better before. You were shorter, and it rained, and it was better.', 4, 'remembrancer'),
('sandman', 'hourkeeper', 'Sandman', 'A pinch for children, a handful for adults, a bucket for trolls.', 5, 'remembrancer'),
('early_bird', 'hourkeeper', 'Early Bird', 'You got here before the fight. The first half is already won.', 1, 'spendthrift'),
('procrastinator', 'hourkeeper', 'Procrastinator', 'You will get to it. It will be wonderful when you do.', 2, 'spendthrift'),
('defaulter', 'hourkeeper', 'Defaulter', 'You will pay. Not today, not here, and not with your own money.', 3, 'spendthrift'),
('time_thief', 'hourkeeper', 'Time Thief', 'You only take minutes. Nobody counts the minutes.', 4, 'spendthrift'),
('centenarian', 'hourkeeper', 'Centenarian', 'You have borrowed so much from your old age that it has come to see what you are doing with it.', 5, 'spendthrift')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (61)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('big_hand', 'hourkeeper', 'Big Hand', 'It has been pointing at this foe all day. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('tick_and_tock', 'hourkeeper', 'Tick and Tock', 'The second one is always a surprise. 2 hits of 85%.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 0.85, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('wind_it_up', 'hourkeeper', 'Wind It Up', 'Forty turns of the key. On the forty-first it breaks. You hit 18% harder for 3 turns. +1 Sand.', 10, 6, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, 'atk', 0.18, 3, null, '{"sand":1}'),
('five_more_minutes', 'hourkeeper', 'Five More Minutes', 'Nobody has ever been refused them. You heal 18% of max HP. +1 Sand.', 15, 6, 15, 'class', null, 'support', 24, 1142, false, 0, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"sand":1}'),
('sand_in_the_eyes', 'hourkeeper', 'Sand in the Eyes', 'It was keeping time. Now it is keeping somebody busy. 150% arcane damage. The foe hits 20% softer for 3 turns.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('this_time_yesterday', 'hourkeeper', 'This Time Yesterday', 'You did something very good yesterday, at this time. Here it is again. 130% arcane damage. Then what you did last turn happens again, at 60%.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"again":0.6}'),
('see_you_later', 'hourkeeper', 'See You Later', 'You leave politely. The blow stays for tea. 120% arcane damage. It lands once more 2 turns later, for 180%.', 38, 9, 38, 'class', null, 'physical', 45, 5055, true, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"later":[1.8,2]}'),
('midnight_strikes', 'hourkeeper', 'Midnight Strikes', 'Twelve times. You only need it to stand still for four. 190% shadow damage. The foe misses its next attack.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 1.9, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('overdue', 'hourkeeper', 'Overdue', 'It should have happened last week. 160% arcane damage. +18% for each Sand you hold.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"held":0.18}'),
('the_end_of_time_briefly', 'hourkeeper', 'The End of Time, Briefly', 'It ends. Then somebody finds the key. 200% arcane damage. All your Sand goes into the blow: +40% for each.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"pour":0.4}'),
('where_were_we', 'hourkeeper', 'Where Were We', 'You find the page. Then you find the jaw. 140% arcane damage. Then what you did last turn happens again, at 40%.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'remembrancer', '{"again":0.4}'),
('never_forgets_a_face', 'hourkeeper', 'Never Forgets a Face', 'Least of all one that you have just changed. 160% shadow damage. Then 30% more every turn for 3 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'remembrancer', '{}'),
('as_you_were', 'hourkeeper', 'As You Were', 'Everything goes back to its place. That includes you. You gain a shield of 10% of max HP. Takes back 1 turn, for no Sand.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.1, 1, 'arcane', null, false, null, 0, 0, 'remembrancer', '{"recall":1}'),
('it_was_heavier_then', 'hourkeeper', 'It Was Heavier Then', 'So was everything. You lift it anyway. 170% damage. +14% for each Sand you hold.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'remembrancer', '{"held":0.14}'),
('put_it_on_the_bill', 'hourkeeper', 'Put It on the Bill', 'The bill is somebody else''s. The handwriting is yours. 120% damage. It also borrows a turn: you act once more, and owe one turn more.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'spendthrift', '{"credit":1}'),
('later_later', 'hourkeeper', 'Later, Later', 'You say it to the blow. The blow has heard it before. 100% arcane damage. It lands once more 2 turns later, for 140%. The foe hits 15% softer for 2 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'spendthrift', '{"later":[1.4,2]}'),
('a_spare_hour', 'hourkeeper', 'A Spare Hour', 'It was behind the sofa, with a spoon. You recover 12% of mana. +2 Sand.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0.12, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'spendthrift', '{"sand":2}'),
('nothing_left_for_tomorrow', 'hourkeeper', 'Nothing Left for Tomorrow', 'Tomorrow you will be very angry with yourself. 170% shadow damage. +35% for each turn you owe.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'spendthrift', '{"owe":0.35}'),
('one_cog_left_over', null, 'One Cog Left Over', 'You put everything back. This one is sharp. 170% damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'mainspring', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('wound_too_tight', null, 'Wound Too Tight', 'You let go and step back. Then you step back again. 80% damage. It lands once more 2 turns later, for 220%.', 26, 6, 126, 'subclass', 'mainspring', 'physical', 34, 2755, false, 0.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"later":[2.2,2]}'),
('to_the_second', null, 'To the Second', 'It was going to blink. You know when. 190% arcane damage. Always a critical hit.', 33, 7, 133, 'subclass', 'mainspring', 'physical', 46, 4034, false, 1.9, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_whole_mechanism', null, 'The Whole Mechanism', 'Four hundred pieces, and all of them are going the same way. 4 hits of 55% lightning. +20% for each Sand you hold.', 40, 9, 140, 'subclass', 'mainspring', 'physical', 65, 5488, true, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{"held":0.2}'),
('filed_under_b', null, 'Filed Under B', 'For "beast". The drawer bites too. 170% arcane damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'archivist', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('box_number_nine', null, 'Box Number Nine', 'Last turn is in it. It is heavier than it looks. 130% damage. Then what you did last turn happens again, at 70%.', 26, 6, 126, 'subclass', 'archivist', 'physical', 34, 2755, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"again":0.7}'),
('fill_in_this_form', null, 'Fill In This Form', 'The foe has started. You gave it a very bad pen. You recover 10% of mana. Your other skills are ready 1 turn sooner. +2 Sand.', 33, 7, 133, 'subclass', 'archivist', 'support', 46, 4034, false, 0, 1, false, false, 0, 0.1, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"sand":2,"wind":1}'),
('it_is_all_written_down', null, 'It Is All Written Down', 'Every blow, with the date. You read it aloud. 180% arcane damage. Then what you did last turn happens again, at 100%.', 40, 9, 140, 'subclass', 'archivist', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"again":1}'),
('one_oclock', null, 'One O''Clock', 'It is only one. The whole valley is awake. 170% lightning damage. Then 30% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'bellringer', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('half_past', null, 'Half Past', 'It is a small bell. It is very near the ear. 2 hits of 95% lightning.', 26, 6, 126, 'subclass', 'bellringer', 'physical', 34, 2755, false, 0.95, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('everybody_up', null, 'Everybody Up', 'It is still dark. That is not a reason. You and your party hit 18% harder for 3 turns. +1 Sand.', 33, 7, 133, 'subclass', 'bellringer', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, true, 'atk', 0.18, 3, null, '{"sand":1}'),
('all_twelve', null, 'All Twelve', 'You have never stopped at eleven. You are afraid to find out. 5 hits of 42% lightning. The foe misses its next attack.', 40, 9, 140, 'subclass', 'bellringer', 'physical', 65, 5488, true, 0.42, 5, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('when_it_was_still_warm', null, 'When It Was Still Warm', 'There was a stove. Somebody had put your socks on it. You and your party heal 16% of max HP. +1 Sand.', 20, 5, 120, 'subclass', 'nostalgist', 'support', 22, 1810, false, 0, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, true, null, 0, 0, null, '{"sand":1}'),
('they_do_not_make_them_like_this', null, 'They Do Not Make Them Like This', 'It has a proper handle, and your whole opinion behind it. 180% damage.', 26, 6, 126, 'subclass', 'nostalgist', 'physical', 34, 2755, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('old_song_wrong_words', null, 'Old Song, Wrong Words', 'It cries a little. Monsters were small once. 150% shadow damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'nostalgist', 'physical', 46, 4034, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('the_good_old_days', null, 'The Good Old Days', 'You go back for a moment. Somebody has moved the furniture. You and your party heal 12% of max HP. Takes back 2 turns, for no Sand.', 40, 9, 140, 'subclass', 'nostalgist', 'support', 65, 5488, true, 0, 1, false, false, 0.12, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0, null, '{"recall":2}'),
('a_pinch', null, 'A Pinch', 'It is for children. You are being careful. 160% arcane damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'sandman', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('heavy_eyelids', null, 'Heavy Eyelids', 'It says that it is only resting them. 160% shadow damage. The foe misses its next attack.', 26, 6, 126, 'subclass', 'sandman', 'physical', 34, 2755, false, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('the_dream_about_falling', null, 'The Dream About Falling', 'It is always the same cliff. You built it. 170% shadow damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'sandman', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('the_whole_bucket', null, 'The Whole Bucket', 'You had been saving it for a troll. 180% arcane damage. All your Sand goes into the blow: +45% for each.', 40, 9, 140, 'subclass', 'sandman', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"pour":0.45}'),
('before_breakfast', null, 'Before Breakfast', 'Yours. It was going to have you for its own. 190% damage.', 20, 5, 120, 'subclass', 'early_bird', 'physical', 22, 1810, false, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('up_with_the_sun', null, 'Up with the Sun', 'The sun is a little late. You have said so to it. 160% fire damage. Then 35% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'early_bird', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('already_done', null, 'Already Done', 'You did it this morning. Nobody was up to see. You get +12% critical hit chance for 3 turns. It also borrows a turn: you act once more, and owe one turn more.', 33, 7, 133, 'subclass', 'early_bird', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, 'crit', 0.12, 3, null, '{"credit":1}'),
('the_worm', null, 'The Worm', 'It is a very big worm. You were very early. 200% damage. Always a critical hit.', 40, 9, 140, 'subclass', 'early_bird', 'physical', 65, 5488, true, 2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('starting_on_monday', null, 'Starting on Monday', 'It is Wednesday. The foe relaxes. 60% arcane damage. It lands once more 3 turns later, for 240%.', 20, 5, 120, 'subclass', 'procrastinator', 'physical', 22, 1810, false, 0.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"later":[2.4,3]}'),
('one_small_thing_first', null, 'One Small Thing First', 'You sharpen a pencil. You do not own any paper. You gain a shield of 16% of max HP. +1 Sand.', 26, 6, 126, 'subclass', 'procrastinator', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.16, 1, 'arcane', null, false, null, 0, 0, null, '{"sand":1}'),
('under_the_rug', null, 'Under the Rug', 'There was a lot of it. The rug is moving now. 170% shadow damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'procrastinator', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('all_of_it_the_night_before', null, 'All of It, the Night Before', 'You had a month. You use the last eleven minutes. 160% arcane damage. All your Sand goes into the blow: +45% for each.', 40, 9, 140, 'subclass', 'procrastinator', 'physical', 65, 5488, true, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"pour":0.45}'),
('on_credit', null, 'On Credit', 'You take it, you hit with it, and you ask what it costs. 150% damage. It also borrows a turn: you act once more, and owe one turn more.', 20, 5, 120, 'subclass', 'defaulter', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"credit":1}'),
('small_print', null, 'Small Print', 'Page nine. It should have read page nine. 170% shadow damage. Then 40% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'defaulter', 'physical', 34, 2755, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('somebody_elses_signature', null, 'Somebody Else''s Signature', 'It says that the foe agrees to all of this. 180% shadow damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'defaulter', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('bankrupt', null, 'Bankrupt', 'You turn out your pockets. Everything you owe falls on the foe. 180% damage. +60% for each turn you owe. Then one turn that you owe is paid off.', 40, 9, 140, 'subclass', 'defaulter', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"owe":0.6,"settle":1}'),
('do_you_have_a_minute', null, 'Do You Have a Minute', 'It had one. Now you do. 170% shadow damage. The foe misses its next attack.', 20, 5, 120, 'subclass', 'time_thief', 'physical', 22, 1810, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('light_fingers', null, 'Light Fingers', 'Out comes a purse, a watch, and most of the afternoon. 2 hits of 95%. +1 Sand.', 26, 6, 126, 'subclass', 'time_thief', 'physical', 34, 2755, false, 0.95, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"sand":1}'),
('where_did_the_day_go', null, 'Where Did the Day Go', 'It was morning. The foe is almost sure of it. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.', 33, 7, 133, 'subclass', 'time_thief', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"void":1}'),
('all_your_tomorrows', null, 'All Your Tomorrows', 'They fit in one bag. You had expected more. 200% shadow damage. +30% for each Sand you hold.', 40, 9, 140, 'subclass', 'time_thief', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"held":0.3}'),
('in_my_day', null, 'In My Day', 'You start to tell it. Halfway through it sits down. 170% damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'centenarian', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('the_bad_knee', null, 'The Bad Knee', 'It says that it will rain, and that a blow is coming. You defend this turn. You gain a shield of 16% of max HP. +1 Sand.', 26, 6, 126, 'subclass', 'centenarian', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.16, 1, 'physical', null, false, null, 0, 0, null, '{"sand":1}'),
('the_walking_stick', null, 'The Walking Stick', 'Nobody expects the walking stick. 180% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'centenarian', 'physical', 46, 4034, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('seen_worse', null, 'Seen Worse', 'You begin to name them. It takes a while. 200% damage. You heal 14% of max HP.', 40, 9, 140, 'subclass', 'centenarian', 'physical', 65, 5488, true, 2, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('stop_the_clock', 'hourkeeper', 'Stop the Clock', 'Everybody stops. One pigeon has not been told. The foe forgets the move it has announced and does not strike this turn, and until the turn ends you hit 25% harder. It costs 4 Sand and no turn. In the ring your rival hits 40% softer in the next turn.', 10, 7, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, 'remembrancer', '{"stop":0.25}'),
('borrow_a_turn', 'hourkeeper', 'Borrow a Turn', 'It comes from a Thursday that you were not going to use. You act once more this turn, and it costs no Sand. The foe will want that turn back: 4 turns later, or sooner if you fall under half of your health. Then it strikes you once more. While you owe, you hit 8% harder for each owed turn. You can owe 2.', 10, 0, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'spendthrift', '{"lend":1}'),
('paid_in_sand', 'hourkeeper', 'Paid in Sand', 'It counts the grains. You let it. You pay off one turn that you owe, and the foe gets nothing for it. It costs 3 Sand and no turn.', 10, 0, 192, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'spendthrift', '{"repay":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_never_late', 'hourkeeper', null, 'Never Late', '{"skill_pct":0.12,"atk_pct":0.08}', 0),
('m_a_good_nights_sleep', 'hourkeeper', null, 'A Good Night''s Sleep', '{"hp_pct":0.15,"res_all":0.04}', 1),
('m_always_in_a_hurry', 'hourkeeper', null, 'Always in a Hurry', '{"atk_pct":0.15,"crit":0.03,"heal_power":-0.1}', 2),
('m_paid_by_the_hour', 'hourkeeper', null, 'Paid by the Hour', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_oil_on_the_cuffs', 'hourkeeper', 'mainspring', 'Oil on the Cuffs', '{"crit_dmg":0.25,"crit":0.02}', 4),
('m_counts_under_the_breath', 'hourkeeper', 'mainspring', 'Counts Under the Breath', '{"skill_pct":0.1,"mana_pct":0.08}', 5),
('m_dust_in_the_lungs', 'hourkeeper', 'archivist', 'Dust in the Lungs', '{"skill_pct":0.12,"hp_pct":0.04}', 6),
('m_knows_the_shelf', 'hourkeeper', 'archivist', 'Knows the Shelf', '{"pen":0.04,"mana_pct":0.12}', 7),
('m_cotton_in_the_ears', 'hourkeeper', 'bellringer', 'Cotton in the Ears', '{"atk_pct":0.1,"res_all":0.04}', 8),
('m_arms_like_ropes', 'hourkeeper', 'bellringer', 'Arms Like Ropes', '{"double_strike":0.05,"atk_pct":0.05}', 9),
('m_keeps_every_letter', 'hourkeeper', 'nostalgist', 'Keeps Every Letter', '{"heal_power":0.2,"hp_pct":0.06}', 10),
('m_portrait_in_the_hat', 'hourkeeper', 'nostalgist', 'Portrait in the Hat', '{"hp_pct":0.12,"mana_pct":0.08}', 11),
('m_slippers_in_the_fog', 'hourkeeper', 'sandman', 'Slippers in the Fog', '{"weaken":0.08,"dodge":0.02}', 12),
('m_has_not_slept_since', 'hourkeeper', 'sandman', 'Has Not Slept Since', '{"skill_pct":0.1,"dmg_shadow":0.08}', 13),
('m_up_at_four', 'hourkeeper', 'early_bird', 'Up at Four', '{"atk_pct":0.1,"crit":0.03}', 14),
('m_cold_porridge', 'hourkeeper', 'early_bird', 'Cold Porridge', '{"crit_dmg":0.2,"hp_pct":0.05}', 15),
('m_a_good_chair', 'hourkeeper', 'procrastinator', 'A Good Chair', '{"hp_pct":0.12,"crit_dmg":0.1}', 16),
('m_works_best_at_night', 'hourkeeper', 'procrastinator', 'Works Best at Night', '{"crit_dmg":0.25,"skill_pct":0.04}', 17),
('m_empty_pockets', 'hourkeeper', 'defaulter', 'Empty Pockets', '{"atk_pct":0.12,"lifesteal":0.02}', 18),
('m_leaves_by_the_window', 'hourkeeper', 'defaulter', 'Leaves by the Window', '{"dodge":0.03,"lifesteal":0.03}', 19),
('m_quiet_shoes', 'hourkeeper', 'time_thief', 'Quiet Shoes', '{"crit":0.04,"dodge":0.02}', 20),
('m_eleven_watches', 'hourkeeper', 'time_thief', 'Eleven Watches', '{"pen":0.05,"crit":0.02}', 21),
('m_a_spoon_of_honey', 'hourkeeper', 'centenarian', 'A Spoon of Honey', '{"hp_pct":0.12,"heal_power":0.1}', 22),
('m_skin_like_bark', 'hourkeeper', 'centenarian', 'Skin Like Bark', '{"def_pct":0.08,"thorns":0.12}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_remembrancer_root', null, 1, 0, 'Remembrancer', 'You remember everything that has happened here, and you do not agree with all of it.', 'multi', 0, 1, 'branch', 'Remembrancer', 'start', 0, 905, '{}', null, 10, null, 'remembrancer', '{}', null, null, null, null, null, null),
('b_remembrancer_t1', null, 1, 1, 'Remembrancer', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'minor', 0, 745, '{b_remembrancer_root}', null, 10, null, 'remembrancer', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_remembrancer_t2', null, 1, 2, 'Never Late', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'notable', 0, 625, '{b_remembrancer_t1}', null, 10, null, 'remembrancer', '{"skill_pct":0.06,"atk_pct":0.04}', 'm_never_late', null, null, null, null, null),
('b_remembrancer_fork_a', null, 1, 3, 'Long Memory', 'You remember the day before the day before.', 'multi', 0, 1, 'branch', 'Remembrancer', 'fork', -33, 475, '{b_remembrancer_t2}', null, 12, null, 'remembrancer', '{"back:turns":1}', null, null, null, null, 'b_remembrancer_fork', null),
('b_remembrancer_fork_b', null, 1, 4, 'Good Memory', 'You remember exactly where it did not hurt.', 'multi', 0, 1, 'branch', 'Remembrancer', 'fork', 33, 475, '{b_remembrancer_t2}', null, 12, null, 'remembrancer', '{"back:heal":0.08}', null, null, null, null, 'b_remembrancer_fork', null),
('b_remembrancer_fork', null, 1, 5, 'Remembrancer', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'minor', 0, 335, '{b_remembrancer_t2,b_remembrancer_fork_a,b_remembrancer_fork_b}', null, 10, null, 'remembrancer', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_remembrancer_m_a_good_nights_sleep', null, 1, 6, 'A Good Night''s Sleep', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'notable', -350, 635, '{b_remembrancer_t1}', null, 10, null, 'remembrancer', '{"hp_pct":0.075,"res_all":0.02}', 'm_a_good_nights_sleep', null, null, null, null, null),
('b_remembrancer_m_always_in_a_hurry', null, 1, 7, 'Always in a Hurry', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'curse', 355, 530, '{b_remembrancer_t2}', null, 15, null, 'remembrancer', '{"atk_pct":0.075,"crit":0.015,"heal_power":-0.05}', 'm_always_in_a_hurry', null, null, null, null, null),
('b_remembrancer_m_paid_by_the_hour', null, 1, 8, 'Paid by the Hour', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'notable', -355, 390, '{b_remembrancer_t2}', null, 25, null, 'remembrancer', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_paid_by_the_hour', null, null, null, null, null),
('b_remembrancer_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Remembrancer', 'graft', 350, 370, '{b_remembrancer_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'remembrancer', '{}', null, null, null, null, null, null),
('b_remembrancer_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'minor', 0, 1090, '{b_remembrancer_root}', null, 40, null, 'remembrancer', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_remembrancer_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Remembrancer', 'notable', -270, 1190, '{b_remembrancer_d1}', null, 44, null, 'remembrancer', '{"skill_pct":0.048,"atk_pct":0.032}', null, null, null, null, null, null),
('b_remembrancer_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Remembrancer', 'minor', -450, 1262, '{b_remembrancer_d2}', null, 48, null, 'remembrancer', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_remembrancer_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Remembrancer', 'notable', -640, 1300, '{b_remembrancer_d3}', null, 55, null, 'remembrancer', '{"skill_pct":0.06,"atk_pct":0.04}', null, null, null, null, null, null),
('b_remembrancer_combo', null, 1, 14, 'We Have Been Here Before', 'Turn left. No. The other left, from last time.', 'multi', 0, 1, 'branch', 'Remembrancer', 'combo', 270, 1190, '{b_remembrancer_d1}', null, 40, null, 'remembrancer', '{"combo:dmg":0.05,"back:dmg":0.1}', null, null, null, null, null, null),
('b_remembrancer_curse', null, 1, 15, 'Stuck in One Day', 'It is Tuesday. Yesterday was Tuesday too.', 'multi', 0, 1, 'branch', 'Remembrancer', 'curse', 620, 1290, '{b_remembrancer_combo}', null, 50, null, 'remembrancer', '{"back:dmg":0.3,"back:heal":0.1,"hp_pct":-0.1}', null, null, null, null, null, null),
('mainspring_fork_a', 'mainspring', 1, 16, 'Weights', null, 'multi', 0, 1, 'branch', 'Mainspring', 'fork', -511, 320, '{b_remembrancer_fork}', 'mainspring', 20, null, 'remembrancer', '{"later:dmg":0.3}', null, null, null, null, 'mainspring_fork', null),
('mainspring_fork_b', 'mainspring', 1, 17, 'Pendulum', null, 'multi', 0, 1, 'branch', 'Mainspring', 'fork', -445, 320, '{b_remembrancer_fork}', 'mainspring', 20, null, 'remembrancer', '{"sand:held":0.02}', null, null, null, null, 'mainspring_fork', null),
('mainspring_n0', 'mainspring', 1, 18, 'Mainspring', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -814, 247, '{b_remembrancer_fork,mainspring_fork_a,mainspring_fork_b}', 'mainspring', 20, null, 'remembrancer', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('mainspring_k0', 'mainspring', 1, 19, 'Mainspring', null, 'multi', 0, 1, 'branch', 'Mainspring', 'notable', -1010, 110, '{mainspring_n0}', 'mainspring', 20, null, 'remembrancer', '{"crit_dmg":0.35}', null, 'mainspring_cap', null, null, null, null),
('mainspring_n1', 'mainspring', 1, 20, 'Mainspring', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -1116, 66, '{mainspring_k0}', 'mainspring', 22, null, 'remembrancer', '{"crit_dmg":0.088}', null, 'mainspring_cap', null, null, null, null),
('mainspring_m1', 'mainspring', 1, 21, 'Oil on the Cuffs', null, 'multi', 0, 1, 'branch', 'Mainspring', 'notable', -1160, -40, '{mainspring_n1}', 'mainspring', 20, null, 'remembrancer', '{"crit_dmg":0.125,"crit":0.01}', 'm_oil_on_the_cuffs', 'mainspring_cap', null, null, null, null),
('mainspring_x1', 'mainspring', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -1116, -146, '{mainspring_m1}', 'mainspring', 28, null, 'remembrancer', '{"crit_dmg":0.12}', null, 'mainspring_cap', null, null, null, null),
('mainspring_grow', 'mainspring', 1, 23, 'Clocks Repaired', 'Most of them. A few now run backwards, and their owners look younger.', 'multi', 0, 1, 'branch', 'Mainspring', 'grow', -1010, -190, '{mainspring_x1}', 'mainspring', 30, null, 'remembrancer', '{"crit_dmg":0.3}', null, 'mainspring_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('mainspring_x2', 'mainspring', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -904, -146, '{mainspring_grow}', 'mainspring', 32, null, 'remembrancer', '{"skill_pct":0.06}', null, 'mainspring_cap', null, null, null, null),
('mainspring_m2', 'mainspring', 1, 25, 'Counts Under the Breath', null, 'multi', 0, 1, 'branch', 'Mainspring', 'notable', -860, -40, '{mainspring_x2}', 'mainspring', 25, null, 'remembrancer', '{"skill_pct":0.05,"mana_pct":0.04}', 'm_counts_under_the_breath', 'mainspring_cap', null, null, null, null),
('mainspring_n2', 'mainspring', 1, 26, 'Mainspring', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -904, 66, '{mainspring_m2,mainspring_k0}', 'mainspring', 25, null, 'remembrancer', '{"skill_pct":0.05}', null, 'mainspring_cap', null, null, null, null),
('mainspring_cap', 'mainspring', 1, 27, 'It Runs by Itself', null, 'multi', 0, 1, 'branch', 'Mainspring', 'keystone', -1010, -40, '{mainspring_k0,mainspring_grow}', 'mainspring', 35, null, 'remembrancer', '{"skill_pct":0.2}', null, null, '{"later:dmg":0.2}', 8, null, null),
('mainspring_x3', 'mainspring', 1, 28, 'The First One You Broke', 'It was your grandfather''s. He pretended to be asleep.', 'multi', 0, 1, 'branch', 'Mainspring', 'notable', -1010, -308, '{mainspring_grow}', 'mainspring', 50, null, 'remembrancer', '{"crit_dmg":0.14,"skill_pct":0.08}', null, null, null, null, null, null),
('mainspring_x4', 'mainspring', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -1076, -392, '{mainspring_x3}', 'mainspring', 55, null, 'remembrancer', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('mainspring_x5', 'mainspring', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Mainspring', 'minor', -944, -392, '{mainspring_x3}', 'mainspring', 60, null, 'remembrancer', '{"skill_pct":0.06}', null, null, null, null, null, null),
('mainspring_x6', 'mainspring', 1, 31, 'Exactly Now', 'It happens when you said it would. Nobody is more surprised than you.', 'multi', 0, 1, 'branch', 'Mainspring', 'keystone', -1010, -482, '{mainspring_x4,mainspring_x5}', 'mainspring', 65, null, 'remembrancer', '{"skill_pct":0.15,"later:dmg":0.3,"sand:start":1}', null, null, null, null, null, null),
('archivist_fork_a', 'archivist', 1, 32, 'Carbon Copy', null, 'multi', 0, 1, 'branch', 'Archivist', 'fork', -314, 58, '{b_remembrancer_fork}', 'archivist', 20, null, 'remembrancer', '{"back:dmg":0.15}', null, null, null, null, 'archivist_fork', null),
('archivist_fork_b', 'archivist', 1, 33, 'Original', null, 'multi', 0, 1, 'branch', 'Archivist', 'fork', -248, 58, '{b_remembrancer_fork}', 'archivist', 20, null, 'remembrancer', '{"back:heal":0.06}', null, null, null, null, 'archivist_fork', null),
('archivist_n0', 'archivist', 1, 34, 'Archivist', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -476, -231, '{b_remembrancer_fork,archivist_fork_a,archivist_fork_b}', 'archivist', 20, null, 'remembrancer', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('archivist_k0', 'archivist', 1, 35, 'Archivist', null, 'multi', 0, 1, 'branch', 'Archivist', 'notable', -590, -490, '{archivist_n0}', 'archivist', 20, null, 'remembrancer', '{"skill_pct":0.15}', null, 'archivist_cap', null, null, null, null),
('archivist_n1', 'archivist', 1, 36, 'Archivist', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -696, -534, '{archivist_k0}', 'archivist', 22, null, 'remembrancer', '{"skill_pct":0.038}', null, 'archivist_cap', null, null, null, null),
('archivist_m1', 'archivist', 1, 37, 'Dust in the Lungs', null, 'multi', 0, 1, 'branch', 'Archivist', 'notable', -740, -640, '{archivist_n1}', 'archivist', 20, null, 'remembrancer', '{"skill_pct":0.06,"hp_pct":0.02}', 'm_dust_in_the_lungs', 'archivist_cap', null, null, null, null),
('archivist_x1', 'archivist', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -696, -746, '{archivist_m1}', 'archivist', 28, null, 'remembrancer', '{"skill_pct":0.06}', null, 'archivist_cap', null, null, null, null),
('archivist_grow', 'archivist', 1, 39, 'Shelves Filled', 'The last one is only for things that nobody believes.', 'multi', 0, 1, 'branch', 'Archivist', 'grow', -590, -790, '{archivist_x1}', 'archivist', 30, null, 'remembrancer', '{"skill_pct":0.09}', null, 'archivist_cap', null, null, null, '{"deed":"combos","goal":120,"steps":8}'),
('archivist_x2', 'archivist', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -484, -746, '{archivist_grow}', 'archivist', 32, null, 'remembrancer', '{"pen":0.035}', null, 'archivist_cap', null, null, null, null),
('archivist_m2', 'archivist', 1, 41, 'Knows the Shelf', null, 'multi', 0, 1, 'branch', 'Archivist', 'notable', -440, -640, '{archivist_x2}', 'archivist', 25, null, 'remembrancer', '{"pen":0.02,"mana_pct":0.06}', 'm_knows_the_shelf', 'archivist_cap', null, null, null, null),
('archivist_n2', 'archivist', 1, 42, 'Archivist', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -484, -534, '{archivist_m2,archivist_k0}', 'archivist', 25, null, 'remembrancer', '{"pen":0.025}', null, 'archivist_cap', null, null, null, null),
('archivist_cap', 'archivist', 1, 43, 'Nothing Is Lost', null, 'multi', 0, 1, 'branch', 'Archivist', 'keystone', -590, -640, '{archivist_k0,archivist_grow}', 'archivist', 35, null, 'remembrancer', '{"pen":0.1}', null, null, '{"back:dmg":0.1}', 8, null, null),
('archivist_x3', 'archivist', 1, 44, 'A Box with Your Name on It', 'It is taped shut. It is your tape.', 'multi', 0, 1, 'branch', 'Archivist', 'notable', -590, -908, '{archivist_grow}', 'archivist', 50, null, 'remembrancer', '{"skill_pct":0.08,"pen":0.06}', null, null, null, null, null, null),
('archivist_x4', 'archivist', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -656, -992, '{archivist_x3}', 'archivist', 55, null, 'remembrancer', '{"skill_pct":0.06}', null, null, null, null, null, null),
('archivist_x5', 'archivist', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Archivist', 'minor', -524, -992, '{archivist_x3}', 'archivist', 60, null, 'remembrancer', '{"pen":0.035}', null, null, null, null, null, null),
('archivist_x6', 'archivist', 1, 47, 'There Is Another Shelf', 'Behind the last one. It was full already, in your handwriting.', 'multi', 0, 1, 'branch', 'Archivist', 'keystone', -590, -1082, '{archivist_x4,archivist_x5}', 'archivist', 65, null, 'remembrancer', '{"pen":0.075,"back:dmg":0.15,"back:turns":1}', null, null, null, null, null, null),
('bellringer_fork_a', 'bellringer', 1, 48, 'Big Bell', null, 'multi', 0, 1, 'branch', 'Bellringer', 'fork', -33, -64, '{b_remembrancer_fork}', 'bellringer', 20, null, 'remembrancer', '{"stun:dmg":0.14}', null, null, null, null, 'bellringer_fork', null),
('bellringer_fork_b', 'bellringer', 1, 49, 'Small Bell', null, 'multi', 0, 1, 'branch', 'Bellringer', 'fork', 33, -64, '{b_remembrancer_fork}', 'bellringer', 20, null, 'remembrancer', '{"skill:again":0.06}', null, null, null, null, 'bellringer_fork', null),
('bellringer_n0', 'bellringer', 1, 50, 'Bellringer', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', 0, -420, '{b_remembrancer_fork,bellringer_fork_a,bellringer_fork_b}', 'bellringer', 20, null, 'remembrancer', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('bellringer_k0', 'bellringer', 1, 51, 'Bellringer', null, 'multi', 0, 1, 'branch', 'Bellringer', 'notable', 0, -700, '{bellringer_n0}', 'bellringer', 20, null, 'remembrancer', '{"atk_pct":0.1}', null, 'bellringer_cap', null, null, null, null),
('bellringer_n1', 'bellringer', 1, 52, 'Bellringer', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', -106, -744, '{bellringer_k0}', 'bellringer', 22, null, 'remembrancer', '{"atk_pct":0.025}', null, 'bellringer_cap', null, null, null, null),
('bellringer_m1', 'bellringer', 1, 53, 'Cotton in the Ears', null, 'multi', 0, 1, 'branch', 'Bellringer', 'notable', -150, -850, '{bellringer_n1}', 'bellringer', 20, null, 'remembrancer', '{"atk_pct":0.05,"res_all":0.02}', 'm_cotton_in_the_ears', 'bellringer_cap', null, null, null, null),
('bellringer_x1', 'bellringer', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', -106, -956, '{bellringer_m1}', 'bellringer', 28, null, 'remembrancer', '{"atk_pct":0.04}', null, 'bellringer_cap', null, null, null, null),
('bellringer_grow', 'bellringer', 1, 55, 'Hours Rung', 'You counted them once. It took an hour, and you had to ring that one too.', 'multi', 0, 1, 'branch', 'Bellringer', 'grow', 0, -1000, '{bellringer_x1}', 'bellringer', 30, null, 'remembrancer', '{"atk_pct":0.09}', null, 'bellringer_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('bellringer_x2', 'bellringer', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', 106, -956, '{bellringer_grow}', 'bellringer', 32, null, 'remembrancer', '{"double_strike":0.045}', null, 'bellringer_cap', null, null, null, null),
('bellringer_m2', 'bellringer', 1, 57, 'Arms Like Ropes', null, 'multi', 0, 1, 'branch', 'Bellringer', 'notable', 150, -850, '{bellringer_x2}', 'bellringer', 25, null, 'remembrancer', '{"double_strike":0.025,"atk_pct":0.025}', 'm_arms_like_ropes', 'bellringer_cap', null, null, null, null),
('bellringer_n2', 'bellringer', 1, 58, 'Bellringer', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', 106, -744, '{bellringer_m2,bellringer_k0}', 'bellringer', 25, null, 'remembrancer', '{"double_strike":0.038}', null, 'bellringer_cap', null, null, null, null),
('bellringer_cap', 'bellringer', 1, 59, 'The Whole Town Knows', null, 'multi', 0, 1, 'branch', 'Bellringer', 'keystone', 0, -850, '{bellringer_k0,bellringer_grow}', 'bellringer', 35, null, 'remembrancer', '{"double_strike":0.15}', null, null, '{"skill:again":0.04}', 8, null, null),
('bellringer_x3', 'bellringer', 1, 60, 'Crack in the Bell', 'It sounds worse now. It sounds like you.', 'multi', 0, 1, 'branch', 'Bellringer', 'notable', 0, -1118, '{bellringer_grow}', 'bellringer', 50, null, 'remembrancer', '{"atk_pct":0.06,"double_strike":0.08}', null, null, null, null, null, null),
('bellringer_x4', 'bellringer', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', -66, -1202, '{bellringer_x3}', 'bellringer', 55, null, 'remembrancer', '{"atk_pct":0.04}', null, null, null, null, null, null),
('bellringer_x5', 'bellringer', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Bellringer', 'minor', 66, -1202, '{bellringer_x3}', 'bellringer', 60, null, 'remembrancer', '{"double_strike":0.045}', null, null, null, null, null, null),
('bellringer_x6', 'bellringer', 1, 63, 'Thirteen', 'Nobody else heard it. You rang it.', 'multi', 0, 1, 'branch', 'Bellringer', 'keystone', 0, -1292, '{bellringer_x4,bellringer_x5}', 'bellringer', 65, null, 'remembrancer', '{"double_strike":0.112,"skill:again":0.08,"sand:gain":0.15}', null, null, null, null, null, null),
('nostalgist_fork_a', 'nostalgist', 1, 64, 'Fresh Bread', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'fork', 248, 58, '{b_remembrancer_fork}', 'nostalgist', 20, null, 'remembrancer', '{"back:heal":0.08}', null, null, null, null, 'nostalgist_fork', null),
('nostalgist_fork_b', 'nostalgist', 1, 65, 'Old Coat', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'fork', 314, 58, '{b_remembrancer_fork}', 'nostalgist', 20, null, 'remembrancer', '{"back:shield":0.05}', null, null, null, null, 'nostalgist_fork', null),
('nostalgist_n0', 'nostalgist', 1, 66, 'Nostalgist', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 476, -231, '{b_remembrancer_fork,nostalgist_fork_a,nostalgist_fork_b}', 'nostalgist', 20, null, 'remembrancer', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('nostalgist_k0', 'nostalgist', 1, 67, 'Nostalgist', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'notable', 590, -490, '{nostalgist_n0}', 'nostalgist', 20, null, 'remembrancer', '{"heal_power":0.2}', null, 'nostalgist_cap', null, null, null, null),
('nostalgist_n1', 'nostalgist', 1, 68, 'Nostalgist', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 484, -534, '{nostalgist_k0}', 'nostalgist', 22, null, 'remembrancer', '{"heal_power":0.05}', null, 'nostalgist_cap', null, null, null, null),
('nostalgist_m1', 'nostalgist', 1, 69, 'Keeps Every Letter', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'notable', 440, -640, '{nostalgist_n1}', 'nostalgist', 20, null, 'remembrancer', '{"heal_power":0.1,"hp_pct":0.03}', 'm_keeps_every_letter', 'nostalgist_cap', null, null, null, null),
('nostalgist_x1', 'nostalgist', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 484, -746, '{nostalgist_m1}', 'nostalgist', 28, null, 'remembrancer', '{"heal_power":0.08}', null, 'nostalgist_cap', null, null, null, null),
('nostalgist_grow', 'nostalgist', 1, 71, 'Summers You Remember', 'All of them were sunny. You have not checked.', 'multi', 0, 1, 'branch', 'Nostalgist', 'grow', 590, -790, '{nostalgist_x1}', 'nostalgist', 30, null, 'remembrancer', '{"hp_pct":0.1}', null, 'nostalgist_cap', null, null, null, '{"deed":"party","goal":60,"steps":6}'),
('nostalgist_x2', 'nostalgist', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 696, -746, '{nostalgist_grow}', 'nostalgist', 32, null, 'remembrancer', '{"hp_pct":0.06}', null, 'nostalgist_cap', null, null, null, null),
('nostalgist_m2', 'nostalgist', 1, 73, 'Portrait in the Hat', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'notable', 740, -640, '{nostalgist_x2}', 'nostalgist', 25, null, 'remembrancer', '{"hp_pct":0.06,"mana_pct":0.04}', 'm_portrait_in_the_hat', 'nostalgist_cap', null, null, null, null),
('nostalgist_n2', 'nostalgist', 1, 74, 'Nostalgist', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 696, -534, '{nostalgist_m2,nostalgist_k0}', 'nostalgist', 25, null, 'remembrancer', '{"hp_pct":0.05}', null, 'nostalgist_cap', null, null, null, null),
('nostalgist_cap', 'nostalgist', 1, 75, 'Once More from the Start', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'keystone', 590, -640, '{nostalgist_k0,nostalgist_grow}', 'nostalgist', 35, null, 'remembrancer', '{"hp_pct":0.2}', null, null, '{"back:party":0.03}', 8, null, null),
('nostalgist_x3', 'nostalgist', 1, 76, 'The House Is Still There', 'Somebody else lives in it. They have kept the apple tree.', 'multi', 0, 1, 'branch', 'Nostalgist', 'notable', 590, -908, '{nostalgist_grow}', 'nostalgist', 50, null, 'remembrancer', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('nostalgist_x4', 'nostalgist', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 524, -992, '{nostalgist_x3}', 'nostalgist', 55, null, 'remembrancer', '{"heal_power":0.08}', null, null, null, null, null, null),
('nostalgist_x5', 'nostalgist', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Nostalgist', 'minor', 656, -992, '{nostalgist_x3}', 'nostalgist', 60, null, 'remembrancer', '{"hp_pct":0.06}', null, null, null, null, null, null),
('nostalgist_x6', 'nostalgist', 1, 79, 'It Was Never Like That', 'You remember it anyway, and everybody feels better.', 'multi', 0, 1, 'branch', 'Nostalgist', 'keystone', 590, -1082, '{nostalgist_x4,nostalgist_x5}', 'nostalgist', 65, null, 'remembrancer', '{"hp_pct":0.15,"back:party":0.05,"back:shield":0.04}', null, null, null, null, null, null),
('sandman_fork_a', 'sandman', 1, 80, 'Soft Sand', null, 'multi', 0, 1, 'branch', 'Sandman', 'fork', 445, 320, '{b_remembrancer_fork}', 'sandman', 20, null, 'remembrancer', '{"sand:cap":2}', null, null, null, null, 'sandman_fork', null),
('sandman_fork_b', 'sandman', 1, 81, 'Coarse Sand', null, 'multi', 0, 1, 'branch', 'Sandman', 'fork', 511, 320, '{b_remembrancer_fork}', 'sandman', 20, null, 'remembrancer', '{"weak:dmg":0.12}', null, null, null, null, 'sandman_fork', null),
('sandman_n0', 'sandman', 1, 82, 'Sandman', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 814, 247, '{b_remembrancer_fork,sandman_fork_a,sandman_fork_b}', 'sandman', 20, null, 'remembrancer', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('sandman_k0', 'sandman', 1, 83, 'Sandman', null, 'multi', 0, 1, 'branch', 'Sandman', 'notable', 1010, 110, '{sandman_n0}', 'sandman', 20, null, 'remembrancer', '{"weaken":0.12}', null, 'sandman_cap', null, null, null, null),
('sandman_n1', 'sandman', 1, 84, 'Sandman', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 904, 66, '{sandman_k0}', 'sandman', 22, null, 'remembrancer', '{"weaken":0.03}', null, 'sandman_cap', null, null, null, null),
('sandman_m1', 'sandman', 1, 85, 'Slippers in the Fog', null, 'multi', 0, 1, 'branch', 'Sandman', 'notable', 860, -40, '{sandman_n1}', 'sandman', 20, null, 'remembrancer', '{"weaken":0.04,"dodge":0.01}', 'm_slippers_in_the_fog', 'sandman_cap', null, null, null, null),
('sandman_x1', 'sandman', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 904, -146, '{sandman_m1}', 'sandman', 28, null, 'remembrancer', '{"weaken":0.048}', null, 'sandman_cap', null, null, null, null),
('sandman_grow', 'sandman', 1, 87, 'Lullabies', 'You know eleven. All of them have worked on you.', 'multi', 0, 1, 'branch', 'Sandman', 'grow', 1010, -190, '{sandman_x1}', 'sandman', 30, null, 'remembrancer', '{"skill_pct":0.09}', null, 'sandman_cap', null, null, null, '{"deed":"night","goal":60,"steps":6}'),
('sandman_x2', 'sandman', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 1116, -146, '{sandman_grow}', 'sandman', 32, null, 'remembrancer', '{"skill_pct":0.06}', null, 'sandman_cap', null, null, null, null),
('sandman_m2', 'sandman', 1, 89, 'Has Not Slept Since', null, 'multi', 0, 1, 'branch', 'Sandman', 'notable', 1160, -40, '{sandman_x2}', 'sandman', 25, null, 'remembrancer', '{"skill_pct":0.05,"dmg_shadow":0.04}', 'm_has_not_slept_since', 'sandman_cap', null, null, null, null),
('sandman_n2', 'sandman', 1, 90, 'Sandman', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 1116, 66, '{sandman_m2,sandman_k0}', 'sandman', 25, null, 'remembrancer', '{"skill_pct":0.05}', null, 'sandman_cap', null, null, null, null),
('sandman_cap', 'sandman', 1, 91, 'Everybody Sleeps', null, 'multi', 0, 1, 'branch', 'Sandman', 'keystone', 1010, -40, '{sandman_k0,sandman_grow}', 'sandman', 35, null, 'remembrancer', '{"skill_pct":0.2}', null, null, '{"weak:taken":-0.04}', 8, null, null),
('sandman_x3', 'sandman', 1, 92, 'A Dream You Did Not Send', 'It was about you. You have not asked what happened in it.', 'multi', 0, 1, 'branch', 'Sandman', 'notable', 1010, -308, '{sandman_grow}', 'sandman', 50, null, 'remembrancer', '{"weaken":0.08,"skill_pct":0.08}', null, null, null, null, null, null),
('sandman_x4', 'sandman', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 944, -392, '{sandman_x3}', 'sandman', 55, null, 'remembrancer', '{"weaken":0.048}', null, null, null, null, null, null),
('sandman_x5', 'sandman', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Sandman', 'minor', 1076, -392, '{sandman_x3}', 'sandman', 60, null, 'remembrancer', '{"skill_pct":0.06}', null, null, null, null, null, null),
('sandman_x6', 'sandman', 1, 95, 'Good Night', 'You say it to everybody. It is not a threat. It is information.', 'multi', 0, 1, 'branch', 'Sandman', 'keystone', 1010, -482, '{sandman_x4,sandman_x5}', 'sandman', 65, null, 'remembrancer', '{"skill_pct":0.15,"sand:gain":0.15,"weak:taken":-0.08}', null, null, null, null, null, null),
('b_spendthrift_root', null, 1, 0, 'Spendthrift', 'There is plenty of time. You know, because you have been borrowing it.', 'multi', 0, 1, 'branch', 'Spendthrift', 'start', 0, 905, '{}', null, 10, null, 'spendthrift', '{}', null, null, null, null, null, null),
('b_spendthrift_t1', null, 1, 1, 'Spendthrift', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'minor', 0, 745, '{b_spendthrift_root}', null, 10, null, 'spendthrift', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_spendthrift_t2', null, 1, 2, 'Never Late', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'notable', 0, 625, '{b_spendthrift_t1}', null, 10, null, 'spendthrift', '{"skill_pct":0.06,"atk_pct":0.04}', 'm_never_late', null, null, null, null, null),
('b_spendthrift_fork_a', null, 1, 3, 'Good Credit', 'They have never met you, and they trust you.', 'multi', 0, 1, 'branch', 'Spendthrift', 'fork', -33, 475, '{b_spendthrift_t2}', null, 12, null, 'spendthrift', '{"debt:late":1}', null, null, null, null, 'b_spendthrift_fork', null),
('b_spendthrift_fork_b', null, 1, 4, 'Good Excuse', 'There was a goose. It is a long story.', 'multi', 0, 1, 'branch', 'Spendthrift', 'fork', 33, 475, '{b_spendthrift_t2}', null, 12, null, 'spendthrift', '{"debt:cheap":1}', null, null, null, null, 'b_spendthrift_fork', null),
('b_spendthrift_fork', null, 1, 5, 'Spendthrift', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'minor', 0, 335, '{b_spendthrift_t2,b_spendthrift_fork_a,b_spendthrift_fork_b}', null, 10, null, 'spendthrift', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_spendthrift_m_a_good_nights_sleep', null, 1, 6, 'A Good Night''s Sleep', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'notable', -350, 635, '{b_spendthrift_t1}', null, 10, null, 'spendthrift', '{"hp_pct":0.075,"res_all":0.02}', 'm_a_good_nights_sleep', null, null, null, null, null),
('b_spendthrift_m_always_in_a_hurry', null, 1, 7, 'Always in a Hurry', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'curse', 355, 530, '{b_spendthrift_t2}', null, 15, null, 'spendthrift', '{"atk_pct":0.075,"crit":0.015,"heal_power":-0.05}', 'm_always_in_a_hurry', null, null, null, null, null),
('b_spendthrift_m_paid_by_the_hour', null, 1, 8, 'Paid by the Hour', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'notable', -355, 390, '{b_spendthrift_t2}', null, 25, null, 'spendthrift', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_paid_by_the_hour', null, null, null, null, null),
('b_spendthrift_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Spendthrift', 'graft', 350, 370, '{b_spendthrift_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'spendthrift', '{}', null, null, null, null, null, null),
('b_spendthrift_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'minor', 0, 1090, '{b_spendthrift_root}', null, 40, null, 'spendthrift', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_spendthrift_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Spendthrift', 'notable', -270, 1190, '{b_spendthrift_d1}', null, 44, null, 'spendthrift', '{"skill_pct":0.048,"atk_pct":0.032}', null, null, null, null, null, null),
('b_spendthrift_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Spendthrift', 'minor', -450, 1262, '{b_spendthrift_d2}', null, 48, null, 'spendthrift', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_spendthrift_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Spendthrift', 'notable', -640, 1300, '{b_spendthrift_d3}', null, 55, null, 'spendthrift', '{"skill_pct":0.06,"atk_pct":0.04}', null, null, null, null, null, null),
('b_spendthrift_combo', null, 1, 14, 'Two Birds, One Morning', 'The birds have complained.', 'multi', 0, 1, 'branch', 'Spendthrift', 'combo', 270, 1190, '{b_spendthrift_d1}', null, 40, null, 'spendthrift', '{"combo:dmg":0.05,"debt:dmg":0.02}', null, null, null, null, null, null),
('b_spendthrift_curse', null, 1, 15, 'Up to the Ears', 'You can still hear. That is the worst part.', 'multi', 0, 1, 'branch', 'Spendthrift', 'curse', 620, 1290, '{b_spendthrift_combo}', null, 50, null, 'spendthrift', '{"debt:max":1,"debt:dmg":0.04,"def_pct":-0.12}', null, null, null, null, null, null),
('early_bird_fork_a', 'early_bird', 1, 16, 'Running Start', null, 'multi', 0, 1, 'branch', 'Early Bird', 'fork', -511, 320, '{b_spendthrift_fork}', 'early_bird', 20, null, 'spendthrift', '{"early:dmg":0.14}', null, null, null, null, 'early_bird_fork', null),
('early_bird_fork_b', 'early_bird', 1, 17, 'Fresh Air', null, 'multi', 0, 1, 'branch', 'Early Bird', 'fork', -445, 320, '{b_spendthrift_fork}', 'early_bird', 20, null, 'spendthrift', '{"full:dmg":0.12}', null, null, null, null, 'early_bird_fork', null),
('early_bird_n0', 'early_bird', 1, 18, 'Early Bird', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -814, 247, '{b_spendthrift_fork,early_bird_fork_a,early_bird_fork_b}', 'early_bird', 20, null, 'spendthrift', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('early_bird_k0', 'early_bird', 1, 19, 'Early Bird', null, 'multi', 0, 1, 'branch', 'Early Bird', 'notable', -1010, 110, '{early_bird_n0}', 'early_bird', 20, null, 'spendthrift', '{"atk_pct":0.1}', null, 'early_bird_cap', null, null, null, null),
('early_bird_n1', 'early_bird', 1, 20, 'Early Bird', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -1116, 66, '{early_bird_k0}', 'early_bird', 22, null, 'spendthrift', '{"atk_pct":0.025}', null, 'early_bird_cap', null, null, null, null),
('early_bird_m1', 'early_bird', 1, 21, 'Up at Four', null, 'multi', 0, 1, 'branch', 'Early Bird', 'notable', -1160, -40, '{early_bird_n1}', 'early_bird', 20, null, 'spendthrift', '{"atk_pct":0.05,"crit":0.015}', 'm_up_at_four', 'early_bird_cap', null, null, null, null),
('early_bird_x1', 'early_bird', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -1116, -146, '{early_bird_m1}', 'early_bird', 28, null, 'spendthrift', '{"atk_pct":0.04}', null, 'early_bird_cap', null, null, null, null),
('early_bird_grow', 'early_bird', 1, 23, 'Sunrises Seen', 'They are all the same. You would not miss one.', 'multi', 0, 1, 'branch', 'Early Bird', 'grow', -1010, -190, '{early_bird_x1}', 'early_bird', 30, null, 'spendthrift', '{"atk_pct":0.09}', null, 'early_bird_cap', null, null, null, '{"deed":"clean","goal":60,"steps":6}'),
('early_bird_x2', 'early_bird', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -904, -146, '{early_bird_grow}', 'early_bird', 32, null, 'spendthrift', '{"crit":0.024}', null, 'early_bird_cap', null, null, null, null),
('early_bird_m2', 'early_bird', 1, 25, 'Cold Porridge', null, 'multi', 0, 1, 'branch', 'Early Bird', 'notable', -860, -40, '{early_bird_x2}', 'early_bird', 25, null, 'spendthrift', '{"crit_dmg":0.1,"hp_pct":0.025}', 'm_cold_porridge', 'early_bird_cap', null, null, null, null),
('early_bird_n2', 'early_bird', 1, 26, 'Early Bird', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -904, 66, '{early_bird_m2,early_bird_k0}', 'early_bird', 25, null, 'spendthrift', '{"crit":0.02}', null, 'early_bird_cap', null, null, null, null),
('early_bird_cap', 'early_bird', 1, 27, 'Finished by Noon', null, 'multi', 0, 1, 'branch', 'Early Bird', 'keystone', -1010, -40, '{early_bird_k0,early_bird_grow}', 'early_bird', 35, null, 'spendthrift', '{"crit":0.08}', null, null, '{"early:dmg":0.06}', 8, null, null),
('early_bird_x3', 'early_bird', 1, 28, 'Nobody to Talk To', 'It is four in the morning. The bread is good, though.', 'multi', 0, 1, 'branch', 'Early Bird', 'notable', -1010, -308, '{early_bird_grow}', 'early_bird', 50, null, 'spendthrift', '{"atk_pct":0.06,"crit":0.04}', null, null, null, null, null, null),
('early_bird_x4', 'early_bird', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -1076, -392, '{early_bird_x3}', 'early_bird', 55, null, 'spendthrift', '{"atk_pct":0.04}', null, null, null, null, null, null),
('early_bird_x5', 'early_bird', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Early Bird', 'minor', -944, -392, '{early_bird_x3}', 'early_bird', 60, null, 'spendthrift', '{"crit":0.024}', null, null, null, null, null, null),
('early_bird_x6', 'early_bird', 1, 31, 'Yesterday Would Have Been Better', 'You were ready yesterday. Nobody asked.', 'multi', 0, 1, 'branch', 'Early Bird', 'keystone', -1010, -482, '{early_bird_x4,early_bird_x5}', 'early_bird', 65, null, 'spendthrift', '{"crit":0.06,"early:dmg":0.1,"debt:dmg":0.03}', null, null, null, null, null, null),
('procrastinator_fork_a', 'procrastinator', 1, 32, 'Tomorrow', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'fork', -314, 58, '{b_spendthrift_fork}', 'procrastinator', 20, null, 'spendthrift', '{"later:dmg":0.3}', null, null, null, null, 'procrastinator_fork', null),
('procrastinator_fork_b', 'procrastinator', 1, 33, 'Next Week', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'fork', -248, 58, '{b_spendthrift_fork}', 'procrastinator', 20, null, 'spendthrift', '{"debt:late":1}', null, null, null, null, 'procrastinator_fork', null),
('procrastinator_n0', 'procrastinator', 1, 34, 'Procrastinator', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -476, -231, '{b_spendthrift_fork,procrastinator_fork_a,procrastinator_fork_b}', 'procrastinator', 20, null, 'spendthrift', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('procrastinator_k0', 'procrastinator', 1, 35, 'Procrastinator', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'notable', -590, -490, '{procrastinator_n0}', 'procrastinator', 20, null, 'spendthrift', '{"crit_dmg":0.35}', null, 'procrastinator_cap', null, null, null, null),
('procrastinator_n1', 'procrastinator', 1, 36, 'Procrastinator', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -696, -534, '{procrastinator_k0}', 'procrastinator', 22, null, 'spendthrift', '{"crit_dmg":0.088}', null, 'procrastinator_cap', null, null, null, null),
('procrastinator_m1', 'procrastinator', 1, 37, 'A Good Chair', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'notable', -740, -640, '{procrastinator_n1}', 'procrastinator', 20, null, 'spendthrift', '{"hp_pct":0.06,"crit_dmg":0.05}', 'm_a_good_chair', 'procrastinator_cap', null, null, null, null),
('procrastinator_x1', 'procrastinator', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -696, -746, '{procrastinator_m1}', 'procrastinator', 28, null, 'spendthrift', '{"crit_dmg":0.12}', null, 'procrastinator_cap', null, null, null, null),
('procrastinator_grow', 'procrastinator', 1, 39, 'Lists Never Finished', 'Number one on all of them is "write a list".', 'multi', 0, 1, 'branch', 'Procrastinator', 'grow', -590, -790, '{procrastinator_x1}', 'procrastinator', 30, null, 'spendthrift', '{"crit_dmg":0.3}', null, 'procrastinator_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('procrastinator_x2', 'procrastinator', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -484, -746, '{procrastinator_grow}', 'procrastinator', 32, null, 'spendthrift', '{"hp_pct":0.06}', null, 'procrastinator_cap', null, null, null, null),
('procrastinator_m2', 'procrastinator', 1, 41, 'Works Best at Night', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'notable', -440, -640, '{procrastinator_x2}', 'procrastinator', 25, null, 'spendthrift', '{"crit_dmg":0.125,"skill_pct":0.02}', 'm_works_best_at_night', 'procrastinator_cap', null, null, null, null),
('procrastinator_n2', 'procrastinator', 1, 42, 'Procrastinator', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -484, -534, '{procrastinator_m2,procrastinator_k0}', 'procrastinator', 25, null, 'spendthrift', '{"hp_pct":0.05}', null, 'procrastinator_cap', null, null, null, null),
('procrastinator_cap', 'procrastinator', 1, 43, 'There Is Still Time', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'keystone', -590, -640, '{procrastinator_k0,procrastinator_grow}', 'procrastinator', 35, null, 'spendthrift', '{"hp_pct":0.2}', null, null, '{"later:dmg":0.2}', 8, null, null),
('procrastinator_x3', 'procrastinator', 1, 44, 'The Thing from March', 'You still have not done it. It has stopped asking.', 'multi', 0, 1, 'branch', 'Procrastinator', 'notable', -590, -908, '{procrastinator_grow}', 'procrastinator', 50, null, 'spendthrift', '{"crit_dmg":0.14,"hp_pct":0.08}', null, null, null, null, null, null),
('procrastinator_x4', 'procrastinator', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -656, -992, '{procrastinator_x3}', 'procrastinator', 55, null, 'spendthrift', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('procrastinator_x5', 'procrastinator', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Procrastinator', 'minor', -524, -992, '{procrastinator_x3}', 'procrastinator', 60, null, 'spendthrift', '{"hp_pct":0.06}', null, null, null, null, null, null),
('procrastinator_x6', 'procrastinator', 1, 47, 'Just in Time', 'It would have been a very good plan, if it had been a plan.', 'multi', 0, 1, 'branch', 'Procrastinator', 'keystone', -590, -1082, '{procrastinator_x4,procrastinator_x5}', 'procrastinator', 65, null, 'spendthrift', '{"hp_pct":0.15,"later:dmg":0.3,"hurt:dmg":0.1}', null, null, null, null, null, null),
('defaulter_fork_a', 'defaulter', 1, 48, 'Another Loan', null, 'multi', 0, 1, 'branch', 'Defaulter', 'fork', -33, -64, '{b_spendthrift_fork}', 'defaulter', 20, null, 'spendthrift', '{"debt:max":1}', null, null, null, null, 'defaulter_fork', null),
('defaulter_fork_b', 'defaulter', 1, 49, 'Low Interest', null, 'multi', 0, 1, 'branch', 'Defaulter', 'fork', 33, -64, '{b_spendthrift_fork}', 'defaulter', 20, null, 'spendthrift', '{"debt:dmg":0.03}', null, null, null, null, 'defaulter_fork', null),
('defaulter_n0', 'defaulter', 1, 50, 'Defaulter', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', 0, -420, '{b_spendthrift_fork,defaulter_fork_a,defaulter_fork_b}', 'defaulter', 20, null, 'spendthrift', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('defaulter_k0', 'defaulter', 1, 51, 'Defaulter', null, 'multi', 0, 1, 'branch', 'Defaulter', 'notable', 0, -700, '{defaulter_n0}', 'defaulter', 20, null, 'spendthrift', '{"atk_pct":0.1}', null, 'defaulter_cap', null, null, null, null),
('defaulter_n1', 'defaulter', 1, 52, 'Defaulter', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', -106, -744, '{defaulter_k0}', 'defaulter', 22, null, 'spendthrift', '{"atk_pct":0.025}', null, 'defaulter_cap', null, null, null, null),
('defaulter_m1', 'defaulter', 1, 53, 'Empty Pockets', null, 'multi', 0, 1, 'branch', 'Defaulter', 'notable', -150, -850, '{defaulter_n1}', 'defaulter', 20, null, 'spendthrift', '{"atk_pct":0.06,"lifesteal":0.01}', 'm_empty_pockets', 'defaulter_cap', null, null, null, null),
('defaulter_x1', 'defaulter', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', -106, -956, '{defaulter_m1}', 'defaulter', 28, null, 'spendthrift', '{"atk_pct":0.04}', null, 'defaulter_cap', null, null, null, null),
('defaulter_grow', 'defaulter', 1, 55, 'Letters Unopened', 'They make a good pillow. The red ones are softer.', 'multi', 0, 1, 'branch', 'Defaulter', 'grow', 0, -1000, '{defaulter_x1}', 'defaulter', 30, null, 'spendthrift', '{"atk_pct":0.09}', null, 'defaulter_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('defaulter_x2', 'defaulter', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', 106, -956, '{defaulter_grow}', 'defaulter', 32, null, 'spendthrift', '{"lifesteal":0.02}', null, 'defaulter_cap', null, null, null, null),
('defaulter_m2', 'defaulter', 1, 57, 'Leaves by the Window', null, 'multi', 0, 1, 'branch', 'Defaulter', 'notable', 150, -850, '{defaulter_x2}', 'defaulter', 25, null, 'spendthrift', '{"dodge":0.015,"lifesteal":0.015}', 'm_leaves_by_the_window', 'defaulter_cap', null, null, null, null),
('defaulter_n2', 'defaulter', 1, 58, 'Defaulter', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', 106, -744, '{defaulter_m2,defaulter_k0}', 'defaulter', 25, null, 'spendthrift', '{"lifesteal":0.023}', null, 'defaulter_cap', null, null, null, null),
('defaulter_cap', 'defaulter', 1, 59, 'Come Back Tomorrow', null, 'multi', 0, 1, 'branch', 'Defaulter', 'keystone', 0, -850, '{defaulter_k0,defaulter_grow}', 'defaulter', 35, null, 'spendthrift', '{"lifesteal":0.09}', null, null, '{"debt:dmg":0.02}', 8, null, null),
('defaulter_x3', 'defaulter', 1, 60, 'Behind the Curtain', 'They knock. You breathe very quietly.', 'multi', 0, 1, 'branch', 'Defaulter', 'notable', 0, -1118, '{defaulter_grow}', 'defaulter', 50, null, 'spendthrift', '{"atk_pct":0.06,"lifesteal":0.04}', null, null, null, null, null, null),
('defaulter_x4', 'defaulter', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', -66, -1202, '{defaulter_x3}', 'defaulter', 55, null, 'spendthrift', '{"atk_pct":0.04}', null, null, null, null, null, null),
('defaulter_x5', 'defaulter', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Defaulter', 'minor', 66, -1202, '{defaulter_x3}', 'defaulter', 60, null, 'spendthrift', '{"lifesteal":0.02}', null, null, null, null, null, null),
('defaulter_x6', 'defaulter', 1, 63, 'Nobody Can Find You', 'They found your hat. They took the hat.', 'multi', 0, 1, 'branch', 'Defaulter', 'keystone', 0, -1292, '{defaulter_x4,defaulter_x5}', 'defaulter', 65, null, 'spendthrift', '{"lifesteal":0.068,"debt:dmg":0.03,"debt:late":1}', null, null, null, null, null, null),
('time_thief_fork_a', 'time_thief', 1, 64, 'Pocket', null, 'multi', 0, 1, 'branch', 'Time Thief', 'fork', 248, 58, '{b_spendthrift_fork}', 'time_thief', 20, null, 'spendthrift', '{"sand:gain":0.2}', null, null, null, null, 'time_thief_fork', null),
('time_thief_fork_b', 'time_thief', 1, 65, 'Sleeve', null, 'multi', 0, 1, 'branch', 'Time Thief', 'fork', 314, 58, '{b_spendthrift_fork}', 'time_thief', 20, null, 'spendthrift', '{"stun:dmg":0.14}', null, null, null, null, 'time_thief_fork', null),
('time_thief_n0', 'time_thief', 1, 66, 'Time Thief', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 476, -231, '{b_spendthrift_fork,time_thief_fork_a,time_thief_fork_b}', 'time_thief', 20, null, 'spendthrift', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('time_thief_k0', 'time_thief', 1, 67, 'Time Thief', null, 'multi', 0, 1, 'branch', 'Time Thief', 'notable', 590, -490, '{time_thief_n0}', 'time_thief', 20, null, 'spendthrift', '{"crit":0.06}', null, 'time_thief_cap', null, null, null, null),
('time_thief_n1', 'time_thief', 1, 68, 'Time Thief', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 484, -534, '{time_thief_k0}', 'time_thief', 22, null, 'spendthrift', '{"crit":0.015}', null, 'time_thief_cap', null, null, null, null),
('time_thief_m1', 'time_thief', 1, 69, 'Quiet Shoes', null, 'multi', 0, 1, 'branch', 'Time Thief', 'notable', 440, -640, '{time_thief_n1}', 'time_thief', 20, null, 'spendthrift', '{"crit":0.02,"dodge":0.01}', 'm_quiet_shoes', 'time_thief_cap', null, null, null, null),
('time_thief_x1', 'time_thief', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 484, -746, '{time_thief_m1}', 'time_thief', 28, null, 'spendthrift', '{"crit":0.024}', null, 'time_thief_cap', null, null, null, null),
('time_thief_grow', 'time_thief', 1, 71, 'Minutes Taken', 'It comes to nine years. You do not know where to put them.', 'multi', 0, 1, 'branch', 'Time Thief', 'grow', 590, -790, '{time_thief_x1}', 'time_thief', 30, null, 'spendthrift', '{"crit":0.05}', null, 'time_thief_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('time_thief_x2', 'time_thief', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 696, -746, '{time_thief_grow}', 'time_thief', 32, null, 'spendthrift', '{"pen":0.035}', null, 'time_thief_cap', null, null, null, null),
('time_thief_m2', 'time_thief', 1, 73, 'Eleven Watches', null, 'multi', 0, 1, 'branch', 'Time Thief', 'notable', 740, -640, '{time_thief_x2}', 'time_thief', 25, null, 'spendthrift', '{"pen":0.025,"crit":0.01}', 'm_eleven_watches', 'time_thief_cap', null, null, null, null),
('time_thief_n2', 'time_thief', 1, 74, 'Time Thief', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 696, -534, '{time_thief_m2,time_thief_k0}', 'time_thief', 25, null, 'spendthrift', '{"pen":0.025}', null, 'time_thief_cap', null, null, null, null),
('time_thief_cap', 'time_thief', 1, 75, 'It Never Happened', null, 'multi', 0, 1, 'branch', 'Time Thief', 'keystone', 590, -640, '{time_thief_k0,time_thief_grow}', 'time_thief', 35, null, 'spendthrift', '{"pen":0.1}', null, null, '{"sand:held":0.01}', 8, null, null),
('time_thief_x3', 'time_thief', 1, 76, 'One Honest Hour', 'You bought it once, for money. You still do not dare to use it.', 'multi', 0, 1, 'branch', 'Time Thief', 'notable', 590, -908, '{time_thief_grow}', 'time_thief', 50, null, 'spendthrift', '{"crit":0.04,"pen":0.06}', null, null, null, null, null, null),
('time_thief_x4', 'time_thief', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 524, -992, '{time_thief_x3}', 'time_thief', 55, null, 'spendthrift', '{"crit":0.024}', null, null, null, null, null, null),
('time_thief_x5', 'time_thief', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Time Thief', 'minor', 656, -992, '{time_thief_x3}', 'time_thief', 60, null, 'spendthrift', '{"pen":0.035}', null, null, null, null, null, null),
('time_thief_x6', 'time_thief', 1, 79, 'Nothing Was Found', 'They searched you for an hour. You kept the hour.', 'multi', 0, 1, 'branch', 'Time Thief', 'keystone', 590, -1082, '{time_thief_x4,time_thief_x5}', 'time_thief', 65, null, 'spendthrift', '{"pen":0.075,"sand:held":0.015,"debt:cheap":1}', null, null, null, null, null, null),
('centenarian_fork_a', 'centenarian', 1, 80, 'Good Bones', null, 'multi', 0, 1, 'branch', 'Centenarian', 'fork', 445, 320, '{b_spendthrift_fork}', 'centenarian', 20, null, 'spendthrift', '{"debt:heal":0.04}', null, null, null, null, 'centenarian_fork', null),
('centenarian_fork_b', 'centenarian', 1, 81, 'Good Teeth', null, 'multi', 0, 1, 'branch', 'Centenarian', 'fork', 511, 320, '{b_spendthrift_fork}', 'centenarian', 20, null, 'spendthrift', '{"thorns":0.35}', null, null, null, null, 'centenarian_fork', null),
('centenarian_n0', 'centenarian', 1, 82, 'Centenarian', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 814, 247, '{b_spendthrift_fork,centenarian_fork_a,centenarian_fork_b}', 'centenarian', 20, null, 'spendthrift', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('centenarian_k0', 'centenarian', 1, 83, 'Centenarian', null, 'multi', 0, 1, 'branch', 'Centenarian', 'notable', 1010, 110, '{centenarian_n0}', 'centenarian', 20, null, 'spendthrift', '{"hp_pct":0.2}', null, 'centenarian_cap', null, null, null, null),
('centenarian_n1', 'centenarian', 1, 84, 'Centenarian', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 904, 66, '{centenarian_k0}', 'centenarian', 22, null, 'spendthrift', '{"hp_pct":0.05}', null, 'centenarian_cap', null, null, null, null),
('centenarian_m1', 'centenarian', 1, 85, 'A Spoon of Honey', null, 'multi', 0, 1, 'branch', 'Centenarian', 'notable', 860, -40, '{centenarian_n1}', 'centenarian', 20, null, 'spendthrift', '{"hp_pct":0.06,"heal_power":0.05}', 'm_a_spoon_of_honey', 'centenarian_cap', null, null, null, null),
('centenarian_x1', 'centenarian', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 904, -146, '{centenarian_m1}', 'centenarian', 28, null, 'spendthrift', '{"hp_pct":0.06}', null, 'centenarian_cap', null, null, null, null),
('centenarian_grow', 'centenarian', 1, 87, 'Birthdays', 'There is no more room on the cake.', 'multi', 0, 1, 'branch', 'Centenarian', 'grow', 1010, -190, '{centenarian_x1}', 'centenarian', 30, null, 'spendthrift', '{"hp_pct":0.1}', null, 'centenarian_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('centenarian_x2', 'centenarian', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 1116, -146, '{centenarian_grow}', 'centenarian', 32, null, 'spendthrift', '{"thorns":0.13}', null, 'centenarian_cap', null, null, null, null),
('centenarian_m2', 'centenarian', 1, 89, 'Skin Like Bark', null, 'multi', 0, 1, 'branch', 'Centenarian', 'notable', 1160, -40, '{centenarian_x2}', 'centenarian', 25, null, 'spendthrift', '{"def_pct":0.04,"thorns":0.06}', 'm_skin_like_bark', 'centenarian_cap', null, null, null, null),
('centenarian_n2', 'centenarian', 1, 90, 'Centenarian', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 1116, 66, '{centenarian_m2,centenarian_k0}', 'centenarian', 25, null, 'spendthrift', '{"thorns":0.125}', null, 'centenarian_cap', null, null, null, null),
('centenarian_cap', 'centenarian', 1, 91, 'Not Today Either', null, 'multi', 0, 1, 'branch', 'Centenarian', 'keystone', 1010, -40, '{centenarian_k0,centenarian_grow}', 'centenarian', 35, null, 'spendthrift', '{"thorns":0.5}', null, null, '{"debt:heal":0.02}', 8, null, null),
('centenarian_x3', 'centenarian', 1, 92, 'Your Old Age Is Visiting', 'It has brought soup, and it likes your chair.', 'multi', 0, 1, 'branch', 'Centenarian', 'notable', 1010, -308, '{centenarian_grow}', 'centenarian', 50, null, 'spendthrift', '{"hp_pct":0.08,"thorns":0.28}', null, null, null, null, null, null),
('centenarian_x4', 'centenarian', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 944, -392, '{centenarian_x3}', 'centenarian', 55, null, 'spendthrift', '{"hp_pct":0.06}', null, null, null, null, null, null),
('centenarian_x5', 'centenarian', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Centenarian', 'minor', 1076, -392, '{centenarian_x3}', 'centenarian', 60, null, 'spendthrift', '{"thorns":0.13}', null, null, null, null, null, null),
('centenarian_x6', 'centenarian', 1, 95, 'A Hundred and One', 'Death came last year. You were out.', 'multi', 0, 1, 'branch', 'Centenarian', 'keystone', 1010, -482, '{centenarian_x4,centenarian_x5}', 'centenarian', 65, null, 'spendthrift', '{"thorns":0.375,"debt:heal":0.04,"hurt:taken":-0.08}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('a_moment_ago', 'hourkeeper', 1, 'A Moment Ago', 'a blow wounds you', 'You recover 7% of your health and strike back for 50% of your attack.', 'It hurts. Then that was a moment ago, and it does not.', '{hit}', false, 12, 4, 'arcane', '{"hit":0.5,"heal":0.07}'),
('too_early', 'hourkeeper', 2, 'Too Early', 'an announced blow comes', 'The blow is halved, the foe is left Chilled and you recover 6% of your mana.', 'The blow lands where somebody is going to stand in a moment.', '{heavy}', false, 18, 6, 'frost', '{"brace":true,"mana":0.06,"opens":"chilled"}'),
('eleven_seconds_earlier', 'hourkeeper', 3, 'Eleven Seconds Earlier', 'a blow would kill you', 'Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'No. Once more, from there.', '{death}', false, 24, 999, 'arcane', '{"save":0.12,"shield":0.22}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'hourkeeper_'), 'hourkeeper', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('hourkeeper_role_remembrancer', 'hourkeeper', 'class', 'Keeping a Diary', 'Remembrancer only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'remembrancer', null, 19),
('hourkeeper_role_spendthrift', 'hourkeeper', 'class', 'Counting Other People''s Hours', 'Spendthrift only. More attack.', 'atk_pct', 0.02, 8, 450, 10, 4, 'spendthrift', null, 20),
('study_m_never_late', 'hourkeeper', 'class', 'Study: Never Late', 'The bonuses of the Never Late mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_never_late', 20),
('study_m_a_good_nights_sleep', 'hourkeeper', 'class', 'Study: A Good Night''s Sleep', 'The bonuses of the A Good Night''s Sleep mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_a_good_nights_sleep', 21),
('study_m_always_in_a_hurry', 'hourkeeper', 'class', 'Study: Always in a Hurry', 'The bonuses of the Always in a Hurry mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_always_in_a_hurry', 22),
('study_m_paid_by_the_hour', 'hourkeeper', 'class', 'Study: Paid by the Hour', 'The bonuses of the Paid by the Hour mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_paid_by_the_hour', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('hourkeeper', 'class', 'Remembrancer'),
('hourkeeper', 'class2', 'Spendthrift')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('hourkeeper_a', 5, 'mend', null, null, 0.1, null, 'Brings It Back'),
('hourkeeper_b', 5, 'blow', 2, 1, null, null, 'Was There Already')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_hourkeeper_a_0', 'class', 'hourkeeper', 0, 'Waits by the Door', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_hourkeeper_a_1', 'class', 'hourkeeper', 1, 'Knows When Dinner Is', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_hourkeeper_a_2', 'class', 'hourkeeper', 2, 'Wakes You at Six', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_hourkeeper_a_3', 'class', 'hourkeeper', 3, 'Sleeps on Your Feet', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_hourkeeper_a_4', 'class', 'hourkeeper', 4, 'Every Quarter of an Hour', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_hourkeeper_a_5', 'class', 'hourkeeper', 5, 'Brings It Back', 'Skill, every 5 turns: brings back what you have lost and heals you for 10%.', 1, 'skill', '{"sk_hourkeeper_a":1}'),
('cls_hourkeeper_a_6', 'class', 'hourkeeper', 6, 'Still Remembers the Puppy Days', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_hourkeeper_b_0', 'class2', 'hourkeeper', 0, 'Eats Tomorrow''s Dinner', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_hourkeeper_b_1', 'class2', 'hourkeeper', 1, 'Gone Before You Call', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_hourkeeper_b_2', 'class2', 'hourkeeper', 2, 'Two Breakfasts', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_hourkeeper_b_3', 'class2', 'hourkeeper', 3, 'Has Your Other Slipper', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_hourkeeper_b_4', 'class2', 'hourkeeper', 4, 'At the Last Moment', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_hourkeeper_b_5', 'class2', 'hourkeeper', 5, 'Was There Already', 'Skill, every 5 turns: gets there first and bites for 200% damage.', 1, 'skill', '{"sk_hourkeeper_b":1}'),
('cls_hourkeeper_b_6', 'class2', 'hourkeeper', 6, 'Old for Its Age', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('escaped_cuckoo', 'Escaped Cuckoo', '🐦', 'fighter', 'physical', 'calls the hour at', 0.45, 0.6, 0.4, 0, false, 13, 2900, 570, 'Left her clock eleven years ago and has not been on time since. She has never been happier.', 11, 'hourkeeper')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_hourkeeper'), s.city, 'Hourkeeper trainer', s.kind, 'hourkeeper', s.area, s.x + -9, s.y + 3, null, s.sort + 6, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'hourkeeper', 'Hourkeeper trainer', f.kind, 'hourkeeper', f.area, 38, 32, 'Forty clocks and one chair. The clocks disagree. The chair is hers.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 43, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_hourkeeper', 'hourkeeper', 'Something in the Works', 'You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.', 1, 'kill', 'moss_beetle', 4, 1, 15, 30, true, 1, 'hourkeeper')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('clockhand', 'Clock Hand', 'clockhand', 2, true, false, 0, 0.04, 0, 0, 0, 1, 2, 'Two-handed: the long hand of a tower clock, sharpened at the end where the minutes are. It hits with your Intellect and strikes twice in 4% of blows. Reach 2.', 24, 'int', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('clockhands', 'Clock hands', 'weapon', 'Clock hands, for the Hourkeeper.', 34)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_clockhand_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'clockhand', t.armor_type, 'clockhands', t.prof_level,
       0, 0, t.dex, 0, t.spirit, 0, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Village Clock Hand'), (2, 'Chapel Clock Hand'), (3, 'Station Clock Hand'), (4, 'Tower Clock Hand'), (5, 'Guild Clock Hand'), (6, 'Cathedral Clock Hand'), (7, 'Royal Clock Hand'), (8, 'Moonlit Clock Hand'), (9, 'Endless Clock Hand'), (10, 'Last Hour Clock Hand')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_nightcap_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'You were asleep a moment ago. You could be again.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, 0, t.dex, 0, t.spirit, 0, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Linen Nightcap'), (2, 'Flannel Nightcap'), (3, 'Woollen Nightcap'), (4, 'Knitted Nightcap'), (5, 'Quilted Nightcap'), (6, 'Velvet Nightcap'), (7, 'Silken Nightcap'), (8, 'Starry Nightcap'), (9, 'Dreamer''s Nightcap'), (10, 'Eternal Nightcap')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, intellect, value, flavor, wtype, prof) values
('kitchen_clock_hand', 'Hand of a Kitchen Clock', 'weapon', 'trash', 1, 4, 1, 2, 'In the kitchen it is always ten past four now.', 'clockhand', 'clockhands') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, intellect, vit, value, flavor, wtype, prof, prof_level, req_int) values
('ten_past_four', 'Ten Past Four', 'weapon', 'common', 6, 16, 3, 0, 39, 'It will not point at anything else.', 'clockhand', 'clockhands', 5, 3),
('the_millers_lunch', 'The Miller''s Lunch', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'It stops at noon and will not go on until somebody eats.', 'clockhand', 'clockhands', 10, 6),
('slow_by_a_week', 'Slow by a Week', 'weapon', 'common', 16, 40, 4, 1, 224, 'You always know what is going to happen. It already has.', 'clockhand', 'clockhands', 20, 9),
('somebody_elses_minute', 'Somebody Else''s Minute', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'It is warm, as if they had only just put it down.', 'clockhand', 'clockhands', 30, 12),
('rusted_at_noon', 'Rusted at Noon', 'weapon', 'common', 26, 64, 5, 1, 559, 'It was a sunny day. That is what everybody says about it.', 'clockhand', 'clockhands', 40, 14),
('the_hour_between', 'The Hour Between', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'It comes after twelve and before one, and it is longer than both.', 'clockhand', 'clockhands', 50, 17),
('the_night_watchmans_regret', 'The Night Watchman''s Regret', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'He looked away for a minute. This one.', 'clockhand', 'clockhands', 50, 20),
('struck_by_lightning_twice', 'Struck by Lightning Twice', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'The second time it was waiting.', 'clockhand', 'clockhands', 60, 23),
('three_summers_ago', 'Three Summers Ago', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'If you hold it up to the light, somebody is laughing.', 'clockhand', 'clockhands', 60, 26),
('deadline', 'Deadline', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It moves faster when you look at it.', 'clockhand', 'clockhands', 70, 30),
('what_time_forgot', 'What Time Forgot', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'It is not sorry.', 'clockhand', 'clockhands', 70, 33),
('the_last_minute', 'The Last Minute', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'Everything has always been done in it.', 'clockhand', 'clockhands', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, intellect = excluded.intellect, vit = excluded.vit, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_int = excluded.req_int;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_saltgrave', 'ten_past_four', 0.02),
('gull_isles_place', 'the_millers_lunch', 0.02),
('briar_downs_place', 'slow_by_a_week', 0.02),
('kp_stagheath', 'somebody_elses_minute', 0.02),
('kp_bracken_reedbeds', 'rusted_at_noon', 0.02),
('ghostfen_place', 'the_hour_between', 0.02),
('mirror_dunes_place', 'the_night_watchmans_regret', 0.02),
('cp_ghost_sinks', 'struck_by_lightning_twice', 0.02),
('cp_marrow_talons', 'three_summers_ago', 0.02),
('cp_saltsands', 'deadline', 0.02),
('cp_saltpit', 'what_time_forgot', 0.02),
('cp_spore_red_glass', 'the_last_minute', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_clockhand'), 'shop_featherhat', 'shop_nightcap'), s.price, s.sort + 6
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2), r.gold, r.tier, 500 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_clockhand') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 70, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_nightcap') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_clockhand'), 'shop_featherhat', 'shop_nightcap') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_clockhand'), 'shop_featherhat', 'shop_nightcap'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''marshal'' then array[7,2,3,6,3,6,3]', 'when ''marshal'' then array[7,2,3,6,3,6,3] when ''hourkeeper'' then array[3,3,7,7,3,4,3]');
select pg_temp.patch('public.class_name(text)', 'when ''marshal'' then ''Marshal''', 'when ''marshal'' then ''Marshal'' when ''hourkeeper'' then ''Hourkeeper''');
select pg_temp.patch('public.class_weapon(text)', 'when ''marshal'' then ''broom_with_a_flag''', 'when ''marshal'' then ''broom_with_a_flag'' when ''hourkeeper'' then ''kitchen_clock_hand''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''marshal'' then 13', 'when ''marshal'' then 13 when ''hourkeeper'' then 13');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''marshal'' then 13', 'when ''marshal'' then 13 when ''hourkeeper'' then 13');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''marshal'' then 14 + c.level * 4', 'when ''marshal'' then 14 + c.level * 4 when ''hourkeeper'' then 12 + c.level * 4');
insert into public.class_balance (class, dmg, hp) values ('hourkeeper', 1.7, 0.8) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('back_share', 0.6, 'how much of the health lost since then comes back when turns are taken back'),
  ('back_echo', 0.4, 'Remembrancer: how much of the damage of those turns lands again'),
  ('stop_cost', 4, 'Sand for Stop the Clock'),
  ('stop_ring', 0.4, 'how much softer the rival hits after it, in the ring'),
  ('debt_dmg', 0.08, 'damage that every owed turn adds'),
  ('debt_max', 2, 'how many turns can be owed'),
  ('debt_late', 4, 'after how many turns the foe takes one back'),
  ('debt_young', 2, 'after how many it may, once the hero is under half health'),
  ('debt_cost', 3, 'Sand that pays off an owed turn'),
  ('debt_ring', 3, 'after how many rounds an owed turn goes to the rival by itself, in the ring'),
  ('debt_wait', 0.12, 'damage that every round of waiting adds to the turn the rival takes back')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Sand, memory and debts: pure arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''linebreaker'' then ''banner''', 'when ''remembrancer'' then ''past'' when ''spendthrift'' then ''future''   /* v0355 */
    when ''linebreaker'' then ''banner''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''marshal'' then ''orders'' end', 'when cls = ''marshal'' then ''orders'' when cls = ''hourkeeper'' then ''hours'' end');
select pg_temp.patch('public.cm_new(text, text)', 'case when cls = ''marshal'' then 2 else 0 end /* v0354 */', 'case cls when ''marshal'' then 2 when ''hourkeeper'' then 1 else 0 end /* v0354, v0355 */');
select pg_temp.patch('public.cm_top(jsonb)', 'when ''riven'' then 6 /* v0353 */', 'when ''hours'' then 6 + public.cm_x(cm, ''sand:cap'')::int when ''past'' then 6 + public.cm_x(cm, ''sand:cap'')::int when ''future'' then 6 + public.cm_x(cm, ''sand:cap'')::int /* v0355 */ when ''riven'' then 6 /* v0353 */');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''orders'' then jsonb_build_object', '    when ''hours'' then jsonb_build_object(''name'', ''Sand'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''past'' then jsonb_build_object(''name'', ''Sand'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''future'' then jsonb_build_object(''name'', ''Sand'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''orders'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''plan'', ''crew'']', '''plan'', ''crew'', ''sand'', ''back'', ''debt'', ''later'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', 'e.key in (''banner:dmg'', ''crew:dmg'') /* v0354 */', 'e.key in (''banner:dmg'', ''crew:dmg'', ''back:dmg'', ''debt:dmg'', ''later:dmg'') /* v0354, v0355 */');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''', '  if cm ->> ''c'' = ''hourkeeper'' and x ? ''sand:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + (x ->> ''sand:start'')::int)); end if;   /* v0355 */
  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''');

/* More Sand. What is less than a grain waits for the next turn. */
create or replace function public.sand_add(cm jsonb, p_n numeric) returns jsonb language plpgsql immutable set search_path = public as $$
declare v numeric := least(public.cm_top(cm), public.cm_i(cm, 'n') + coalesce((cm ->> 'sg')::numeric, 0) + p_n);
begin
  return (cm - 'sg') || jsonb_build_object('n', floor(v)::int) || case when v > floor(v) then jsonb_build_object('sg', round(v - floor(v), 4)) else '{}'::jsonb end;
end $$;
create or replace function public.owed(cm jsonb) returns int language plpgsql immutable as $$
begin
  return case when jsonb_typeof(cm -> 'db') = 'array' then jsonb_array_length(cm -> 'db') else 0 end;
end $$;
create or replace function public.debt_top(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct('debt_max')::int + public.cm_x(cm, 'debt:max')::int;
end $$;
create or replace function public.debt_price(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return greatest(1, public.ct('debt_cost')::int - public.cm_x(cm, 'debt:cheap')::int);
end $$;
/* How many turns are remembered. */
create or replace function public.back_top(cm jsonb) returns int language plpgsql immutable set search_path = public as $$
begin
  return 3 + public.cm_x(cm, 'back:turns')::int;
end $$;
/* From which level one turn, two turns, three turns. */
create or replace function public.back_level(k int) returns int language plpgsql immutable as $$
begin
  return case when k <= 1 then 1 when k = 2 then 4 else 8 end;
end $$;
/* The turn that has just ended goes into the memory; the new one starts from what there is now. */
create or replace function public.hour_close(cm jsonb, p_turn int, hp numeric, foe numeric, dealt numeric) returns jsonb language plpgsql stable set search_path = public as $$
declare mem jsonb := coalesce(cm -> 'mem', '[]'::jsonb);
begin
  if cm ? 'mh' then
    mem := mem || jsonb_build_array(jsonb_build_object('t', p_turn - 1, 'h', cm -> 'mh', 's', cm -> 'ms', 'd', greatest(0, dealt - (cm ->> 'md')::numeric), 'm', coalesce(cm -> 'mm', '0'::jsonb)));
    while jsonb_array_length(mem) > public.back_top(cm) loop mem := mem - 0; end loop;
  end if;
  return (cm - 'sp' - 'du') || jsonb_build_object('mem', mem, 'mh', hp, 'ms', foe, 'md', dealt, 'mm', 0);
end $$;
/* What taking back k turns is worth: the health then, the damage dealt since then, the blows that missed, the shield the foe had. */
create or replace function public.hour_sum(cm jsonb, k int) returns jsonb language plpgsql immutable set search_path = public as $$
declare mem jsonb := coalesce(cm -> 'mem', '[]'::jsonb); z int := jsonb_array_length(mem); d numeric := 0; m numeric := 0;
begin
  k := least(k, z);
  if k < 1 then return jsonb_build_object('k', 0); end if;
  select coalesce(sum((e.x ->> 'd')::numeric), 0), coalesce(sum((e.x ->> 'm')::numeric), 0) into d, m from jsonb_array_elements(mem) with ordinality e(x, i) where e.i > z - k;
  return jsonb_build_object('k', k, 'h', mem -> (z - k) -> 'h', 's', mem -> (z - k) -> 's', 'd', d, 'm', m);
end $$;
/* The health that comes back. */
create or replace function public.hour_heal(cm jsonb, k int, hp numeric, hpmax numeric, p_share numeric, p_heal numeric) returns int language plpgsql immutable set search_path = public as $$
declare s jsonb := public.hour_sum(cm, k); lost numeric;
begin
  if (s ->> 'k')::int < 1 then return 0; end if;
  lost := greatest(0, least(hpmax, (s ->> 'h')::numeric) - hp);
  return least(lost, round(lost * (p_share + public.cm_x(cm, 'back:heal')) * (1 + p_heal)))::int;
end $$;
/* Things that take no turn and may be done at once. */
create or replace function public.act_free(act text) returns boolean language plpgsql immutable as $$
begin
  return act like 'order:%' or act like 'plan:%' or act like 'back:%' or act = 'call'
      or act in ('skill:plant_the_banner', 'skill:charge_with_it', 'skill:countermand', 'skill:stop_the_clock', 'skill:borrow_a_turn', 'skill:paid_in_sand');
end $$;

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ->> ''c'' = ''hourkeeper'' then   /* v0355 */
    m := m * (1 + public.cm_x(cm, ''sand:held'') * n) * (1 + coalesce((cm ->> ''sp'')::numeric, 0)) * (1 + (public.ct(''debt_dmg'') + public.cm_x(cm, ''debt:dmg'')) * public.owed(cm));
  end if;
  if cm ? ''oh'' then   /* v0353 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ->> ''c'' = ''marshal'' and dmg and sk.fx ? ''held''', '  if cm ->> ''c'' = ''hourkeeper'' and dmg then   /* v0355 */
    if sk.fx ? ''pour'' and n > 0 then
      m := m * (1 + (sk.fx ->> ''pour'')::numeric * n / (sk.mult * greatest(1, sk.hits)));
      lg := lg || to_jsonb(format(''All the Sand goes into the blow: %s.'', n));
      cm := cm || ''{"n": 0}''; n := 0;
    end if;
    if sk.fx ? ''owe'' then m := m * (1 + (sk.fx ->> ''owe'')::numeric * public.owed(cm) / (sk.mult * greatest(1, sk.hits))); end if;
  end if;
  if cm ->> ''c'' in (''marshal'', ''hourkeeper'') and dmg and sk.fx ? ''held''');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ->> ''c'' = ''hourkeeper'' and kind = ''skill'' then   /* v0355 */
    if sk.fx ? ''sand'' then cm := public.sand_add(cm, (sk.fx ->> ''sand'')::numeric); end if;
    if sk.fx ? ''later'' then
      cm := cm || jsonb_build_object(''lt'', coalesce(cm -> ''lt'', ''[]''::jsonb) || jsonb_build_array(jsonb_build_object(''t'', (sk.fx -> ''later'' ->> 1)::int + 1, ''m'', sk.fx -> ''later'' -> 0, ''dt'', sk.dmg_type)));
    end if;
    if sk.fx ? ''again'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''again'', ''x'', sk.fx -> ''again'')); end if;
    if sk.fx ? ''credit'' then rid := rid || ''[{"t": "credit"}]''::jsonb; end if;
    if sk.fx ? ''settle'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''settle'', ''n'', sk.fx -> ''settle'')); end if;
    if sk.fx ? ''recall'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''recall'', ''n'', sk.fx -> ''recall'')); end if;
    if sk.fx ? ''void'' then rid := rid || ''[{"t": "still"}]''::jsonb; end if;
  end if;
  if cm ? ''oh'' then   /* v0353 */');
-- Sand runs by itself, and what was left for later comes.
select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ->> ''c'' = ''hourkeeper'' then   /* v0355 */
    cm := public.sand_add(cm, 1 + public.cm_x(cm, ''sand:gain''));
    if cm ? ''lt'' then
      rid := rid || coalesce((select jsonb_agg(jsonb_build_object(''t'', ''later'', ''m'', round((e.x ->> ''m'')::numeric * (1 + public.cm_x(cm, ''later:dmg'')), 4), ''dt'', e.x -> ''dt'') order by e.i)
                                from jsonb_array_elements(cm -> ''lt'') with ordinality e(x, i) where (e.x ->> ''t'')::int <= 1), ''[]''::jsonb);
      cm := cm || jsonb_build_object(''lt'', (select jsonb_agg(e.x || jsonb_build_object(''t'', (e.x ->> ''t'')::int - 1) order by e.i) from jsonb_array_elements(cm -> ''lt'') with ordinality e(x, i) where (e.x ->> ''t'')::int > 1));
      if jsonb_typeof(cm -> ''lt'') <> ''array'' then cm := cm - ''lt''; end if;
    end if;
  end if;
  if cm ? ''oh'' then   /* v0353 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when sk.fx ? ''held'' and cm ->> ''c'' = ''marshal'' and', '    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''pour'' and public.cm_i(cm, ''n'') >= 5 then 64   /* v0355 */
    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''owe'' and public.owed(cm) > 0 then 62
    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''credit'' and public.owed(cm) < 2 then 58
    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''again'' and coalesce((cm -> ''mem'' -> -1 ->> ''d'')::numeric, 0) > 0 then 52
    when sk.fx ? ''held'' and cm ->> ''c'' in (''marshal'', ''hourkeeper'') and');
-- Somebody who has the time is quick: every point of Intellect makes an Hourkeeper a little faster, the way Agility does it for everybody.
select pg_temp.patch('public.char_stats_calc(uuid)', '* (1 + e_agi * 0.006 + g.speed', '* (1 + e_agi * 0.006 + case when c.class = ''hourkeeper'' then e_int * 0.003 else 0 end /* v0355 */ + g.speed');
-- The client shows a blow for later as strong as the tree makes it.
select pg_temp.patch('public.tune_map(uuid)', '''short:dmg'', ''oath:pow'']', '''short:dmg'', ''oath:pow'', ''later:dmg'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* Damage that has already been worked out once: nothing resists it, and it is not remembered a second time. */
create or replace function public.hour_dmg(b public.battles, d numeric, p_why text) returns public.battles language plpgsql security definer set search_path = public as $$
declare x int; cm jsonb;
begin
  if b.status <> 'active' or b.monster_hp <= 0 or d < 1 then return b; end if;
  x := least(b.monster_hp, greatest(1, round(least(1e9, d))))::int;
  if public.ms_has(b.m_state, 'unbreakable') then x := least(x, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
  b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + x)::int;
  b.monster_hp := b.monster_hp - x;
  cm := public.b_cm(b);
  if cm ? 'md' then b := public.b_cm_set(b, cm || jsonb_build_object('md', (cm ->> 'md')::numeric + x)); end if;
  if p_why = 'land' then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hour_land', jsonb_build_array(x), format('This time it does not miss: %s damage.', x));
  else b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hour_echo', jsonb_build_array(x), format('What happened then happens again: %s damage.', x)); end if;
  if b.monster_hp <= 0 then b := public.battle_m_down(b); end if;
  return b;
end $$;
/* An owed turn is gone, paid or taken: some heroes sleep better after that. */
create or replace function public.debt_relief(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare x numeric := public.cm_x(public.b_cm(b), 'debt:heal'); h int;
begin
  if x <= 0 or b.hero_hp <= 0 then return b; end if;
  h := greatest(0, least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * x * (1 + public.hn(b, 'heal_pow')))))::int;
  if h > 0 then
    b.hero_hp := b.hero_hp + h;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_debt_relief', jsonb_build_array(h), format('One less to think about (+%s HP).', h));
  end if;
  return b;
end $$;
/* Take back the last k turns. The Sand has been paid by whoever calls this. */
create or replace function public.hour_back(b public.battles, k int) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s jsonb := public.hour_sum(cm, k); h int; x numeric; a public.battles;
begin
  k := (s ->> 'k')::int;
  if b.status <> 'active' or k < 1 or b.hero_hp <= 0 then return b; end if;
  h := public.hour_heal(cm, k, b.hero_hp, b.hero_max_hp, public.ct('back_share'), public.hn(b, 'heal_pow'));
  b.hero_hp := b.hero_hp + h;
  b.h_state := coalesce(b.h_state, '{}'::jsonb) - 'bleed' - 'burn' - 'poison';
  b := public.b_cm_set(b, (cm - 'mem') || jsonb_build_object('mem', '[]'::jsonb, 'mh', b.hero_hp, 'ub', b.turn));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hour_back', jsonb_build_array(k, h), format('The hand goes back (turns: %s): +%s HP.', k, h));
  if coalesce((b.m_state ->> 'barrier')::numeric, 0) > coalesce((s ->> 's')::numeric, 0) and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    b.m_state := case when coalesce((s ->> 's')::numeric, 0) > 0 then b.m_state || jsonb_build_object('barrier', s -> 's') else b.m_state - 'barrier' end;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hour_shield', jsonb_build_array(public.mthe(b)), format('%s has not put that shield up yet.', public.mthe(b)));
  end if;
  b := public.b_cm_set(b, public.b_cm(b) || jsonb_build_object('ms', coalesce((b.m_state ->> 'barrier')::numeric, 0)));
  x := public.cm_x(cm, 'back:shield');
  if x > 0 then b := public.cm_apply(b, jsonb_build_array(jsonb_build_object('t', 'shield', 'p', x * k))); end if;
  x := public.cm_x(cm, 'back:party');
  if x > 0 and b.group_id is not null then
    update public.battles o set hero_hp = least(o.hero_max_hp, o.hero_hp + round(o.hero_max_hp * x * k))::int where o.group_id = b.group_id and o.status = 'active' and o.id <> b.id and o.hero_hp > 0;
  end if;
  if (s ->> 'm')::numeric > 0 then b := public.hour_dmg(b, public.hn(b, 'atk') * (s ->> 'm')::numeric, 'land'); end if;
  if b.status = 'active' and cm ->> 'k' = 'past' then b := public.hour_dmg(b, (s ->> 'd')::numeric * (public.ct('back_echo') + public.cm_x(cm, 'back:dmg')), 'echo'); end if;
  return b;
end $$;
/* The foe stands still until its next turn and forgets what it was about to do. */
create or replace function public.hour_still(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if b.status <> 'active' or coalesce((b.m_state ->> 'rising')::boolean, false) then return b; end if;
  b.m_state := (coalesce(b.m_state, '{}'::jsonb) - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', b.turn);
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hour_stop', jsonb_build_array(public.mthe(b)), format('Everything stops. %s forgets what it was about to do.', public.mthe(b)));
  return b;
end $$;
create or replace function public.debt_take(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.owed(cm) + 1;
begin
  if b.status <> 'active' or n > public.debt_top(cm) then return b; end if;
  b := public.b_cm_set(b, cm || jsonb_build_object('db', coalesce(cm -> 'db', '[]'::jsonb) || to_jsonb(b.turn)));
  b.swings_left := greatest(0, b.swings_left) + 1; b.swings_total := b.swings_total + 1;
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_debt_take', jsonb_build_array(n), format('A turn is borrowed from later. Turns owed: %s.', n));
  return b;
end $$;
create or replace function public.debt_drop(b public.battles, p_n int) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb;
begin
  for i in 1 .. p_n loop
    cm := public.b_cm(b);
    exit when public.owed(cm) = 0;
    b := public.b_cm_set(b, (cm - 'du') || jsonb_build_object('db', (cm -> 'db') - 0));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_debt_paid', jsonb_build_array(public.owed(cm) - 1), format('One turn is paid off. Turns owed: %s.', public.owed(cm) - 1));
    b := public.debt_relief(b);
  end loop;
  return b;
end $$;
/* Everything of an Hourkeeper that takes no turn: back:<turns> and the three skills they always carry. */
create or replace function public.hour_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); lvl int := coalesce((b.hero ->> 'level')::int, 1); k int; c int; s public.skills;
begin
  if b.hero ->> 'class' is distinct from 'hourkeeper' or cm is null or act !~ '^(back:[1-9]|skill:(stop_the_clock|borrow_a_turn|paid_in_sand))$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if b.status <> 'active' then return b; end if;
  if act like 'back:%' then
    k := substr(act, 6)::int; c := k + 1;
    if lvl < public.back_level(k) then raise exception 'You can go back that far from level %', public.back_level(k) using detail = public.err_ev('e_hour_level', jsonb_build_array(public.back_level(k))); end if;
    if k > jsonb_array_length(coalesce(cm -> 'mem', '[]'::jsonb)) then raise exception 'You do not remember that far back' using detail = public.err_ev('e_hour_memory', '[]'::jsonb); end if;
    if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
    b := public.b_cm_set(b, cm || jsonb_build_object('n', n - c));
    return public.hour_back(b, k);
  end if;
  select * into s from public.battle_skills(b) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  if s.fx ? 'stop' then
    c := public.ct('stop_cost')::int;
    if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
    b := public.b_cm_set(b, cm || jsonb_build_object('n', n - c, 'sp', (s.fx ->> 'stop')::numeric));
    b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
    return public.hour_still(b);
  elsif s.fx ? 'lend' then
    if public.cm_i(cm, 'bt') = b.turn then raise exception 'You have borrowed a turn already' using detail = public.err_ev('e_debt_once', '[]'::jsonb); end if;
    if public.owed(cm) >= public.debt_top(cm) then raise exception 'Nobody lends you any more: you owe % turns', public.owed(cm) using detail = public.err_ev('e_debt_full', jsonb_build_array(public.owed(cm))); end if;
    return public.debt_take(public.b_cm_set(b, cm || jsonb_build_object('bt', b.turn)));
  end if;
  c := public.debt_price(cm);
  if public.owed(cm) = 0 then raise exception 'You do not owe anybody a turn' using detail = public.err_ev('e_debt_none', '[]'::jsonb); end if;
  if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
  return public.debt_drop(public.b_cm_set(b, cm || jsonb_build_object('n', n - c)), 1);
end $$;
/* A turn begins: the last one goes into the memory, and somebody may come for what is owed. */
create or replace function public.hour_begin(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); age int;
begin
  cm := public.hour_close(cm, b.turn, b.hero_hp, coalesce((b.m_state ->> 'barrier')::numeric, 0), b.dmg_dealt);
  if public.owed(cm) > 0 then
    age := b.turn - (cm -> 'db' ->> 0)::int;
    if age >= public.ct('debt_late') + public.cm_x(cm, 'debt:late') or (age >= public.ct('debt_young') and b.hero_hp < b.hero_max_hp * 0.5) then
      cm := cm || '{"du": 1}';
      b.log := b.log || public.log_ev(b.turn, 'monster', 'l_debt_due', jsonb_build_array(public.mthe(b)), format('%s has come for an owed turn: it will act once more this turn.', public.mthe(b)));
    end if;
  end if;
  return public.b_cm_set(b, cm);
end $$;
/* The foe takes its turn back: one plain blow more (or one step, if it is too far away). */
create or replace function public.debt_strike(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); nx jsonb := b.m_state -> 'next'; ct0 jsonb := b.m_state -> 'counter'; hv int := b.monster_heavy; w0 int := b.m_weak_turns; nm text := b.monster_name; ph text := b.m_state ->> 'phase';
begin
  if b.status <> 'active' or not cm ? 'du' then return b; end if;
  b := public.b_cm_set(b, (cm - 'du') || jsonb_build_object('db', (cm -> 'db') - 0));
  if coalesce((b.m_state ->> 'rising')::boolean, false) then return b; end if;
  b.log := b.log || public.log_ev(b.turn, 'monster', 'l_debt_strike', jsonb_build_array(public.mthe(b)), format('%s takes its turn back.', public.mthe(b)));
  b.m_state := b.m_state - 'next' - 'counter'; b.monster_heavy := null;
  if b.group_id is null and b.distance > b.m_reach and not coalesce(b.m_state ? 'hold', false) then b := public.battle_monster_advance(b);
  else b := public.battle_monster_strike(b); end if;
  b.monster_heavy := hv;
  if b.status = 'active' and b.monster_name = nm and b.m_state ->> 'phase' is not distinct from ph and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    if nx is not null then b.m_state := b.m_state || jsonb_build_object('next', nx); end if;
    if ct0 is not null then b.m_state := b.m_state || jsonb_build_object('counter', ct0); end if;
    b.m_weak_turns := greatest(b.m_weak_turns, w0);
  end if;
  if b.status = 'active' then b := public.debt_relief(b); end if;
  return b;
end $$;
create or replace function public.battle_monster_turn(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  b := public.cm_turn_end(b);
  if b.status = 'active' and b.h_state -> 'cm' ? 'du' and b.group_id is null and not public.m_breath(b.m_state, b.turn) then b := public.debt_strike(b); end if;   /* v0355 */
  return public.battle_monster_turn_v0170(b);
end $$;
/* The same in a party fight: after the foe's own strikes. */
create or replace function public.party_debts(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path = public as $$
declare b public.battles; n0 int;
begin
  for b in select * from public.battles where group_id = g.id and status = 'active' and h_state -> 'cm' ? 'du' order by id for update loop
    b := public.party_pull(b, g);
    n0 := jsonb_array_length(b.log);
    b := public.debt_strike(b);
    g := public.party_copy_log(g, b, n0);
    g.monster_hp := b.monster_hp; g.monster_max_hp := b.monster_max_hp;
    g := public.party_push(g, b);
    g.m_state := coalesce(b.m_state, '{}'::jsonb);
    if b.status = 'won' then b.status := 'active'; perform public.battle_save(b); return public.party_finish(g, 'won'); end if;
    if b.status = 'lost' then perform public.battle_conclude(b); else perform public.battle_save(b); end if;
  end loop;
  return g;
end $$;
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '  for i in 0 .. case when public.m_breath(g.m_state, g.turn) then -1 else public.m_pack_left(g.m_state) - 1 end loop', '  g := public.party_debts(g);   /* v0355 */
  if g.status <> ''active'' then return g; end if;
  for i in 0 .. case when public.m_breath(g.m_state, g.turn) then -1 else public.m_pack_left(g.m_state) - 1 end loop');
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 and', '  if b.h_state -> ''cm'' ->> ''c'' = ''hourkeeper'' then b := public.hour_begin(b); end if;   /* v0355 */
  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 and');
-- A blow that misses is remembered too: it lands when the turn is taken back.
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', 'declare w jsonb := b.hero -> ''web''; c text[]; cr0 int := b.crits;', 'declare w jsonb := b.hero -> ''web''; c text[]; cr0 int := b.crits; h1 int := b.hits; hc jsonb;');
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', '  if w ? ''w'' and b.crits > cr0 and b.hero_hp > 0', '  if b.hits = h1 and b.status = ''active'' and b.hero ->> ''class'' = ''hourkeeper'' then   /* v0355 */
    hc := public.b_cm(b);
    if hc ? ''mm'' then b := public.b_cm_set(b, hc || jsonb_build_object(''mm'', round((hc ->> ''mm'')::numeric + mult, 4))); end if;
  end if;
  if w ? ''w'' and b.crits > cr0 and b.hero_hp > 0');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''crew'' then   /* v0354 */', '    elsif t = ''later'' then   /* v0355 */
      if b.status = ''active'' then b := public.battle_hit(b, (x ->> ''m'')::numeric * coalesce((b.hero ->> ''skill_power'')::numeric, 1), false, ''Now it lands, as promised, and hits'', x ->> ''dt''); end if;
    elsif t = ''again'' then b := public.hour_dmg(b, coalesce((public.b_cm(b) -> ''mem'' -> -1 ->> ''d'')::numeric, 0) * (x ->> ''x'')::numeric, ''echo'');
    elsif t = ''credit'' then b := public.debt_take(b);
    elsif t = ''settle'' then b := public.debt_drop(b, (x ->> ''n'')::int);
    elsif t = ''recall'' then b := public.hour_back(b, (x ->> ''n'')::int);
    elsif t = ''still'' then b := public.hour_still(b);
    elsif t = ''crew'' then   /* v0354 */');

/* Which of their skills an Hourkeeper on instinct may take now. */
create or replace function public.hour_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
declare cm jsonb; atk numeric; k int;
begin
  if b.hero ->> 'class' is distinct from 'hourkeeper' then return true; end if;
  if s.scope = 'kit' then return false; end if;   -- done for free (hour_instinct)
  cm := public.b_cm(b); atk := greatest(1, public.hn(b, 'atk'));
  if s.fx ? 'pour' then return public.cm_i(cm, 'n') >= 3 or b.monster_hp < atk * s.mult; end if;
  if s.fx ? 'later' then return s.mult > 0 and b.monster_hp > atk * 3; end if;
  if s.fx ? 'recall' then
    k := (s.fx ->> 'recall')::int;
    return public.hour_heal(cm, k, b.hero_hp, b.hero_max_hp, public.ct('back_share'), public.hn(b, 'heal_pow')) > b.hero_max_hp * 0.08;
  end if;
  if s.fx ? 'credit' then return s.mult > 0 or (public.owed(cm) < public.debt_top(cm) and b.hero_hp > b.hero_max_hp * 0.5 and b.monster_hp > atk * 2); end if;
  if s.fx ? 'void' then return s.mult > 0 or public.m_heavy_now(b); end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.order_wise(b, s)   /* v0354 */', '     and public.order_wise(b, s)   /* v0354 */
     and public.hour_wise(b, s)   /* v0355 */');
/* An Hourkeeper on instinct: what they do with their time before they act. */
create or replace function public.hour_instinct(inout b public.battles, inout act text) language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); lvl int := coalesce((b.hero ->> 'level')::int, 1); atk numeric := greatest(1, public.hn(b, 'atk')); ro text := b.hero ->> 'role'; sid text;
        heavy boolean := public.m_heavy_now(b) and not b.guarding; mx numeric := greatest(1, b.hero_max_hp); v numeric; best numeric := 0; k0 int := 0; h int; e numeric; keep int := 0; need numeric;
begin
  if act = 'defend' then act := 'guard'; end if;
  if ro = 'remembrancer' and lvl >= 10 and coalesce((b.skill_cds ->> 'stop_the_clock')::int, 0) = 0 then
    if heavy and n >= public.ct('stop_cost') and b.monster_hp > atk then
      b := public.hour_act(b, 'skill:stop_the_clock'); cm := public.b_cm(b); n := public.cm_i(cm, 'n');
      if act = 'guard' then sid := public.pick_skill(b); act := coalesce('skill:' || sid, 'attack'); end if;
    elsif b.monster_heavy is not null and (b.turn + 1) % b.monster_heavy = 0 and b.hero_hp > mx * 0.4 then keep := public.ct('stop_cost')::int - 1; end if;   -- it will be wanted next turn
  end if;
  -- An owed turn that is due and would hurt too much: pay, if there is Sand for it.
  if ro = 'spendthrift' and cm ? 'du' and n >= public.debt_price(cm) and (b.hero_hp < mx * 0.45 or heavy) then
    b := public.hour_act(b, 'skill:paid_in_sand'); cm := public.b_cm(b); n := public.cm_i(cm, 'n');
  end if;
  -- Turns to take back: the most health for the Sand, and for a Remembrancer the blows as well.
  need := case when b.hero_hp < mx * 0.35 or n + 1 >= public.cm_top(cm) then 0.012 else 0.03 end;   -- for every grain of Sand
  for k in 1 .. least(jsonb_array_length(coalesce(cm -> 'mem', '[]'::jsonb)), n - 1) loop
    exit when lvl < public.back_level(k);
    continue when n - k - 1 < keep and b.hero_hp > mx * 0.35;
    h := public.hour_heal(cm, k, b.hero_hp, mx, public.ct('back_share'), public.hn(b, 'heal_pow'));
    e := case when ro = 'remembrancer' then (public.hour_sum(cm, k) ->> 'd')::numeric * (public.ct('back_echo') + public.cm_x(cm, 'back:dmg')) else 0 end + (public.hour_sum(cm, k) ->> 'm')::numeric * atk;
    v := h / mx + case when e >= b.monster_hp then 9 else e / atk * 0.12 end;
    if v >= need * (k + 1) and v / (k + 1) > best then best := v / (k + 1); k0 := k; end if;
  end loop;
  if k0 > 0 then
    b := public.hour_act(b, 'back:' || k0); if b.status <> 'active' then return; end if;
    cm := public.b_cm(b); n := public.cm_i(cm, 'n');
  end if;
  -- Borrow while it is safe, and while there is still something to hit.
  if ro = 'spendthrift' and lvl >= 10 and not cm ? 'du' and public.cm_i(cm, 'bt') <> b.turn and public.owed(cm) < public.debt_top(cm) and act <> 'guard' and act not in ('bandage', 'potion')
     and b.hero_hp > mx * 0.55 and b.monster_hp > atk * 1.2 and (b.group_id is not null or b.distance <= public.hero_reach(b)) then
    b := public.hour_act(b, 'skill:borrow_a_turn');
  end if;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0354(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0354; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if act like 'back:%' or act = 'call' or act in ('skill:stop_the_clock', 'skill:borrow_a_turn', 'skill:paid_in_sand') then return public.hour_act(b, act); end if;
  if b.hero ->> 'class' = 'hourkeeper' and b.status = 'active' and b.mode = 'auto' and act not like '%@%' and act not like 'target:%' and act <> 'flee' and public.b_cm(b) is not null then
    if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
    select * into r from public.hour_instinct(b, act); b := r.b; act := r.act;
    if b.status <> 'active' then return b; end if;
  end if;
  return public.battle_act_v0354(b, act);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''linebreaker'' then 1.5', 'when ''remembrancer'' then 2.45 when ''spendthrift'' then 1.65 /* v0355 */ when ''linebreaker'' then 1.5');
create or replace function public.hour_dmg_p(p public.pvp_fights, i int, ti int, d numeric, p_why text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> i; t jsonb := case when ti is not null then p.state -> 'f' -> ti end; x int; soak int := 0; cm jsonb := a -> 'cm';
begin
  if p.status <> 'active' or t is null or t ->> 'out' is not null or d < 1 then return p; end if;
  x := least(1000000000, round(d))::int;
  if public.pvp_fn(t, 'shield') > 0 then soak := least(public.pvp_fn(t, 'shield'), x)::int; x := x - soak; end if;
  x := least(x, public.pvp_fn(t, 'hp')::int);
  p := public.pvp_put(p, ti, jsonb_build_object('hp', public.pvp_fn(t, 'hp') - x, 'shield', public.pvp_fn(t, 'shield') - soak, 'taken', public.pvp_fn(t, 'taken') + x));
  p := public.pvp_put(p, i, jsonb_build_object('dealt', public.pvp_fn(a, 'dealt') + x) || case when cm ? 'md' then jsonb_build_object('cm', cm || jsonb_build_object('md', (cm ->> 'md')::numeric + x)) else '{}'::jsonb end);
  if p_why = 'land' then p := public.pvp_say(p, a ->> 'side', format('%s: this time it does not miss, and %s takes %s.', a ->> 'name', t ->> 'name', x + soak));
  else p := public.pvp_say(p, a ->> 'side', format('%s: it all happens again, and %s takes %s.', a ->> 'name', t ->> 'name', x + soak)); end if;
  if public.pvp_fn(p.state -> 'f' -> ti, 'hp') <= 0 then p := public.soul_fall_p(p, ti); end if;
  if public.pvp_fn(p.state -> 'f' -> ti, 'hp') <= 0 then
    p := public.pvp_put(p, ti, jsonb_build_object('out', 'ko', 'hp', 0));
    p := public.pvp_say(p, 'info', format('%s falls.', t ->> 'name'));
    p := public.pvp_check_end(p);
  end if;
  return p;
end $$;
create or replace function public.debt_relief_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare x numeric := public.cm_x(p.state -> 'f' -> i -> 'cm', 'debt:heal');
begin
  if x <= 0 or p.state -> 'f' -> i ->> 'out' is not null then return p; end if;
  return public.pvp_heal(p, i, x * (1 + public.pvp_fn(p.state -> 'f' -> i, 'healpow')));
end $$;
create or replace function public.hour_back_p(p public.pvp_fights, i int, ti int, k int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; s jsonb := public.hour_sum(cm, k); h int; x numeric; t jsonb; j int;
begin
  k := (s ->> 'k')::int;
  if p.status <> 'active' or k < 1 or f ->> 'out' is not null then return p; end if;
  h := public.hour_heal(cm, k, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max'), public.ct('back_share'), public.pvp_fn(f, 'healpow'));
  p := public.pvp_put(p, i, jsonb_build_object('hp', public.pvp_fn(f, 'hp') + h, 'dots', '[]'::jsonb, 'cm', cm || jsonb_build_object('mem', '[]'::jsonb, 'mh', public.pvp_fn(f, 'hp') + h, 'ub', (p.state ->> 'round')::int)));
  p := public.pvp_say(p, f ->> 'side', format('%s turns the hand back (turns: %s): +%s HP.', f ->> 'name', k, h));
  if ti is not null and public.pvp_is_duel(p) then
    t := p.state -> 'f' -> ti;
    if public.pvp_fn(t, 'shield') > coalesce((s ->> 's')::numeric, 0) then
      p := public.pvp_put(p, ti, jsonb_build_object('shield', coalesce((s ->> 's')::numeric, 0)));
      p := public.pvp_say(p, f ->> 'side', format('%s has not put that shield up yet.', t ->> 'name'));
    end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', (p.state -> 'f' -> i -> 'cm') || jsonb_build_object('ms', public.pvp_fn(p.state -> 'f' -> ti, 'shield'))));
  end if;
  x := public.cm_x(cm, 'back:shield');
  if x > 0 then p := public.cm_apply_p(p, i, ti, jsonb_build_array(jsonb_build_object('t', 'shield', 'p', x * k))); end if;
  x := public.cm_x(cm, 'back:party');
  if x > 0 and not public.pvp_is_duel(p) then
    for j in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop
      t := p.state -> 'f' -> j;
      continue when j = i or t ->> 'side' is distinct from f ->> 'side' or t ->> 'out' is not null or (t ->> 'company') is not null;
      p := public.pvp_heal(p, j, x * k);
    end loop;
  end if;
  if (s ->> 'm')::numeric > 0 then p := public.hour_dmg_p(p, i, ti, public.pvp_fn(f, 'atk') * (s ->> 'm')::numeric * public.pvp_dmg_scale(public.pvp_fn(f, 'level')), 'land'); end if;
  if cm ->> 'k' = 'past' then p := public.hour_dmg_p(p, i, ti, (s ->> 'd')::numeric * (public.ct('back_echo') + public.cm_x(cm, 'back:dmg')), 'echo'); end if;
  return p;
end $$;
create or replace function public.hour_still_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare t jsonb := case when ti is not null then p.state -> 'f' -> ti end; w numeric := public.ct('stop_ring');
begin
  if t is null or p.status <> 'active' or t ->> 'out' is not null then return p; end if;
  if coalesce((case when jsonb_typeof(t -> 'weak') = 'object' then t -> 'weak' ->> 'p' end)::numeric, 0) <= w then p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', w, 't', 1))); end if;
  return public.pvp_say(p, p.state -> 'f' -> i ->> 'side', format('%s stops the clock. %s has lost the thread.', p.state -> 'f' -> i ->> 'name', t ->> 'name'));
end $$;
create or replace function public.debt_take_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.owed(cm) + 1;
begin
  if p.status <> 'active' or n > public.debt_top(cm) then return p; end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('db', coalesce(cm -> 'db', '[]'::jsonb) || (p.state -> 'round')),
         'swings', greatest(0, public.pvp_fn(f, 'swings')) + 1, 'swings_total', public.pvp_fn(f, 'swings_total') + 1));
  p.state := p.state || '{"dbt": true}';
  return public.pvp_say(p, f ->> 'side', format('%s borrows a turn from later. Turns owed: %s.', f ->> 'name', n));
end $$;
create or replace function public.debt_drop_p(p public.pvp_fights, i int, p_n int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb; cm jsonb;
begin
  for q in 1 .. p_n loop
    f := p.state -> 'f' -> i; cm := f -> 'cm';
    exit when public.owed(cm) = 0;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('db', (cm -> 'db') - 0)));
    p := public.pvp_say(p, f ->> 'side', format('%s pays off a turn. Turns owed: %s.', f ->> 'name', public.owed(cm) - 1));
    p := public.debt_relief_p(p, i);
  end loop;
  return p;
end $$;
/* The one who owes this fighter a turn: the one they look at first, then whoever has owed the longest. null: nobody. */
create or replace function public.debtor_of(p public.pvp_fights, i int, p_want int, p_age int) returns int language plpgsql stable set search_path = public as $$
declare rd int := (p.state ->> 'round')::int;
begin
  if not coalesce(p.state ? 'dbt', false) then return null; end if;
  return (select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
           where e.f ->> 'side' <> p.state -> 'f' -> i ->> 'side' and e.f ->> 'out' is null and public.owed(e.f -> 'cm') > 0
             and rd - (e.f -> 'cm' -> 'db' ->> 0)::int >= p_age + case when p_age > 0 then public.cm_x(e.f -> 'cm', 'debt:late')::int else 0 end
           order by (e.ord - 1 = p_want) desc, (e.f -> 'cm' -> 'db' ->> 0)::int, e.ord limit 1);
end $$;
/* A rival takes a turn back: one action more, now, and the stronger the longer they waited. */
create or replace function public.debt_call_p(p public.pvp_fights, i int, j int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; o jsonb := p.state -> 'f' -> j; cm jsonb := o -> 'cm'; age int := greatest(0, (p.state ->> 'round')::int - (cm -> 'db' ->> 0)::int);
begin
  p := public.pvp_put(p, j, jsonb_build_object('cm', cm || jsonb_build_object('db', (cm -> 'db') - 0)));
  p := public.debt_relief_p(p, j);
  p := public.pvp_put(p, i, jsonb_build_object('swings', greatest(0, public.pvp_fn(f, 'swings')) + 1, 'swings_total', public.pvp_fn(f, 'swings_total') + 1)
         || case when age > 0 and jsonb_typeof(f -> 'cm') = 'object' then jsonb_build_object('cm', (f -> 'cm') || jsonb_build_object('sx', greatest(coalesce((f -> 'cm' ->> 'sx')::numeric, 0), round(public.ct('debt_wait') * age, 4)))) else '{}'::jsonb end);
  return public.pvp_say(p, f ->> 'side', format('%s takes back the turn that %s owes.', f ->> 'name', o ->> 'name'));
end $$;
create or replace function public.hour_act_p(p public.pvp_fights, i int, ti int, act text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(cm, 'n'); rd int := (p.state ->> 'round')::int; lvl int := public.pvp_fn(f, 'level')::int; k int; c int; s public.skills;
begin
  if p.status <> 'active' then return p; end if;
  if act = 'call' then
    k := public.debtor_of(p, i, coalesce(ti, -1), 0);
    if k is null then raise exception 'Nobody here owes you a turn' using detail = public.err_ev('e_debt_nobody', '[]'::jsonb); end if;
    return public.debt_call_p(p, i, k);
  end if;
  if f ->> 'class' is distinct from 'hourkeeper' or cm is null or act !~ '^(back:[1-9]|skill:(stop_the_clock|borrow_a_turn|paid_in_sand))$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if act like 'back:%' then
    k := substr(act, 6)::int; c := k + 1;
    if lvl < public.back_level(k) then raise exception 'You can go back that far from level %', public.back_level(k) using detail = public.err_ev('e_hour_level', jsonb_build_array(public.back_level(k))); end if;
    if k > jsonb_array_length(coalesce(cm -> 'mem', '[]'::jsonb)) then raise exception 'You do not remember that far back' using detail = public.err_ev('e_hour_memory', '[]'::jsonb); end if;
    if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - c)));
    return public.hour_back_p(p, i, ti, k);
  end if;
  select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  if s.fx ? 'stop' then
    c := public.ct('stop_cost')::int;
    if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - c, 'sp', (s.fx ->> 'stop')::numeric), 'cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
    return public.hour_still_p(p, i, ti);
  elsif s.fx ? 'lend' then
    if public.cm_i(cm, 'bt') = rd then raise exception 'You have borrowed a turn already' using detail = public.err_ev('e_debt_once', '[]'::jsonb); end if;
    if public.owed(cm) >= public.debt_top(cm) then raise exception 'Nobody lends you any more: you owe % turns', public.owed(cm) using detail = public.err_ev('e_debt_full', jsonb_build_array(public.owed(cm))); end if;
    return public.debt_take_p(public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('bt', rd))), i);
  end if;
  c := public.debt_price(cm);
  if public.owed(cm) = 0 then raise exception 'You do not owe anybody a turn' using detail = public.err_ev('e_debt_none', '[]'::jsonb); end if;
  if n < c then raise exception 'That needs % Sand', c using detail = public.err_ev('e_hour_sand', jsonb_build_array(c)); end if;
  return public.debt_drop_p(public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - c))), i, 1);
end $$;
create or replace function public.hour_begin_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; ti int := case when public.pvp_is_duel(p) then public.pvp_target(p, i, -1) end;
begin
  return public.pvp_put(p, i, jsonb_build_object('cm', public.hour_close(f -> 'cm', (p.state ->> 'round')::int, public.pvp_fn(f, 'hp'), case when ti is not null then public.pvp_fn(p.state -> 'f' -> ti, 'shield') else 1000000000 end, public.pvp_fn(f, 'dealt'))));
end $$;
/* An Hourkeeper on instinct in the battle for a land. */
create or replace function public.hour_instinct_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(cm, 'n'); lvl int := public.pvp_fn(f, 'level')::int; ro text := f ->> 'role'; hp numeric := public.pvp_fn(f, 'hp'); mx numeric := greatest(1, public.pvp_fn(f, 'max')); v numeric; best numeric := 0; k0 int := 0;
begin
  if ti is null then return p; end if;
  if ro = 'remembrancer' and lvl >= 10 and n >= 6 and coalesce((f -> 'cds' ->> 'stop_the_clock')::int, 0) = 0 then p := public.hour_act_p(p, i, ti, 'skill:stop_the_clock'); cm := p.state -> 'f' -> i -> 'cm'; n := public.cm_i(cm, 'n'); end if;
  for k in 1 .. least(jsonb_array_length(coalesce(cm -> 'mem', '[]'::jsonb)), n - 1) loop
    exit when lvl < public.back_level(k);
    v := public.hour_heal(cm, k, hp, mx, public.ct('back_share'), public.pvp_fn(f, 'healpow')) / mx
       + case when ro = 'remembrancer' then (public.hour_sum(cm, k) ->> 'd')::numeric * public.ct('back_echo') / greatest(1, public.pvp_fn(p.state -> 'f' -> ti, 'max')) else 0 end;
    if v >= 0.05 * (k + 1) and v / (k + 1) > best then best := v / (k + 1); k0 := k; end if;
  end loop;
  if k0 > 0 then p := public.hour_act_p(p, i, ti, 'back:' || k0); if p.status <> 'active' then return p; end if; cm := p.state -> 'f' -> i -> 'cm'; end if;
  if ro = 'spendthrift' and lvl >= 10 and public.owed(cm) < public.debt_top(cm) and public.cm_i(cm, 'bt') <> (p.state ->> 'round')::int and hp > mx * 0.4 then p := public.hour_act_p(p, i, ti, 'skill:borrow_a_turn'); end if;
  return p;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0354(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0354; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; ti int := public.pvp_target(p, ai, coalesce(p_target, -1)); j int;
begin
  if act like 'back:%' or act = 'call' or act in ('skill:stop_the_clock', 'skill:borrow_a_turn', 'skill:paid_in_sand') then return public.hour_act_p(p, ai, ti, act); end if;
  if p.status = 'active' and act <> 'yield' and coalesce((f ->> 'ai')::boolean, false) and (f ->> 'company') is null then
    if p.state ? 'dbt' then j := public.debtor_of(p, ai, coalesce(ti, -1), 0); if j is not null then p := public.debt_call_p(p, ai, j); end if; end if;
    if f ->> 'class' = 'hourkeeper' and f -> 'cm' is not null then p := public.hour_instinct_p(p, ai, ti); if p.status <> 'active' then return p; end if; end if;
  end if;
  return public.pvp_do_v0354(p, ai, act, p_target);
end $$;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''crew'' then   /* v0354 */', '    elsif tx = ''later'' then   /* v0355 */
      if t is not null and t ->> ''out'' is null then p := public.pvp_check_end(public.pvp_hit(p, ai, ti, (x ->> ''m'')::numeric, false, format(''A blow that %s left for later hits'', nm), x ->> ''dt'')); end if;
    elsif tx = ''again'' then p := public.hour_dmg_p(p, ai, ti, coalesce((a -> ''cm'' -> ''mem'' -> -1 ->> ''d'')::numeric, 0) * (x ->> ''x'')::numeric, ''echo'');
    elsif tx = ''credit'' then p := public.debt_take_p(p, ai);
    elsif tx = ''settle'' then p := public.debt_drop_p(p, ai, (x ->> ''n'')::int);
    elsif tx = ''recall'' then p := public.hour_back_p(p, ai, ti, (x ->> ''n'')::int);
    elsif tx = ''still'' then p := public.hour_still_p(p, ai, ti);
    elsif tx = ''crew'' then   /* v0354 */');
select pg_temp.patch('public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  if p.state ? ''ba'' and not p_pet and mult >= 1.8', '  if not p_pet and p.status = ''active'' and p.state -> ''f'' -> ai -> ''cm'' ? ''mm'' and public.pvp_fn(p.state -> ''f'' -> ai, ''hits'') = h0 then   /* v0355: a miss is remembered */
    p := public.pvp_put(p, ai, jsonb_build_object(''cm'', (p.state -> ''f'' -> ai -> ''cm'') || jsonb_build_object(''mm'', round((p.state -> ''f'' -> ai -> ''cm'' ->> ''mm'')::numeric + mult, 4))));
  end if;
  if p.state ? ''ba'' and not p_pet and mult >= 1.8');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    if f -> ''cm'' ? ''ob'' then p := public.oath_watch_p(p, i);', '    if f -> ''cm'' ->> ''c'' = ''hourkeeper'' then p := public.hour_begin_p(p, i); f := p.state -> ''f'' -> i; end if;   /* v0355 */
    if f -> ''cm'' ? ''ob'' then p := public.oath_watch_p(p, i);');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    p.state := p.state || jsonb_build_object(''actor'', i);', '    if p.state ? ''dbt'' and (f ->> ''company'') is null and public.debtor_of(p, i, -1, public.ct(''debt_ring'')::int) is not null then p := public.debt_call_p(p, i, public.debtor_of(p, i, -1, public.ct(''debt_ring'')::int)); end if;   /* v0355 */
    p.state := p.state || jsonb_build_object(''actor'', i);');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ->> ''c'' = ''marshal'' then', '       + case when f -> ''cm'' ->> ''c'' = ''hourkeeper'' then case when s.scope = ''kit'' then -500 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0355 */
       + case when f -> ''cm'' ->> ''c'' = ''marshal'' then');
-- An Hourkeeper has more to take back the longer a fight can last: a little more health in the ring with every level.
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', 'hm := public.pvp_role_hp(c.role);', 'hm := public.pvp_role_hp(c.role) * case c.role when ''remembrancer'' then least(1.06, 0.25 + public.pvp_fn(f, ''level'') * 0.018) when ''spendthrift'' then 0.6 + public.pvp_fn(f, ''level'') * 0.01 else 1 end;   /* v0355 */');
-- ---- Ukrainian (written by scripts/l10n0265/gen.mjs) ----
-- Interface, patch notes and journal lines (144)
with t(k, uk, src) as (values
  ('and {0} damage again', 'і ще раз {0} шкоди', 'and {0} damage again'),
  ('+{0}% of attack from the turns you owe', '+{0}% атаки за винні ходи', '+{0}% of attack from the turns you owe'),
  ('+{0}% of attack, and all the Sand is gone', '+{0}% атаки, і весь Пісок витрачено', '+{0}% of attack, and all the Sand is gone'),
  ('+{0}% of attack from the Sand you hold', '+{0}% атаки за Пісок у запасі', '+{0}% of attack from the Sand you hold'),
  ('⏳ Sand, turns taken back and turns owed', '⏳ Пісок, відмотані ходи й винні ходи', '⏳ Sand, turns taken back and turns owed'),
  ('<strong>Sand.</strong> An Hourkeeper starts a fight with 1 Sand and gains 1 every turn, 6 at most. Some skills bring more. In a fight you see it in an hourglass, and beside it a strip of time: what has been on the left, what is still to come on the right.', '<strong>Пісок.</strong> Хранитель часу починає бій з 1 Піску й щоходу отримує ще 1, щонайбільше 6. Деякі вміння дають більше. У бою ви бачите його в пісковому годиннику, а поруч смугу часу: ліворуч те, що вже було, праворуч те, що ще буде.', '<strong>Sand.</strong> An Hourkeeper starts a fight with 1 Sand and gains 1 every turn, 6 at most. Some skills bring more. In a fight you see it in an hourglass, and beside it a strip of time: what has been on the left, what is still to come on the right.'),
  ('Take a turn back', 'Відмотати хід', 'Take a turn back'),
  ('costs Sand and no turn:', 'коштує Піску, але не забирає ходу:', 'costs Sand and no turn:'),
  ('1 turn (key C)', '1 хід (клавіша C)', '1 turn (key C)'),
  ('2 Sand', '2 Піску', '2 Sand'),
  ('from level 1', 'з 1 рівня', 'from level 1'),
  ('2 turns (key X)', '2 ходи (клавіша X)', '2 turns (key X)'),
  ('3 Sand', '3 Піску', '3 Sand'),
  ('from level 4', 'з 4 рівня', 'from level 4'),
  ('3 turns (key F)', '3 ходи (клавіша F)', '3 turns (key F)'),
  ('4 Sand', '4 Піску', '4 Sand'),
  ('from level 8', 'з 8 рівня', 'from level 8'),
  ('<strong>What comes back.</strong> 60% of the health you have lost since the start of that turn. Your healing power makes it more. Bleeding, burning and poison are gone. A shield that the foe has put up since then is gone too. Blows of yours that missed in those turns land after all.', '<strong>Що повертається.</strong> 60% здоров''я, яке ви втратили від початку того ходу. Сила зцілення це збільшує. Кровотеча, горіння й отрута зникають. Щит, який ворог поставив відтоді, теж. Ваші удари, що тими ходами схибили, таки влучають.', '<strong>What comes back.</strong> 60% of the health you have lost since the start of that turn. Your healing power makes it more. Bleeding, burning and poison are gone. A shield that the foe has put up since then is gone too. Blows of yours that missed in those turns land after all.'),
  ('<strong>What does not.</strong> The foe keeps its wounds, and your skills keep their cooldowns. A turn that has been taken back is forgotten, so the same one cannot be taken back twice.', '<strong>Що лишається.</strong> Рани ворога нікуди не діваються, і вміння перезаряджаються, як і перезаряджалися. Відмотаний хід забуто, тож той самий хід двічі не відмотати.', '<strong>What does not.</strong> The foe keeps its wounds, and your skills keep their cooldowns. A turn that has been taken back is forgotten, so the same one cannot be taken back twice.'),
  ('<strong>When to do it.</strong> The buttons show what every choice brings now. The best moment is right after a heavy blow: one turn back is cheap and gives back most of it. If you lose a little every turn, wait for three.', '<strong>Коли це робити.</strong> На кнопках видно, що дасть кожен вибір просто зараз. Найкраща мить: одразу після важкого удару. Один хід назад коштує мало, а повертає майже все. Якщо ви щоходу втрачаєте потроху, дочекайтеся трьох.', '<strong>When to do it.</strong> The buttons show what every choice brings now. The best moment is right after a heavy blow: one turn back is cheap and gives back most of it. If you lose a little every turn, wait for three.'),
  ('<strong>Remembrancer: it happens again.</strong> 40% of the damage that you dealt in the turns you take back lands once more. So a turn in which you hit hard and were hit hard is worth taking back twice over.', '<strong>Пригадувач: усе повторюється.</strong> 40% шкоди, якої ви завдали за відмотані ходи, влучає ще раз. Тож хід, у який ви сильно вдарили й самі добряче отримали, відмотати вигідно подвійно.', '<strong>Remembrancer: it happens again.</strong> 40% of the damage that you dealt in the turns you take back lands once more. So a turn in which you hit hard and were hit hard is worth taking back twice over.'),
  ('<strong>Stop the Clock</strong> (key V, level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later. In the ring your rival hits 40% softer in the next turn.', '<strong>Зупинити годинник</strong> (клавіша V, рівень 10) коштує 4 Піску й не забирає ходу: ворог забуває прийом, який оголосив, і цього ходу не б''є, а ви до кінця ходу б''єте на 25% сильніше. Знову готове за 6 ходів. На арені суперник наступного ходу б''є на 40% слабше.', '<strong>Stop the Clock</strong> (key V, level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later. In the ring your rival hits 40% softer in the next turn.'),
  ('<strong>Spendthrift: borrow a turn.</strong> Borrow a Turn (key V, level 10) lets you act once more, once a turn, and costs no Sand. You owe that turn. For every turn you owe you hit 8% harder, and you can owe 2.', '<strong>Марнотратник: позичити хід.</strong> «Позичити хід» (клавіша V, рівень 10) раз на хід дає вам діяти ще раз і Піску не коштує. Цей хід ви винні. За кожен винний хід ви б''єте на 8% сильніше, а заборгувати можна 2.', '<strong>Spendthrift: borrow a turn.</strong> Borrow a Turn (key V, level 10) lets you act once more, once a turn, and costs no Sand. You owe that turn. For every turn you owe you hit 8% harder, and you can owe 2.'),
  ('<strong>The foe comes for it.</strong> 4 turns after you took it, or after 2 turns if you have less than half of your health, the foe strikes once more in its turn. It is a plain blow, without a special move, and you see on the strip of time when it comes. If the foe falls first, you owe nobody anything.', '<strong>Ворог по нього прийде.</strong> За 4 ходи після позики, або вже за 2, якщо у вас менш ніж половина здоров''я, ворог свого ходу вдарить іще раз. Це звичайний удар, без особливого прийому, і на смузі часу видно, коли він буде. Якщо ворог поляже раніше, ви нікому нічого не винні.', '<strong>The foe comes for it.</strong> 4 turns after you took it, or after 2 turns if you have less than half of your health, the foe strikes once more in its turn. It is a plain blow, without a special move, and you see on the strip of time when it comes. If the foe falls first, you owe nobody anything.'),
  ('<strong>Paid in Sand</strong> (key G) costs 3 Sand and no turn, and one owed turn is gone.', '<strong>Сплатити піском</strong> (клавіша G) коштує 3 Піску й не забирає ходу, і одним винним ходом менше.', '<strong>Paid in Sand</strong> (key G) costs 3 Sand and no turn, and one owed turn is gone.'),
  ('<strong>Later.</strong> Some skills land once more, two or three turns after you have used them. That blow is on its way whatever you do, and you see it on the strip of time.', '<strong>Згодом.</strong> Деякі вміння влучають ще раз, за два чи три ходи після того, як ви їх застосували. Цей удар уже в дорозі, хоч би що ви робили, і його видно на смузі часу.', '<strong>Later.</strong> Some skills land once more, two or three turns after you have used them. That blow is on its way whatever you do, and you see it on the strip of time.'),
  ('<strong>In a party</strong> the foe comes for an owed turn after its own strikes, and it hits the one who owes it.', '<strong>У загоні</strong> ворог приходить по винний хід після власних ударів і б''є того, хто винен.', '<strong>In a party</strong> the foe comes for an owed turn after its own strikes, and it hits the one who owes it.'),
  ('<strong>In the ring</strong> every rival of a Spendthrift gets a new button: Take their turn. It gives one more action at any time, and 12% more damage for every round they have waited. After 3 rounds the turn comes to them by itself. So a Spendthrift has to win fast, or pay.', '<strong>На арені</strong> кожен суперник Марнотратника отримує нову кнопку: «Забрати хід». Вона будь-якої миті дає ще одну дію, і на 12% більше шкоди за кожен раунд очікування. За 3 раунди хід дістається їм сам. Тож Марнотратникові треба або швидко перемагати, або платити.', '<strong>In the ring</strong> every rival of a Spendthrift gets a new button: Take their turn. It gives one more action at any time, and 12% more damage for every round they have waited. After 3 rounds the turn comes to them by itself. So a Spendthrift has to win fast, or pay.'),
  ('<strong>Auto-Battle</strong> takes turns back when it is worth the Sand, stops the clock before a heavy blow, borrows while your health is good and pays when it is not.', '<strong>Автобій</strong> відмотує ходи, коли це варте Піску, зупиняє годинник перед важким ударом, позичає, поки здоров''я досить, і платить, коли його бракує.', '<strong>Auto-Battle</strong> takes turns back when it is worth the Sand, stops the clock before a heavy blow, borrows while your health is good and pays when it is not.'),
  ('<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap is a cloth cap with Intellect and Vitality, in all ten tiers, at the Armorer.', '<strong>Годинникова стрілка й нічний ковпак.</strong> Годинникова стрілка належить Хранителеві часу: дворучна, довга стрілка баштового годинника, нагострена з кінця. Б''є від Інтелекту. Дальність 2, і 4% її ударів б''ють двічі. Її продає Зброяр, а виготовляють її Ковальством у Майстерні ближнього бою. Нічний ковпак: тканинна шапка з Інтелектом і Живучістю, у всіх десяти тирах, у Бронника.', '<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap is a cloth cap with Intellect and Vitality, in all ten tiers, at the Armorer.'),
  ('<strong>Hourkeeper:</strong> Intellect for everything: it is your attack, and every point also makes you 0.3% faster. Then Vitality, because what you take back is a share of what you had. Wear robes. A Remembrancer keeps 4 Sand for the turn in which a heavy blow is announced. A Spendthrift borrows in the first turns, while everybody is still healthy, and keeps 3 Sand to pay.', '<strong>Хранитель часу:</strong> Інтелект на все: це ваша атака, а ще кожне очко робить вас на 0,3% швидшими. Далі Живучість, бо повертається частка того, що ви мали. Носіть мантії. Пригадувач береже 4 Піску на хід, коли оголошено важкий удар. Марнотратник позичає в перші ходи, поки здоров''я повне, і тримає 3 Піску, щоб заплатити.', '<strong>Hourkeeper:</strong> Intellect for everything: it is your attack, and every point also makes you 0.3% faster. Then Vitality, because what you take back is a share of what you had. Wear robes. A Remembrancer keeps 4 Sand for the turn in which a heavy blow is announced. A Spendthrift borrows in the first turns, while everybody is still healthy, and keeps 3 Sand to pay.'),
  ('Two-handed swords, vowblades, twinblades, banner spears, clock hands, mauls and warpicks; short spears and quarterstaves; scythes and totems', 'Дворучні мечі, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, кувалди й бойові кирки; короткі списи й бойові палиці; коси й тотеми', 'Two-handed swords, vowblades, twinblades, banner spears, clock hands, mauls and warpicks; short spears and quarterstaves; scythes and totems'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2) and clock hands (two-handed, Intellect, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2) і годинникові стрілки (дворучні, Інтелект, дальність 2). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2) and clock hands (two-handed, Intellect, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears and clock hands too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом і годинникові стрілки), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears and clock hands too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears and clock hands, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом і годинникові стрілки, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears and clock hands, heavy and medium armor, every shield (spiked ones too).'),
  ('Sand', 'Пісок', 'Sand'),
  ('You start a fight with 1 Sand and gain 1 every turn, 6 at most.', 'Ви починаєте бій з 1 Піску й щоходу отримуєте ще 1, щонайбільше 6.', 'You start a fight with 1 Sand and gain 1 every turn, 6 at most.'),
  (': 1 turn for 2 Sand, from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since the start of that turn comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone, and a blow of yours that missed lands after all.', ': 1 хід за 2 Піску, з 4 рівня два ходи за 3, з 8 рівня три ходи за 4. Ходу це не забирає. Повертається 60% здоров''я, втраченого від початку того ходу, зникають кровотеча, горіння й отрута, зникає щит, який ворог поставив відтоді, а ваш удар, що схибив, таки влучає.', ': 1 turn for 2 Sand, from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since the start of that turn comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone, and a blow of yours that missed lands after all.'),
  ('A turn that has been taken back is forgotten. You cannot take the same one back twice.', 'Відмотаний хід забуто. Двічі відмотати той самий не можна.', 'A turn that has been taken back is forgotten. You cannot take the same one back twice.'),
  ('no such turn yet', 'такого ходу ще не було', 'no such turn yet'),
  ('needs {0} Sand', 'потрібно Піску: {0}', 'needs {0} Sand'),
  ('You owe nobody anything.', 'Ви нікому нічого не винні.', 'You owe nobody anything.'),
  ('It has come for its turn: it strikes once more when this turn ends.', 'Ворог прийшов по свій хід: наприкінці цього ходу він ударить іще раз.', 'It has come for its turn: it strikes once more when this turn ends.'),
  ('Your rival can take a turn back at any time, and hits harder the longer they wait. In {0} they do it by themselves.', 'Суперник може забрати хід будь-коли, і що довше чекає, то сильніше б''є. Сам хід дістанеться йому за {0}.', 'Your rival can take a turn back at any time, and hits harder the longer they wait. In {0} they do it by themselves.'),
  ('The foe comes for the first one in {0}, and sooner if you fall under half of your health.', 'Ворог прийде по перший за {0}, або раніше, якщо у вас лишиться менш ніж половина здоров''я.', 'The foe comes for the first one in {0}, and sooner if you fall under half of your health.'),
  ('The foe comes for the first one in {0}.', 'Ворог прийде по перший за {0}.', 'The foe comes for the first one in {0}.'),
  ('{0} Sand', 'Пісок: {0}', '{0} Sand'),
  ('Sand {0} of {1}', 'Пісок: {0} з {1}', 'Sand {0} of {1}'),
  ('+1 every turn.', '+1 щоходу.', '+1 every turn.'),
  ('The glass is full: spend some.', 'Годинник повний: витратьте трохи.', 'The glass is full: spend some.'),
  ('What you hold adds {0}% damage.', 'Ваш запас додає {0}% шкоди.', 'What you hold adds {0}% damage.'),
  ('Pick a turn to take back. It takes no turn.', 'Виберіть хід, який відмотати. Це не забирає ходу.', 'Pick a turn to take back. It takes no turn.'),
  ('Nothing has happened yet. You remember the turns from the next one on.', 'Ще нічого не сталося. Ходи пам''ятаються з наступного.', 'Nothing has happened yet. You remember the turns from the next one on.'),
  ('Turns you can take back', 'Ходи, які можна відмотати', 'Turns you can take back'),
  ('{0} back', '{0} назад', '{0} back'),
  ('no health lost', 'втрат немає', 'no health lost'),
  ('again: {0}', 'ще раз: {0}', 'again: {0}'),
  ('a miss lands', 'промах влучає', 'a miss lands'),
  ('Still to come', 'Що ще буде', 'Still to come'),
  ('now', 'зараз', 'now'),
  ('The foe strikes once more', 'Ворог б''є ще раз', 'The foe strikes once more'),
  ('A blow of yours lands', 'Влучає ваш удар', 'A blow of yours lands'),
  ('While you owe: +{0}% damage.', 'Поки за вами борг: +{0}% шкоди.', 'While you owe: +{0}% damage.'),
  ('once a turn', 'раз на хід', 'once a turn'),
  ('you owe {0} already', 'ви вже винні: {0}', 'you owe {0} already'),
  ('one more action, and +{0}% damage', 'ще одна дія і +{0}% шкоди', 'one more action, and +{0}% damage'),
  ('nothing to pay', 'платити нема за що', 'nothing to pay'),
  ('one owed turn less', 'одним винним ходом менше', 'one owed turn less'),
  ('Owed: {0} of {1}', 'Борг: {0} з {1}', 'Owed: {0} of {1}'),
  ('round|rounds', 'раунд|раунди|раундів|раунду', 'round|rounds'),
  ('They have borrowed a turn, and it is yours to take: you act once more this turn. Every round you wait makes that turn 12% stronger. After 3 rounds it comes to you by itself.', 'Суперник позичив хід, і ви можете його забрати: цього ходу дієте ще раз. Кожен раунд очікування робить цей хід на 12% сильнішим. За 3 раунди він дістанеться вам сам.', 'They have borrowed a turn, and it is yours to take: you act once more this turn. Every round you wait makes that turn 12% stronger. After 3 rounds it comes to you by itself.'),
  ('⌛ Take their turn{0}', '⌛ Забрати хід{0}', '⌛ Take their turn{0}'),
  ('Spell attack: magic skills, staves, wands, grimoires, scythes, totems and clock hands. An Hourkeeper is faster with it.', 'Атака чарами: магічні вміння, палиці, жезли, гримуари, коси, тотеми й годинникові стрілки. Хранителя часу ще й пришвидшує.', 'Spell attack: magic skills, staves, wands, grimoires, scythes, totems and clock hands. An Hourkeeper is faster with it.'),
  ('Arcanist, Priest, Necromancer, Druid, Hourkeeper', 'Арканіст, Жрець, Некромант, Друїд, Хранитель часу', 'Arcanist, Priest, Necromancer, Druid, Hourkeeper'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears and clock hands. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом і годинникові стрілки. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears and clock hands. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Ottilie Late', 'Оттилія Пізня', 'Ottilie Late'),
  ('She has forty clocks and no idea what time it is. She says that the clocks do not know either, they only have opinions.', 'У неї сорок годинників і жодного уявлення, котра година. Каже, що годинники теж не знають, просто в кожного своя думка.', 'She has forty clocks and no idea what time it is. She says that the clocks do not know either, they only have opinions.'),
  ('Clock hands; robes, the nightcap', 'Годинникові стрілки; мантії, нічний ковпак', 'Clock hands; robes, the nightcap'),
  ('+12, +4 a level', '+12, +4 за рівень', '+12, +4 a level'),
  ('What has been', 'Те, що було', 'What has been'),
  ('Take back the turns that went badly. The good part of them happens again.', 'Відмотуйте невдалі ходи. А все добре в них станеться ще раз.', 'Take back the turns that went badly. The good part of them happens again.'),
  ('What you did in the turns you take back is not lost: 40% of the damage you dealt in them lands once more. Stop the Clock (level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later.', 'Те, що ви зробили за відмотані ходи, не пропадає: 40% завданої за них шкоди влучає ще раз. «Зупинити годинник» (рівень 10) коштує 4 Піску й не забирає ходу: ворог забуває прийом, який оголосив, і цього ходу не б''є, а ви до кінця ходу б''єте на 25% сильніше. Знову готове за 6 ходів.', 'What you did in the turns you take back is not lost: 40% of the damage you dealt in them lands once more. Stop the Clock (level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later.'),
  ('Owed turns', 'Винні ходи', 'Owed turns'),
  ('Take tomorrow''s turn today. Win before it is tomorrow.', 'Візьміть завтрашній хід сьогодні. І переможіть, поки не настало завтра.', 'Take tomorrow''s turn today. Win before it is tomorrow.'),
  ('Borrow a Turn (level 10): once a turn you act once more, and it costs nothing yet. For each turn you owe you hit 8% harder, and you can owe 2. The foe comes for the oldest one 4 turns after you took it, or after 2 if you have less than half of your health, and strikes once more in that turn. Paid in Sand: 3 Sand and no turn, and one owed turn is forgotten. If the foe falls first, you owe nobody anything.', '«Позичити хід» (рівень 10): раз на хід ви дієте ще раз, і поки що це нічого не коштує. За кожен винний хід ви б''єте на 8% сильніше, а заборгувати можна 2. По найдавніший ворог приходить за 4 ходи після позики, або за 2, якщо у вас менш ніж половина здоров''я, і того ходу б''є ще раз. «Сплатити піском»: 3 Піску, без витрати ходу, і один винний хід забуто. Якщо ворог поляже раніше, ви нікому нічого не винні.', 'Borrow a Turn (level 10): once a turn you act once more, and it costs nothing yet. For each turn you owe you hit 8% harder, and you can owe 2. The foe comes for the oldest one 4 turns after you took it, or after 2 if you have less than half of your health, and strikes once more in that turn. Paid in Sand: 3 Sand and no turn, and one owed turn is forgotten. If the foe falls first, you owe nobody anything.'),
  ('Sand {0}/{1}', 'Пісок {0}/{1}', 'Sand {0}/{1}'),
  ('owes a turn: {0}', 'винні ходи: {0}', 'owes a turn: {0}'),
  ('Took turns that were not there yet. Whoever fights them may take those turns back', 'Позичені ходи, яких іще не було. Суперник може їх забрати', 'Took turns that were not there yet. Whoever fights them may take those turns back'),
  ('Sand runs into your glass every turn. Turn the glass over, and a turn that went badly is taken back.', 'Щоходу у ваш годинник сиплеться пісок. Переверніть його, і невдалий хід відмотається.', 'Sand runs into your glass every turn. Turn the glass over, and a turn that went badly is taken back.'),
  ('You start a fight with 1 Sand and gain 1 every turn, 6 at most. For 2 Sand you take back the last turn; from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since then comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone too, and a blow of yours that missed lands after all. The turns you take back are forgotten, so the same ones cannot be taken back twice.', 'Ви починаєте бій з 1 Піску й щоходу отримуєте ще 1, щонайбільше 6. За 2 Піску ви відмотуєте останній хід; з 4 рівня два ходи за 3, з 8 рівня три ходи за 4. Ходу це не забирає. Повертається 60% втраченого відтоді здоров''я, зникають кровотеча, горіння й отрута, зникає і щит, який ворог поставив відтоді, а ваш удар, що схибив, таки влучає. Відмотані ходи забуто, тож двічі ті самі не відмотати.', 'You start a fight with 1 Sand and gain 1 every turn, 6 at most. For 2 Sand you take back the last turn; from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since then comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone too, and a blow of yours that missed lands after all. The turns you take back are forgotten, so the same ones cannot be taken back twice.'),
  ('the Hourkeeper trainer', 'наставник хранителів часу', 'the Hourkeeper trainer'),
  ('The Hourkeeper', 'Хранитель часу', 'The Hourkeeper'),
  ('A fourteenth class: the Hourkeeper. It fights with Intellect and the hand of a tower clock, in a robe and a nightcap, and it does not agree that what has happened has happened. Its trainer, Ottilie Late, waits in the Class Masters district among forty clocks, and in every city that has class trainers.', 'Чотирнадцятий клас: Хранитель часу. Б''ється Інтелектом і стрілкою баштового годинника, у мантії та нічному ковпаку, і не згоден, що те, що сталося, вже сталося. Оттилія Пізня, наставниця класу, чекає в кварталі майстрів класів серед сорока годинників, а також у кожному місті, де є наставники класів.', 'A fourteenth class: the Hourkeeper. It fights with Intellect and the hand of a tower clock, in a robe and a nightcap, and it does not agree that what has happened has happened. Its trainer, Ottilie Late, waits in the Class Masters district among forty clocks, and in every city that has class trainers.'),
  ('Sand: you gain one every turn. For 2, 3 or 4 of it you take back one, two or three turns. Most of the health you have lost since then comes back, bleeding, burning and poison are gone, and a blow of yours that missed lands after all. It takes no turn.', 'Пісок: щоходу ви отримуєте одну одиницю. За 2, 3 чи 4 ви відмотуєте один, два або три ходи. Більша частина втраченого відтоді здоров''я повертається, кровотеча, горіння й отрута зникають, а ваш удар, що схибив, таки влучає. Ходу це не забирає.', 'Sand: you gain one every turn. For 2, 3 or 4 of it you take back one, two or three turns. Most of the health you have lost since then comes back, bleeding, burning and poison are gone, and a blow of yours that missed lands after all. It takes no turn.'),
  ('Remembrancers live in the past: what they did in the turns they take back happens again. They can also stop the clock, and then the foe forgets what it was about to do.', 'Пригадувачі живуть у минулому: те, що вони зробили за відмотані ходи, стається ще раз. А ще вони можуть зупинити годинник, і тоді ворог забуває свій намір.', 'Remembrancers live in the past: what they did in the turns they take back happens again. They can also stop the clock, and then the foe forgets what it was about to do.'),
  ('Spendthrifts live on borrowed time: they act once more now and owe that turn. The more they owe, the harder they hit. Then the foe comes and takes its turn back, unless they have paid in Sand or won.', 'Марнотратники живуть у борг: діють ще раз зараз, а цей хід лишаються винні. Що більший борг, то сильніше вони б''ють. А потім ворог приходить і забирає свій хід, якщо вони не заплатили піском або не перемогли.', 'Spendthrifts live on borrowed time: they act once more now and owe that turn. The more they owe, the harder they hit. Then the foe comes and takes its turn back, unless they have paid in Sand or won.'),
  ('Some skills land twice: once now, and once more two or three turns later.', 'Деякі вміння влучають двічі: раз зараз і ще раз за два чи три ходи.', 'Some skills land twice: once now, and once more two or three turns later.'),
  ('In a fight you see an hourglass with your Sand and a strip of time. On the left are the last turns, with what each of them would give back. On the right you see when an owed turn is wanted and when a blow of yours is going to land.', 'У бою ви бачите пісковий годинник зі своїм Піском і смугу часу. Ліворуч останні ходи й те, що повернув би кожен. Праворуч видно, коли по винний хід прийдуть і коли влучить ваш удар.', 'In a fight you see an hourglass with your Sand and a strip of time. On the left are the last turns, with what each of them would give back. On the right you see when an owed turn is wanted and when a blow of yours is going to land.'),
  ('In the ring anybody can take back the turn that a Spendthrift owes, whenever they like, and it is stronger the longer they wait. Auto-Battle knows what time it is.', 'На арені будь-хто може забрати хід, який винен Марнотратник, коли схоче, і що довше чекати, то він сильніший. Автобій знає, котра година.', 'In the ring anybody can take back the turn that a Spendthrift owes, whenever they like, and it is stronger the longer they wait. Auto-Battle knows what time it is.'),
  ('Ten specializations: Mainspring, Archivist, Bellringer, Nostalgist and Sandman; Early Bird, Procrastinator, Defaulter, Time Thief and Centenarian. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Заводій, Архівар, Дзвонар, Ностальгік і Сонько; Рання Пташка, Ледащо, Боржник, Крадій Часу і Столітник. У кожної свої вміння, своя крона й своє листя на двох нових деревах підкласів із 192 вузлами.', 'Ten specializations: Mainspring, Archivist, Bellringer, Nostalgist and Sandman; Early Bird, Procrastinator, Defaulter, Time Thief and Centenarian. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('Intellect makes an Hourkeeper faster as well: 0.3% attack speed for each point.', 'Інтелект робить Хранителя часу ще й швидшим: 0,3% швидкості атаки за кожне очко.', 'Intellect makes an Hourkeeper faster as well: 0.3% attack speed for each point.'),
  ('New gear: clock hands and nightcaps in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve clock hands with a name of their own wait in the wild.', 'Нове спорядження: годинникові стрілки й нічні ковпаки в усіх десяти тирах, у Зброяра, Бронника та в Майстерні ближнього бою. Дванадцять стрілок із власними іменами чекають на вас у диких землях.', 'New gear: clock hands and nightcaps in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve clock hands with a name of their own wait in the wild.'),
  ('Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about Sand, turns taken back and turns owed in the guide.', 'Також нове: три відповіді, супутник за наймом у таверні з власним деревом, уроки в наставника й розділ про Пісок, відмотані та винні ходи в довіднику.', 'Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about Sand, turns taken back and turns owed in the guide.'),
  ('The Hourkeeper''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Хранителя часу на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Hourkeeper''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('clock hands', 'годинникові стрілки', 'clock hands'),
  ('+{0} of attack for each one you hold, and all of it is spent', '+{0} атаки за кожну одиницю запасу, і весь він витрачається', '+{0} of attack for each one you hold, and all of it is spent'),
  ('Again', 'Ще раз', 'Again'),
  ('{0} of the damage of your last turn lands once more', '{0} шкоди вашого минулого ходу влучає ще раз', '{0} of the damage of your last turn lands once more'),
  ('lands once more for {0} of attack (turns from now: {1})', 'влучає ще раз на {0} атаки (за ходів: {1})', 'lands once more for {0} of attack (turns from now: {1})'),
  ('+{0} of attack for each turn you owe', '+{0} атаки за кожен винний хід', '+{0} of attack for each turn you owe'),
  ('Turns back', 'Ходи назад', 'Turns back'),
  ('{0}, for no Sand', '{0}, без витрати Піску', '{0}, for no Sand'),
  ('you act once more this turn and owe one turn more', 'цього ходу ви дієте ще раз і винні на один хід більше', 'you act once more this turn and owe one turn more'),
  ('paid off for no Sand: {0}', 'сплачено без Піску: {0}', 'paid off for no Sand: {0}'),
  ('one of them is paid off', 'один із них сплачено', 'one of them is paid off'),
  ('+{0} damage until the turn is over', '+{0} шкоди до кінця ходу', '+{0} damage until the turn is over'),
  ('Clock hands', 'Годинникові стрілки', 'Clock hands'),
  ('Has time, and spends it. Intellect and the hand of a tower clock; take back the turns that went badly, stop everything for a moment, or borrow a turn from later and hope that later never comes.', 'Має час і витрачає його. Інтелект і стрілка баштового годинника; відмотуйте невдалі ходи, спиняйте все на мить або позичайте хід у майбутнього й сподівайтеся, що воно не настане.', 'Has time, and spends it. Intellect and the hand of a tower clock; take back the turns that went badly, stop everything for a moment, or borrow a turn from later and hope that later never comes.'),
  ('Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes, totems and clock hands. An Hourkeeper also gets +0.3% attack speed for each point.', 'Кожне очко: +1,5 до атаки чарами. Нею б''ють магічні вміння, а також посохи, жезли, гримуари, коси, тотеми й годинникові стрілки. Хранитель часу ще й отримує +0,3% швидкості атаки за кожне очко.', 'Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes, totems and clock hands. An Hourkeeper also gets +0.3% attack speed for each point.'),
  ('you start a fight with {0} more Sand', 'ви починаєте бій, маючи на {0} більше Піску', 'you start a fight with {0} more Sand'),
  ('you can hold {0} more Sand', 'ви можете тримати на {0} більше Піску', 'you can hold {0} more Sand'),
  ('{0} more damage for each Sand you hold', '+{0} шкоди за кожну одиницю Піску в запасі', '{0} more damage for each Sand you hold'),
  ('Sand comes {0} faster', 'Пісок надходить на {0} швидше', 'Sand comes {0} faster'),
  ('a turn taken back returns {0} more of the health you lost', 'відмотаний хід повертає ще {0} втраченого здоров''я', 'a turn taken back returns {0} more of the health you lost'),
  ('each turn you take back leaves a shield of {0} of your max HP', 'кожен відмотаний хід лишає щит у {0} ваших макс. ОЗ', 'each turn you take back leaves a shield of {0} of your max HP'),
  ('{0} more of the damage you dealt in the turns you take back lands again', 'ще {0} шкоди, завданої за відмотані ходи, влучає знову', '{0} more of the damage you dealt in the turns you take back lands again'),
  ('you remember {0} turn more', 'ви пам''ятаєте на {0} хід більше', 'you remember {0} turn more'),
  ('each turn you take back heals your party for {0} of their max HP', 'кожен відмотаний хід зцілює ваш загін на {0} макс. ОЗ', 'each turn you take back heals your party for {0} of their max HP'),
  ('each turn you owe adds {0} more damage', 'кожен винний хід додає ще {0} шкоди', 'each turn you owe adds {0} more damage'),
  ('the foe waits {0} turn longer for a turn you owe', 'на винний хід ворог чекає на {0} хід довше', 'the foe waits {0} turn longer for a turn you owe'),
  ('an owed turn costs {0} less Sand to pay off', 'сплатити винний хід коштує на {0} менше Піску', 'an owed turn costs {0} less Sand to pay off'),
  ('when a turn you owe is over, paid or taken, you heal {0} of your max HP', 'коли винний хід сплачено або забрано, ви відновлюєте {0} ваших макс. ОЗ', 'when a turn you owe is over, paid or taken, you heal {0} of your max HP'),
  ('you can owe {0} turn more', 'ви можете заборгувати на {0} хід більше', 'you can owe {0} turn more'),
  ('blows that land later hit {0} harder', 'удари, що влучають згодом, на {0} сильніші', 'blows that land later hit {0} harder'),
  ('{0} borrows a turn from later. Turns owed: {1}.', '{0} позичає хід у майбутнього. Винних ходів: {1}.', '{0} borrows a turn from later. Turns owed: {1}.'),
  ('{0} pays off a turn. Turns owed: {1}.', '{0} сплачує один хід. Винних ходів: {1}.', '{0} pays off a turn. Turns owed: {1}.'),
  ('{0} stops the clock. {1} has lost the thread.', '{0} зупиняє годинник. {1} втрачає нитку.', '{0} stops the clock. {1} has lost the thread.'),
  ('{0} takes back the turn that {1} owes.', '{0} забирає хід, який винен гравець {1}.', '{0} takes back the turn that {1} owes.'),
  ('{0} turns the hand back (turns: {1}): +{2} HP.', '{0} відводить стрілку назад (ходів: {1}): +{2} ОЗ.', '{0} turns the hand back (turns: {1}): +{2} HP.'),
  ('{0}: it all happens again, and {1} takes {2}.', '{0}: усе стається ще раз, і {1} отримує {2}.', '{0}: it all happens again, and {1} takes {2}.'),
  ('{0}: this time it does not miss, and {1} takes {2}.', '{0}: цього разу без промаху, і {1} отримує {2}.', '{0}: this time it does not miss, and {1} takes {2}.'),
  ('A blow that {0} left for later hits', '{0}: відкладений удар б''є', 'A blow that {0} left for later hits'),
  ('All the Sand goes into the blow: {0}.', 'Увесь Пісок іде в удар: {0}.', 'All the Sand goes into the blow: {0}.'),
  ('Now it lands, as promised, and hits', 'Обіцяний удар нарешті б''є', 'Now it lands, as promised, and hits')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (17)
with t(k, uk, src) as (values
  ('e_debt_full', 'Більше вам не позичають: ви вже винні ходів: {0}', 'Nobody lends you any more: you owe {0} turns'),
  ('e_debt_nobody', 'Тут вам ніхто не винен ходу', 'Nobody here owes you a turn'),
  ('e_debt_none', 'Ви нікому не винні ходу', 'You do not owe anybody a turn'),
  ('e_debt_once', 'Цього ходу ви вже позичали', 'You have borrowed a turn already'),
  ('e_hour_level', 'Так далеко назад можна з {0} рівня', 'You can go back that far from level {0}'),
  ('e_hour_memory', 'Так далеко ви не пам''ятаєте', 'You do not remember that far back'),
  ('e_hour_sand', 'На це потрібно Піску: {0}', 'That needs {0} Sand'),
  ('l_debt_due', '{0} приходить по винний хід: цього ходу діятиме ще раз.', '{0} has come for an owed turn: it will act once more this turn.'),
  ('l_debt_paid', 'Один хід сплачено. Винних ходів: {0}.', 'One turn is paid off. Turns owed: {0}.'),
  ('l_debt_relief', 'Однією турботою менше (+{0} ОЗ).', 'One less to think about (+{0} HP).'),
  ('l_debt_strike', '{0} забирає свій хід.', '{0} takes its turn back.'),
  ('l_debt_take', 'Хід позичено в майбутнього. Винних ходів: {0}.', 'A turn is borrowed from later. Turns owed: {0}.'),
  ('l_hour_back', 'Стрілка йде назад (ходів: {0}): +{1} ОЗ.', 'The hand goes back (turns: {0}): +{1} HP.'),
  ('l_hour_echo', 'Те, що було тоді, стається знову: {0} шкоди.', 'What happened then happens again: {0} damage.'),
  ('l_hour_land', 'Цього разу без промаху: {0} шкоди.', 'This time it does not miss: {0} damage.'),
  ('l_hour_shield', '{0} ще не має того щита.', '{0} has not put that shield up yet.'),
  ('l_hour_stop', 'Усе завмирає. {0} забуває свій намір.', 'Everything stops. {0} forgets what it was about to do.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (372)
with t(k, uk, src) as (values
  ('Big Hand', 'Велика стрілка', 'Big Hand'),
  ('It has been pointing at this foe all day. 150% damage.', 'Вона вказує на цього ворога від самого ранку. 150% шкоди.', 'It has been pointing at this foe all day. 150% damage.'),
  ('Tick and Tock', 'Тік і так', 'Tick and Tock'),
  ('The second one is always a surprise. 2 hits of 85%.', 'Другий завжди застає зненацька. 2 удари по 85%.', 'The second one is always a surprise. 2 hits of 85%.'),
  ('Wind It Up', 'Накрутити пружину', 'Wind It Up'),
  ('Forty turns of the key. On the forty-first it breaks. You hit 18% harder for 3 turns. +1 Sand.', 'Сорок обертів ключа. На сорок першому тріскає. Ви б''єте на 18% сильніше протягом 3 ходів. +1 Піску.', 'Forty turns of the key. On the forty-first it breaks. You hit 18% harder for 3 turns. +1 Sand.'),
  ('Five More Minutes', 'Ще п''ять хвилин', 'Five More Minutes'),
  ('Nobody has ever been refused them. You heal 18% of max HP. +1 Sand.', 'У них іще нікому не відмовляли. Ви відновлюєте 18% макс. ОЗ. +1 Піску.', 'Nobody has ever been refused them. You heal 18% of max HP. +1 Sand.'),
  ('Sand in the Eyes', 'Пісок в очі', 'Sand in the Eyes'),
  ('It was keeping time. Now it is keeping somebody busy. 150% arcane damage. The foe hits 20% softer for 3 turns.', 'Він міряв час. Тепер у нього інша робота. 150% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'It was keeping time. Now it is keeping somebody busy. 150% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('This Time Yesterday', 'Учора о цій порі', 'This Time Yesterday'),
  ('You did something very good yesterday, at this time. Here it is again. 130% arcane damage. Then what you did last turn happens again, at 60%.', 'Учора о цій порі вам дещо дуже вдалося. Ось воно знову. 130% шкоди таємною магією. А потім повторюється те, що ви зробили минулого ходу, на 60%.', 'You did something very good yesterday, at this time. Here it is again. 130% arcane damage. Then what you did last turn happens again, at 60%.'),
  ('See You Later', 'Побачимося згодом', 'See You Later'),
  ('You leave politely. The blow stays for tea. 120% arcane damage. It lands once more 2 turns later, for 180%.', 'Ви чемно йдете. Удар лишається на чай. 120% шкоди таємною магією. За 2 ходи влучає ще раз, на 180%.', 'You leave politely. The blow stays for tea. 120% arcane damage. It lands once more 2 turns later, for 180%.'),
  ('Midnight Strikes', 'Б''є північ', 'Midnight Strikes'),
  ('Twelve times. You only need it to stand still for four. 190% shadow damage. The foe misses its next attack.', 'Дванадцять разів. Вам досить, щоб воно постояло чотири. 190% шкоди темрявою. Ворог пропускає наступну атаку.', 'Twelve times. You only need it to stand still for four. 190% shadow damage. The foe misses its next attack.'),
  ('Overdue', 'Протерміновано', 'Overdue'),
  ('It should have happened last week. 160% arcane damage. +18% for each Sand you hold.', 'Це мало статися ще минулого тижня. 160% шкоди таємною магією. +18% за кожну одиницю Піску.', 'It should have happened last week. 160% arcane damage. +18% for each Sand you hold.'),
  ('The End of Time, Briefly', 'Кінець часу, ненадовго', 'The End of Time, Briefly'),
  ('It ends. Then somebody finds the key. 200% arcane damage. All your Sand goes into the blow: +40% for each.', 'Час скінчився. А потім хтось знайшов ключ. 200% шкоди таємною магією. У цей удар іде весь ваш Пісок: +40% за кожну одиницю.', 'It ends. Then somebody finds the key. 200% arcane damage. All your Sand goes into the blow: +40% for each.'),
  ('Where Were We', 'На чому ми спинилися', 'Where Were We'),
  ('You find the page. Then you find the jaw. 140% arcane damage. Then what you did last turn happens again, at 40%.', 'Ви знаходите сторінку. А потім щелепу. 140% шкоди таємною магією. А потім повторюється те, що ви зробили минулого ходу, на 40%.', 'You find the page. Then you find the jaw. 140% arcane damage. Then what you did last turn happens again, at 40%.'),
  ('Never Forgets a Face', 'Облич не забуває', 'Never Forgets a Face'),
  ('Least of all one that you have just changed. 160% shadow damage. Then 30% more every turn for 3 turns.', 'Надто коли щойно його змінює. 160% шкоди темрявою. Потім ще 30% щоходу протягом 3 ходів.', 'Least of all one that you have just changed. 160% shadow damage. Then 30% more every turn for 3 turns.'),
  ('As You Were', 'Як було', 'As You Were'),
  ('Everything goes back to its place. That includes you. You gain a shield of 10% of max HP. Takes back 1 turn, for no Sand.', 'Усе стає на свої місця. Ви теж. Ви отримуєте щит у 10% макс. ОЗ. Відмотує 1 хід, і Піску на це не йде.', 'Everything goes back to its place. That includes you. You gain a shield of 10% of max HP. Takes back 1 turn, for no Sand.'),
  ('It Was Heavier Then', 'Тоді воно було важче', 'It Was Heavier Then'),
  ('So was everything. You lift it anyway. 170% damage. +14% for each Sand you hold.', 'Тоді все було важче. А підіймати однаково треба. 170% шкоди. +14% за кожну одиницю Піску.', 'So was everything. You lift it anyway. 170% damage. +14% for each Sand you hold.'),
  ('Put It on the Bill', 'Запишіть на рахунок', 'Put It on the Bill'),
  ('The bill is somebody else''s. The handwriting is yours. 120% damage. It also borrows a turn: you act once more, and owe one turn more.', 'Рахунок чужий. Почерк ваш. 120% шкоди. А ще позичає хід: ви дієте ще раз і винні на один хід більше.', 'The bill is somebody else''s. The handwriting is yours. 120% damage. It also borrows a turn: you act once more, and owe one turn more.'),
  ('Later, Later', 'Потім, потім', 'Later, Later'),
  ('You say it to the blow. The blow has heard it before. 100% arcane damage. It lands once more 2 turns later, for 140%. The foe hits 15% softer for 2 turns.', 'Це ви кажете ударові. Він таке вже чув. 100% шкоди таємною магією. За 2 ходи влучає ще раз, на 140%. Ворог б''є на 15% слабше протягом 2 ходів.', 'You say it to the blow. The blow has heard it before. 100% arcane damage. It lands once more 2 turns later, for 140%. The foe hits 15% softer for 2 turns.'),
  ('A Spare Hour', 'Зайва година', 'A Spare Hour'),
  ('It was behind the sofa, with a spoon. You recover 12% of mana. +2 Sand.', 'Лежала за диваном, разом із ложкою. Ви відновлюєте 12% мани. +2 Піску.', 'It was behind the sofa, with a spoon. You recover 12% of mana. +2 Sand.'),
  ('Nothing Left for Tomorrow', 'На завтра нічого', 'Nothing Left for Tomorrow'),
  ('Tomorrow you will be very angry with yourself. 170% shadow damage. +35% for each turn you owe.', 'Завтра ви на себе дуже сердитиметеся. 170% шкоди темрявою. +35% за кожен хід, який ви винні.', 'Tomorrow you will be very angry with yourself. 170% shadow damage. +35% for each turn you owe.'),
  ('One Cog Left Over', 'Одна зайва шестірня', 'One Cog Left Over'),
  ('You put everything back. This one is sharp. 170% damage. Then 35% more every turn for 3 turns.', 'Ви зібрали все назад. А ця ще й гостра. 170% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'You put everything back. This one is sharp. 170% damage. Then 35% more every turn for 3 turns.'),
  ('Wound Too Tight', 'Перекручена пружина', 'Wound Too Tight'),
  ('You let go and step back. Then you step back again. 80% damage. It lands once more 2 turns later, for 220%.', 'Ви відпускаєте й відступаєте. А тоді ще трохи. 80% шкоди. За 2 ходи влучає ще раз, на 220%.', 'You let go and step back. Then you step back again. 80% damage. It lands once more 2 turns later, for 220%.'),
  ('To the Second', 'Секунда в секунду', 'To the Second'),
  ('It was going to blink. You know when. 190% arcane damage. Always a critical hit.', 'Воно збиралося кліпнути. Ви знаєте коли. 190% шкоди таємною магією. Завжди критичний удар.', 'It was going to blink. You know when. 190% arcane damage. Always a critical hit.'),
  ('The Whole Mechanism', 'Увесь механізм', 'The Whole Mechanism'),
  ('Four hundred pieces, and all of them are going the same way. 4 hits of 55% lightning. +20% for each Sand you hold.', 'Чотириста деталей, і всі летять в один бік. 4 удари по 55% блискавкою. +20% за кожну одиницю Піску.', 'Four hundred pieces, and all of them are going the same way. 4 hits of 55% lightning. +20% for each Sand you hold.'),
  ('Filed Under B', 'Підшито на літеру «Б»', 'Filed Under B'),
  ('For "beast". The drawer bites too. 170% arcane damage. The foe hits 20% softer for 3 turns.', 'Тобто «біда». Шухляда теж кусається. 170% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'For "beast". The drawer bites too. 170% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('Box Number Nine', 'Коробка номер дев''ять', 'Box Number Nine'),
  ('Last turn is in it. It is heavier than it looks. 130% damage. Then what you did last turn happens again, at 70%.', 'У ній минулий хід. Важча, ніж здається. 130% шкоди. А потім повторюється те, що ви зробили минулого ходу, на 70%.', 'Last turn is in it. It is heavier than it looks. 130% damage. Then what you did last turn happens again, at 70%.'),
  ('Fill In This Form', 'Заповніть бланк', 'Fill In This Form'),
  ('The foe has started. You gave it a very bad pen. You recover 10% of mana. Your other skills are ready 1 turn sooner. +2 Sand.', 'Ворог уже заповнює. Перо ви йому дали кепське. Ви відновлюєте 10% мани. Ваші інші вміння готові на 1 хід раніше. +2 Піску.', 'The foe has started. You gave it a very bad pen. You recover 10% of mana. Your other skills are ready 1 turn sooner. +2 Sand.'),
  ('It Is All Written Down', 'Усе записано', 'It Is All Written Down'),
  ('Every blow, with the date. You read it aloud. 180% arcane damage. Then what you did last turn happens again, at 100%.', 'Кожен удар, із датою. Ви читаєте вголос. 180% шкоди таємною магією. А потім повторюється те, що ви зробили минулого ходу, на 100%.', 'Every blow, with the date. You read it aloud. 180% arcane damage. Then what you did last turn happens again, at 100%.'),
  ('One O''Clock', 'Перша година', 'One O''Clock'),
  ('It is only one. The whole valley is awake. 170% lightning damage. Then 30% more every turn for 3 turns.', 'Усього лише перша. Уся долина на ногах. 170% шкоди блискавкою. Потім ще 30% щоходу протягом 3 ходів.', 'It is only one. The whole valley is awake. 170% lightning damage. Then 30% more every turn for 3 turns.'),
  ('Half Past', 'Пів на другу', 'Half Past'),
  ('It is a small bell. It is very near the ear. 2 hits of 95% lightning.', 'Дзвоник маленький. Зате біля самого вуха. 2 удари по 95% блискавкою.', 'It is a small bell. It is very near the ear. 2 hits of 95% lightning.'),
  ('Everybody Up', 'Усім вставати', 'Everybody Up'),
  ('It is still dark. That is not a reason. You and your party hit 18% harder for 3 turns. +1 Sand.', 'Надворі ще темно. Це не причина. Ви й ваш загін б''єте на 18% сильніше протягом 3 ходів. +1 Піску.', 'It is still dark. That is not a reason. You and your party hit 18% harder for 3 turns. +1 Sand.'),
  ('All Twelve', 'Усі дванадцять', 'All Twelve'),
  ('You have never stopped at eleven. You are afraid to find out. 5 hits of 42% lightning. The foe misses its next attack.', 'На одинадцяти ви ще не спинялися. Боязко перевіряти. 5 ударів по 42% блискавкою. Ворог пропускає наступну атаку.', 'You have never stopped at eleven. You are afraid to find out. 5 hits of 42% lightning. The foe misses its next attack.'),
  ('When It Was Still Warm', 'Коли ще було тепло', 'When It Was Still Warm'),
  ('There was a stove. Somebody had put your socks on it. You and your party heal 16% of max HP. +1 Sand.', 'Була піч. Хтось поклав на неї ваші шкарпетки. Ви й ваш загін відновлюєте 16% макс. ОЗ. +1 Піску.', 'There was a stove. Somebody had put your socks on it. You and your party heal 16% of max HP. +1 Sand.'),
  ('They Do Not Make Them Like This', 'Тепер таких не роблять', 'They Do Not Make Them Like This'),
  ('It has a proper handle, and your whole opinion behind it. 180% damage.', 'Держак справжній, а за ним уся ваша думка про сучасність. 180% шкоди.', 'It has a proper handle, and your whole opinion behind it. 180% damage.'),
  ('Old Song, Wrong Words', 'Стара пісня, інші слова', 'Old Song, Wrong Words'),
  ('It cries a little. Monsters were small once. 150% shadow damage. The foe hits 20% softer for 3 turns.', 'Воно трохи плаче. Чудовиська теж були маленькі. 150% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'It cries a little. Monsters were small once. 150% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('The Good Old Days', 'Старі добрі часи', 'The Good Old Days'),
  ('You go back for a moment. Somebody has moved the furniture. You and your party heal 12% of max HP. Takes back 2 turns, for no Sand.', 'Ви на мить вертаєтеся. Хтось пересунув меблі. Ви й ваш загін відновлюєте 12% макс. ОЗ. Відмотує 2 ходи, і Піску на це не йде.', 'You go back for a moment. Somebody has moved the furniture. You and your party heal 12% of max HP. Takes back 2 turns, for no Sand.'),
  ('A Pinch', 'Дрібка', 'A Pinch'),
  ('It is for children. You are being careful. 160% arcane damage. The foe hits 20% softer for 3 turns.', 'Це дитяча порція. Ви обережні. 160% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'It is for children. You are being careful. 160% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('Heavy Eyelids', 'Важкі повіки', 'Heavy Eyelids'),
  ('It says that it is only resting them. 160% shadow damage. The foe misses its next attack.', 'Воно каже, що просто дає їм відпочити. 160% шкоди темрявою. Ворог пропускає наступну атаку.', 'It says that it is only resting them. 160% shadow damage. The foe misses its next attack.'),
  ('The Dream About Falling', 'Сон про падіння', 'The Dream About Falling'),
  ('It is always the same cliff. You built it. 170% shadow damage. Then 35% more every turn for 3 turns.', 'Скеля завжди та сама. Її поставили ви. 170% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'It is always the same cliff. You built it. 170% shadow damage. Then 35% more every turn for 3 turns.'),
  ('The Whole Bucket', 'Усе відро', 'The Whole Bucket'),
  ('You had been saving it for a troll. 180% arcane damage. All your Sand goes into the blow: +45% for each.', 'Ви берегли його для троля. 180% шкоди таємною магією. У цей удар іде весь ваш Пісок: +45% за кожну одиницю.', 'You had been saving it for a troll. 180% arcane damage. All your Sand goes into the blow: +45% for each.'),
  ('Before Breakfast', 'Ще до сніданку', 'Before Breakfast'),
  ('Yours. It was going to have you for its own. 190% damage.', 'До вашого. Воно на сніданок планувало вас. 190% шкоди.', 'Yours. It was going to have you for its own. 190% damage.'),
  ('Up with the Sun', 'Із першим сонцем', 'Up with the Sun'),
  ('The sun is a little late. You have said so to it. 160% fire damage. Then 35% more every turn for 3 turns.', 'Сонце трохи запізнилося. Ви йому про це сказали. 160% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'The sun is a little late. You have said so to it. 160% fire damage. Then 35% more every turn for 3 turns.'),
  ('Already Done', 'Уже зроблено', 'Already Done'),
  ('You did it this morning. Nobody was up to see. You get +12% critical hit chance for 3 turns. It also borrows a turn: you act once more, and owe one turn more.', 'Ви зробили це вранці. Ніхто не бачив, бо спали. Ви отримуєте +12% до шансу критичного удару протягом 3 ходів. А ще позичає хід: ви дієте ще раз і винні на один хід більше.', 'You did it this morning. Nobody was up to see. You get +12% critical hit chance for 3 turns. It also borrows a turn: you act once more, and owe one turn more.'),
  ('The Worm', 'Черв''як', 'The Worm'),
  ('It is a very big worm. You were very early. 200% damage. Always a critical hit.', 'Черв''як величезний. Бо й година дуже рання. 200% шкоди. Завжди критичний удар.', 'It is a very big worm. You were very early. 200% damage. Always a critical hit.'),
  ('Starting on Monday', 'Із понеділка', 'Starting on Monday'),
  ('It is Wednesday. The foe relaxes. 60% arcane damage. It lands once more 3 turns later, for 240%.', 'Нині середа. Ворог розслабляється. 60% шкоди таємною магією. За 3 ходи влучає ще раз, на 240%.', 'It is Wednesday. The foe relaxes. 60% arcane damage. It lands once more 3 turns later, for 240%.'),
  ('One Small Thing First', 'Спершу одна дрібниця', 'One Small Thing First'),
  ('You sharpen a pencil. You do not own any paper. You gain a shield of 16% of max HP. +1 Sand.', 'Ви підстругуєте олівець. Паперу у вас немає. Ви отримуєте щит у 16% макс. ОЗ. +1 Піску.', 'You sharpen a pencil. You do not own any paper. You gain a shield of 16% of max HP. +1 Sand.'),
  ('Under the Rug', 'Під килим', 'Under the Rug'),
  ('There was a lot of it. The rug is moving now. 170% shadow damage. The foe hits 20% softer for 3 turns.', 'Назбиралося чимало. Килим уже ворушиться. 170% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'There was a lot of it. The rug is moving now. 170% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('All of It, the Night Before', 'Усе за одну ніч', 'All of It, the Night Before'),
  ('You had a month. You use the last eleven minutes. 160% arcane damage. All your Sand goes into the blow: +45% for each.', 'Був цілий місяць. Знадобилося одинадцять хвилин. 160% шкоди таємною магією. У цей удар іде весь ваш Пісок: +45% за кожну одиницю.', 'You had a month. You use the last eleven minutes. 160% arcane damage. All your Sand goes into the blow: +45% for each.'),
  ('On Credit', 'У кредит', 'On Credit'),
  ('You take it, you hit with it, and you ask what it costs. 150% damage. It also borrows a turn: you act once more, and owe one turn more.', 'Узяти, вдарити, а тоді спитати, скільки коштує. 150% шкоди. А ще позичає хід: ви дієте ще раз і винні на один хід більше.', 'You take it, you hit with it, and you ask what it costs. 150% damage. It also borrows a turn: you act once more, and owe one turn more.'),
  ('Small Print', 'Дрібним шрифтом', 'Small Print'),
  ('Page nine. It should have read page nine. 170% shadow damage. Then 40% more every turn for 3 turns.', 'Сторінка дев''ять. Треба було читати сторінку дев''ять. 170% шкоди темрявою. Потім ще 40% щоходу протягом 3 ходів.', 'Page nine. It should have read page nine. 170% shadow damage. Then 40% more every turn for 3 turns.'),
  ('Somebody Else''s Signature', 'Чужий підпис', 'Somebody Else''s Signature'),
  ('It says that the foe agrees to all of this. 180% shadow damage. The foe hits 20% softer for 3 turns.', 'Там сказано, що ворог на все це згоден. 180% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'It says that the foe agrees to all of this. 180% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('Bankrupt', 'Банкрутство', 'Bankrupt'),
  ('You turn out your pockets. Everything you owe falls on the foe. 180% damage. +60% for each turn you owe. Then one turn that you owe is paid off.', 'Ви вивертаєте кишені. Усе, що ви винні, падає на ворога. 180% шкоди. +60% за кожен хід, який ви винні. Потім один винний хід сплачено.', 'You turn out your pockets. Everything you owe falls on the foe. 180% damage. +60% for each turn you owe. Then one turn that you owe is paid off.'),
  ('Do You Have a Minute', 'Чи маєте хвилинку', 'Do You Have a Minute'),
  ('It had one. Now you do. 170% shadow damage. The foe misses its next attack.', 'Воно мало. Тепер маєте ви. 170% шкоди темрявою. Ворог пропускає наступну атаку.', 'It had one. Now you do. 170% shadow damage. The foe misses its next attack.'),
  ('Light Fingers', 'Легка рука', 'Light Fingers'),
  ('Out comes a purse, a watch, and most of the afternoon. 2 hits of 95%. +1 Sand.', 'Гаманець, годинник і добрий шмат пообіддя. 2 удари по 95%. +1 Піску.', 'Out comes a purse, a watch, and most of the afternoon. 2 hits of 95%. +1 Sand.'),
  ('Where Did the Day Go', 'Куди подівся день', 'Where Did the Day Go'),
  ('It was morning. The foe is almost sure of it. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.', 'Щойно був ранок. Ворог майже певен. 180% шкоди темрявою. Ворог забуває прийом, який оголосив, і цього ходу не б''є.', 'It was morning. The foe is almost sure of it. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.'),
  ('All Your Tomorrows', 'Усі ваші завтра', 'All Your Tomorrows'),
  ('They fit in one bag. You had expected more. 200% shadow damage. +30% for each Sand you hold.', 'Усі влізли в одну торбу. Ви чекали більшого. 200% шкоди темрявою. +30% за кожну одиницю Піску.', 'They fit in one bag. You had expected more. 200% shadow damage. +30% for each Sand you hold.'),
  ('In My Day', 'За моїх часів', 'In My Day'),
  ('You start to tell it. Halfway through it sits down. 170% damage. The foe hits 20% softer for 3 turns.', 'Ви починаєте розповідати. На середині воно сідає. 170% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'You start to tell it. Halfway through it sits down. 170% damage. The foe hits 20% softer for 3 turns.'),
  ('The Bad Knee', 'Хворе коліно', 'The Bad Knee'),
  ('It says that it will rain, and that a blow is coming. You defend this turn. You gain a shield of 16% of max HP. +1 Sand.', 'Воно каже, що буде дощ. І що зараз ударять. Цього ходу ви захищаєтеся. Ви отримуєте щит у 16% макс. ОЗ. +1 Піску.', 'It says that it will rain, and that a blow is coming. You defend this turn. You gain a shield of 16% of max HP. +1 Sand.'),
  ('The Walking Stick', 'Ціпок', 'The Walking Stick'),
  ('Nobody expects the walking stick. 180% damage. The foe misses its next attack.', 'Ціпка ніхто не чекає. 180% шкоди. Ворог пропускає наступну атаку.', 'Nobody expects the walking stick. 180% damage. The foe misses its next attack.'),
  ('Seen Worse', 'Бачили й гірших', 'Seen Worse'),
  ('You begin to name them. It takes a while. 200% damage. You heal 14% of max HP.', 'Ви беретеся їх перелічувати. Це надовго. 200% шкоди. Ви відновлюєте 14% макс. ОЗ.', 'You begin to name them. It takes a while. 200% damage. You heal 14% of max HP.'),
  ('Stop the Clock', 'Зупинити годинник', 'Stop the Clock'),
  ('Everybody stops. One pigeon has not been told. The foe forgets the move it has announced and does not strike this turn, and until the turn ends you hit 25% harder. It costs 4 Sand and no turn. In the ring your rival hits 40% softer in the next turn.', 'Завмирають усі. Одному голубові не сказали. Ворог забуває прийом, який оголосив, і цього ходу не б''є, а ви до кінця ходу б''єте на 25% сильніше. Коштує 4 Піску й не забирає ходу. На арені суперник наступного ходу б''є на 40% слабше.', 'Everybody stops. One pigeon has not been told. The foe forgets the move it has announced and does not strike this turn, and until the turn ends you hit 25% harder. It costs 4 Sand and no turn. In the ring your rival hits 40% softer in the next turn.'),
  ('Borrow a Turn', 'Позичити хід', 'Borrow a Turn'),
  ('It comes from a Thursday that you were not going to use. You act once more this turn, and it costs no Sand. The foe will want that turn back: 4 turns later, or sooner if you fall under half of your health. Then it strikes you once more. While you owe, you hit 8% harder for each owed turn. You can owe 2.', 'Він із четверга, який вам однаково не знадобився б. Цього ходу ви дієте ще раз, і Піску це не коштує. Ворог забере цей хід назад: за 4 ходи або раніше, якщо у вас лишиться менш ніж половина здоров''я. Тоді він ударить вас іще раз. Поки за вами борг, ви б''єте на 8% сильніше за кожен винний хід. Винні ви можете бути 2.', 'It comes from a Thursday that you were not going to use. You act once more this turn, and it costs no Sand. The foe will want that turn back: 4 turns later, or sooner if you fall under half of your health. Then it strikes you once more. While you owe, you hit 8% harder for each owed turn. You can owe 2.'),
  ('Paid in Sand', 'Сплатити піском', 'Paid in Sand'),
  ('It counts the grains. You let it. You pay off one turn that you owe, and the foe gets nothing for it. It costs 3 Sand and no turn.', 'Воно лічить піщинки. Хай лічить. Ви сплачуєте один винний хід, і ворог нічого за нього не отримує. Коштує 3 Піску й не забирає ходу.', 'It counts the grains. You let it. You pay off one turn that you owe, and the foe gets nothing for it. It costs 3 Sand and no turn.'),
  ('Remembrancer', 'Пригадувач', 'Remembrancer'),
  ('Lives in the past', 'Живе в минулому', 'Lives in the past'),
  ('You remember everything that has happened here, and you do not agree with all of it.', 'Ви пам''ятаєте все, що тут сталося. І не з усім згодні.', 'You remember everything that has happened here, and you do not agree with all of it.'),
  ('Spendthrift', 'Марнотратник', 'Spendthrift'),
  ('Lives on borrowed time', 'Живе в борг', 'Lives on borrowed time'),
  ('There is plenty of time. You know, because you have been borrowing it.', 'Часу вдосталь. Ви знаєте, бо постійно його позичаєте.', 'There is plenty of time. You know, because you have been borrowing it.'),
  ('Mainspring', 'Заводій', 'Mainspring'),
  ('You know how it works. It was working until you opened it.', 'Ви знаєте, як воно влаштоване. Поки ви його не відкрили, воно ще й ішло.', 'You know how it works. It was working until you opened it.'),
  ('Archivist', 'Архівар', 'Archivist'),
  ('Everything that has ever happened is in a box, and the box has a number.', 'Усе, що будь-коли сталося, лежить у коробці, а на коробці номер.', 'Everything that has ever happened is in a box, and the box has a number.'),
  ('Bellringer', 'Дзвонар', 'Bellringer'),
  ('You ring it every hour. Nobody has complained. You have not heard anybody at all for years.', 'Ви дзвоните щогодини. Ніхто не скаржиться. Ви вже багато років нікого не чуєте.', 'You ring it every hour. Nobody has complained. You have not heard anybody at all for years.'),
  ('Nostalgist', 'Ностальгік', 'Nostalgist'),
  ('It was better before. You were shorter, and it rained, and it was better.', 'Колись було краще. Ви були нижчі, дощило, а однаково було краще.', 'It was better before. You were shorter, and it rained, and it was better.'),
  ('Sandman', 'Сонько', 'Sandman'),
  ('A pinch for children, a handful for adults, a bucket for trolls.', 'Дітям дрібка, дорослим жменя, тролям відро.', 'A pinch for children, a handful for adults, a bucket for trolls.'),
  ('Early Bird', 'Рання Пташка', 'Early Bird'),
  ('You got here before the fight. The first half is already won.', 'Ви прийшли раніше за бій. Першу половину вже виграно.', 'You got here before the fight. The first half is already won.'),
  ('Procrastinator', 'Ледащо', 'Procrastinator'),
  ('You will get to it. It will be wonderful when you do.', 'Дійдуть руки й до цього. І тоді буде просто чудово.', 'You will get to it. It will be wonderful when you do.'),
  ('Defaulter', 'Боржник', 'Defaulter'),
  ('You will pay. Not today, not here, and not with your own money.', 'Ви заплатите. Не сьогодні, не тут і не своїми.', 'You will pay. Not today, not here, and not with your own money.'),
  ('Time Thief', 'Крадій Часу', 'Time Thief'),
  ('You only take minutes. Nobody counts the minutes.', 'Ви берете лише хвилини. Хвилин ніхто не лічить.', 'You only take minutes. Nobody counts the minutes.'),
  ('Centenarian', 'Столітник', 'Centenarian'),
  ('You have borrowed so much from your old age that it has come to see what you are doing with it.', 'Ви стільки напозичали у власної старості, що вона прийшла глянути, куди все йде.', 'You have borrowed so much from your old age that it has come to see what you are doing with it.'),
  ('Never Late', 'Ніколи не спізнюється', 'Never Late'),
  ('A Good Night''s Sleep', 'Добре виспатися', 'A Good Night''s Sleep'),
  ('Always in a Hurry', 'Вічно поспішає', 'Always in a Hurry'),
  ('Paid by the Hour', 'Погодинна оплата', 'Paid by the Hour'),
  ('Oil on the Cuffs', 'Мастило на манжетах', 'Oil on the Cuffs'),
  ('Counts Under the Breath', 'Лічить пошепки', 'Counts Under the Breath'),
  ('Dust in the Lungs', 'Пил у легенях', 'Dust in the Lungs'),
  ('Knows the Shelf', 'Знає полицю', 'Knows the Shelf'),
  ('Cotton in the Ears', 'Вата у вухах', 'Cotton in the Ears'),
  ('Arms Like Ropes', 'Руки як линви', 'Arms Like Ropes'),
  ('Keeps Every Letter', 'Береже кожен лист', 'Keeps Every Letter'),
  ('Portrait in the Hat', 'Портрет у ковпаку', 'Portrait in the Hat'),
  ('Slippers in the Fog', 'Капці в тумані', 'Slippers in the Fog'),
  ('Has Not Slept Since', 'Відтоді не спить', 'Has Not Slept Since'),
  ('Up at Four', 'На ногах о четвертій', 'Up at Four'),
  ('Cold Porridge', 'Холодна каша', 'Cold Porridge'),
  ('A Good Chair', 'Добре крісло', 'A Good Chair'),
  ('Works Best at Night', 'Найкраще працює вночі', 'Works Best at Night'),
  ('Empty Pockets', 'Порожні кишені', 'Empty Pockets'),
  ('Leaves by the Window', 'Виходить через вікно', 'Leaves by the Window'),
  ('Quiet Shoes', 'Тихі черевики', 'Quiet Shoes'),
  ('Eleven Watches', 'Одинадцять годинників', 'Eleven Watches'),
  ('A Spoon of Honey', 'Ложка меду', 'A Spoon of Honey'),
  ('Skin Like Bark', 'Шкіра як кора', 'Skin Like Bark'),
  ('Long Memory', 'Довга пам''ять', 'Long Memory'),
  ('You remember the day before the day before.', 'Ви пам''ятаєте день перед позавчорашнім.', 'You remember the day before the day before.'),
  ('Good Memory', 'Добра пам''ять', 'Good Memory'),
  ('You remember exactly where it did not hurt.', 'Ви точно пам''ятаєте, де не боліло.', 'You remember exactly where it did not hurt.'),
  ('We Have Been Here Before', 'Ми тут уже були', 'We Have Been Here Before'),
  ('Turn left. No. The other left, from last time.', 'Ліворуч. Ні. В інше ліворуч, як того разу.', 'Turn left. No. The other left, from last time.'),
  ('Stuck in One Day', 'Застрягти в одному дні', 'Stuck in One Day'),
  ('It is Tuesday. Yesterday was Tuesday too.', 'Сьогодні вівторок. І вчора був вівторок.', 'It is Tuesday. Yesterday was Tuesday too.'),
  ('Weights', 'Гирі', 'Weights'),
  ('Pendulum', 'Маятник', 'Pendulum'),
  ('Clocks Repaired', 'Полагоджені годинники', 'Clocks Repaired'),
  ('Most of them. A few now run backwards, and their owners look younger.', 'Більшість. Деякі йдуть назад, і їхні господарі помолодшали.', 'Most of them. A few now run backwards, and their owners look younger.'),
  ('It Runs by Itself', 'Іде саме', 'It Runs by Itself'),
  ('The First One You Broke', 'Перший зламаний годинник', 'The First One You Broke'),
  ('It was your grandfather''s. He pretended to be asleep.', 'Дідів. Дід удав, що спить.', 'It was your grandfather''s. He pretended to be asleep.'),
  ('Exactly Now', 'Саме зараз', 'Exactly Now'),
  ('It happens when you said it would. Nobody is more surprised than you.', 'Стається, коли ви й казали. І дивуєтеся ви найбільше.', 'It happens when you said it would. Nobody is more surprised than you.'),
  ('Carbon Copy', 'Копія', 'Carbon Copy'),
  ('Original', 'Оригінал', 'Original'),
  ('Shelves Filled', 'Заповнені полиці', 'Shelves Filled'),
  ('The last one is only for things that nobody believes.', 'Остання полиця: лише для того, у що ніхто не вірить.', 'The last one is only for things that nobody believes.'),
  ('Nothing Is Lost', 'Ніщо не губиться', 'Nothing Is Lost'),
  ('A Box with Your Name on It', 'Коробка з вашим ім''ям', 'A Box with Your Name on It'),
  ('It is taped shut. It is your tape.', 'Вона заклеєна. Вашим клеєм.', 'It is taped shut. It is your tape.'),
  ('There Is Another Shelf', 'Знайшлася ще полиця', 'There Is Another Shelf'),
  ('Behind the last one. It was full already, in your handwriting.', 'За останньою. Уже повна, і почерк ваш.', 'Behind the last one. It was full already, in your handwriting.'),
  ('Big Bell', 'Великий дзвін', 'Big Bell'),
  ('Small Bell', 'Малий дзвін', 'Small Bell'),
  ('Hours Rung', 'Відбиті години', 'Hours Rung'),
  ('You counted them once. It took an hour, and you had to ring that one too.', 'Якось ви їх полічили. Пішла година, і її теж довелося відбити.', 'You counted them once. It took an hour, and you had to ring that one too.'),
  ('The Whole Town Knows', 'Знає все місто', 'The Whole Town Knows'),
  ('Crack in the Bell', 'Тріщина у дзвоні', 'Crack in the Bell'),
  ('It sounds worse now. It sounds like you.', 'Звучить гірше. Зате схоже на вас.', 'It sounds worse now. It sounds like you.'),
  ('Thirteen', 'Тринадцята', 'Thirteen'),
  ('Nobody else heard it. You rang it.', 'Більше ніхто не чув. А дзвонили ж ви.', 'Nobody else heard it. You rang it.'),
  ('Fresh Bread', 'Свіжий хліб', 'Fresh Bread'),
  ('Old Coat', 'Старе пальто', 'Old Coat'),
  ('Summers You Remember', 'Літа, які ви пам''ятаєте', 'Summers You Remember'),
  ('All of them were sunny. You have not checked.', 'Усі були сонячні. Ви не перевіряли.', 'All of them were sunny. You have not checked.'),
  ('Once More from the Start', 'Ще раз від початку', 'Once More from the Start'),
  ('The House Is Still There', 'Хата ще стоїть', 'The House Is Still There'),
  ('Somebody else lives in it. They have kept the apple tree.', 'Живуть у ній інші. Яблуню не зрубали.', 'Somebody else lives in it. They have kept the apple tree.'),
  ('It Was Never Like That', 'Такого ніколи не було', 'It Was Never Like That'),
  ('You remember it anyway, and everybody feels better.', 'А ви все одно пам''ятаєте, і всім легшає.', 'You remember it anyway, and everybody feels better.'),
  ('Soft Sand', 'М''який пісок', 'Soft Sand'),
  ('Coarse Sand', 'Грубий пісок', 'Coarse Sand'),
  ('Lullabies', 'Колискові', 'Lullabies'),
  ('You know eleven. All of them have worked on you.', 'Ви знаєте одинадцять. На вас подіяли всі.', 'You know eleven. All of them have worked on you.'),
  ('Everybody Sleeps', 'Усі сплять', 'Everybody Sleeps'),
  ('A Dream You Did Not Send', 'Сон, якого ви не слали', 'A Dream You Did Not Send'),
  ('It was about you. You have not asked what happened in it.', 'Він був про вас. Чим скінчилося, ви не питали.', 'It was about you. You have not asked what happened in it.'),
  ('Good Night', 'На добраніч', 'Good Night'),
  ('You say it to everybody. It is not a threat. It is information.', 'Ви кажете це всім. Це не погроза. Це довідка.', 'You say it to everybody. It is not a threat. It is information.'),
  ('Good Credit', 'Добра слава', 'Good Credit'),
  ('They have never met you, and they trust you.', 'Вас ніколи не бачили, тому й довіряють.', 'They have never met you, and they trust you.'),
  ('Good Excuse', 'Добра відмовка', 'Good Excuse'),
  ('There was a goose. It is a long story.', 'Там була гуска. Довго розповідати.', 'There was a goose. It is a long story.'),
  ('Two Birds, One Morning', 'Двох зайців до обіду', 'Two Birds, One Morning'),
  ('The birds have complained.', 'Зайці скаржаться.', 'The birds have complained.'),
  ('Up to the Ears', 'По самі вуха', 'Up to the Ears'),
  ('You can still hear. That is the worst part.', 'Чути ще чути. Це й найгірше.', 'You can still hear. That is the worst part.'),
  ('Running Start', 'Із розбігу', 'Running Start'),
  ('Fresh Air', 'Свіже повітря', 'Fresh Air'),
  ('Sunrises Seen', 'Зустрінуті світанки', 'Sunrises Seen'),
  ('They are all the same. You would not miss one.', 'Усі однакові. Жодного б не пропустити.', 'They are all the same. You would not miss one.'),
  ('Finished by Noon', 'До обіду все', 'Finished by Noon'),
  ('Nobody to Talk To', 'Нема з ким поговорити', 'Nobody to Talk To'),
  ('It is four in the morning. The bread is good, though.', 'Четверта ранку. Зате хліб свіжий.', 'It is four in the morning. The bread is good, though.'),
  ('Yesterday Would Have Been Better', 'Краще б учора', 'Yesterday Would Have Been Better'),
  ('You were ready yesterday. Nobody asked.', 'Ви були готові ще вчора. Ніхто не питав.', 'You were ready yesterday. Nobody asked.'),
  ('Tomorrow', 'Завтра', 'Tomorrow'),
  ('Next Week', 'За тиждень', 'Next Week'),
  ('Lists Never Finished', 'Недописані списки', 'Lists Never Finished'),
  ('Number one on all of them is "write a list".', 'Перший пункт у кожному: «скласти список».', 'Number one on all of them is "write a list".'),
  ('There Is Still Time', 'Ще є час', 'There Is Still Time'),
  ('The Thing from March', 'Та справа з березня', 'The Thing from March'),
  ('You still have not done it. It has stopped asking.', 'Вона досі не зроблена. І вже не нагадує.', 'You still have not done it. It has stopped asking.'),
  ('Just in Time', 'Останньої миті', 'Just in Time'),
  ('It would have been a very good plan, if it had been a plan.', 'Чудовий був би план, якби це був план.', 'It would have been a very good plan, if it had been a plan.'),
  ('Another Loan', 'Ще одна позика', 'Another Loan'),
  ('Low Interest', 'Низький відсоток', 'Low Interest'),
  ('Letters Unopened', 'Нерозкриті листи', 'Letters Unopened'),
  ('They make a good pillow. The red ones are softer.', 'З них вийшла добра подушка. Червоні м''якші.', 'They make a good pillow. The red ones are softer.'),
  ('Come Back Tomorrow', 'Приходьте завтра', 'Come Back Tomorrow'),
  ('Behind the Curtain', 'За шторою', 'Behind the Curtain'),
  ('They knock. You breathe very quietly.', 'Стукають. Ви дихаєте дуже тихо.', 'They knock. You breathe very quietly.'),
  ('Nobody Can Find You', 'Вас ніде немає', 'Nobody Can Find You'),
  ('They found your hat. They took the hat.', 'Знайшли ваш ковпак. Забрали ковпак.', 'They found your hat. They took the hat.'),
  ('Pocket', 'Кишеня', 'Pocket'),
  ('Sleeve', 'Рукав', 'Sleeve'),
  ('Minutes Taken', 'Украдені хвилини', 'Minutes Taken'),
  ('It comes to nine years. You do not know where to put them.', 'Разом дев''ять років. Куди їх подіти, ви не знаєте.', 'It comes to nine years. You do not know where to put them.'),
  ('It Never Happened', 'Цього не було', 'It Never Happened'),
  ('One Honest Hour', 'Одна чесна година', 'One Honest Hour'),
  ('You bought it once, for money. You still do not dare to use it.', 'Якось ви її купили, за гроші. Витратити досі рука не підіймається.', 'You bought it once, for money. You still do not dare to use it.'),
  ('Nothing Was Found', 'Нічого не знайшли', 'Nothing Was Found'),
  ('They searched you for an hour. You kept the hour.', 'Вас обшукували годину. Годину ви залишили собі.', 'They searched you for an hour. You kept the hour.'),
  ('Good Bones', 'Міцні кістки', 'Good Bones'),
  ('Good Teeth', 'Міцні зуби', 'Good Teeth'),
  ('Birthdays', 'Дні народження', 'Birthdays'),
  ('There is no more room on the cake.', 'На торті вже немає місця.', 'There is no more room on the cake.'),
  ('Not Today Either', 'І сьогодні теж ні', 'Not Today Either'),
  ('Your Old Age Is Visiting', 'У гостях ваша старість', 'Your Old Age Is Visiting'),
  ('It has brought soup, and it likes your chair.', 'Принесла юшку. І їй подобається ваше крісло.', 'It has brought soup, and it likes your chair.'),
  ('A Hundred and One', 'Сто один', 'A Hundred and One'),
  ('Death came last year. You were out.', 'Торік приходила смерть. Вас не було вдома.', 'Death came last year. You were out.'),
  ('A Moment Ago', 'Мить тому', 'A Moment Ago'),
  ('You recover 7% of your health and strike back for 50% of your attack.', 'Ви відновлюєте 7% здоров''я й б''єте у відповідь на 50% вашої атаки.', 'You recover 7% of your health and strike back for 50% of your attack.'),
  ('It hurts. Then that was a moment ago, and it does not.', 'Болить. А потім це вже було мить тому, і не болить.', 'It hurts. Then that was a moment ago, and it does not.'),
  ('Too Early', 'Зарано', 'Too Early'),
  ('The blow is halved, the foe is left Chilled and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Обмороження», а ви відновлюєте 6% мани.', 'The blow is halved, the foe is left Chilled and you recover 6% of your mana.'),
  ('The blow lands where somebody is going to stand in a moment.', 'Удар влучає туди, де за мить хтось стоятиме.', 'The blow lands where somebody is going to stand in a moment.'),
  ('Eleven Seconds Earlier', 'Одинадцятьма секундами раніше', 'Eleven Seconds Earlier'),
  ('Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'Раз на бій: ви лишаєтеся живі з 12% здоров''я, і здіймається щит у 22%.', 'Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.'),
  ('No. Once more, from there.', 'Ні. Ще раз, отой шматок.', 'No. Once more, from there.'),
  ('Keeping a Diary', 'Вести щоденник', 'Keeping a Diary'),
  ('Remembrancer only. Stronger skills.', 'Лише для Пригадувача. Сильніші вміння.', 'Remembrancer only. Stronger skills.'),
  ('Counting Other People''s Hours', 'Лічити чужі години', 'Counting Other People''s Hours'),
  ('Spendthrift only. More attack.', 'Лише для Марнотратника. Більше атаки.', 'Spendthrift only. More attack.'),
  ('Study: Never Late', 'Вивчення: Ніколи не спізнюється', 'Study: Never Late'),
  ('The bonuses of the Never Late mastery grow while you wear it.', 'Бонуси майстерності «Ніколи не спізнюється» зростають, поки ви її носите.', 'The bonuses of the Never Late mastery grow while you wear it.'),
  ('Study: A Good Night''s Sleep', 'Вивчення: Добре виспатися', 'Study: A Good Night''s Sleep'),
  ('The bonuses of the A Good Night''s Sleep mastery grow while you wear it.', 'Бонуси майстерності «Добре виспатися» зростають, поки ви її носите.', 'The bonuses of the A Good Night''s Sleep mastery grow while you wear it.'),
  ('Study: Always in a Hurry', 'Вивчення: Вічно поспішає', 'Study: Always in a Hurry'),
  ('The bonuses of the Always in a Hurry mastery grow while you wear it.', 'Бонуси майстерності «Вічно поспішає» зростають, поки ви її носите.', 'The bonuses of the Always in a Hurry mastery grow while you wear it.'),
  ('Study: Paid by the Hour', 'Вивчення: Погодинна оплата', 'Study: Paid by the Hour'),
  ('The bonuses of the Paid by the Hour mastery grow while you wear it.', 'Бонуси майстерності «Погодинна оплата» зростають, поки ви її носите.', 'The bonuses of the Paid by the Hour mastery grow while you wear it.'),
  ('Waits by the Door', 'Чекає під дверима', 'Waits by the Door'),
  ('Knows When Dinner Is', 'Знає, коли вечеря', 'Knows When Dinner Is'),
  ('Wakes You at Six', 'Будить о шостій', 'Wakes You at Six'),
  ('Sleeps on Your Feet', 'Спить у вас на ногах', 'Sleeps on Your Feet'),
  ('Every Quarter of an Hour', 'Щочверть години', 'Every Quarter of an Hour'),
  ('Brings It Back', 'Приносить назад', 'Brings It Back'),
  ('Skill, every 5 turns: brings back what you have lost and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить те, що ви загубили, і зцілює вас на 10%.', 'Skill, every 5 turns: brings back what you have lost and heals you for 10%.'),
  ('Still Remembers the Puppy Days', 'Пам''ятає себе малям', 'Still Remembers the Puppy Days'),
  ('Eats Tomorrow''s Dinner', 'З''їдає завтрашню вечерю', 'Eats Tomorrow''s Dinner'),
  ('Gone Before You Call', 'Біжить, поки не кликали', 'Gone Before You Call'),
  ('Two Breakfasts', 'Два сніданки', 'Two Breakfasts'),
  ('Has Your Other Slipper', 'Має ваш другий капець', 'Has Your Other Slipper'),
  ('At the Last Moment', 'В останню мить', 'At the Last Moment'),
  ('Was There Already', 'Уже було там', 'Was There Already'),
  ('Skill, every 5 turns: gets there first and bites for 200% damage.', 'Уміння, кожні 5 ходів: устигає першим і кусає на 200% шкоди.', 'Skill, every 5 turns: gets there first and bites for 200% damage.'),
  ('Old for Its Age', 'Не по роках доросле', 'Old for Its Age'),
  ('Escaped Cuckoo', 'Зозуля-втікачка', 'Escaped Cuckoo'),
  ('Left her clock eleven years ago and has not been on time since. She has never been happier.', 'Одинадцять років тому вилетіла з годинника й відтоді жодного разу не була вчасно. Щасливішою вона ще не була.', 'Left her clock eleven years ago and has not been on time since. She has never been happier.'),
  ('Hourkeeper trainer', 'Наставник хранителів часу', 'Hourkeeper trainer'),
  ('Forty clocks and one chair. The clocks disagree. The chair is hers.', 'Сорок годинників і одне крісло. Годинники між собою не згодні. Крісло її.', 'Forty clocks and one chair. The clocks disagree. The chair is hers.'),
  ('Something in the Works', 'Щось у механізмі', 'Something in the Works'),
  ('You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.', 'Ви рано. Або я пізно. Я Оттилія Пізня, тож зазвичай друге. Сідайте. Не туди, там четвер. Я тут наглядаю за годинами. Люди їх розкидають де попало, а хтось мусить підмітати. У великий годинник залізли жуки, і тепер у кожному дні два обіди. Я не проти, а от пекар проти. Приберіть чотирьох. І поки працюєте, слухайте. Якщо почуєте ту саму мить удруге й захочете цього разу зробити краще, повертайтеся. А якщо хочете, щоб усе швидше скінчилося, то Рейнджери йдуть додому о п''ятій.', 'You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.'),
  ('Clock Hand', 'Годинникова стрілка', 'Clock Hand'),
  ('Two-handed: the long hand of a tower clock, sharpened at the end where the minutes are. It hits with your Intellect and strikes twice in 4% of blows. Reach 2.', 'Дворучна: довга стрілка баштового годинника, нагострена з того кінця, де хвилини. Б''є вашим Інтелектом і в 4% ударів б''є двічі. Досяжність 2.', 'Two-handed: the long hand of a tower clock, sharpened at the end where the minutes are. It hits with your Intellect and strikes twice in 4% of blows. Reach 2.'),
  ('Clock hands', 'Годинникові стрілки', 'Clock hands'),
  ('Clock hands, for the Hourkeeper.', 'Годинникові стрілки, для Хранителя часу.', 'Clock hands, for the Hourkeeper.'),
  ('Village Clock Hand', 'Сільська годинникова стрілка', 'Village Clock Hand'),
  ('Chapel Clock Hand', 'Каплична годинникова стрілка', 'Chapel Clock Hand'),
  ('Station Clock Hand', 'Поштова годинникова стрілка', 'Station Clock Hand'),
  ('Tower Clock Hand', 'Баштова годинникова стрілка', 'Tower Clock Hand'),
  ('Guild Clock Hand', 'Цехова годинникова стрілка', 'Guild Clock Hand'),
  ('Cathedral Clock Hand', 'Соборна годинникова стрілка', 'Cathedral Clock Hand'),
  ('Royal Clock Hand', 'Королівська годинникова стрілка', 'Royal Clock Hand'),
  ('Moonlit Clock Hand', 'Місячна годинникова стрілка', 'Moonlit Clock Hand'),
  ('Endless Clock Hand', 'Нескінченна годинникова стрілка', 'Endless Clock Hand'),
  ('Last Hour Clock Hand', 'Остання годинникова стрілка', 'Last Hour Clock Hand'),
  ('You were asleep a moment ago. You could be again.', 'Мить тому ви ще спали. І можете знову.', 'You were asleep a moment ago. You could be again.'),
  ('Linen Nightcap', 'Лляний нічний ковпак', 'Linen Nightcap'),
  ('Flannel Nightcap', 'Фланелевий нічний ковпак', 'Flannel Nightcap'),
  ('Woollen Nightcap', 'Вовняний нічний ковпак', 'Woollen Nightcap'),
  ('Knitted Nightcap', 'В''язаний нічний ковпак', 'Knitted Nightcap'),
  ('Quilted Nightcap', 'Стьобаний нічний ковпак', 'Quilted Nightcap'),
  ('Velvet Nightcap', 'Оксамитовий нічний ковпак', 'Velvet Nightcap'),
  ('Silken Nightcap', 'Шовковий нічний ковпак', 'Silken Nightcap'),
  ('Starry Nightcap', 'Зоряний нічний ковпак', 'Starry Nightcap'),
  ('Dreamer''s Nightcap', 'Сновидний нічний ковпак', 'Dreamer''s Nightcap'),
  ('Eternal Nightcap', 'Вічний нічний ковпак', 'Eternal Nightcap'),
  ('Hand of a Kitchen Clock', 'Стрілка кухонного годинника', 'Hand of a Kitchen Clock'),
  ('In the kitchen it is always ten past four now.', 'На кухні тепер завжди десять по четвертій.', 'In the kitchen it is always ten past four now.'),
  ('Ten Past Four', 'Десять по четвертій', 'Ten Past Four'),
  ('It will not point at anything else.', 'Ні на що інше вона не вказує.', 'It will not point at anything else.'),
  ('The Miller''s Lunch', 'Обід мельника', 'The Miller''s Lunch'),
  ('It stops at noon and will not go on until somebody eats.', 'Опівдні спиняється й не рушає, доки хтось не поїсть.', 'It stops at noon and will not go on until somebody eats.'),
  ('Slow by a Week', 'Відстає на тиждень', 'Slow by a Week'),
  ('You always know what is going to happen. It already has.', 'Ви завжди знаєте, що буде. Бо воно вже було.', 'You always know what is going to happen. It already has.'),
  ('Somebody Else''s Minute', 'Чужа хвилина', 'Somebody Else''s Minute'),
  ('It is warm, as if they had only just put it down.', 'Тепла, наче її щойно поклали.', 'It is warm, as if they had only just put it down.'),
  ('Rusted at Noon', 'Заржавіла опівдні', 'Rusted at Noon'),
  ('It was a sunny day. That is what everybody says about it.', 'День був сонячний. Так про нього всі й кажуть.', 'It was a sunny day. That is what everybody says about it.'),
  ('The Hour Between', 'Година між годинами', 'The Hour Between'),
  ('It comes after twelve and before one, and it is longer than both.', 'Вона після дванадцятої й перед першою, і довша за обидві.', 'It comes after twelve and before one, and it is longer than both.'),
  ('The Night Watchman''s Regret', 'Жаль нічного сторожа', 'The Night Watchman''s Regret'),
  ('He looked away for a minute. This one.', 'Він відвернувся на хвилину. На оцю.', 'He looked away for a minute. This one.'),
  ('Struck by Lightning Twice', 'Двічі влучила блискавка', 'Struck by Lightning Twice'),
  ('The second time it was waiting.', 'Другого разу вона вже чекала.', 'The second time it was waiting.'),
  ('Three Summers Ago', 'Три літа тому', 'Three Summers Ago'),
  ('If you hold it up to the light, somebody is laughing.', 'Якщо піднести до світла, хтось там сміється.', 'If you hold it up to the light, somebody is laughing.'),
  ('Deadline', 'Крайній строк', 'Deadline'),
  ('It moves faster when you look at it.', 'Коли на неї дивишся, вона йде швидше.', 'It moves faster when you look at it.'),
  ('What Time Forgot', 'Що забув час', 'What Time Forgot'),
  ('It is not sorry.', 'І він не шкодує.', 'It is not sorry.'),
  ('The Last Minute', 'Остання хвилина', 'The Last Minute'),
  ('Everything has always been done in it.', 'У неї завжди все й устигали.', 'Everything has always been done in it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
