-- v0.35.6 "The Augur": the fifteenth class.
--   hand      the skills an Augur carries are a deck. Three of them are in the hand, the others wait. A card that has been played goes to the discard and can come
--             back two turns later; at the start of a turn the hand is full again. A thin deck (under five cards) is filled up with the Fool and the Full Cup.
--   omens     once a turn, for no turn: a card from the hand is laid face down, with a guess: what the foe will do this turn, in the next one or in the one after it
--             (it strikes, it makes a special move, it does nothing). Just before the foe acts, a guess that is right strikes with the card, the harder the
--             further ahead and the bolder it was. A wrong one is worth nothing.
--   Certainty 0 to 5. One more for every omen that comes true, one less for every one that does not. Each makes every blow stronger.
--   subclass  Doomreader: each Certainty counts for more. It Is Written: all omens that wait come true at once. Fatebinder: every third card that is played closes a row,
--             and the row pays by its suits (a pair, all alike, all different); omens that fail come back to the hand; Double or Nothing; Another Three.
-- New keys in skills.fx: sure: n, draw: n, omen: x, dice: [a, b], await: x, plain: 1; for the three skills at hand: written: 1, toss: 1, redeal: 1.
-- New keys on the mechanic (h_state.cm): n (Certainty), dk (the deck: ids), hd (the hand: ids), dc (the discard: [{s, t: the turn it may come back}]), dx (cards more at the
--   next draw), aw (omens: [{s, w: a/s/n, l: turns of the foe left, m, h, d, a, dt, cr, to: the rival's number in the ring}]), ot (the turn of the last omen), rw (the
--   suits of the row), rf (what a row has paid and no blow has used yet), fl (the coin: 2 or 0, until the turn ends). In the ring: f.oj (the round in which what this
--   fighter does was last looked at), state.aw (somebody has laid an omen in this fight).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/augur.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A fifteenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''hourkeeper''::text%' and pg_get_constraintdef(oid) not like '%''augur''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''hourkeeper''::text', '''hourkeeper''::text, ''augur''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', '''stop'', ''repay'', ''recall'']', '''stop'', ''repay'', ''recall'', ''redeal'']');
select pg_temp.patch('public.skill_tags(public.skills)', '''lend'', ''credit'', ''settle'']', '''lend'', ''credit'', ''settle'', ''written'', ''toss'', ''sure'']');
select pg_temp.patch('public.skill_tags(public.skills)', '(select r.class from public.class_roles r where r.id = s.role)) = ''ranger''', '(select r.class from public.class_roles r where r.id = s.role)) in (''ranger'', ''augur'')');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('doomreader', 'augur', 'Doomreader', 'Always expects the worst', 'It will end badly. You say so every time, and one day all of it will be true.', '{"dmg_pct":0.05,"crit":0.03,"mregen":0.01}', 29),
('fatebinder', 'augur', 'Fatebinder', 'Leaves nothing to chance', 'Luck comes with practice. Yours comes out of your sleeve.', '{"dmg_pct":0.05,"hp_pct":0.04,"dodge":0.02}', 30)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('nightreader', 'augur', 'Nightreader', 'You read by the light of things that should not glow.', 1, 'doomreader'),
('stargazer', 'augur', 'Stargazer', 'The stars are far away and they do not care. You take it personally.', 2, 'doomreader'),
('bonecaster', 'augur', 'Bonecaster', 'You ask the bones. They used to belong to somebody who knew.', 3, 'doomreader'),
('doomsayer', 'augur', 'Doomsayer', 'You shout it in the market every morning. Today they are listening.', 4, 'doomreader'),
('hexturner', 'augur', 'Hexturner', 'You turn bad luck away. It goes to the neighbours.', 5, 'doomreader'),
('gambler', 'augur', 'Gambler', 'You can stop whenever you want. You have never wanted to.', 1, 'fatebinder'),
('croupier', 'augur', 'Croupier', 'Place your bets. You take yours back while nobody is looking.', 2, 'fatebinder'),
('highroller', 'augur', 'High Roller', 'You sit only at tables where the chairs are nailed down.', 3, 'fatebinder'),
('trickhand', 'augur', 'Trickhand', 'Your right hand does not know what the left one is doing. It has been told not to ask.', 4, 'fatebinder'),
('weirdkeeper', 'augur', 'Weirdkeeper', 'Three old women spin the thread. You hold the ball of wool.', 5, 'fatebinder')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (63)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('cut_the_deck', 'augur', 'Cut the Deck', 'You cut the deck. The foe was standing behind it. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('two_of_blades', 'augur', 'Two of Blades', 'There are two of them. It says so on the card. 2 hits of 85%.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 0.85, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('a_good_feeling_about_this', 'augur', 'A Good Feeling About This', 'You get it about twice a year. Once it was only the soup. You hit 18% harder for 3 turns. +1 Certainty.', 10, 6, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'atk', 0.18, 3, null, '{"sure":1}'),
('reading_the_tea_leaves', 'augur', 'Reading the Tea Leaves', 'First you have to drink the tea. That is the part that works. You heal 18% of max HP. +1 Certainty.', 15, 6, 15, 'class', null, 'support', 24, 1142, false, 0, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"sure":1}'),
('you_will_meet_a_stranger', 'augur', 'You Will Meet a Stranger', 'Tall and dark, and coming from the left. 150% arcane damage. The foe hits 20% softer for 3 turns.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_hanged_man', 'augur', 'The Hanged Man', 'He says that the view is better from there. 130% shadow damage. Then 35% more every turn for 3 turns.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('i_told_you_so', 'augur', 'I Told You So', 'You did not. But you were just about to. 160% arcane damage. +14% for each Certainty you hold.', 38, 9, 38, 'class', null, 'physical', 45, 5055, true, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"held":0.14}'),
('the_tower', 'augur', 'The Tower', 'Somebody always lives on the top floor. 190% lightning damage. The foe misses its next attack.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 1.9, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('pick_a_card', 'augur', 'Pick a Card', 'Any card. Not that one. 190% arcane damage. The dice decide how much of it: from 60% to 190%.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"dice":[0.6,1.9]}'),
('the_world', 'augur', 'The World', 'The last card in the deck. It is larger than it looks. 200% arcane damage. All your Certainty goes into the blow: +35% for each.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"pour":0.35}'),
('it_gets_worse', 'augur', 'It Gets Worse', 'You do not say what. You only nod. 160% shadow damage. Then 30% more every turn for 3 turns.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'doomreader', '{}'),
('the_bad_news_first', 'augur', 'The Bad News First', 'There is no good news. It is only a manner of speaking. 140% arcane damage. As an omen it hits 35% harder.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'doomreader', '{"omen":0.35}'),
('cold_reading', 'augur', 'Cold Reading', 'You have suffered a loss. No? Then you will. 150% frost damage. The foe hits 20% softer for 3 turns.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, 'doomreader', '{}'),
('mark_my_words', 'augur', 'Mark My Words', 'The foe does. They are heavy words. 130% arcane damage. The foe takes 12% more damage for 3 turns. +1 Certainty.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'doomreader', '{"mark":[0.12,3],"sure":1}'),
('up_the_sleeve', 'augur', 'Up the Sleeve', 'You have four aces. Then you have four more. 140% damage. You draw one more card at once.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'fatebinder', '{"draw":1}'),
('one_for_you_one_for_me', 'augur', 'One for You, One for Me', 'And one in the eye. 3 hits of 55%.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 0.55, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'fatebinder', '{}'),
('a_lucky_coin', 'augur', 'A Lucky Coin', 'It has stopped three arrows. It has never bought anything. You gain a shield of 12% of max HP. +1 Certainty.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.12, 1, 'arcane', null, false, null, 0, 0, 'fatebinder', '{"sure":1}'),
('the_wheel_turns', 'augur', 'The Wheel Turns', 'It lands on red. So does the foe. 170% lightning damage. The dice decide how much of it: from 60% to 170%. Then 30% more every turn for 3 turns.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, 'fatebinder', '{"dice":[0.6,1.7]}'),
('the_moon_upside_down', null, 'The Moon, Upside Down', 'Whatever was in it falls out. 160% shadow damage. You drain 25% of the damage as HP.', 20, 5, 120, 'subclass', 'nightreader', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('a_page_in_the_dark', null, 'A Page in the Dark', 'You cannot read it. It is reading you. 140% shadow damage. Then 40% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'nightreader', 'physical', 34, 2755, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('somebody_is_standing_there', null, 'Somebody Is Standing There', 'Behind the foe. No, it has moved. 180% shadow damage. The foe hits 25% softer for 3 turns.', 33, 7, 133, 'subclass', 'nightreader', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('everybody_dreams_of_it', null, 'Everybody Dreams of It', 'Tonight it is awake. 210% shadow damage. +35% for each omen that waits.', 40, 9, 140, 'subclass', 'nightreader', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"await":0.35}'),
('make_a_wish', null, 'Make a Wish', 'Quickly. And lower your head. 150% arcane damage. As an omen it hits 50% harder.', 20, 5, 120, 'subclass', 'stargazer', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"omen":0.5}'),
('mercury_again', null, 'Mercury Again', 'It is always Mercury. 150% lightning damage. Then 30% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'stargazer', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('nine_planets_in_a_row', null, 'Nine Planets in a Row', 'There are eight. The ninth is new. 4 hits of 50% arcane.', 33, 7, 133, 'subclass', 'stargazer', 'physical', 46, 4034, false, 0.5, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('somebody_put_out_the_sun', null, 'Somebody Put Out the Sun', 'It will be back. It has always come back. 200% fire damage. The foe misses its next attack.', 40, 9, 140, 'subclass', 'stargazer', 'physical', 65, 5488, true, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{}'),
('throw_a_six', null, 'Throw a Six', 'It has six sides. You have never seen the fifth. 170% damage. The dice decide how much of it: from 60% to 180%.', 20, 5, 120, 'subclass', 'bonecaster', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"dice":[0.6,1.8]}'),
('knuckle_by_knuckle', null, 'Knuckle by Knuckle', 'Three of them are yours. Were yours. 3 hits of 60%.', 26, 6, 126, 'subclass', 'bonecaster', 'physical', 34, 2755, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('it_says_no', null, 'It Says No', 'You had not asked it anything yet. 160% shadow damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'bonecaster', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('the_long_bone', null, 'The Long Bone', 'It has never been wrong. It has never been polite either. 200% damage. Then 35% more every turn for 3 turns.', 40, 9, 140, 'subclass', 'bonecaster', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('the_end_is_near', null, 'The End Is Near', 'About six steps. 150% fire damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'doomsayer', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('say_it_louder', null, 'Say It Louder', 'The ones at the back have not heard that they are doomed. You hit 20% harder for 3 turns. +2 Certainty.', 26, 6, 126, 'subclass', 'doomsayer', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.2, 3, null, '{"sure":2}'),
('it_was_in_small_print', null, 'It Was in Small Print', 'At the bottom, under the part about the refund. 170% fire damage. +15% for each Certainty you hold.', 33, 7, 133, 'subclass', 'doomsayer', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"held":0.15}'),
('today_then', null, 'Today, Then', 'You kept moving the date. That is over now. 200% fire damage. All your Certainty goes into the blow: +40% for each.', 40, 9, 140, 'subclass', 'doomsayer', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"pour":0.4}'),
('salt_over_the_shoulder', null, 'Salt over the Shoulder', 'The left one. Somebody is standing there. 150% damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'hexturner', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('knock_on_wood', null, 'Knock on Wood', 'You knock. Something in there knocks back. You defend this turn. You gain a shield of 16% of max HP. +1 Certainty.', 26, 6, 126, 'subclass', 'hexturner', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.16, 1, 'physical', null, false, null, 0, 0, null, '{"sure":1}'),
('twice_that_to_you', null, 'Twice That to You', 'You say it kindly. That is what makes it work. 170% shadow damage. You drain 20% of the damage as HP.', 33, 7, 133, 'subclass', 'hexturner', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('return_to_sender', null, 'Return to Sender', 'It had the wrong address. It has the right one now. 190% arcane damage. The foe misses its next attack. You heal 8% of max HP.', 40, 9, 140, 'subclass', 'hexturner', 'physical', 65, 5488, true, 1.9, 1, false, true, 0.08, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('all_in', null, 'All In', 'The horse, the house and the other horse. 180% damage. The dice decide how much of it: from 50% to 190%.', 20, 5, 120, 'subclass', 'gambler', 'physical', 22, 1810, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"dice":[0.5,1.9]}'),
('the_last_coin', null, 'The Last Coin', 'It is the fourth last coin this week. 160% damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'gambler', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('lucky_socks', null, 'Lucky Socks', 'They have never been washed. It would be a risk. You heal 12% of max HP. +2 Certainty.', 33, 7, 133, 'subclass', 'gambler', 'support', 46, 4034, false, 0, 1, false, false, 0.12, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"sure":2}'),
('do_not_count_it_yet', null, 'Do Not Count It Yet', 'Not at the table. Not at home either. 200% shadow damage. Then 35% more every turn for 3 turns.', 40, 9, 140, 'subclass', 'gambler', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('cards_on_the_table', null, 'Cards on the Table', 'All of them, and quickly, and one after another. 3 hits of 60%.', 20, 5, 120, 'subclass', 'croupier', 'physical', 22, 1810, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('a_new_deck', null, 'A New Deck', 'You break the seal. You had closed it yourself. You recover 12% of mana. You draw 2 more cards at once.', 26, 6, 126, 'subclass', 'croupier', 'support', 34, 2755, false, 0, 1, false, false, 0, 0.12, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"draw":2}'),
('burn_a_card', null, 'Burn a Card', 'It is a rule of the game. Nobody said whose card. 160% fire damage. Then 35% more every turn for 3 turns. You draw one more card at once.', 33, 7, 133, 'subclass', 'croupier', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"draw":1}'),
('no_more_bets', null, 'No More Bets', 'Hands off the table. That one was a hand. 190% arcane damage. The foe misses its next attack.', 40, 9, 140, 'subclass', 'croupier', 'physical', 65, 5488, true, 1.9, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('raise', null, 'Raise', 'You raise it over your head first. 170% damage. +12% for each Certainty you hold.', 20, 5, 120, 'subclass', 'highroller', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"held":0.12}'),
('and_raise_again', null, 'And Raise Again', 'Nobody asked you to. That is why it hurts. 150% lightning damage. Then 30% more every turn for 3 turns. +1 Certainty.', 26, 6, 126, 'subclass', 'highroller', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{"sure":1}'),
('look_at_these_cuffs', null, 'Look at These Cuffs', 'While they are looking, there is nothing in them. You get +15% critical hit chance for 3 turns. +1 Certainty.', 33, 7, 133, 'subclass', 'highroller', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.15, 3, null, '{"sure":1}'),
('everything_on_black', null, 'Everything on Black', 'Then you paint the wheel. 210% shadow damage. All your Certainty goes into the blow: +38% for each.', 40, 9, 140, 'subclass', 'highroller', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"pour":0.38}'),
('the_fifth_ace', null, 'The Fifth Ace', 'There are four in a deck. Everybody is too polite to say it. 150% damage. Always a critical hit.', 20, 5, 120, 'subclass', 'trickhand', 'physical', 22, 1810, false, 1.5, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('marked_cards', null, 'Marked Cards', 'Now the foe is marked too. 140% damage. The foe takes 12% more damage for 3 turns. You draw one more card at once.', 26, 6, 126, 'subclass', 'trickhand', 'physical', 34, 2755, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"mark":[0.12,3],"draw":1}'),
('is_that_a_bird', null, 'Is That a Bird', 'It looks up. They always look up. 160% arcane damage. The foe hits 25% softer for 3 turns.', 33, 7, 133, 'subclass', 'trickhand', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('beneath_the_tablecloth', null, 'Beneath the Tablecloth', 'That is where the game is really played. 200% damage. Then 35% more every turn for 3 turns.', 40, 9, 140, 'subclass', 'trickhand', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('a_knot_in_the_thread', null, 'A Knot in the Thread', 'It was a very straight life until you. 150% arcane damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'weirdkeeper', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('spun_double', null, 'Spun Double', 'It will hold. They have used it for worse. You and your party heal 16% of max HP.', 26, 6, 126, 'subclass', 'weirdkeeper', 'support', 34, 2755, false, 0, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('cut_it_here', null, 'Cut It Here', 'They are arguing where. You have the scissors. 170% damage. 260% on a foe under 30% HP.', 33, 7, 133, 'subclass', 'weirdkeeper', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0.3, 2.6, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('they_dropped_a_stitch', null, 'They Dropped a Stitch', 'Somebody has just fallen through it. 190% arcane damage. You heal 14% of max HP.', 40, 9, 140, 'subclass', 'weirdkeeper', 'physical', 65, 5488, true, 1.9, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_fool', 'augur', 'The Fool', 'He walks off the cliff every time. Every time he is fine. 115% damage. You have this card only while your deck is thin.', 1, 1, 190, 'kit', null, 'physical', 0, 0, false, 1.15, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"plain":1}'),
('the_full_cup', 'augur', 'The Full Cup', 'It is full because nobody has dared to try it. You heal 6% of max HP. You recover 5% of mana. You have this card only while your deck is thin.', 1, 1, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0.06, 0.05, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"plain":1}'),
('it_is_written', 'augur', 'It Is Written', 'In small letters, and by you. But it is written. Every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It costs no turn.', 10, 8, 192, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'doomreader', '{"written":1}'),
('double_or_nothing', 'augur', 'Double or Nothing', 'A coin has two sides. You have seen one of them. You toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing, and all your Certainty is gone. You win 50% of the time, and 6% more often for each Certainty. It costs no turn.', 10, 3, 193, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'fatebinder', '{"toss":1}'),
('another_three', 'augur', 'Another Three', 'These three were not yours. You felt it at once. You throw away your hand and draw a new one. It costs no turn.', 10, 3, 194, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'fatebinder', '{"redeal":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_it_is_all_in_your_face', 'augur', null, 'It Is All in Your Face', '{"skill_pct":0.12,"crit":0.03}', 0),
('m_stayed_at_home_that_day', 'augur', null, 'Stayed at Home That Day', '{"hp_pct":0.14,"dodge":0.02}', 1),
('m_nothing_left_to_lose', 'augur', null, 'Nothing Left to Lose', '{"atk_pct":0.15,"crit_dmg":0.15,"heal_power":-0.1}', 2),
('m_cross_my_palm', 'augur', null, 'Cross My Palm', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_black_coffee', 'augur', 'nightreader', 'Black Coffee', '{"skill_pct":0.1,"mana_pct":0.08}', 4),
('m_sleeps_with_one_eye', 'augur', 'nightreader', 'Sleeps with One Eye', '{"lifesteal":0.04,"dodge":0.02}', 5),
('m_a_stiff_neck', 'augur', 'stargazer', 'A Stiff Neck', '{"skill_pct":0.1,"res_all":0.04}', 6),
('m_born_under_it', 'augur', 'stargazer', 'Born Under It', '{"crit":0.04,"crit_dmg":0.1}', 7),
('m_grandfathers_teeth', 'augur', 'bonecaster', 'Grandfather''s Teeth', '{"crit_dmg":0.25,"crit":0.02}', 8),
('m_rattles_when_you_walk', 'augur', 'bonecaster', 'Rattles When You Walk', '{"atk_pct":0.1,"res_all":0.04}', 9),
('m_a_voice_like_a_gate', 'augur', 'doomsayer', 'A Voice Like a Gate', '{"atk_pct":0.1,"res_all":0.04}', 10),
('m_right_once_a_year', 'augur', 'doomsayer', 'Right Once a Year', '{"crit":0.04,"skill_pct":0.05}', 11),
('m_a_horseshoe_in_the_hat', 'augur', 'hexturner', 'A Horseshoe in the Hat', '{"def_pct":0.1,"hp_pct":0.06}', 12),
('m_nettles_in_the_pocket', 'augur', 'hexturner', 'Nettles in the Pocket', '{"thorns":0.15,"res_all":0.03}', 13),
('m_one_more_round', 'augur', 'gambler', 'One More Round', '{"crit":0.04,"crit_dmg":0.1}', 14),
('m_has_lost_a_boot_before', 'augur', 'gambler', 'Has Lost a Boot Before', '{"atk_pct":0.1,"hp_pct":0.05}', 15),
('m_white_gloves', 'augur', 'croupier', 'White Gloves', '{"skill_pct":0.1,"mana_pct":0.08}', 16),
('m_deals_with_both_hands', 'augur', 'croupier', 'Deals with Both Hands', '{"double_strike":0.05,"atk_pct":0.05}', 17),
('m_tips_the_doorman', 'augur', 'highroller', 'Tips the Doorman', '{"atk_pct":0.1,"gold_pct":0.1}', 18),
('m_a_diamond_pin', 'augur', 'highroller', 'A Diamond Pin', '{"pen":0.06,"crit":0.02}', 19),
('m_sits_by_the_door', 'augur', 'trickhand', 'Sits by the Door', '{"dodge":0.03,"res_all":0.04}', 20),
('m_eleven_fingers', 'augur', 'trickhand', 'Eleven Fingers', '{"crit":0.04,"atk_pct":0.05}', 21),
('m_tea_with_three_sugars', 'augur', 'weirdkeeper', 'Tea with Three Sugars', '{"heal_power":0.14,"mana_pct":0.06}', 22),
('m_a_very_long_scarf', 'augur', 'weirdkeeper', 'A Very Long Scarf', '{"hp_pct":0.1,"res_all":0.04}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_doomreader_root', null, 1, 0, 'Doomreader', 'It will end badly. You say so every time, and one day all of it will be true.', 'multi', 0, 1, 'branch', 'Doomreader', 'start', 0, 905, '{}', null, 10, null, 'doomreader', '{}', null, null, null, null, null, null),
('b_doomreader_t1', null, 1, 1, 'Doomreader', null, 'multi', 0, 1, 'branch', 'Doomreader', 'minor', 0, 745, '{b_doomreader_root}', null, 10, null, 'doomreader', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doomreader_t2', null, 1, 2, 'It Is All in Your Face', null, 'multi', 0, 1, 'branch', 'Doomreader', 'notable', 0, 625, '{b_doomreader_t1}', null, 10, null, 'doomreader', '{"skill_pct":0.06,"crit":0.015}', 'm_it_is_all_in_your_face', null, null, null, null, null),
('b_doomreader_fork_a', null, 1, 3, 'Far Sight', 'You see it from a long way off. It does not get better as it comes closer.', 'multi', 0, 1, 'branch', 'Doomreader', 'fork', -33, 475, '{b_doomreader_t2}', null, 12, null, 'doomreader', '{"omen:far":0.3}', null, null, null, null, 'b_doomreader_fork', null),
('b_doomreader_fork_b', null, 1, 4, 'Plain Sight', 'It was on the table the whole time.', 'multi', 0, 1, 'branch', 'Doomreader', 'fork', 33, 475, '{b_doomreader_t2}', null, 12, null, 'doomreader', '{"omen:dmg":0.12}', null, null, null, null, 'b_doomreader_fork', null),
('b_doomreader_fork', null, 1, 5, 'Doomreader', null, 'multi', 0, 1, 'branch', 'Doomreader', 'minor', 0, 335, '{b_doomreader_t2,b_doomreader_fork_a,b_doomreader_fork_b}', null, 10, null, 'doomreader', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_doomreader_m_stayed_at_home_that_day', null, 1, 6, 'Stayed at Home That Day', null, 'multi', 0, 1, 'branch', 'Doomreader', 'notable', -350, 635, '{b_doomreader_t1}', null, 10, null, 'doomreader', '{"hp_pct":0.07,"dodge":0.01}', 'm_stayed_at_home_that_day', null, null, null, null, null),
('b_doomreader_m_nothing_left_to_lose', null, 1, 7, 'Nothing Left to Lose', null, 'multi', 0, 1, 'branch', 'Doomreader', 'curse', 355, 530, '{b_doomreader_t2}', null, 15, null, 'doomreader', '{"atk_pct":0.075,"crit_dmg":0.075,"heal_power":-0.05}', 'm_nothing_left_to_lose', null, null, null, null, null),
('b_doomreader_m_cross_my_palm', null, 1, 8, 'Cross My Palm', null, 'multi', 0, 1, 'branch', 'Doomreader', 'notable', -355, 390, '{b_doomreader_t2}', null, 25, null, 'doomreader', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_cross_my_palm', null, null, null, null, null),
('b_doomreader_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Doomreader', 'graft', 350, 370, '{b_doomreader_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'doomreader', '{}', null, null, null, null, null, null),
('b_doomreader_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Doomreader', 'minor', 0, 1090, '{b_doomreader_root}', null, 40, null, 'doomreader', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doomreader_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Doomreader', 'notable', -270, 1190, '{b_doomreader_d1}', null, 44, null, 'doomreader', '{"skill_pct":0.048,"crit":0.012}', null, null, null, null, null, null),
('b_doomreader_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Doomreader', 'minor', -450, 1262, '{b_doomreader_d2}', null, 48, null, 'doomreader', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doomreader_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Doomreader', 'notable', -640, 1300, '{b_doomreader_d3}', null, 55, null, 'doomreader', '{"skill_pct":0.06,"crit":0.015}', null, null, null, null, null, null),
('b_doomreader_combo', null, 1, 14, 'Everything Means Something', 'The crow. The spoon. The other crow.', 'multi', 0, 1, 'branch', 'Doomreader', 'combo', 270, 1190, '{b_doomreader_d1}', null, 40, null, 'doomreader', '{"combo:dmg":0.05,"omen:dmg":0.08}', null, null, null, null, null, null),
('b_doomreader_curse', null, 1, 15, 'Nobody Invites You Any More', 'You told one bride the truth. Only one.', 'multi', 0, 1, 'branch', 'Doomreader', 'curse', 620, 1290, '{b_doomreader_combo}', null, 50, null, 'doomreader', '{"sure:dmg":0.03,"omen:dmg":0.15,"hp_pct":-0.1}', null, null, null, null, null, null),
('nightreader_fork_a', 'nightreader', 1, 16, 'Open Window', null, 'multi', 0, 1, 'branch', 'Nightreader', 'fork', -511, 320, '{b_doomreader_fork}', 'nightreader', 20, null, 'doomreader', '{"night:dmg":0.12}', null, null, null, null, 'nightreader_fork', null),
('nightreader_fork_b', 'nightreader', 1, 17, 'Drawn Curtains', null, 'multi', 0, 1, 'branch', 'Nightreader', 'fork', -445, 320, '{b_doomreader_fork}', 'nightreader', 20, null, 'doomreader', '{"omen:heal":0.04}', null, null, null, null, 'nightreader_fork', null),
('nightreader_n0', 'nightreader', 1, 18, 'Nightreader', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -814, 247, '{b_doomreader_fork,nightreader_fork_a,nightreader_fork_b}', 'nightreader', 20, null, 'doomreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('nightreader_k0', 'nightreader', 1, 19, 'Nightreader', null, 'multi', 0, 1, 'branch', 'Nightreader', 'notable', -1010, 110, '{nightreader_n0}', 'nightreader', 20, null, 'doomreader', '{"skill_pct":0.15}', null, 'nightreader_cap', null, null, null, null),
('nightreader_n1', 'nightreader', 1, 20, 'Nightreader', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -1116, 66, '{nightreader_k0}', 'nightreader', 22, null, 'doomreader', '{"skill_pct":0.038}', null, 'nightreader_cap', null, null, null, null),
('nightreader_m1', 'nightreader', 1, 21, 'Black Coffee', null, 'multi', 0, 1, 'branch', 'Nightreader', 'notable', -1160, -40, '{nightreader_n1}', 'nightreader', 20, null, 'doomreader', '{"skill_pct":0.05,"mana_pct":0.04}', 'm_black_coffee', 'nightreader_cap', null, null, null, null),
('nightreader_x1', 'nightreader', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -1116, -146, '{nightreader_m1}', 'nightreader', 28, null, 'doomreader', '{"skill_pct":0.06}', null, 'nightreader_cap', null, null, null, null),
('nightreader_grow', 'nightreader', 1, 23, 'Nights Without Sleep', 'You counted sheep. One of them counted you.', 'multi', 0, 1, 'branch', 'Nightreader', 'grow', -1010, -190, '{nightreader_x1}', 'nightreader', 30, null, 'doomreader', '{"skill_pct":0.08}', null, 'nightreader_cap', null, null, null, '{"deed":"night","goal":60,"steps":10}'),
('nightreader_x2', 'nightreader', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -904, -146, '{nightreader_grow}', 'nightreader', 32, null, 'doomreader', '{"lifesteal":0.02}', null, 'nightreader_cap', null, null, null, null),
('nightreader_m2', 'nightreader', 1, 25, 'Sleeps with One Eye', null, 'multi', 0, 1, 'branch', 'Nightreader', 'notable', -860, -40, '{nightreader_x2}', 'nightreader', 25, null, 'doomreader', '{"lifesteal":0.02,"dodge":0.01}', 'm_sleeps_with_one_eye', 'nightreader_cap', null, null, null, null),
('nightreader_n2', 'nightreader', 1, 26, 'Nightreader', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -904, 66, '{nightreader_m2,nightreader_k0}', 'nightreader', 25, null, 'doomreader', '{"lifesteal":0.023}', null, 'nightreader_cap', null, null, null, null),
('nightreader_cap', 'nightreader', 1, 27, 'Bedtime Story', null, 'multi', 0, 1, 'branch', 'Nightreader', 'keystone', -1010, -40, '{nightreader_k0,nightreader_grow}', 'nightreader', 35, null, 'doomreader', '{"lifesteal":0.09}', null, null, '{"omen:heal":0.02}', 8, null, null),
('nightreader_x3', 'nightreader', 1, 28, 'The Lamp Is Out', 'You can still see the page. That is not the lamp.', 'multi', 0, 1, 'branch', 'Nightreader', 'notable', -1010, -308, '{nightreader_grow}', 'nightreader', 50, null, 'doomreader', '{"skill_pct":0.08,"lifesteal":0.04}', null, null, null, null, null, null),
('nightreader_x4', 'nightreader', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -1076, -392, '{nightreader_x3}', 'nightreader', 55, null, 'doomreader', '{"skill_pct":0.06}', null, null, null, null, null, null),
('nightreader_x5', 'nightreader', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Nightreader', 'minor', -944, -392, '{nightreader_x3}', 'nightreader', 60, null, 'doomreader', '{"lifesteal":0.02}', null, null, null, null, null, null),
('nightreader_x6', 'nightreader', 1, 31, 'Wake Up', 'You have told everybody this. Nobody was asleep.', 'multi', 0, 1, 'branch', 'Nightreader', 'keystone', -1010, -482, '{nightreader_x4,nightreader_x5}', 'nightreader', 65, null, 'doomreader', '{"lifesteal":0.068,"omen:dmg":0.12,"night:dmg":0.1}', null, null, null, null, null, null),
('stargazer_fork_a', 'stargazer', 1, 32, 'Next Year', null, 'multi', 0, 1, 'branch', 'Stargazer', 'fork', -314, 58, '{b_doomreader_fork}', 'stargazer', 20, null, 'doomreader', '{"omen:far":0.3}', null, null, null, null, 'stargazer_fork', null),
('stargazer_fork_b', 'stargazer', 1, 33, 'Next Week', null, 'multi', 0, 1, 'branch', 'Stargazer', 'fork', -248, 58, '{b_doomreader_fork}', 'stargazer', 20, null, 'doomreader', '{"omen:mana":0.05}', null, null, null, null, 'stargazer_fork', null),
('stargazer_n0', 'stargazer', 1, 34, 'Stargazer', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -476, -231, '{b_doomreader_fork,stargazer_fork_a,stargazer_fork_b}', 'stargazer', 20, null, 'doomreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('stargazer_k0', 'stargazer', 1, 35, 'Stargazer', null, 'multi', 0, 1, 'branch', 'Stargazer', 'notable', -590, -490, '{stargazer_n0}', 'stargazer', 20, null, 'doomreader', '{"skill_pct":0.15}', null, 'stargazer_cap', null, null, null, null),
('stargazer_n1', 'stargazer', 1, 36, 'Stargazer', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -696, -534, '{stargazer_k0}', 'stargazer', 22, null, 'doomreader', '{"skill_pct":0.038}', null, 'stargazer_cap', null, null, null, null),
('stargazer_m1', 'stargazer', 1, 37, 'A Stiff Neck', null, 'multi', 0, 1, 'branch', 'Stargazer', 'notable', -740, -640, '{stargazer_n1}', 'stargazer', 20, null, 'doomreader', '{"skill_pct":0.05,"res_all":0.02}', 'm_a_stiff_neck', 'stargazer_cap', null, null, null, null),
('stargazer_x1', 'stargazer', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -696, -746, '{stargazer_m1}', 'stargazer', 28, null, 'doomreader', '{"skill_pct":0.06}', null, 'stargazer_cap', null, null, null, null),
('stargazer_grow', 'stargazer', 1, 39, 'Charted Stars', 'You have named all of them after the same person.', 'multi', 0, 1, 'branch', 'Stargazer', 'grow', -590, -790, '{stargazer_x1}', 'stargazer', 30, null, 'doomreader', '{"crit":0.05}', null, 'stargazer_cap', null, null, null, '{"deed":"crits","goal":500,"steps":10}'),
('stargazer_x2', 'stargazer', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -484, -746, '{stargazer_grow}', 'stargazer', 32, null, 'doomreader', '{"crit":0.024}', null, 'stargazer_cap', null, null, null, null),
('stargazer_m2', 'stargazer', 1, 41, 'Born Under It', null, 'multi', 0, 1, 'branch', 'Stargazer', 'notable', -440, -640, '{stargazer_x2}', 'stargazer', 25, null, 'doomreader', '{"crit":0.02,"crit_dmg":0.05}', 'm_born_under_it', 'stargazer_cap', null, null, null, null),
('stargazer_n2', 'stargazer', 1, 42, 'Stargazer', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -484, -534, '{stargazer_m2,stargazer_k0}', 'stargazer', 25, null, 'doomreader', '{"crit":0.02}', null, 'stargazer_cap', null, null, null, null),
('stargazer_cap', 'stargazer', 1, 43, 'It Was in the Stars', null, 'multi', 0, 1, 'branch', 'Stargazer', 'keystone', -590, -640, '{stargazer_k0,stargazer_grow}', 'stargazer', 35, null, 'doomreader', '{"crit":0.08}', null, null, '{"omen:far":0.15}', 8, null, null),
('stargazer_x3', 'stargazer', 1, 44, 'A Hole in the Roof', 'Now it is an observatory.', 'multi', 0, 1, 'branch', 'Stargazer', 'notable', -590, -908, '{stargazer_grow}', 'stargazer', 50, null, 'doomreader', '{"skill_pct":0.08,"crit":0.04}', null, null, null, null, null, null),
('stargazer_x4', 'stargazer', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -656, -992, '{stargazer_x3}', 'stargazer', 55, null, 'doomreader', '{"skill_pct":0.06}', null, null, null, null, null, null),
('stargazer_x5', 'stargazer', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Stargazer', 'minor', -524, -992, '{stargazer_x3}', 'stargazer', 60, null, 'doomreader', '{"crit":0.024}', null, null, null, null, null, null),
('stargazer_x6', 'stargazer', 1, 47, 'The Last One Blinked', 'You waved. It is polite.', 'multi', 0, 1, 'branch', 'Stargazer', 'keystone', -590, -1082, '{stargazer_x4,stargazer_x5}', 'stargazer', 65, null, 'doomreader', '{"crit":0.06,"omen:count":1}', null, null, null, null, null, null),
('bonecaster_fork_a', 'bonecaster', 1, 48, 'Weighted', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'fork', -33, -64, '{b_doomreader_fork}', 'bonecaster', 20, null, 'doomreader', '{"dice:low":0.25}', null, null, null, null, 'bonecaster_fork', null),
('bonecaster_fork_b', 'bonecaster', 1, 49, 'Hollow', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'fork', 33, -64, '{b_doomreader_fork}', 'bonecaster', 20, null, 'doomreader', '{"dice:dmg":0.15}', null, null, null, null, 'bonecaster_fork', null),
('bonecaster_n0', 'bonecaster', 1, 50, 'Bonecaster', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', 0, -420, '{b_doomreader_fork,bonecaster_fork_a,bonecaster_fork_b}', 'bonecaster', 20, null, 'doomreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('bonecaster_k0', 'bonecaster', 1, 51, 'Bonecaster', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'notable', 0, -700, '{bonecaster_n0}', 'bonecaster', 20, null, 'doomreader', '{"crit_dmg":0.35}', null, 'bonecaster_cap', null, null, null, null),
('bonecaster_n1', 'bonecaster', 1, 52, 'Bonecaster', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', -106, -744, '{bonecaster_k0}', 'bonecaster', 22, null, 'doomreader', '{"crit_dmg":0.088}', null, 'bonecaster_cap', null, null, null, null),
('bonecaster_m1', 'bonecaster', 1, 53, 'Grandfather''s Teeth', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'notable', -150, -850, '{bonecaster_n1}', 'bonecaster', 20, null, 'doomreader', '{"crit_dmg":0.125,"crit":0.01}', 'm_grandfathers_teeth', 'bonecaster_cap', null, null, null, null),
('bonecaster_x1', 'bonecaster', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', -106, -956, '{bonecaster_m1}', 'bonecaster', 28, null, 'doomreader', '{"crit_dmg":0.12}', null, 'bonecaster_cap', null, null, null, null),
('bonecaster_grow', 'bonecaster', 1, 55, 'Bones in the Bag', 'One of them hums. You have stopped looking for it.', 'multi', 0, 1, 'branch', 'Bonecaster', 'grow', 0, -1000, '{bonecaster_x1}', 'bonecaster', 30, null, 'doomreader', '{"crit_dmg":0.2}', null, 'bonecaster_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('bonecaster_x2', 'bonecaster', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', 106, -956, '{bonecaster_grow}', 'bonecaster', 32, null, 'doomreader', '{"atk_pct":0.04}', null, 'bonecaster_cap', null, null, null, null),
('bonecaster_m2', 'bonecaster', 1, 57, 'Rattles When You Walk', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'notable', 150, -850, '{bonecaster_x2}', 'bonecaster', 25, null, 'doomreader', '{"atk_pct":0.05,"res_all":0.02}', 'm_rattles_when_you_walk', 'bonecaster_cap', null, null, null, null),
('bonecaster_n2', 'bonecaster', 1, 58, 'Bonecaster', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', 106, -744, '{bonecaster_m2,bonecaster_k0}', 'bonecaster', 25, null, 'doomreader', '{"atk_pct":0.038}', null, 'bonecaster_cap', null, null, null, null),
('bonecaster_cap', 'bonecaster', 1, 59, 'Ask Nicely', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'keystone', 0, -850, '{bonecaster_k0,bonecaster_grow}', 'bonecaster', 35, null, 'doomreader', '{"atk_pct":0.15}', null, null, '{"dice:dmg":0.08}', 8, null, null),
('bonecaster_x3', 'bonecaster', 1, 60, 'Two of Them Agree', 'It has not happened before. You put the others away.', 'multi', 0, 1, 'branch', 'Bonecaster', 'notable', 0, -1118, '{bonecaster_grow}', 'bonecaster', 50, null, 'doomreader', '{"crit_dmg":0.14,"atk_pct":0.06}', null, null, null, null, null, null),
('bonecaster_x4', 'bonecaster', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', -66, -1202, '{bonecaster_x3}', 'bonecaster', 55, null, 'doomreader', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('bonecaster_x5', 'bonecaster', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Bonecaster', 'minor', 66, -1202, '{bonecaster_x3}', 'bonecaster', 60, null, 'doomreader', '{"atk_pct":0.04}', null, null, null, null, null, null),
('bonecaster_x6', 'bonecaster', 1, 63, 'They Asked You Back', 'You did not know either.', 'multi', 0, 1, 'branch', 'Bonecaster', 'keystone', 0, -1292, '{bonecaster_x4,bonecaster_x5}', 'bonecaster', 65, null, 'doomreader', '{"atk_pct":0.112,"dice:dmg":0.15,"dice:low":0.2}', null, null, null, null, null, null),
('doomsayer_fork_a', 'doomsayer', 1, 64, 'No Doubt About It', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'fork', 248, 58, '{b_doomreader_fork}', 'doomsayer', 20, null, 'doomreader', '{"sure:dmg":0.03}', null, null, null, null, 'doomsayer_fork', null),
('doomsayer_fork_b', 'doomsayer', 1, 65, 'Told You at Breakfast', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'fork', 314, 58, '{b_doomreader_fork}', 'doomsayer', 20, null, 'doomreader', '{"sure:start":2}', null, null, null, null, 'doomsayer_fork', null),
('doomsayer_n0', 'doomsayer', 1, 66, 'Doomsayer', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 476, -231, '{b_doomreader_fork,doomsayer_fork_a,doomsayer_fork_b}', 'doomsayer', 20, null, 'doomreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('doomsayer_k0', 'doomsayer', 1, 67, 'Doomsayer', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'notable', 590, -490, '{doomsayer_n0}', 'doomsayer', 20, null, 'doomreader', '{"atk_pct":0.1}', null, 'doomsayer_cap', null, null, null, null),
('doomsayer_n1', 'doomsayer', 1, 68, 'Doomsayer', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 484, -534, '{doomsayer_k0}', 'doomsayer', 22, null, 'doomreader', '{"atk_pct":0.025}', null, 'doomsayer_cap', null, null, null, null),
('doomsayer_m1', 'doomsayer', 1, 69, 'A Voice Like a Gate', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'notable', 440, -640, '{doomsayer_n1}', 'doomsayer', 20, null, 'doomreader', '{"atk_pct":0.05,"res_all":0.02}', 'm_a_voice_like_a_gate', 'doomsayer_cap', null, null, null, null),
('doomsayer_x1', 'doomsayer', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 484, -746, '{doomsayer_m1}', 'doomsayer', 28, null, 'doomreader', '{"atk_pct":0.04}', null, 'doomsayer_cap', null, null, null, null),
('doomsayer_grow', 'doomsayer', 1, 71, 'Ends of the World', 'You have announced eleven. This one is the good one.', 'multi', 0, 1, 'branch', 'Doomsayer', 'grow', 590, -790, '{doomsayer_x1}', 'doomsayer', 30, null, 'doomreader', '{"atk_pct":0.08}', null, 'doomsayer_cap', null, null, null, '{"deed":"combos","goal":300,"steps":10}'),
('doomsayer_x2', 'doomsayer', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 696, -746, '{doomsayer_grow}', 'doomsayer', 32, null, 'doomreader', '{"crit":0.024}', null, 'doomsayer_cap', null, null, null, null),
('doomsayer_m2', 'doomsayer', 1, 73, 'Right Once a Year', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'notable', 740, -640, '{doomsayer_x2}', 'doomsayer', 25, null, 'doomreader', '{"crit":0.02,"skill_pct":0.025}', 'm_right_once_a_year', 'doomsayer_cap', null, null, null, null),
('doomsayer_n2', 'doomsayer', 1, 74, 'Doomsayer', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 696, -534, '{doomsayer_m2,doomsayer_k0}', 'doomsayer', 25, null, 'doomreader', '{"crit":0.02}', null, 'doomsayer_cap', null, null, null, null),
('doomsayer_cap', 'doomsayer', 1, 75, 'Any Minute Now', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'keystone', 590, -640, '{doomsayer_k0,doomsayer_grow}', 'doomsayer', 35, null, 'doomreader', '{"crit":0.08}', null, null, '{"sure:dmg":0.01}', 8, null, null),
('doomsayer_x3', 'doomsayer', 1, 76, 'An Empty Market', 'They have all gone home to pack. You are a little proud.', 'multi', 0, 1, 'branch', 'Doomsayer', 'notable', 590, -908, '{doomsayer_grow}', 'doomsayer', 50, null, 'doomreader', '{"atk_pct":0.06,"crit":0.04}', null, null, null, null, null, null),
('doomsayer_x4', 'doomsayer', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 524, -992, '{doomsayer_x3}', 'doomsayer', 55, null, 'doomreader', '{"atk_pct":0.04}', null, null, null, null, null, null),
('doomsayer_x5', 'doomsayer', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Doomsayer', 'minor', 656, -992, '{doomsayer_x3}', 'doomsayer', 60, null, 'doomreader', '{"crit":0.024}', null, null, null, null, null, null),
('doomsayer_x6', 'doomsayer', 1, 79, 'As Announced', 'It was on a Tuesday. You had said Wednesday.', 'multi', 0, 1, 'branch', 'Doomsayer', 'keystone', 590, -1082, '{doomsayer_x4,doomsayer_x5}', 'doomsayer', 65, null, 'doomreader', '{"crit":0.06,"sure:cap":1,"sure:dmg":0.01}', null, null, null, null, null, null),
('hexturner_fork_a', 'hexturner', 1, 80, 'Crossed Fingers', null, 'multi', 0, 1, 'branch', 'Hexturner', 'fork', 445, 320, '{b_doomreader_fork}', 'hexturner', 20, null, 'doomreader', '{"omen:shield":0.06}', null, null, null, null, 'hexturner_fork', null),
('hexturner_fork_b', 'hexturner', 1, 81, 'Crossed Toes', null, 'multi', 0, 1, 'branch', 'Hexturner', 'fork', 511, 320, '{b_doomreader_fork}', 'hexturner', 20, null, 'doomreader', '{"omen:keep":1}', null, null, null, null, 'hexturner_fork', null),
('hexturner_n0', 'hexturner', 1, 82, 'Hexturner', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 814, 247, '{b_doomreader_fork,hexturner_fork_a,hexturner_fork_b}', 'hexturner', 20, null, 'doomreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('hexturner_k0', 'hexturner', 1, 83, 'Hexturner', null, 'multi', 0, 1, 'branch', 'Hexturner', 'notable', 1010, 110, '{hexturner_n0}', 'hexturner', 20, null, 'doomreader', '{"def_pct":0.14}', null, 'hexturner_cap', null, null, null, null),
('hexturner_n1', 'hexturner', 1, 84, 'Hexturner', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 904, 66, '{hexturner_k0}', 'hexturner', 22, null, 'doomreader', '{"def_pct":0.035}', null, 'hexturner_cap', null, null, null, null),
('hexturner_m1', 'hexturner', 1, 85, 'A Horseshoe in the Hat', null, 'multi', 0, 1, 'branch', 'Hexturner', 'notable', 860, -40, '{hexturner_n1}', 'hexturner', 20, null, 'doomreader', '{"def_pct":0.05,"hp_pct":0.03}', 'm_a_horseshoe_in_the_hat', 'hexturner_cap', null, null, null, null),
('hexturner_x1', 'hexturner', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 904, -146, '{hexturner_m1}', 'hexturner', 28, null, 'doomreader', '{"def_pct":0.05}', null, 'hexturner_cap', null, null, null, null),
('hexturner_grow', 'hexturner', 1, 87, 'Broken Mirrors', 'Seven years each. You have booked four centuries.', 'multi', 0, 1, 'branch', 'Hexturner', 'grow', 1010, -190, '{hexturner_x1}', 'hexturner', 30, null, 'doomreader', '{"def_pct":0.08}', null, 'hexturner_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('hexturner_x2', 'hexturner', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 1116, -146, '{hexturner_grow}', 'hexturner', 32, null, 'doomreader', '{"thorns":0.13}', null, 'hexturner_cap', null, null, null, null),
('hexturner_m2', 'hexturner', 1, 89, 'Nettles in the Pocket', null, 'multi', 0, 1, 'branch', 'Hexturner', 'notable', 1160, -40, '{hexturner_x2}', 'hexturner', 25, null, 'doomreader', '{"thorns":0.075,"res_all":0.015}', 'm_nettles_in_the_pocket', 'hexturner_cap', null, null, null, null),
('hexturner_n2', 'hexturner', 1, 90, 'Hexturner', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 1116, 66, '{hexturner_m2,hexturner_k0}', 'hexturner', 25, null, 'doomreader', '{"thorns":0.125}', null, 'hexturner_cap', null, null, null, null),
('hexturner_cap', 'hexturner', 1, 91, 'Spit Three Times', null, 'multi', 0, 1, 'branch', 'Hexturner', 'keystone', 1010, -40, '{hexturner_k0,hexturner_grow}', 'hexturner', 35, null, 'doomreader', '{"thorns":0.5}', null, null, '{"omen:shield":0.03}', 8, null, null),
('hexturner_x3', 'hexturner', 1, 92, 'The Neighbours Have Moved', 'They left a note. It is about you.', 'multi', 0, 1, 'branch', 'Hexturner', 'notable', 1010, -308, '{hexturner_grow}', 'hexturner', 50, null, 'doomreader', '{"def_pct":0.08,"thorns":0.28}', null, null, null, null, null, null),
('hexturner_x4', 'hexturner', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 944, -392, '{hexturner_x3}', 'hexturner', 55, null, 'doomreader', '{"def_pct":0.05}', null, null, null, null, null, null),
('hexturner_x5', 'hexturner', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Hexturner', 'minor', 1076, -392, '{hexturner_x3}', 'hexturner', 60, null, 'doomreader', '{"thorns":0.13}', null, null, null, null, null, null),
('hexturner_x6', 'hexturner', 1, 95, 'Nothing Ever Happens Here', 'You work very hard for that.', 'multi', 0, 1, 'branch', 'Hexturner', 'keystone', 1010, -482, '{hexturner_x4,hexturner_x5}', 'hexturner', 65, null, 'doomreader', '{"thorns":0.375,"omen:shield":0.05,"hurt:taken":-0.08}', null, null, null, null, null, null),
('b_fatebinder_root', null, 1, 0, 'Fatebinder', 'Luck comes with practice. Yours comes out of your sleeve.', 'multi', 0, 1, 'branch', 'Fatebinder', 'start', 0, 905, '{}', null, 10, null, 'fatebinder', '{}', null, null, null, null, null, null),
('b_fatebinder_t1', null, 1, 1, 'Fatebinder', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'minor', 0, 745, '{b_fatebinder_root}', null, 10, null, 'fatebinder', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_fatebinder_t2', null, 1, 2, 'It Is All in Your Face', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'notable', 0, 625, '{b_fatebinder_t1}', null, 10, null, 'fatebinder', '{"skill_pct":0.06,"crit":0.015}', 'm_it_is_all_in_your_face', null, null, null, null, null),
('b_fatebinder_fork_a', null, 1, 3, 'Long Fingers', 'They are in the deck before the deck is open.', 'multi', 0, 1, 'branch', 'Fatebinder', 'fork', -33, 475, '{b_fatebinder_t2}', null, 12, null, 'fatebinder', '{"hand:size":1}', null, null, null, null, 'b_fatebinder_fork', null),
('b_fatebinder_fork_b', null, 1, 4, 'Quick Fingers', 'Nobody saw it. You are not sure yourself.', 'multi', 0, 1, 'branch', 'Fatebinder', 'fork', 33, 475, '{b_fatebinder_t2}', null, 12, null, 'fatebinder', '{"row:dmg":0.12}', null, null, null, null, 'b_fatebinder_fork', null),
('b_fatebinder_fork', null, 1, 5, 'Fatebinder', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'minor', 0, 335, '{b_fatebinder_t2,b_fatebinder_fork_a,b_fatebinder_fork_b}', null, 10, null, 'fatebinder', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_fatebinder_m_stayed_at_home_that_day', null, 1, 6, 'Stayed at Home That Day', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'notable', -350, 635, '{b_fatebinder_t1}', null, 10, null, 'fatebinder', '{"hp_pct":0.07,"dodge":0.01}', 'm_stayed_at_home_that_day', null, null, null, null, null),
('b_fatebinder_m_nothing_left_to_lose', null, 1, 7, 'Nothing Left to Lose', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'curse', 355, 530, '{b_fatebinder_t2}', null, 15, null, 'fatebinder', '{"atk_pct":0.075,"crit_dmg":0.075,"heal_power":-0.05}', 'm_nothing_left_to_lose', null, null, null, null, null),
('b_fatebinder_m_cross_my_palm', null, 1, 8, 'Cross My Palm', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'notable', -355, 390, '{b_fatebinder_t2}', null, 25, null, 'fatebinder', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_cross_my_palm', null, null, null, null, null),
('b_fatebinder_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Fatebinder', 'graft', 350, 370, '{b_fatebinder_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'fatebinder', '{}', null, null, null, null, null, null),
('b_fatebinder_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'minor', 0, 1090, '{b_fatebinder_root}', null, 40, null, 'fatebinder', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_fatebinder_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Fatebinder', 'notable', -270, 1190, '{b_fatebinder_d1}', null, 44, null, 'fatebinder', '{"skill_pct":0.048,"crit":0.012}', null, null, null, null, null, null),
('b_fatebinder_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Fatebinder', 'minor', -450, 1262, '{b_fatebinder_d2}', null, 48, null, 'fatebinder', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_fatebinder_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Fatebinder', 'notable', -640, 1300, '{b_fatebinder_d3}', null, 55, null, 'fatebinder', '{"skill_pct":0.06,"crit":0.015}', null, null, null, null, null, null),
('b_fatebinder_combo', null, 1, 14, 'Three of a Kind', 'The third one is from another deck. Do not turn it over.', 'multi', 0, 1, 'branch', 'Fatebinder', 'combo', 270, 1190, '{b_fatebinder_d1}', null, 40, null, 'fatebinder', '{"combo:dmg":0.05,"row:dmg":0.08}', null, null, null, null, null, null),
('b_fatebinder_curse', null, 1, 15, 'The House Always Wins', 'It was not your house. You know that now.', 'multi', 0, 1, 'branch', 'Fatebinder', 'curse', 620, 1290, '{b_fatebinder_combo}', null, 50, null, 'fatebinder', '{"toss:odds":0.08,"row:dmg":0.15,"def_pct":-0.12}', null, null, null, null, null, null),
('gambler_fork_a', 'gambler', 1, 16, 'Two-Headed Coin', null, 'multi', 0, 1, 'branch', 'Gambler', 'fork', -511, 320, '{b_fatebinder_fork}', 'gambler', 20, null, 'fatebinder', '{"toss:odds":0.08}', null, null, null, null, 'gambler_fork', null),
('gambler_fork_b', 'gambler', 1, 17, 'Borrowed Coin', null, 'multi', 0, 1, 'branch', 'Gambler', 'fork', -445, 320, '{b_fatebinder_fork}', 'gambler', 20, null, 'fatebinder', '{"toss:dmg":0.3}', null, null, null, null, 'gambler_fork', null),
('gambler_n0', 'gambler', 1, 18, 'Gambler', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -814, 247, '{b_fatebinder_fork,gambler_fork_a,gambler_fork_b}', 'gambler', 20, null, 'fatebinder', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gambler_k0', 'gambler', 1, 19, 'Gambler', null, 'multi', 0, 1, 'branch', 'Gambler', 'notable', -1010, 110, '{gambler_n0}', 'gambler', 20, null, 'fatebinder', '{"crit":0.06}', null, 'gambler_cap', null, null, null, null),
('gambler_n1', 'gambler', 1, 20, 'Gambler', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -1116, 66, '{gambler_k0}', 'gambler', 22, null, 'fatebinder', '{"crit":0.015}', null, 'gambler_cap', null, null, null, null),
('gambler_m1', 'gambler', 1, 21, 'One More Round', null, 'multi', 0, 1, 'branch', 'Gambler', 'notable', -1160, -40, '{gambler_n1}', 'gambler', 20, null, 'fatebinder', '{"crit":0.02,"crit_dmg":0.05}', 'm_one_more_round', 'gambler_cap', null, null, null, null),
('gambler_x1', 'gambler', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -1116, -146, '{gambler_m1}', 'gambler', 28, null, 'fatebinder', '{"crit":0.024}', null, 'gambler_cap', null, null, null, null),
('gambler_grow', 'gambler', 1, 23, 'Lucky Nights', 'You remember all six.', 'multi', 0, 1, 'branch', 'Gambler', 'grow', -1010, -190, '{gambler_x1}', 'gambler', 30, null, 'fatebinder', '{"crit":0.05}', null, 'gambler_cap', null, null, null, '{"deed":"crits","goal":500,"steps":10}'),
('gambler_x2', 'gambler', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -904, -146, '{gambler_grow}', 'gambler', 32, null, 'fatebinder', '{"crit_dmg":0.12}', null, 'gambler_cap', null, null, null, null),
('gambler_m2', 'gambler', 1, 25, 'Has Lost a Boot Before', null, 'multi', 0, 1, 'branch', 'Gambler', 'notable', -860, -40, '{gambler_x2}', 'gambler', 25, null, 'fatebinder', '{"atk_pct":0.05,"hp_pct":0.025}', 'm_has_lost_a_boot_before', 'gambler_cap', null, null, null, null),
('gambler_n2', 'gambler', 1, 26, 'Gambler', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -904, 66, '{gambler_m2,gambler_k0}', 'gambler', 25, null, 'fatebinder', '{"crit_dmg":0.088}', null, 'gambler_cap', null, null, null, null),
('gambler_cap', 'gambler', 1, 27, 'One More and I Go Home', null, 'multi', 0, 1, 'branch', 'Gambler', 'keystone', -1010, -40, '{gambler_k0,gambler_grow}', 'gambler', 35, null, 'fatebinder', '{"crit_dmg":0.35}', null, null, '{"toss:odds":0.03}', 8, null, null),
('gambler_x3', 'gambler', 1, 28, 'Somebody Else''s Horse', 'You won it fairly. It does not believe you.', 'multi', 0, 1, 'branch', 'Gambler', 'notable', -1010, -308, '{gambler_grow}', 'gambler', 50, null, 'fatebinder', '{"crit":0.04,"crit_dmg":0.14}', null, null, null, null, null, null),
('gambler_x4', 'gambler', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -1076, -392, '{gambler_x3}', 'gambler', 55, null, 'fatebinder', '{"crit":0.024}', null, null, null, null, null, null),
('gambler_x5', 'gambler', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Gambler', 'minor', -944, -392, '{gambler_x3}', 'gambler', 60, null, 'fatebinder', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('gambler_x6', 'gambler', 1, 31, 'Home by Morning', 'It is somebody else''s home. You won that too.', 'multi', 0, 1, 'branch', 'Gambler', 'keystone', -1010, -482, '{gambler_x4,gambler_x5}', 'gambler', 65, null, 'fatebinder', '{"crit_dmg":0.262,"toss:dmg":0.3,"toss:odds":0.05}', null, null, null, null, null, null),
('croupier_fork_a', 'croupier', 1, 32, 'Six Decks at Once', null, 'multi', 0, 1, 'branch', 'Croupier', 'fork', -314, 58, '{b_fatebinder_fork}', 'croupier', 20, null, 'fatebinder', '{"deck:dmg":0.02}', null, null, null, null, 'croupier_fork', null),
('croupier_fork_b', 'croupier', 1, 33, 'A Thin Deck', null, 'multi', 0, 1, 'branch', 'Croupier', 'fork', -248, 58, '{b_fatebinder_fork}', 'croupier', 20, null, 'fatebinder', '{"hand:back":0.15}', null, null, null, null, 'croupier_fork', null),
('croupier_n0', 'croupier', 1, 34, 'Croupier', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -476, -231, '{b_fatebinder_fork,croupier_fork_a,croupier_fork_b}', 'croupier', 20, null, 'fatebinder', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('croupier_k0', 'croupier', 1, 35, 'Croupier', null, 'multi', 0, 1, 'branch', 'Croupier', 'notable', -590, -490, '{croupier_n0}', 'croupier', 20, null, 'fatebinder', '{"skill_pct":0.15}', null, 'croupier_cap', null, null, null, null),
('croupier_n1', 'croupier', 1, 36, 'Croupier', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -696, -534, '{croupier_k0}', 'croupier', 22, null, 'fatebinder', '{"skill_pct":0.038}', null, 'croupier_cap', null, null, null, null),
('croupier_m1', 'croupier', 1, 37, 'White Gloves', null, 'multi', 0, 1, 'branch', 'Croupier', 'notable', -740, -640, '{croupier_n1}', 'croupier', 20, null, 'fatebinder', '{"skill_pct":0.05,"mana_pct":0.04}', 'm_white_gloves', 'croupier_cap', null, null, null, null),
('croupier_x1', 'croupier', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -696, -746, '{croupier_m1}', 'croupier', 28, null, 'fatebinder', '{"skill_pct":0.06}', null, 'croupier_cap', null, null, null, null),
('croupier_grow', 'croupier', 1, 39, 'Cards Dealt', 'Nobody has complained. Nobody has come back either.', 'multi', 0, 1, 'branch', 'Croupier', 'grow', -590, -790, '{croupier_x1}', 'croupier', 30, null, 'fatebinder', '{"skill_pct":0.08}', null, 'croupier_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('croupier_x2', 'croupier', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -484, -746, '{croupier_grow}', 'croupier', 32, null, 'fatebinder', '{"double_strike":0.045}', null, 'croupier_cap', null, null, null, null),
('croupier_m2', 'croupier', 1, 41, 'Deals with Both Hands', null, 'multi', 0, 1, 'branch', 'Croupier', 'notable', -440, -640, '{croupier_x2}', 'croupier', 25, null, 'fatebinder', '{"double_strike":0.025,"atk_pct":0.025}', 'm_deals_with_both_hands', 'croupier_cap', null, null, null, null),
('croupier_n2', 'croupier', 1, 42, 'Croupier', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -484, -534, '{croupier_m2,croupier_k0}', 'croupier', 25, null, 'fatebinder', '{"double_strike":0.038}', null, 'croupier_cap', null, null, null, null),
('croupier_cap', 'croupier', 1, 43, 'The House Pays', null, 'multi', 0, 1, 'branch', 'Croupier', 'keystone', -590, -640, '{croupier_k0,croupier_grow}', 'croupier', 35, null, 'fatebinder', '{"double_strike":0.15}', null, null, '{"hand:back":0.07}', 8, null, null),
('croupier_x3', 'croupier', 1, 44, 'The Chair Is Warm', 'Somebody has just lost everything on it. Sit down.', 'multi', 0, 1, 'branch', 'Croupier', 'notable', -590, -908, '{croupier_grow}', 'croupier', 50, null, 'fatebinder', '{"skill_pct":0.08,"double_strike":0.08}', null, null, null, null, null, null),
('croupier_x4', 'croupier', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -656, -992, '{croupier_x3}', 'croupier', 55, null, 'fatebinder', '{"skill_pct":0.06}', null, null, null, null, null, null),
('croupier_x5', 'croupier', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Croupier', 'minor', -524, -992, '{croupier_x3}', 'croupier', 60, null, 'fatebinder', '{"double_strike":0.045}', null, null, null, null, null, null),
('croupier_x6', 'croupier', 1, 47, 'Closing Time', 'You turn the sign over. It is an ace.', 'multi', 0, 1, 'branch', 'Croupier', 'keystone', -590, -1082, '{croupier_x4,croupier_x5}', 'croupier', 65, null, 'fatebinder', '{"double_strike":0.112,"hand:size":1}', null, null, null, null, null, null),
('highroller_fork_a', 'highroller', 1, 48, 'Three Aces', null, 'multi', 0, 1, 'branch', 'High Roller', 'fork', -33, -64, '{b_fatebinder_fork}', 'highroller', 20, null, 'fatebinder', '{"row:same":0.35}', null, null, null, null, 'highroller_fork', null),
('highroller_fork_b', 'highroller', 1, 49, 'A Bit of Everything', null, 'multi', 0, 1, 'branch', 'High Roller', 'fork', 33, -64, '{b_fatebinder_fork}', 'highroller', 20, null, 'fatebinder', '{"row:mix":0.2}', null, null, null, null, 'highroller_fork', null),
('highroller_n0', 'highroller', 1, 50, 'High Roller', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', 0, -420, '{b_fatebinder_fork,highroller_fork_a,highroller_fork_b}', 'highroller', 20, null, 'fatebinder', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('highroller_k0', 'highroller', 1, 51, 'High Roller', null, 'multi', 0, 1, 'branch', 'High Roller', 'notable', 0, -700, '{highroller_n0}', 'highroller', 20, null, 'fatebinder', '{"atk_pct":0.1}', null, 'highroller_cap', null, null, null, null),
('highroller_n1', 'highroller', 1, 52, 'High Roller', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', -106, -744, '{highroller_k0}', 'highroller', 22, null, 'fatebinder', '{"atk_pct":0.025}', null, 'highroller_cap', null, null, null, null),
('highroller_m1', 'highroller', 1, 53, 'Tips the Doorman', null, 'multi', 0, 1, 'branch', 'High Roller', 'notable', -150, -850, '{highroller_n1}', 'highroller', 20, null, 'fatebinder', '{"atk_pct":0.05,"gold_pct":0.05}', 'm_tips_the_doorman', 'highroller_cap', null, null, null, null),
('highroller_x1', 'highroller', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', -106, -956, '{highroller_m1}', 'highroller', 28, null, 'fatebinder', '{"atk_pct":0.04}', null, 'highroller_cap', null, null, null, null),
('highroller_grow', 'highroller', 1, 55, 'Tables Closed', 'They see you coming and put the chairs up.', 'multi', 0, 1, 'branch', 'High Roller', 'grow', 0, -1000, '{highroller_x1}', 'highroller', 30, null, 'fatebinder', '{"atk_pct":0.08}', null, 'highroller_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('highroller_x2', 'highroller', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', 106, -956, '{highroller_grow}', 'highroller', 32, null, 'fatebinder', '{"pen":0.035}', null, 'highroller_cap', null, null, null, null),
('highroller_m2', 'highroller', 1, 57, 'A Diamond Pin', null, 'multi', 0, 1, 'branch', 'High Roller', 'notable', 150, -850, '{highroller_x2}', 'highroller', 25, null, 'fatebinder', '{"pen":0.03,"crit":0.01}', 'm_a_diamond_pin', 'highroller_cap', null, null, null, null),
('highroller_n2', 'highroller', 1, 58, 'High Roller', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', 106, -744, '{highroller_m2,highroller_k0}', 'highroller', 25, null, 'fatebinder', '{"pen":0.025}', null, 'highroller_cap', null, null, null, null),
('highroller_cap', 'highroller', 1, 59, 'Keep the Change', null, 'multi', 0, 1, 'branch', 'High Roller', 'keystone', 0, -850, '{highroller_k0,highroller_grow}', 'highroller', 35, null, 'fatebinder', '{"pen":0.1}', null, null, '{"row:dmg":0.05}', 8, null, null),
('highroller_x3', 'highroller', 1, 60, 'A Room Without a Number', 'It is free. It has been free for you since the fire.', 'multi', 0, 1, 'branch', 'High Roller', 'notable', 0, -1118, '{highroller_grow}', 'highroller', 50, null, 'fatebinder', '{"atk_pct":0.06,"pen":0.06}', null, null, null, null, null, null),
('highroller_x4', 'highroller', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', -66, -1202, '{highroller_x3}', 'highroller', 55, null, 'fatebinder', '{"atk_pct":0.04}', null, null, null, null, null, null),
('highroller_x5', 'highroller', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'High Roller', 'minor', 66, -1202, '{highroller_x3}', 'highroller', 60, null, 'fatebinder', '{"pen":0.035}', null, null, null, null, null, null),
('highroller_x6', 'highroller', 1, 63, 'The Last Table', 'You are the only one at it. You are losing.', 'multi', 0, 1, 'branch', 'High Roller', 'keystone', 0, -1292, '{highroller_x4,highroller_x5}', 'highroller', 65, null, 'fatebinder', '{"pen":0.075,"row:dmg":0.15,"row:same":0.2}', null, null, null, null, null, null),
('trickhand_fork_a', 'trickhand', 1, 64, 'Out the Window', null, 'multi', 0, 1, 'branch', 'Trickhand', 'fork', 248, 58, '{b_fatebinder_fork}', 'trickhand', 20, null, 'fatebinder', '{"evade:dmg":0.15}', null, null, null, null, 'trickhand_fork', null),
('trickhand_fork_b', 'trickhand', 1, 65, 'Down the Drainpipe', null, 'multi', 0, 1, 'branch', 'Trickhand', 'fork', 314, 58, '{b_fatebinder_fork}', 'trickhand', 20, null, 'fatebinder', '{"omen:back":0.4}', null, null, null, null, 'trickhand_fork', null),
('trickhand_n0', 'trickhand', 1, 66, 'Trickhand', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 476, -231, '{b_fatebinder_fork,trickhand_fork_a,trickhand_fork_b}', 'trickhand', 20, null, 'fatebinder', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('trickhand_k0', 'trickhand', 1, 67, 'Trickhand', null, 'multi', 0, 1, 'branch', 'Trickhand', 'notable', 590, -490, '{trickhand_n0}', 'trickhand', 20, null, 'fatebinder', '{"dodge":0.06}', null, 'trickhand_cap', null, null, null, null),
('trickhand_n1', 'trickhand', 1, 68, 'Trickhand', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 484, -534, '{trickhand_k0}', 'trickhand', 22, null, 'fatebinder', '{"dodge":0.015}', null, 'trickhand_cap', null, null, null, null),
('trickhand_m1', 'trickhand', 1, 69, 'Sits by the Door', null, 'multi', 0, 1, 'branch', 'Trickhand', 'notable', 440, -640, '{trickhand_n1}', 'trickhand', 20, null, 'fatebinder', '{"dodge":0.015,"res_all":0.02}', 'm_sits_by_the_door', 'trickhand_cap', null, null, null, null),
('trickhand_x1', 'trickhand', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 484, -746, '{trickhand_m1}', 'trickhand', 28, null, 'fatebinder', '{"dodge":0.024}', null, 'trickhand_cap', null, null, null, null),
('trickhand_grow', 'trickhand', 1, 71, 'Taverns You Cannot Enter', 'There is a drawing of you by the door. It is not even a good one.', 'multi', 0, 1, 'branch', 'Trickhand', 'grow', 590, -790, '{trickhand_x1}', 'trickhand', 30, null, 'fatebinder', '{"dodge":0.05}', null, 'trickhand_cap', null, null, null, '{"deed":"clean","goal":250,"steps":10}'),
('trickhand_x2', 'trickhand', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 696, -746, '{trickhand_grow}', 'trickhand', 32, null, 'fatebinder', '{"crit":0.024}', null, 'trickhand_cap', null, null, null, null),
('trickhand_m2', 'trickhand', 1, 73, 'Eleven Fingers', null, 'multi', 0, 1, 'branch', 'Trickhand', 'notable', 740, -640, '{trickhand_x2}', 'trickhand', 25, null, 'fatebinder', '{"crit":0.02,"atk_pct":0.025}', 'm_eleven_fingers', 'trickhand_cap', null, null, null, null),
('trickhand_n2', 'trickhand', 1, 74, 'Trickhand', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 696, -534, '{trickhand_m2,trickhand_k0}', 'trickhand', 25, null, 'fatebinder', '{"crit":0.02}', null, 'trickhand_cap', null, null, null, null),
('trickhand_cap', 'trickhand', 1, 75, 'It Was Never There', null, 'multi', 0, 1, 'branch', 'Trickhand', 'keystone', 590, -640, '{trickhand_k0,trickhand_grow}', 'trickhand', 35, null, 'fatebinder', '{"crit":0.08}', null, null, '{"hand:back":0.06}', 8, null, null),
('trickhand_x3', 'trickhand', 1, 76, 'A Card Behind the Ear', 'It is not your ear.', 'multi', 0, 1, 'branch', 'Trickhand', 'notable', 590, -908, '{trickhand_grow}', 'trickhand', 50, null, 'fatebinder', '{"dodge":0.04,"crit":0.04}', null, null, null, null, null, null),
('trickhand_x4', 'trickhand', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 524, -992, '{trickhand_x3}', 'trickhand', 55, null, 'fatebinder', '{"dodge":0.024}', null, null, null, null, null, null),
('trickhand_x5', 'trickhand', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Trickhand', 'minor', 656, -992, '{trickhand_x3}', 'trickhand', 60, null, 'fatebinder', '{"crit":0.024}', null, null, null, null, null, null),
('trickhand_x6', 'trickhand', 1, 79, 'Nobody Is Dealing', 'And still everybody has cards.', 'multi', 0, 1, 'branch', 'Trickhand', 'keystone', 590, -1082, '{trickhand_x4,trickhand_x5}', 'trickhand', 65, null, 'fatebinder', '{"crit":0.06,"hand:back":0.12,"row:dmg":0.08}', null, null, null, null, null, null),
('weirdkeeper_fork_a', 'weirdkeeper', 1, 80, 'Long Thread', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'fork', 445, 320, '{b_fatebinder_fork}', 'weirdkeeper', 20, null, 'fatebinder', '{"row:heal":0.06}', null, null, null, null, 'weirdkeeper_fork', null),
('weirdkeeper_fork_b', 'weirdkeeper', 1, 81, 'Strong Thread', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'fork', 511, 320, '{b_fatebinder_fork}', 'weirdkeeper', 20, null, 'fatebinder', '{"row:shield":0.08}', null, null, null, null, 'weirdkeeper_fork', null),
('weirdkeeper_n0', 'weirdkeeper', 1, 82, 'Weirdkeeper', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 814, 247, '{b_fatebinder_fork,weirdkeeper_fork_a,weirdkeeper_fork_b}', 'weirdkeeper', 20, null, 'fatebinder', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('weirdkeeper_k0', 'weirdkeeper', 1, 83, 'Weirdkeeper', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'notable', 1010, 110, '{weirdkeeper_n0}', 'weirdkeeper', 20, null, 'fatebinder', '{"heal_power":0.2}', null, 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_n1', 'weirdkeeper', 1, 84, 'Weirdkeeper', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 904, 66, '{weirdkeeper_k0}', 'weirdkeeper', 22, null, 'fatebinder', '{"heal_power":0.05}', null, 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_m1', 'weirdkeeper', 1, 85, 'Tea with Three Sugars', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'notable', 860, -40, '{weirdkeeper_n1}', 'weirdkeeper', 20, null, 'fatebinder', '{"heal_power":0.07,"mana_pct":0.03}', 'm_tea_with_three_sugars', 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_x1', 'weirdkeeper', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 904, -146, '{weirdkeeper_m1}', 'weirdkeeper', 28, null, 'fatebinder', '{"heal_power":0.08}', null, 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_grow', 'weirdkeeper', 1, 87, 'Yards of Wool', 'The cat has been told. The cat has its own view.', 'multi', 0, 1, 'branch', 'Weirdkeeper', 'grow', 1010, -190, '{weirdkeeper_x1}', 'weirdkeeper', 30, null, 'fatebinder', '{"heal_power":0.12}', null, 'weirdkeeper_cap', null, null, null, '{"deed":"party","goal":60,"steps":10}'),
('weirdkeeper_x2', 'weirdkeeper', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 1116, -146, '{weirdkeeper_grow}', 'weirdkeeper', 32, null, 'fatebinder', '{"hp_pct":0.06}', null, 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_m2', 'weirdkeeper', 1, 89, 'A Very Long Scarf', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'notable', 1160, -40, '{weirdkeeper_x2}', 'weirdkeeper', 25, null, 'fatebinder', '{"hp_pct":0.05,"res_all":0.02}', 'm_a_very_long_scarf', 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_n2', 'weirdkeeper', 1, 90, 'Weirdkeeper', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 1116, 66, '{weirdkeeper_m2,weirdkeeper_k0}', 'weirdkeeper', 25, null, 'fatebinder', '{"hp_pct":0.05}', null, 'weirdkeeper_cap', null, null, null, null),
('weirdkeeper_cap', 'weirdkeeper', 1, 91, 'Not That Thread', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'keystone', 1010, -40, '{weirdkeeper_k0,weirdkeeper_grow}', 'weirdkeeper', 35, null, 'fatebinder', '{"hp_pct":0.2}', null, null, '{"row:heal":0.03}', 8, null, null),
('weirdkeeper_x3', 'weirdkeeper', 1, 92, 'The Fourth Chair', 'They have kept it for you. You are in no hurry.', 'multi', 0, 1, 'branch', 'Weirdkeeper', 'notable', 1010, -308, '{weirdkeeper_grow}', 'weirdkeeper', 50, null, 'fatebinder', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('weirdkeeper_x4', 'weirdkeeper', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 944, -392, '{weirdkeeper_x3}', 'weirdkeeper', 55, null, 'fatebinder', '{"heal_power":0.08}', null, null, null, null, null, null),
('weirdkeeper_x5', 'weirdkeeper', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Weirdkeeper', 'minor', 1076, -392, '{weirdkeeper_x3}', 'weirdkeeper', 60, null, 'fatebinder', '{"hp_pct":0.06}', null, null, null, null, null, null),
('weirdkeeper_x6', 'weirdkeeper', 1, 95, 'End of the Ball', 'You find another one in your pocket.', 'multi', 0, 1, 'branch', 'Weirdkeeper', 'keystone', 1010, -482, '{weirdkeeper_x4,weirdkeeper_x5}', 'weirdkeeper', 65, null, 'fatebinder', '{"hp_pct":0.15,"row:heal":0.05,"hurt:taken":-0.08}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('just_as_i_thought', 'augur', 1, 'Just as I Thought', 'a blow wounds you', 'You strike back for 60% of your attack and recover 5% of your health.', 'A card was already in the air.', '{hit}', false, 12, 4, 'arcane', '{"hit":0.6,"heal":0.05}'),
('the_card_for_that', 'augur', 2, 'A Card for That', 'an announced blow comes', 'The blow is halved, the foe is left Cursed and you recover 6% of your mana.', 'It lands on the card. The card has seen this before.', '{heavy}', false, 18, 6, 'shadow', '{"brace":true,"mana":0.06,"opens":"cursed"}'),
('not_in_the_cards', 'augur', 3, 'Not in the Cards', 'a blow would kill you', 'Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'Death is only a card. This one goes back into the deck.', '{death}', false, 24, 999, 'arcane', '{"save":0.12,"shield":0.22}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'augur_'), 'augur', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('augur_role_doomreader', 'augur', 'class', 'Bad News Before Breakfast', 'Doomreader only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'doomreader', null, 19),
('augur_role_fatebinder', 'augur', 'class', 'An Honest Face', 'Fatebinder only. More attack.', 'atk_pct', 0.02, 8, 450, 10, 4, 'fatebinder', null, 20),
('study_m_it_is_all_in_your_face', 'augur', 'class', 'Study: It Is All in Your Face', 'The bonuses of the It Is All in Your Face mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_it_is_all_in_your_face', 20),
('study_m_stayed_at_home_that_day', 'augur', 'class', 'Study: Stayed at Home That Day', 'The bonuses of the Stayed at Home That Day mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_stayed_at_home_that_day', 21),
('study_m_nothing_left_to_lose', 'augur', 'class', 'Study: Nothing Left to Lose', 'The bonuses of the Nothing Left to Lose mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_nothing_left_to_lose', 22),
('study_m_cross_my_palm', 'augur', 'class', 'Study: Cross My Palm', 'The bonuses of the Cross My Palm mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_cross_my_palm', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('augur', 'class', 'Doomreader'),
('augur', 'class2', 'Fatebinder')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('augur_a', 5, 'mend', null, null, 0.1, null, 'Hides under the Bed'),
('augur_b', 5, 'blow', 2, 1, null, null, 'Knocks Over the Table')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_augur_a_0', 'class', 'augur', 0, 'Crosses the Road First', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_augur_a_1', 'class', 'augur', 1, 'Stares at the Corner', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_augur_a_2', 'class', 'augur', 2, 'Knew Before the Thunder', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_augur_a_3', 'class', 'augur', 3, 'Sits Where It Hurts', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_augur_a_4', 'class', 'augur', 4, 'Howls on the Fourth', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_augur_a_5', 'class', 'augur', 5, 'Hides under the Bed', 'Skill, every 5 turns: hides, comes back with dust on its nose and heals you for 10%.', 1, 'skill', '{"sk_augur_a":1}'),
('cls_augur_a_6', 'class', 'augur', 6, 'Seen Three Owners Off', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_augur_b_0', 'class2', 'augur', 0, 'Born on a Friday', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_augur_b_1', 'class2', 'augur', 1, 'Knows the Other Deck', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_augur_b_2', 'class2', 'augur', 2, 'Heads, Then Tails', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_augur_b_3', 'class2', 'augur', 3, 'Points with Its Nose', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_augur_b_4', 'class2', 'augur', 4, 'Bets on Itself', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_augur_b_5', 'class2', 'augur', 5, 'Knocks Over the Table', 'Skill, every 5 turns: knocks the table over for 200% damage.', 1, 'skill', '{"sk_augur_b":1}'),
('cls_augur_b_6', 'class2', 'augur', 6, 'Nine Lives, Some Left', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('unlucky_cat', 'Unlucky Cat', '🐈‍⬛', 'fighter', 'physical', 'crosses the path of', 0.45, 0.6, 0.4, 0, false, 13, 2900, 570, 'Everybody it has ever met has had bad luck. It would like to say that it was there first.', 12, 'augur')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_augur'), s.city, 'Augur trainer', s.kind, 'augur', s.area, s.x + -15, s.y + 3, null, s.sort + 7, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'augur', 'Augur trainer', f.kind, 'augur', f.area, 70, 24, 'A tent with a lamp in it. You were expected. The tea is cold, so you are late.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 44, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_augur', 'augur', 'A Bad Sign', 'Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.', 1, 'kill', 'thornrat', 4, 1, 15, 30, true, 1, 'augur')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('deck', 'Deck of Cards', 'deck', 2, true, false, 0.03, 0, 0, 0, 0, 1, 4, 'Two-handed: a deck of cards with sharp edges, thrown one at a time. It hits with your Spirit and half of your Intellect. +3% critical chance, reach 4.', 25, 'spirit', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('decks', 'Decks of cards', 'weapon', 'Decks of cards, for the Augur.', 35)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_deck_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'deck', t.armor_type, 'decks', t.prof_level,
       0, 0, t.spirit, 0, 0, t.dex, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Tavern Deck'), (2, 'Travelling Deck'), (3, 'Painted Deck'), (4, 'Lacquered Deck'), (5, 'Gilt-Edged Deck'), (6, 'Ivory Deck'), (7, 'Ebony Deck'), (8, 'Moon-Cut Deck'), (9, 'Prophet''s Deck'), (10, 'Final Deck')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_veil_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'They cannot see your face. It helps when you are guessing.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, 0, t.spirit, 0, 0, t.dex, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Linen Veil'), (2, 'Muslin Veil'), (3, 'Woollen Veil'), (4, 'Lace Veil'), (5, 'Beaded Veil'), (6, 'Velvet Veil'), (7, 'Silken Veil'), (8, 'Smoke Veil'), (9, 'Seer''s Veil'), (10, 'Unseen Veil')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, spirit, value, flavor, wtype, prof) values
('fifty_one_cards', 'Fifty-One Cards', 'weapon', 'trash', 1, 4, 1, 2, 'You do not know which one is missing. The deck does.', 'deck', 'decks') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, spirit, intellect, value, flavor, wtype, prof, prof_level, req_int) values
('uncles_marked_deck', 'Uncle''s Marked Deck', 'weapon', 'common', 6, 16, 3, 0, 39, 'He marked them so well that he could not read the marks.', 'deck', 'decks', 5, 3),
('solitaire', 'Solitaire', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'It has never come out. It will not come out today.', 'deck', 'decks', 10, 6),
('seven_jokers', 'Seven Jokers', 'weapon', 'common', 16, 40, 4, 1, 224, 'The rest of the deck does not find it funny.', 'deck', 'decks', 20, 9),
('the_queen_is_looking_away', 'The Queen Is Looking Away', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'In every deck she looks at you. In this one she knows something.', 'deck', 'decks', 30, 12),
('wet_cards', 'Wet Cards', 'weapon', 'common', 26, 64, 5, 1, 559, 'They stick together. That is loyalty.', 'deck', 'decks', 40, 14),
('what_was_under_the_cloth', 'What Was Under the Cloth', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'You lifted the corner. You put it down again.', 'deck', 'decks', 50, 17),
('a_marriage_in_spring', 'A Marriage in Spring', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'It says so on every card. There are fifty-two weddings.', 'deck', 'decks', 50, 20),
('the_king_has_a_knife', 'The King Has a Knife', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'He always had. People look at the crown.', 'deck', 'decks', 60, 23),
('thirteen_thirteen_thirteen', 'Thirteen, Thirteen, Thirteen', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'All the other cards have left.', 'deck', 'decks', 60, 26),
('ashes_of_a_better_hand', 'Ashes of a Better Hand', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'Somebody threw it in the fire. It would have won.', 'deck', 'decks', 70, 30),
('the_card_nobody_drew', 'The Card Nobody Drew', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'It has been at the bottom for four hundred years. It is not in a hurry.', 'deck', 'decks', 70, 33),
('the_rest_is_silence_and_spades', 'The Rest Is Silence and Spades', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'You turn them over, one after another. You stop smiling at the third.', 'deck', 'decks', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, spirit = excluded.spirit, intellect = excluded.intellect, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_int = excluded.req_int;

insert into public.zone_loot (zone_id, item_id, chance) values
('eastmarch_place', 'uncles_marked_deck', 0.02),
('lanternglade_place', 'solitaire', 0.02),
('kp_mossring', 'seven_jokers', 0.02),
('kp_kingbarrow', 'the_queen_is_looking_away', 0.02),
('kp_drownmist', 'wet_cards', 0.02),
('kp_greycloister', 'what_was_under_the_cloth', 0.02),
('geode_hollow_place', 'a_marriage_in_spring', 0.02),
('cp_pale_barrows', 'the_king_has_a_knife', 0.02),
('cp_sunkcrag', 'thirteen_thirteen_thirteen', 0.02),
('cp_obsidsands', 'ashes_of_a_better_hand', 0.02),
('cp_thornrime', 'the_card_nobody_drew', 0.02),
('cp_gnarl_old_hunt', 'the_rest_is_silence_and_spades', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'curios' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_deck'), 'shop_featherhat', 'shop_veil'), s.price, s.sort + 7
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('plank_' || r.tier, 3, 'essence_' || r.tier, 1), r.gold, r.tier, 550 + r.tier, 'woodworking', r.prof_level, 'arcane'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_deck') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 75, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_veil') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_deck'), 'shop_featherhat', 'shop_veil') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_deck'), 'shop_featherhat', 'shop_veil'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''hourkeeper'' then array[3,3,7,7,3,4,3]', 'when ''hourkeeper'' then array[3,3,7,7,3,4,3] when ''augur'' then array[2,3,6,5,3,8,3]');
select pg_temp.patch('public.class_name(text)', 'when ''hourkeeper'' then ''Hourkeeper''', 'when ''hourkeeper'' then ''Hourkeeper'' when ''augur'' then ''Augur''');
select pg_temp.patch('public.class_weapon(text)', 'when ''hourkeeper'' then ''kitchen_clock_hand''', 'when ''hourkeeper'' then ''kitchen_clock_hand'' when ''augur'' then ''fifty_one_cards''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''hourkeeper'' then 13', 'when ''hourkeeper'' then 13 when ''augur'' then 16');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''hourkeeper'' then 13', 'when ''hourkeeper'' then 13 when ''augur'' then 16');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''hourkeeper'' then 12 + c.level * 4', 'when ''hourkeeper'' then 12 + c.level * 4 when ''augur'' then 10 + c.level * 3');
-- A deck of cards hits with Spirit and half of Intellect; everything else that hits with Spirit takes half of Agility.
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''spirit'' then e_spi + e_agi * 0.5', 'when ''spirit'' then e_spi + case when wt = ''deck'' then e_int else e_agi end /* v0356 */ * 0.5');
insert into public.class_balance (class, dmg, hp) values ('augur', 1.25, 1.03) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('sure_dmg', 0.04, 'damage that every Certainty adds'),
  ('sure_doom', 0.04, 'Doomreader: how much more each of them adds'),
  ('omen_t1', 0.6, 'an omen for this turn: the part of the card it strikes with'),
  ('omen_t2', 1, 'the same for the next turn'),
  ('omen_t3', 1.5, 'the same for the turn after that'),
  ('omen_a', 1, 'the guess: it strikes'),
  ('omen_s', 1.4, 'the guess: it makes a special move'),
  ('omen_n', 1.5, 'the guess: it does nothing'),
  ('omen_written', 0.7, 'It Is Written: the part of its worth an omen comes true with'),
  ('omen_ring_a', 1.4, 'the same in the ring: the rival strikes plainly'),
  ('omen_ring_s', 1, 'the rival uses a skill'),
  ('omen_ring_n', 1.8, 'the rival does neither'),
  ('row_pair', 0.25, 'Fatebinder: what a row with a pair pays'),
  ('row_mix', 0.4, 'a row of three suits'),
  ('row_same', 0.75, 'a row of one suit'),
  ('sure_ring', 2, 'the Certainty an Augur enters the ring with'),
  ('toss_odds', 0.5, 'Double or Nothing: the odds without any Certainty'),
  ('toss_sure', 0.06, 'how much every Certainty adds to them'),
  ('toss_x', 2, 'what a won toss makes of the blows of the turn'),
  ('card_wait', 2, 'how many turns a played card stays out of the deck')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Hand, omens and rows: arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''remembrancer'' then ''past''', 'when ''doomreader'' then ''doom'' when ''fatebinder'' then ''luck''   /* v0356 */
    when ''remembrancer'' then ''past''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''hourkeeper'' then ''hours'' end', 'when cls = ''hourkeeper'' then ''hours'' when cls = ''augur'' then ''cards'' end');
select pg_temp.patch('public.cm_top(jsonb)', 'when ''hours'' then 6 + public.cm_x(cm, ''sand:cap'')::int', 'when ''cards'' then 5 + public.cm_x(cm, ''sure:cap'')::int when ''doom'' then 5 + public.cm_x(cm, ''sure:cap'')::int when ''luck'' then 5 + public.cm_x(cm, ''sure:cap'')::int /* v0356 */ when ''hours'' then 6 + public.cm_x(cm, ''sand:cap'')::int');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''hours'' then jsonb_build_object', '    when ''cards'' then jsonb_build_object(''name'', ''Certainty'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''doom'' then jsonb_build_object(''name'', ''Certainty'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''luck'' then jsonb_build_object(''name'', ''Certainty'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''hours'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''debt'', ''later'']', '''debt'', ''later'', ''sure'', ''omen'', ''hand'', ''deck'', ''row'', ''dice'', ''toss'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''debt:dmg'', ''later:dmg'')', '''debt:dmg'', ''later:dmg'', ''sure:dmg'', ''omen:dmg'', ''deck:dmg'', ''row:dmg'', ''dice:dmg'', ''toss:dmg'')');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''c'' = ''hourkeeper'' and x ? ''sand:start''', '  if cm ->> ''c'' = ''augur'' and x ? ''sure:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), public.cm_i(cm, ''n'') + (x ->> ''sure:start'')::int)); end if;   /* v0356 */
  if cm ->> ''c'' = ''hourkeeper'' and x ? ''sand:start''');
select pg_temp.patch('public.tune_map(uuid)', '''oath:pow'', ''later:dmg'']', '''oath:pow'', ''later:dmg'', ''dice:dmg'', ''dice:low'', ''omen:dmg'', ''row:dmg'']');

create or replace function public.sure_add(cm jsonb, p_n int) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return cm || jsonb_build_object('n', greatest(0, least(public.cm_top(cm), public.cm_i(cm, 'n') + p_n)));
end $$;
/* The suit of a card: Cups help, Blades cut, Suns burn, Moons are the rest. */
create or replace function public.card_suit(sk public.skills) returns text language plpgsql immutable as $$
begin
  return case when sk.mult = 0 then 'c' when sk.dmg_type = 'physical' then 'b' when sk.dmg_type in ('fire', 'lightning') then 's' else 'm' end;
end $$;
create or replace function public.hand_top(cm jsonb) returns int language plpgsql immutable set search_path = public as $$
begin
  return 3 + public.cm_x(cm, 'hand:size')::int;
end $$;
create or replace function public.jarr(j jsonb) returns text[] language plpgsql immutable as $$
begin
  return case when jsonb_typeof(j) = 'array' then array(select jsonb_array_elements_text(j)) else '{}'::text[] end;
end $$;
/* Cards from the deck into the hand: up to a full hand (p_n null) or p_n more. When the deck is empty, what has waited long enough in the discard is shuffled in. */
create or replace function public.hand_draw(cm jsonb, p_turn int, p_n int) returns jsonb language plpgsql volatile set search_path = public as $$
declare dk text[] := public.jarr(cm -> 'dk'); hd text[]; aw text[]; dc jsonb := coalesce(cm -> 'dc', '[]'::jsonb); pool text[]; need int;
begin
  hd := array(select x from unnest(public.jarr(cm -> 'hd')) x where x = any(dk));
  aw := array(select e ->> 's' from jsonb_array_elements(coalesce(cm -> 'aw', '[]'::jsonb)) e);
  need := coalesce(p_n, public.hand_top(cm) + public.cm_i(cm, 'dx') - cardinality(hd));
  for i in 1 .. need loop
    pool := array(select x from unnest(dk) x where not x = any(hd) and not x = any(aw) and not exists (select 1 from jsonb_array_elements(dc) e where e ->> 's' = x) order by x);
    if cardinality(pool) = 0 then
      pool := array(select e ->> 's' from jsonb_array_elements(dc) e where (e ->> 't')::int <= p_turn and e ->> 's' = any(dk) and not e ->> 's' = any(hd) and not e ->> 's' = any(aw) order by 1);
      exit when cardinality(pool) = 0;
      dc := coalesce((select jsonb_agg(e) from jsonb_array_elements(dc) e where not e ->> 's' = any(pool)), '[]'::jsonb);
    end if;
    hd := hd || pool[1 + floor(public.rnd() * cardinality(pool))::int];
  end loop;
  return (cm - 'dx') || jsonb_build_object('hd', to_jsonb(hd), 'dc', dc) || case when p_n is not null then jsonb_build_object('dx', public.cm_i(cm, 'dx') + p_n) else '{}'::jsonb end;
end $$;
/* A card leaves the hand; p_turn: when it may come back (null: it lies on the table as an omen). */
create or replace function public.hand_drop(cm jsonb, p_id text, p_turn int) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return cm || jsonb_build_object('hd', to_jsonb(array_remove(public.jarr(cm -> 'hd'), p_id)))
      || case when p_turn is null then '{}'::jsonb else jsonb_build_object('dc', coalesce(cm -> 'dc', '[]'::jsonb) || jsonb_build_array(jsonb_build_object('s', p_id, 't', p_turn))) end;
end $$;
/* A card comes back into the hand out of the discard. */
create or replace function public.hand_back(cm jsonb, p_id text) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return cm || jsonb_build_object('hd', to_jsonb(array_remove(public.jarr(cm -> 'hd'), p_id) || p_id),
    'dc', coalesce((select jsonb_agg(e) from jsonb_array_elements(coalesce(cm -> 'dc', '[]'::jsonb)) e where e ->> 's' <> p_id), '[]'::jsonb));
end $$;
/* What is not in the hand is not ready: 99 turns, for everything that asks how long a skill still takes. */
create or replace function public.hand_cds(cds jsonb, cm jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare hd text[] := public.jarr(cm -> 'hd');
begin
  return (coalesce(cds, '{}'::jsonb) - public.jarr(cm -> 'dk')) || coalesce((select jsonb_object_agg(x, 99) from unnest(public.jarr(cm -> 'dk')) x where not x = any(hd)), '{}'::jsonb);
end $$;
/* How many omens may wait at once. */
create or replace function public.omen_top(cm jsonb, lvl int) returns int language plpgsql immutable set search_path = public as $$
begin
  return case when lvl < 4 then 0 when lvl < 8 then 1 else 2 end + case when lvl < 4 then 0 else public.cm_x(cm, 'omen:count')::int end;
end $$;
/* What an omen is worth: how far ahead, and how bold. */
create or replace function public.omen_worth(cm jsonb, p_ahead int, p_what text, p_ring boolean) returns numeric language plpgsql stable set search_path = public as $$
begin
  return public.ct('omen_t' || p_ahead) * (1 + case when p_ahead >= 3 then public.cm_x(cm, 'omen:far') else 0 end) * public.ct(case when p_ring then 'omen_ring_' else 'omen_' end || p_what);
end $$;
/* An omen out of a card. null: the card foretells nothing (it calls a creature, or only lends strength). */
create or replace function public.omen_make(cm jsonb, sk public.skills, p_ahead int, p_what text, p_ring boolean) returns jsonb language plpgsql stable set search_path = public as $$
declare m numeric; k numeric := public.omen_worth(cm, p_ahead, p_what, p_ring) * (1 + public.cm_x(cm, 'omen:dmg') + coalesce((sk.fx ->> 'omen')::numeric, 0)); u numeric := public.omen_worth(cm, p_ahead, p_what, p_ring);
begin
  if sk.id is null or sk.summon is not null then return null; end if;
  m := sk.mult * greatest(1, sk.hits) + sk.dot_pct * sk.dot_turns * 0.6 + coalesce((sk.fx ->> 'held')::numeric, 0) * public.cm_i(cm, 'n');
  if sk.fx ? 'dice' and sk.mult > 0 then m := m * ((sk.fx -> 'dice' ->> 0)::numeric + (sk.fx -> 'dice' ->> 1)::numeric) / 2 * (1 + public.cm_x(cm, 'dice:dmg')); end if;
  if m <= 0 and sk.heal_pct <= 0 and sk.shield_pct <= 0 and sk.mana_pct <= 0 then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('s', sk.id, 'w', p_what, 'l', p_ahead, 'm', case when m > 0 then round(m * k, 4) end, 'h', case when sk.heal_pct > 0 then round(sk.heal_pct * u, 4) end,
    'd', case when sk.shield_pct > 0 then round(sk.shield_pct * u, 4) end, 'a', case when sk.mana_pct > 0 then round(sk.mana_pct * u, 4) end, 'dt', sk.dmg_type, 'cr', case when sk.crit then true end));
end $$;
/* What a row of three pays: {k: same / mix / pair, x}. */
create or replace function public.row_pay(cm jsonb, r text) returns jsonb language plpgsql stable set search_path = public as $$
declare a text := substr(r, 1, 1); b text := substr(r, 2, 1); c text := substr(r, 3, 1); k text;
begin
  if length(r) < 3 then return null; end if;
  k := case when a = b and b = c then 'same' when a <> b and b <> c and a <> c then 'mix' else 'pair' end;
  return jsonb_build_object('k', k, 'x', round(public.ct('row_' || k) + public.cm_x(cm, 'row:dmg') + public.cm_x(cm, 'row:' || k), 4));
end $$;
/* How likely a won toss is. */
create or replace function public.toss_odds(cm jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  return least(0.95, public.ct('toss_odds') + public.ct('toss_sure') * public.cm_i(cm, 'n') + public.cm_x(cm, 'toss:odds'));
end $$;
create or replace function public.toss_do(cm jsonb) returns jsonb language plpgsql volatile set search_path = public as $$
begin
  if public.rnd() < public.toss_odds(cm) then return cm || jsonb_build_object('fl', public.ct('toss_x') + public.cm_x(cm, 'toss:dmg')); end if;
  return cm || '{"fl": 0, "n": 0}';
end $$;
create or replace function public.act_free(act text) returns boolean language plpgsql immutable as $$
begin
  return act like 'order:%' or act like 'plan:%' or act like 'back:%' or act like 'omen:%' or act = 'call'
      or act in ('skill:plant_the_banner', 'skill:charge_with_it', 'skill:countermand', 'skill:stop_the_clock', 'skill:borrow_a_turn', 'skill:paid_in_sand',
                 'skill:it_is_written', 'skill:double_or_nothing', 'skill:another_three');
end $$;

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ->> ''c'' = ''hourkeeper'' then   /* v0355 */', '  if cm ->> ''c'' = ''augur'' then   /* v0356 */
    m := m * (1 + (public.ct(''sure_dmg'') + case when k = ''doom'' then public.ct(''sure_doom'') else 0 end + public.cm_x(cm, ''sure:dmg'')) * n) * coalesce((cm ->> ''fl'')::numeric, 1)
           * (1 + public.cm_x(cm, ''deck:dmg'') * greatest(0, jsonb_array_length(coalesce(cm -> ''dk'', ''[]''::jsonb)) - 5));
  end if;
  if cm ->> ''c'' = ''hourkeeper'' then   /* v0355 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ->> ''c'' = ''hourkeeper'' and dmg then   /* v0355 */', '  if cm ->> ''c'' = ''augur'' then   /* v0356 */
    if dmg then
      if sk.fx ? ''pour'' and n > 0 then
        m := m * (1 + (sk.fx ->> ''pour'')::numeric * n / (sk.mult * greatest(1, sk.hits)));
        lg := lg || to_jsonb(format(''All the Certainty goes into the blow: %s.'', n));
        cm := cm || ''{"n": 0}''; n := 0;
      end if;
      if sk.fx ? ''await'' then m := m * (1 + (sk.fx ->> ''await'')::numeric * jsonb_array_length(coalesce(cm -> ''aw'', ''[]''::jsonb)) / (sk.mult * greatest(1, sk.hits))); end if;
      if sk.fx ? ''dice'' then
        song := to_jsonb(least((sk.fx -> ''dice'' ->> 1)::numeric, (sk.fx -> ''dice'' ->> 0)::numeric + public.cm_x(cm, ''dice:low'')));
        song := to_jsonb(round((song::text)::numeric + ((sk.fx -> ''dice'' ->> 1)::numeric - (song::text)::numeric) * public.rnd()::numeric, 2));
        m := m * (song::text)::numeric * (1 + public.cm_x(cm, ''dice:dmg''));
        lg := lg || to_jsonb(format(''The dice say %s%%.'', round(100 * (song::text)::numeric)));
      end if;
    end if;
    if k = ''luck'' then
      cm := cm || jsonb_build_object(''rw'', coalesce(cm ->> ''rw'', '''') || public.card_suit(sk));
      song := public.row_pay(cm, cm ->> ''rw'');
      if song is not null then
        cm := cm || jsonb_build_object(''rw'', '''', ''rf'', song -> ''x'');
        if song ->> ''k'' = ''same'' then lg := lg || to_jsonb(format(''The row is closed, all of one suit: +%s%%.'', round(100 * (song ->> ''x'')::numeric)));
        elsif song ->> ''k'' = ''mix'' then lg := lg || to_jsonb(format(''The row is closed, no suit twice: +%s%%, and one card more.'', round(100 * (song ->> ''x'')::numeric)));
          rid := rid || ''[{"t": "draw", "n": 1}]''::jsonb;
        else lg := lg || to_jsonb(format(''The row is closed, with a pair: +%s%%.'', round(100 * (song ->> ''x'')::numeric))); end if;
        if public.cm_x(cm, ''row:heal'') > 0 then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''heal'', ''p'', public.cm_x(cm, ''row:heal''))); end if;
        if public.cm_x(cm, ''row:shield'') > 0 then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''shield'', ''p'', public.cm_x(cm, ''row:shield''))); end if;
      end if;
      if dmg and cm ? ''rf'' then m := m * (1 + (cm ->> ''rf'')::numeric); cm := cm - ''rf''; end if;
    end if;
  end if;
  if cm ->> ''c'' = ''hourkeeper'' and dmg then   /* v0355 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', 'if cm ->> ''c'' in (''marshal'', ''hourkeeper'') and dmg', 'if cm ->> ''c'' in (''marshal'', ''hourkeeper'', ''augur'') and dmg');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ->> ''c'' = ''hourkeeper'' and kind = ''skill'' then   /* v0355 */', '  if cm ->> ''c'' = ''augur'' and kind = ''skill'' then   /* v0356 */
    if sk.fx ? ''sure'' then cm := public.sure_add(cm, (sk.fx ->> ''sure'')::int); end if;
    if sk.fx ? ''draw'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''draw'', ''n'', sk.fx -> ''draw'')); end if;
  end if;
  if cm ->> ''c'' = ''hourkeeper'' and kind = ''skill'' then   /* v0355 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''pour''', '    when cm ->> ''k'' = ''luck'' and length(cm ->> ''rw'') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> ''rw'') || public.card_suit(sk)) ->> ''k'' = ''same'' then 66   /* v0356 */
    when cm ->> ''c'' = ''augur'' and sk.fx ? ''pour'' and public.cm_i(cm, ''n'') >= 4 then 64
    when cm ->> ''k'' = ''luck'' and length(cm ->> ''rw'') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> ''rw'') || public.card_suit(sk)) ->> ''k'' = ''mix'' then 60
    when cm ->> ''c'' = ''augur'' and sk.fx ? ''await'' and jsonb_array_length(coalesce(cm -> ''aw'', ''[]''::jsonb)) >= 2 then 56
    when cm ->> ''c'' = ''augur'' and sk.fx ? ''sure'' and sk.mult = 0 and public.cm_i(cm, ''n'') < 3 then 40
    when cm ->> ''c'' = ''hourkeeper'' and sk.fx ? ''pour''');

-- ---------------------------------------------------------------------------------------------------------------
-- 4b. Headgear of the classes that wear plate or cloth: it counts as what they wear (every line was copied from a light hat)
-- ---------------------------------------------------------------------------------------------------------------
with k(line, base) as (values ('shop_blindfold', 'shop_heavy_head'), ('shop_plumehelm', 'shop_heavy_head'), ('shop_nightcap', 'shop_robe_head'), ('shop_veil', 'shop_robe_head')),
     n as (select k.line || '_' || g id, k.base || '_' || g base from k, generate_series(1, 10) g)
update public.item_templates t set armor_type = b.armor_type, prof = b.prof, def = b.def
  from n join public.item_templates b on b.id = n.base where t.id = n.id;
with k(line, base) as (values ('shop_blindfold', 'shop_heavy_head'), ('shop_plumehelm', 'shop_heavy_head'), ('shop_nightcap', 'shop_robe_head'), ('shop_veil', 'shop_robe_head')),
     n as (select 'r_' || k.line || '_' || g id, 'r_' || k.base || '_' || g base from k, generate_series(1, 10) g)
update public.recipes r set inputs = case when n.id like 'r\_shop\_blindfold%' then jsonb_build_object('ingot_' || r.tier, 3, 'leather_' || r.tier, 1) else b.inputs end, prof = b.prof, station = b.station
  from n join public.recipes b on b.id = n.base where r.id = n.id;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* The cards of a deck: every equipped skill, and two plain ones while it has fewer than five. */
create or replace function public.deck_of(b public.battles) returns text[] language plpgsql stable set search_path = public as $$
begin
  return (with s as (select k.id, k.scope, k.fx from public.battle_skills(b) k)
          select coalesce(array_agg(s.id order by s.id), '{}') from s where s.scope <> 'kit' or (s.fx ? 'plain' and (select count(*) from s o where o.scope <> 'kit') < 5));
end $$;
/* A turn begins: the coin is forgotten and the hand is full again. */
create or replace function public.hand_begin(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b) - 'fl';
begin
  if not cm ? 'dk' then cm := cm || jsonb_build_object('dk', to_jsonb(public.deck_of(b)), 'hd', '[]'::jsonb, 'dc', '[]'::jsonb); end if;
  cm := public.hand_draw(cm, b.turn, null);
  b.skill_cds := public.hand_cds(b.skill_cds, cm);
  return public.b_cm_set(b, cm);
end $$;
/* What the foe is about to do in this turn: s a special move, n nothing at all, a a plain blow. */
create or replace function public.foe_does(b public.battles) returns text language plpgsql stable set search_path = public as $$
declare ms jsonb := coalesce(b.m_state, '{}'::jsonb);
begin
  if coalesce((ms ->> 'rising')::boolean, false) or (ms ->> 'cl')::int = b.turn or (ms -> 'po' ->> 'k')::int = b.turn or public.m_breath(ms, b.turn)
     or (b.stunned and b.turn >= coalesce((ms ->> 'stun_ok')::int, 0)) then return 'n'; end if;
  if b.group_id is null and b.distance > b.m_reach and not ms ? 'hold' then return 'n'; end if;
  return case when public.foe_move(b) is not null then 's' else 'a' end;
end $$;
/* The same some turns ahead, as far as anybody can know it (for heroes on instinct). */
create or replace function public.foe_will(b public.battles, p_ahead int) returns text language plpgsql stable set search_path = public as $$
declare ms jsonb := coalesce(b.m_state, '{}'::jsonb); t int := b.turn + p_ahead - 1; ev int := coalesce((ms ->> 'every')::int, 0);
begin
  if p_ahead <= 1 then return public.foe_does(b); end if;
  if b.group_id is null and b.distance - (p_ahead - 1) * 2 > b.m_reach then return 'n'; end if;
  if (b.monster_heavy is not null and t % b.monster_heavy = 0) or (ev > 0 and jsonb_array_length(coalesce(ms -> 'moves', '[]'::jsonb)) > 0 and t % ev = 0) or (p_ahead = 2 and ms ->> 'next' = 'windup') then return 's'; end if;
  return 'a';
end $$;
/* A part of an omen. */
create or replace function public.omen_part(o jsonb, p numeric) returns jsonb language plpgsql immutable as $$
begin
  return o || coalesce((select jsonb_object_agg(e.key, round((e.value::text)::numeric * p, 4)) from jsonb_each(o) e where e.key in ('m', 'h', 'd', 'a')), '{}'::jsonb);
end $$;
/* An omen has come true. */
create or replace function public.omen_true(b public.battles, o jsonb) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); rid jsonb := '[]'::jsonb; nm text := (select s.name from public.skills s where s.id = o ->> 's'); x numeric;
begin
  b := public.b_cm_set(b, public.sure_add(cm, 1));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_omen_true', jsonb_build_array(nm), format('It comes true: %s.', nm));
  if o ? 'm' then b := public.battle_hit(b, (o ->> 'm')::numeric * coalesce((b.hero ->> 'skill_power')::numeric, 1), coalesce((o ->> 'cr')::boolean, false), 'Just as foretold, it hits', o ->> 'dt'); end if;
  x := coalesce((o ->> 'h')::numeric, 0) + public.cm_x(cm, 'omen:heal'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', x)); end if;
  x := coalesce((o ->> 'd')::numeric, 0) + public.cm_x(cm, 'omen:shield'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', x)); end if;
  x := coalesce((o ->> 'a')::numeric, 0) + public.cm_x(cm, 'omen:mana'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', x)); end if;
  if rid <> '[]'::jsonb then b := public.cm_apply(b, rid); end if;
  return b;
end $$;
/* The foe is about to act: every omen comes a turn nearer, and those that are due are held against what it does. */
create or replace function public.omen_judge(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); w text := public.foe_does(b); o jsonb; due jsonb := '[]'::jsonb; keep jsonb := '[]'::jsonb; nm text; sk public.skills; g int;
begin
  for o in select * from jsonb_array_elements(coalesce(cm -> 'aw', '[]'::jsonb)) loop
    if (o ->> 'l')::int <= 1 then due := due || jsonb_build_array(o); else keep := keep || jsonb_build_array(o || jsonb_build_object('l', (o ->> 'l')::int - 1)); end if;
  end loop;
  cm := case when keep = '[]'::jsonb then cm - 'aw' else cm || jsonb_build_object('aw', keep) end;
  b := public.b_cm_set(b, cm);
  for o in select * from jsonb_array_elements(due) loop
    cm := public.b_cm(b);
    if o ->> 'w' = w then
      b := public.b_cm_set(b, public.hand_drop(cm, o ->> 's', b.turn + 1));
      if b.status = 'active' then b := public.omen_true(b, o); end if;
      continue;
    end if;
    select * into sk from public.skills s where s.id = o ->> 's'; nm := sk.name;
    if cm ->> 'k' = 'luck' then
      b := public.b_cm_set(b, cm || jsonb_build_object('hd', cm -> 'hd' || to_jsonb(o ->> 's')));
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_omen_back', jsonb_build_array(nm), format('It does not come true. %s goes back into the hand, and nobody has seen anything.', nm));
      g := least(b.max_mana - b.mana, round(sk.mana * public.cm_x(cm, 'omen:back')))::int;
      if g > 0 then b.mana := b.mana + g; end if;
    else
      b := public.b_cm_set(b, public.hand_drop(case when public.cm_x(cm, 'omen:keep') > 0 then cm else public.sure_add(cm, -1) end, o ->> 's', b.turn + 1));
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_omen_false', jsonb_build_array(nm), format('It does not come true: %s.', nm));
    end if;
  end loop;
  if due <> '[]'::jsonb then b.skill_cds := public.hand_cds(b.skill_cds, public.b_cm(b)); end if;
  return b;
end $$;
/* Everything of an Augur that takes no turn: omen:<card>:<1 to 3>:<a, s or n> and the three skills that are no cards. */
create or replace function public.omen_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); lvl int := coalesce((b.hero ->> 'level')::int, 1); cid text; k int; w text; s public.skills; o jsonb; top int;
begin
  if b.hero ->> 'class' is distinct from 'augur' or cm is null or act !~ '^(omen:[a-z0-9_]+:[1-3]:[asn]|skill:(it_is_written|double_or_nothing|another_three))$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if b.status <> 'active' then return b; end if;
  if act like 'omen:%' then
    cid := split_part(act, ':', 2); k := split_part(act, ':', 3)::int; w := split_part(act, ':', 4); top := public.omen_top(cm, lvl);
    if top = 0 then raise exception 'You read omens from level 4' using detail = public.err_ev('e_omen_level', jsonb_build_array(4)); end if;
    if k = 3 and lvl < 8 then raise exception 'You see that far from level 8' using detail = public.err_ev('e_omen_far', jsonb_build_array(8)); end if;
    if public.cm_i(cm, 'ot') = b.turn then raise exception 'One omen a turn is enough' using detail = public.err_ev('e_omen_once', '[]'::jsonb); end if;
    if jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) >= top then raise exception 'There is no room on the table: % omens are waiting', top using detail = public.err_ev('e_omen_full', jsonb_build_array(top)); end if;
    if not cid = any(public.jarr(cm -> 'hd')) then raise exception 'That card is not in your hand' using detail = public.err_ev('e_hand_none', '[]'::jsonb); end if;
    select * into s from public.battle_skills(b) x where x.id = cid;
    o := public.omen_make(cm, s, k, w, false);
    if o is null then raise exception 'That card says nothing about tomorrow' using detail = public.err_ev('e_omen_mute', '[]'::jsonb); end if;
    if b.mana < s.mana then raise exception 'You need % mana for that', s.mana using detail = public.err_ev('e_omen_mana', jsonb_build_array(s.mana)); end if;
    b.mana := b.mana - s.mana;
    cm := public.hand_drop(cm, cid, null) || jsonb_build_object('ot', b.turn, 'aw', coalesce(cm -> 'aw', '[]'::jsonb) || jsonb_build_array(o));
    b.skill_cds := public.hand_cds(b.skill_cds, cm);
    b := public.b_cm_set(b, cm);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_omen_lay', jsonb_build_array(s.name), format('%s goes face down on the table.', s.name));
    return b;
  end if;
  select * into s from public.battle_skills(b) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  if s.fx ? 'written' and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) = 0 then raise exception 'Nothing has been foretold yet' using detail = public.err_ev('e_omen_none', '[]'::jsonb); end if;
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  if s.fx ? 'written' then
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_omen_written', '[]'::jsonb, 'It is written, and so it happens.');
    b := public.b_cm_set(b, cm - 'aw');
    for o in select * from jsonb_array_elements(cm -> 'aw') loop
      b := public.b_cm_set(b, public.hand_drop(public.b_cm(b), o ->> 's', b.turn + 1));
      if b.status = 'active' then b := public.omen_true(b, public.omen_part(o, public.ct('omen_written'))); end if;
    end loop;
  elsif s.fx ? 'toss' then
    cm := public.toss_do(cm); b := public.b_cm_set(b, cm);
    if (cm ->> 'fl')::numeric > 0 then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_toss_won', '[]'::jsonb, 'The coin lands the right way up: everything counts double this turn.');
    else b.log := b.log || public.log_ev(b.turn, 'hero', 'l_toss_lost', '[]'::jsonb, 'The coin lands the wrong way up: nothing counts this turn.'); end if;
  else
    cm := public.hand_redeal(cm, b.turn); b := public.b_cm_set(b, cm);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hand_new', '[]'::jsonb, 'Those three go away. Another three come.');
  end if;
  b.skill_cds := public.hand_cds(b.skill_cds, public.b_cm(b));
  return b;
end $$;
/* The whole hand goes away and a new one is drawn. The old cards come back only when nothing else is left. */
create or replace function public.hand_redeal(cm jsonb, p_turn int) returns jsonb language plpgsql volatile set search_path = public as $$
declare x text; n int := greatest(public.hand_top(cm), cardinality(public.jarr(cm -> 'hd')));
begin
  foreach x in array public.jarr(cm -> 'hd') loop cm := public.hand_drop(cm, x, p_turn + 1); end loop;
  cm := public.hand_draw(cm, p_turn, null);
  -- A deck too thin for a second hand: some of the old cards after all.
  if cardinality(public.jarr(cm -> 'hd')) < n then cm := public.hand_draw(cm, p_turn + 1, null); end if;
  return cm;
end $$;
-- Every skill of an Augur is a card, whatever its cooldown was meant to be: at the start of a fight none has to wait.
select pg_temp.patch('public.battle_tempo_on_insert()', '            where k.mult > 0 and', '            where new.hero ->> ''class'' is distinct from ''augur'' /* v0356 */ and k.mult > 0 and');
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.h_state -> ''cm'' ->> ''c'' = ''hourkeeper'' then b := public.hour_begin(b); end if;   /* v0355 */', '  if b.h_state -> ''cm'' ->> ''c'' = ''hourkeeper'' then b := public.hour_begin(b); end if;   /* v0355 */
  if b.h_state -> ''cm'' ->> ''c'' = ''augur'' then b := public.hand_begin(b); end if;   /* v0356 */');
select pg_temp.patch('public.battle_monster_turn(public.battles)', '  if b.status = ''active'' and b.h_state -> ''cm'' ? ''du''', '  if b.status = ''active'' and b.h_state -> ''cm'' ? ''aw'' and b.group_id is null then b := public.omen_judge(b); end if;   /* v0356 */
  if b.status = ''active'' and b.h_state -> ''cm'' ? ''du''');
/* The same in a party fight: before the foe's strikes. */
create or replace function public.party_omens(g public.party_fights) returns public.party_fights language plpgsql security definer set search_path = public as $$
declare b public.battles; n0 int;
begin
  for b in select * from public.battles where group_id = g.id and status = 'active' and h_state -> 'cm' ? 'aw' order by id for update loop
    b := public.party_pull(b, g);
    n0 := jsonb_array_length(b.log);
    b := public.omen_judge(b);
    g := public.party_copy_log(g, b, n0);
    g.monster_hp := b.monster_hp; g.monster_max_hp := b.monster_max_hp;
    g := public.party_push(g, b);
    g.m_state := coalesce(b.m_state, '{}'::jsonb);
    if b.status = 'won' then b.status := 'active'; perform public.battle_save(b); return public.party_finish(g, 'won'); end if;
    perform public.battle_save(b);
  end loop;
  return g;
end $$;
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '  weak := g.m_weak_turns;
', '  g := public.party_omens(g);   /* v0356 */
  if g.status <> ''active'' then return g; end if;
  weak := g.m_weak_turns;
');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''later'' then   /* v0355 */', '    elsif t = ''draw'' then   /* v0356 */
      b := public.b_cm_set(b, public.hand_draw(public.b_cm(b), b.turn, (x ->> ''n'')::int));
    elsif t = ''later'' then   /* v0355 */');

/* Which of their cards an Augur on instinct may play now. */
create or replace function public.card_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'augur' then return true; end if;
  if s.scope = 'kit' and not s.fx ? 'plain' then return false; end if;   -- done for free (omen_instinct)
  if s.fx ? 'pour' then return public.cm_i(public.b_cm(b), 'n') >= 3 or b.monster_hp < public.hn(b, 'atk') * s.mult; end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.hour_wise(b, s)   /* v0355 */', '     and public.hour_wise(b, s)   /* v0355 */
     and public.card_wise(b, s)   /* v0356 */');
/* An Augur on instinct: omens, the coin and a new hand, before they act. */
create or replace function public.omen_instinct(inout b public.battles, inout act text) language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); lvl int := coalesce((b.hero ->> 'level')::int, 1); atk numeric := greatest(1, public.hn(b, 'atk')); ro text := b.hero ->> 'role'; s public.skills; cost int := 0; w text; v numeric; best numeric := 0; k0 int := 0; w0 text;
        calm boolean := act not in ('bandage', 'potion', 'retreat'); n int;
begin
  if ro = 'fatebinder' and lvl >= 10 and act = 'attack' and coalesce((b.skill_cds ->> 'another_three')::int, 0) = 0 and jsonb_array_length(coalesce(cm -> 'dk', '[]'::jsonb)) > 4 and b.monster_hp > atk then
    b := public.omen_act(b, 'skill:another_three'); act := coalesce('skill:' || public.pick_skill(b), 'attack'); cm := public.b_cm(b);
  end if;
  if act like 'skill:%' then cost := coalesce((select x.mana from public.battle_skills(b) x where x.id = substr(act, 7)), 0); end if;
  if lvl >= 4 and calm and public.cm_i(cm, 'ot') <> b.turn and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) < public.omen_top(cm, lvl) and b.monster_hp > atk * 1.5 then
    select x.* into s from public.battle_skills(b) x where x.id = any(public.jarr(cm -> 'hd')) and 'skill:' || x.id <> act and x.summon is null and x.mult > 0 and not x.fx ? 'pour' and x.mana + cost <= b.mana
     order by (x.mult * greatest(1, x.hits) + x.dot_pct * x.dot_turns * 0.6) * (1 + coalesce((x.fx ->> 'omen')::numeric, 0)) desc, x.id limit 1;
    if s.id is not null then
      for k in 1 .. case when lvl >= 8 then 3 else 2 end loop
        exit when k > 1 and b.monster_hp < atk * 2.2 * (k - 1);
        w := public.foe_will(b, k);
        if k = 1 and w = 'a' and act like 'skill:%' and exists (select 1 from public.battle_skills(b) x where x.id = substr(act, 7) and x.stun) and b.turn >= coalesce((b.m_state ->> 'stun_ok')::int, 0) then w := 'n'; end if;
        v := public.omen_worth(cm, k, w, false) / sqrt(k);
        if v > best then best := v; k0 := k; w0 := w; end if;
      end loop;
      if k0 > 0 then b := public.omen_act(b, 'omen:' || s.id || ':' || k0 || ':' || w0); cm := public.b_cm(b); end if;
    end if;
  end if;
  n := jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb));
  if ro = 'doomreader' and lvl >= 10 and n > 0 and coalesce((b.skill_cds ->> 'it_is_written')::int, 0) = 0 then
    v := (select sum((e ->> 'm')::numeric) from jsonb_array_elements(cm -> 'aw') e);
    if n >= 2 or v * atk >= b.monster_hp then b := public.omen_act(b, 'skill:it_is_written'); if b.status <> 'active' then return; end if; end if;
  end if;
  if ro = 'fatebinder' and lvl >= 10 and act like 'skill:%' and coalesce((b.skill_cds ->> 'double_or_nothing')::int, 0) = 0 and public.toss_odds(cm) >= 0.6 and b.monster_hp > atk * 1.5
     and exists (select 1 from public.battle_skills(b) x where x.id = substr(act, 7) and x.mult * greatest(1, x.hits) >= 1.4) then
    b := public.omen_act(b, 'skill:double_or_nothing');
    if (public.b_cm(b) ->> 'fl')::numeric = 0 then   -- a lost toss: help yourself instead, if there is a card for it
      act := coalesce((select 'skill:' || x.id from public.battle_skills(b) x where x.id = any(public.jarr(public.b_cm(b) -> 'hd')) and x.mult = 0 and x.mana <= b.mana and (x.heal_pct > 0 or x.shield_pct > 0 or x.buff_k is not null) and not x.guard order by x.heal_pct desc limit 1), act);
    end if;
  end if;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0355(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0355; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare r record; cm jsonb; cid text; s public.skills; c0 int; p numeric;
begin
  if act like 'omen:%' or act in ('skill:it_is_written', 'skill:double_or_nothing', 'skill:another_three') then return public.omen_act(b, act); end if;
  if b.hero ->> 'class' is distinct from 'augur' or b.status <> 'active' or public.b_cm(b) is null or act like 'target:%' or act = 'flee' then return public.battle_act_v0355(b, act); end if;
  if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
  if b.mode = 'auto' and act not like '%@%' then
    select * into r from public.omen_instinct(b, act); b := r.b; act := r.act;
    if b.status <> 'active' then return b; end if;
  end if;
  if act not like 'skill:%' then return public.battle_act_v0355(b, act); end if;
  -- A card is played: it leaves the hand first, because the next turn may begin (and draw) before this call is over.
  cid := split_part(substr(act, 7), '@', 1); cm := public.b_cm(b);
  if not cid = any(public.jarr(cm -> 'dk')) then return public.battle_act_v0355(b, act); end if;
  if not cid = any(public.jarr(cm -> 'hd')) then raise exception 'That card is not in your hand' using detail = public.err_ev('e_hand_none', '[]'::jsonb); end if;
  select * into s from public.battle_skills(b) x where x.id = cid;
  c0 := (select x.cooldown from public.skills x where x.id = s.id);
  p := public.soft_up(public.hn(b, 'cdr') + case s.kind when 'magic' then public.hn(b, 'cdr_magic') when 'physical' then public.hn(b, 'cdr_skill') else greatest(public.hn(b, 'cdr_magic'), public.hn(b, 'cdr_skill')) end, 0.5) + public.cm_x(cm, 'hand:back');
  b := public.b_cm_set(b, public.hand_drop(cm, cid, b.turn + greatest(1, public.ct('card_wait')::int + s.cooldown - c0)));
  b := public.battle_act_v0355(b, act);
  cm := public.b_cm(b);
  if b.status = 'active' and p > 0 and public.rnd() < p and exists (select 1 from jsonb_array_elements(cm -> 'dc') e where e ->> 's' = cid) then
    b := public.b_cm_set(b, public.hand_back(cm, cid));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_hand_back', jsonb_build_array(s.name), format('%s is back in the hand. Nobody saw how.', s.name));
  end if;
  b.skill_cds := public.hand_cds(b.skill_cds, public.b_cm(b));
  return b;
end $$;

-- How hard a card would hit this rival: its strength less what the rival's armor takes off every single blow. For instinct only.
create or replace function public.card_worth(a jsonb, t jsonb, s public.skills) returns numeric language plpgsql stable set search_path = public as $$
begin
  return greatest(1, s.hits) * greatest(0.02, s.mult * (1 - coalesce((t -> 'res' ->> s.dmg_type)::numeric, 0)) - public.pvp_fn(t, 'def') / 4 / greatest(1, public.pvp_fn(a, 'atk')))
       + s.dot_pct * s.dot_turns * 0.5;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''remembrancer'' then 2.45', 'when ''doomreader'' then 2.15 when ''fatebinder'' then 3.05 /* v0356 */ when ''remembrancer'' then 2.45');
-- Duels get shorter with the levels, and a hand of cards needs a few turns to show what it can do.
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', 'case c.role when ''remembrancer'' then', 'case when c.class = ''augur'' then greatest(0.5, least(1.1, 0.35 + public.pvp_fn(f, ''level'') * 0.016)) /* v0356 */ else 1 end * case c.role when ''remembrancer'' then');
create or replace function public.deck_of_p(p_id uuid) returns text[] language plpgsql stable set search_path = public as $$
begin
  return (with s as (select k.id, k.scope, k.fx from public.pvp_skills(p_id) k)
          select coalesce(array_agg(s.id order by s.id), '{}') from s where s.scope <> 'kit' or (s.fx ? 'plain' and (select count(*) from s o where o.scope <> 'kit') < 5));
end $$;
create or replace function public.hand_begin_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := (f -> 'cm') - 'fl';
begin
  if not cm ? 'dk' then cm := public.sure_add(cm, public.ct('sure_ring')::int) || jsonb_build_object('dk', to_jsonb(public.deck_of_p((f ->> 'id')::uuid)), 'hd', '[]'::jsonb, 'dc', '[]'::jsonb); end if;
  cm := public.hand_draw(cm, (p.state ->> 'round')::int, null);
  return public.pvp_put(p, i, jsonb_build_object('cm', cm, 'cds', public.hand_cds(f -> 'cds', cm)));
end $$;
create or replace function public.omen_true_p(p public.pvp_fights, i int, ti int, o jsonb) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; rid jsonb := '[]'::jsonb; x numeric; nm text := (select s.name from public.skills s where s.id = o ->> 's');
begin
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.sure_add(cm, 1)));
  p := public.pvp_say(p, f ->> 'side', format('%s has foretold it: %s comes true.', f ->> 'name', nm));
  if o ? 'm' and ti is not null and p.state -> 'f' -> ti ->> 'out' is null then p := public.pvp_check_end(public.pvp_hit(p, i, ti, (o ->> 'm')::numeric, coalesce((o ->> 'cr')::boolean, false), format('Just as %s foretold, it hits', f ->> 'name'), o ->> 'dt')); end if;
  x := coalesce((o ->> 'h')::numeric, 0) + public.cm_x(cm, 'omen:heal'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', x)); end if;
  x := coalesce((o ->> 'd')::numeric, 0) + public.cm_x(cm, 'omen:shield'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', x)); end if;
  x := coalesce((o ->> 'a')::numeric, 0) + public.cm_x(cm, 'omen:mana'); if x > 0 then rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', x)); end if;
  if rid <> '[]'::jsonb and p.status = 'active' then p := public.cm_apply_p(p, i, ti, rid); end if;
  return p;
end $$;
/* Fighter j is about to do something for the first time in their turn: every omen that lies on them comes a turn nearer, and those that are due are held against it. */
create or replace function public.omen_judge_p(p public.pvp_fights, j int, w text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare rd int := (p.state ->> 'round')::int; i int; f jsonb; cm jsonb; o jsonb; due jsonb; keep jsonb; nm text; sk public.skills;
begin
  if (p.state -> 'f' -> j ->> 'oj')::int = rd then return p; end if;
  p := public.pvp_put(p, j, jsonb_build_object('oj', rd));
  for i in select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(x, ord) where e.x ->> 'out' is null and e.x -> 'cm' ? 'aw' and e.x ->> 'side' <> p.state -> 'f' -> j ->> 'side' loop
    f := p.state -> 'f' -> i; cm := f -> 'cm'; due := '[]'::jsonb; keep := '[]'::jsonb;
    for o in select * from jsonb_array_elements(cm -> 'aw') loop
      if (o ->> 'to')::int <> j then keep := keep || jsonb_build_array(o);
      elsif (o ->> 'l')::int <= 1 then due := due || jsonb_build_array(o);
      else keep := keep || jsonb_build_array(o || jsonb_build_object('l', (o ->> 'l')::int - 1)); end if;
    end loop;
    p := public.pvp_put(p, i, jsonb_build_object('cm', case when keep = '[]'::jsonb then cm - 'aw' else cm || jsonb_build_object('aw', keep) end));
    for o in select * from jsonb_array_elements(due) loop
      cm := p.state -> 'f' -> i -> 'cm';
      if o ->> 'w' = w then
        p := public.pvp_put(p, i, jsonb_build_object('cm', public.hand_drop(cm, o ->> 's', rd + 1)));
        if p.status = 'active' then p := public.omen_true_p(p, i, j, o); end if;
        continue;
      end if;
      select * into sk from public.skills s where s.id = o ->> 's'; nm := sk.name;
      if cm ->> 'k' = 'luck' then
        p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('hd', cm -> 'hd' || to_jsonb(o ->> 's')),
               'mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(p.state -> 'f' -> i, 'mana') + round(sk.mana * public.cm_x(cm, 'omen:back')))));
        p := public.pvp_say(p, f ->> 'side', format('%s was wrong about %s, and takes the card back.', f ->> 'name', p.state -> 'f' -> j ->> 'name'));
      else
        p := public.pvp_put(p, i, jsonb_build_object('cm', public.hand_drop(case when public.cm_x(cm, 'omen:keep') > 0 then cm else public.sure_add(cm, -1) end, o ->> 's', rd + 1)));
        p := public.pvp_say(p, f ->> 'side', format('%s was wrong about %s: %s does not come true.', f ->> 'name', p.state -> 'f' -> j ->> 'name', nm));
      end if;
    end loop;
    if due <> '[]'::jsonb then p := public.pvp_put(p, i, jsonb_build_object('cds', public.hand_cds(p.state -> 'f' -> i -> 'cds', p.state -> 'f' -> i -> 'cm'))); end if;
    exit when p.status <> 'active';
  end loop;
  return p;
end $$;
create or replace function public.omen_act_p(p public.pvp_fights, i int, ti int, act text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; rd int := (p.state ->> 'round')::int; lvl int := public.pvp_fn(f, 'level')::int; cid text; k int; w text; s public.skills; o jsonb; top int;
begin
  if p.status <> 'active' then return p; end if;
  if f ->> 'class' is distinct from 'augur' or cm is null or act !~ '^(omen:[a-z0-9_]+:[1-3]:[asn]|skill:(it_is_written|double_or_nothing|another_three))$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if act like 'omen:%' then
    cid := split_part(act, ':', 2); k := split_part(act, ':', 3)::int; w := split_part(act, ':', 4); top := public.omen_top(cm, lvl);
    if top = 0 then raise exception 'You read omens from level 4' using detail = public.err_ev('e_omen_level', jsonb_build_array(4)); end if;
    if k = 3 and lvl < 8 then raise exception 'You see that far from level 8' using detail = public.err_ev('e_omen_far', jsonb_build_array(8)); end if;
    if public.cm_i(cm, 'ot') = rd then raise exception 'One omen a turn is enough' using detail = public.err_ev('e_omen_once', '[]'::jsonb); end if;
    if jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) >= top then raise exception 'There is no room on the table: % omens are waiting', top using detail = public.err_ev('e_omen_full', jsonb_build_array(top)); end if;
    if not cid = any(public.jarr(cm -> 'hd')) then raise exception 'That card is not in your hand' using detail = public.err_ev('e_hand_none', '[]'::jsonb); end if;
    if ti is null then raise exception 'Nobody to strike' using detail = public.err_ev('e_nobody_strike', '[]'::jsonb); end if;
    select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = cid;
    o := public.omen_make(cm, s, k, w, true);
    if o is null then raise exception 'That card says nothing about tomorrow' using detail = public.err_ev('e_omen_mute', '[]'::jsonb); end if;
    if public.pvp_fn(f, 'mana') < s.mana then raise exception 'You need % mana for that', s.mana using detail = public.err_ev('e_omen_mana', jsonb_build_array(s.mana)); end if;
    cm := public.hand_drop(cm, cid, null) || jsonb_build_object('ot', rd, 'aw', coalesce(cm -> 'aw', '[]'::jsonb) || jsonb_build_array(o || jsonb_build_object('to', ti)));
    p := public.pvp_put(p, i, jsonb_build_object('mana', public.pvp_fn(f, 'mana') - s.mana, 'cm', cm, 'cds', public.hand_cds(f -> 'cds', cm)));
    p.state := p.state || '{"aw": true}';
    return public.pvp_say(p, f ->> 'side', format('%s lays a card face down and looks at %s.', f ->> 'name', p.state -> 'f' -> ti ->> 'name'));
  end if;
  select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  if s.fx ? 'written' and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) = 0 then raise exception 'Nothing has been foretold yet' using detail = public.err_ev('e_omen_none', '[]'::jsonb); end if;
  p := public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  if s.fx ? 'written' then
    p := public.pvp_say(p, f ->> 'side', format('%s reads it out: it is written.', f ->> 'name'));
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm - 'aw'));
    for o in select * from jsonb_array_elements(cm -> 'aw') loop
      p := public.pvp_put(p, i, jsonb_build_object('cm', public.hand_drop(p.state -> 'f' -> i -> 'cm', o ->> 's', rd + 1)));
      if p.status = 'active' then p := public.omen_true_p(p, i, (o ->> 'to')::int, public.omen_part(o, public.ct('omen_written'))); end if;
    end loop;
  elsif s.fx ? 'toss' then
    cm := public.toss_do(cm); p := public.pvp_put(p, i, jsonb_build_object('cm', cm));
    if (cm ->> 'fl')::numeric > 0 then p := public.pvp_say(p, f ->> 'side', format('%s tosses a coin and wins: every blow of this turn is doubled.', f ->> 'name'));
    else p := public.pvp_say(p, f ->> 'side', format('%s tosses a coin and loses: the blows of this turn are worth nothing.', f ->> 'name')); end if;
  else
    p := public.pvp_put(p, i, jsonb_build_object('cm', public.hand_redeal(cm, rd)));
    p := public.pvp_say(p, f ->> 'side', format('%s throws three cards away and draws another three.', f ->> 'name'));
  end if;
  return public.pvp_put(p, i, jsonb_build_object('cds', public.hand_cds(p.state -> 'f' -> i -> 'cds', p.state -> 'f' -> i -> 'cm')));
end $$;
/* An Augur on instinct in the battle for a land. A rival who fights with skills will do it again. */
create or replace function public.omen_instinct_p(inout p public.pvp_fights, i int, ti int, inout act text) language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; lvl int := public.pvp_fn(f, 'level')::int; ro text := f ->> 'role'; s public.skills; cost int := 0; w text; k int;
begin
  if ti is null then return; end if;
  if ro = 'fatebinder' and lvl >= 10 and act = 'attack' and coalesce((f -> 'cds' ->> 'another_three')::int, 0) = 0 and jsonb_array_length(coalesce(cm -> 'dk', '[]'::jsonb)) > 4 then
    p := public.omen_act_p(p, i, ti, 'skill:another_three'); f := p.state -> 'f' -> i; cm := f -> 'cm';
    act := coalesce((select 'skill:' || x.id from public.pvp_skills((f ->> 'id')::uuid) x where x.id = any(public.jarr(cm -> 'hd')) and x.mult > 0 and x.mana <= public.pvp_fn(f, 'mana') and public.pvp_skill_reach(p, f, x.kind) order by public.card_worth(f, p.state -> 'f' -> ti, x::public.skills) desc, x.id limit 1), 'attack');
  end if;
  if act like 'skill:%' then cost := coalesce((select x.mana from public.skills x where x.id = substr(act, 7)), 0); end if;
  if lvl >= 4 and public.cm_i(cm, 'ot') <> (p.state ->> 'round')::int and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) < public.omen_top(cm, lvl) then
    select x.* into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = any(public.jarr(cm -> 'hd')) and 'skill:' || x.id <> act and x.summon is null and x.mult > 0 and not x.fx ? 'pour' and x.mana + cost <= public.pvp_fn(f, 'mana')
     order by public.card_worth(f, p.state -> 'f' -> ti, x::public.skills) desc, x.id limit 1;
    if s.id is not null then
      w := case when p.state -> 'f' -> ti ->> 'company' is not null or public.pvp_fn(p.state -> 'f' -> ti, 'mana') < public.pvp_fn(p.state -> 'f' -> ti, 'mmax') * 0.1 then 'a' when public.pvp_fn(p.state -> 'f' -> ti, 'stun') > 0 then 'n' else 's' end;
      k := case when w = 'n' then 1 when public.pvp_fn(p.state -> 'f' -> ti, 'hp') < public.pvp_fn(p.state -> 'f' -> ti, 'max') * 0.3 then 1 else 2 end;
      p := public.omen_act_p(p, i, ti, 'omen:' || s.id || ':' || k || ':' || w); f := p.state -> 'f' -> i; cm := f -> 'cm';
    end if;
  end if;
  if ro = 'doomreader' and lvl >= 10 and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) >= 2 and coalesce((f -> 'cds' ->> 'it_is_written')::int, 0) = 0 then
    p := public.omen_act_p(p, i, ti, 'skill:it_is_written'); if p.status <> 'active' then return; end if;
  end if;
  if ro = 'fatebinder' and lvl >= 10 and act like 'skill:%' and coalesce((f -> 'cds' ->> 'double_or_nothing')::int, 0) = 0 and public.toss_odds(cm) >= 0.6
     and exists (select 1 from public.skills x where x.id = substr(act, 7) and x.mult * greatest(1, x.hits) >= 1.4) then
    p := public.omen_act_p(p, i, ti, 'skill:double_or_nothing');
  end if;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0355(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0355; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; ti int := public.pvp_target(p, ai, coalesce(p_target, -1)); r record; cm jsonb; cid text; s public.skills; c0 int; q numeric;
begin
  if act like 'omen:%' or act in ('skill:it_is_written', 'skill:double_or_nothing', 'skill:another_three') then return public.omen_act_p(p, ai, ti, act); end if;
  -- Somebody has foretold what this fighter does.
  if p.state ? 'aw' and p.status = 'active' and act <> 'yield' and act <> 'swap' and act not like 'swear:%' and not public.act_free(act) then
    p := public.omen_judge_p(p, ai, case when act like 'skill:%' then 's' when act = 'attack' and not (public.pvp_is_duel(p) and coalesce((p.state ->> 'dist')::int, 0) > public.pvp_fn(f, 'reach')) then 'a' else 'n' end);
    f := p.state -> 'f' -> ai;
    if p.status <> 'active' or f ->> 'out' is not null then return p; end if;
  end if;
  if f ->> 'class' is distinct from 'augur' or p.status <> 'active' or jsonb_typeof(f -> 'cm') is distinct from 'object' or not f -> 'cm' ? 'dk' then return public.pvp_do_v0355(p, ai, act, p_target); end if;
  if coalesce((f ->> 'ai')::boolean, false) then
    select * into r from public.omen_instinct_p(p, ai, ti, act); p := r.p; act := r.act;
    if p.status <> 'active' then return p; end if;
    f := p.state -> 'f' -> ai;
  end if;
  if act not like 'skill:%' then return public.pvp_do_v0355(p, ai, act, p_target); end if;
  cid := substr(act, 7); cm := f -> 'cm';
  if not cid = any(public.jarr(cm -> 'dk')) then return public.pvp_do_v0355(p, ai, act, p_target); end if;
  if not cid = any(public.jarr(cm -> 'hd')) then raise exception 'That card is not in your hand' using detail = public.err_ev('e_hand_none', '[]'::jsonb); end if;
  select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = cid;
  c0 := (select x.cooldown from public.skills x where x.id = s.id);
  p := public.pvp_put(p, ai, jsonb_build_object('cm', public.hand_drop(cm, cid, (p.state ->> 'round')::int + greatest(1, public.ct('card_wait')::int + s.cooldown - c0))));
  p := public.pvp_do_v0355(p, ai, act, p_target);
  cm := p.state -> 'f' -> ai -> 'cm'; q := public.cm_x(cm, 'hand:back');
  if p.status = 'active' and q > 0 and public.rnd() < q and exists (select 1 from jsonb_array_elements(cm -> 'dc') e where e ->> 's' = cid) then
    cm := public.hand_back(cm, cid);
    p := public.pvp_say(p, f ->> 'side', format('%s has the same card in the hand again. Nobody saw how.', f ->> 'name'));
  end if;
  return public.pvp_put(p, ai, jsonb_build_object('cm', cm, 'cds', public.hand_cds(p.state -> 'f' -> ai -> 'cds', cm)));
end $$;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''later'' then   /* v0355 */', '    elsif tx = ''draw'' then   /* v0356 */
      p := public.pvp_put(p, ai, jsonb_build_object(''cm'', public.hand_draw(p.state -> ''f'' -> ai -> ''cm'', (p.state ->> ''round'')::int, (x ->> ''n'')::int)));
    elsif tx = ''later'' then   /* v0355 */');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    if f -> ''cm'' ->> ''c'' = ''hourkeeper'' then p := public.hour_begin_p(p, i);', '    if f -> ''cm'' ->> ''c'' = ''augur'' then p := public.hand_begin_p(p, i); f := p.state -> ''f'' -> i; end if;   /* v0356 */
    if f -> ''cm'' ->> ''c'' = ''hourkeeper'' then p := public.hour_begin_p(p, i);');
-- A turn that passed without anything done (stunned, or out of time): that was foretold too, or it was not.
select pg_temp.patch('public.pvp_turn_over(public.pvp_fights, integer)', 'begin
  if cm is not null and f ->> ''out'' is null', 'begin
  if p.state ? ''aw'' and p.status = ''active'' and f ->> ''out'' is null and (f ->> ''oj'')::int is distinct from (p.state ->> ''round'')::int then   /* v0356 */
    p := public.omen_judge_p(p, i, ''n''); f := p.state -> ''f'' -> i; cm := public.p_cm(p, i);
  end if;
  if cm is not null and f ->> ''out'' is null');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ->> ''c'' = ''hourkeeper'' then', '       + case when f -> ''cm'' ->> ''c'' = ''augur'' then case when s.scope = ''kit'' and not s.fx ? ''plain'' then -500 when s.mult = 0 then 0 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0356 */
       + case when f -> ''cm'' ->> ''c'' = ''hourkeeper'' then');
-- A rival sees how many omens lie there and when they are due, and nothing of the hand.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''cm'', case when', '''cm'', case when e.f -> ''cm'' ->> ''c'' = ''augur'' and e.f ->> ''id'' <> cid::text then ((e.f -> ''cm'') - array[''hd'', ''dc'', ''dk'', ''aw'']) || jsonb_build_object(''aw'', (select coalesce(jsonb_agg(jsonb_build_object(''l'', o -> ''l'', ''to'', o -> ''to'')), ''[]''::jsonb) from jsonb_array_elements(coalesce(e.f -> ''cm'' -> ''aw'', ''[]''::jsonb)) o)) /* v0356 */ when');

-- A hero on instinct (sieges) plays the card that hurts this rival most, and does not mistake a sip for a heal.
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)', 's.mult * s.hits * public.ring_clash(p, ti, s)', 'case when f ->> ''class'' = ''augur'' then public.card_worth(f, p.state -> ''f'' -> ti, s::public.skills) else s.mult * s.hits end /* v0356 */ * public.ring_clash(p, ti, s)');
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)', 'and ((s.heal_pct > 0 and public.pvp_fn(f, ''hp'') <', 'and not (s.fx ? ''plain'' and s.mult = 0) /* v0356 */ and ((s.heal_pct > 0 and public.pvp_fn(f, ''hp'') <');
-- ---- Ukrainian (written by scripts/l10n0266/gen.mjs) ----
-- Interface, patch notes and journal lines (191)
with t(k, uk, src) as (values
  ('Your deck', 'Ваша колода', 'Your deck'),
  ('Every skill you equip is a card. In a fight you hold three of them, and at the start of every turn your hand is full again. A card you have played stays away for 2 turns at least, so cooldowns mean nothing to you.', 'Кожне споряджене вміння це карта. У бою ви тримаєте три з них, і на початку кожного ходу рука знову повна. Зіграна карта відсутня щонайменше 2 ходи, тож перезаряджання для вас нічого не значить.', 'Every skill you equip is a card. In a fight you hold three of them, and at the start of every turn your hand is full again. A card you have played stays away for 2 turns at least, so cooldowns mean nothing to you.'),
  ('While you have fewer than {0} skills equipped, The Fool and The Full Cup fill up the deck.', 'Поки споряджено менш ніж {0} вмінь, колоду доповнюють Блазень і Повна чаша.', 'While you have fewer than {0} skills equipped, The Fool and The Full Cup fill up the deck.'),
  ('A small deck brings your best cards back sooner. A large one has an answer to everything, a little later.', 'Мала колода швидше повертає найкращі карти. Велика має відповідь на все, але трохи згодом.', 'A small deck brings your best cards back sooner. A large one has an answer to everything, a little later.'),
  ('Effects that shorten cooldowns give a card you play a chance to go straight back into your hand.', 'Ефекти, що скорочують перезаряджання, дають зіграній карті шанс одразу повернутися в руку.', 'Effects that shorten cooldowns give a card you play a chance to go straight back into your hand.'),
  ('Always at hand, and no cards:', 'Завжди під рукою, і це не карти:', 'Always at hand, and no cards:'),
  ('From level 4 you can lay a card face down and say what the foe will do.', 'З 4 рівня карту можна покласти сорочкою догори й сказати, що зробить ворог.', 'From level 4 you can lay a card face down and say what the foe will do.'),
  ('heal, shield and strengthen', 'лікують, захищають і зміцнюють', 'heal, shield and strengthen'),
  ('fire and lightning', 'вогонь і блискавка', 'fire and lightning'),
  ('everything else', 'усе інше', 'everything else'),
  ('Cards: {0}', 'Карт: {0}', 'Cards: {0}'),
  ('+{0}% of attack, and all the Certainty is gone', '+{0}% атаки, і вся Певність зникає', '+{0}% of attack, and all the Certainty is gone'),
  ('+{0}% of attack from your Certainty', '+{0}% атаки за вашу Певність', '+{0}% of attack from your Certainty'),
  ('+{0}% of attack from the omens that wait', '+{0}% атаки за прикмети, що чекають', '+{0}% of attack from the omens that wait'),
  ('🃏 The hand, omens and Certainty', '🃏 Рука, прикмети й Певність', '🃏 The hand, omens and Certainty'),
  ('<strong>Your skills are a deck.</strong> Every skill an Augur equips is a card. In a fight you hold three of them and can use only those. At the start of every turn your hand is full again.', '<strong>Ваші вміння це колода.</strong> Кожне споряджене вміння Авгура це карта. У бою ви тримаєте три й можете застосувати лише їх. На початку кожного ходу рука знову повна.', '<strong>Your skills are a deck.</strong> Every skill an Augur equips is a card. In a fight you hold three of them and can use only those. At the start of every turn your hand is full again.'),
  ('<strong>A played card</strong> goes to the discard and stays away for 2 turns at least. When the deck is empty, the discard is shuffled in. So your skills have no cooldowns; what would shorten a cooldown gives a card you play a chance to go straight back into your hand.', '<strong>Зіграна карта</strong> іде у відбій і відсутня щонайменше 2 ходи. Коли колода порожня, у неї замішують відбій. Тож ваші вміння не мають перезаряджання; те, що мало б його скоротити, дає зіграній карті шанс одразу повернутися в руку.', '<strong>A played card</strong> goes to the discard and stays away for 2 turns at least. When the deck is empty, the discard is shuffled in. So your skills have no cooldowns; what would shorten a cooldown gives a card you play a chance to go straight back into your hand.'),
  ('<strong>A thin deck.</strong> With fewer than 5 skills equipped, two plain cards join them: The Fool, a blow for no mana, and The Full Cup, a sip of health and mana. A small deck brings your best cards back sooner, a large one has more answers. Your deck lies on the Skills page.', '<strong>Тонка колода.</strong> Якщо споряджено менш ніж 5 вмінь, до них додаються дві прості карти: Блазень, удар без мани, і Повна чаша, ковток здоров''я й мани. Мала колода швидше повертає найкращі карти, велика має більше відповідей. Ваша колода лежить на сторінці «Уміння».', '<strong>A thin deck.</strong> With fewer than 5 skills equipped, two plain cards join them: The Fool, a blow for no mana, and The Full Cup, a sip of health and mana. A small deck brings your best cards back sooner, a large one has more answers. Your deck lies on the Skills page.'),
  ('Omens', 'Прикмети', 'Omens'),
  ('(from level 4). Instead of playing a card, lay it face down and say what the foe is going to do, and when. It costs the mana of the card and no turn, once a turn. Keys: C, X, F for the first, second and third card.', '(з 4 рівня). Замість того щоб зіграти карту, покладіть її сорочкою догори й скажіть, що зробить ворог і коли. Це коштує мани карти, але не ходу, і можливе раз на хід. Клавіші: C, X, F для першої, другої і третьої карти.', '(from level 4). Instead of playing a card, lay it face down and say what the foe is going to do, and when. It costs the mana of the card and no turn, once a turn. Keys: C, X, F for the first, second and third card.'),
  ('When', 'Коли', 'When'),
  ('this turn: 60% of the card', 'цього ходу: 60% сили карти', 'this turn: 60% of the card'),
  ('next turn: 100%', 'наступного ходу: 100%', 'next turn: 100%'),
  ('the turn after that (level 8): 150%', 'через хід (з 8 рівня): 150%', 'the turn after that (level 8): 150%'),
  ('What', 'Що', 'What'),
  ('it strikes: ×1', 'б''є: ×1', 'it strikes: ×1'),
  ('it makes a special move: ×1.4', 'застосовує особливий прийом: ×1,4', 'it makes a special move: ×1.4'),
  ('it does nothing: ×1.5', 'не робить нічого: ×1,5', 'it does nothing: ×1.5'),
  ('<strong>If you are right</strong>, the card strikes by itself just before the foe acts, and you gain 1 Certainty. A card that heals or shields does that instead. <strong>If you are wrong</strong>, nothing happens, the card goes to the discard and you lose 1 Certainty.', '<strong>Якщо ви вгадали</strong>, карта б''є сама, якраз перед дією ворога, і ви отримуєте 1 Певності. Карта, що лікує чи захищає, робить натомість це. <strong>Якщо не вгадали</strong>, нічого не стається, карта йде у відбій, а ви втрачаєте 1 Певності.', '<strong>If you are right</strong>, the card strikes by itself just before the foe acts, and you gain 1 Certainty. A card that heals or shields does that instead. <strong>If you are wrong</strong>, nothing happens, the card goes to the discard and you lose 1 Certainty.'),
  ('<strong>How many.</strong> One omen can wait at a time, two from level 8.', '<strong>Скільки.</strong> Чекати може одна прикмета, з 8 рівня дві.', '<strong>How many.</strong> One omen can wait at a time, two from level 8.'),
  ('<strong>How to be right.</strong> Look at the intent of the foe: that is what it does this turn. Under the ⓘ next to it you see on which turns it makes its special moves, so you can count ahead. A foe that is stunned, broken or still on its way to you does nothing. And you can help: say that it will do nothing, then stun it.', '<strong>Як угадувати.</strong> Дивіться на намір ворога: саме це він зробить цього ходу. Під ⓘ поруч видно, на яких ходах у нього особливі прийоми, тож можна лічити наперед. Ворог, який оглушений, утратив рівновагу або ще йде до вас, не робить нічого. А ще можна допомогти долі: скажіть, що він не зробить нічого, і оглушіть його.', '<strong>How to be right.</strong> Look at the intent of the foe: that is what it does this turn. Under the ⓘ next to it you see on which turns it makes its special moves, so you can count ahead. A foe that is stunned, broken or still on its way to you does nothing. And you can help: say that it will do nothing, then stun it.'),
  ('<strong>Certainty</strong>: up to 5, and each one adds 4% damage. Some skills bring it, some hit harder for each one you hold, and a few spend all of it at once.', '<strong>Певність</strong>: щонайбільше 5, і кожна одиниця додає 4% шкоди. Одні вміння її дають, інші б''ють сильніше за кожну одиницю, а деякі витрачають усю одразу.', '<strong>Certainty</strong>: up to 5, and each one adds 4% damage. Some skills bring it, some hit harder for each one you hold, and a few spend all of it at once.'),
  ('<strong>Doomreader.</strong> Each Certainty adds 8% damage. It Is Written (key V, level 10): every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. So say something bold about a distant turn, and then do not wait for it.', '<strong>Лиховісник.</strong> Кожна одиниця Певності додає 8% шкоди. «Так написано» (клавіша V, 10 рівень): усі прикмети, що чекають, справджуються негайно, хоч що робить ворог, але на 70% своєї сили. Це не забирає ходу й знову готове через 7 ходів. Тож скажіть щось зухвале про далекий хід, а тоді не чекайте його.', '<strong>Doomreader.</strong> Each Certainty adds 8% damage. It Is Written (key V, level 10): every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. So say something bold about a distant turn, and then do not wait for it.'),
  ('Fatebinder: the row.', 'Долеплет: ряд.', 'Fatebinder: the row.'),
  ('Every card you play joins a row, and the third one closes it. Cards have suits: Cups do no damage, Blades are physical, Suns are fire and lightning, Moons are everything else.', 'Кожна зіграна карта лягає в ряд, а третя його закриває. Карти мають масті: Чаші не завдають шкоди, Клинки б''ють фізично, Сонця це вогонь і блискавка, Місяці це все інше.', 'Every card you play joins a row, and the third one closes it. Cards have suits: Cups do no damage, Blades are physical, Suns are fire and lightning, Moons are everything else.'),
  ('Pair', 'Пара', 'Pair'),
  ('two of one suit', 'дві карти однієї масті', 'two of one suit'),
  ('the third card hits 25% harder', 'третя карта б''є на 25% сильніше', 'the third card hits 25% harder'),
  ('Three suits', 'Три масті', 'Three suits'),
  ('no suit twice', 'жодна масть не повторюється', 'no suit twice'),
  ('40% harder, and you draw one card more', 'на 40% сильніше, і ви берете ще одну карту', '40% harder, and you draw one card more'),
  ('One suit', 'Одна масть', 'One suit'),
  ('three of the same', 'три однакові', 'three of the same'),
  ('75% harder', 'на 75% сильніше', '75% harder'),
  ('If a Cup closes the row, the bonus waits for your next blow.', 'Якщо ряд закриває Чаша, бонус чекає на ваш наступний удар.', 'If a Cup closes the row, the bonus waits for your next blow.'),
  ('<strong>Double or Nothing</strong> (key V, level 10): you toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing and all your Certainty is gone. You win half of the time, and 6% more often for each Certainty. <strong>Another Three</strong> (key G): you throw your hand away and draw a new one. Neither takes a turn, and both are ready again 2 turns later.', '<strong>Подвійно або нічого</strong> (клавіша V, 10 рівень): ви кидаєте монету. Виграли: до кінця ходу ваші удари подвоєні. Програли: вони не варті нічого, і вся ваша Певність зникає. Ви виграєте в половині випадків, і ще на 6% частіше за кожну одиницю Певності. <strong>Ще три</strong> (клавіша G): ви скидаєте всю руку й берете нову. Обидва не забирають ходу й знову готові через 2 ходи.', '<strong>Double or Nothing</strong> (key V, level 10): you toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing and all your Certainty is gone. You win half of the time, and 6% more often for each Certainty. <strong>Another Three</strong> (key G): you throw your hand away and draw a new one. Neither takes a turn, and both are ready again 2 turns later.'),
  ('<strong>A Fatebinder who is wrong</strong> takes the card back into the hand and loses nothing.', '<strong>Долеплет, який не вгадав,</strong> забирає карту назад у руку й нічого не втрачає.', '<strong>A Fatebinder who is wrong</strong> takes the card back into the hand and loses nothing.'),
  ('<strong>In a party</strong> everybody''s omens are about the same foe. They are held against it just before it strikes.', '<strong>У загоні</strong> всі прикмети стосуються того самого ворога. Їх перевіряють якраз перед його ударом.', '<strong>In a party</strong> everybody''s omens are about the same foe. They are held against it just before it strikes.'),
  ('<strong>In the ring</strong> an omen is about the first thing your rival does in a turn: an attack (×1.4), a skill (×1), or neither (×1.8). You walk in with 2 Certainty, because you have known about this duel for some time. Your rival sees that a card is lying there and when it is due, and not what it says. If one lies there about you, do something nobody would expect.', '<strong>На арені</strong> прикмета стосується першого, що суперник робить за хід: атака (×1,4), вміння (×1) або ні те, ні інше (×1,8). Ви виходите на арену з 2 Певності, бо давно знали про цей поєдинок. Суперник бачить, що карта лежить і коли її час, але не бачить, що в ній. Якщо така лежить про вас, зробіть те, чого ніхто не чекає.', '<strong>In the ring</strong> an omen is about the first thing your rival does in a turn: an attack (×1.4), a skill (×1), or neither (×1.8). You walk in with 2 Certainty, because you have known about this duel for some time. Your rival sees that a card is lying there and when it is due, and not what it says. If one lies there about you, do something nobody would expect.'),
  ('<strong>Auto-Battle</strong> counts the turns of the foe and is right more often than not.', '<strong>Автобій</strong> лічить ходи ворога й частіше вгадує, ніж ні.', '<strong>Auto-Battle</strong> counts the turns of the foe and is right more often than not.'),
  ('<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap belongs to the robes and carries Intellect and Vitality, in all ten tiers, at the Armorer.', '<strong>Годинникова стрілка й нічний ковпак.</strong> Годинникова стрілка належить Хранителеві часу: дворучна, довга стрілка баштового годинника, нагострена з кінця. Б''є від Інтелекту. Дальність 2, і 4% її ударів б''ють двічі. Її продає Зброяр, а виготовляють її Ковальством у Майстерні ближнього бою. Нічний ковпак належить до мантій і дає Інтелект та Живучість, у всіх десяти тирах, у Бронника.', '<strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper''s: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap belongs to the robes and carries Intellect and Vitality, in all ten tiers, at the Armorer.'),
  ('<strong>Deck of cards and veil.</strong> The deck is the Augur''s: two-handed, playing cards with sharp edges, thrown one at a time. It hits with Spirit, and with half of your Intellect on top. Reach 4 (so it stands in the back row of a party), +3% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The veil belongs to the robes and carries Spirit and Intellect, in all ten tiers, at the Armorer.', '<strong>Колода карт і вуаль.</strong> Колода належить Авгурові: дворучна, гральні карти з гострими краями, які кидають по одній. Б''є від Духу, а зверху додає половину вашого Інтелекту. Дальність 4 (тож у загоні ви стоїте в задньому ряду), +3% до шансу критичного удару. Її продає Крамниця дивовиж, а виготовляють її Деревообробкою в Чародійській майстерні. Вуаль належить до мантій і дає Дух та Інтелект, у всіх десяти тирах, у Бронника.', '<strong>Deck of cards and veil.</strong> The deck is the Augur''s: two-handed, playing cards with sharp edges, thrown one at a time. It hits with Spirit, and with half of your Intellect on top. Reach 4 (so it stands in the back row of a party), +3% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The veil belongs to the robes and carries Spirit and Intellect, in all ten tiers, at the Armorer.'),
  ('<strong>Augur:</strong> Spirit for everything: your cards hit with it, and it brings mana and stronger heals. Then Vitality, and Intellect where your robes bring it. Equip at least one Cup, so that there is something to heal you. A Doomreader lays an omen every turn, two turns ahead, and reads them out when two are waiting. A Fatebinder builds the deck out of one suit or evenly out of three, and tosses the coin only with 3 Certainty or more.', '<strong>Авгур:</strong> Дух на все: ним б''ють ваші карти, а ще він дає ману й сильніше лікування. Далі Живучість, а Інтелект прийде з мантіями. Спорядіть хоча б одну Чашу, щоб було чим лікуватися. Лиховісник щоходу кладе прикмету на два ходи вперед і зачитує їх, коли чекають дві. Долеплет збирає колоду з однієї масті або порівну з трьох і кидає монету, лише коли має 3 Певності чи більше.', '<strong>Augur:</strong> Spirit for everything: your cards hit with it, and it brings mana and stronger heals. Then Vitality, and Intellect where your robes bring it. Equip at least one Cup, so that there is something to heal you. A Doomreader lays an omen every turn, two turns ahead, and reads them out when two are waiting. A Fatebinder builds the deck out of one suit or evenly out of three, and tosses the coin only with 3 Certainty or more.'),
  ('Lutes, crossbows and decks of cards', 'Лютні, арбалети й колоди карт', 'Lutes, crossbows and decks of cards'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2), годинникові стрілки (дворучні, Інтелект, дальність 2) і колоди карт (дворучні, Дух, дальність 4). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears and clock hands too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом і годинникові стрілки), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears and clock hands too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, decks of cards, robes (bone circlets too), and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.', '<strong>Чародійська майстерня</strong> (Оррін Ваел): посохи, жезли, гримуари, коси, тотеми, колоди карт, мантії (також кістяні обручі), а ще злиття й розділення есенції. Рогаті корони належать до середньої броні, їх роблять у Майстерні ближнього бою.', '<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, decks of cards, robes (bone circlets too), and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.'),
  ('The hand and the omens', 'Рука й прикмети', 'The hand and the omens'),
  ('Your equipped skills are a deck. You hold three of them, and at the start of every turn your hand is full again. A card you play stays away for 2 turns at least.', 'Ваші споряджені вміння це колода. Ви тримаєте три з них, і на початку кожного ходу рука знову повна. Зіграна карта відсутня щонайменше 2 ходи.', 'Your equipped skills are a deck. You hold three of them, and at the start of every turn your hand is full again. A card you play stays away for 2 turns at least.'),
  ('An omen', 'Прикмета', 'An omen'),
  (' and the card comes back into your hand', ' і карта повертається в руку', ' and the card comes back into your hand'),
  (' and you lose 1 Certainty', ' і ви втрачаєте 1 Певності', ' and you lose 1 Certainty'),
  (': lay a card face down and say what the foe is going to do, and when. It costs the mana of the card and no turn. If you are right, the card strikes by itself, just before the foe does, and you gain 1 Certainty. If you are wrong, nothing happens{0}.', ': покладіть карту сорочкою догори й скажіть, що зробить ворог і коли. Це коштує мани карти, але не ходу. Якщо ви вгадали, карта б''є сама, якраз перед ворогом, і ви отримуєте 1 Певності. Якщо не вгадали, нічого не стається{0}.', ': lay a card face down and say what the foe is going to do, and when. It costs the mana of the card and no turn. If you are right, the card strikes by itself, just before the foe does, and you gain 1 Certainty. If you are wrong, nothing happens{0}.'),
  ('The further ahead and the bolder the guess, the harder it strikes. If you stun the foe after you have said that it will do nothing, that counts too.', 'Що далі й зухваліше припущення, то сильніший удар. Якщо ви сказали, що ворог не зробить нічого, а потім його оглушили, це теж рахується.', 'The further ahead and the bolder the guess, the harder it strikes. If you stun the foe after you have said that it will do nothing, that counts too.'),
  ('this turn', 'цього ходу', 'this turn'),
  ('next turn', 'наступного ходу', 'next turn'),
  ('in 2 turns', 'за 2 ходи', 'in 2 turns'),
  ('attacks', 'атакує', 'attacks'),
  ('uses a skill', 'застосовує вміння', 'uses a skill'),
  ('does neither', 'ні те, ні інше', 'does neither'),
  ('does nothing', 'не робить нічого', 'does nothing'),
  ('{0}% damage', '{0}% шкоди', '{0}% damage'),
  ('shield {0}%', 'щит {0}%', 'shield {0}%'),
  ('says nothing', 'мовчить', 'says nothing'),
  ('one a turn', 'раз на хід', 'one a turn'),
  ('the table is full', 'стіл зайнято', 'the table is full'),
  ('Pair +{0}%, three suits +{1}%, one suit +{2}%.', 'Пара +{0}%, три масті +{1}%, одна масть +{2}%.', 'Pair +{0}%, three suits +{1}%, one suit +{2}%.'),
  ('The same suit again: +{0}%. Any other: +{1}%.', 'Та сама масть: +{0}%. Будь-яка інша: +{1}%.', 'The same suit again: +{0}%. Any other: +{1}%.'),
  ('A third suit: +{0}% and a card more. One of these two: +{1}%.', 'Третя масть: +{0}% і ще одна карта. Одна з цих двох: +{1}%.', 'A third suit: +{0}% and a card more. One of these two: +{1}%.'),
  ('Certainty {0} of {1}', 'Певність: {0} з {1}', 'Certainty {0} of {1}'),
  ('Certainty', 'Певність', 'Certainty'),
  ('+{0}% damage for each', '+{0}% шкоди за кожну одиницю', '+{0}% damage for each'),
  ('In the deck, and played cards that come back later', 'У колоді, а також зіграні карти, які повернуться згодом', 'In the deck, and played cards that come back later'),
  ('Omens that wait', 'Прикмети, що чекають', 'Omens that wait'),
  ('room for an omen', 'місце для прикмети', 'room for an omen'),
  ('Every card you play joins the row. The third one closes it.', 'Кожна зіграна карта лягає в ряд. Третя його закриває.', 'Every card you play joins the row. The third one closes it.'),
  ('The row', 'Ряд', 'The row'),
  ('Your next blow: +{0}%.', 'Ваш наступний удар: +{0}%.', 'Your next blow: +{0}%.'),
  ('What will {0} do?', 'Що зробить {0}?', 'What will {0} do?'),
  ('Take it back', 'Забрати назад', 'Take it back'),
  ('looks like it', 'схоже на те', 'looks like it'),
  ('Your hand', 'Ваша рука', 'Your hand'),
  ('closes the row: +{0}%', 'закриває ряд: +{0}%', 'closes the row: +{0}%'),
  ('Lay it face down and say what the foe will do (key {0}). Takes no turn.', 'Покласти сорочкою догори й сказати, що зробить ворог (клавіша {0}). Не забирає ходу.', 'Lay it face down and say what the foe will do (key {0}). Takes no turn.'),
  ('Foretell', 'Віщувати', 'Foretell'),
  ('Your hand is empty. A new one comes with the next turn.', 'Рука порожня. Нова буде з наступним ходом.', 'Your hand is empty. A new one comes with the next turn.'),
  ('all of it happens now: {0}% of attack', 'усе стається зараз: {0}% атаки', 'all of it happens now: {0}% of attack'),
  ('all of it happens now', 'усе стається зараз', 'all of it happens now'),
  ('nothing foretold yet', 'ще нічого не провіщено', 'nothing foretold yet'),
  ('{0}% to win: blows ×{1} this turn', '{0}% на виграш: удари ×{1} цього ходу', '{0}% to win: blows ×{1} this turn'),
  ('a new hand', 'нова рука', 'a new hand'),
  ('Heads: every blow of this turn ×{0}.', 'Орел: кожен удар цього ходу ×{0}.', 'Heads: every blow of this turn ×{0}.'),
  ('Tails: no blow of this turn is worth anything.', 'Решка: удари цього ходу не варті нічого.', 'Tails: no blow of this turn is worth anything.'),
  ('{0} has foretold what you do first in this turn: an attack, a skill or neither. Only {0} knows which.', '{0} має прикмету про те, що ви зробите першим цього ходу: атака, вміння або ні те, ні інше. Що саме, знає лише {0}.', '{0} has foretold what you do first in this turn: an attack, a skill or neither. Only {0} knows which.'),
  ('Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade or a deck of cards.', 'Запас мани, її повернення щоходу в бою, сильніші лікування й щити. Атака двоклинком або колодою карт.', 'Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade or a deck of cards.'),
  ('Priest, Bard, Twinsoul, Augur, casters', 'Жрець, Бард, Двоєдушець, Авгур, усі, хто чаклує', 'Priest, Bard, Twinsoul, Augur, casters'),
  ('Cups', 'Чаші', 'Cups'),
  ('Suns', 'Сонця', 'Suns'),
  ('Moons', 'Місяці', 'Moons'),
  ('Staves, wands, grimoires, scythes, totems and decks of cards, with a rolled quality and rarity.', 'Посохи, жезли, гримуари, коси, тотеми й колоди карт, із випадковою якістю та рідкісністю.', 'Staves, wands, grimoires, scythes, totems and decks of cards, with a rolled quality and rarity.'),
  ('Madame Perhaps', 'Мадам Мабуть', 'Madame Perhaps'),
  ('She has already said good evening to you, some time last week. She is right about most things, and very calm about the others.', 'Вона вже казала вам «добрий вечір», десь минулого тижня. Здебільшого вона має рацію, а щодо решти дуже спокійна.', 'She has already said good evening to you, some time last week. She is right about most things, and very calm about the others.'),
  ('Decks of cards; robes, the veil', 'Колоди карт; мантії, вуаль', 'Decks of cards; robes, the veil'),
  ('Bad signs', 'Лихі знаки', 'Bad signs'),
  ('Certainty counts for more, and what you have foretold can be made to happen.', 'Певність важить більше, а провіщене можна змусити справдитися.', 'Certainty counts for more, and what you have foretold can be made to happen.'),
  ('Each Certainty adds 8% damage, not 4%. It Is Written (level 10) makes every omen that waits come true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. A wrong omen costs you 1 Certainty, so lay down what you are sure of.', 'Кожна одиниця Певності додає 8% шкоди, а не 4%. «Так написано» (10 рівень) змушує всі прикмети, що чекають, справдитися негайно, хоч що робить ворог, але на 70% своєї сили. Це не забирає ходу й знову готове через 7 ходів. Хибна прикмета коштує 1 Певності, тож кладіть те, у чому певні.', 'Each Certainty adds 8% damage, not 4%. It Is Written (level 10) makes every omen that waits come true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. A wrong omen costs you 1 Certainty, so lay down what you are sure of.'),
  ('Play three cards in a row and the third one is paid for. A coin does the rest.', 'Зіграйте три карти в ряд, і третя окупиться. Решту зробить монета.', 'Play three cards in a row and the third one is paid for. A coin does the rest.'),
  ('Every card you play joins a row. The third one closes it: with a pair it hits 25% harder, with three different suits 40% harder and you draw a card more, with three of one suit 75% harder. Cups are cards that do no damage, Blades are physical, Suns are fire and lightning, Moons are the rest. Double or Nothing (level 10): you toss a coin, and your blows of this turn are doubled or worth nothing. You win half of the time, and 6% more often for each Certainty; a lost toss takes all of it. Another Three: throw your hand away and draw a new one. Neither takes a turn. An omen that was wrong goes back into your hand, and you lose nothing.', 'Кожна зіграна карта лягає в ряд. Третя його закриває: з парою вона б''є на 25% сильніше, з трьома різними мастями на 40% і ви берете ще одну карту, з трьома картами однієї масті на 75%. Чаші це карти, що не завдають шкоди, Клинки б''ють фізично, Сонця це вогонь і блискавка, Місяці це решта. «Подвійно або нічого» (10 рівень): ви кидаєте монету, і удари цього ходу або подвоєні, або не варті нічого. Ви виграєте в половині випадків, і ще на 6% частіше за кожну одиницю Певності; програний кидок забирає її всю. «Ще три»: скинути руку й узяти нову. Обидва не забирають ходу. Хибна прикмета повертається в руку, і ви нічого не втрачаєте.', 'Every card you play joins a row. The third one closes it: with a pair it hits 25% harder, with three different suits 40% harder and you draw a card more, with three of one suit 75% harder. Cups are cards that do no damage, Blades are physical, Suns are fire and lightning, Moons are the rest. Double or Nothing (level 10): you toss a coin, and your blows of this turn are doubled or worth nothing. You win half of the time, and 6% more often for each Certainty; a lost toss takes all of it. Another Three: throw your hand away and draw a new one. Neither takes a turn. An omen that was wrong goes back into your hand, and you lose nothing.'),
  ('Certainty {0}/{1}', 'Певність {0}/{1}', 'Certainty {0}/{1}'),
  ('omens: {0}', 'прикмети: {0}', 'omens: {0}'),
  ('Cards that lie face down. Each of them says what somebody is going to do. If it is right, it strikes', 'Карти, що лежать сорочкою догори. Кожна з них каже, що хтось зараз зробить. Якщо вона не помилилася, вона б''є', 'Cards that lie face down. Each of them says what somebody is going to do. If it is right, it strikes'),
  ('Your skills are a deck of cards. You hold three of them, and every card can also say what the foe is about to do.', 'Ваші вміння це колода карт. Ви тримаєте три з них, і кожна карта ще може сказати, що зараз зробить ворог.', 'Your skills are a deck of cards. You hold three of them, and every card can also say what the foe is about to do.'),
  ('Your equipped skills are shuffled into a deck, and you hold 3 of them. A card you play goes away for 2 turns at least, and at the start of every turn your hand is full again, so nothing has a cooldown. With fewer than 5 skills two plain cards fill up the deck. From level 4 you can lay a card face down once a turn: say what the foe will do, strike, make a special move or nothing, and when, this turn or the next, from level 8 also the turn after that. It costs the mana of the card and no turn. If you are right, the card strikes by itself, the harder the bolder the guess, and you gain 1 Certainty, 5 at most. If you are wrong, nothing happens and you lose 1. Each Certainty adds 4% damage.', 'Ваші споряджені вміння замішано в колоду, і ви тримаєте 3 з них. Зіграна карта відсутня щонайменше 2 ходи, а на початку кожного ходу рука знову повна, тож перезаряджання немає ні в чого. Якщо вмінь менш ніж 5, колоду доповнюють дві прості карти. З 4 рівня раз на хід можна покласти карту сорочкою догори: скажіть, що зробить ворог (ударить, застосує особливий прийом чи не зробить нічого) і коли (цього ходу, наступного, а з 8 рівня ще й через хід). Це коштує мани карти, але не ходу. Якщо ви вгадали, карта б''є сама, і що зухваліше припущення, то сильніше, а ви отримуєте 1 Певності, щонайбільше 5. Якщо не вгадали, нічого не стається, і ви втрачаєте 1. Кожна одиниця Певності додає 4% шкоди.', 'Your equipped skills are shuffled into a deck, and you hold 3 of them. A card you play goes away for 2 turns at least, and at the start of every turn your hand is full again, so nothing has a cooldown. With fewer than 5 skills two plain cards fill up the deck. From level 4 you can lay a card face down once a turn: say what the foe will do, strike, make a special move or nothing, and when, this turn or the next, from level 8 also the turn after that. It costs the mana of the card and no turn. If you are right, the card strikes by itself, the harder the bolder the guess, and you gain 1 Certainty, 5 at most. If you are wrong, nothing happens and you lose 1. Each Certainty adds 4% damage.'),
  ('the Augur trainer', 'наставник авгурів', 'the Augur trainer'),
  ('The Augur', 'Авгур', 'The Augur'),
  ('A fifteenth class: the Augur. It fights with Spirit and a deck of cards, in a robe and a veil, and it has known all along that you would read this. Its trainer, Madame Perhaps, waits in the Class Masters district in a tent with a lamp in it, and in every city that has class trainers.', 'П''ятнадцятий клас: Авгур. Б''ється Духом і колодою карт, у мантії та вуалі, і завжди знав, що ви це прочитаєте. Мадам Мабуть, наставниця класу, чекає в кварталі майстрів класів у наметі з лампою всередині, а також у кожному місті, де є наставники класів.', 'A fifteenth class: the Augur. It fights with Spirit and a deck of cards, in a robe and a veil, and it has known all along that you would read this. Its trainer, Madame Perhaps, waits in the Class Masters district in a tent with a lamp in it, and in every city that has class trainers.'),
  ('Your skills are a deck. You hold three of them at a time, a card you play goes away for a while, and at the start of every turn your hand is full again. An Augur has no cooldowns, only luck.', 'Ваші вміння це колода. Ви тримаєте три за раз, зіграна карта на якийсь час зникає, а на початку кожного ходу рука знову повна. Авгур не має перезаряджання, лише талан.', 'Your skills are a deck. You hold three of them at a time, a card you play goes away for a while, and at the start of every turn your hand is full again. An Augur has no cooldowns, only luck.'),
  ('Omens: lay a card face down and say what the foe is going to do, and when. If you are right, the card strikes by itself, and the bolder the guess, the harder it hits. It takes no turn.', 'Прикмети: покладіть карту сорочкою догори й скажіть, що зробить ворог і коли. Якщо ви вгадали, карта б''є сама, і що зухваліше припущення, то сильніше. Ходу це не забирає.', 'Omens: lay a card face down and say what the foe is going to do, and when. If you are right, the card strikes by itself, and the bolder the guess, the harder it hits. It takes no turn.'),
  ('Certainty: every omen that comes true makes you surer, and every Certainty makes you stronger. A wrong omen takes one away.', 'Певність: кожна прикмета, що справдилася, додає вам певності, а кожна одиниця Певності робить вас сильнішими. Хибна прикмета забирає одну.', 'Certainty: every omen that comes true makes you surer, and every Certainty makes you stronger. A wrong omen takes one away.'),
  ('Doomreaders expect the worst. Their Certainty counts double, and It Is Written makes everything they have foretold happen at once, whatever the foe thinks about it.', 'Лиховісники чекають найгіршого. Їхня Певність рахується вдвічі, а «Так написано» змушує все провіщене статися негайно, хоч що про це думає ворог.', 'Doomreaders expect the worst. Their Certainty counts double, and It Is Written makes everything they have foretold happen at once, whatever the foe thinks about it.'),
  ('Fatebinders play for a row of three: a pair, three suits or, best of all, one suit. They toss a coin for double or nothing, throw away a hand they do not like, and take a wrong omen back before anybody has seen it.', 'Долеплети грають на ряд із трьох карт: пара, три масті або, найкраще, одна масть. Вони кидають монету на «подвійно або нічого», скидають руку, яка їм не до вподоби, і забирають хибну прикмету, поки ніхто не побачив.', 'Fatebinders play for a row of three: a pair, three suits or, best of all, one suit. They toss a coin for double or nothing, throw away a hand they do not like, and take a wrong omen back before anybody has seen it.'),
  ('In a fight you see your hand as real cards, the omens that wait on the cloth in front of you, and an open eye for each Certainty. When you foretell, a table shows what every guess is worth. Your deck has a place of its own on the Skills page.', 'У бою ви бачите свою руку як справжні карти, прикмети, що чекають, на скатертині перед вами, і розплющене око за кожну одиницю Певності. Коли ви віщуєте, таблиця показує, чого варте кожне припущення. Ваша колода має своє місце на сторінці «Уміння».', 'In a fight you see your hand as real cards, the omens that wait on the cloth in front of you, and an open eye for each Certainty. When you foretell, a table shows what every guess is worth. Your deck has a place of its own on the Skills page.'),
  ('In the ring your rival sees that a card is lying there, and not what it says. Auto-Battle can count the turns of a foe.', 'На арені суперник бачить, що карта лежить, але не бачить, що в ній. Автобій уміє лічити ходи ворога.', 'In the ring your rival sees that a card is lying there, and not what it says. Auto-Battle can count the turns of a foe.'),
  ('Ten specializations: Nightreader, Stargazer, Bonecaster, Doomsayer and Hexturner; Gambler, Croupier, High Roller, Trickhand and Weirdkeeper. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Сновида, Звіздар, Кісткокид, Накликайло і Відведилихо; Азартник, Круп''є, Козир, Шулер і Ниткар. У кожної свої вміння, своя крона й своє листя на двох нових деревах підкласів із 192 вузлами.', 'Ten specializations: Nightreader, Stargazer, Bonecaster, Doomsayer and Hexturner; Gambler, Croupier, High Roller, Trickhand and Weirdkeeper. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('New gear: decks of cards and veils in all ten tiers, at the Curio shop, the Armorer and the Arcane Workshop. Thirteen decks with a name of their own wait in the wild.', 'Нове спорядження: колоди карт і вуалі в усіх десяти тирах, у Крамниці дивовиж, Бронника та в Чародійській майстерні. Тринадцять колод із власними іменами чекають на вас у диких землях.', 'New gear: decks of cards and veils in all ten tiers, at the Curio shop, the Armorer and the Arcane Workshop. Thirteen decks with a name of their own wait in the wild.'),
  ('Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the hand, omens and Certainty in the guide.', 'Також нове: три відповіді, супутник за наймом у таверні з власним деревом, уроки в наставниці й розділ про руку, прикмети й Певність у довіднику.', 'Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the hand, omens and Certainty in the guide.'),
  ('The blindfold and the plumed helm now count as heavy armor, and the nightcap as a robe, like the rest of what their classes wear. They are made where the rest is made.', 'Пов''язка на очі й шолом із пером тепер належать до важкої броні, а нічний ковпак до мантій, як і решта того, що носять їхні класи. Виготовляють їх там, де й решту.', 'The blindfold and the plumed helm now count as heavy armor, and the nightcap as a robe, like the rest of what their classes wear. They are made where the rest is made.'),
  ('The Augur''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Авгура на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Augur''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('decks of cards', 'колоди карт', 'decks of cards'),
  ('Dice', 'Кості', 'Dice'),
  ('anything from {0} to {1} of that damage', 'будь-що від {0} до {1} цієї шкоди', 'anything from {0} to {1} of that damage'),
  ('+{0} of attack for each one that waits', '+{0} атаки за кожну, що чекає', '+{0} of attack for each one that waits'),
  ('As an omen', 'Як прикмета', 'As an omen'),
  ('hits {0} harder when it comes true', 'б''є на {0} сильніше, коли справджується', 'hits {0} harder when it comes true'),
  ('Hand', 'Рука', 'Hand'),
  ('cards more, now and in your next hand: {0}', 'карт більше, зараз і в наступній руці: {0}', 'cards more, now and in your next hand: {0}'),
  ('Card', 'Карта', 'Card'),
  ('when you have played it, it stays away for 2 turns at least', 'зіграна карта відсутня щонайменше 2 ходи', 'when you have played it, it stays away for 2 turns at least'),
  ('Decks of cards', 'Колоди карт', 'Decks of cards'),
  ('Knows what is coming and has bet on it. Spirit and a deck of cards; play from a hand of three, lay a card face down and say what the foe will do next. If you are right, it hurts.', 'Знає, що буде, і вже на це поставив. Дух і колода карт; грайте з руки в три карти, кладіть карту сорочкою догори й кажіть, що ворог зробить далі. Якщо вгадаєте, буде боляче.', 'Knows what is coming and has bet on it. Spirit and a deck of cards; play from a hand of three, lay a card face down and say what the foe will do next. If you are right, it hurts.'),
  ('Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point.', 'Кожне очко: +4 мани, +0,05% вашої мани назад щоходу в бою, а ваші власні лікування й щити сильніші на 0,4%. З двоклинком або колодою карт у руках це ще й ваша атака: +1,5 за очко.', 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point.'),
  ('you start a fight with {0} Certainty', 'ви починаєте бій із {0} Певності', 'you start a fight with {0} Certainty'),
  ('you can hold {0} more Certainty', 'запас Певності більший на {0}', 'you can hold {0} more Certainty'),
  ('each Certainty adds {0} more damage', 'кожна одиниця Певності додає ще {0} шкоди', 'each Certainty adds {0} more damage'),
  ('an omen that comes true hits {0} harder', 'прикмета, що справдилася, б''є на {0} сильніше', 'an omen that comes true hits {0} harder'),
  ('an omen for the turn after next is worth {0} more', 'прикмета на хід через один варта на {0} більше', 'an omen for the turn after next is worth {0} more'),
  ('{0} omen more can wait', 'прикмет, що можуть чекати, більше на {0}', '{0} omen more can wait'),
  ('an omen that comes true heals you for {0} of your max HP', 'прикмета, що справдилася, відновлює {0} ваших макс. ОЗ', 'an omen that comes true heals you for {0} of your max HP'),
  ('an omen that comes true returns {0} of your max mana', 'прикмета, що справдилася, повертає {0} вашої макс. мани', 'an omen that comes true returns {0} of your max mana'),
  ('an omen that comes true raises a shield of {0} of your max HP', 'прикмета, що справдилася, дає щит у {0} ваших макс. ОЗ', 'an omen that comes true raises a shield of {0} of your max HP'),
  ('a wrong omen costs you no Certainty', 'хибна прикмета не забирає Певності', 'a wrong omen costs you no Certainty'),
  ('a wrong omen returns {0} of the mana of its card', 'хибна прикмета повертає {0} мани своєї карти', 'a wrong omen returns {0} of the mana of its card'),
  ('you hold {0} card more', 'карт у руці більше на {0}', 'you hold {0} card more'),
  ('{0} chance that a card you play goes straight back into your hand', 'шанс {0}, що зіграна карта одразу повернеться в руку', '{0} chance that a card you play goes straight back into your hand'),
  ('{0} more damage for each card in your deck after the fifth', '+{0} шкоди за кожну карту в колоді понад п''ять', '{0} more damage for each card in your deck after the fifth'),
  ('every row you close pays {0} more', 'кожен закритий ряд дає на {0} більше', 'every row you close pays {0} more'),
  ('a row of one suit pays {0} more', 'ряд з однієї масті дає на {0} більше', 'a row of one suit pays {0} more'),
  ('a row of three suits pays {0} more', 'ряд із трьох мастей дає на {0} більше', 'a row of three suits pays {0} more'),
  ('a row with a pair pays {0} more', 'ряд із парою дає на {0} більше', 'a row with a pair pays {0} more'),
  ('a row you close heals you for {0} of your max HP', 'закритий ряд відновлює {0} ваших макс. ОЗ', 'a row you close heals you for {0} of your max HP'),
  ('a row you close raises a shield of {0} of your max HP', 'закритий ряд дає щит у {0} ваших макс. ОЗ', 'a row you close raises a shield of {0} of your max HP'),
  ('skills with dice hit {0} harder', 'вміння з костями б''ють на {0} сильніше', 'skills with dice hit {0} harder'),
  ('the lowest your dice can show is {0} higher', 'найменше, що показують ваші кості, вище на {0}', 'the lowest your dice can show is {0} higher'),
  ('you win the toss {0} more often', 'ви виграєте кидок монети на {0} частіше', 'you win the toss {0} more often'),
  ('a won toss adds {0} more to your blows', 'виграний кидок додає вашим ударам ще {0}', 'a won toss adds {0} more to your blows'),
  ('{0} has foretold it: {1} comes true.', '{0} таки має рацію: {1} справджується.', '{0} has foretold it: {1} comes true.'),
  ('{0} has the same card in the hand again. Nobody saw how.', '{0} знову тримає ту саму карту. Ніхто не бачив, як це вийшло.', '{0} has the same card in the hand again. Nobody saw how.'),
  ('{0} lays a card face down and looks at {1}.', '{0} кладе карту сорочкою догори. {1} відчуває на собі погляд.', '{0} lays a card face down and looks at {1}.'),
  ('{0} reads it out: it is written.', '{0} читає вголос: так написано.', '{0} reads it out: it is written.'),
  ('{0} throws three cards away and draws another three.', '{0} скидає три карти й бере інші три.', '{0} throws three cards away and draws another three.'),
  ('{0} tosses a coin and loses: the blows of this turn are worth nothing.', '{0} кидає монету й програє: удари цього ходу не варті нічого.', '{0} tosses a coin and loses: the blows of this turn are worth nothing.'),
  ('{0} tosses a coin and wins: every blow of this turn is doubled.', '{0} кидає монету й виграє: кожен удар цього ходу подвоєно.', '{0} tosses a coin and wins: every blow of this turn is doubled.'),
  ('{0} was wrong about {1}, and takes the card back.', '{0} помиляється щодо ворога ({1}) і забирає карту назад.', '{0} was wrong about {1}, and takes the card back.'),
  ('{0} was wrong about {1}: {2} does not come true.', '{0} помиляється щодо ворога ({1}): {2} не справджується.', '{0} was wrong about {1}: {2} does not come true.'),
  ('All the Certainty goes into the blow: {0}.', 'Уся Певність іде в удар: {0}.', 'All the Certainty goes into the blow: {0}.'),
  ('Just as {0} foretold, it hits', 'Як і віщує {0}, карта б''є', 'Just as {0} foretold, it hits'),
  ('Just as foretold, it hits', 'Як і провіщено, карта б''є', 'Just as foretold, it hits'),
  ('The dice say {0}%.', 'Кості показують {0}%.', 'The dice say {0}%.'),
  ('The row is closed, all of one suit: +{0}%.', 'Ряд закрито, усі однієї масті: +{0}%.', 'The row is closed, all of one suit: +{0}%.'),
  ('The row is closed, no suit twice: +{0}%, and one card more.', 'Ряд закрито, жодна масть не повторюється: +{0}% і ще одна карта.', 'The row is closed, no suit twice: +{0}%, and one card more.'),
  ('The row is closed, with a pair: +{0}%.', 'Ряд закрито, з парою: +{0}%.', 'The row is closed, with a pair: +{0}%.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (17)
with t(k, uk, src) as (values
  ('e_hand_none', 'Цієї карти немає у вас у руці', 'That card is not in your hand'),
  ('e_omen_far', 'Так далеко ви бачите з 8 рівня', 'You see that far from level 8'),
  ('e_omen_full', 'На столі немає місця: прикмет, що чекають, уже {0}', 'There is no room on the table: {0} omens are waiting'),
  ('e_omen_level', 'Прикмети ви читаєте з 4 рівня', 'You read omens from level 4'),
  ('e_omen_mana', 'Для цього потрібно {0} мани', 'You need {0} mana for that'),
  ('e_omen_mute', 'Ця карта про завтра мовчить', 'That card says nothing about tomorrow'),
  ('e_omen_none', 'Ще нічого не провіщено', 'Nothing has been foretold yet'),
  ('e_omen_once', 'Однієї прикмети на хід досить', 'One omen a turn is enough'),
  ('l_hand_back', '{0} знову в руці. Ніхто не бачив, як це вийшло.', '{0} is back in the hand. Nobody saw how.'),
  ('l_hand_new', 'Ці три йдуть. Приходять інші три.', 'Those three go away. Another three come.'),
  ('l_omen_back', 'Не справджується. {0} повертається в руку, і ніхто нічого не бачив.', 'It does not come true. {0} goes back into the hand, and nobody has seen anything.'),
  ('l_omen_false', 'Не справджується: {0}.', 'It does not come true: {0}.'),
  ('l_omen_lay', '{0} лягає на стіл сорочкою догори.', '{0} goes face down on the table.'),
  ('l_omen_true', 'Справджується: {0}.', 'It comes true: {0}.'),
  ('l_omen_written', 'Так написано, отже, так і стається.', 'It is written, and so it happens.'),
  ('l_toss_lost', 'Монета падає не тим боком: цього ходу нічого не рахується.', 'The coin lands the wrong way up: nothing counts this turn.'),
  ('l_toss_won', 'Монета падає як треба: цього ходу все рахується вдвічі.', 'The coin lands the right way up: everything counts double this turn.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (376)
with t(k, uk, src) as (values
  ('Cut the Deck', 'Зняти колоду', 'Cut the Deck'),
  ('You cut the deck. The foe was standing behind it. 150% damage.', 'Ви знімаєте колоду. За нею стояв ворог. 150% шкоди.', 'You cut the deck. The foe was standing behind it. 150% damage.'),
  ('Two of Blades', 'Двійка клинків', 'Two of Blades'),
  ('There are two of them. It says so on the card. 2 hits of 85%.', 'Їх двоє. На карті так і написано. 2 удари по 85%.', 'There are two of them. It says so on the card. 2 hits of 85%.'),
  ('A Good Feeling About This', 'Добре передчуття', 'A Good Feeling About This'),
  ('You get it about twice a year. Once it was only the soup. You hit 18% harder for 3 turns. +1 Certainty.', 'Таке буває разів зо два на рік. Одного разу то була просто юшка. Ви б''єте на 18% сильніше протягом 3 ходів. +1 Певності.', 'You get it about twice a year. Once it was only the soup. You hit 18% harder for 3 turns. +1 Certainty.'),
  ('Reading the Tea Leaves', 'Ворожіння на чаї', 'Reading the Tea Leaves'),
  ('First you have to drink the tea. That is the part that works. You heal 18% of max HP. +1 Certainty.', 'Спершу чай треба випити. Оце й помагає. Ви відновлюєте 18% макс. ОЗ. +1 Певності.', 'First you have to drink the tea. That is the part that works. You heal 18% of max HP. +1 Certainty.'),
  ('You Will Meet a Stranger', 'Чекайте на гостя', 'You Will Meet a Stranger'),
  ('Tall and dark, and coming from the left. 150% arcane damage. The foe hits 20% softer for 3 turns.', 'Високий, темний. Надійде зліва. 150% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'Tall and dark, and coming from the left. 150% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('The Hanged Man', 'Повішений', 'The Hanged Man'),
  ('He says that the view is better from there. 130% shadow damage. Then 35% more every turn for 3 turns.', 'Каже, що звідти краще видно. 130% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'He says that the view is better from there. 130% shadow damage. Then 35% more every turn for 3 turns.'),
  ('I Told You So', 'Хто б сумнівався', 'I Told You So'),
  ('You did not. But you were just about to. 160% arcane damage. +14% for each Certainty you hold.', 'Усі сумнівалися. Ви найдужче. 160% шкоди таємною магією. +14% за кожну одиницю Певності.', 'You did not. But you were just about to. 160% arcane damage. +14% for each Certainty you hold.'),
  ('The Tower', 'Вежа', 'The Tower'),
  ('Somebody always lives on the top floor. 190% lightning damage. The foe misses its next attack.', 'На горішньому поверсі завжди хтось живе. 190% шкоди блискавкою. Ворог пропускає наступну атаку.', 'Somebody always lives on the top floor. 190% lightning damage. The foe misses its next attack.'),
  ('Pick a Card', 'Виберіть карту', 'Pick a Card'),
  ('Any card. Not that one. 190% arcane damage. The dice decide how much of it: from 60% to 190%.', 'Будь-яку. Тільки не цю. 190% шкоди таємною магією. Скільки саме, вирішують кості: від 60% до 190% цього.', 'Any card. Not that one. 190% arcane damage. The dice decide how much of it: from 60% to 190%.'),
  ('The World', 'Світ', 'The World'),
  ('The last card in the deck. It is larger than it looks. 200% arcane damage. All your Certainty goes into the blow: +35% for each.', 'Остання карта в колоді. Вона більша, ніж здається. 200% шкоди таємною магією. У цей удар іде вся ваша Певність: +35% за кожну одиницю.', 'The last card in the deck. It is larger than it looks. 200% arcane damage. All your Certainty goes into the blow: +35% for each.'),
  ('It Gets Worse', 'Далі буде гірше', 'It Gets Worse'),
  ('You do not say what. You only nod. 160% shadow damage. Then 30% more every turn for 3 turns.', 'Що саме, ви не кажете. Лише киваєте. 160% шкоди темрявою. Потім ще 30% щоходу протягом 3 ходів.', 'You do not say what. You only nod. 160% shadow damage. Then 30% more every turn for 3 turns.'),
  ('The Bad News First', 'Спершу погана новина', 'The Bad News First'),
  ('There is no good news. It is only a manner of speaking. 140% arcane damage. As an omen it hits 35% harder.', 'Доброї немає. Це так лише кажуть. 140% шкоди таємною магією. Як прикмета б''є на 35% сильніше.', 'There is no good news. It is only a manner of speaking. 140% arcane damage. As an omen it hits 35% harder.'),
  ('Cold Reading', 'Холодне читання', 'Cold Reading'),
  ('You have suffered a loss. No? Then you will. 150% frost damage. The foe hits 20% softer for 3 turns.', 'Ви пережили втрату. Ні? То переживете. 150% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'You have suffered a loss. No? Then you will. 150% frost damage. The foe hits 20% softer for 3 turns.'),
  ('Mark My Words', 'Згадаєте моє слово', 'Mark My Words'),
  ('The foe does. They are heavy words. 130% arcane damage. The foe takes 12% more damage for 3 turns. +1 Certainty.', 'Ворог згадує. Слово важке. 130% шкоди таємною магією. Ворог зазнає на 12% більше шкоди протягом 3 ходів. +1 Певності.', 'The foe does. They are heavy words. 130% arcane damage. The foe takes 12% more damage for 3 turns. +1 Certainty.'),
  ('Up the Sleeve', 'З рукава', 'Up the Sleeve'),
  ('You have four aces. Then you have four more. 140% damage. You draw one more card at once.', 'У вас чотири тузи. А потім ще чотири. 140% шкоди. Ви одразу берете ще одну карту.', 'You have four aces. Then you have four more. 140% damage. You draw one more card at once.'),
  ('One for You, One for Me', 'Одна вам, одна мені', 'One for You, One for Me'),
  ('And one in the eye. 3 hits of 55%.', 'І одна в око. 3 удари по 55%.', 'And one in the eye. 3 hits of 55%.'),
  ('A Lucky Coin', 'Щаслива монета', 'A Lucky Coin'),
  ('It has stopped three arrows. It has never bought anything. You gain a shield of 12% of max HP. +1 Certainty.', 'Спинила три стріли. Не купила ще нічого. Ви отримуєте щит у 12% макс. ОЗ. +1 Певності.', 'It has stopped three arrows. It has never bought anything. You gain a shield of 12% of max HP. +1 Certainty.'),
  ('The Wheel Turns', 'Колесо крутиться', 'The Wheel Turns'),
  ('It lands on red. So does the foe. 170% lightning damage. The dice decide how much of it: from 60% to 170%. Then 30% more every turn for 3 turns.', 'Випадає червоне. Ворогові теж. 170% шкоди блискавкою. Скільки саме, вирішують кості: від 60% до 170% цього. Потім ще 30% щоходу протягом 3 ходів.', 'It lands on red. So does the foe. 170% lightning damage. The dice decide how much of it: from 60% to 170%. Then 30% more every turn for 3 turns.'),
  ('The Moon, Upside Down', 'Місяць догори дном', 'The Moon, Upside Down'),
  ('Whatever was in it falls out. 160% shadow damage. You drain 25% of the damage as HP.', 'З нього все повипадало. 160% шкоди темрявою. Ви поглинаєте 25% шкоди як ОЗ.', 'Whatever was in it falls out. 160% shadow damage. You drain 25% of the damage as HP.'),
  ('A Page in the Dark', 'Сторінка в темряві', 'A Page in the Dark'),
  ('You cannot read it. It is reading you. 140% shadow damage. Then 40% more every turn for 3 turns.', 'Прочитати її не можна. Це вона читає вас. 140% шкоди темрявою. Потім ще 40% щоходу протягом 3 ходів.', 'You cannot read it. It is reading you. 140% shadow damage. Then 40% more every turn for 3 turns.'),
  ('Somebody Is Standing There', 'Там хтось стоїть', 'Somebody Is Standing There'),
  ('Behind the foe. No, it has moved. 180% shadow damage. The foe hits 25% softer for 3 turns.', 'За спиною у ворога. Ні, вже не там. 180% шкоди темрявою. Ворог б''є на 25% слабше протягом 3 ходів.', 'Behind the foe. No, it has moved. 180% shadow damage. The foe hits 25% softer for 3 turns.'),
  ('Everybody Dreams of It', 'Це сниться всім', 'Everybody Dreams of It'),
  ('Tonight it is awake. 210% shadow damage. +35% for each omen that waits.', 'Цієї ночі воно не спить. 210% шкоди темрявою. +35% за кожну прикмету, що чекає.', 'Tonight it is awake. 210% shadow damage. +35% for each omen that waits.'),
  ('Make a Wish', 'Загадайте бажання', 'Make a Wish'),
  ('Quickly. And lower your head. 150% arcane damage. As an omen it hits 50% harder.', 'Швидше. І пригніться. 150% шкоди таємною магією. Як прикмета б''є на 50% сильніше.', 'Quickly. And lower your head. 150% arcane damage. As an omen it hits 50% harder.'),
  ('Mercury Again', 'Знову Меркурій', 'Mercury Again'),
  ('It is always Mercury. 150% lightning damage. Then 30% more every turn for 3 turns.', 'Завжди це він. 150% шкоди блискавкою. Потім ще 30% щоходу протягом 3 ходів.', 'It is always Mercury. 150% lightning damage. Then 30% more every turn for 3 turns.'),
  ('Nine Planets in a Row', 'Дев''ять планет у ряд', 'Nine Planets in a Row'),
  ('There are eight. The ninth is new. 4 hits of 50% arcane.', 'Їх вісім. Дев''ята нова. 4 удари по 50% таємною магією.', 'There are eight. The ninth is new. 4 hits of 50% arcane.'),
  ('Somebody Put Out the Sun', 'Хтось погасив сонце', 'Somebody Put Out the Sun'),
  ('It will be back. It has always come back. 200% fire damage. The foe misses its next attack.', 'Воно повернеться. Досі завжди поверталося. 200% шкоди вогнем. Ворог пропускає наступну атаку.', 'It will be back. It has always come back. 200% fire damage. The foe misses its next attack.'),
  ('Throw a Six', 'Викинути шістку', 'Throw a Six'),
  ('It has six sides. You have never seen the fifth. 170% damage. The dice decide how much of it: from 60% to 180%.', 'У неї шість боків. П''ятого ви ще не бачили. 170% шкоди. Скільки саме, вирішують кості: від 60% до 180% цього.', 'It has six sides. You have never seen the fifth. 170% damage. The dice decide how much of it: from 60% to 180%.'),
  ('Knuckle by Knuckle', 'Кісточка за кісточкою', 'Knuckle by Knuckle'),
  ('Three of them are yours. Were yours. 3 hits of 60%.', 'Три з них ваші. Були ваші. 3 удари по 60%.', 'Three of them are yours. Were yours. 3 hits of 60%.'),
  ('It Says No', 'Каже, що ні', 'It Says No'),
  ('You had not asked it anything yet. 160% shadow damage. The foe hits 20% softer for 3 turns.', 'Ви ще нічого й не питали. 160% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'You had not asked it anything yet. 160% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('The Long Bone', 'Довга кістка', 'The Long Bone'),
  ('It has never been wrong. It has never been polite either. 200% damage. Then 35% more every turn for 3 turns.', 'Вона ще не помилялася. Чемною теж не була. 200% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'It has never been wrong. It has never been polite either. 200% damage. Then 35% more every turn for 3 turns.'),
  ('The End Is Near', 'Кінець близько', 'The End Is Near'),
  ('About six steps. 150% fire damage. Then 35% more every turn for 3 turns.', 'Кроків шість. 150% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'About six steps. 150% fire damage. Then 35% more every turn for 3 turns.'),
  ('Say It Louder', 'Гучніше', 'Say It Louder'),
  ('The ones at the back have not heard that they are doomed. You hit 20% harder for 3 turns. +2 Certainty.', 'Задні не розчули, що їм кінець. Ви б''єте на 20% сильніше протягом 3 ходів. +2 Певності.', 'The ones at the back have not heard that they are doomed. You hit 20% harder for 3 turns. +2 Certainty.'),
  ('It Was in Small Print', 'Там було дрібним', 'It Was in Small Print'),
  ('At the bottom, under the part about the refund. 170% fire damage. +15% for each Certainty you hold.', 'Унизу, під тим, що про повернення грошей. 170% шкоди вогнем. +15% за кожну одиницю Певності.', 'At the bottom, under the part about the refund. 170% fire damage. +15% for each Certainty you hold.'),
  ('Today, Then', 'То сьогодні', 'Today, Then'),
  ('You kept moving the date. That is over now. 200% fire damage. All your Certainty goes into the blow: +40% for each.', 'Ви весь час переносили дату. Годі. 200% шкоди вогнем. У цей удар іде вся ваша Певність: +40% за кожну одиницю.', 'You kept moving the date. That is over now. 200% fire damage. All your Certainty goes into the blow: +40% for each.'),
  ('Salt over the Shoulder', 'Сіль через плече', 'Salt over the Shoulder'),
  ('The left one. Somebody is standing there. 150% damage. The foe hits 20% softer for 3 turns.', 'Через ліве. Там хтось стоїть. 150% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'The left one. Somebody is standing there. 150% damage. The foe hits 20% softer for 3 turns.'),
  ('Knock on Wood', 'Постукати по дереву', 'Knock on Wood'),
  ('You knock. Something in there knocks back. You defend this turn. You gain a shield of 16% of max HP. +1 Certainty.', 'Ви стукаєте. Зсередини стукають у відповідь. Цього ходу ви захищаєтеся. Ви отримуєте щит у 16% макс. ОЗ. +1 Певності.', 'You knock. Something in there knocks back. You defend this turn. You gain a shield of 16% of max HP. +1 Certainty.'),
  ('Twice That to You', 'І вам удвічі більше', 'Twice That to You'),
  ('You say it kindly. That is what makes it work. 170% shadow damage. You drain 20% of the damage as HP.', 'Ви кажете це лагідно. Тому й діє. 170% шкоди темрявою. Ви поглинаєте 20% шкоди як ОЗ.', 'You say it kindly. That is what makes it work. 170% shadow damage. You drain 20% of the damage as HP.'),
  ('Return to Sender', 'Повернути відправнику', 'Return to Sender'),
  ('It had the wrong address. It has the right one now. 190% arcane damage. The foe misses its next attack. You heal 8% of max HP.', 'Адреса була не та. Тепер та. 190% шкоди таємною магією. Ворог пропускає наступну атаку. Ви відновлюєте 8% макс. ОЗ.', 'It had the wrong address. It has the right one now. 190% arcane damage. The foe misses its next attack. You heal 8% of max HP.'),
  ('All In', 'Ва-банк', 'All In'),
  ('The horse, the house and the other horse. 180% damage. The dice decide how much of it: from 50% to 190%.', 'Кінь, хата і другий кінь. 180% шкоди. Скільки саме, вирішують кості: від 50% до 190% цього.', 'The horse, the house and the other horse. 180% damage. The dice decide how much of it: from 50% to 190%.'),
  ('The Last Coin', 'Остання монета', 'The Last Coin'),
  ('It is the fourth last coin this week. 160% damage. The foe hits 20% softer for 3 turns.', 'Це вже четверта остання за тиждень. 160% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'It is the fourth last coin this week. 160% damage. The foe hits 20% softer for 3 turns.'),
  ('Lucky Socks', 'Щасливі шкарпетки', 'Lucky Socks'),
  ('They have never been washed. It would be a risk. You heal 12% of max HP. +2 Certainty.', 'Їх ніколи не прали. Надто ризиковано. Ви відновлюєте 12% макс. ОЗ. +2 Певності.', 'They have never been washed. It would be a risk. You heal 12% of max HP. +2 Certainty.'),
  ('Do Not Count It Yet', 'Ще не лічіть', 'Do Not Count It Yet'),
  ('Not at the table. Not at home either. 200% shadow damage. Then 35% more every turn for 3 turns.', 'Не за столом. І вдома теж не варто. 200% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів.', 'Not at the table. Not at home either. 200% shadow damage. Then 35% more every turn for 3 turns.'),
  ('Cards on the Table', 'Карти на стіл', 'Cards on the Table'),
  ('All of them, and quickly, and one after another. 3 hits of 60%.', 'Усі, швидко й одну за одною. 3 удари по 60%.', 'All of them, and quickly, and one after another. 3 hits of 60%.'),
  ('A New Deck', 'Нова колода', 'A New Deck'),
  ('You break the seal. You had closed it yourself. You recover 12% of mana. You draw 2 more cards at once.', 'Ви зриваєте печатку. Самі ж її й ставили. Ви відновлюєте 12% мани. Ви одразу берете ще 2 карти.', 'You break the seal. You had closed it yourself. You recover 12% of mana. You draw 2 more cards at once.'),
  ('Burn a Card', 'Спалити карту', 'Burn a Card'),
  ('It is a rule of the game. Nobody said whose card. 160% fire damage. Then 35% more every turn for 3 turns. You draw one more card at once.', 'Таке правило гри. Чию саме карту, ніхто не казав. 160% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів. Ви одразу берете ще одну карту.', 'It is a rule of the game. Nobody said whose card. 160% fire damage. Then 35% more every turn for 3 turns. You draw one more card at once.'),
  ('No More Bets', 'Ставок більше немає', 'No More Bets'),
  ('Hands off the table. That one was a hand. 190% arcane damage. The foe misses its next attack.', 'Руки зі столу. А то чия рука? 190% шкоди таємною магією. Ворог пропускає наступну атаку.', 'Hands off the table. That one was a hand. 190% arcane damage. The foe misses its next attack.'),
  ('Raise', 'Підняти ставку', 'Raise'),
  ('You raise it over your head first. 170% damage. +12% for each Certainty you hold.', 'Спершу ви піднімаєте її над головою. 170% шкоди. +12% за кожну одиницю Певності.', 'You raise it over your head first. 170% damage. +12% for each Certainty you hold.'),
  ('And Raise Again', 'І ще підняти', 'And Raise Again'),
  ('Nobody asked you to. That is why it hurts. 150% lightning damage. Then 30% more every turn for 3 turns. +1 Certainty.', 'Вас ніхто не просив. Тому й болить. 150% шкоди блискавкою. Потім ще 30% щоходу протягом 3 ходів. +1 Певності.', 'Nobody asked you to. That is why it hurts. 150% lightning damage. Then 30% more every turn for 3 turns. +1 Certainty.'),
  ('Look at These Cuffs', 'Гляньте на манжети', 'Look at These Cuffs'),
  ('While they are looking, there is nothing in them. You get +15% critical hit chance for 3 turns. +1 Certainty.', 'Поки на них дивляться, там нічого немає. Ви отримуєте +15% до шансу критичного удару протягом 3 ходів. +1 Певності.', 'While they are looking, there is nothing in them. You get +15% critical hit chance for 3 turns. +1 Certainty.'),
  ('Everything on Black', 'Усе на чорне', 'Everything on Black'),
  ('Then you paint the wheel. 210% shadow damage. All your Certainty goes into the blow: +38% for each.', 'А тоді ви фарбуєте колесо. 210% шкоди темрявою. У цей удар іде вся ваша Певність: +38% за кожну одиницю.', 'Then you paint the wheel. 210% shadow damage. All your Certainty goes into the blow: +38% for each.'),
  ('The Fifth Ace', 'П''ятий туз', 'The Fifth Ace'),
  ('There are four in a deck. Everybody is too polite to say it. 150% damage. Always a critical hit.', 'У колоді їх чотири. Усі надто чемні, щоб сказати. 150% шкоди. Завжди критичний удар.', 'There are four in a deck. Everybody is too polite to say it. 150% damage. Always a critical hit.'),
  ('Marked Cards', 'Крапані карти', 'Marked Cards'),
  ('Now the foe is marked too. 140% damage. The foe takes 12% more damage for 3 turns. You draw one more card at once.', 'Тепер крапаний і ворог. 140% шкоди. Ворог зазнає на 12% більше шкоди протягом 3 ходів. Ви одразу берете ще одну карту.', 'Now the foe is marked too. 140% damage. The foe takes 12% more damage for 3 turns. You draw one more card at once.'),
  ('Is That a Bird', 'Це що, птах', 'Is That a Bird'),
  ('It looks up. They always look up. 160% arcane damage. The foe hits 25% softer for 3 turns.', 'Воно дивиться вгору. Усі дивляться. 160% шкоди таємною магією. Ворог б''є на 25% слабше протягом 3 ходів.', 'It looks up. They always look up. 160% arcane damage. The foe hits 25% softer for 3 turns.'),
  ('Beneath the Tablecloth', 'Під скатертиною', 'Beneath the Tablecloth'),
  ('That is where the game is really played. 200% damage. Then 35% more every turn for 3 turns.', 'Там і йде справжня гра. 200% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'That is where the game is really played. 200% damage. Then 35% more every turn for 3 turns.'),
  ('A Knot in the Thread', 'Вузол на нитці', 'A Knot in the Thread'),
  ('It was a very straight life until you. 150% arcane damage. The foe hits 20% softer for 3 turns.', 'До вас це було дуже рівне життя. 150% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'It was a very straight life until you. 150% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('Spun Double', 'Пряжа вдвоє', 'Spun Double'),
  ('It will hold. They have used it for worse. You and your party heal 16% of max HP.', 'Витримає. Вона й не таке тримала. Ви й ваш загін відновлюєте 16% макс. ОЗ.', 'It will hold. They have used it for worse. You and your party heal 16% of max HP.'),
  ('Cut It Here', 'Різати тут', 'Cut It Here'),
  ('They are arguing where. You have the scissors. 170% damage. 260% on a foe under 30% HP.', 'Вони сперечаються де. А ножиці у вас. 170% шкоди. 260% по ворогові, у якого менш ніж 30% ОЗ.', 'They are arguing where. You have the scissors. 170% damage. 260% on a foe under 30% HP.'),
  ('They Dropped a Stitch', 'Пропустили петлю', 'They Dropped a Stitch'),
  ('Somebody has just fallen through it. 190% arcane damage. You heal 14% of max HP.', 'Хтось саме крізь неї провалився. 190% шкоди таємною магією. Ви відновлюєте 14% макс. ОЗ.', 'Somebody has just fallen through it. 190% arcane damage. You heal 14% of max HP.'),
  ('The Fool', 'Блазень', 'The Fool'),
  ('He walks off the cliff every time. Every time he is fine. 115% damage. You have this card only while your deck is thin.', 'Щоразу сходить з кручі. І щоразу йому нічого. 115% шкоди. Ця карта у вас лише доти, доки колода тонка.', 'He walks off the cliff every time. Every time he is fine. 115% damage. You have this card only while your deck is thin.'),
  ('The Full Cup', 'Повна чаша', 'The Full Cup'),
  ('It is full because nobody has dared to try it. You heal 6% of max HP. You recover 5% of mana. You have this card only while your deck is thin.', 'Повна, бо ніхто не зважився скуштувати. Ви відновлюєте 6% макс. ОЗ. Ви відновлюєте 5% мани. Ця карта у вас лише доти, доки колода тонка.', 'It is full because nobody has dared to try it. You heal 6% of max HP. You recover 5% of mana. You have this card only while your deck is thin.'),
  ('It Is Written', 'Так написано', 'It Is Written'),
  ('In small letters, and by you. But it is written. Every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It costs no turn.', 'Дрібними літерами, і вашою рукою. Але ж написано. Кожна прикмета, що чекає, справджується негайно, хоч що робить ворог, але на 70% своєї сили. Не забирає ходу.', 'In small letters, and by you. But it is written. Every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It costs no turn.'),
  ('Double or Nothing', 'Подвійно або нічого', 'Double or Nothing'),
  ('A coin has two sides. You have seen one of them. You toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing, and all your Certainty is gone. You win 50% of the time, and 6% more often for each Certainty. It costs no turn.', 'У монети два боки. Один із них ви бачили. Ви кидаєте монету. Виграли: до кінця ходу ваші удари подвоєні. Програли: вони не варті нічого, і вся ваша Певність зникає. Шанс виграти 50%, і ще 6% за кожну одиницю Певності. Не забирає ходу.', 'A coin has two sides. You have seen one of them. You toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing, and all your Certainty is gone. You win 50% of the time, and 6% more often for each Certainty. It costs no turn.'),
  ('Another Three', 'Ще три', 'Another Three'),
  ('These three were not yours. You felt it at once. You throw away your hand and draw a new one. It costs no turn.', 'Ці три були не ваші. Ви одразу це відчули. Ви скидаєте всі карти з руки й берете нові. Не забирає ходу.', 'These three were not yours. You felt it at once. You throw away your hand and draw a new one. It costs no turn.'),
  ('Doomreader', 'Лиховісник', 'Doomreader'),
  ('Always expects the worst', 'Завжди чекає найгіршого', 'Always expects the worst'),
  ('It will end badly. You say so every time, and one day all of it will be true.', 'Усе скінчиться погано. Ви кажете це щоразу, і колись справдиться геть усе.', 'It will end badly. You say so every time, and one day all of it will be true.'),
  ('Fatebinder', 'Долеплет', 'Fatebinder'),
  ('Leaves nothing to chance', 'Нічого не лишає на випадок', 'Leaves nothing to chance'),
  ('Luck comes with practice. Yours comes out of your sleeve.', 'Удача приходить із досвідом. Ваша приходить із рукава.', 'Luck comes with practice. Yours comes out of your sleeve.'),
  ('Nightreader', 'Сновида', 'Nightreader'),
  ('You read by the light of things that should not glow.', 'Ви читаєте при світлі того, що світитися не мало б.', 'You read by the light of things that should not glow.'),
  ('Stargazer', 'Звіздар', 'Stargazer'),
  ('The stars are far away and they do not care. You take it personally.', 'Зорі далеко, і їм байдуже. Ви це сприймаєте особисто.', 'The stars are far away and they do not care. You take it personally.'),
  ('Bonecaster', 'Кісткокид', 'Bonecaster'),
  ('You ask the bones. They used to belong to somebody who knew.', 'Ви питаєте в кісток. Колись вони належали тому, хто знав.', 'You ask the bones. They used to belong to somebody who knew.'),
  ('Doomsayer', 'Накликайло', 'Doomsayer'),
  ('You shout it in the market every morning. Today they are listening.', 'Щоранку ви кричите це на ринку. Сьогодні вас слухають.', 'You shout it in the market every morning. Today they are listening.'),
  ('Hexturner', 'Відведилихо', 'Hexturner'),
  ('You turn bad luck away. It goes to the neighbours.', 'Ви відводите лихо. Воно йде до сусідів.', 'You turn bad luck away. It goes to the neighbours.'),
  ('Gambler', 'Азартник', 'Gambler'),
  ('You can stop whenever you want. You have never wanted to.', 'Ви можете спинитися, коли схочете. Ви ще ні разу не хотіли.', 'You can stop whenever you want. You have never wanted to.'),
  ('Croupier', 'Круп''є', 'Croupier'),
  ('Place your bets. You take yours back while nobody is looking.', 'Робіть ставки. Свою ви забираєте, поки ніхто не бачить.', 'Place your bets. You take yours back while nobody is looking.'),
  ('High Roller', 'Козир', 'High Roller'),
  ('You sit only at tables where the chairs are nailed down.', 'Ви сідаєте лише за ті столи, де стільці прибито.', 'You sit only at tables where the chairs are nailed down.'),
  ('Trickhand', 'Шулер', 'Trickhand'),
  ('Your right hand does not know what the left one is doing. It has been told not to ask.', 'Права рука не знає, що робить ліва. Їй веліли не питати.', 'Your right hand does not know what the left one is doing. It has been told not to ask.'),
  ('Weirdkeeper', 'Ниткар', 'Weirdkeeper'),
  ('Three old women spin the thread. You hold the ball of wool.', 'Три бабусі прядуть нитку. Ви тримаєте клубок.', 'Three old women spin the thread. You hold the ball of wool.'),
  ('It Is All in Your Face', 'Усе на обличчі написано', 'It Is All in Your Face'),
  ('Stayed at Home That Day', 'Того дня краще вдома', 'Stayed at Home That Day'),
  ('Nothing Left to Lose', 'Втрачати вже нічого', 'Nothing Left to Lose'),
  ('Cross My Palm', 'Позолотіть ручку', 'Cross My Palm'),
  ('Black Coffee', 'Чорна кава', 'Black Coffee'),
  ('Sleeps with One Eye', 'Спить одним оком', 'Sleeps with One Eye'),
  ('A Stiff Neck', 'Затерпла шия', 'A Stiff Neck'),
  ('Born Under It', 'Під нею й народжені', 'Born Under It'),
  ('Grandfather''s Teeth', 'Дідусеві зуби', 'Grandfather''s Teeth'),
  ('Rattles When You Walk', 'Торохтить на ходу', 'Rattles When You Walk'),
  ('A Voice Like a Gate', 'Голос як брама', 'A Voice Like a Gate'),
  ('Right Once a Year', 'Раз на рік має рацію', 'Right Once a Year'),
  ('A Horseshoe in the Hat', 'Підкова в капелюсі', 'A Horseshoe in the Hat'),
  ('Nettles in the Pocket', 'Кропива в кишені', 'Nettles in the Pocket'),
  ('One More Round', 'Ще одну партію', 'One More Round'),
  ('Has Lost a Boot Before', 'Уже програвали чобіт', 'Has Lost a Boot Before'),
  ('White Gloves', 'Білі рукавички', 'White Gloves'),
  ('Deals with Both Hands', 'Здає обома руками', 'Deals with Both Hands'),
  ('Tips the Doorman', 'Дає на чай швейцарові', 'Tips the Doorman'),
  ('A Diamond Pin', 'Шпилька з діамантом', 'A Diamond Pin'),
  ('Sits by the Door', 'Сідає біля дверей', 'Sits by the Door'),
  ('Eleven Fingers', 'Одинадцять пальців', 'Eleven Fingers'),
  ('Tea with Three Sugars', 'Чай із трьома ложками', 'Tea with Three Sugars'),
  ('A Very Long Scarf', 'Дуже довгий шарф', 'A Very Long Scarf'),
  ('Far Sight', 'Далекий зір', 'Far Sight'),
  ('You see it from a long way off. It does not get better as it comes closer.', 'Ви бачите це здалеку. Ближче воно не кращає.', 'You see it from a long way off. It does not get better as it comes closer.'),
  ('Plain Sight', 'На видноті', 'Plain Sight'),
  ('It was on the table the whole time.', 'Воно весь час лежало на столі.', 'It was on the table the whole time.'),
  ('Everything Means Something', 'Усе щось та означає', 'Everything Means Something'),
  ('The crow. The spoon. The other crow.', 'Ворона. Ложка. Друга ворона.', 'The crow. The spoon. The other crow.'),
  ('Nobody Invites You Any More', 'Вас більше не запрошують', 'Nobody Invites You Any More'),
  ('You told one bride the truth. Only one.', 'Ви сказали правду одній нареченій. Лише одній.', 'You told one bride the truth. Only one.'),
  ('Open Window', 'Відчинене вікно', 'Open Window'),
  ('Drawn Curtains', 'Запнуті штори', 'Drawn Curtains'),
  ('Nights Without Sleep', 'Ночі без сну', 'Nights Without Sleep'),
  ('You counted sheep. One of them counted you.', 'Ви лічили овець. Одна з них лічила вас.', 'You counted sheep. One of them counted you.'),
  ('Bedtime Story', 'Казка на ніч', 'Bedtime Story'),
  ('The Lamp Is Out', 'Лампа згасла', 'The Lamp Is Out'),
  ('You can still see the page. That is not the lamp.', 'Сторінку й далі видно. Але це не лампа.', 'You can still see the page. That is not the lamp.'),
  ('Wake Up', 'Прокидайтеся', 'Wake Up'),
  ('You have told everybody this. Nobody was asleep.', 'Ви казали це всім. Ніхто й не спав.', 'You have told everybody this. Nobody was asleep.'),
  ('Next Year', 'Наступного року', 'Next Year'),
  ('Next Week', 'Наступного тижня', 'Next Week'),
  ('Charted Stars', 'Записані зорі', 'Charted Stars'),
  ('You have named all of them after the same person.', 'Усі ви назвали на честь однієї людини.', 'You have named all of them after the same person.'),
  ('It Was in the Stars', 'Так стояли зорі', 'It Was in the Stars'),
  ('A Hole in the Roof', 'Діра в даху', 'A Hole in the Roof'),
  ('Now it is an observatory.', 'Тепер це обсерваторія.', 'Now it is an observatory.'),
  ('The Last One Blinked', 'Остання кліпнула', 'The Last One Blinked'),
  ('You waved. It is polite.', 'Ви помахали. Так чемно.', 'You waved. It is polite.'),
  ('Weighted', 'Зі свинцем', 'Weighted'),
  ('Hollow', 'Порожниста', 'Hollow'),
  ('Bones in the Bag', 'Кістки в торбі', 'Bones in the Bag'),
  ('One of them hums. You have stopped looking for it.', 'Одна з них наспівує. Ви вже не шукаєте яка.', 'One of them hums. You have stopped looking for it.'),
  ('Ask Nicely', 'Питайте чемно', 'Ask Nicely'),
  ('Two of Them Agree', 'Дві згодні', 'Two of Them Agree'),
  ('It has not happened before. You put the others away.', 'Такого ще не було. Решту ви сховали.', 'It has not happened before. You put the others away.'),
  ('They Asked You Back', 'Вони питають у відповідь', 'They Asked You Back'),
  ('You did not know either.', 'Ви теж не знали.', 'You did not know either.'),
  ('No Doubt About It', 'Жодного сумніву', 'No Doubt About It'),
  ('Told You at Breakfast', 'Казали ще за сніданком', 'Told You at Breakfast'),
  ('Ends of the World', 'Кінці світу', 'Ends of the World'),
  ('You have announced eleven. This one is the good one.', 'Ви оголосили одинадцять. Цей справжній.', 'You have announced eleven. This one is the good one.'),
  ('Any Minute Now', 'Ось-ось', 'Any Minute Now'),
  ('An Empty Market', 'Порожній ринок', 'An Empty Market'),
  ('They have all gone home to pack. You are a little proud.', 'Усі пішли додому складатися. Вам трохи приємно.', 'They have all gone home to pack. You are a little proud.'),
  ('As Announced', 'Як і було оголошено', 'As Announced'),
  ('It was on a Tuesday. You had said Wednesday.', 'У вівторок. Ви казали, що в середу.', 'It was on a Tuesday. You had said Wednesday.'),
  ('Crossed Fingers', 'Схрещені пальці', 'Crossed Fingers'),
  ('Crossed Toes', 'Схрещені пальці ніг', 'Crossed Toes'),
  ('Broken Mirrors', 'Розбиті дзеркала', 'Broken Mirrors'),
  ('Seven years each. You have booked four centuries.', 'По сім років за кожне. У вас розписано на чотири століття.', 'Seven years each. You have booked four centuries.'),
  ('Spit Three Times', 'Тричі сплюнути', 'Spit Three Times'),
  ('The Neighbours Have Moved', 'Сусіди виїхали', 'The Neighbours Have Moved'),
  ('They left a note. It is about you.', 'Лишили записку. Вона про вас.', 'They left a note. It is about you.'),
  ('Nothing Ever Happens Here', 'Тут ніколи нічого не стається', 'Nothing Ever Happens Here'),
  ('You work very hard for that.', 'Ви для цього тяжко працюєте.', 'You work very hard for that.'),
  ('Long Fingers', 'Довгі пальці', 'Long Fingers'),
  ('They are in the deck before the deck is open.', 'Вони вже в колоді, а колоду ще не відкрили.', 'They are in the deck before the deck is open.'),
  ('Quick Fingers', 'Швидкі пальці', 'Quick Fingers'),
  ('Nobody saw it. You are not sure yourself.', 'Ніхто не помітив. Ви й самі не певні.', 'Nobody saw it. You are not sure yourself.'),
  ('Three of a Kind', 'Три однакові', 'Three of a Kind'),
  ('The third one is from another deck. Do not turn it over.', 'Третя з іншої колоди. Не перевертайте її.', 'The third one is from another deck. Do not turn it over.'),
  ('The House Always Wins', 'Заклад не програє', 'The House Always Wins'),
  ('It was not your house. You know that now.', 'Заклад був не ваш. Тепер ви це знаєте.', 'It was not your house. You know that now.'),
  ('Two-Headed Coin', 'Монета з двома орлами', 'Two-Headed Coin'),
  ('Borrowed Coin', 'Позичена монета', 'Borrowed Coin'),
  ('Lucky Nights', 'Щасливі ночі', 'Lucky Nights'),
  ('You remember all six.', 'Ви пам''ятаєте всі шість.', 'You remember all six.'),
  ('One More and I Go Home', 'Ще раз, і додому', 'One More and I Go Home'),
  ('Somebody Else''s Horse', 'Чужий кінь', 'Somebody Else''s Horse'),
  ('You won it fairly. It does not believe you.', 'Ви виграли його чесно. Він вам не вірить.', 'You won it fairly. It does not believe you.'),
  ('Home by Morning', 'Удома до ранку', 'Home by Morning'),
  ('It is somebody else''s home. You won that too.', 'Дім чужий. Його ви теж виграли.', 'It is somebody else''s home. You won that too.'),
  ('Six Decks at Once', 'Шість колод разом', 'Six Decks at Once'),
  ('A Thin Deck', 'Тонка колода', 'A Thin Deck'),
  ('Cards Dealt', 'Роздані карти', 'Cards Dealt'),
  ('Nobody has complained. Nobody has come back either.', 'Ніхто не скаржився. Ніхто й не повертався.', 'Nobody has complained. Nobody has come back either.'),
  ('The House Pays', 'Платить заклад', 'The House Pays'),
  ('The Chair Is Warm', 'Стілець іще теплий', 'The Chair Is Warm'),
  ('Somebody has just lost everything on it. Sit down.', 'На ньому щойно програли все. Сідайте.', 'Somebody has just lost everything on it. Sit down.'),
  ('Closing Time', 'Зачиняємося', 'Closing Time'),
  ('You turn the sign over. It is an ace.', 'Ви перевертаєте табличку. Там туз.', 'You turn the sign over. It is an ace.'),
  ('Three Aces', 'Три тузи', 'Three Aces'),
  ('A Bit of Everything', 'Усього потроху', 'A Bit of Everything'),
  ('Tables Closed', 'Зачинені столи', 'Tables Closed'),
  ('They see you coming and put the chairs up.', 'Щойно вас побачать, піднімають стільці на столи.', 'They see you coming and put the chairs up.'),
  ('Keep the Change', 'Решти не треба', 'Keep the Change'),
  ('A Room Without a Number', 'Кімната без номера', 'A Room Without a Number'),
  ('It is free. It has been free for you since the fire.', 'Безкоштовна. Для вас вона безкоштовна відтоді, як сталася пожежа.', 'It is free. It has been free for you since the fire.'),
  ('The Last Table', 'Останній стіл', 'The Last Table'),
  ('You are the only one at it. You are losing.', 'За ним лише ви. І ви програєте.', 'You are the only one at it. You are losing.'),
  ('Out the Window', 'Через вікно', 'Out the Window'),
  ('Down the Drainpipe', 'По ринві', 'Down the Drainpipe'),
  ('Taverns You Cannot Enter', 'Шинки, куди вам зась', 'Taverns You Cannot Enter'),
  ('There is a drawing of you by the door. It is not even a good one.', 'Біля дверей висить ваш портрет. Ще й невдалий.', 'There is a drawing of you by the door. It is not even a good one.'),
  ('It Was Never There', 'Її там і не було', 'It Was Never There'),
  ('A Card Behind the Ear', 'Карта за вухом', 'A Card Behind the Ear'),
  ('It is not your ear.', 'Вухо не ваше.', 'It is not your ear.'),
  ('Nobody Is Dealing', 'Ніхто не здає', 'Nobody Is Dealing'),
  ('And still everybody has cards.', 'А карти в усіх є.', 'And still everybody has cards.'),
  ('Long Thread', 'Довга нитка', 'Long Thread'),
  ('Strong Thread', 'Міцна нитка', 'Strong Thread'),
  ('Yards of Wool', 'Сажні вовни', 'Yards of Wool'),
  ('The cat has been told. The cat has its own view.', 'Котові казали. У кота своя думка.', 'The cat has been told. The cat has its own view.'),
  ('Not That Thread', 'Не ту нитку', 'Not That Thread'),
  ('The Fourth Chair', 'Четвертий стілець', 'The Fourth Chair'),
  ('They have kept it for you. You are in no hurry.', 'Його тримають для вас. Ви не поспішаєте.', 'They have kept it for you. You are in no hurry.'),
  ('End of the Ball', 'Кінець клубка', 'End of the Ball'),
  ('You find another one in your pocket.', 'У кишені знаходиться ще один.', 'You find another one in your pocket.'),
  ('Just as I Thought', 'Так і думалося', 'Just as I Thought'),
  ('You strike back for 60% of your attack and recover 5% of your health.', 'Ви б''єте у відповідь на 60% вашої атаки й відновлюєте 5% здоров''я.', 'You strike back for 60% of your attack and recover 5% of your health.'),
  ('A card was already in the air.', 'Карта вже була в повітрі.', 'A card was already in the air.'),
  ('A Card for That', 'На це є карта', 'A Card for That'),
  ('The blow is halved, the foe is left Cursed and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Прокляття», а ви відновлюєте 6% мани.', 'The blow is halved, the foe is left Cursed and you recover 6% of your mana.'),
  ('It lands on the card. The card has seen this before.', 'Удар влучає в карту. Карта таке вже бачила.', 'It lands on the card. The card has seen this before.'),
  ('Not in the Cards', 'Карти такого не кажуть', 'Not in the Cards'),
  ('Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'Раз на бій: ви лишаєтеся живі з 12% здоров''я, і здіймається щит у 22%.', 'Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.'),
  ('Death is only a card. This one goes back into the deck.', 'Смерть — це лише карта. Оця йде назад у колоду.', 'Death is only a card. This one goes back into the deck.'),
  ('Bad News Before Breakfast', 'Погана новина натще', 'Bad News Before Breakfast'),
  ('Doomreader only. Stronger skills.', 'Лише для Лиховісника. Сильніші вміння.', 'Doomreader only. Stronger skills.'),
  ('An Honest Face', 'Чесне обличчя', 'An Honest Face'),
  ('Fatebinder only. More attack.', 'Лише для Долеплета. Більше атаки.', 'Fatebinder only. More attack.'),
  ('Study: It Is All in Your Face', 'Вивчення: Усе на обличчі написано', 'Study: It Is All in Your Face'),
  ('The bonuses of the It Is All in Your Face mastery grow while you wear it.', 'Бонуси майстерності «Усе на обличчі написано» зростають, поки ви її носите.', 'The bonuses of the It Is All in Your Face mastery grow while you wear it.'),
  ('Study: Stayed at Home That Day', 'Вивчення: Того дня краще вдома', 'Study: Stayed at Home That Day'),
  ('The bonuses of the Stayed at Home That Day mastery grow while you wear it.', 'Бонуси майстерності «Того дня краще вдома» зростають, поки ви її носите.', 'The bonuses of the Stayed at Home That Day mastery grow while you wear it.'),
  ('Study: Nothing Left to Lose', 'Вивчення: Втрачати вже нічого', 'Study: Nothing Left to Lose'),
  ('The bonuses of the Nothing Left to Lose mastery grow while you wear it.', 'Бонуси майстерності «Втрачати вже нічого» зростають, поки ви її носите.', 'The bonuses of the Nothing Left to Lose mastery grow while you wear it.'),
  ('Study: Cross My Palm', 'Вивчення: Позолотіть ручку', 'Study: Cross My Palm'),
  ('The bonuses of the Cross My Palm mastery grow while you wear it.', 'Бонуси майстерності «Позолотіть ручку» зростають, поки ви її носите.', 'The bonuses of the Cross My Palm mastery grow while you wear it.'),
  ('Crosses the Road First', 'Першою переходить дорогу', 'Crosses the Road First'),
  ('Stares at the Corner', 'Дивиться в куток', 'Stares at the Corner'),
  ('Knew Before the Thunder', 'Знає ще до грому', 'Knew Before the Thunder'),
  ('Sits Where It Hurts', 'Лягає, де болить', 'Sits Where It Hurts'),
  ('Howls on the Fourth', 'Виє на четвертий раз', 'Howls on the Fourth'),
  ('Hides under the Bed', 'Ховається під ліжко', 'Hides under the Bed'),
  ('Skill, every 5 turns: hides, comes back with dust on its nose and heals you for 10%.', 'Уміння, кожні 5 ходів: ховається, вертається з пилюкою на носі й зцілює вас на 10%.', 'Skill, every 5 turns: hides, comes back with dust on its nose and heals you for 10%.'),
  ('Seen Three Owners Off', 'Пережила трьох хазяїв', 'Seen Three Owners Off'),
  ('Born on a Friday', 'Народилася в п''ятницю', 'Born on a Friday'),
  ('Knows the Other Deck', 'Знає другу колоду', 'Knows the Other Deck'),
  ('Heads, Then Tails', 'Орел, а тоді решка', 'Heads, Then Tails'),
  ('Points with Its Nose', 'Показує носом', 'Points with Its Nose'),
  ('Bets on Itself', 'Ставить на себе', 'Bets on Itself'),
  ('Knocks Over the Table', 'Перекидає стіл', 'Knocks Over the Table'),
  ('Skill, every 5 turns: knocks the table over for 200% damage.', 'Уміння, кожні 5 ходів: перекидає стіл на 200% шкоди.', 'Skill, every 5 turns: knocks the table over for 200% damage.'),
  ('Nine Lives, Some Left', 'Дев''ять життів, трохи є', 'Nine Lives, Some Left'),
  ('Unlucky Cat', 'Безталанний Кіт', 'Unlucky Cat'),
  ('Everybody it has ever met has had bad luck. It would like to say that it was there first.', 'Кожному, кого він зустрічав, не щастило. Кіт просить зауважити, що він там був перший.', 'Everybody it has ever met has had bad luck. It would like to say that it was there first.'),
  ('Augur trainer', 'Наставник авгурів', 'Augur trainer'),
  ('A tent with a lamp in it. You were expected. The tea is cold, so you are late.', 'Намет, у ньому лампа. На вас чекали. Чай холодний, отже, ви спізнилися.', 'A tent with a lamp in it. You were expected. The tea is cold, so you are late.'),
  ('A Bad Sign', 'Лиха ознака', 'A Bad Sign'),
  ('Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.', 'Сідайте, я знала, що ви прийдете. Я кажу це всім, і всі приходять. Я Мадам Мабуть. Ви хочете знати, що буде. Я теж. Щури з''їли мою найкращу карту, Сонце, і від вівторка всі мої ворожіння хмарні. Знайдіть чотирьох. За карту не хвилюйтеся, я намалюю іншу. Але дивіться на щурів: перш ніж котрийсь стрибне, скажіть собі, що він зробить. Вгадали, приходьте, і я дам вам колоду. Не вгадали, теж приходьте. З цього здебільшого й складається ремесло.', 'Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.'),
  ('Deck of Cards', 'Колода карт', 'Deck of Cards'),
  ('Two-handed: a deck of cards with sharp edges, thrown one at a time. It hits with your Spirit and half of your Intellect. +3% critical chance, reach 4.', 'Дворучна: колода карт із гострими краями, які кидають по одній. Б''є вашим Духом і половиною Інтелекту. +3% до шансу критичного удару, досяжність 4.', 'Two-handed: a deck of cards with sharp edges, thrown one at a time. It hits with your Spirit and half of your Intellect. +3% critical chance, reach 4.'),
  ('Decks of cards', 'Колоди карт', 'Decks of cards'),
  ('Decks of cards, for the Augur.', 'Колоди карт, для Авгура.', 'Decks of cards, for the Augur.'),
  ('Tavern Deck', 'Шинкова колода', 'Tavern Deck'),
  ('Travelling Deck', 'Мандрівна колода', 'Travelling Deck'),
  ('Painted Deck', 'Мальована колода', 'Painted Deck'),
  ('Lacquered Deck', 'Лакована колода', 'Lacquered Deck'),
  ('Gilt-Edged Deck', 'Золотообрізна колода', 'Gilt-Edged Deck'),
  ('Ivory Deck', 'Кістяна колода', 'Ivory Deck'),
  ('Ebony Deck', 'Ебенова колода', 'Ebony Deck'),
  ('Moon-Cut Deck', 'Місячна колода', 'Moon-Cut Deck'),
  ('Prophet''s Deck', 'Пророча колода', 'Prophet''s Deck'),
  ('Final Deck', 'Остаточна колода', 'Final Deck'),
  ('They cannot see your face. It helps when you are guessing.', 'Обличчя під нею не видно. Коли вгадуєш, це помагає.', 'They cannot see your face. It helps when you are guessing.'),
  ('Linen Veil', 'Лляна вуаль', 'Linen Veil'),
  ('Muslin Veil', 'Муслінова вуаль', 'Muslin Veil'),
  ('Woollen Veil', 'Вовняна вуаль', 'Woollen Veil'),
  ('Lace Veil', 'Мереживна вуаль', 'Lace Veil'),
  ('Beaded Veil', 'Бісерна вуаль', 'Beaded Veil'),
  ('Velvet Veil', 'Оксамитова вуаль', 'Velvet Veil'),
  ('Silken Veil', 'Шовкова вуаль', 'Silken Veil'),
  ('Smoke Veil', 'Димна вуаль', 'Smoke Veil'),
  ('Seer''s Veil', 'Віща вуаль', 'Seer''s Veil'),
  ('Unseen Veil', 'Невидима вуаль', 'Unseen Veil'),
  ('Fifty-One Cards', 'П''ятдесят одна карта', 'Fifty-One Cards'),
  ('You do not know which one is missing. The deck does.', 'Якої бракує, ви не знаєте. Колода знає.', 'You do not know which one is missing. The deck does.'),
  ('Uncle''s Marked Deck', 'Дядькова крапана колода', 'Uncle''s Marked Deck'),
  ('He marked them so well that he could not read the marks.', 'Дядько крапив так добре, що сам не міг розібрати.', 'He marked them so well that he could not read the marks.'),
  ('Solitaire', 'Пасьянс', 'Solitaire'),
  ('It has never come out. It will not come out today.', 'Ще ні разу не зійшовся. І сьогодні не зійдеться.', 'It has never come out. It will not come out today.'),
  ('Seven Jokers', 'Сім джокерів', 'Seven Jokers'),
  ('The rest of the deck does not find it funny.', 'Решті колоди не смішно.', 'The rest of the deck does not find it funny.'),
  ('The Queen Is Looking Away', 'Дама дивиться вбік', 'The Queen Is Looking Away'),
  ('In every deck she looks at you. In this one she knows something.', 'У кожній колоді вона дивиться на вас. У цій вона щось знає.', 'In every deck she looks at you. In this one she knows something.'),
  ('Wet Cards', 'Мокрі карти', 'Wet Cards'),
  ('They stick together. That is loyalty.', 'Злипаються. Оце вірність.', 'They stick together. That is loyalty.'),
  ('What Was Under the Cloth', 'Що було під скатертиною', 'What Was Under the Cloth'),
  ('You lifted the corner. You put it down again.', 'Ви підняли кутик. І опустили назад.', 'You lifted the corner. You put it down again.'),
  ('A Marriage in Spring', 'Весілля навесні', 'A Marriage in Spring'),
  ('It says so on every card. There are fifty-two weddings.', 'Так написано на кожній карті. Це п''ятдесят два весілля.', 'It says so on every card. There are fifty-two weddings.'),
  ('The King Has a Knife', 'У короля ніж', 'The King Has a Knife'),
  ('He always had. People look at the crown.', 'Він там завжди був. Просто всі дивляться на корону.', 'He always had. People look at the crown.'),
  ('Thirteen, Thirteen, Thirteen', 'Тринадцять, тринадцять, тринадцять', 'Thirteen, Thirteen, Thirteen'),
  ('All the other cards have left.', 'Решта карт пішла.', 'All the other cards have left.'),
  ('Ashes of a Better Hand', 'Попіл кращої руки', 'Ashes of a Better Hand'),
  ('Somebody threw it in the fire. It would have won.', 'Хтось кинув карти у вогонь. З ними б виграли.', 'Somebody threw it in the fire. It would have won.'),
  ('The Card Nobody Drew', 'Карта, якої ніхто не витягнув', 'The Card Nobody Drew'),
  ('It has been at the bottom for four hundred years. It is not in a hurry.', 'Вона на дні вже чотириста років. І не поспішає.', 'It has been at the bottom for four hundred years. It is not in a hurry.'),
  ('The Rest Is Silence and Spades', 'Далі тиша й піки', 'The Rest Is Silence and Spades'),
  ('You turn them over, one after another. You stop smiling at the third.', 'Ви перевертаєте одну за одною. На третій перестаєте усміхатися.', 'You turn them over, one after another. You stop smiling at the third.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
