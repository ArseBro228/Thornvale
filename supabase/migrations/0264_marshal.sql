-- v0.35.4 "The Marshal": the thirteenth class.
--   Command   0 to 5, one more every turn. It is spent on orders, and an order takes no turn; one can be given each turn.
--   orders    Strike! (one more action this turn for whoever gets it; a companion and everything that was called strikes at once), Shields up! (every blow of
--             this turn is halved, and a small shield), Focus! (the foe is marked: every new hand, and every skill that has not hit it yet, makes the next blow
--             stronger). An order goes to the hero, to the companion, or to a member of the party.
--   subclass  Linebreaker: a banner that stands (m_state.ba, shared by the party): everybody hits harder and is hurt less for every turn it has stood, and an
--             order reaches everybody. It falls when its bearer steps back or takes an announced blow without defending. Or it is taken up for a charge.
--             Tactician: a plan of three steps (attack, skill, defend), written in advance. A step that goes as planned is stronger; a finished plan pays off
--             by its last step, more for every different step in it; a planned defence that meets an announced blow takes nearly nothing of it.
--             Countermand takes the announced move away from the foe.
-- New keys in skills.fx: cmd: n, held: x, flag: x, root: n, bid: 'strike' | 'shields' | 'focus', crew: [n, x], fits: 1, void: 1, plant: 1, charge: x.
-- New keys on the mechanic (h_state.cm): n (Command), og (the turn of the last order), sx (the turn in which Strike! was given: its bonus), bw (the turn from which
--   a banner can be planted again), pl (the plan: three of a, s, g), ps (steps done), pa (the turn of the last step), fs (the turn that was foreseen).
-- New keys on the foe (m_state, shared by a party): ba {n, by, d, g} the banner; fo {t, x, by: [...]} the mark of Focus!.
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/marshal.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A thirteenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''twinsoul''::text%' and pg_get_constraintdef(oid) not like '%''marshal''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''twinsoul''::text', '''twinsoul''::text, ''marshal''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', '(s.fx ? ''sworn'' or s.fx ? ''side'') then', '(s.fx ? ''sworn'' or s.fx ?| array[''side'', ''plant'', ''charge'', ''void'']) then');
select pg_temp.patch('public.skill_tags(public.skills)', 's.fx ?| array[''side'', ''provoke'']', 's.fx ?| array[''side'', ''provoke'', ''charge'', ''cmd'', ''held'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('linebreaker', 'marshal', 'Linebreaker', 'Banner in the front line', 'Wherever you put the banner is the front. People come and stand by it, and then it moves forward.', '{"hp_pct":0.06,"def_pct":0.05,"dmg_pct":0.04}', 25),
('tactician', 'marshal', 'Tactician', 'A plan three turns long', 'You have a map, a pencil and an opinion about what happens next. It is annoying how often you are right.', '{"dmg_pct":0.06,"crit":0.03,"mregen":0.01}', 26)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('banneret', 'marshal', 'Banneret', 'You carry the flag. It is the heaviest thing on the field, and everybody else is allowed a sword.', 1, 'linebreaker'),
('lancer', 'marshal', 'Lancer', 'You were cavalry. The horse retired. You still run in the same way.', 2, 'linebreaker'),
('shieldcaptain', 'marshal', 'Shieldcaptain', 'You do not have a shield. You have eleven, and people attached to them.', 3, 'linebreaker'),
('drillmaster', 'marshal', 'Drillmaster', 'Again. No. Again. That was nearly it. Again.', 4, 'linebreaker'),
('quartermaster', 'marshal', 'Quartermaster', 'An army walks on its stomach. You have the key to the stomach.', 5, 'linebreaker'),
('strategist', 'marshal', 'Strategist', 'You won this fight last Tuesday, on a tablecloth, with two forks and a pea.', 1, 'tactician'),
('feinter', 'marshal', 'Feinter', 'You were never going to do that. You were never going to do this either.', 2, 'tactician'),
('skirmisher', 'marshal', 'Skirmisher', 'In, out, in again, and home before anybody has counted you.', 3, 'tactician'),
('spymaster', 'marshal', 'Spymaster', 'You know what it had for breakfast, who cooked it, and where the cook is now.', 4, 'tactician'),
('signaller', 'marshal', 'Signaller', 'One flag is attack, two flags is retreat, three flags is laundry.', 5, 'tactician')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (61)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('pointed_remark', 'marshal', 'Pointed Remark', 'It has a flag on it, so that nobody misses it. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('left_right_left', 'marshal', 'Left, Right, Left', 'The foe is the first to lose count. 3 hits of 60%.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('lead_by_example', 'marshal', 'Lead by Example', 'You go first. Then you check that somebody is behind you. 150% damage. +1 Command.', 10, 6, 10, 'class', null, 'physical', 20, 597, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"cmd":1}'),
('a_few_words', 'marshal', 'A Few Words', 'Somebody cries. You were only saying where to stand. You and your party hit 18% harder for 3 turns. +1 Command.', 15, 6, 15, 'class', null, 'support', 24, 1142, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, 'atk', 0.18, 3, null, '{"cmd":1}'),
('the_cavalry_is_coming', 'marshal', 'The Cavalry Is Coming', 'It is not. It works anyway. 170% shadow damage. The foe hits 20% softer for 3 turns.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('everybody_push', 'marshal', 'Everybody Push', 'Three of them came for the soup. 150% damage. 3 soldiers come with you and hit for 40% of your attack each.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"crew":[3,0.4]}'),
('roll_call', 'marshal', 'Roll Call', 'Everybody answers. One of them answers twice. You and your party heal 20% of max HP. It sheds your bleeding, burning and poison.', 38, 9, 38, 'class', null, 'support', 45, 5055, true, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0, null, '{"cleanse":1}'),
('straight_through_the_wall', 'marshal', 'Straight Through the Wall', 'The wall was not on the map. 210% damage. The foe misses its next attack.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 2.1, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('said_loudly', 'marshal', 'Said Loudly', 'That is most of the work. 160% lightning damage. +24% for each Command you hold.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{"held":0.24}'),
('the_whole_army', 'marshal', 'The Whole Army', 'It is a small army. It has a very large drum. 200% damage. 5 soldiers come with you and hit for 35% of your attack each. +2 Command.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"crew":[5,0.35],"cmd":2}'),
('stand_here', 'marshal', 'Stand Here', 'You point at the ground. The ground seems surprised. You defend this turn. You gain a shield of 14% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.', 10, 6, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.14, 1, 'physical', null, false, null, 0, 0, 'linebreaker', '{"root":1}'),
('one_line_two_halves', 'marshal', 'One Line, Two Halves', 'There was one line. Now there are two shorter ones. 160% damage. Then 30% more every turn for 3 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'linebreaker', '{}'),
('shoulder_to_shoulder', 'marshal', 'Shoulder to Shoulder', 'If you are one shoulder short, you borrow it. 140% damage. +14% for each turn your banner has stood.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'linebreaker', '{"flag":0.14}'),
('nobody_said_stop', 'marshal', 'Nobody Said Stop', 'They stopped anyway. You mention it. 140% damage. It is also an order: Strike!, for no Command.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'linebreaker', '{"bid":"strike"}'),
('as_the_map_says', 'marshal', 'As the Map Says', 'The map also says that there is a lake here. 160% arcane damage. It fits any step of a plan.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'tactician', '{"fits":1}'),
('look_over_there', 'marshal', 'Look Over There', 'It works on everybody once. On trolls it works twice. 150% shadow damage. The foe hits 20% softer for 3 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'tactician', '{}'),
('second_opinion', 'marshal', 'Second Opinion', 'It is also yours. You get +12% critical hit chance for 3 turns. +1 Command.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.12, 3, 'tactician', '{"cmd":1}'),
('where_it_will_be', 'marshal', 'Where It Will Be', 'You aim at a place where nobody is standing. Somebody is about to. 170% damage. Ignores resistances.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'tactician', '{"pierce":1}'),
('this_way_everybody', null, 'This Way, Everybody', 'You wave. Both sides look. You and your party hit 18% harder for 3 turns. Your banner counts as 1 turn older. If none stands, you plant one.', 20, 5, 120, 'subclass', 'banneret', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, true, 'atk', 0.18, 3, null, '{"root":1}'),
('pole_first', null, 'Pole First', 'The other end has a flag on it and is not for hitting. You learned that late. 170% damage. The foe misses its next attack.', 26, 6, 126, 'subclass', 'banneret', 'physical', 34, 2755, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('colours_high', null, 'Colours High', 'Higher. Higher. That is a tree. 160% fire damage. +10% for each turn your banner has stood. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'banneret', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"flag":0.1}'),
('they_will_sing_about_the_flag', null, 'They Will Sing About the Flag', 'Not about you. You have asked. 190% fire damage. +24% for each turn your banner has stood.', 40, 9, 140, 'subclass', 'banneret', 'physical', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"flag":0.24}'),
('at_a_gallop', null, 'At a Gallop', 'You make the noise with your mouth. 180% damage.', 20, 5, 120, 'subclass', 'lancer', 'physical', 22, 1810, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('lower_the_point', null, 'Lower the Point', 'Lower. That was a hat. 160% damage. Then 40% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'lancer', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('catch_your_breath', null, 'Catch Your Breath', 'It is still somewhere behind you, with the horse. You heal 12% of max HP. You hit 18% harder for 3 turns. +1 Command.', 33, 7, 133, 'subclass', 'lancer', 'support', 46, 4034, false, 0, 1, false, false, 0.12, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.18, 3, null, '{"cmd":1}'),
('whole_weight', null, 'Whole Weight', 'Yours, the spear''s, and lunch. 200% damage. +16% for each Command you hold. Always a critical hit.', 40, 9, 140, 'subclass', 'lancer', 'physical', 65, 5488, true, 2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"held":0.16}'),
('close_the_gap', null, 'Close the Gap', 'It was a small gap. It had an axe in it. You and your party gain a shield of 18% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.', 20, 5, 120, 'subclass', 'shieldcaptain', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.18, 1, 'physical', null, true, null, 0, 0, null, '{"root":1}'),
('edge_of_the_shield', null, 'Edge of the Shield', 'Somebody lends you theirs. 170% damage. The foe misses its next attack.', 26, 6, 126, 'subclass', 'shieldcaptain', 'physical', 34, 2755, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('shields_up_pots_down', null, 'Shields Up, Pots Down', 'They practise it every morning. There is a lot of porridge. 160% damage. The foe hits 20% softer for 3 turns. It is also an order: Shields up!, for no Command.', 33, 7, 133, 'subclass', 'shieldcaptain', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"bid":"shields"}'),
('wall_with_feet', null, 'Wall with Feet', 'It walks slowly. It does not walk round things. 180% damage. +16% for each turn your banner has stood. You gain a shield of 20% of max HP.', 40, 9, 140, 'subclass', 'shieldcaptain', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'physical', null, false, null, 0, 0, null, '{"flag":0.16}'),
('again', null, 'Again', 'And again, because you smiled. 2 hits of 85%.', 20, 5, 120, 'subclass', 'drillmaster', 'physical', 22, 1810, false, 0.85, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('push_ups', null, 'Push-Ups', 'You do them too. You do them slower, and louder. You hit 20% harder for 3 turns. It is also an order: Strike!, for no Command.', 26, 6, 126, 'subclass', 'drillmaster', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.2, 3, null, '{"bid":"strike"}'),
('on_the_whistle', null, 'On the Whistle', 'Everything on this field that has legs starts running. 150% damage. 2 soldiers come with you and hit for 40% of your attack each. Then 30% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'drillmaster', 'physical', 46, 4034, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"crew":[2,0.4]}'),
('until_it_is_right', null, 'Until It Is Right', 'It was right the third time. You did not say so. 3 hits of 80%. It is also an order: Strike!, for no Command.', 40, 9, 140, 'subclass', 'drillmaster', 'physical', 65, 5488, true, 0.8, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"bid":"strike"}'),
('hot_soup', null, 'Hot Soup', 'It is always the same soup. It is never finished. You and your party heal 16% of max HP. +1 Command.', 20, 5, 120, 'subclass', 'quartermaster', 'support', 22, 1810, false, 0, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, true, null, 0, 0, null, '{"cmd":1}'),
('sign_for_it', null, 'Sign for It', 'In three places. The foe is still looking for the third. 170% damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'quartermaster', 'physical', 34, 2755, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('stock_clearance', null, 'Stock Clearance', 'You throw the pans first. You were keeping the pans. 5 hits of 50%.', 33, 7, 133, 'subclass', 'quartermaster', 'physical', 46, 4034, false, 0.5, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('double_rations', null, 'Double Rations', 'There is a form for it. You have eaten the form. You and your party heal 24% of max HP. You and your party gain a shield of 14% of max HP. +2 Command.', 40, 9, 140, 'subclass', 'quartermaster', 'support', 65, 5488, true, 0, 1, false, false, 0.24, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.14, 2, 'arcane', null, true, null, 0, 0, null, '{"cmd":2}'),
('the_fork_goes_here', null, 'The Fork Goes Here', 'And the pea does not get away. 170% arcane damage. It fits any step of a plan.', 20, 5, 120, 'subclass', 'strategist', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"fits":1}'),
('three_moves_ahead', null, 'Three Moves Ahead', 'You are already bored of what happens next. You recover 14% of mana. Your other skills are ready 1 turn sooner. +1 Command.', 26, 6, 126, 'subclass', 'strategist', 'support', 34, 2755, false, 0, 1, false, false, 0, 0.14, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"wind":1,"cmd":1}'),
('pincers', null, 'Pincers', 'There is one of you. You walk very quickly. 2 hits of 100%. Then 30% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'strategist', 'physical', 46, 4034, false, 1, 2, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('checkmate_probably', null, 'Checkmate, Probably', 'It is still moving. That is what "probably" is for. 220% arcane damage. +20% for each Command you hold. It fits any step of a plan.', 40, 9, 140, 'subclass', 'strategist', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"held":0.2,"fits":1}'),
('not_this_hand', null, 'Not This Hand', 'Not that one either. 180% damage. The foe hits 15% softer for 2 turns.', 20, 5, 120, 'subclass', 'feinter', 'physical', 22, 1810, false, 1.8, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('oh_no_i_tripped', null, 'Oh No, I Tripped', 'You say it very clearly, so that everybody hears. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack. +1 Command.', 26, 6, 126, 'subclass', 'feinter', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.14, 1, 'physical', null, false, null, 0, 0, null, '{"counter":0.7,"cmd":1}'),
('the_letter_was_false', null, 'The Letter Was False', 'You worked on the handwriting for a week. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.', 33, 7, 133, 'subclass', 'feinter', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"void":1}'),
('the_real_one', null, 'The Real One', 'You said which one it would be. Nobody believed you. 220% shadow damage. Always a critical hit. It fits any step of a plan.', 40, 9, 140, 'subclass', 'feinter', 'physical', 65, 5488, true, 2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"fits":1}'),
('in_and_out', null, 'In and Out', 'You leave the door open. You will be back. 2 hits of 90%.', 20, 5, 120, 'subclass', 'skirmisher', 'physical', 22, 1810, false, 0.9, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('behind_the_barrels', null, 'Behind the Barrels', 'There are always barrels. Nobody has ever asked who brings them. You gain a shield of 12% of max HP. You get +12% critical hit chance for 3 turns. It fits any step of a plan.', 26, 6, 126, 'subclass', 'skirmisher', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.12, 1, 'physical', null, false, 'crit', 0.12, 3, null, '{"fits":1}'),
('shins', null, 'Shins', 'It is not in any book. You have looked. 170% damage. Then 40% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'skirmisher', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('everywhere_at_once', null, 'Everywhere at Once', 'It is mostly one place, very quickly. 4 hits of 60%. It is also an order: Strike!, for no Command.', 40, 9, 140, 'subclass', 'skirmisher', 'physical', 65, 5488, true, 0.6, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"bid":"strike"}'),
('we_know_everything', null, 'We Know Everything', 'You do not. But you say it looking at the left pocket. 160% shadow damage. The foe takes 15% more damage for 3 turns.', 20, 5, 120, 'subclass', 'spymaster', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"mark":[0.15,3]}'),
('a_note_under_the_door', null, 'A Note Under the Door', 'It says "now". There is no signature. You hit 18% harder for 3 turns. It is also an order: Focus!, for no Command.', 26, 6, 126, 'subclass', 'spymaster', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'atk', 0.18, 3, null, '{"bid":"focus"}'),
('something_in_the_wine', null, 'Something in the Wine', 'It was an excellent wine. That part hurts you too. 150% poison damage. Then 45% more every turn for 4 turns.', 33, 7, 133, 'subclass', 'spymaster', 'physical', 46, 4034, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 4, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('nobody_was_ever_here', null, 'Nobody Was Ever Here', 'You put the chair back. You always put the chair back. 210% shadow damage. 330% on a foe under 35% HP. Ignores resistances.', 40, 9, 140, 'subclass', 'spymaster', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0, 0, 0.35, 3.3, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"pierce":1}'),
('green_rocket', null, 'Green Rocket', 'Green means go. Red means go faster. 170% fire damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'signaller', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('bugle_before_breakfast', null, 'Bugle Before Breakfast', 'Everybody is awake. Nobody is grateful. You and your party get +12% critical hit chance for 3 turns. It sheds your bleeding, burning and poison. +1 Command.', 26, 6, 126, 'subclass', 'signaller', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, true, 'crit', 0.12, 3, null, '{"cmd":1,"cleanse":1}'),
('mirror_on_the_hill', null, 'Mirror on the Hill', 'Two short, one long. It means "hello". The foe only sees the long one. 180% lightning damage. The foe misses its next attack. It fits any step of a plan.', 33, 7, 133, 'subclass', 'signaller', 'physical', 46, 4034, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{"fits":1}'),
('all_signals_at_once', null, 'All Signals at Once', 'Three armies are on their way. One of them is bringing laundry. 200% fire damage. You and your party heal 14% of max HP. It is also an order: Strike!, for no Command.', 40, 9, 140, 'subclass', 'signaller', 'physical', 65, 5488, true, 2, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, true, null, 0, 0, null, '{"bid":"strike"}'),
('plant_the_banner', 'marshal', 'Plant the Banner', 'Here. No, a little to the left. The banner stands until you take it up. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and your orders reach everybody. It falls if you step back, or if an announced blow hits you while you are not defending. It costs 1 Command and no turn.', 10, 3, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, 'linebreaker', '{"plant":1}'),
('charge_with_it', 'marshal', 'Charge!', 'You are running. You have a very large flag. You feel wonderful. You take the banner up and run with it: 40% of your attack for every turn it has stood. It takes no turn, and a new banner can be planted 3 turns later.', 10, 0, 191, 'kit', null, 'physical', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, 'linebreaker', '{"charge":0.4}'),
('countermand', 'marshal', 'Countermand', 'You say it in its own language, in the voice of its mother. The foe forgets the move it has announced and does not strike this turn. It costs 3 Command and no turn. In the ring your rival hits 40% softer in the next turn.', 10, 5, 192, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'tactician', '{"void":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_a_voice_that_carries', 'marshal', null, 'A Voice That Carries', '{"skill_pct":0.12,"atk_pct":0.08}', 0),
('m_boots_with_a_history', 'marshal', null, 'Boots with a History', '{"hp_pct":0.15,"def_pct":0.05}', 1),
('m_never_asks_twice', 'marshal', null, 'Never Asks Twice', '{"atk_pct":0.15,"crit":0.03,"heal_power":-0.1}', 2),
('m_regimental_funds', 'marshal', null, 'Regimental Funds', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_strong_wrists', 'marshal', 'banneret', 'Strong Wrists', '{"atk_pct":0.12,"hp_pct":0.04}', 4),
('m_seen_from_everywhere', 'marshal', 'banneret', 'Seen from Everywhere', '{"hp_pct":0.12,"res_all":0.04}', 5),
('m_rides_without_a_horse', 'marshal', 'lancer', 'Rides Without a Horse', '{"atk_pct":0.1,"crit":0.03}', 6),
('m_does_not_brake', 'marshal', 'lancer', 'Does Not Brake', '{"crit_dmg":0.25,"pen":0.03}', 7),
('m_sleeps_standing', 'marshal', 'shieldcaptain', 'Sleeps Standing', '{"def_pct":0.12,"hp_pct":0.06}', 8),
('m_dented_on_purpose', 'marshal', 'shieldcaptain', 'Dented on Purpose', '{"hp_pct":0.1,"thorns":0.12}', 9),
('m_up_before_the_cock', 'marshal', 'drillmaster', 'Up Before the Cock', '{"double_strike":0.06,"atk_pct":0.05}', 10),
('m_whistle_on_a_string', 'marshal', 'drillmaster', 'Whistle on a String', '{"double_strike":0.03,"crit":0.04}', 11),
('m_key_to_the_cellar', 'marshal', 'quartermaster', 'Key to the Cellar', '{"heal_power":0.2,"hp_pct":0.06}', 12),
('m_nothing_is_wasted', 'marshal', 'quartermaster', 'Nothing Is Wasted', '{"hp_pct":0.1,"mana_pct":0.12}', 13),
('m_ink_on_the_sleeve', 'marshal', 'strategist', 'Ink on the Sleeve', '{"skill_pct":0.12,"dmg_arcane":0.1}', 14),
('m_reads_maps_at_dinner', 'marshal', 'strategist', 'Reads Maps at Dinner', '{"mana_pct":0.2,"skill_pct":0.06}', 15),
('m_honest_face', 'marshal', 'feinter', 'Honest Face', '{"crit":0.05,"dodge":0.02}', 16),
('m_three_hats', 'marshal', 'feinter', 'Three Hats', '{"dodge":0.04,"atk_pct":0.05}', 17),
('m_light_pack', 'marshal', 'skirmisher', 'Light Pack', '{"dodge":0.03,"atk_pct":0.06}', 18),
('m_knows_the_back_way', 'marshal', 'skirmisher', 'Knows the Back Way', '{"double_strike":0.06,"dodge":0.02}', 19),
('m_forty_ears', 'marshal', 'spymaster', 'Forty Ears', '{"pen":0.05,"crit":0.02}', 20),
('m_burns_the_letters', 'marshal', 'spymaster', 'Burns the Letters', '{"crit_dmg":0.25,"dmg_shadow":0.08}', 21),
('m_eyes_on_the_horizon', 'marshal', 'signaller', 'Eyes on the Horizon', '{"skill_pct":0.1,"dmg_fire":0.1}', 22),
('m_lungs_of_brass', 'marshal', 'signaller', 'Lungs of Brass', '{"heal_power":0.2,"mana_pct":0.08}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_linebreaker_root', null, 1, 0, 'Linebreaker', 'Wherever you put the banner is the front. People come and stand by it, and then it moves forward.', 'multi', 0, 1, 'branch', 'Linebreaker', 'start', 0, 905, '{}', null, 10, null, 'linebreaker', '{}', null, null, null, null, null, null),
('b_linebreaker_t1', null, 1, 1, 'Linebreaker', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'minor', 0, 745, '{b_linebreaker_root}', null, 10, null, 'linebreaker', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_linebreaker_t2', null, 1, 2, 'A Voice That Carries', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'notable', 0, 625, '{b_linebreaker_t1}', null, 10, null, 'linebreaker', '{"skill_pct":0.06,"atk_pct":0.04}', 'm_a_voice_that_carries', null, null, null, null, null),
('b_linebreaker_fork_a', null, 1, 3, 'Long Pole', 'They can see it from the river.', 'multi', 0, 1, 'branch', 'Linebreaker', 'fork', -33, 475, '{b_linebreaker_t2}', null, 12, null, 'linebreaker', '{"banner:dmg":0.01}', null, null, null, null, 'b_linebreaker_fork', null),
('b_linebreaker_fork_b', null, 1, 4, 'Heavy Foot', 'It took four people to pull it out. They did not manage.', 'multi', 0, 1, 'branch', 'Linebreaker', 'fork', 33, 475, '{b_linebreaker_t2}', null, 12, null, 'linebreaker', '{"banner:guard":0.01}', null, null, null, null, 'b_linebreaker_fork', null),
('b_linebreaker_fork', null, 1, 5, 'Linebreaker', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'minor', 0, 335, '{b_linebreaker_t2,b_linebreaker_fork_a,b_linebreaker_fork_b}', null, 10, null, 'linebreaker', '{"res_all":0.02,"def_pct":0.04}', null, null, null, null, null, null),
('b_linebreaker_m_boots_with_a_history', null, 1, 6, 'Boots with a History', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'notable', -350, 635, '{b_linebreaker_t1}', null, 10, null, 'linebreaker', '{"hp_pct":0.075,"def_pct":0.025}', 'm_boots_with_a_history', null, null, null, null, null),
('b_linebreaker_m_never_asks_twice', null, 1, 7, 'Never Asks Twice', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'curse', 355, 530, '{b_linebreaker_t2}', null, 15, null, 'linebreaker', '{"atk_pct":0.075,"crit":0.015,"heal_power":-0.05}', 'm_never_asks_twice', null, null, null, null, null),
('b_linebreaker_m_regimental_funds', null, 1, 8, 'Regimental Funds', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'notable', -355, 390, '{b_linebreaker_t2}', null, 25, null, 'linebreaker', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_regimental_funds', null, null, null, null, null),
('b_linebreaker_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Linebreaker', 'graft', 350, 370, '{b_linebreaker_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'linebreaker', '{}', null, null, null, null, null, null),
('b_linebreaker_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'minor', 0, 1090, '{b_linebreaker_root}', null, 40, null, 'linebreaker', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_linebreaker_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Linebreaker', 'notable', -270, 1190, '{b_linebreaker_d1}', null, 44, null, 'linebreaker', '{"skill_pct":0.048,"atk_pct":0.032}', null, null, null, null, null, null),
('b_linebreaker_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Linebreaker', 'minor', -450, 1262, '{b_linebreaker_d2}', null, 48, null, 'linebreaker', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_linebreaker_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Linebreaker', 'notable', -640, 1300, '{b_linebreaker_d3}', null, 55, null, 'linebreaker', '{"skill_pct":0.06,"atk_pct":0.04}', null, null, null, null, null, null),
('b_linebreaker_combo', null, 1, 14, 'Forward, All of You', 'You turn round. They are all looking at you.', 'multi', 0, 1, 'branch', 'Linebreaker', 'combo', 270, 1190, '{b_linebreaker_d1}', null, 40, null, 'linebreaker', '{"combo:dmg":0.05,"banner:charge":0.15}', null, null, null, null, null, null),
('b_linebreaker_curse', null, 1, 15, 'First Through the Door', 'It is an honour. They all say so, from behind you.', 'multi', 0, 1, 'branch', 'Linebreaker', 'curse', 620, 1290, '{b_linebreaker_combo}', null, 50, null, 'linebreaker', '{"atk_pct":0.16,"first:taken":-0.2,"def_pct":-0.1}', null, null, null, null, null, null),
('banneret_fork_a', 'banneret', 1, 16, 'Silk', null, 'multi', 0, 1, 'branch', 'Banneret', 'fork', -511, 320, '{b_linebreaker_fork}', 'banneret', 20, null, 'linebreaker', '{"banner:dmg":0.01}', null, null, null, null, 'banneret_fork', null),
('banneret_fork_b', 'banneret', 1, 17, 'Canvas', null, 'multi', 0, 1, 'branch', 'Banneret', 'fork', -445, 320, '{b_linebreaker_fork}', 'banneret', 20, null, 'linebreaker', '{"banner:guard":0.01}', null, null, null, null, 'banneret_fork', null),
('banneret_n0', 'banneret', 1, 18, 'Banneret', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -814, 247, '{b_linebreaker_fork,banneret_fork_a,banneret_fork_b}', 'banneret', 20, null, 'linebreaker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('banneret_k0', 'banneret', 1, 19, 'Banneret', null, 'multi', 0, 1, 'branch', 'Banneret', 'notable', -1010, 110, '{banneret_n0}', 'banneret', 20, null, 'linebreaker', '{"atk_pct":0.1}', null, 'banneret_cap', null, null, null, null),
('banneret_n1', 'banneret', 1, 20, 'Banneret', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -1116, 66, '{banneret_k0}', 'banneret', 22, null, 'linebreaker', '{"atk_pct":0.025}', null, 'banneret_cap', null, null, null, null),
('banneret_m1', 'banneret', 1, 21, 'Strong Wrists', null, 'multi', 0, 1, 'branch', 'Banneret', 'notable', -1160, -40, '{banneret_n1}', 'banneret', 20, null, 'linebreaker', '{"atk_pct":0.06,"hp_pct":0.02}', 'm_strong_wrists', 'banneret_cap', null, null, null, null),
('banneret_x1', 'banneret', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -1116, -146, '{banneret_m1}', 'banneret', 28, null, 'linebreaker', '{"atk_pct":0.04}', null, 'banneret_cap', null, null, null, null),
('banneret_grow', 'banneret', 1, 23, 'Holes in the Flag', 'You will not let anybody mend them.', 'multi', 0, 1, 'branch', 'Banneret', 'grow', -1010, -190, '{banneret_x1}', 'banneret', 30, null, 'linebreaker', '{"atk_pct":0.09}', null, 'banneret_cap', null, null, null, '{"deed":"party","goal":60,"steps":6}'),
('banneret_x2', 'banneret', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -904, -146, '{banneret_grow}', 'banneret', 32, null, 'linebreaker', '{"hp_pct":0.06}', null, 'banneret_cap', null, null, null, null),
('banneret_m2', 'banneret', 1, 25, 'Seen from Everywhere', null, 'multi', 0, 1, 'branch', 'Banneret', 'notable', -860, -40, '{banneret_x2}', 'banneret', 25, null, 'linebreaker', '{"hp_pct":0.06,"res_all":0.02}', 'm_seen_from_everywhere', 'banneret_cap', null, null, null, null),
('banneret_n2', 'banneret', 1, 26, 'Banneret', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -904, 66, '{banneret_m2,banneret_k0}', 'banneret', 25, null, 'linebreaker', '{"hp_pct":0.05}', null, 'banneret_cap', null, null, null, null),
('banneret_cap', 'banneret', 1, 27, 'Follow That', null, 'multi', 0, 1, 'branch', 'Banneret', 'keystone', -1010, -40, '{banneret_k0,banneret_grow}', 'banneret', 35, null, 'linebreaker', '{"hp_pct":0.2}', null, null, '{"banner:dmg":0.01}', 8, null, null),
('banneret_x3', 'banneret', 1, 28, 'It Fits in a Pocket Now', 'What is left of it. You still carry the pole.', 'multi', 0, 1, 'branch', 'Banneret', 'notable', -1010, -308, '{banneret_grow}', 'banneret', 50, null, 'linebreaker', '{"atk_pct":0.06,"hp_pct":0.08}', null, null, null, null, null, null),
('banneret_x4', 'banneret', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -1076, -392, '{banneret_x3}', 'banneret', 55, null, 'linebreaker', '{"atk_pct":0.04}', null, null, null, null, null, null),
('banneret_x5', 'banneret', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Banneret', 'minor', -944, -392, '{banneret_x3}', 'banneret', 60, null, 'linebreaker', '{"hp_pct":0.06}', null, null, null, null, null, null),
('banneret_x6', 'banneret', 1, 31, 'Where It Stands, We Stand', 'Somebody asked "why?" once. You put them next to it.', 'multi', 0, 1, 'branch', 'Banneret', 'keystone', -1010, -482, '{banneret_x4,banneret_x5}', 'banneret', 65, null, 'linebreaker', '{"hp_pct":0.15,"banner:guard":0.01,"ally:dmg":0.08}', null, null, null, null, null, null),
('lancer_fork_a', 'lancer', 1, 32, 'Run-Up', null, 'multi', 0, 1, 'branch', 'Lancer', 'fork', -314, 58, '{b_linebreaker_fork}', 'lancer', 20, null, 'linebreaker', '{"banner:charge":0.35}', null, null, null, null, 'lancer_fork', null),
('lancer_fork_b', 'lancer', 1, 33, 'Sudden', null, 'multi', 0, 1, 'branch', 'Lancer', 'fork', -248, 58, '{b_linebreaker_fork}', 'lancer', 20, null, 'linebreaker', '{"early:dmg":0.14}', null, null, null, null, 'lancer_fork', null),
('lancer_n0', 'lancer', 1, 34, 'Lancer', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -476, -231, '{b_linebreaker_fork,lancer_fork_a,lancer_fork_b}', 'lancer', 20, null, 'linebreaker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lancer_k0', 'lancer', 1, 35, 'Lancer', null, 'multi', 0, 1, 'branch', 'Lancer', 'notable', -590, -490, '{lancer_n0}', 'lancer', 20, null, 'linebreaker', '{"atk_pct":0.1}', null, 'lancer_cap', null, null, null, null),
('lancer_n1', 'lancer', 1, 36, 'Lancer', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -696, -534, '{lancer_k0}', 'lancer', 22, null, 'linebreaker', '{"atk_pct":0.025}', null, 'lancer_cap', null, null, null, null),
('lancer_m1', 'lancer', 1, 37, 'Rides Without a Horse', null, 'multi', 0, 1, 'branch', 'Lancer', 'notable', -740, -640, '{lancer_n1}', 'lancer', 20, null, 'linebreaker', '{"atk_pct":0.05,"crit":0.015}', 'm_rides_without_a_horse', 'lancer_cap', null, null, null, null),
('lancer_x1', 'lancer', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -696, -746, '{lancer_m1}', 'lancer', 28, null, 'linebreaker', '{"atk_pct":0.04}', null, 'lancer_cap', null, null, null, null),
('lancer_grow', 'lancer', 1, 39, 'Lances Broken', 'You keep the ends. There is a shed.', 'multi', 0, 1, 'branch', 'Lancer', 'grow', -590, -790, '{lancer_x1}', 'lancer', 30, null, 'linebreaker', '{"crit_dmg":0.3}', null, 'lancer_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('lancer_x2', 'lancer', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -484, -746, '{lancer_grow}', 'lancer', 32, null, 'linebreaker', '{"crit_dmg":0.12}', null, 'lancer_cap', null, null, null, null),
('lancer_m2', 'lancer', 1, 41, 'Does Not Brake', null, 'multi', 0, 1, 'branch', 'Lancer', 'notable', -440, -640, '{lancer_x2}', 'lancer', 25, null, 'linebreaker', '{"crit_dmg":0.125,"pen":0.015}', 'm_does_not_brake', 'lancer_cap', null, null, null, null),
('lancer_n2', 'lancer', 1, 42, 'Lancer', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -484, -534, '{lancer_m2,lancer_k0}', 'lancer', 25, null, 'linebreaker', '{"crit_dmg":0.088}', null, 'lancer_cap', null, null, null, null),
('lancer_cap', 'lancer', 1, 43, 'Through and Out the Other Side', null, 'multi', 0, 1, 'branch', 'Lancer', 'keystone', -590, -640, '{lancer_k0,lancer_grow}', 'lancer', 35, null, 'linebreaker', '{"crit_dmg":0.35}', null, null, '{"banner:charge":0.2}', 8, null, null),
('lancer_x3', 'lancer', 1, 44, 'He Eats Apples Now', 'The horse. You visit on Sundays.', 'multi', 0, 1, 'branch', 'Lancer', 'notable', -590, -908, '{lancer_grow}', 'lancer', 50, null, 'linebreaker', '{"atk_pct":0.06,"crit_dmg":0.14}', null, null, null, null, null, null),
('lancer_x4', 'lancer', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -656, -992, '{lancer_x3}', 'lancer', 55, null, 'linebreaker', '{"atk_pct":0.04}', null, null, null, null, null, null),
('lancer_x5', 'lancer', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lancer', 'minor', -524, -992, '{lancer_x3}', 'lancer', 60, null, 'linebreaker', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('lancer_x6', 'lancer', 1, 47, 'Too Late to Move', 'You saw it think about it.', 'multi', 0, 1, 'branch', 'Lancer', 'keystone', -590, -1082, '{lancer_x4,lancer_x5}', 'lancer', 65, null, 'linebreaker', '{"crit_dmg":0.262,"banner:charge":0.35,"hi:dmg":0.08}', null, null, null, null, null, null),
('shieldcaptain_fork_a', 'shieldcaptain', 1, 48, 'Overlap', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'fork', -33, -64, '{b_linebreaker_fork}', 'shieldcaptain', 20, null, 'linebreaker', '{"order:shield":0.05}', null, null, null, null, 'shieldcaptain_fork', null),
('shieldcaptain_fork_b', 'shieldcaptain', 1, 49, 'Spikes on It', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'fork', 33, -64, '{b_linebreaker_fork}', 'shieldcaptain', 20, null, 'linebreaker', '{"thorns":0.35}', null, null, null, null, 'shieldcaptain_fork', null),
('shieldcaptain_n0', 'shieldcaptain', 1, 50, 'Shieldcaptain', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', 0, -420, '{b_linebreaker_fork,shieldcaptain_fork_a,shieldcaptain_fork_b}', 'shieldcaptain', 20, null, 'linebreaker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('shieldcaptain_k0', 'shieldcaptain', 1, 51, 'Shieldcaptain', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'notable', 0, -700, '{shieldcaptain_n0}', 'shieldcaptain', 20, null, 'linebreaker', '{"def_pct":0.14}', null, 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_n1', 'shieldcaptain', 1, 52, 'Shieldcaptain', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', -106, -744, '{shieldcaptain_k0}', 'shieldcaptain', 22, null, 'linebreaker', '{"def_pct":0.035}', null, 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_m1', 'shieldcaptain', 1, 53, 'Sleeps Standing', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'notable', -150, -850, '{shieldcaptain_n1}', 'shieldcaptain', 20, null, 'linebreaker', '{"def_pct":0.06,"hp_pct":0.03}', 'm_sleeps_standing', 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_x1', 'shieldcaptain', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', -106, -956, '{shieldcaptain_m1}', 'shieldcaptain', 28, null, 'linebreaker', '{"def_pct":0.05}', null, 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_grow', 'shieldcaptain', 1, 55, 'Arrows Stuck in It', 'You hang your washing on them.', 'multi', 0, 1, 'branch', 'Shieldcaptain', 'grow', 0, -1000, '{shieldcaptain_x1}', 'shieldcaptain', 30, null, 'linebreaker', '{"def_pct":0.14}', null, 'shieldcaptain_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('shieldcaptain_x2', 'shieldcaptain', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', 106, -956, '{shieldcaptain_grow}', 'shieldcaptain', 32, null, 'linebreaker', '{"hp_pct":0.06}', null, 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_m2', 'shieldcaptain', 1, 57, 'Dented on Purpose', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'notable', 150, -850, '{shieldcaptain_x2}', 'shieldcaptain', 25, null, 'linebreaker', '{"hp_pct":0.05,"thorns":0.06}', 'm_dented_on_purpose', 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_n2', 'shieldcaptain', 1, 58, 'Shieldcaptain', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', 106, -744, '{shieldcaptain_m2,shieldcaptain_k0}', 'shieldcaptain', 25, null, 'linebreaker', '{"hp_pct":0.05}', null, 'shieldcaptain_cap', null, null, null, null),
('shieldcaptain_cap', 'shieldcaptain', 1, 59, 'Nobody Gets Past', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'keystone', 0, -850, '{shieldcaptain_k0,shieldcaptain_grow}', 'shieldcaptain', 35, null, 'linebreaker', '{"hp_pct":0.2}', null, null, '{"order:shield":0.03}', 8, null, null),
('shieldcaptain_x3', 'shieldcaptain', 1, 60, 'The Gap Is You', 'Somebody has to be the door.', 'multi', 0, 1, 'branch', 'Shieldcaptain', 'notable', 0, -1118, '{shieldcaptain_grow}', 'shieldcaptain', 50, null, 'linebreaker', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('shieldcaptain_x4', 'shieldcaptain', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', -66, -1202, '{shieldcaptain_x3}', 'shieldcaptain', 55, null, 'linebreaker', '{"def_pct":0.05}', null, null, null, null, null, null),
('shieldcaptain_x5', 'shieldcaptain', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Shieldcaptain', 'minor', 66, -1202, '{shieldcaptain_x3}', 'shieldcaptain', 60, null, 'linebreaker', '{"hp_pct":0.06}', null, null, null, null, null, null),
('shieldcaptain_x6', 'shieldcaptain', 1, 63, 'Eleven Shields and One Umbrella', 'It has saved more lives than the shields. It rains a lot.', 'multi', 0, 1, 'branch', 'Shieldcaptain', 'keystone', 0, -1292, '{shieldcaptain_x4,shieldcaptain_x5}', 'shieldcaptain', 65, null, 'linebreaker', '{"hp_pct":0.15,"order:shield":0.04,"shield:taken":-0.08}', null, null, null, null, null, null),
('drillmaster_fork_a', 'drillmaster', 1, 64, 'By Numbers', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'fork', 248, 58, '{b_linebreaker_fork}', 'drillmaster', 20, null, 'linebreaker', '{"order:strike":0.3}', null, null, null, null, 'drillmaster_fork', null),
('drillmaster_fork_b', 'drillmaster', 1, 65, 'By Heart', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'fork', 314, 58, '{b_linebreaker_fork}', 'drillmaster', 20, null, 'linebreaker', '{"skill:again":0.06}', null, null, null, null, 'drillmaster_fork', null),
('drillmaster_n0', 'drillmaster', 1, 66, 'Drillmaster', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 476, -231, '{b_linebreaker_fork,drillmaster_fork_a,drillmaster_fork_b}', 'drillmaster', 20, null, 'linebreaker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('drillmaster_k0', 'drillmaster', 1, 67, 'Drillmaster', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'notable', 590, -490, '{drillmaster_n0}', 'drillmaster', 20, null, 'linebreaker', '{"double_strike":0.12}', null, 'drillmaster_cap', null, null, null, null),
('drillmaster_n1', 'drillmaster', 1, 68, 'Drillmaster', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 484, -534, '{drillmaster_k0}', 'drillmaster', 22, null, 'linebreaker', '{"double_strike":0.03}', null, 'drillmaster_cap', null, null, null, null),
('drillmaster_m1', 'drillmaster', 1, 69, 'Up Before the Cock', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'notable', 440, -640, '{drillmaster_n1}', 'drillmaster', 20, null, 'linebreaker', '{"double_strike":0.03,"atk_pct":0.025}', 'm_up_before_the_cock', 'drillmaster_cap', null, null, null, null),
('drillmaster_x1', 'drillmaster', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 484, -746, '{drillmaster_m1}', 'drillmaster', 28, null, 'linebreaker', '{"double_strike":0.045}', null, 'drillmaster_cap', null, null, null, null),
('drillmaster_grow', 'drillmaster', 1, 71, 'Recruits Who Cried', 'They write to you. They have recruits of their own now.', 'multi', 0, 1, 'branch', 'Drillmaster', 'grow', 590, -790, '{drillmaster_x1}', 'drillmaster', 30, null, 'linebreaker', '{"atk_pct":0.09}', null, 'drillmaster_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('drillmaster_x2', 'drillmaster', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 696, -746, '{drillmaster_grow}', 'drillmaster', 32, null, 'linebreaker', '{"atk_pct":0.04}', null, 'drillmaster_cap', null, null, null, null),
('drillmaster_m2', 'drillmaster', 1, 73, 'Whistle on a String', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'notable', 740, -640, '{drillmaster_x2}', 'drillmaster', 25, null, 'linebreaker', '{"double_strike":0.015,"crit":0.02}', 'm_whistle_on_a_string', 'drillmaster_cap', null, null, null, null),
('drillmaster_n2', 'drillmaster', 1, 74, 'Drillmaster', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 696, -534, '{drillmaster_m2,drillmaster_k0}', 'drillmaster', 25, null, 'linebreaker', '{"atk_pct":0.038}', null, 'drillmaster_cap', null, null, null, null),
('drillmaster_cap', 'drillmaster', 1, 75, 'One More Time', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'keystone', 590, -640, '{drillmaster_k0,drillmaster_grow}', 'drillmaster', 35, null, 'linebreaker', '{"atk_pct":0.15}', null, null, '{"crew:dmg":0.3}', 8, null, null),
('drillmaster_x3', 'drillmaster', 1, 76, 'The Whistle Is Broken', 'Nobody has noticed. They run anyway.', 'multi', 0, 1, 'branch', 'Drillmaster', 'notable', 590, -908, '{drillmaster_grow}', 'drillmaster', 50, null, 'linebreaker', '{"double_strike":0.08,"atk_pct":0.06}', null, null, null, null, null, null),
('drillmaster_x4', 'drillmaster', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 524, -992, '{drillmaster_x3}', 'drillmaster', 55, null, 'linebreaker', '{"double_strike":0.045}', null, null, null, null, null, null),
('drillmaster_x5', 'drillmaster', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Drillmaster', 'minor', 656, -992, '{drillmaster_x3}', 'drillmaster', 60, null, 'linebreaker', '{"atk_pct":0.04}', null, null, null, null, null, null),
('drillmaster_x6', 'drillmaster', 1, 79, 'Good. Again', 'You said "good". They will tell their children.', 'multi', 0, 1, 'branch', 'Drillmaster', 'keystone', 590, -1082, '{drillmaster_x4,drillmaster_x5}', 'drillmaster', 65, null, 'linebreaker', '{"atk_pct":0.112,"order:strike":0.25,"order:start":1}', null, null, null, null, null, null),
('quartermaster_fork_a', 'quartermaster', 1, 80, 'Bread', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'fork', 445, 320, '{b_linebreaker_fork}', 'quartermaster', 20, null, 'linebreaker', '{"heal:shield":0.3}', null, null, null, null, 'quartermaster_fork', null),
('quartermaster_fork_b', 'quartermaster', 1, 81, 'Butter', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'fork', 511, 320, '{b_linebreaker_fork}', 'quartermaster', 20, null, 'linebreaker', '{"order:free":0.12}', null, null, null, null, 'quartermaster_fork', null),
('quartermaster_n0', 'quartermaster', 1, 82, 'Quartermaster', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 814, 247, '{b_linebreaker_fork,quartermaster_fork_a,quartermaster_fork_b}', 'quartermaster', 20, null, 'linebreaker', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('quartermaster_k0', 'quartermaster', 1, 83, 'Quartermaster', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'notable', 1010, 110, '{quartermaster_n0}', 'quartermaster', 20, null, 'linebreaker', '{"heal_power":0.2}', null, 'quartermaster_cap', null, null, null, null),
('quartermaster_n1', 'quartermaster', 1, 84, 'Quartermaster', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 904, 66, '{quartermaster_k0}', 'quartermaster', 22, null, 'linebreaker', '{"heal_power":0.05}', null, 'quartermaster_cap', null, null, null, null),
('quartermaster_m1', 'quartermaster', 1, 85, 'Key to the Cellar', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'notable', 860, -40, '{quartermaster_n1}', 'quartermaster', 20, null, 'linebreaker', '{"heal_power":0.1,"hp_pct":0.03}', 'm_key_to_the_cellar', 'quartermaster_cap', null, null, null, null),
('quartermaster_x1', 'quartermaster', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 904, -146, '{quartermaster_m1}', 'quartermaster', 28, null, 'linebreaker', '{"heal_power":0.08}', null, 'quartermaster_cap', null, null, null, null),
('quartermaster_grow', 'quartermaster', 1, 87, 'Pots Scrubbed', 'Nobody else does the bottoms.', 'multi', 0, 1, 'branch', 'Quartermaster', 'grow', 1010, -190, '{quartermaster_x1}', 'quartermaster', 30, null, 'linebreaker', '{"hp_pct":0.1}', null, 'quartermaster_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('quartermaster_x2', 'quartermaster', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 1116, -146, '{quartermaster_grow}', 'quartermaster', 32, null, 'linebreaker', '{"hp_pct":0.06}', null, 'quartermaster_cap', null, null, null, null),
('quartermaster_m2', 'quartermaster', 1, 89, 'Nothing Is Wasted', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'notable', 1160, -40, '{quartermaster_x2}', 'quartermaster', 25, null, 'linebreaker', '{"hp_pct":0.05,"mana_pct":0.06}', 'm_nothing_is_wasted', 'quartermaster_cap', null, null, null, null),
('quartermaster_n2', 'quartermaster', 1, 90, 'Quartermaster', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 1116, 66, '{quartermaster_m2,quartermaster_k0}', 'quartermaster', 25, null, 'linebreaker', '{"hp_pct":0.05}', null, 'quartermaster_cap', null, null, null, null),
('quartermaster_cap', 'quartermaster', 1, 91, 'There Is Enough', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'keystone', 1010, -40, '{quartermaster_k0,quartermaster_grow}', 'quartermaster', 35, null, 'linebreaker', '{"hp_pct":0.2}', null, null, '{"order:free":0.06}', 8, null, null),
('quartermaster_x3', 'quartermaster', 1, 92, 'One Barrel You Do Not Open', 'It says "for later" in your handwriting. You do not remember writing it.', 'multi', 0, 1, 'branch', 'Quartermaster', 'notable', 1010, -308, '{quartermaster_grow}', 'quartermaster', 50, null, 'linebreaker', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('quartermaster_x4', 'quartermaster', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 944, -392, '{quartermaster_x3}', 'quartermaster', 55, null, 'linebreaker', '{"heal_power":0.08}', null, null, null, null, null, null),
('quartermaster_x5', 'quartermaster', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Quartermaster', 'minor', 1076, -392, '{quartermaster_x3}', 'quartermaster', 60, null, 'linebreaker', '{"hp_pct":0.06}', null, null, null, null, null, null),
('quartermaster_x6', 'quartermaster', 1, 95, 'The Last to Eat', 'You say that you were not hungry. The pot knows.', 'multi', 0, 1, 'branch', 'Quartermaster', 'keystone', 1010, -482, '{quartermaster_x4,quartermaster_x5}', 'quartermaster', 65, null, 'linebreaker', '{"hp_pct":0.15,"order:free":0.12,"kill:heal":0.05}', null, null, null, null, null, null),
('b_tactician_root', null, 1, 0, 'Tactician', 'You have a map, a pencil and an opinion about what happens next. It is annoying how often you are right.', 'multi', 0, 1, 'branch', 'Tactician', 'start', 0, 905, '{}', null, 10, null, 'tactician', '{}', null, null, null, null, null, null),
('b_tactician_t1', null, 1, 1, 'Tactician', null, 'multi', 0, 1, 'branch', 'Tactician', 'minor', 0, 745, '{b_tactician_root}', null, 10, null, 'tactician', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_tactician_t2', null, 1, 2, 'A Voice That Carries', null, 'multi', 0, 1, 'branch', 'Tactician', 'notable', 0, 625, '{b_tactician_t1}', null, 10, null, 'tactician', '{"skill_pct":0.06,"atk_pct":0.04}', 'm_a_voice_that_carries', null, null, null, null, null),
('b_tactician_fork_a', null, 1, 3, 'Plan A', 'It is the only one with drawings.', 'multi', 0, 1, 'branch', 'Tactician', 'fork', -33, 475, '{b_tactician_t2}', null, 12, null, 'tactician', '{"plan:step":0.08}', null, null, null, null, 'b_tactician_fork', null),
('b_tactician_fork_b', null, 1, 4, 'Plan B', 'It is Plan A, but louder.', 'multi', 0, 1, 'branch', 'Tactician', 'fork', 33, 475, '{b_tactician_t2}', null, 12, null, 'tactician', '{"order:start":2}', null, null, null, null, 'b_tactician_fork', null),
('b_tactician_fork', null, 1, 5, 'Tactician', null, 'multi', 0, 1, 'branch', 'Tactician', 'minor', 0, 335, '{b_tactician_t2,b_tactician_fork_a,b_tactician_fork_b}', null, 10, null, 'tactician', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_tactician_m_boots_with_a_history', null, 1, 6, 'Boots with a History', null, 'multi', 0, 1, 'branch', 'Tactician', 'notable', -350, 635, '{b_tactician_t1}', null, 10, null, 'tactician', '{"hp_pct":0.075,"def_pct":0.025}', 'm_boots_with_a_history', null, null, null, null, null),
('b_tactician_m_never_asks_twice', null, 1, 7, 'Never Asks Twice', null, 'multi', 0, 1, 'branch', 'Tactician', 'curse', 355, 530, '{b_tactician_t2}', null, 15, null, 'tactician', '{"atk_pct":0.075,"crit":0.015,"heal_power":-0.05}', 'm_never_asks_twice', null, null, null, null, null),
('b_tactician_m_regimental_funds', null, 1, 8, 'Regimental Funds', null, 'multi', 0, 1, 'branch', 'Tactician', 'notable', -355, 390, '{b_tactician_t2}', null, 25, null, 'tactician', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_regimental_funds', null, null, null, null, null),
('b_tactician_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Tactician', 'graft', 350, 370, '{b_tactician_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'tactician', '{}', null, null, null, null, null, null),
('b_tactician_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Tactician', 'minor', 0, 1090, '{b_tactician_root}', null, 40, null, 'tactician', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_tactician_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Tactician', 'notable', -270, 1190, '{b_tactician_d1}', null, 44, null, 'tactician', '{"skill_pct":0.048,"atk_pct":0.032}', null, null, null, null, null, null),
('b_tactician_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Tactician', 'minor', -450, 1262, '{b_tactician_d2}', null, 48, null, 'tactician', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_tactician_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Tactician', 'notable', -640, 1300, '{b_tactician_d3}', null, 55, null, 'tactician', '{"skill_pct":0.06,"atk_pct":0.04}', null, null, null, null, null, null),
('b_tactician_combo', null, 1, 14, 'Everything Is Connected', 'With string. Red string.', 'multi', 0, 1, 'branch', 'Tactician', 'combo', 270, 1190, '{b_tactician_d1}', null, 40, null, 'tactician', '{"combo:mana":0.03,"plan:end":0.15}', null, null, null, null, null, null),
('b_tactician_curse', null, 1, 15, 'No Plan Survives', 'The first contact is always the hardest.', 'multi', 0, 1, 'branch', 'Tactician', 'curse', 620, 1290, '{b_tactician_combo}', null, 50, null, 'tactician', '{"plan:end":0.6,"early:taken":0.2}', null, null, null, null, null, null),
('strategist_fork_a', 'strategist', 1, 16, 'Long Game', null, 'multi', 0, 1, 'branch', 'Strategist', 'fork', -511, 320, '{b_tactician_fork}', 'strategist', 20, null, 'tactician', '{"plan:end":0.3}', null, null, null, null, 'strategist_fork', null),
('strategist_fork_b', 'strategist', 1, 17, 'Short Game', null, 'multi', 0, 1, 'branch', 'Strategist', 'fork', -445, 320, '{b_tactician_fork}', 'strategist', 20, null, 'tactician', '{"plan:step":0.08}', null, null, null, null, 'strategist_fork', null),
('strategist_n0', 'strategist', 1, 18, 'Strategist', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -814, 247, '{b_tactician_fork,strategist_fork_a,strategist_fork_b}', 'strategist', 20, null, 'tactician', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('strategist_k0', 'strategist', 1, 19, 'Strategist', null, 'multi', 0, 1, 'branch', 'Strategist', 'notable', -1010, 110, '{strategist_n0}', 'strategist', 20, null, 'tactician', '{"skill_pct":0.15}', null, 'strategist_cap', null, null, null, null),
('strategist_n1', 'strategist', 1, 20, 'Strategist', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -1116, 66, '{strategist_k0}', 'strategist', 22, null, 'tactician', '{"skill_pct":0.038}', null, 'strategist_cap', null, null, null, null),
('strategist_m1', 'strategist', 1, 21, 'Ink on the Sleeve', null, 'multi', 0, 1, 'branch', 'Strategist', 'notable', -1160, -40, '{strategist_n1}', 'strategist', 20, null, 'tactician', '{"skill_pct":0.06,"dmg_arcane":0.05}', 'm_ink_on_the_sleeve', 'strategist_cap', null, null, null, null),
('strategist_x1', 'strategist', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -1116, -146, '{strategist_m1}', 'strategist', 28, null, 'tactician', '{"skill_pct":0.06}', null, 'strategist_cap', null, null, null, null),
('strategist_grow', 'strategist', 1, 23, 'Tablecloths Ruined', 'The inn keeps them. They have started to frame them.', 'multi', 0, 1, 'branch', 'Strategist', 'grow', -1010, -190, '{strategist_x1}', 'strategist', 30, null, 'tactician', '{"skill_pct":0.09}', null, 'strategist_cap', null, null, null, '{"deed":"combos","goal":120,"steps":8}'),
('strategist_x2', 'strategist', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -904, -146, '{strategist_grow}', 'strategist', 32, null, 'tactician', '{"res_all":0.048}', null, 'strategist_cap', null, null, null, null),
('strategist_m2', 'strategist', 1, 25, 'Reads Maps at Dinner', null, 'multi', 0, 1, 'branch', 'Strategist', 'notable', -860, -40, '{strategist_x2}', 'strategist', 25, null, 'tactician', '{"mana_pct":0.1,"skill_pct":0.03}', 'm_reads_maps_at_dinner', 'strategist_cap', null, null, null, null),
('strategist_n2', 'strategist', 1, 26, 'Strategist', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -904, 66, '{strategist_m2,strategist_k0}', 'strategist', 25, null, 'tactician', '{"res_all":0.03}', null, 'strategist_cap', null, null, null, null),
('strategist_cap', 'strategist', 1, 27, 'All According to Plan', null, 'multi', 0, 1, 'branch', 'Strategist', 'keystone', -1010, -40, '{strategist_k0,strategist_grow}', 'strategist', 35, null, 'tactician', '{"res_all":0.12}', null, null, '{"plan:step":0.05}', 8, null, null),
('strategist_x3', 'strategist', 1, 28, 'A Drawer Full of Plans', 'One of them is for this drawer.', 'multi', 0, 1, 'branch', 'Strategist', 'notable', -1010, -308, '{strategist_grow}', 'strategist', 50, null, 'tactician', '{"skill_pct":0.08,"res_all":0.08}', null, null, null, null, null, null),
('strategist_x4', 'strategist', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -1076, -392, '{strategist_x3}', 'strategist', 55, null, 'tactician', '{"skill_pct":0.06}', null, null, null, null, null, null),
('strategist_x5', 'strategist', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Strategist', 'minor', -944, -392, '{strategist_x3}', 'strategist', 60, null, 'tactician', '{"res_all":0.048}', null, null, null, null, null, null),
('strategist_x6', 'strategist', 1, 31, 'Nothing Left to Decide', 'You go home before the end. You know the end.', 'multi', 0, 1, 'branch', 'Strategist', 'keystone', -1010, -482, '{strategist_x4,strategist_x5}', 'strategist', 65, null, 'tactician', '{"res_all":0.09,"plan:command":1,"plan:end":0.15}', null, null, null, null, null, null),
('feinter_fork_a', 'feinter', 1, 32, 'Bluff', null, 'multi', 0, 1, 'branch', 'Feinter', 'fork', -314, 58, '{b_tactician_fork}', 'feinter', 20, null, 'tactician', '{"evade:dmg":0.2}', null, null, null, null, 'feinter_fork', null),
('feinter_fork_b', 'feinter', 1, 33, 'Double Bluff', null, 'multi', 0, 1, 'branch', 'Feinter', 'fork', -248, 58, '{b_tactician_fork}', 'feinter', 20, null, 'tactician', '{"order:held":0.02}', null, null, null, null, 'feinter_fork', null),
('feinter_n0', 'feinter', 1, 34, 'Feinter', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -476, -231, '{b_tactician_fork,feinter_fork_a,feinter_fork_b}', 'feinter', 20, null, 'tactician', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('feinter_k0', 'feinter', 1, 35, 'Feinter', null, 'multi', 0, 1, 'branch', 'Feinter', 'notable', -590, -490, '{feinter_n0}', 'feinter', 20, null, 'tactician', '{"crit":0.06}', null, 'feinter_cap', null, null, null, null),
('feinter_n1', 'feinter', 1, 36, 'Feinter', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -696, -534, '{feinter_k0}', 'feinter', 22, null, 'tactician', '{"crit":0.015}', null, 'feinter_cap', null, null, null, null),
('feinter_m1', 'feinter', 1, 37, 'Honest Face', null, 'multi', 0, 1, 'branch', 'Feinter', 'notable', -740, -640, '{feinter_n1}', 'feinter', 20, null, 'tactician', '{"crit":0.025,"dodge":0.01}', 'm_honest_face', 'feinter_cap', null, null, null, null),
('feinter_x1', 'feinter', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -696, -746, '{feinter_m1}', 'feinter', 28, null, 'tactician', '{"crit":0.024}', null, 'feinter_cap', null, null, null, null),
('feinter_grow', 'feinter', 1, 39, 'Battles That Were Elsewhere', 'They are still waiting at the bridge.', 'multi', 0, 1, 'branch', 'Feinter', 'grow', -590, -790, '{feinter_x1}', 'feinter', 30, null, 'tactician', '{"crit":0.05}', null, 'feinter_cap', null, null, null, '{"deed":"clean","goal":60,"steps":6}'),
('feinter_x2', 'feinter', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -484, -746, '{feinter_grow}', 'feinter', 32, null, 'tactician', '{"dodge":0.024}', null, 'feinter_cap', null, null, null, null),
('feinter_m2', 'feinter', 1, 41, 'Three Hats', null, 'multi', 0, 1, 'branch', 'Feinter', 'notable', -440, -640, '{feinter_x2}', 'feinter', 25, null, 'tactician', '{"dodge":0.02,"atk_pct":0.025}', 'm_three_hats', 'feinter_cap', null, null, null, null),
('feinter_n2', 'feinter', 1, 42, 'Feinter', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -484, -534, '{feinter_m2,feinter_k0}', 'feinter', 25, null, 'tactician', '{"dodge":0.02}', null, 'feinter_cap', null, null, null, null),
('feinter_cap', 'feinter', 1, 43, 'You Believed Me', null, 'multi', 0, 1, 'branch', 'Feinter', 'keystone', -590, -640, '{feinter_k0,feinter_grow}', 'feinter', 35, null, 'tactician', '{"dodge":0.08}', null, null, '{"evade:mana":0.02}', 8, null, null),
('feinter_x3', 'feinter', 1, 44, 'The Fourth Hat', 'Nobody has seen you in it. You have asked.', 'multi', 0, 1, 'branch', 'Feinter', 'notable', -590, -908, '{feinter_grow}', 'feinter', 50, null, 'tactician', '{"crit":0.04,"dodge":0.04}', null, null, null, null, null, null),
('feinter_x4', 'feinter', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -656, -992, '{feinter_x3}', 'feinter', 55, null, 'tactician', '{"crit":0.024}', null, null, null, null, null, null),
('feinter_x5', 'feinter', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Feinter', 'minor', -524, -992, '{feinter_x3}', 'feinter', 60, null, 'tactician', '{"dodge":0.024}', null, null, null, null, null, null),
('feinter_x6', 'feinter', 1, 47, 'It Was the Truth All Along', 'That is what makes it a good one.', 'multi', 0, 1, 'branch', 'Feinter', 'keystone', -590, -1082, '{feinter_x4,feinter_x5}', 'feinter', 65, null, 'tactician', '{"dodge":0.06,"plan:end":0.2,"crit:shield":0.02}', null, null, null, null, null, null),
('skirmisher_fork_a', 'skirmisher', 1, 48, 'Hit', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'fork', -33, -64, '{b_tactician_fork}', 'skirmisher', 20, null, 'tactician', '{"order:strike":0.3}', null, null, null, null, 'skirmisher_fork', null),
('skirmisher_fork_b', 'skirmisher', 1, 49, 'Run', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'fork', 33, -64, '{b_tactician_fork}', 'skirmisher', 20, null, 'tactician', '{"far:taken":-0.12}', null, null, null, null, 'skirmisher_fork', null),
('skirmisher_n0', 'skirmisher', 1, 50, 'Skirmisher', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', 0, -420, '{b_tactician_fork,skirmisher_fork_a,skirmisher_fork_b}', 'skirmisher', 20, null, 'tactician', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('skirmisher_k0', 'skirmisher', 1, 51, 'Skirmisher', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'notable', 0, -700, '{skirmisher_n0}', 'skirmisher', 20, null, 'tactician', '{"atk_pct":0.1}', null, 'skirmisher_cap', null, null, null, null),
('skirmisher_n1', 'skirmisher', 1, 52, 'Skirmisher', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', -106, -744, '{skirmisher_k0}', 'skirmisher', 22, null, 'tactician', '{"atk_pct":0.025}', null, 'skirmisher_cap', null, null, null, null),
('skirmisher_m1', 'skirmisher', 1, 53, 'Light Pack', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'notable', -150, -850, '{skirmisher_n1}', 'skirmisher', 20, null, 'tactician', '{"dodge":0.015,"atk_pct":0.03}', 'm_light_pack', 'skirmisher_cap', null, null, null, null),
('skirmisher_x1', 'skirmisher', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', -106, -956, '{skirmisher_m1}', 'skirmisher', 28, null, 'tactician', '{"atk_pct":0.04}', null, 'skirmisher_cap', null, null, null, null),
('skirmisher_grow', 'skirmisher', 1, 55, 'Doors You Left Open', 'There is a draught all over the valley.', 'multi', 0, 1, 'branch', 'Skirmisher', 'grow', 0, -1000, '{skirmisher_x1}', 'skirmisher', 30, null, 'tactician', '{"atk_pct":0.09}', null, 'skirmisher_cap', null, null, null, '{"deed":"close","goal":40,"steps":8}'),
('skirmisher_x2', 'skirmisher', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', 106, -956, '{skirmisher_grow}', 'skirmisher', 32, null, 'tactician', '{"double_strike":0.045}', null, 'skirmisher_cap', null, null, null, null),
('skirmisher_m2', 'skirmisher', 1, 57, 'Knows the Back Way', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'notable', 150, -850, '{skirmisher_x2}', 'skirmisher', 25, null, 'tactician', '{"double_strike":0.03,"dodge":0.01}', 'm_knows_the_back_way', 'skirmisher_cap', null, null, null, null),
('skirmisher_n2', 'skirmisher', 1, 58, 'Skirmisher', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', 106, -744, '{skirmisher_m2,skirmisher_k0}', 'skirmisher', 25, null, 'tactician', '{"double_strike":0.038}', null, 'skirmisher_cap', null, null, null, null),
('skirmisher_cap', 'skirmisher', 1, 59, 'Gone Already', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'keystone', 0, -850, '{skirmisher_k0,skirmisher_grow}', 'skirmisher', 35, null, 'tactician', '{"double_strike":0.15}', null, null, '{"order:strike":0.15}', 8, null, null),
('skirmisher_x3', 'skirmisher', 1, 60, 'They Counted Forty', 'There was one of you, and a dog.', 'multi', 0, 1, 'branch', 'Skirmisher', 'notable', 0, -1118, '{skirmisher_grow}', 'skirmisher', 50, null, 'tactician', '{"atk_pct":0.06,"double_strike":0.08}', null, null, null, null, null, null),
('skirmisher_x4', 'skirmisher', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', -66, -1202, '{skirmisher_x3}', 'skirmisher', 55, null, 'tactician', '{"atk_pct":0.04}', null, null, null, null, null, null),
('skirmisher_x5', 'skirmisher', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Skirmisher', 'minor', 66, -1202, '{skirmisher_x3}', 'skirmisher', 60, null, 'tactician', '{"double_strike":0.045}', null, null, null, null, null, null),
('skirmisher_x6', 'skirmisher', 1, 63, 'Back for the Hat', 'It is a good hat.', 'multi', 0, 1, 'branch', 'Skirmisher', 'keystone', 0, -1292, '{skirmisher_x4,skirmisher_x5}', 'skirmisher', 65, null, 'tactician', '{"double_strike":0.112,"skill:again":0.08,"plan:step":0.05}', null, null, null, null, null, null),
('spymaster_fork_a', 'spymaster', 1, 64, 'Names', null, 'multi', 0, 1, 'branch', 'Spymaster', 'fork', 248, 58, '{b_tactician_fork}', 'spymaster', 20, null, 'tactician', '{"order:focus":0.03}', null, null, null, null, 'spymaster_fork', null),
('spymaster_fork_b', 'spymaster', 1, 65, 'Places', null, 'multi', 0, 1, 'branch', 'Spymaster', 'fork', 314, 58, '{b_tactician_fork}', 'spymaster', 20, null, 'tactician', '{"lo:dmg":0.12}', null, null, null, null, 'spymaster_fork', null),
('spymaster_n0', 'spymaster', 1, 66, 'Spymaster', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 476, -231, '{b_tactician_fork,spymaster_fork_a,spymaster_fork_b}', 'spymaster', 20, null, 'tactician', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('spymaster_k0', 'spymaster', 1, 67, 'Spymaster', null, 'multi', 0, 1, 'branch', 'Spymaster', 'notable', 590, -490, '{spymaster_n0}', 'spymaster', 20, null, 'tactician', '{"pen":0.1}', null, 'spymaster_cap', null, null, null, null),
('spymaster_n1', 'spymaster', 1, 68, 'Spymaster', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 484, -534, '{spymaster_k0}', 'spymaster', 22, null, 'tactician', '{"pen":0.025}', null, 'spymaster_cap', null, null, null, null),
('spymaster_m1', 'spymaster', 1, 69, 'Forty Ears', null, 'multi', 0, 1, 'branch', 'Spymaster', 'notable', 440, -640, '{spymaster_n1}', 'spymaster', 20, null, 'tactician', '{"pen":0.025,"crit":0.01}', 'm_forty_ears', 'spymaster_cap', null, null, null, null),
('spymaster_x1', 'spymaster', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 484, -746, '{spymaster_m1}', 'spymaster', 28, null, 'tactician', '{"pen":0.035}', null, 'spymaster_cap', null, null, null, null),
('spymaster_grow', 'spymaster', 1, 71, 'Secrets Kept', 'You have forgotten which of them were yours.', 'multi', 0, 1, 'branch', 'Spymaster', 'grow', 590, -790, '{spymaster_x1}', 'spymaster', 30, null, 'tactician', '{"crit_dmg":0.3}', null, 'spymaster_cap', null, null, null, '{"deed":"night","goal":60,"steps":6}'),
('spymaster_x2', 'spymaster', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 696, -746, '{spymaster_grow}', 'spymaster', 32, null, 'tactician', '{"crit_dmg":0.12}', null, 'spymaster_cap', null, null, null, null),
('spymaster_m2', 'spymaster', 1, 73, 'Burns the Letters', null, 'multi', 0, 1, 'branch', 'Spymaster', 'notable', 740, -640, '{spymaster_x2}', 'spymaster', 25, null, 'tactician', '{"crit_dmg":0.125,"dmg_shadow":0.04}', 'm_burns_the_letters', 'spymaster_cap', null, null, null, null),
('spymaster_n2', 'spymaster', 1, 74, 'Spymaster', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 696, -534, '{spymaster_m2,spymaster_k0}', 'spymaster', 25, null, 'tactician', '{"crit_dmg":0.088}', null, 'spymaster_cap', null, null, null, null),
('spymaster_cap', 'spymaster', 1, 75, 'It Was Always You', null, 'multi', 0, 1, 'branch', 'Spymaster', 'keystone', 590, -640, '{spymaster_k0,spymaster_grow}', 'spymaster', 35, null, 'tactician', '{"crit_dmg":0.35}', null, null, '{"order:focus":0.02}', 8, null, null),
('spymaster_x3', 'spymaster', 1, 76, 'The Cook Works for You', 'So does the breakfast.', 'multi', 0, 1, 'branch', 'Spymaster', 'notable', 590, -908, '{spymaster_grow}', 'spymaster', 50, null, 'tactician', '{"pen":0.06,"crit_dmg":0.14}', null, null, null, null, null, null),
('spymaster_x4', 'spymaster', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 524, -992, '{spymaster_x3}', 'spymaster', 55, null, 'tactician', '{"pen":0.035}', null, null, null, null, null, null),
('spymaster_x5', 'spymaster', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Spymaster', 'minor', 656, -992, '{spymaster_x3}', 'spymaster', 60, null, 'tactician', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('spymaster_x6', 'spymaster', 1, 79, 'Page One Is Missing', 'You know where it is. You are the only one.', 'multi', 0, 1, 'branch', 'Spymaster', 'keystone', 590, -1082, '{spymaster_x4,spymaster_x5}', 'spymaster', 65, null, 'tactician', '{"crit_dmg":0.262,"order:focus":0.02,"exec:dmg":0.2}', null, null, null, null, null, null),
('signaller_fork_a', 'signaller', 1, 80, 'Flags', null, 'multi', 0, 1, 'branch', 'Signaller', 'fork', 445, 320, '{b_tactician_fork}', 'signaller', 20, null, 'tactician', '{"ally:dmg":0.08}', null, null, null, null, 'signaller_fork', null),
('signaller_fork_b', 'signaller', 1, 81, 'Smoke', null, 'multi', 0, 1, 'branch', 'Signaller', 'fork', 511, 320, '{b_tactician_fork}', 'signaller', 20, null, 'tactician', '{"order:start":2}', null, null, null, null, 'signaller_fork', null),
('signaller_n0', 'signaller', 1, 82, 'Signaller', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 814, 247, '{b_tactician_fork,signaller_fork_a,signaller_fork_b}', 'signaller', 20, null, 'tactician', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('signaller_k0', 'signaller', 1, 83, 'Signaller', null, 'multi', 0, 1, 'branch', 'Signaller', 'notable', 1010, 110, '{signaller_n0}', 'signaller', 20, null, 'tactician', '{"skill_pct":0.15}', null, 'signaller_cap', null, null, null, null),
('signaller_n1', 'signaller', 1, 84, 'Signaller', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 904, 66, '{signaller_k0}', 'signaller', 22, null, 'tactician', '{"skill_pct":0.038}', null, 'signaller_cap', null, null, null, null),
('signaller_m1', 'signaller', 1, 85, 'Eyes on the Horizon', null, 'multi', 0, 1, 'branch', 'Signaller', 'notable', 860, -40, '{signaller_n1}', 'signaller', 20, null, 'tactician', '{"skill_pct":0.05,"dmg_fire":0.05}', 'm_eyes_on_the_horizon', 'signaller_cap', null, null, null, null),
('signaller_x1', 'signaller', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 904, -146, '{signaller_m1}', 'signaller', 28, null, 'tactician', '{"skill_pct":0.06}', null, 'signaller_cap', null, null, null, null),
('signaller_grow', 'signaller', 1, 87, 'Messages That Arrived', 'You are more proud of the ones that did not.', 'multi', 0, 1, 'branch', 'Signaller', 'grow', 1010, -190, '{signaller_x1}', 'signaller', 30, null, 'tactician', '{"skill_pct":0.09}', null, 'signaller_cap', null, null, null, '{"deed":"party","goal":60,"steps":6}'),
('signaller_x2', 'signaller', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 1116, -146, '{signaller_grow}', 'signaller', 32, null, 'tactician', '{"heal_power":0.08}', null, 'signaller_cap', null, null, null, null),
('signaller_m2', 'signaller', 1, 89, 'Lungs of Brass', null, 'multi', 0, 1, 'branch', 'Signaller', 'notable', 1160, -40, '{signaller_x2}', 'signaller', 25, null, 'tactician', '{"heal_power":0.1,"mana_pct":0.04}', 'm_lungs_of_brass', 'signaller_cap', null, null, null, null),
('signaller_n2', 'signaller', 1, 90, 'Signaller', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 1116, 66, '{signaller_m2,signaller_k0}', 'signaller', 25, null, 'tactician', '{"heal_power":0.075}', null, 'signaller_cap', null, null, null, null),
('signaller_cap', 'signaller', 1, 91, 'Message Received', null, 'multi', 0, 1, 'branch', 'Signaller', 'keystone', 1010, -40, '{signaller_k0,signaller_grow}', 'signaller', 35, null, 'tactician', '{"heal_power":0.3}', null, null, '{"order:free":0.05}', 8, null, null),
('signaller_x3', 'signaller', 1, 92, 'Somebody Waved Back', 'From the hill with nobody on it.', 'multi', 0, 1, 'branch', 'Signaller', 'notable', 1010, -308, '{signaller_grow}', 'signaller', 50, null, 'tactician', '{"skill_pct":0.08,"heal_power":0.16}', null, null, null, null, null, null),
('signaller_x4', 'signaller', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 944, -392, '{signaller_x3}', 'signaller', 55, null, 'tactician', '{"skill_pct":0.06}', null, null, null, null, null, null),
('signaller_x5', 'signaller', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Signaller', 'minor', 1076, -392, '{signaller_x3}', 'signaller', 60, null, 'tactician', '{"heal_power":0.08}', null, null, null, null, null, null),
('signaller_x6', 'signaller', 1, 95, 'Still Sending', 'The war ended. The bugle has not been told.', 'multi', 0, 1, 'branch', 'Signaller', 'keystone', 1010, -482, '{signaller_x4,signaller_x5}', 'signaller', 65, null, 'tactician', '{"heal_power":0.225,"order:free":0.1,"plan:command":1}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('hold_formation', 'marshal', 1, 'Hold Formation', 'a foe steps up to you or wounds you', 'You strike back for 60% of your attack and a shield worth 8% of your health goes up.', 'There is a line. It is behind the foe now.', '{near,hit}', false, 12, 4, 'physical', '{"hit":0.6,"shield":0.08}'),
('get_down', 'marshal', 2, 'Get Down!', 'an announced blow comes', 'The blow is halved, the foe is left Off balance and you recover 6% of your mana.', 'Everybody gets down. The foe is still standing.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"mana":0.06,"opens":"offbalance"}'),
('on_your_feet', 'marshal', 3, 'On Your Feet', 'you or a party member falls below 35% health', 'Whoever it is recovers 12% of their health, and a shield worth 14% goes up.', 'Lying down was not in the orders.', '{low}', true, 24, 10, 'arcane', '{"heal":0.12,"shield":0.14}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'marshal_'), 'marshal', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('marshal_role_linebreaker', 'marshal', 'class', 'Holding It Straight', 'Linebreaker only. More defense.', 'def_pct', 0.02, 8, 450, 10, 4, 'linebreaker', null, 19),
('marshal_role_tactician', 'marshal', 'class', 'Sharpening Pencils', 'Tactician only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'tactician', null, 20),
('study_m_a_voice_that_carries', 'marshal', 'class', 'Study: A Voice That Carries', 'The bonuses of the A Voice That Carries mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_a_voice_that_carries', 20),
('study_m_boots_with_a_history', 'marshal', 'class', 'Study: Boots with a History', 'The bonuses of the Boots with a History mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_boots_with_a_history', 21),
('study_m_never_asks_twice', 'marshal', 'class', 'Study: Never Asks Twice', 'The bonuses of the Never Asks Twice mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_never_asks_twice', 22),
('study_m_regimental_funds', 'marshal', 'class', 'Study: Regimental Funds', 'The bonuses of the Regimental Funds mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_regimental_funds', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('marshal', 'class', 'Linebreaker'),
('marshal', 'class2', 'Tactician')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('marshal_a', 5, 'blow', 2, 1, null, null, 'Yes, Sir'),
('marshal_b', 5, 'mend', null, null, 0.1, null, 'Brings the Dispatches')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_marshal_a_0', 'class', 'marshal', 0, 'Carries the Drum', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_marshal_a_1', 'class', 'marshal', 1, 'Knows Its Place in Line', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_marshal_a_2', 'class', 'marshal', 2, 'Marches in Step', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_marshal_a_3', 'class', 'marshal', 3, 'Shares the Soup', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_marshal_a_4', 'class', 'marshal', 4, 'Every Fourth Step', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_marshal_a_5', 'class', 'marshal', 5, 'Yes, Sir', 'Skill, every 5 turns: does what it is told, for 200% damage.', 1, 'skill', '{"sk_marshal_a":1}'),
('cls_marshal_a_6', 'class', 'marshal', 6, 'Medal on a Ribbon', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_marshal_b_0', 'class2', 'marshal', 0, 'Good with Maps', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_marshal_b_1', 'class2', 'marshal', 1, 'Listens at Doors', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_marshal_b_2', 'class2', 'marshal', 2, 'Two Signals', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_marshal_b_3', 'class2', 'marshal', 3, 'Points at Things', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_marshal_b_4', 'class2', 'marshal', 4, 'Reserve', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_marshal_b_5', 'class2', 'marshal', 5, 'Brings the Dispatches', 'Skill, every 5 turns: brings good news and heals you for 10%.', 1, 'skill', '{"sk_marshal_b":1}'),
('cls_marshal_b_6', 'class2', 'marshal', 6, 'Second in Command', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('lost_drummer', 'Lost Drummer', '🥁', 'fighter', 'physical', 'drums on', 0.55, 0.5, 0.45, 0, false, 12, 2800, 560, 'Has been drumming the advance for eleven years. The army turned left. Nobody told him.', 10, 'marshal')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_marshal'), s.city, 'Marshal trainer', s.kind, 'marshal', s.area, s.x + 0, s.y + 6, null, s.sort + 5, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'marshal', 'Marshal trainer', f.kind, 'marshal', f.area, 62, 32, 'A yard with a flagpole and nine geese in two rows. The geese are better at it than you.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 42, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_marshal', 'marshal', 'Nine Geese and You', 'Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.', 1, 'kill', 'thornrat', 5, 1, 15, 30, true, 1, 'marshal')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('bannerspear', 'Banner Spear', 'bannerspear', 2, true, false, 0, 0, 0.02, 0, 0, 0.95, 2, 'Two-handed: a long spear with a flag under the point. It hits with your Strength, gives 2% dodge, and strikes a foe that steps in for half a blow. Reach 2.', 23, 'str', 0, 0, 0.5, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('bannerspears', 'Banner spears', 'weapon', 'Banner spears, for the Marshal.', 32)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_bannerspear_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'bannerspear', t.armor_type, 'bannerspears', t.prof_level,
       t.dex, 0, 0, 0, 0, t.spirit, 0, t.req_dex, 0, 0, 0, t.spell_power
  from (values (1, 'Village Banner Spear'), (2, 'Militia Banner Spear'), (3, 'Company Banner Spear'), (4, 'Regimental Banner Spear'), (5, 'Royal Banner Spear'), (6, 'Crimson Banner Spear'), (7, 'Gilded Banner Spear'), (8, 'Storm-Torn Banner Spear'), (9, 'Undefeated Banner Spear'), (10, 'Last Stand Banner Spear')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_plumehelm_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'The higher the plume, the easier you are to follow. Also to hit.', t.wtype, t.armor_type, t.prof, t.prof_level,
       t.dex, 0, 0, 0, 0, t.spirit, 0, round(t.req_dex * 0.5)::int, 0, 0, 0, t.spell_power
  from (values (1, 'Goose Plumed Helm'), (2, 'Rooster Plumed Helm'), (3, 'Crow Plumed Helm'), (4, 'Pheasant Plumed Helm'), (5, 'Heron Plumed Helm'), (6, 'Hawk Plumed Helm'), (7, 'Swan Plumed Helm'), (8, 'Eagle Plumed Helm'), (9, 'Peacock Plumed Helm'), (10, 'Phoenix Plumed Helm')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, str, value, flavor, wtype, prof) values
('broom_with_a_flag', 'Broom with a Flag', 'weapon', 'trash', 1, 4, 1, 2, 'The flag is a sock. Salute it.', 'bannerspear', 'bannerspears') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, str, spirit, value, flavor, wtype, prof, prof_level, req_str) values
('sunday_parade', 'Sunday Parade', 'weapon', 'common', 6, 16, 3, 0, 39, 'It only comes out when it is not raining.', 'bannerspear', 'bannerspears', 5, 3),
('the_whole_village_is_behind_you', 'The Whole Village Is Behind You', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'About two miles behind you.', 'bannerspear', 'bannerspears', 10, 6),
('white_flag_washed_red', 'White Flag, Washed Red', 'weapon', 'common', 16, 40, 4, 1, 224, 'It was a mistake. It won the war.', 'bannerspear', 'bannerspears', 20, 9),
('turn_left_at_the_mill', 'Turn Left at the Mill', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'The embroidery is an order. It is a very old order.', 'bannerspear', 'bannerspears', 30, 12),
('borrowed_colours', 'Borrowed Colours', 'weapon', 'common', 26, 64, 5, 1, 559, 'They will want them back.', 'bannerspear', 'bannerspears', 40, 14),
('nobody_ran', 'Nobody Ran', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'Nobody else was there, but it is still true.', 'bannerspear', 'bannerspears', 50, 17),
('the_drum_got_here_first', 'The Drum Got Here First', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'There is a dent in the pole where it was right.', 'bannerspear', 'bannerspears', 50, 20),
('thirteen_buttons', 'Thirteen Buttons', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'One from every coat that did not come home.', 'bannerspear', 'bannerspears', 60, 23),
('hill_number_nine', 'Hill Number Nine', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'It has been taken eleven times. It is a nice hill.', 'bannerspear', 'bannerspears', 60, 26),
('orders_from_nobody', 'Orders from Nobody', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'Sealed, stamped, and blank inside.', 'bannerspear', 'bannerspears', 70, 30),
('after_you_general', 'After You, General', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'He went. It was the last time he was asked.', 'bannerspear', 'bannerspears', 70, 33),
('what_they_followed', 'What They Followed', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'The cloth is gone. They still follow the pole.', 'bannerspear', 'bannerspears', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, str = excluded.str, spirit = excluded.spirit, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_str = excluded.req_str;

insert into public.zone_loot (zone_id, item_id, chance) values
('quarry_road_place', 'sunday_parade', 0.02),
('frogmire_place', 'the_whole_village_is_behind_you', 0.02),
('kp_hvit_pinewood', 'white_flag_washed_red', 0.02),
('kp_sorrelroot', 'turn_left_at_the_mill', 0.02),
('kp_liontomb', 'borrowed_colours', 0.02),
('kp_sorrel_blightwood', 'nobody_ran', 0.02),
('shard_fields', 'the_drum_got_here_first', 0.02),
('cp_legion_wreck_coast', 'thirteen_buttons', 0.02),
('cp_legion_grey_wood', 'hill_number_nine', 0.02),
('cp_cinder_slag_fields', 'orders_from_nobody', 0.02),
('cp_scorchcrater', 'after_you_general', 0.02),
('cp_gall_spore_fields', 'what_they_followed', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_bannerspear'), 'shop_featherhat', 'shop_plumehelm'), s.price, s.sort + 5
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 3, 'plank_' || r.tier, 3), r.gold, r.tier, 480 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_bannerspear') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 60, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_plumehelm') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_bannerspear'), 'shop_featherhat', 'shop_plumehelm') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_bannerspear'), 'shop_featherhat', 'shop_plumehelm'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''twinsoul'' then array[3,5,3,6,3,8,3]', 'when ''twinsoul'' then array[3,5,3,6,3,8,3] when ''marshal'' then array[7,2,3,6,3,6,3]');
select pg_temp.patch('public.class_name(text)', 'when ''twinsoul'' then ''Twinsoul''', 'when ''twinsoul'' then ''Twinsoul'' when ''marshal'' then ''Marshal''');
select pg_temp.patch('public.class_weapon(text)', 'when ''twinsoul'' then ''split_twinblade''', 'when ''twinsoul'' then ''split_twinblade'' when ''marshal'' then ''broom_with_a_flag''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''twinsoul'' then 15', 'when ''twinsoul'' then 15 when ''marshal'' then 13');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''twinsoul'' then 15', 'when ''twinsoul'' then 15 when ''marshal'' then 13');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''twinsoul'' then 10 + c.level * 3', 'when ''twinsoul'' then 10 + c.level * 3 when ''marshal'' then 14 + c.level * 4');
insert into public.class_balance (class, dmg, hp) values ('marshal', 1.45, 0.97) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('order_me', 3, 'Command for Strike! when the Marshal strikes'),
  ('order_one', 2, 'Command for Strike! when the companion or one ally strikes'),
  ('order_all', 4, 'Command for Strike! when everybody strikes, by the banner'),
  ('order_shield', 0.05, 'the shield of Shields up!, in health'),
  ('focus_x', 0.08, 'damage that every new hand adds under Focus!'),
  ('focus_max', 5, 'how many hands count'),
  ('focus_turns', 2, 'how many turns Focus! goes on after the turn in which it was given'),
  ('banner_dmg', 0.04, 'damage that every turn of a standing banner adds'),
  ('banner_guard', 0.03, 'and the damage that it takes off'),
  ('banner_max', 5, 'how many turns count'),
  ('plan_step', 0.2, 'damage of a step that goes as planned'),
  ('plan_shield', 0.06, 'the shield of a step that deals no damage, in health'),
  ('plan_blow', 1.0, 'a finished plan that ends with an attack: one blow, in attacks'),
  ('plan_mana', 0.08, 'a finished plan that ends with a skill: mana'),
  ('plan_cover', 0.12, 'a finished plan that ends with a defence: the shield, in health'),
  ('plan_heal', 0.06, 'and what it heals'),
  ('plan_foreseen', 0.4, 'what is left of an announced blow that was in the plan (after the defence itself)'),
  ('plan_foreseen_ring', 0.6, 'the same in the ring, for everything until the next turn'),
  ('void_cost', 3, 'Command for a Countermand'),
  ('void_ring', 0.4, 'how much softer the rival hits after one, in the ring')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Orders, a banner and a plan: pure arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''kindred'' then ''kindred''', 'when ''linebreaker'' then ''banner'' when ''tactician'' then ''plan''   /* v0354 */
    when ''kindred'' then ''kindred''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''twinsoul'' then ''souls'' end', 'when cls = ''twinsoul'' then ''souls'' when cls = ''marshal'' then ''orders'' end');
select pg_temp.patch('public.cm_new(text, text)', '''c'', cls, ''n'', 0,', '''c'', cls, ''n'', case when cls = ''marshal'' then 2 else 0 end /* v0354 */,');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''souls'' then jsonb_build_object', '    when ''orders'' then jsonb_build_object(''name'', ''Command'', ''n'', public.cm_i(cm, ''n''), ''max'', 5)
    when ''banner'' then jsonb_build_object(''name'', ''Command'', ''n'', public.cm_i(cm, ''n''), ''max'', 5)
    when ''plan'' then jsonb_build_object(''name'', ''Command'', ''n'', public.cm_i(cm, ''n''), ''max'', 5)
    when ''souls'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''forbid'', ''soul'']', '''forbid'', ''soul'', ''order'', ''banner'', ''plan'', ''crew'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', 'and split_part(e.key, '':'', 2) not in (''dmg'', ''taken'');', 'and (split_part(e.key, '':'', 2) not in (''dmg'', ''taken'') or e.key in (''banner:dmg'', ''crew:dmg'') /* v0354 */);');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''', '  if cm ->> ''c'' = ''marshal'' and x ? ''order:start'' then cm := cm || jsonb_build_object(''n'', least(5, public.cm_i(cm, ''n'') + (x ->> ''order:start'')::int)); end if;   /* v0354 */
  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''');

/* How many turns a banner has stood (5 at most). */
create or replace function public.banner_n(ba jsonb, p_turn int) returns int language plpgsql immutable set search_path = public as $$
begin
  if ba is null or jsonb_typeof(ba) <> 'object' then return 0; end if;
  return greatest(0, least((ba ->> 'm')::int, p_turn - (ba ->> 't')::int));
end $$;
create or replace function public.banner_new(cm jsonb, p_by text, p_turn int) returns jsonb language plpgsql stable set search_path = public as $$
begin
  return jsonb_build_object('t', p_turn, 'by', p_by, 'm', public.ct('banner_max')::int,
    'd', round(public.ct('banner_dmg') + public.cm_x(cm, 'banner:dmg'), 4), 'g', round(public.ct('banner_guard') + public.cm_x(cm, 'banner:guard'), 4));
end $$;
/* What the foe takes more of because somebody marked it, focuses it or stands by a banner. */
create or replace function public.foe_marked(ms jsonb, p_turn integer) returns numeric language plpgsql immutable as $$
declare x numeric := 1;
begin
  if ms -> 'mk' is not null and (ms -> 'mk' ->> 'u')::int >= p_turn then x := 1 + (ms -> 'mk' ->> 'p')::numeric; end if;
  if ms ? 'fo' and (ms -> 'fo' ->> 't')::int >= p_turn then x := x * (1 + (ms -> 'fo' ->> 'x')::numeric * jsonb_array_length(ms -> 'fo' -> 'by')); end if;   /* v0354 */
  if ms ? 'ba' then x := x * (1 + coalesce((ms -> 'ba' ->> 'd')::numeric, 0) * public.banner_n(ms -> 'ba', p_turn)); end if;
  if ms ? 'ox' then x := x * (ms ->> 'ox')::numeric; end if;
  return x;
end $$;
/* One more hand on the foe: the one who struck, and what they struck with. */
create or replace function public.focus_hand(fo jsonb, p_hand text, p_turn int) returns jsonb language plpgsql stable set search_path = public as $$
begin
  if fo is null or (fo ->> 't')::int < p_turn or fo -> 'by' ? p_hand or jsonb_array_length(fo -> 'by') >= public.ct('focus_max') then return fo; end if;
  return fo || jsonb_build_object('by', (fo -> 'by') || to_jsonb(p_hand));
end $$;
create or replace function public.focus_new(cm jsonb, fo jsonb, p_turn int) returns jsonb language plpgsql stable set search_path = public as $$
begin
  return jsonb_build_object('t', p_turn + public.ct('focus_turns')::int, 'x', round(public.ct('focus_x') + public.cm_x(cm, 'order:focus'), 4),
    'by', case when (fo ->> 't')::int >= p_turn then fo -> 'by' else '[]'::jsonb end);
end $$;
/* Things that take no turn and may be done at once. */
create or replace function public.act_free(act text) returns boolean language plpgsql immutable as $$
begin
  return act like 'order:%' or act like 'plan:%' or act in ('skill:plant_the_banner', 'skill:charge_with_it', 'skill:countermand');
end $$;
/* The price of an order: Command. */
create or replace function public.order_cost(o text, tg text) returns int language plpgsql stable set search_path = public as $$
begin
  return case when o <> 'strike' then 1 when tg = 'all' then public.ct('order_all') when tg = 'me' then public.ct('order_me') else public.ct('order_one') end::int;
end $$;
/* Which step of a plan this is: a, s or g. null: it does not count. p_near: the foe is within reach. */
create or replace function public.plan_letter(act text, p_near boolean) returns text language plpgsql immutable as $$
begin
  return case when act = 'attack' and p_near then 'a' when act in ('guard', 'defend') then 'g' when act like 'skill:%' and not public.act_free(act) then 's' end;
end $$;
/* The first thing done in a turn is held against the plan. o: ok | bad | null (nothing to judge). */
create or replace function public.plan_judge(cm jsonb, l text, sk public.skills, p_turn int) returns jsonb language plpgsql stable set search_path = public as $$
declare w text; n int := public.cm_i(cm, 'ps');
begin
  if l is null or cm ->> 'k' is distinct from 'plan' or coalesce((cm ->> 'la')::int, -1) = p_turn then return jsonb_build_object('cm', cm); end if;
  cm := cm || jsonb_build_object('la', p_turn);
  if not cm ? 'pl' then return jsonb_build_object('cm', cm); end if;
  w := substr(cm ->> 'pl', n + 1, 1);
  if w <> l and not (l = 's' and coalesce(sk.fx ? 'fits', false)) then return jsonb_build_object('cm', cm - 'pl' - 'ps', 'o', 'bad'); end if;
  cm := cm || jsonb_build_object('ps', n + 1);
  if l = 'a' or (l = 's' and sk.mult > 0) then cm := cm || jsonb_build_object('px', round(public.ct('plan_step') + public.cm_x(cm, 'plan:step'), 4)); end if;
  return jsonb_build_object('cm', cm, 'o', 'ok', 'n', n + 1, 'w', w);
end $$;
/* What a finished plan is worth: more for every different step in it. */
create or replace function public.plan_worth(cm jsonb) returns numeric language plpgsql immutable set search_path = public as $$
declare v int := public.plan_kinds(cm ->> 'pl');
begin
  return (case v when 1 then 0.6 when 2 then 1 else 1.5 end) * (1 + public.cm_x(cm, 'plan:end'));
end $$;
create or replace function public.plan_kinds(pl text) returns int language plpgsql immutable as $$
begin
  return (position('a' in pl) > 0)::int + (position('s' in pl) > 0)::int + (position('g' in pl) > 0)::int;
end $$;

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ? ''sx'' then m := m * (1 + (cm ->> ''sx'')::numeric); end if;   /* v0354: somebody shouted Strike! */
  if cm ->> ''c'' = ''marshal'' then
    m := m * (1 + public.cm_x(cm, ''order:held'') * n);
    if cm ? ''px'' then m := m * (1 + (cm ->> ''px'')::numeric); end if;
  end if;
  if cm ? ''oh'' then   /* v0353 */');
select pg_temp.patch('public.cm_taken(jsonb)', '  select (case when cm ? ''oh'' then', '  select coalesce((cm ->> ''fs'')::numeric, 1) /* v0354 */ * (case when cm ? ''oh'' then');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ? ''oh'' and dmg and sk.fx ? ''chorus''', '  if cm ->> ''c'' = ''marshal'' and dmg and sk.fx ? ''held'' and n > 0 then   /* v0354 */
    m := m * (1 + (sk.fx ->> ''held'')::numeric * n / (sk.mult * greatest(1, sk.hits)));
  end if;
  if cm ? ''oh'' and dmg and sk.fx ? ''chorus''');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ->> ''c'' = ''marshal'' and kind = ''skill'' then   /* v0354 */
    if sk.fx ? ''cmd'' then cm := cm || jsonb_build_object(''n'', least(5, public.cm_i(cm, ''n'') + (sk.fx ->> ''cmd'')::int)); end if;
    if sk.fx ? ''crew'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''crew'', ''m'', (sk.fx -> ''crew'' ->> 0)::numeric * (sk.fx -> ''crew'' ->> 1)::numeric * (1 + public.cm_x(cm, ''crew:dmg'')))); end if;
    if sk.fx ? ''root'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''root'', ''n'', sk.fx -> ''root'')); end if;
    if sk.fx ? ''void'' then rid := rid || ''[{"t": "void"}]''::jsonb; end if;
    if sk.fx ? ''bid'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''bid'', ''o'', sk.fx -> ''bid'')); end if;
  end if;
  if cm ? ''oh'' then   /* v0353 */');
select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  if cm ? ''oh'' then   /* v0353 */', '  if cm ->> ''c'' = ''marshal'' then cm := cm || jsonb_build_object(''n'', least(5, n + 1)); end if;   /* v0354 */
  if cm ? ''oh'' then   /* v0353 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when sk.fx ? ''chorus'' and cm ? ''oh''', '    when sk.fx ? ''held'' and cm ->> ''c'' = ''marshal'' and public.cm_i(cm, ''n'') >= 4 then 60   /* v0354 */
    when sk.fx ? ''chorus'' and cm ? ''oh''');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* Is there anybody at the hero's side who can be told to strike? */
create or replace function public.pets_ready(b public.battles) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return exists (select 1 from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p
    where coalesce((p ->> 'power')::numeric, (p ->> 'atk')::numeric, 0) > 0 and (jsonb_typeof(p -> 'hp') is distinct from 'number' or (p ->> 'hp')::numeric > 0));
end $$;
/* The banner of this hero, if it is theirs and still stands. */
create or replace function public.banner_mine(b public.battles) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return coalesce(b.m_state -> 'ba' ->> 'by' = b.character_id::text, false);
end $$;
/* It is gone: a new one takes as long as the skill needs to come back. */
create or replace function public.banner_gone(b public.battles) returns public.battles language plpgsql stable set search_path = public as $$
begin
  b.m_state := b.m_state - 'ba';
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object('plant_the_banner', (select cooldown from public.skills where id = 'plant_the_banner'));
  return b;
end $$;
/* What an order does. tg: me, pet, all or a:<hero>. p_x: a bonus on top. */
create or replace function public.order_do(b public.battles, o text, tg text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); x numeric; d int; k int := 0; who uuid; nm text; n0 int;
begin
  if b.status <> 'active' then return b; end if;
  if tg like 'a:%' then
    who := substr(tg, 3)::uuid;
    if b.group_id is null or not exists (select 1 from public.battles a where a.group_id = b.group_id and a.status = 'active' and a.character_id = who and a.id <> b.id) then
      raise exception 'That ally is not in this fight' using detail = public.err_ev('e_order_ally', '[]'::jsonb);
    end if;
  end if;
  if o = 'strike' then
    x := public.cm_x(cm, 'order:strike');
    if tg in ('me', 'all') then
      b.swings_left := greatest(0, b.swings_left) + 1; b.swings_total := b.swings_total + 1;
      if x > 0 then b := public.b_cm_set(b, cm || jsonb_build_object('sx', x)); end if;
    end if;
    if b.group_id is not null and (tg = 'all' or who is not null) then
      update public.battles a set swings_left = greatest(0, a.swings_left) + 1, swings_total = a.swings_total + 1,
             h_state = case when x > 0 and jsonb_typeof(a.h_state -> 'cm') = 'object' then jsonb_set(a.h_state, '{cm,sx}', to_jsonb(x)) else a.h_state end
       where a.group_id = b.group_id and a.status = 'active' and a.id <> b.id and (who is null or a.character_id = who);
      get diagnostics k = row_count;
    end if;
    if tg = 'all' then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_strike_all', '[]'::jsonb, 'Strike! The whole line goes at once.');
    elsif tg = 'me' then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_strike_me', '[]'::jsonb, 'Strike! Nobody waits for the end of the word.');
    elsif who is not null then
      select name into nm from public.characters where id = who;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_strike_ally', jsonb_build_array(nm), format('Strike! %s goes again.', nm));
    else b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_strike_pet', '[]'::jsonb, 'Strike! Everybody who follows you goes at once.'); end if;
    if tg in ('pet', 'all') and public.pets_ready(b) then
      -- One strike more for the companion and for everything that was called; it costs them none of their time.
      b.pets := coalesce((select jsonb_agg(case when p ? 'turns' then p || jsonb_build_object('turns', (p ->> 'turns')::int + 1) else p end order by i) from jsonb_array_elements(b.pets) with ordinality e(p, i)), '[]'::jsonb);
      if x > 0 then b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('ox', 1 + x); end if;
      b := public.battle_pets_act(b);
      b.m_state := b.m_state - 'ox';
    end if;
  elsif o = 'shields' then
    x := public.ct('order_shield') + public.cm_x(cm, 'order:shield');
    if who is null then
      d := greatest(1, round(b.hero_max_hp * x * (1 + public.hn(b, 'heal_pow'))))::int;
      b.guarding := true; b.shield := least(1000000000, b.shield::bigint + d)::int;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_shields', jsonb_build_array(d), format('Shields up! A shield of %s, and every blow of this turn is halved.', d));
    else
      select name into nm from public.characters where id = who;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_shields_ally', jsonb_build_array(nm), format('Shields up! %s is covered: every blow of this turn is halved.', nm));
    end if;
    if b.group_id is not null and (tg = 'all' or who is not null) then
      update public.battles a set guarding = true, shield = least(1000000000, a.shield::bigint + greatest(1, round(a.hero_max_hp * x)))::int
       where a.group_id = b.group_id and a.status = 'active' and a.id <> b.id and (who is null or a.character_id = who);
    end if;
  elsif o = 'focus' then
    b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('fo', public.focus_new(cm, b.m_state -> 'fo', b.turn));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_focus', jsonb_build_array(public.mthe_in(b)), format('Focus! Every hand turns to %s.', public.mthe_in(b)));
  end if;
  return b;
end $$;
/* Who hears an order that comes with a skill. */
create or replace function public.order_who(b public.battles, o text) returns text language plpgsql stable set search_path = public as $$
begin
  if o <> 'focus' and public.banner_mine(b) then return 'all'; end if;
  return case when o = 'strike' and public.pets_ready(b) then 'pet' else 'me' end;
end $$;
create or replace function public.banner_plant(b public.battles, p_free boolean) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('ba', public.banner_new(cm, b.character_id::text, b.turn));
  if not p_free then b := public.b_cm_set(b, cm || jsonb_build_object('n', greatest(0, public.cm_i(cm, 'n') - 1))); end if;
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_banner_up', '[]'::jsonb, 'The banner goes into the ground. It is not going anywhere.');
  return b;
end $$;
/* A skill that makes the banner older, or plants one. */
create or replace function public.banner_root(b public.battles, n int) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if b.status <> 'active' then return b; end if;
  if not coalesce(b.m_state ? 'ba', false) then return public.banner_plant(b, true); end if;
  b.m_state := jsonb_set(b.m_state, '{ba,t}', to_jsonb((b.m_state -> 'ba' ->> 't')::int - n));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_banner_root', jsonb_build_array(public.banner_n(b.m_state -> 'ba', b.turn)), format('The banner stands firmer (%s of 5).', public.banner_n(b.m_state -> 'ba', b.turn)));
  return b;
end $$;
create or replace function public.void_do(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if b.status <> 'active' or coalesce((b.m_state ->> 'rising')::boolean, false) then return b; end if;
  b.m_state := (coalesce(b.m_state, '{}'::jsonb) - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', b.turn);
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_countermand', jsonb_build_array(public.mthe(b)), format('Countermand! %s forgets what it was about to do.', public.mthe(b)));
  return b;
end $$;
/* The plan has come true to the last step. */
create or replace function public.plan_done(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); pl text := cm ->> 'pl'; w numeric := public.plan_worth(cm); v int := public.plan_kinds(pl); d int; h int; c int := 1 + public.cm_x(cm, 'plan:command')::int;
begin
  b := public.b_cm_set(b, (cm - 'pl' - 'ps') || jsonb_build_object('n', least(5, public.cm_i(cm, 'n') + c)));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_done', jsonb_build_array(c), format('All of it went as planned: +%s Command.', c));
  if right(pl, 1) = 'a' then
    return public.battle_hit(b, public.ct('plan_blow') * w, false, 'The last line of the plan strikes', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
  elsif right(pl, 1) = 's' then
    d := greatest(0, least(b.max_mana - b.mana, round(b.max_mana * public.ct('plan_mana') * w)))::int;
    b.mana := b.mana + d;
    b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - v)) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_skill', jsonb_build_array(d, v), format('It leaves time to think: +%s mana, and every skill is ready sooner (turns: %s).', d, v));
  else
    d := greatest(1, round(b.hero_max_hp * public.ct('plan_cover') * w * (1 + public.hn(b, 'heal_pow'))))::int;
    h := greatest(0, least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * public.ct('plan_heal') * w * (1 + public.hn(b, 'heal_pow')))))::int;
    b.shield := least(1000000000, b.shield::bigint + d)::int; b.hero_hp := b.hero_hp + h;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_guard', jsonb_build_array(d, h), format('There was a wall on the map: a shield of %s and +%s HP.', d, h));
  end if;
  return b;
end $$;
/* Everything of a Marshal that takes no turn: order:<what>[@who], plan:<three steps>, plan:off, and the three skills they always carry. */
create or replace function public.order_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); lvl int := coalesce((b.hero ->> 'level')::int, 1); o text; tg text; c int; s public.skills; k int;
begin
  if b.hero ->> 'class' is distinct from 'marshal' or cm is null then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if b.status <> 'active' then return b; end if;
  if act like 'order:%' then
    o := split_part(substr(act, 7), '@', 1); tg := nullif(substr(act, length('order:' || o) + 2), '');
    if o not in ('strike', 'shields', 'focus') or (tg is not null and tg !~ '^(me|pet|all|a:[0-9a-f-]{36})$') then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if lvl < (case o when 'strike' then 1 when 'shields' then 4 else 8 end) then raise exception 'That order comes at level %', case o when 'shields' then 4 else 8 end using detail = public.err_ev('e_order_level', jsonb_build_array(case o when 'shields' then 4 else 8 end)); end if;
    if coalesce((cm ->> 'og')::int, -1) = b.turn then raise exception 'You have given an order this turn already' using detail = public.err_ev('e_order_once', '[]'::jsonb); end if;
    if o = 'shields' and (public.banner_mine(b) or tg in ('pet', 'all')) then tg := case when public.banner_mine(b) then 'all' else 'me' end; end if;
    tg := coalesce(tg, public.order_who(b, o));
    if o = 'strike' and tg = 'all' and not public.banner_mine(b) then raise exception 'Everybody hears you only by your banner' using detail = public.err_ev('e_order_banner', '[]'::jsonb); end if;
    if o = 'strike' and tg = 'pet' and not public.pets_ready(b) then raise exception 'There is nobody at your side to hear it' using detail = public.err_ev('e_order_nobody', '[]'::jsonb); end if;
    c := public.order_cost(o, tg);
    if n < c then raise exception 'That order needs % Command', c using detail = public.err_ev('e_order_command', jsonb_build_array(c)); end if;
    if public.rnd() < public.cm_x(cm, 'order:free') then c := 0; end if;
    b := public.b_cm_set(b, cm || jsonb_build_object('n', n - c, 'og', b.turn));
    b := public.order_do(b, o, tg);
    if c = 0 then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_order_free', '[]'::jsonb, 'They were about to do it anyway: no Command spent.'); end if;
    return b;
  end if;
  if act like 'plan:%' then
    if b.hero ->> 'role' is distinct from 'tactician' or lvl < 10 then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if act = 'plan:off' then return public.b_cm_set(b, cm - 'pl' - 'ps'); end if;
    if act !~ '^plan:[asg]{3}$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if cm ? 'pl' then raise exception 'There is a plan already' using detail = public.err_ev('e_plan_one', '[]'::jsonb); end if;
    b := public.b_cm_set(b, cm || jsonb_build_object('pl', substr(act, 6), 'ps', 0));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_new', '[]'::jsonb, 'Three steps go down on paper.');
    return b;
  end if;
  select * into s from public.battle_skills(b) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  if s.fx ? 'plant' then
    if b.m_state ? 'ba' then raise exception 'A banner stands here already' using detail = public.err_ev('e_banner_one', '[]'::jsonb); end if;
    if n < 1 then raise exception 'That order needs % Command', 1 using detail = public.err_ev('e_order_command', jsonb_build_array(1)); end if;
    return public.banner_plant(b, false);
  elsif s.fx ? 'charge' then
    if not public.banner_mine(b) then raise exception 'You have no banner to charge with' using detail = public.err_ev('e_banner_none', '[]'::jsonb); end if;
    k := public.banner_n(b.m_state -> 'ba', b.turn);
    if k < 1 then raise exception 'The banner has only just gone into the ground' using detail = public.err_ev('e_banner_young', '[]'::jsonb); end if;
    if b.group_id is null then b.distance := least(b.distance, public.hero_reach(b)); end if;
    b := public.battle_hit(b, (s.fx ->> 'charge')::numeric * k * (1 + public.cm_x(cm, 'banner:charge')), false, 'You charge with the banner and hit', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
    return public.banner_gone(b);
  end if;
  c := public.ct('void_cost')::int;
  if n < c then raise exception 'That order needs % Command', c using detail = public.err_ev('e_order_command', jsonb_build_array(c)); end if;
  b := public.b_cm_set(b, cm || jsonb_build_object('n', n - c));
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  return public.void_do(b);
end $$;

/* A Marshal on instinct: what they shout before they act, and what they do instead because it is in the plan. */
create or replace function public.order_instinct(inout b public.battles, inout act text) language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); lvl int := coalesce((b.hero ->> 'level')::int, 1); ro text := b.hero ->> 'role'; atk numeric := greatest(1, public.hn(b, 'atk')); sid text; st text; k int; pv numeric; av numeric := 0; al uuid;
        sk public.skills; heavy boolean := public.m_heavy_now(b) and not b.guarding and (b.m_state ->> 'cl')::int is distinct from b.turn; near boolean := b.group_id is not null or b.distance <= public.hero_reach(b);
        pl text := ''; t int; v numeric; best numeric := 0; o text; c int;
begin
  if act like 'skill:%' then select * into sk from public.skills s where s.id = substr(act, 7); elsif act = 'defend' then act := 'guard'; end if;
  -- The banner: it goes up early, and it is taken up again when the foe is nearly done.
  if ro = 'linebreaker' and lvl >= 10 then
    if not coalesce(b.m_state ? 'ba', false) then
      if n >= 1 and coalesce((b.skill_cds ->> 'plant_the_banner')::int, 0) = 0 and b.monster_hp > atk * 4 then b := public.order_act(b, 'skill:plant_the_banner'); end if;
    elsif public.banner_mine(b) then
      k := public.banner_n(b.m_state -> 'ba', b.turn);
      if k >= 1 and b.monster_hp < atk * 0.4 * k * (1 + public.cm_x(cm, 'banner:charge')) * 0.8 and public.m_pack_left(b.m_state) = 0 then
        b := public.order_act(b, 'skill:charge_with_it'); if b.status <> 'active' then return; end if;
      end if;
    end if;
    cm := public.b_cm(b); n := public.cm_i(cm, 'n');
  end if;
  -- The plan: attacks and skills in turn, and a defence where the announced blows fall.
  if ro = 'tactician' and lvl >= 10 then
    if not cm ? 'pl' then
      t := b.turn + case when coalesce((cm ->> 'la')::int, -1) = b.turn then 1 else 0 end;
      for i in 0 .. 2 loop
        pl := pl || case when (i = 0 and t = b.turn and heavy) or (b.monster_heavy is not null and (t + i) % b.monster_heavy = 0 and coalesce((b.m_state ->> 'seal')::int, 0) < t + i) then 'g'
                         when i = 0 then case when sk.id is not null then 's' else 'a' end
                         when right(pl, 1) = 's' then 'a' else 's' end;
      end loop;
      b := public.order_act(b, 'plan:' || pl); cm := public.b_cm(b);
    end if;
    st := case when coalesce((cm ->> 'la')::int, -1) <> b.turn then substr(cm ->> 'pl', public.cm_i(cm, 'ps') + 1, 1) end;
    if heavy and st is distinct from 'g' and n >= public.ct('void_cost') and coalesce((b.skill_cds ->> 'countermand')::int, 0) = 0 then
      b := public.order_act(b, 'skill:countermand'); cm := public.b_cm(b); n := public.cm_i(cm, 'n'); heavy := false;
      if act = 'guard' then sid := public.pick_skill(b); act := coalesce('skill:' || sid, 'attack'); select * into sk from public.skills s where s.id = sid; end if;
    end if;
  end if;
  -- One order a turn.
  if coalesce((cm ->> 'og')::int, -1) <> b.turn and n > 0 and act not in ('bandage', 'potion') then
    if heavy and lvl >= 4 and st is distinct from 'g' and not coalesce(sk.guard or sk.stun, false) then
      b := public.order_act(b, 'order:shields@me');
      if act = 'guard' then sid := public.pick_skill(b); act := coalesce('skill:' || sid, 'attack'); select * into sk from public.skills s where s.id = sid; end if;
    elsif lvl >= 8 and b.monster_hp > atk * 4 and coalesce((b.m_state -> 'fo' ->> 't')::int, -1) < b.turn then
      b := public.order_act(b, 'order:focus');
    elsif b.monster_hp > atk * 0.6 then
      select coalesce(sum(coalesce((p ->> 'atk')::numeric / atk, (p ->> 'power')::numeric)), 0) into pv from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p
       where jsonb_typeof(p -> 'hp') is distinct from 'number' or (p ->> 'hp')::numeric > 0;
      if b.group_id is not null then
        select a.character_id, public.hn(a, 'atk') / atk into al, av from public.battles a where a.group_id = b.group_id and a.status = 'active' and a.id <> b.id order by public.hn(a, 'atk') desc, a.id limit 1;
        av := coalesce(av, 0);
      end if;
      if near then best := 1.0 / public.ct('order_me'); o := 'me'; end if;
      if pv > 0 and pv / public.ct('order_one') > best then best := pv / public.ct('order_one'); o := 'pet'; end if;
      if al is not null and av / public.ct('order_one') > best then best := av / public.ct('order_one'); o := 'a:' || al; end if;
      if public.banner_mine(b) and near then
        if b.group_id is not null then select coalesce(sum(public.hn(a, 'atk')), 0) / atk into v from public.battles a where a.group_id = b.group_id and a.status = 'active' and a.id <> b.id; else v := 0; end if;
        if (1 + pv + v) / public.ct('order_all') > best then o := 'all'; end if;
      end if;
      if o is not null then
        c := public.order_cost('strike', o);
        if n >= c then b := public.order_act(b, 'order:strike@' || o); end if;
      end if;
    end if;
    if b.status <> 'active' then return; end if;
  end if;
  -- What the plan says comes first, unless something has to be healed.
  if st = 'g' and act not in ('bandage', 'potion') and coalesce(sk.heal_pct, 0) = 0 then act := 'guard';
  elsif st = 'a' and near and (act = 'guard' or (sk.id is not null and sk.heal_pct = 0 and not sk.guard)) then act := 'attack';
  elsif st = 's' and act in ('attack', 'guard') then
    sid := public.pick_skill(b); if sid is not null then act := 'skill:' || sid; end if;
  end if;
end $$;

do $$ begin
  if to_regprocedure('public.battle_act_v0353(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0353; end if;
  if to_regprocedure('public.battle_use_skill_v0353(public.battles, public.skills)') is null then alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0353; end if;
  if to_regprocedure('public.battle_pets_act_v0353(public.battles)') is null then alter function public.battle_pets_act(public.battles) rename to battle_pets_act_v0353; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb; sk public.skills; r record; j jsonb; h0 int := b.hits; key text; m numeric; d int;
begin
  if public.act_free(act) then
    b := public.order_act(b, act);
    if b.hits > h0 and b.m_state ? 'fo' then b.m_state := jsonb_set(b.m_state, '{fo}', public.focus_hand(b.m_state -> 'fo', left(b.character_id::text, 8) || ':' || act, b.turn)); end if;
    return b;
  end if;
  if b.status = 'active' and b.hero ->> 'class' = 'marshal' and act not like '%@%' and act not like 'target:%' and act <> 'flee' and public.b_cm(b) is not null then
    if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
    if b.mode = 'auto' then
      select * into r from public.order_instinct(b, act); b := r.b; act := r.act;
      if b.status <> 'active' then return b; end if;
    end if;
    cm := public.b_cm(b);
    if cm ->> 'k' = 'plan' then
      if act like 'skill:%' then select * into sk from public.battle_skills(b) s where s.id = substr(act, 7); end if;
      j := public.plan_judge(cm, public.plan_letter(act, b.group_id is not null or b.distance <= public.hero_reach(b)), sk, b.turn);
      b := public.b_cm_set(b, j -> 'cm'); cm := j -> 'cm';
      if j ->> 'o' = 'bad' then
        b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_torn', '[]'::jsonb, 'That was not in the plan. The plan is torn up.');
      elsif j ->> 'o' = 'ok' then
        b.log := b.log || public.log_ev(b.turn, 'hero', 'l_plan_step', jsonb_build_array(j ->> 'n'), format('As planned (%s of 3).', j ->> 'n'));
        if not cm ? 'px' then
          d := greatest(1, round(b.hero_max_hp * public.ct('plan_shield') * (1 + public.hn(b, 'heal_pow'))))::int;
          b.shield := least(1000000000, b.shield::bigint + d)::int;
        end if;
        if j ->> 'w' = 'g' and act in ('guard', 'defend') and public.m_heavy_now(b) and (b.m_state ->> 'cl')::int is distinct from b.turn then b := public.b_cm_set(b, cm || jsonb_build_object('fs', public.ct('plan_foreseen'))); end if;
        if (j ->> 'n')::int = 3 then b := public.plan_done(b); if b.status <> 'active' then return b; end if; end if;
      end if;
    end if;
  end if;
  key := case when b.m_state ? 'fo' then left(b.character_id::text, 8) || ':' || split_part(act, '@', 1) end; h0 := b.hits;
  b := public.battle_act_v0353(b, act);
  if j ->> 'o' = 'ok' and public.b_cm(b) ? 'px' then b := public.b_cm_set(b, public.b_cm(b) - 'px'); end if;
  if key is not null and b.hits > h0 and b.m_state ? 'fo' then b.m_state := jsonb_set(b.m_state, '{fo}', public.focus_hand(b.m_state -> 'fo', key, b.turn)); end if;
  if act = 'retreat' and b.status = 'active' and public.banner_mine(b) then   -- the one who carries it steps back
    b := public.banner_gone(b);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_banner_left', '[]'::jsonb, 'A step back, and the banner goes down.');
  end if;
  return b;
end $$;
/* +x for every turn the banner has stood. */
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if sk.fx ? 'flag' and b.m_state ? 'ba' then
    sk.mult := round(sk.mult + (sk.fx ->> 'flag')::numeric * public.banner_n(b.m_state -> 'ba', b.turn) / greatest(1, sk.hits), 4);
  end if;
  return public.battle_use_skill_v0353(b, sk);
end $$;
/* The companion and the called are a hand too. */
create or replace function public.battle_pets_act(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare d int := b.dmg_dealt;
begin
  b := public.battle_pets_act_v0353(b);
  if b.dmg_dealt > d and b.m_state ? 'fo' then b.m_state := jsonb_set(b.m_state, '{fo}', public.focus_hand(b.m_state -> 'fo', left(b.character_id::text, 8) || ':pets', b.turn)); end if;
  return b;
end $$;
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''change'' then b := public.soul_change', '    elsif t = ''crew'' then   /* v0354 */
      if b.status = ''active'' then b := public.battle_hit(b, (x ->> ''m'')::numeric, false, ''Your soldiers run past you and hit'', ''physical''); end if;
    elsif t = ''root'' then b := public.banner_root(b, (x ->> ''n'')::int);
    elsif t = ''void'' then b := public.void_do(b);
    elsif t = ''bid'' then b := public.order_do(b, x ->> ''o'', public.order_who(b, x ->> ''o''));
    elsif t = ''change'' then b := public.soul_change');
-- A banner takes something off every blow, for everybody who stands by it.
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)', '  b := public.battle_hurt_v0345(b, raw, dt, p_kill);', '  if b.m_state ? ''ba'' then raw := raw * (1 - (b.m_state -> ''ba'' ->> ''g'')::numeric * public.banner_n(b.m_state -> ''ba'', b.turn)); end if;   /* v0354 */
  b := public.battle_hurt_v0345(b, raw, dt, p_kill);');
select pg_temp.patch('public.battle_monster_strike(public.battles)', 'declare mv text; done boolean; nm text;', 'declare mv text; done boolean; nm text; hv boolean; hp0 int;   /* v0354 */');
select pg_temp.patch('public.battle_monster_strike(public.battles)', '  b := public.battle_monster_strike_v0349(b);', '  hv := (b.h_state -> ''cm'' ? ''fs'' or public.banner_mine(b)) and public.m_heavy_now(b) and not (b.stunned and b.turn >= coalesce((b.m_state ->> ''stun_ok'')::int, 0)); hp0 := b.hero_hp;   /* v0354 */
  b := public.battle_monster_strike_v0349(b);
  if hv and b.status = ''active'' and not coalesce((b.m_state ->> ''rising'')::boolean, false) then
    if b.h_state -> ''cm'' ? ''fs'' and not b.h_state -> ''cm'' ? ''fd'' then   -- it was in the plan
      b := public.b_cm_set(b, public.b_cm(b) || jsonb_build_object(''fd'', 1, ''n'', least(5, public.cm_i(public.b_cm(b), ''n'') + 2)));
      b.m_state := coalesce(b.m_state, ''{}''::jsonb) || jsonb_build_object(''cs'', coalesce(b.m_state -> ''cs'', ''{}''::jsonb) || jsonb_build_object(''offbalance'', jsonb_build_object(''t'', b.turn + public.ct(''combo_turns'')::int, ''by'', b.character_id)));
      b.log := b.log || public.log_ev(b.turn, ''hero'', ''l_plan_foreseen'', jsonb_build_array(public.mthe(b)), format(''That blow was in the plan. %s is left Off balance: +2 Command.'', public.mthe(b)));
    end if;
    if public.banner_mine(b) and not b.guarding and b.hero_hp < hp0 then
      b := public.banner_gone(b);
      b.log := b.log || public.log_ev(b.turn, ''monster'', ''l_banner_down'', ''[]''::jsonb, ''The blow takes the banner down with it.'');
    end if;
  end if;');
-- What lasts for one turn only.
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.h_state ? ''sf'' then b := public.soul_fell(b); end if;   /* v0353 */', '  if b.h_state -> ''cm'' ?| array[''sx'', ''fs'', ''fd'', ''px''] then b := public.b_cm_set(b, public.b_cm(b) - array[''sx'', ''fs'', ''fd'', ''px'']); end if;   /* v0354 */
  if b.h_state ? ''sf'' then b := public.soul_fell(b); end if;   /* v0353 */');
-- Focus! is about this foe: the next one starts clean. A banner stays where it is.
select pg_temp.patch('public.m_pack_next(jsonb, text, integer)', '''mk'', ''seal'', ''cl'', ''clx''', '''mk'', ''fo'', ''ox'', ''seal'', ''cl'', ''clx''');
select pg_temp.patch('public.m_phase2(jsonb, integer)', '- ''mk'' - ''seal''', '- ''mk'' - ''fo'' - ''ox'' - ''seal''');
select pg_temp.patch('public.battle_target(public.battles, integer)', '''atk'', ''mk'', ''seal'', ''cl'', ''clx'' /* v0350 */)', '''atk'', ''mk'', ''fo'', ''seal'', ''cl'', ''clx'' /* v0350, v0354 */)');
select pg_temp.patch('public.battle_target(public.battles, integer)', '''atk'', ''mk'', ''seal'', ''cl'', ''clx''])', '''atk'', ''mk'', ''fo'', ''seal'', ''cl'', ''clx''])');
select pg_temp.patch('public.fight_action_v0177(text)', 'p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */ and g.status', 'p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */ and not public.act_free(p_action) /* v0354 */ and g.status');
select pg_temp.patch('public.fight_action_v0177(text)', 'p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */ and b.swings_left', 'p_action not like ''swear:%'' /* v0352 */ and p_action <> ''swap'' /* v0353 */ and not public.act_free(p_action) /* v0354 */ and b.swings_left');
-- An order given a moment ago must not be lost when the turn runs out: the row is read again.
select pg_temp.patch('public.party_timeout(public.party_fights)', '    steps := 0;
    loop
      steps := steps + 1;
      b := public.party_pull(b, g);', '    steps := 0;
    select * into b from public.battles where id = b.id;   /* v0354 */
    loop
      steps := steps + 1;
      b := public.party_pull(b, g);');
/* Is this the moment for a skill of a Marshal? */
create or replace function public.order_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'marshal' then return true; end if;
  if s.scope = 'kit' then return false; end if;   -- done for free (order_instinct)
  if s.fx ? 'void' then return s.mult > 0 or public.m_heavy_now(b); end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.soul_wise(b, s)   /* v0353 */', '     and public.soul_wise(b, s)   /* v0353 */
     and public.order_wise(b, s)   /* v0354 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''kindred'' then 1.0', 'when ''linebreaker'' then 1.5 when ''tactician'' then 1.55 /* v0354 */ when ''kindred'' then 1.0');
/* The banner a side stands by: what it adds to a blow, and what it takes off one. */
create or replace function public.banner_ring(p public.pvp_fights, ai int, ti int) returns numeric language plpgsql immutable set search_path = public as $$
declare rd int := (p.state ->> 'round')::int; a jsonb := p.state -> 'ba' -> (p.state -> 'f' -> ai ->> 'side'); t jsonb := p.state -> 'ba' -> (p.state -> 'f' -> ti ->> 'side');
begin
  return (1 + coalesce((a ->> 'd')::numeric, 0) * public.banner_n(a, rd)) * (1 - coalesce((t ->> 'g')::numeric, 0) * public.banner_n(t, rd));
end $$;
create or replace function public.banner_mine_p(p public.pvp_fights, i int) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return coalesce((p.state -> 'ba' -> (p.state -> 'f' -> i ->> 'side') ->> 'by')::int = i, false);
end $$;
create or replace function public.banner_gone_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql stable set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i;
begin
  p.state := p.state #- array['ba', f ->> 'side'];
  return public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object('plant_the_banner', (select cooldown from public.skills where id = 'plant_the_banner'))));
end $$;
create or replace function public.pets_ready_p(f jsonb) returns boolean language plpgsql immutable as $$
begin
  return exists (select 1 from jsonb_array_elements(coalesce(f -> 'pets', '[]'::jsonb)) x where coalesce((x ->> 'power')::numeric, 0) > 0);
end $$;
create or replace function public.order_do_p(p public.pvp_fights, i int, ti int, o text, tg text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; nm text := f ->> 'name'; side text := f ->> 'side'; rd int := (p.state ->> 'round')::int; x numeric; j int; t jsonb; e jsonb; who int; d numeric;
begin
  if p.status <> 'active' or f ->> 'out' is not null then return p; end if;
  if tg like 'a:%' then
    select (q.ord - 1)::int into who from jsonb_array_elements(p.state -> 'f') with ordinality q(v, ord) where q.v ->> 'id' = substr(tg, 3) and q.v ->> 'side' = side and q.v ->> 'out' is null and q.ord - 1 <> i;
    if who is null then raise exception 'That ally is not in this fight' using detail = public.err_ev('e_order_ally', '[]'::jsonb); end if;
  end if;
  if o = 'strike' then
    x := public.cm_x(cm, 'order:strike');
    if tg in ('me', 'all') then
      p := public.pvp_put(p, i, jsonb_build_object('swings', greatest(0, public.pvp_fn(f, 'swings')) + 1, 'swings_total', public.pvp_fn(f, 'swings_total') + 1)
             || case when x > 0 then jsonb_build_object('cm', cm || jsonb_build_object('sx', x)) else '{}'::jsonb end);
    end if;
    p := public.pvp_say(p, side, case when tg = 'all' then format('%s: Strike! The whole line goes at once.', nm) when tg = 'me' then format('%s: Strike! And goes again.', nm)
           when who is not null then format('%s: Strike! That was for %s.', nm, p.state -> 'f' -> who ->> 'name') else format('%s: Strike! Everybody who follows them goes at once.', nm) end);
    if tg = 'all' or who is not null then   -- an ally has their own turn: they get one action more in it
      for j in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop
        t := p.state -> 'f' -> j;
        continue when j = i or t ->> 'side' is distinct from side or t ->> 'out' is not null or (who is not null and j <> who) or (t ->> 'company') is not null;
        p := public.pvp_put(p, j, jsonb_build_object('xs', 1) || case when x > 0 and jsonb_typeof(t -> 'cm') = 'object' then jsonb_build_object('cm', (t -> 'cm') || jsonb_build_object('sx', x)) else '{}'::jsonb end);
      end loop;
    end if;
    if tg in ('pet', 'all') and ti is not null then
      for e in select * from jsonb_array_elements(coalesce(f -> 'pets', '[]'::jsonb)) loop
        exit when p.status <> 'active' or p.state -> 'f' -> ti ->> 'out' is not null;
        continue when coalesce((e ->> 'power')::numeric, 0) <= 0;
        p := public.pvp_hit(p, i, ti, (e ->> 'power')::numeric * public.mach_ring(p, f, e) * (1 + x), false, format('%s''s %s %s', nm, e ->> 'name', coalesce(e ->> 'verb', 'strikes')), coalesce(e ->> 'dtype', 'physical'), true);
        p := public.pvp_check_end(p);
      end loop;
    end if;
  elsif o = 'shields' then
    x := public.ct('order_shield') + public.cm_x(cm, 'order:shield');
    for j in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop
      t := p.state -> 'f' -> j;
      continue when t ->> 'side' is distinct from side or t ->> 'out' is not null or (t ->> 'company') is not null or (case when who is not null then j <> who when tg = 'all' then false else j <> i end);
      d := greatest(1, round(public.pvp_aid_max(p, j) * x * (1 + public.pvp_fn(f, 'healpow')) * public.pvp_heal_scale()));
      p := public.pvp_put(p, j, jsonb_build_object('guard', true, 'shield', least(1000000000, public.pvp_fn(t, 'shield') + d)));
    end loop;
    p := public.pvp_say(p, side, format('%s: Shields up!', nm));
  elsif o = 'focus' and ti is not null then
    t := p.state -> 'f' -> ti;
    p := public.pvp_put(p, ti, jsonb_build_object('fo', public.focus_new(cm, t -> 'fo', rd)));
    p := public.pvp_say(p, side, format('%s: Focus! Every hand turns to %s.', nm, t ->> 'name'));
  end if;
  return p;
end $$;
create or replace function public.order_who_p(p public.pvp_fights, i int, o text) returns text language plpgsql immutable set search_path = public as $$
begin
  if o <> 'focus' and public.banner_mine_p(p, i) then return 'all'; end if;
  return case when o = 'strike' and public.pets_ready_p(p.state -> 'f' -> i) then 'pet' else 'me' end;
end $$;
create or replace function public.banner_root_p(p public.pvp_fights, i int, n int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; side text := f ->> 'side'; rd int := (p.state ->> 'round')::int; ba jsonb := p.state -> 'ba' -> (f ->> 'side');
begin
  if p.status <> 'active' then return p; end if;
  if ba is null then
    p.state := p.state || jsonb_build_object('ba', coalesce(p.state -> 'ba', '{}'::jsonb) || jsonb_build_object(side, public.banner_new(f -> 'cm', i::text, rd)));
    return public.pvp_say(p, side, format('%s plants a banner.', f ->> 'name'));
  end if;
  p.state := jsonb_set(p.state, array['ba', side, 't'], to_jsonb((ba ->> 't')::int - n));
  return public.pvp_say(p, side, format('The banner of %s stands firmer.', f ->> 'name'));
end $$;
create or replace function public.void_do_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare t jsonb := case when ti is not null then p.state -> 'f' -> ti end; w numeric := public.ct('void_ring');
begin
  if t is null or p.status <> 'active' or t ->> 'out' is not null then return p; end if;
  if coalesce((case when jsonb_typeof(t -> 'weak') = 'object' then t -> 'weak' ->> 'p' end)::numeric, 0) <= w then p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', w, 't', 1))); end if;
  return public.pvp_say(p, p.state -> 'f' -> i ->> 'side', format('%s: Countermand! %s is not so sure any more.', p.state -> 'f' -> i ->> 'name', t ->> 'name'));
end $$;
create or replace function public.plan_done_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; pl text := cm ->> 'pl'; w numeric := public.plan_worth(cm); v int := public.plan_kinds(pl);
begin
  p := public.pvp_put(p, i, jsonb_build_object('cm', (cm - 'pl' - 'ps') || jsonb_build_object('n', least(5, public.cm_i(cm, 'n') + 1 + public.cm_x(cm, 'plan:command')::int))));
  p := public.pvp_say(p, f ->> 'side', format('%s: all of it went as planned.', f ->> 'name'));
  if right(pl, 1) = 'a' then
    if ti is null or p.state -> 'f' -> ti ->> 'out' is not null then return p; end if;
    p := public.pvp_hit(p, i, ti, public.ct('plan_blow') * w, false, format('The last line of %s''s plan strikes', f ->> 'name'), coalesce(f ->> 'atype', 'physical'));
    return public.pvp_check_end(p);
  elsif right(pl, 1) = 's' then
    p := public.cm_apply_p(p, i, ti, jsonb_build_array(jsonb_build_object('t', 'mana', 'p', public.ct('plan_mana') * w)));
    return public.pvp_put(p, i, jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, greatest(0, value::int - v)) from jsonb_each_text(coalesce(f -> 'cds', '{}'::jsonb))), '{}'::jsonb)));
  end if;
  return public.cm_apply_p(p, i, ti, jsonb_build_array(jsonb_build_object('t', 'shield', 'p', public.ct('plan_cover') * w), jsonb_build_object('t', 'heal', 'p', public.ct('plan_heal') * w)));
end $$;
create or replace function public.order_act_p(p public.pvp_fights, i int, ti int, act text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(cm, 'n'); rd int := (p.state ->> 'round')::int; lvl int := public.pvp_fn(f, 'level')::int; o text; tg text; c int; s public.skills; k int;
begin
  if f ->> 'class' is distinct from 'marshal' or cm is null then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  if p.status <> 'active' then return p; end if;
  if act like 'order:%' then
    o := split_part(substr(act, 7), '@', 1); tg := nullif(substr(act, length('order:' || o) + 2), '');
    if o not in ('strike', 'shields', 'focus') or (tg is not null and tg !~ '^(me|pet|all|a:[0-9a-f-]{36})$') then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if lvl < (case o when 'strike' then 1 when 'shields' then 4 else 8 end) then raise exception 'That order comes at level %', case o when 'shields' then 4 else 8 end using detail = public.err_ev('e_order_level', jsonb_build_array(case o when 'shields' then 4 else 8 end)); end if;
    if coalesce((cm ->> 'og')::int, -1) = rd then raise exception 'You have given an order this turn already' using detail = public.err_ev('e_order_once', '[]'::jsonb); end if;
    if o = 'shields' and (public.banner_mine_p(p, i) or tg in ('pet', 'all')) then tg := case when public.banner_mine_p(p, i) then 'all' else 'me' end; end if;
    tg := coalesce(tg, public.order_who_p(p, i, o));
    if o = 'strike' and tg = 'all' and not public.banner_mine_p(p, i) then raise exception 'Everybody hears you only by your banner' using detail = public.err_ev('e_order_banner', '[]'::jsonb); end if;
    if o = 'strike' and tg = 'pet' and not public.pets_ready_p(f) then raise exception 'There is nobody at your side to hear it' using detail = public.err_ev('e_order_nobody', '[]'::jsonb); end if;
    c := public.order_cost(o, tg);
    if n < c then raise exception 'That order needs % Command', c using detail = public.err_ev('e_order_command', jsonb_build_array(c)); end if;
    if public.rnd() < public.cm_x(cm, 'order:free') then c := 0; end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - c, 'og', rd)));
    return public.order_do_p(p, i, ti, o, tg);
  end if;
  if act like 'plan:%' then
    if f ->> 'role' is distinct from 'tactician' or lvl < 10 then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if act = 'plan:off' then return public.pvp_put(p, i, jsonb_build_object('cm', cm - 'pl' - 'ps')); end if;
    if act !~ '^plan:[asg]{3}$' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    if cm ? 'pl' then raise exception 'There is a plan already' using detail = public.err_ev('e_plan_one', '[]'::jsonb); end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('pl', substr(act, 6), 'ps', 0)));
    return public.pvp_say(p, f ->> 'side', format('%s writes something down and folds the paper.', f ->> 'name'));
  end if;
  select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = substr(act, 7);
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  if s.fx ? 'plant' then
    if p.state -> 'ba' ? (f ->> 'side') then raise exception 'A banner stands here already' using detail = public.err_ev('e_banner_one', '[]'::jsonb); end if;
    if n < 1 then raise exception 'That order needs % Command', 1 using detail = public.err_ev('e_order_command', jsonb_build_array(1)); end if;
    p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - 1)));
    return public.banner_root_p(p, i, 0);
  elsif s.fx ? 'charge' then
    if not public.banner_mine_p(p, i) then raise exception 'You have no banner to charge with' using detail = public.err_ev('e_banner_none', '[]'::jsonb); end if;
    k := public.banner_n(p.state -> 'ba' -> (f ->> 'side'), rd);
    if k < 1 then raise exception 'The banner has only just gone into the ground' using detail = public.err_ev('e_banner_young', '[]'::jsonb); end if;
    if ti is null then raise exception 'Nobody to strike' using detail = public.err_ev('e_nobody_strike', '[]'::jsonb); end if;
    if public.pvp_is_duel(p) then p.state := p.state || jsonb_build_object('dist', least(coalesce((p.state ->> 'dist')::int, 1), greatest(1, public.pvp_fn(f, 'reach')::int))); end if;
    p := public.pvp_hit(p, i, ti, (s.fx ->> 'charge')::numeric * k * (1 + public.cm_x(cm, 'banner:charge')), false, format('%s charges with the banner and hits', f ->> 'name'), coalesce(f ->> 'atype', 'physical'));
    return public.pvp_check_end(public.banner_gone_p(p, i));
  end if;
  c := public.ct('void_cost')::int;
  if n < c then raise exception 'That order needs % Command', c using detail = public.err_ev('e_order_command', jsonb_build_array(c)); end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', cm || jsonb_build_object('n', n - c), 'cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  return public.void_do_p(p, i, ti);
end $$;
/* A Marshal on instinct in the battle for a land. */
create or replace function public.order_instinct_p(p public.pvp_fights, i int, ti int, act text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(cm, 'n'); rd int := (p.state ->> 'round')::int; lvl int := public.pvp_fn(f, 'level')::int; ro text := f ->> 'role';
begin
  if ti is null then return p; end if;
  if ro = 'linebreaker' and lvl >= 10 and n >= 1 and not coalesce(p.state -> 'ba' ? (f ->> 'side'), false) and coalesce((f -> 'cds' ->> 'plant_the_banner')::int, 0) = 0 then
    p := public.order_act_p(p, i, ti, 'skill:plant_the_banner'); n := n - 1;
  elsif ro = 'tactician' and lvl >= 10 and n >= 4 and coalesce((f -> 'cds' ->> 'countermand')::int, 0) = 0 then
    p := public.order_act_p(p, i, ti, 'skill:countermand'); n := n - public.ct('void_cost')::int;
  end if;
  if ro = 'linebreaker' and lvl >= 10 and public.banner_mine_p(p, i) and (public.banner_n(p.state -> 'ba' -> (f ->> 'side'), rd) >= 4 or (public.banner_n(p.state -> 'ba' -> (f ->> 'side'), rd) >= 2 and public.pvp_fn(p.state -> 'f' -> ti, 'hp') < public.pvp_fn(p.state -> 'f' -> ti, 'max') * 0.3)) then
    p := public.order_act_p(p, i, ti, 'skill:charge_with_it');
    if p.status <> 'active' or p.state -> 'f' -> ti ->> 'out' is not null then return p; end if;
  end if;
  if ro = 'tactician' and lvl >= 10 and not cm ? 'pl' then p := public.order_act_p(p, i, ti, case when act like 'skill:%' then 'plan:sas' else 'plan:asa' end); end if;
  if n < 1 or coalesce((cm ->> 'og')::int, -1) = rd then return p; end if;
  if lvl >= 8 and coalesce((p.state -> 'f' -> ti -> 'fo' ->> 't')::int, -1) < rd then return public.order_act_p(p, i, ti, 'order:focus');
  elsif n >= 2 and public.pets_ready_p(f) then return public.order_act_p(p, i, ti, 'order:strike@pet');
  elsif lvl >= 4 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.5 then return public.order_act_p(p, i, ti, 'order:shields'); end if;
  return p;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0353(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0353; end if;
  if to_regprocedure('public.pvp_use_skill_v0353(public.pvp_fights, integer, integer, public.skills)') is null then alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0353; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; cm jsonb := f -> 'cm'; sk public.skills; ti int := public.pvp_target(p, ai, coalesce(p_target, -1)); rd int := (p.state ->> 'round')::int; h0 numeric := public.pvp_fn(f, 'hits'); j jsonb; key text;
begin
  if public.act_free(act) then p := public.order_act_p(p, ai, ti, act);
  elsif p.status <> 'active' or act = 'yield' then return public.pvp_do_v0353(p, ai, act, p_target);
  else
    if f ->> 'class' = 'marshal' and cm is not null then
      if coalesce((f ->> 'ai')::boolean, false) then p := public.order_instinct_p(p, ai, ti, act); if p.status <> 'active' then return p; end if; cm := p.state -> 'f' -> ai -> 'cm'; end if;
      if cm ->> 'k' = 'plan' then
        if act like 'skill:%' then select * into sk from public.pvp_skills((f ->> 'id')::uuid) s where s.id = substr(act, 7); end if;
        j := public.plan_judge(cm, public.plan_letter(act, not public.pvp_is_duel(p) or coalesce((p.state ->> 'dist')::int, 0) <= public.pvp_fn(f, 'reach')), sk, rd);
        cm := j -> 'cm';
        if j ->> 'o' = 'ok' and j ->> 'w' = 'g' and act in ('guard', 'defend') then cm := cm || jsonb_build_object('fs', public.ct('plan_foreseen_ring')); end if;
        p := public.pvp_put(p, ai, jsonb_build_object('cm', cm));
        if j ->> 'o' = 'bad' then p := public.pvp_say(p, f ->> 'side', format('%s tears up a piece of paper.', f ->> 'name'));
        elsif j ->> 'o' = 'ok' then
          if not cm ? 'px' then p := public.cm_apply_p(p, ai, ti, jsonb_build_array(jsonb_build_object('t', 'shield', 'p', public.ct('plan_shield')))); end if;
          if (j ->> 'n')::int = 3 then p := public.plan_done_p(p, ai, ti); if p.status <> 'active' then return p; end if; end if;
        end if;
      end if;
    end if;
    p := public.pvp_do_v0353(p, ai, act, p_target);
    if j ->> 'o' = 'ok' and p.state -> 'f' -> ai -> 'cm' ? 'px' then p := public.pvp_put(p, ai, jsonb_build_object('cm', (p.state -> 'f' -> ai -> 'cm') - 'px')); end if;
    if act = 'retreat' and p.status = 'active' and public.banner_mine_p(p, ai) then
      p := public.pvp_say(public.banner_gone_p(p, ai), 'info', format('%s steps back, and the banner goes down.', f ->> 'name'));
    end if;
  end if;
  if ti is not null and jsonb_typeof(p.state -> 'f' -> ti -> 'fo') = 'object' and public.pvp_fn(p.state -> 'f' -> ai, 'hits') > h0 then
    p := public.pvp_put(p, ti, jsonb_build_object('fo', public.focus_hand(p.state -> 'f' -> ti -> 'fo', ai || ':' || split_part(act, '@', 1), rd)));
  end if;
  return p;
end $$;
create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
begin
  if sk.fx ? 'flag' and p.state ? 'ba' then
    sk.mult := round(sk.mult + (sk.fx ->> 'flag')::numeric * public.banner_n(p.state -> 'ba' -> (p.state -> 'f' -> ai ->> 'side'), (p.state ->> 'round')::int) / greatest(1, sk.hits), 4);
  end if;
  return public.pvp_use_skill_v0353(p, ai, ti, sk);
end $$;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''change'' then p := public.soul_change_p', '    elsif tx = ''crew'' then   /* v0354 */
      if t is not null and t ->> ''out'' is null then p := public.pvp_check_end(public.pvp_hit(p, ai, ti, (x ->> ''m'')::numeric, false, format(''The soldiers of %s run past and hit'', nm), ''physical'', true)); end if;
    elsif tx = ''root'' then p := public.banner_root_p(p, ai, (x ->> ''n'')::int);
    elsif tx = ''void'' then p := public.void_do_p(p, ai, ti);
    elsif tx = ''bid'' then p := public.order_do_p(p, ai, ti, x ->> ''o'', public.order_who_p(p, ai, x ->> ''o''));
    elsif tx = ''change'' then p := public.soul_change_p');
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  mult := mult * public.foe_marked(t, (p.state ->> ''round'')::int);   /* v0350 */', '  mult := mult * public.foe_marked(t, (p.state ->> ''round'')::int);   /* v0350 */
  if p.state ? ''ba'' then mult := mult * public.banner_ring(p, ai, ti); end if;   /* v0354 */');
-- A heavy blow that gets through takes the banner down, unless its bearer was ready for it.
select pg_temp.patch('public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  if not ready or p.status <> ''active'' then return p; end if;', '  if p.state ? ''ba'' and not p_pet and mult >= 1.8 and p.status = ''active'' and not coalesce((t ->> ''guard'')::boolean, false) and public.banner_mine_p(p, ti) and public.pvp_fn(p.state -> ''f'' -> ti, ''hp'') < public.pvp_fn(t, ''hp'') then   /* v0354 */
    p := public.pvp_say(public.banner_gone_p(p, ti), ''info'', format(''The blow takes the banner of %s down with it.'', t ->> ''name''));
  end if;
  if not ready or p.status <> ''active'' then return p; end if;');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    p := public.pvp_put(p, i, jsonb_build_object(''guard'', false,', '    if f -> ''cm'' ? ''fs'' then p := public.pvp_put(p, i, jsonb_build_object(''cm'', (f -> ''cm'') - ''fs'')); end if;   /* v0354 */
    p := public.pvp_put(p, i, jsonb_build_object(''guard'', false,');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    p.state := p.state || jsonb_build_object(''actor'', i);', '    if coalesce((f ->> ''xs'')::int, 0) > 0 then p := public.pvp_put(p, i, jsonb_build_object(''swings'', sw + 1, ''swings_total'', sw + 1, ''xs'', 0)); end if;   /* v0354: somebody shouted Strike! */
    p.state := p.state || jsonb_build_object(''actor'', i);');
select pg_temp.patch('public.pvp_turn_over(public.pvp_fights, integer)', '  if p.status = ''active'' and p.state -> ''f'' -> i -> ''web''', '  if p.state -> ''f'' -> i -> ''cm'' ? ''sx'' then p := public.pvp_put(p, i, jsonb_build_object(''cm'', (p.state -> ''f'' -> i -> ''cm'') - ''sx'')); end if;   /* v0354 */
  if p.status = ''active'' and p.state -> ''f'' -> i -> ''web''');
select pg_temp.patch('public.pvp_act(bigint, text, integer)', 'and p_action <> ''swap'' /* v0353 */', 'and p_action <> ''swap'' /* v0353 */ and not public.act_free(p_action) /* v0354 */');
-- A rival sees that there is a plan and how far it has got, not what it says.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''cm'', e.f -> ''cm'',', '''cm'', case when e.f -> ''cm'' ? ''pl'' and e.f ->> ''id'' <> cid::text then (e.f -> ''cm'') || ''{"pl": "???"}'' else e.f -> ''cm'' end /* v0354 */, ''fo'', e.f -> ''fo'',');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''me'', mine,', '''me'', mine, ''ba'', p.state -> ''ba'' /* v0354 */,');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ? ''oh'' then', '       + case when f -> ''cm'' ->> ''c'' = ''marshal'' then case when s.scope = ''kit'' then -500 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0354 */
       + case when f -> ''cm'' ? ''oh'' then');
-- ---- Ukrainian (written by scripts/l10n0264/gen.mjs) ----
-- Interface, patch notes and journal lines (201)
with t(k, uk, src) as (values
  ('Command', 'Авторитет', 'Command'),
  ('You gain 1 Command every turn, 5 at most, and start a fight with 2. An order costs Command and no turn, and you can give one order a turn.', 'Щоходу ви отримуєте 1 Авторитету, щонайбільше 5, а бій починаєте з 2. Наказ коштує Авторитету, але не забирає ходу. За хід можна віддати один наказ.', 'You gain 1 Command every turn, 5 at most, and start a fight with 2. An order costs Command and no turn, and you can give one order a turn.'),
  ('Strike!', 'Бий!', 'Strike!'),
  ('somebody acts once more: you for 3, your companion or a hero of your party for 2. By your own banner everybody hears it, for 4.', 'хтось діє ще раз: ви за 3, ваш супутник або герой вашого загону за 2. Біля вашого стяга наказ чують усі, за 4.', 'somebody acts once more: you for 3, your companion or a hero of your party for 2. By your own banner everybody hears it, for 4.'),
  ('Shields up!', 'Щити вгору!', 'Shields up!'),
  ('(level 4) guards you this turn and gives a shield.', '(рівень 4) захищає вас цього ходу й дає щит.', '(level 4) guards you this turn and gives a shield.'),
  ('Focus!', 'На ціль!', 'Focus!'),
  ('(level 8) turns every hand to one foe, for this turn and the next two: each new hand that strikes it, yours, a companion''s or a friend''s, makes all blows on it stronger, 5 hands at most.', '(рівень 8) спрямовує всі руки на одного ворога, на цей хід і два наступні: кожна нова рука, що по ньому влучає, ваша, супутника чи друга, робить усі удари по ньому сильнішими, щонайбільше 5 рук.', '(level 8) turns every hand to one foe, for this turn and the next two: each new hand that strikes it, yours, a companion''s or a friend''s, makes all blows on it stronger, 5 hands at most.'),
  ('The banner', 'Стяг', 'The banner'),
  ('Your side fights better by it, and better with every turn it stands: +4% damage and −3% damage taken for each, 5 turns at most.', 'Біля нього ваші б''ються краще, і то що довше він стоїть: +4% шкоди й −3% отриманої шкоди за кожен хід, щонайбільше за 5.', 'Your side fights better by it, and better with every turn it stands: +4% damage and −3% damage taken for each, 5 turns at most.'),
  ('It stands where you stand. It falls when you fall back, and when an announced blow wounds you and you have not guarded. It does not fall when a foe of a pack dies.', 'Він стоїть там, де стоїте ви. Падає, коли ви відступаєте і коли оголошений удар ранить вас без захисту. Коли гине один із зграї, стяг лишається.', 'It stands where you stand. It falls when you fall back, and when an announced blow wounds you and you have not guarded. It does not fall when a foe of a pack dies.'),
  ('Charge!', 'В атаку!', 'Charge!'),
  ('pulls it out and runs with it: the longer it stood, the harder the blow. You can plant another 3 turns later.', 'ви висмикуєте стяг і біжите з ним: що довше він простояв, то сильніший удар. Новий можна поставити за 3 ходи.', 'pulls it out and runs with it: the longer it stood, the harder the blow. You can plant another 3 turns later.'),
  ('The plan', 'План', 'The plan'),
  ('Three steps, one for each turn: Attack, a skill, or Defend. The first thing you do in a turn is the step. Items, Skip and Fall back do not count, and the plan waits.', 'Три кроки, по одному на хід: атака, вміння або захист. Крок: це перше, що ви робите за хід. Предмети, пропуск і відступ не рахуються, план чекає.', 'Three steps, one for each turn: Attack, a skill, or Defend. The first thing you do in a turn is the step. Items, Skip and Fall back do not count, and the plan waits.'),
  ('A step that comes true hits 20% harder, or gives a shield of 6% of your max HP. When all three have come true, the last one decides how it ends: a blow, mana and quicker skills, or a wall. Two or three different steps are worth far more than the same one three times.', 'Крок, що справдився, б''є на 20% дужче або дає щит у 6% ваших макс. ОЗ. Коли справдилися всі три, останній вирішує, чим усе скінчиться: ударом, маною та швидшими вміннями чи стіною. Два або три різні кроки варті значно більше, ніж той самий тричі.', 'A step that comes true hits 20% harder, or gives a shield of 6% of your max HP. When all three have come true, the last one decides how it ends: a blow, mana and quicker skills, or a wall. Two or three different steps are worth far more than the same one three times.'),
  ('Do something else, and the plan is torn up. It costs nothing but the plan. A Defend that was planned for the turn of an announced blow is the best step there is: the blow is weaker still, the foe loses its footing, and you gain 2 Command.', 'Зробите щось інше, і план порвано. Це коштує лише самого плану. Найкращий крок: захист, запланований на хід оголошеного удару. Удар ще слабший, ворог отримує стан «Втрата рівноваги», а ви 2 Авторитету.', 'Do something else, and the plan is torn up. It costs nothing but the plan. A Defend that was planned for the turn of an announced blow is the best step there is: the blow is weaker still, the foe loses its footing, and you gain 2 Command.'),
  ('Me', 'Я', 'Me'),
  ('Everybody', 'Усі', 'Everybody'),
  ('one order a turn', 'один наказ за хід', 'one order a turn'),
  ('needs {0} Command', 'потрібно Авторитету: {0}', 'needs {0} Command'),
  ('nobody hears it', 'ніхто не почує', 'nobody hears it'),
  ('you act once more', 'ви дієте ще раз', 'you act once more'),
  ('strikes at once, once more', 'одразу б''є ще раз', 'strikes at once, once more'),
  ('everybody acts once more', 'усі діють ще раз', 'everybody acts once more'),
  ('one more action', 'ще одна дія', 'one more action'),
  ('everybody guards, and a shield of {0}% HP', 'захист і щит у {0}% ОЗ для всіх', 'everybody guards, and a shield of {0}% HP'),
  ('you guard, and a shield of {0}% HP', 'захист і щит у {0}% ОЗ', 'you guard, and a shield of {0}% HP'),
  ('{0} on it: +{1}%', '{0} на ньому: +{1}%', '{0} on it: +{1}%'),
  ('every new hand on the foe: +{0}%', 'кожна нова рука на ворогові: +{0}%', 'every new hand on the foe: +{0}%'),
  ('a banner stands already', 'стяг уже стоїть', 'a banner stands already'),
  ('no banner of yours', 'вашого стяга немає', 'no banner of yours'),
  ('from the next turn', 'з наступного ходу', 'from the next turn'),
  ('+{0} Command', '+{0} Авторитету', '+{0} Command'),
  ('+{0}% mana, and every skill ready {1} sooner', '+{0}% мани, а всі вміння готові раніше на {1}', '+{0}% mana, and every skill ready {1} sooner'),
  ('a shield of {0}% HP and +{1}% HP', 'щит у {0}% ОЗ і +{1}% ОЗ', 'a shield of {0}% HP and +{1}% HP'),
  ('This turn went as planned. Next turn: {0}.', 'Цей хід удався за планом. Наступний: {0}.', 'This turn went as planned. Next turn: {0}.'),
  ('Now Defend. You saw it coming: {0}% of the blow is gone, and you gain 2 Command.', 'Зараз захист. Ви це передбачили: удар слабший на {0}%, і ви отримаєте 2 Авторитету.', 'Now Defend. You saw it coming: {0}% of the blow is gone, and you gain 2 Command.'),
  ('Now Defend: a shield of 6% HP.', 'Зараз захист: щит у 6% ОЗ.', 'Now Defend: a shield of 6% HP.'),
  ('Now Attack: +{0}% damage.', 'Зараз атака: +{0}% шкоди.', 'Now Attack: +{0}% damage.'),
  ('Now a skill: +{0}% damage.', 'Зараз уміння: +{0}% шкоди.', 'Now a skill: +{0}% damage.'),
  ('{0} Command', 'Авторитет: {0}', '{0} Command'),
  ('Command {0} of {1}', 'Авторитет: {0} з {1}', 'Command {0} of {1}'),
  ('Your order for this turn is given.', 'Наказ на цей хід уже віддано.', 'Your order for this turn is given.'),
  ('One order a turn, and it takes no turn.', 'Один наказ за хід, і самого ходу він не забирає.', 'One order a turn, and it takes no turn.'),
  ('{0}% of them cost nothing.', '{0}% наказів нічого не коштують.', '{0}% of them cost nothing.'),
  ('Who strikes', 'Хто б''є', 'Who strikes'),
  ('Strike! is for', '«Бий!» чує', 'Strike! is for'),
  ('Key {0}. Takes no turn.', 'Клавіша {0}. Не забирає ходу.', 'Key {0}. Takes no turn.'),
  ('A banner stands here: turn {0}', 'Тут стоїть стяг: хід {0}', 'A banner stands here: turn {0}'),
  ('No banner', 'Без стяга', 'No banner'),
  ('The banner stands', 'Стяг стоїть', 'The banner stands'),
  ('No banner yet', 'Стяга ще немає', 'No banner yet'),
  ('+{0}% damage, −{1}% damage taken', '+{0}% шкоди, −{1}% отриманої шкоди', '+{0}% damage, −{1}% damage taken'),
  ('more every turn', 'щоходу більше', 'more every turn'),
  ('It has only just gone into the ground. It helps from the next turn.', 'Його щойно встромили в землю. Допомагатиме з наступного ходу.', 'It has only just gone into the ground. It helps from the next turn.'),
  ('Plant one, and stay where you are.', 'Поставте його й тримайтеся місця.', 'Plant one, and stay where you are.'),
  ('Guard yourself: the blow that is coming would take it down.', 'Захистіться: удар, що насувається, звалить стяг.', 'Guard yourself: the blow that is coming would take it down.'),
  ('{0}% of attack', '{0}% атаки', '{0}% of attack'),
  ('Your plan', 'Ваш план', 'Your plan'),
  ('Another step', 'Інший крок', 'Another step'),
  ('The plan, step {0} of 3', 'План, крок {0} з 3', 'The plan, step {0} of 3'),
  ('Write a plan', 'Напишіть план', 'Write a plan'),
  ('Tap a step to change it.', 'Натисніть на крок, щоб змінити його.', 'Tap a step to change it.'),
  ('At the end: {0}', 'Наприкінці: {0}', 'At the end: {0}'),
  ('Tear it up', 'Порвати', 'Tear it up'),
  ('and write another', 'і написати інший', 'and write another'),
  ('Write it down', 'Записати', 'Write it down'),
  ('three different steps', 'три різні кроки', 'three different steps'),
  ('two different steps', 'два різні кроки', 'two different steps'),
  ('always the same', 'завжди те саме', 'always the same'),
  ('they hit softer for a turn', 'суперник хід б''є слабше', 'they hit softer for a turn'),
  ('it drops its move', 'ворог забуде прийом', 'it drops its move'),
  ('hand|hands', 'рука|руки|рук|руки', 'hand|hands'),
  ('Every new hand that strikes it makes all blows on it stronger, 5 hands at most', 'Кожна нова рука, що по ньому влучає, робить усі удари по ньому сильнішими, щонайбільше 5 рук', 'Every new hand that strikes it makes all blows on it stronger, 5 hands at most'),
  ('A banner stands here. It is worth more every turn, 5 turns at most.', 'Тут стоїть стяг. Щоходу він дає більше, щонайбільше 5 ходів.', 'A banner stands here. It is worth more every turn, 5 turns at most.'),
  ('Everybody with you', 'Усі ваші', 'Everybody with you'),
  ('+{0}% of attack from the Command you hold', '+{0}% атаки від Авторитету, який ви маєте', '+{0}% of attack from the Command you hold'),
  ('+{0}% of attack from the banner', '+{0}% атаки від стяга', '+{0}% of attack from the banner'),
  ('Focus: {0}', 'На ціль: {0}', 'Focus: {0}'),
  ('Banner of {0}', 'Стяг, {0}', 'Banner of {0}'),
  ('Banner', 'Стяг', 'Banner'),
  ('🚩 Orders, the banner and the plan', '🚩 Накази, стяг і план', '🚩 Orders, the banner and the plan'),
  ('<strong>Command.</strong> A Marshal starts a fight with 2 Command and gains 1 every turn, 5 at most. Some skills bring more. In a fight you see it as five pennants.', '<strong>Авторитет.</strong> Маршал починає бій з 2 Авторитету й отримує 1 щоходу, щонайбільше 5. Деякі вміння дають ще. У бою його видно як п''ять прапорців.', '<strong>Command.</strong> A Marshal starts a fight with 2 Command and gains 1 every turn, 5 at most. Some skills bring more. In a fight you see it as five pennants.'),
  ('<strong>Orders</strong> cost Command and no turn. You can give one a turn, before or after what you do yourself.', '<strong>Накази</strong> коштують Авторитету, а ходу не забирають. За хід можна віддати один, до власної дії або після неї.', '<strong>Orders</strong> cost Command and no turn. You can give one a turn, before or after what you do yourself.'),
  ('<strong>Strike!</strong> (key C) somebody acts once more. For you it costs 3, for your companion or for one hero of your party 2. A companion strikes at once, together with everything you have called. A hero gets one more action in this turn.', '<strong>Бий!</strong> (клавіша C) Хтось діє ще раз. Для вас це коштує 3, для супутника чи одного героя вашого загону 2. Супутник б''є одразу, разом з усіма, кого ви прикликали. Герой отримує ще одну дію цього ходу.', '<strong>Strike!</strong> (key C) somebody acts once more. For you it costs 3, for your companion or for one hero of your party 2. A companion strikes at once, together with everything you have called. A hero gets one more action in this turn.'),
  ('<strong>Shields up!</strong> (key X, level 4, 1 Command) you guard this turn, and still act, and get a shield of 5% of your max HP.', '<strong>Щити вгору!</strong> (клавіша X, рівень 4, 1 Авторитету) Цього ходу ви захищаєтеся, але все одно дієте, і отримуєте щит у 5% ваших макс. ОЗ.', '<strong>Shields up!</strong> (key X, level 4, 1 Command) you guard this turn, and still act, and get a shield of 5% of your max HP.'),
  ('<strong>Focus!</strong> (key F, level 8, 1 Command) points at the foe in front, for this turn and the next two. Every new hand that strikes it, yours, a companion''s, a friend''s, and every different skill of yours, makes all blows on it 8% stronger, 5 hands at most. Give the order again before it ends, and the hands stay.', '<strong>На ціль!</strong> (клавіша F, рівень 8, 1 Авторитету) показує на ворога перед вами, на цей хід і два наступні. Кожна нова рука, що по ньому влучає, ваша, супутника чи друга, а також кожне інше ваше вміння робить усі удари по ньому на 8% сильнішими, щонайбільше 5 рук. Віддайте наказ знову, доки він діє, і руки залишаться.', '<strong>Focus!</strong> (key F, level 8, 1 Command) points at the foe in front, for this turn and the next two. Every new hand that strikes it, yours, a companion''s, a friend''s, and every different skill of yours, makes all blows on it 8% stronger, 5 hands at most. Give the order again before it ends, and the hands stay.'),
  ('<strong>Linebreaker: the banner.</strong> Plant the Banner (key V, level 10) costs 1 Command and no turn. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less. By your own banner everybody hears you: Strike! for the whole party and its companions costs 4, and Shields up! guards all of you for the same 1.', '<strong>Проривник: стяг.</strong> Поставити стяг (клавіша V, рівень 10) коштує 1 Авторитету й не забирає ходу. За кожен хід, який він простояв, щонайбільше 5, ви й ваш загін завдаєте на 4% більше шкоди й отримуєте на 3% менше. Біля власного стяга вас чують усі: «Бий!» для всього загону з супутниками коштує 4, а «Щити вгору!» захищає всіх за той самий 1.', '<strong>Linebreaker: the banner.</strong> Plant the Banner (key V, level 10) costs 1 Command and no turn. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less. By your own banner everybody hears you: Strike! for the whole party and its companions costs 4, and Shields up! guards all of you for the same 1.'),
  ('<strong>The banner falls</strong> when you fall back, and when an announced blow wounds you while you are not defending. It stays when a foe of a pack dies and the next one steps up. Another one can be planted 3 turns later.', '<strong>Стяг падає</strong>, коли ви відступаєте і коли оголошений удар ранить вас без захисту. Коли гине один із зграї й виходить наступний, стяг лишається. Новий можна поставити за 3 ходи.', '<strong>The banner falls</strong> when you fall back, and when an announced blow wounds you while you are not defending. It stays when a foe of a pack dies and the next one steps up. Another one can be planted 3 turns later.'),
  ('<strong>Charge!</strong> (key V again) takes it up and runs with it: 40% of your attack for every turn it has stood, 200% at most. It takes no turn, and it carries you to the foe.', '<strong>В атаку!</strong> (знову клавіша V) Ви забираєте стяг і біжите з ним: 40% вашої атаки за кожен хід, який він простояв, щонайбільше 200%. Це не забирає ходу й доносить вас до ворога.', '<strong>Charge!</strong> (key V again) takes it up and runs with it: 40% of your attack for every turn it has stood, 200% at most. It takes no turn, and it carries you to the foe.'),
  ('<strong>Tactician: the plan.</strong> From level 10 you can write down three steps, one for each turn: Attack, a skill or Defend. It takes no turn. The first thing you do in a turn is the step; items, Skip and Fall back do not count, and the plan waits. A green flag marks the buttons that keep to it.', '<strong>Тактик: план.</strong> З 10 рівня можна записати три кроки, по одному на хід: атака, вміння або захист. Ходу це не забирає. Крок: це перше, що ви робите за хід; предмети, пропуск і відступ не рахуються, план чекає. Зелений прапорець позначає кнопки, які тримаються плану.', '<strong>Tactician: the plan.</strong> From level 10 you can write down three steps, one for each turn: Attack, a skill or Defend. It takes no turn. The first thing you do in a turn is the step; items, Skip and Fall back do not count, and the plan waits. A green flag marks the buttons that keep to it.'),
  ('A step that comes true', 'Крок, що справдився,', 'A step that comes true'),
  ('hits 20% harder, or gives a shield of 6% of your max HP. After the third one the plan ends the way its last step says, and you gain 1 Command:', 'б''є на 20% дужче або дає щит у 6% ваших макс. ОЗ. Після третього план закінчується так, як велить останній крок, і ви отримуєте 1 Авторитету:', 'hits 20% harder, or gives a shield of 6% of your max HP. After the third one the plan ends the way its last step says, and you gain 1 Command:'),
  ('Last step', 'Останній крок', 'Last step'),
  ('two', 'два', 'two'),
  ('Attack: a blow', 'Атака: удар', 'Attack: a blow'),
  ('150% of attack', '150% атаки', '150% of attack'),
  ('Skill: mana, and every skill ready sooner', 'Уміння: мана, і всі вміння готові раніше', 'Skill: mana, and every skill ready sooner'),
  ('12%, 3 turns', '12%, на 3 ходи', '12%, 3 turns'),
  ('8%, 2 turns', '8%, на 2 ходи', '8%, 2 turns'),
  ('5%, 1 turn', '5%, на 1 хід', '5%, 1 turn'),
  ('Defend: a shield, and health', 'Захист: щит і здоров''я', 'Defend: a shield, and health'),
  ('18% and 9% of max HP', '18% і 9% макс. ОЗ', '18% and 9% of max HP'),
  ('12% and 6%', '12% і 6%', '12% and 6%'),
  ('7% and 4%', '7% і 4%', '7% and 4%'),
  ('<strong>Seen coming.</strong> A Defend that you planned for the turn of an announced blow is the best step there is: 60% of what is left of the blow is gone, the foe loses its footing (a combo state), and you gain 2 Command. The foe tells you when its next special attack comes, so count.', '<strong>Передбачено.</strong> Захист, запланований на хід оголошеного удару, найкращий із кроків: від решти удару зникає ще 60%, ворог отримує стан «Втрата рівноваги» (він відкриває комбо), а ви 2 Авторитету. Видно, за скільки ходів буде наступна особлива атака, тож рахуйте.', '<strong>Seen coming.</strong> A Defend that you planned for the turn of an announced blow is the best step there is: 60% of what is left of the blow is gone, the foe loses its footing (a combo state), and you gain 2 Command. The foe tells you when its next special attack comes, so count.'),
  ('<strong>A torn plan</strong> costs nothing but the plan. You can write another one at once.', '<strong>Порваний план</strong> коштує лише самого плану. Новий можна написати одразу.', '<strong>A torn plan</strong> costs nothing but the plan. You can write another one at once.'),
  ('<strong>Countermand</strong> (key V, level 10) costs 3 Command and no turn: the foe forgets the move it has announced, and does not strike this turn. In the ring your rival hits 40% softer in the next turn.', '<strong>Відставити!</strong> (клавіша V, рівень 10) коштує 3 Авторитету й не забирає ходу: ворог забуває прийом, який оголосив, і цього ходу не б''є. На арені суперник наступного ходу б''є на 40% слабше.', '<strong>Countermand</strong> (key V, level 10) costs 3 Command and no turn: the foe forgets the move it has announced, and does not strike this turn. In the ring your rival hits 40% softer in the next turn.'),
  ('<strong>In the ring</strong> every side has a banner of its own. Your rival sees that you have a plan and how far it has got, but not what it says.', '<strong>На арені</strong> кожна сторона має свій стяг. Суперник бачить, що у вас є план і скільки кроків уже зроблено, але не бачить, що в ньому написано.', '<strong>In the ring</strong> every side has a banner of its own. Your rival sees that you have a plan and how far it has got, but not what it says.'),
  ('<strong>Auto-Battle</strong> plants the banner early and charges when it finishes the foe. It writes a Defend where the announced blows fall, and gives Strike! to whoever hits hardest for the price.', '<strong>Автобій</strong> ставить стяг на початку й іде в атаку, коли це доб''є ворога. Захист він записує на ходи оголошених ударів, а «Бий!» віддає тому, хто за таку ціну б''є найсильніше.', '<strong>Auto-Battle</strong> plants the banner early and charges when it finishes the foe. It writes a Defend where the announced blows fall, and gives Strike! to whoever hits hardest for the price.'),
  ('<strong>Banner spear and plumed helm.</strong> The banner spear is the Marshal''s: two-handed, a long spear with a flag under the point. It hits with Strength. Reach 2, +2% dodge, 5% slower than most, and it strikes a foe that steps in for half a blow. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The helm is heavy headgear with Strength and Spirit, in all ten tiers.', '<strong>Спис зі стягом і шолом із пером.</strong> Спис зі стягом належить Маршалам: дворучний, довгий, із прапором під вістрям. Б''є Силою. Дальність 2, +2% ухилення, на 5% повільніший за інші, а ворога, що підступає, зустрічає на половину удару. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Шолом належить до важких головних уборів, дає Силу й Дух і має всі десять ступенів.', '<strong>Banner spear and plumed helm.</strong> The banner spear is the Marshal''s: two-handed, a long spear with a flag under the point. It hits with Strength. Reach 2, +2% dodge, 5% slower than most, and it strikes a foe that steps in for half a blow. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The helm is heavy headgear with Strength and Spirit, in all ten tiers.'),
  ('<strong>Marshal:</strong> Strength for everything, then Vitality, and Spirit where your armor brings it. Hire a companion as soon as you can: it hears Strike! for less than you do. A Linebreaker plants the banner in the first turn, defends when a heavy blow is announced, and charges to finish. A Tactician counts the turns to the next special attack and writes the Defend there.', '<strong>Маршал:</strong> Сила для всього, далі Живучість, а Дух там, де його дає броня. Найміть супутника якнайшвидше: «Бий!» для нього дешевше, ніж для вас. Проривник ставить стяг першого ж ходу, захищається, коли оголошено важкий удар, і йде в атаку, щоб добити. Тактик рахує ходи до наступної особливої атаки й записує туди захист.', '<strong>Marshal:</strong> Strength for everything, then Vitality, and Spirit where your armor brings it. Hire a companion as soon as you can: it hears Strike! for less than you do. A Linebreaker plants the banner in the first turn, defends when a heavy blow is announced, and charges to finish. A Tactician counts the turns to the next special attack and writes the Defend there.'),
  ('Two-handed swords, vowblades, twinblades, banner spears, mauls and warpicks; short spears and quarterstaves; scythes and totems', 'Дворучні мечі, мечі клятви, двоклинки, списи зі стягом, кувалди й бойові кирки; короткі списи й бойові палиці; коси й тотеми', 'Two-handed swords, vowblades, twinblades, banner spears, mauls and warpicks; short spears and quarterstaves; scythes and totems'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2) and banner spears (two-handed, Strength, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2) і списи зі стягом (дворучні, Сила, дальність 2). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2) and banner spears (two-handed, Strength, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades and banner spears too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки й списи зі стягом), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades and banner spears too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades and banner spears, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки й списи зі стягом, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades and banner spears, heavy and medium armor, every shield (spiked ones too).'),
  ('The next step of your plan', 'Наступний крок вашого плану', 'The next step of your plan'),
  ('Their whole side fights better by it, and better every turn. It falls when its bearer steps back, or when a heavy blow gets through', 'Уся їхня сторона б''ється біля нього краще, і щоходу дедалі краще. Він падає, коли той, хто його несе, відступає або пропускає важкий удар', 'Their whole side fights better by it, and better every turn. It falls when its bearer steps back, or when a heavy blow gets through'),
  ('Every new hand that strikes makes all blows on them stronger, 5 hands at most', 'Кожна нова рука, що влучає, робить усі удари по цій цілі сильнішими, щонайбільше 5 рук', 'Every new hand that strikes makes all blows on them stronger, 5 hands at most'),
  ('banner: +{0}% damage, −{1}% taken', 'стяг: +{0}% шкоди, −{1}% отриманої', 'banner: +{0}% damage, −{1}% taken'),
  ('banner, from the next turn', 'стяг, з наступного ходу', 'banner, from the next turn'),
  ('Focus', 'На ціль', 'Focus'),
  ('Attack with swords, axes, maces, hammers, polearms and banner spears. Some armor, armor piercing and shield block.', 'Атака мечами, сокирами, булавами, молотами, древковою зброєю та списами зі стягом. Трохи броні, пробивання броні й блок щитом.', 'Attack with swords, axes, maces, hammers, polearms and banner spears. Some armor, armor piercing and shield block.'),
  ('Warden, Marshal', 'Вартовий, Маршал', 'Warden, Marshal'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades and banner spears. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки й списи зі стягом. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades and banner spears. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Agatha Bellows', 'Агата Гучна', 'Agatha Bellows'),
  ('You hear her before you see her, and you see the geese before that. She has never raised her voice. She says it lives up there.', 'Її чути раніше, ніж видно, а гусей видно ще раніше. Голосу вона ніколи не підвищувала. Каже, він там, нагорі, й живе.', 'You hear her before you see her, and you see the geese before that. She has never raised her voice. She says it lives up there.'),
  ('Banner spears; heavy armor, the plumed helm', 'Списи зі стягом; важка броня, шолом із пером', 'Banner spears; heavy armor, the plumed helm'),
  ('+14, +4 a level', '+14, +4 за рівень', '+14, +4 a level'),
  ('Plant a banner. Everybody by it fights better, and better every turn. Then pull it out and charge.', 'Поставте стяг. Усі біля нього б''ються краще, і щоходу дедалі краще. А тоді висмикніть його й ідіть в атаку.', 'Plant a banner. Everybody by it fights better, and better every turn. Then pull it out and charge.'),
  ('Plant the Banner (level 10) costs 1 Command and no turn. For every turn the banner has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and by it an order reaches everybody: Strike! for 4 Command, Shields up! for 1. It falls when you fall back, and when an announced blow wounds you while you are not defending. Charge! takes it up again: 40% of your attack for every turn it has stood, and no turn spent. You can plant another 3 turns later.', 'Поставити стяг (рівень 10) коштує 1 Авторитету й не забирає ходу. За кожен хід, який стяг простояв, щонайбільше 5, ви й ваш загін завдаєте на 4% більше шкоди й отримуєте на 3% менше, а накази біля нього чують усі: «Бий!» за 4 Авторитету, «Щити вгору!» за 1. Він падає, коли ви відступаєте і коли оголошений удар ранить вас без захисту. «В атаку!» забирає його знову: 40% вашої атаки за кожен хід, який він простояв, і без витрати ходу. Новий можна поставити за 3 ходи.', 'Plant the Banner (level 10) costs 1 Command and no turn. For every turn the banner has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and by it an order reaches everybody: Strike! for 4 Command, Shields up! for 1. It falls when you fall back, and when an announced blow wounds you while you are not defending. Charge! takes it up again: 40% of your attack for every turn it has stood, and no turn spent. You can plant another 3 turns later.'),
  ('Write down three turns. Every step that comes true pays, and the last one pays most.', 'Запишіть три ходи наперед. Кожен крок, що справдився, дає своє, а останній найбільше.', 'Write down three turns. Every step that comes true pays, and the last one pays most.'),
  ('A plan (level 10) is three steps, one for each turn: Attack, a skill or Defend. The first thing you do in a turn is the step. When it comes true, it hits 20% harder, or a Defend gives a shield of 6% of your max HP. After the third step the plan ends the way its last step says: a blow of up to 150% of your attack, mana and quicker skills, or a shield and health; three different steps are worth two and a half times as much as the same one three times. You gain 1 Command. A Defend that was planned for the turn of an announced blow takes 60% off what is left of it, the foe loses its footing, and you gain 2 Command. Do something else, and the plan is torn up. Countermand (3 Command, no turn) makes the foe forget what it was about to do.', 'План (рівень 10): це три кроки, по одному на хід: атака, вміння або захист. Крок: це перше, що ви робите за хід. Коли він справджується, то б''є на 20% дужче, а захист дає щит у 6% ваших макс. ОЗ. Після третього кроку план закінчується так, як велить останній: ударом до 150% вашої атаки, маною та швидшими вміннями чи щитом і здоров''ям; три різні кроки варті у два з половиною раза більше, ніж той самий тричі. Ви отримуєте 1 Авторитету. Захист, запланований на хід оголошеного удару, знімає ще 60% від решти, ворог отримує стан «Втрата рівноваги», а ви 2 Авторитету. Зробите щось інше, і план порвано. «Відставити!» (3 Авторитету, без витрати ходу) змушує ворога забути, що він збирався робити.', 'A plan (level 10) is three steps, one for each turn: Attack, a skill or Defend. The first thing you do in a turn is the step. When it comes true, it hits 20% harder, or a Defend gives a shield of 6% of your max HP. After the third step the plan ends the way its last step says: a blow of up to 150% of your attack, mana and quicker skills, or a shield and health; three different steps are worth two and a half times as much as the same one three times. You gain 1 Command. A Defend that was planned for the turn of an announced blow takes 60% off what is left of it, the foe loses its footing, and you gain 2 Command. Do something else, and the plan is torn up. Countermand (3 Command, no turn) makes the foe forget what it was about to do.'),
  ('Command {0}/5', 'Авторитет {0}/5', 'Command {0}/5'),
  ('a plan · {0}/3', 'план · {0}/3', 'a plan · {0}/3'),
  ('Three steps on paper. When all three have come true, something happens', 'Три кроки на папері. Коли справдяться всі три, щось станеться', 'Three steps on paper. When all three have come true, something happens'),
  ('Shout an order between two blows: act once more, guard, or turn every hand to one foe.', 'Викрикніть наказ між двома ударами: подіяти ще раз, захиститися чи спрямувати всі руки на одного ворога.', 'Shout an order between two blows: act once more, guard, or turn every hand to one foe.'),
  ('You start a fight with 2 Command and gain 1 every turn, 5 at most. Once a turn you can give an order; it takes no turn. Strike! makes somebody act once more: you for 3 Command, your companion or a hero of your party for 2. Shields up! (level 4) costs 1: you guard this turn and get a shield of 5% of your max HP. Focus! (level 8) costs 1: this turn and the next two, every new hand that strikes this foe, yours, a companion''s or a friend''s, makes all blows on it 8% stronger, 5 hands at most.', 'Ви починаєте бій з 2 Авторитету й отримуєте 1 щоходу, щонайбільше 5. Раз на хід можна віддати наказ, і ходу він не забирає. Після «Бий!» хтось діє ще раз: ви за 3 Авторитету, ваш супутник або герой вашого загону за 2. «Щити вгору!» (рівень 4) коштує 1: цього ходу ви захищаєтеся й отримуєте щит у 5% ваших макс. ОЗ. «На ціль!» (рівень 8) коштує 1: цього ходу й двох наступних кожна нова рука, що влучає по цьому ворогові, ваша, супутника чи друга, робить усі удари по ньому на 8% сильнішими, щонайбільше 5 рук.', 'You start a fight with 2 Command and gain 1 every turn, 5 at most. Once a turn you can give an order; it takes no turn. Strike! makes somebody act once more: you for 3 Command, your companion or a hero of your party for 2. Shields up! (level 4) costs 1: you guard this turn and get a shield of 5% of your max HP. Focus! (level 8) costs 1: this turn and the next two, every new hand that strikes this foe, yours, a companion''s or a friend''s, makes all blows on it 8% stronger, 5 hands at most.'),
  ('the Marshal trainer', 'наставника Маршалів', 'the Marshal trainer'),
  ('The Marshal', 'Маршал', 'The Marshal'),
  ('A thirteenth class: the Marshal. It fights with Strength and a banner spear, in heavy armor, and it tells everybody else when. Its trainer, Agatha Bellows, waits in the Class Masters district with nine geese, and in every city that has class trainers.', 'Тринадцятий клас: Маршал. Б''ється Силою і списом зі стягом, у важкій броні, а ще каже всім іншим, коли бити. Наставниця, Агата Гучна, чекає з дев''ятьма гусьми у кварталі майстрів класів і в кожному місті, де є наставники класів.', 'A thirteenth class: the Marshal. It fights with Strength and a banner spear, in heavy armor, and it tells everybody else when. Its trainer, Agatha Bellows, waits in the Class Masters district with nine geese, and in every city that has class trainers.'),
  ('Command: you gain one every turn and spend it on orders. An order takes no turn. Strike! makes somebody act once more: you, your companion, or a hero of your party. Shields up! guards you while you still act. Focus! turns every hand to one foe, and each new hand makes all blows on it stronger.', 'Авторитет: щоходу ви отримуєте одиницю й витрачаєте на накази. Наказ не забирає ходу. Після «Бий!» хтось діє ще раз: ви, ваш супутник або герой вашого загону. «Щити вгору!» захищає вас, а діяти ви все одно можете. «На ціль!» спрямовує всі руки на одного ворога, і кожна нова рука робить усі удари по ньому сильнішими.', 'Command: you gain one every turn and spend it on orders. An order takes no turn. Strike! makes somebody act once more: you, your companion, or a hero of your party. Shields up! guards you while you still act. Focus! turns every hand to one foe, and each new hand makes all blows on it stronger.'),
  ('Linebreakers plant a banner. Everybody by it hits harder and is hurt less, and more with every turn it stands. An order reaches the whole party there. Then you pull it out and charge.', 'Проривники ставлять стяг. Усі біля нього б''ють дужче й менше страждають, і то що довше він стоїть. Наказ там чує весь загін. А тоді ви висмикуєте стяг і йдете в атаку.', 'Linebreakers plant a banner. Everybody by it hits harder and is hurt less, and more with every turn it stands. An order reaches the whole party there. Then you pull it out and charge.'),
  ('Tacticians write down three turns in advance: attack, skill, defend, in any order. Every step that comes true pays, and the last one decides how the plan ends. A defence that you planned for a heavy blow leaves little of it.', 'Тактики записують три ходи наперед: атака, вміння, захист, у будь-якому порядку. Кожен крок, що справдився, дає своє, а останній вирішує, чим план закінчиться. Від важкого удару, на який ви запланували захист, мало що лишається.', 'Tacticians write down three turns in advance: attack, skill, defend, in any order. Every step that comes true pays, and the last one decides how the plan ends. A defence that you planned for a heavy blow leaves little of it.'),
  ('Countermand: the foe forgets the move it has just announced.', 'Відставити!: ворог забуває прийом, який щойно оголосив.', 'Countermand: the foe forgets the move it has just announced.'),
  ('Orders work in party fights: one Marshal makes four heroes better. The banner and the hands under Focus! are seen by everybody.', 'Накази діють у боях загоном: один Маршал робить кращими чотирьох героїв. Стяг і руки, спрямовані на ціль, видно всім.', 'Orders work in party fights: one Marshal makes four heroes better. The banner and the hands under Focus! are seen by everybody.'),
  ('Ten specializations: Banneret, Lancer, Shieldcaptain, Drillmaster and Quartermaster; Strategist, Feinter, Skirmisher, Spymaster and Signaller. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Хорунжий, Гусар, Щитник, Муштрар та Інтендант; Стратег, Дурисвіт, Застрільник, Вивідач і Сигнальник. У кожної свої вміння, крона й листя на двох нових деревах підкласів зі 192 вузлами.', 'Ten specializations: Banneret, Lancer, Shieldcaptain, Drillmaster and Quartermaster; Strategist, Feinter, Skirmisher, Spymaster and Signaller. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('In a fight you see your Command as five pennants, the banner with a stripe for every turn, and the plan on a map. A green flag marks the buttons that keep to the plan.', 'У бою ви бачите Авторитет як п''ять прапорців, стяг зі смугою за кожен хід і план на мапі. Зелений прапорець позначає кнопки, які тримаються плану.', 'In a fight you see your Command as five pennants, the banner with a stripe for every turn, and the plan on a map. A green flag marks the buttons that keep to the plan.'),
  ('It all works in the ring and in battles for a land too. A rival sees that you have a plan, and not what it says. Auto-Battle knows how to command.', 'Усе це діє і на арені, і в битвах за землю. Суперник бачить, що у вас є план, але не бачить, що в ньому. Автобій уміє командувати.', 'It all works in the ring and in battles for a land too. A rival sees that you have a plan, and not what it says. Auto-Battle knows how to command.'),
  ('New gear: banner spears and plumed helms in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve banner spears with a name of their own wait in the wild.', 'Нове спорядження: списи зі стягом і шоломи з пером усіх десяти ступенів, у Зброяра, Бронника й Майстерні ближнього бою. Дванадцять списів із власними іменами чекають у диких землях.', 'New gear: banner spears and plumed helms in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve banner spears with a name of their own wait in the wild.'),
  ('Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about orders, the banner and the plan in the guide.', 'Також нове: три відповіді, супутник для найму в таверні з власним деревом, уроки в наставниці й розділ про накази, стяг і план у посібнику.', 'Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about orders, the banner and the plan in the guide.'),
  ('The Marshal''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Маршала на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Marshal''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('banner spears', 'списи зі стягом', 'banner spears'),
  ('+{0} of attack for each one you hold, and none is spent', '+{0} атаки за кожну одиницю, яку ви маєте, і нічого не витрачається', '+{0} of attack for each one you hold, and none is spent'),
  ('+{0} of attack for each turn it has stood', '+{0} атаки за кожен хід, який він простояв', '+{0} of attack for each turn it has stood'),
  ('{0} more blows of {1} of attack', 'ще ударів: {0}, по {1} атаки', '{0} more blows of {1} of attack'),
  ('counts as older (turns: {0}); if none stands, you plant one', 'ніби простояв довше (ходів: {0}); якщо його немає, ви його ставите', 'counts as older (turns: {0}); if none stands, you plant one'),
  ('{0} of attack for each turn the banner has stood', '{0} атаки за кожен хід, який простояв стяг', '{0} of attack for each turn the banner has stood'),
  ('Order', 'Наказ', 'Order'),
  ('{0} for no Command', '{0} без Авторитету', '{0} for no Command'),
  ('Foe', 'Ворог', 'Foe'),
  ('drops the move it has announced and does not strike this turn', 'забуває оголошений прийом і цього ходу не б''є', 'drops the move it has announced and does not strike this turn'),
  ('Plan', 'План', 'Plan'),
  ('fits any step', 'пасує до будь-якого кроку', 'fits any step'),
  ('Banner spears', 'Списи зі стягом', 'Banner spears'),
  ('Tells everybody else when. Strength and a banner spear; shout an order between two blows, stand by your banner while it grows, or write down three turns and make them come true.', 'Каже всім іншим, коли бити. Сила і спис зі стягом; викрикуйте накази між ударами, тримайтеся свого стяга, поки він міцнішає, або запишіть три ходи наперед і зробіть так, щоб вони справдилися.', 'Tells everybody else when. Strength and a banner spear; shout an order between two blows, stand by your banner while it grows, or write down three turns and make them come true.'),
  ('Each point: +1.5 attack with swords, axes, maces, hammers, polearms and banner spears (half of that with a vowblade), +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.', 'Кожне очко: +1,5 атаки з мечами, сокирами, булавами, молотами, древковою зброєю та списами зі стягом (з мечем клятви вдвічі менше), +0,1% пробивання броні та +0,1% блоку зі щитом у руці. Кожні 4 очки: +1 броні. Кожні 5 очок: +1 місце в сумці.', 'Each point: +1.5 attack with swords, axes, maces, hammers, polearms and banner spears (half of that with a vowblade), +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.'),
  ('you start a fight with {0} more Command', 'на початку бою у вас на {0} Авторитету більше', 'you start a fight with {0} more Command'),
  ('what Strike! calls for hits {0} harder', 'дія, до якої кличе «Бий!», б''є на {0} дужче', 'what Strike! calls for hits {0} harder'),
  ('Shields up! gives a shield of {0} of max HP more', '«Щити вгору!» дає щит, більший на {0} макс. ОЗ', 'Shields up! gives a shield of {0} of max HP more'),
  ('every hand under Focus! adds {0} more', 'кожна рука під наказом «На ціль!» додає на {0} більше', 'every hand under Focus! adds {0} more'),
  ('{0} chance that an order costs no Command', '{0} шансу, що наказ не коштуватиме Авторитету', '{0} chance that an order costs no Command'),
  ('{0} more damage for each Command you hold', 'на {0} більше шкоди за кожну одиницю Авторитету', '{0} more damage for each Command you hold'),
  ('your banner adds {0} more damage for each turn it has stood', 'ваш стяг додає на {0} більше шкоди за кожен хід, який простояв', 'your banner adds {0} more damage for each turn it has stood'),
  ('your banner takes {0} more off the blows for each turn it has stood', 'ваш стяг знімає з ударів на {0} більше за кожен хід, який простояв', 'your banner takes {0} more off the blows for each turn it has stood'),
  ('Charge! hits {0} harder', '«В атаку!» б''є на {0} дужче', 'Charge! hits {0} harder'),
  ('a step that comes true hits {0} harder still', 'крок, що справдився, б''є ще на {0} дужче', 'a step that comes true hits {0} harder still'),
  ('the end of a plan is worth {0} more', 'кінець плану вартий на {0} більше', 'the end of a plan is worth {0} more'),
  ('a plan that comes true brings {0} more Command', 'план, що справдився, дає на {0} Авторитету більше', 'a plan that comes true brings {0} more Command'),
  ('soldiers who come with a skill hit {0} harder', 'солдати, які йдуть з умінням, б''ють на {0} дужче', 'soldiers who come with a skill hit {0} harder'),
  ('{0} charges with the banner and hits', '{0} йде в атаку зі стягом і б''є', '{0} charges with the banner and hits'),
  ('{0} plants a banner.', '{0} ставить стяг.', '{0} plants a banner.'),
  ('{0} steps back, and the banner goes down.', '{0} відступає, і стяг падає.', '{0} steps back, and the banner goes down.'),
  ('{0} tears up a piece of paper.', '{0} рве якийсь папірець.', '{0} tears up a piece of paper.'),
  ('{0} writes something down and folds the paper.', '{0} щось записує й складає папірець.', '{0} writes something down and folds the paper.'),
  ('{0}: all of it went as planned.', '{0}: усе вийшло за планом.', '{0}: all of it went as planned.'),
  ('{0}: Countermand! {1} is not so sure any more.', '{0}: Відставити! {1} уже не має певності.', '{0}: Countermand! {1} is not so sure any more.'),
  ('{0}: Focus! Every hand turns to {1}.', '{0}: На ціль! Усі руки спрямовано сюди: {1}.', '{0}: Focus! Every hand turns to {1}.'),
  ('{0}: Shields up!', '{0}: Щити вгору!', '{0}: Shields up!'),
  ('{0}: Strike! And goes again.', '{0}: Бий! І діє ще раз.', '{0}: Strike! And goes again.'),
  ('{0}: Strike! Everybody who follows them goes at once.', '{0}: Бий! Одразу б''ють усі, хто йде слідом.', '{0}: Strike! Everybody who follows them goes at once.'),
  ('{0}: Strike! That was for {1}.', '{0}: Бий! Це було для {1}.', '{0}: Strike! That was for {1}.'),
  ('{0}: Strike! The whole line goes at once.', '{0}: Бий! Уся лава рушає разом.', '{0}: Strike! The whole line goes at once.'),
  ('The banner of {0} stands firmer.', '{0}: стяг стоїть міцніше.', 'The banner of {0} stands firmer.'),
  ('The blow takes the banner of {0} down with it.', '{0}: удар валить і стяг.', 'The blow takes the banner of {0} down with it.'),
  ('The last line of {0}''s plan strikes', '{0}: останній рядок плану б''є', 'The last line of {0}''s plan strikes'),
  ('The last line of the plan strikes', 'Останній рядок плану б''є', 'The last line of the plan strikes'),
  ('The soldiers of {0} run past and hit', '{0}: солдати пробігають повз і б''ють', 'The soldiers of {0} run past and hit'),
  ('You charge with the banner and hit', 'Ви йдете в атаку зі стягом і б''єте', 'You charge with the banner and hit'),
  ('Your soldiers run past you and hit', 'Ваші солдати пробігають повз вас і б''ють', 'Your soldiers run past you and hit')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (30)
with t(k, uk, src) as (values
  ('e_banner_none', 'У вас немає стяга, щоб іти з ним в атаку', 'You have no banner to charge with'),
  ('e_banner_one', 'Тут уже стоїть стяг', 'A banner stands here already'),
  ('e_banner_young', 'Стяг щойно встромили в землю', 'The banner has only just gone into the ground'),
  ('e_order_ally', 'Цього союзника немає в бою', 'That ally is not in this fight'),
  ('e_order_banner', 'Усі чують вас лише біля вашого стяга', 'Everybody hears you only by your banner'),
  ('e_order_command', 'На цей наказ потрібно Авторитету: {0}', 'That order needs {0} Command'),
  ('e_order_level', 'Цей наказ відкривається на рівні {0}', 'That order comes at level {0}'),
  ('e_order_nobody', 'Поруч немає нікого, хто б це почув', 'There is nobody at your side to hear it'),
  ('e_order_once', 'Цього ходу ви вже віддали наказ', 'You have given an order this turn already'),
  ('e_plan_one', 'План уже є', 'There is a plan already'),
  ('l_banner_down', 'Удар валить і стяг.', 'The blow takes the banner down with it.'),
  ('l_banner_left', 'Крок назад, і стяг падає.', 'A step back, and the banner goes down.'),
  ('l_banner_root', 'Стяг стоїть міцніше ({0} з 5).', 'The banner stands firmer ({0} of 5).'),
  ('l_banner_up', 'Стяг входить у землю. Він нікуди не піде.', 'The banner goes into the ground. It is not going anywhere.'),
  ('l_countermand', 'Відставити! {0} забуває про свій намір.', 'Countermand! {0} forgets what it was about to do.'),
  ('l_order_focus', 'На ціль! Усі руки спрямовано сюди: {0}.', 'Focus! Every hand turns to {0}.'),
  ('l_order_free', 'Вони й так збиралися це зробити: Авторитет не витрачено.', 'They were about to do it anyway: no Command spent.'),
  ('l_order_shields', 'Щити вгору! Щит на {0}, і кожен удар цього ходу вдвічі слабший.', 'Shields up! A shield of {0}, and every blow of this turn is halved.'),
  ('l_order_shields_ally', 'Щити вгору! {0} під захистом: кожен удар цього ходу вдвічі слабший.', 'Shields up! {0} is covered: every blow of this turn is halved.'),
  ('l_order_strike_all', 'Бий! Уся лава рушає разом.', 'Strike! The whole line goes at once.'),
  ('l_order_strike_ally', 'Бий! {0} діє ще раз.', 'Strike! {0} goes again.'),
  ('l_order_strike_me', 'Бий! Ніхто не чекає, доки ви договорите.', 'Strike! Nobody waits for the end of the word.'),
  ('l_order_strike_pet', 'Бий! Одразу б''ють усі, хто йде за вами.', 'Strike! Everybody who follows you goes at once.'),
  ('l_plan_done', 'Усе вийшло за планом: +{0} Авторитету.', 'All of it went as planned: +{0} Command.'),
  ('l_plan_foreseen', 'Цей удар був у плані. {0} отримує стан «Втрата рівноваги»: +2 Авторитету.', 'That blow was in the plan. {0} is left Off balance: +2 Command.'),
  ('l_plan_guard', 'На мапі була стіна: щит на {0} і +{1} ОЗ.', 'There was a wall on the map: a shield of {0} and +{1} HP.'),
  ('l_plan_new', 'Три кроки лягають на папір.', 'Three steps go down on paper.'),
  ('l_plan_skill', 'Лишається час подумати: +{0} мани, а всі вміння готові раніше (на ходів: {1}).', 'It leaves time to think: +{0} mana, and every skill is ready sooner (turns: {1}).'),
  ('l_plan_step', 'За планом ({0} з 3).', 'As planned ({0} of 3).'),
  ('l_plan_torn', 'Цього в плані не було. План порвано.', 'That was not in the plan. The plan is torn up.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (371)
with t(k, uk, src) as (values
  ('Pointed Remark', 'Гостре зауваження', 'Pointed Remark'),
  ('It has a flag on it, so that nobody misses it. 150% damage.', 'Із прапорцем, щоб ніхто не пропустив. 150% шкоди.', 'It has a flag on it, so that nobody misses it. 150% damage.'),
  ('Left, Right, Left', 'Лівою, правою, лівою', 'Left, Right, Left'),
  ('The foe is the first to lose count. 3 hits of 60%.', 'Ворог збивається з рахунку перший. 3 удари по 60%.', 'The foe is the first to lose count. 3 hits of 60%.'),
  ('Lead by Example', 'Власним прикладом', 'Lead by Example'),
  ('You go first. Then you check that somebody is behind you. 150% damage. +1 Command.', 'Ви йдете перші. А тоді перевіряєте, чи хтось іде слідом. 150% шкоди. +1 Авторитету.', 'You go first. Then you check that somebody is behind you. 150% damage. +1 Command.'),
  ('A Few Words', 'Кілька слів', 'A Few Words'),
  ('Somebody cries. You were only saying where to stand. You and your party hit 18% harder for 3 turns. +1 Command.', 'Хтось плаче. А ви лише казали, кому де стояти. Ви й ваш загін б''єте на 18% сильніше протягом 3 ходів. +1 Авторитету.', 'Somebody cries. You were only saying where to stand. You and your party hit 18% harder for 3 turns. +1 Command.'),
  ('The Cavalry Is Coming', 'Кіннота вже їде', 'The Cavalry Is Coming'),
  ('It is not. It works anyway. 170% shadow damage. The foe hits 20% softer for 3 turns.', 'Ніхто не їде. Але діє. 170% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'It is not. It works anyway. 170% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('Everybody Push', 'Усі разом', 'Everybody Push'),
  ('Three of them came for the soup. 150% damage. 3 soldiers come with you and hit for 40% of your attack each.', 'Троє прийшли по юшку. 150% шкоди. З вами йдуть 3 солдати: кожен б''є на 40% вашої атаки.', 'Three of them came for the soup. 150% damage. 3 soldiers come with you and hit for 40% of your attack each.'),
  ('Roll Call', 'Перекличка', 'Roll Call'),
  ('Everybody answers. One of them answers twice. You and your party heal 20% of max HP. It sheds your bleeding, burning and poison.', 'Відгукуються всі. Дехто двічі. Ви й ваш загін відновлюєте 20% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту.', 'Everybody answers. One of them answers twice. You and your party heal 20% of max HP. It sheds your bleeding, burning and poison.'),
  ('Straight Through the Wall', 'Навпростець крізь стіну', 'Straight Through the Wall'),
  ('The wall was not on the map. 210% damage. The foe misses its next attack.', 'На мапі стіни не було. 210% шкоди. Ворог пропускає наступну атаку.', 'The wall was not on the map. 210% damage. The foe misses its next attack.'),
  ('Said Loudly', 'Сказано гучно', 'Said Loudly'),
  ('That is most of the work. 160% lightning damage. +24% for each Command you hold.', 'А це вже більша частина роботи. 160% шкоди блискавкою. +24% за кожну одиницю Авторитету.', 'That is most of the work. 160% lightning damage. +24% for each Command you hold.'),
  ('The Whole Army', 'Усе військо', 'The Whole Army'),
  ('It is a small army. It has a very large drum. 200% damage. 5 soldiers come with you and hit for 35% of your attack each. +2 Command.', 'Військо невелике. Зате барабан величезний. 200% шкоди. З вами йдуть 5 солдатів: кожен б''є на 35% вашої атаки. +2 Авторитету.', 'It is a small army. It has a very large drum. 200% damage. 5 soldiers come with you and hit for 35% of your attack each. +2 Command.'),
  ('Stand Here', 'Стояти тут', 'Stand Here'),
  ('You point at the ground. The ground seems surprised. You defend this turn. You gain a shield of 14% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.', 'Ви показуєте на землю. Земля ніби здивована. Цього ходу ви захищаєтеся. Ви отримуєте щит у 14% макс. ОЗ. Ваш стяг ніби простояв на 1 хід довше. Якщо його немає, ви його ставите.', 'You point at the ground. The ground seems surprised. You defend this turn. You gain a shield of 14% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.'),
  ('One Line, Two Halves', 'Одна лава, дві половини', 'One Line, Two Halves'),
  ('There was one line. Now there are two shorter ones. 160% damage. Then 30% more every turn for 3 turns.', 'Була одна лава. Тепер дві коротші. 160% шкоди. Потім ще 30% щоходу протягом 3 ходів.', 'There was one line. Now there are two shorter ones. 160% damage. Then 30% more every turn for 3 turns.'),
  ('Shoulder to Shoulder', 'Плече до плеча', 'Shoulder to Shoulder'),
  ('If you are one shoulder short, you borrow it. 140% damage. +14% for each turn your banner has stood.', 'Якщо одного плеча бракує, ви його позичаєте. 140% шкоди. +14% за кожен хід, який простояв ваш стяг.', 'If you are one shoulder short, you borrow it. 140% damage. +14% for each turn your banner has stood.'),
  ('Nobody Said Stop', 'Ніхто не казав спинятися', 'Nobody Said Stop'),
  ('They stopped anyway. You mention it. 140% damage. It is also an order: Strike!, for no Command.', 'А вони спинилися. Ви про це згадуєте. 140% шкоди. А ще це наказ «Бий!», і Авторитету він не коштує.', 'They stopped anyway. You mention it. 140% damage. It is also an order: Strike!, for no Command.'),
  ('As the Map Says', 'Як на мапі', 'As the Map Says'),
  ('The map also says that there is a lake here. 160% arcane damage. It fits any step of a plan.', 'А ще на мапі тут озеро. 160% шкоди таємною магією. Пасує до будь-якого кроку плану.', 'The map also says that there is a lake here. 160% arcane damage. It fits any step of a plan.'),
  ('Look Over There', 'Гляньте туди', 'Look Over There'),
  ('It works on everybody once. On trolls it works twice. 150% shadow damage. The foe hits 20% softer for 3 turns.', 'На кожного діє раз. На тролів двічі. 150% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'It works on everybody once. On trolls it works twice. 150% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('Second Opinion', 'Інша думка', 'Second Opinion'),
  ('It is also yours. You get +12% critical hit chance for 3 turns. +1 Command.', 'Вона теж ваша. Ви отримуєте +12% до шансу критичного удару протягом 3 ходів. +1 Авторитету.', 'It is also yours. You get +12% critical hit chance for 3 turns. +1 Command.'),
  ('Where It Will Be', 'Там, де він буде', 'Where It Will Be'),
  ('You aim at a place where nobody is standing. Somebody is about to. 170% damage. Ignores resistances.', 'Ви цілите туди, де нікого немає. Зараз буде. 170% шкоди. Ігнорує опори.', 'You aim at a place where nobody is standing. Somebody is about to. 170% damage. Ignores resistances.'),
  ('This Way, Everybody', 'Усі сюди', 'This Way, Everybody'),
  ('You wave. Both sides look. You and your party hit 18% harder for 3 turns. Your banner counts as 1 turn older. If none stands, you plant one.', 'Ви махаєте. Дивляться обидва війська. Ви й ваш загін б''єте на 18% сильніше протягом 3 ходів. Ваш стяг ніби простояв на 1 хід довше. Якщо його немає, ви його ставите.', 'You wave. Both sides look. You and your party hit 18% harder for 3 turns. Your banner counts as 1 turn older. If none stands, you plant one.'),
  ('Pole First', 'Держалном уперед', 'Pole First'),
  ('The other end has a flag on it and is not for hitting. You learned that late. 170% damage. The foe misses its next attack.', 'На другому кінці прапор, ним не б''ють. Ви дізналися про це запізно. 170% шкоди. Ворог пропускає наступну атаку.', 'The other end has a flag on it and is not for hitting. You learned that late. 170% damage. The foe misses its next attack.'),
  ('Colours High', 'Прапор вище', 'Colours High'),
  ('Higher. Higher. That is a tree. 160% fire damage. +10% for each turn your banner has stood. Then 35% more every turn for 3 turns.', 'Вище. Вище. Це дерево. 160% шкоди вогнем. +10% за кожен хід, який простояв ваш стяг. Потім ще 35% щоходу протягом 3 ходів.', 'Higher. Higher. That is a tree. 160% fire damage. +10% for each turn your banner has stood. Then 35% more every turn for 3 turns.'),
  ('They Will Sing About the Flag', 'Співатимуть про прапор', 'They Will Sing About the Flag'),
  ('Not about you. You have asked. 190% fire damage. +24% for each turn your banner has stood.', 'Не про вас. Ви питали. 190% шкоди вогнем. +24% за кожен хід, який простояв ваш стяг.', 'Not about you. You have asked. 190% fire damage. +24% for each turn your banner has stood.'),
  ('At a Gallop', 'Учвал', 'At a Gallop'),
  ('You make the noise with your mouth. 180% damage.', 'Цокіт ви видаєте самі. 180% шкоди.', 'You make the noise with your mouth. 180% damage.'),
  ('Lower the Point', 'Вістря нижче', 'Lower the Point'),
  ('Lower. That was a hat. 160% damage. Then 40% more every turn for 3 turns.', 'Нижче. Це був капелюх. 160% шкоди. Потім ще 40% щоходу протягом 3 ходів.', 'Lower. That was a hat. 160% damage. Then 40% more every turn for 3 turns.'),
  ('Catch Your Breath', 'Перевести подих', 'Catch Your Breath'),
  ('It is still somewhere behind you, with the horse. You heal 12% of max HP. You hit 18% harder for 3 turns. +1 Command.', 'Подих іще десь позаду, разом із конем. Ви відновлюєте 12% макс. ОЗ. Ви б''єте на 18% сильніше протягом 3 ходів. +1 Авторитету.', 'It is still somewhere behind you, with the horse. You heal 12% of max HP. You hit 18% harder for 3 turns. +1 Command.'),
  ('Whole Weight', 'Усією вагою', 'Whole Weight'),
  ('Yours, the spear''s, and lunch. 200% damage. +16% for each Command you hold. Always a critical hit.', 'Вашою, списа й обіду. 200% шкоди. +16% за кожну одиницю Авторитету. Завжди критичний удар.', 'Yours, the spear''s, and lunch. 200% damage. +16% for each Command you hold. Always a critical hit.'),
  ('Close the Gap', 'Зімкнути ряди', 'Close the Gap'),
  ('It was a small gap. It had an axe in it. You and your party gain a shield of 18% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.', 'Щілина була маленька. У ній стирчала сокира. Ви й ваш загін отримуєте щит у 18% макс. ОЗ. Ваш стяг ніби простояв на 1 хід довше. Якщо його немає, ви його ставите.', 'It was a small gap. It had an axe in it. You and your party gain a shield of 18% of max HP. Your banner counts as 1 turn older. If none stands, you plant one.'),
  ('Edge of the Shield', 'Ребром щита', 'Edge of the Shield'),
  ('Somebody lends you theirs. 170% damage. The foe misses its next attack.', 'Свій вам хтось позичає. 170% шкоди. Ворог пропускає наступну атаку.', 'Somebody lends you theirs. 170% damage. The foe misses its next attack.'),
  ('Shields Up, Pots Down', 'Щити вгору, казанки вниз', 'Shields Up, Pots Down'),
  ('They practise it every morning. There is a lot of porridge. 160% damage. The foe hits 20% softer for 3 turns. It is also an order: Shields up!, for no Command.', 'Вони вправляються щоранку. Каші багато. 160% шкоди. Ворог б''є на 20% слабше протягом 3 ходів. А ще це наказ «Щити вгору!», і Авторитету він не коштує.', 'They practise it every morning. There is a lot of porridge. 160% damage. The foe hits 20% softer for 3 turns. It is also an order: Shields up!, for no Command.'),
  ('Wall with Feet', 'Стіна з ногами', 'Wall with Feet'),
  ('It walks slowly. It does not walk round things. 180% damage. +16% for each turn your banner has stood. You gain a shield of 20% of max HP.', 'Ходить вона повільно. І нічого не обходить. 180% шкоди. +16% за кожен хід, який простояв ваш стяг. Ви отримуєте щит у 20% макс. ОЗ.', 'It walks slowly. It does not walk round things. 180% damage. +16% for each turn your banner has stood. You gain a shield of 20% of max HP.'),
  ('Again', 'Ще раз', 'Again'),
  ('And again, because you smiled. 2 hits of 85%.', 'І ще раз, бо хтось усміхнувся. 2 удари по 85%.', 'And again, because you smiled. 2 hits of 85%.'),
  ('Push-Ups', 'Віджимання', 'Push-Ups'),
  ('You do them too. You do them slower, and louder. You hit 20% harder for 3 turns. It is also an order: Strike!, for no Command.', 'Ви теж віджимаєтеся. Повільніше й гучніше. Ви б''єте на 20% сильніше протягом 3 ходів. А ще це наказ «Бий!», і Авторитету він не коштує.', 'You do them too. You do them slower, and louder. You hit 20% harder for 3 turns. It is also an order: Strike!, for no Command.'),
  ('On the Whistle', 'За свистком', 'On the Whistle'),
  ('Everything on this field that has legs starts running. 150% damage. 2 soldiers come with you and hit for 40% of your attack each. Then 30% more every turn for 3 turns.', 'Усе на цьому полі, що має ноги, зривається бігти. 150% шкоди. З вами йдуть 2 солдати: кожен б''є на 40% вашої атаки. Потім ще 30% щоходу протягом 3 ходів.', 'Everything on this field that has legs starts running. 150% damage. 2 soldiers come with you and hit for 40% of your attack each. Then 30% more every turn for 3 turns.'),
  ('Until It Is Right', 'Доки не вийде', 'Until It Is Right'),
  ('It was right the third time. You did not say so. 3 hits of 80%. It is also an order: Strike!, for no Command.', 'Вийшло з третього разу. Ви про це не сказали. 3 удари по 80%. А ще це наказ «Бий!», і Авторитету він не коштує.', 'It was right the third time. You did not say so. 3 hits of 80%. It is also an order: Strike!, for no Command.'),
  ('Hot Soup', 'Гаряча юшка', 'Hot Soup'),
  ('It is always the same soup. It is never finished. You and your party heal 16% of max HP. +1 Command.', 'Юшка завжди та сама. І ніколи не закінчується. Ви й ваш загін відновлюєте 16% макс. ОЗ. +1 Авторитету.', 'It is always the same soup. It is never finished. You and your party heal 16% of max HP. +1 Command.'),
  ('Sign for It', 'Розпишіться', 'Sign for It'),
  ('In three places. The foe is still looking for the third. 170% damage. The foe hits 20% softer for 3 turns.', 'У трьох місцях. Ворог досі шукає третє. 170% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'In three places. The foe is still looking for the third. 170% damage. The foe hits 20% softer for 3 turns.'),
  ('Stock Clearance', 'Усе зі складу', 'Stock Clearance'),
  ('You throw the pans first. You were keeping the pans. 5 hits of 50%.', 'Спершу летять пательні. А ви ж їх берегли. 5 ударів по 50%.', 'You throw the pans first. You were keeping the pans. 5 hits of 50%.'),
  ('Double Rations', 'Подвійна пайка', 'Double Rations'),
  ('There is a form for it. You have eaten the form. You and your party heal 24% of max HP. You and your party gain a shield of 14% of max HP. +2 Command.', 'Для цього є бланк. Бланк ви з''їли. Ви й ваш загін відновлюєте 24% макс. ОЗ. Ви й ваш загін отримуєте щит у 14% макс. ОЗ. +2 Авторитету.', 'There is a form for it. You have eaten the form. You and your party heal 24% of max HP. You and your party gain a shield of 14% of max HP. +2 Command.'),
  ('The Fork Goes Here', 'Виделка йде сюди', 'The Fork Goes Here'),
  ('And the pea does not get away. 170% arcane damage. It fits any step of a plan.', 'І горошині вже нікуди не дітися. 170% шкоди таємною магією. Пасує до будь-якого кроку плану.', 'And the pea does not get away. 170% arcane damage. It fits any step of a plan.'),
  ('Three Moves Ahead', 'На три ходи вперед', 'Three Moves Ahead'),
  ('You are already bored of what happens next. You recover 14% of mana. Your other skills are ready 1 turn sooner. +1 Command.', 'Те, що буде далі, вам уже набридло. Ви відновлюєте 14% мани. Ваші інші вміння готові на 1 хід раніше. +1 Авторитету.', 'You are already bored of what happens next. You recover 14% of mana. Your other skills are ready 1 turn sooner. +1 Command.'),
  ('Pincers', 'Кліщі', 'Pincers'),
  ('There is one of you. You walk very quickly. 2 hits of 100%. Then 30% more every turn for 3 turns.', 'Ви одні. Просто дуже швидко ходите. 2 удари по 100%. Потім ще 30% щоходу протягом 3 ходів.', 'There is one of you. You walk very quickly. 2 hits of 100%. Then 30% more every turn for 3 turns.'),
  ('Checkmate, Probably', 'Мат. Мабуть', 'Checkmate, Probably'),
  ('It is still moving. That is what "probably" is for. 220% arcane damage. +20% for each Command you hold. It fits any step of a plan.', 'Воно ще ворушиться. Для того й «мабуть». 220% шкоди таємною магією. +20% за кожну одиницю Авторитету. Пасує до будь-якого кроку плану.', 'It is still moving. That is what "probably" is for. 220% arcane damage. +20% for each Command you hold. It fits any step of a plan.'),
  ('Not This Hand', 'Не ця рука', 'Not This Hand'),
  ('Not that one either. 180% damage. The foe hits 15% softer for 2 turns.', 'І не та. 180% шкоди. Ворог б''є на 15% слабше протягом 2 ходів.', 'Not that one either. 180% damage. The foe hits 15% softer for 2 turns.'),
  ('Oh No, I Tripped', 'Ой, я падаю', 'Oh No, I Tripped'),
  ('You say it very clearly, so that everybody hears. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack. +1 Command.', 'Ви вимовляєте це чітко, щоб усі почули. Ви отримуєте щит у 14% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 70% вашої атаки. +1 Авторитету.', 'You say it very clearly, so that everybody hears. You gain a shield of 14% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack. +1 Command.'),
  ('The Letter Was False', 'Лист був підроблений', 'The Letter Was False'),
  ('You worked on the handwriting for a week. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.', 'Над почерком ви сиділи цілий тиждень. 180% шкоди темрявою. Ворог забуває прийом, який оголосив, і цього ходу не б''є.', 'You worked on the handwriting for a week. 180% shadow damage. The foe forgets the move it has announced and does not strike this turn.'),
  ('The Real One', 'А оце вже справжній', 'The Real One'),
  ('You said which one it would be. Nobody believed you. 220% shadow damage. Always a critical hit. It fits any step of a plan.', 'Ви ж казали, котрий із них. Вам не повірили. 220% шкоди темрявою. Завжди критичний удар. Пасує до будь-якого кроку плану.', 'You said which one it would be. Nobody believed you. 220% shadow damage. Always a critical hit. It fits any step of a plan.'),
  ('In and Out', 'Туди й назад', 'In and Out'),
  ('You leave the door open. You will be back. 2 hits of 90%.', 'Двері ви не зачиняєте. Ще повернетеся. 2 удари по 90%.', 'You leave the door open. You will be back. 2 hits of 90%.'),
  ('Behind the Barrels', 'За бочками', 'Behind the Barrels'),
  ('There are always barrels. Nobody has ever asked who brings them. You gain a shield of 12% of max HP. You get +12% critical hit chance for 3 turns. It fits any step of a plan.', 'Бочки є завжди. Ніхто не питав, хто їх привозить. Ви отримуєте щит у 12% макс. ОЗ. Ви отримуєте +12% до шансу критичного удару протягом 3 ходів. Пасує до будь-якого кроку плану.', 'There are always barrels. Nobody has ever asked who brings them. You gain a shield of 12% of max HP. You get +12% critical hit chance for 3 turns. It fits any step of a plan.'),
  ('Shins', 'По литках', 'Shins'),
  ('It is not in any book. You have looked. 170% damage. Then 40% more every turn for 3 turns.', 'У жодній книжці цього немає. Ви шукали. 170% шкоди. Потім ще 40% щоходу протягом 3 ходів.', 'It is not in any book. You have looked. 170% damage. Then 40% more every turn for 3 turns.'),
  ('Everywhere at Once', 'Скрізь одразу', 'Everywhere at Once'),
  ('It is mostly one place, very quickly. 4 hits of 60%. It is also an order: Strike!, for no Command.', 'Насправді в одному місці, але дуже швидко. 4 удари по 60%. А ще це наказ «Бий!», і Авторитету він не коштує.', 'It is mostly one place, very quickly. 4 hits of 60%. It is also an order: Strike!, for no Command.'),
  ('We Know Everything', 'Ми знаємо все', 'We Know Everything'),
  ('You do not. But you say it looking at the left pocket. 160% shadow damage. The foe takes 15% more damage for 3 turns.', 'Не все. Але кажете ви це, дивлячись на ліву кишеню. 160% шкоди темрявою. Ворог зазнає на 15% більше шкоди протягом 3 ходів.', 'You do not. But you say it looking at the left pocket. 160% shadow damage. The foe takes 15% more damage for 3 turns.'),
  ('A Note Under the Door', 'Записка під дверима', 'A Note Under the Door'),
  ('It says "now". There is no signature. You hit 18% harder for 3 turns. It is also an order: Focus!, for no Command.', 'Там написано «зараз». Без підпису. Ви б''єте на 18% сильніше протягом 3 ходів. А ще це наказ «На ціль!», і Авторитету він не коштує.', 'It says "now". There is no signature. You hit 18% harder for 3 turns. It is also an order: Focus!, for no Command.'),
  ('Something in the Wine', 'Дещо у вині', 'Something in the Wine'),
  ('It was an excellent wine. That part hurts you too. 150% poison damage. Then 45% more every turn for 4 turns.', 'Вино було чудове. Оце болить і вам. 150% шкоди отрутою. Потім ще 45% щоходу протягом 4 ходів.', 'It was an excellent wine. That part hurts you too. 150% poison damage. Then 45% more every turn for 4 turns.'),
  ('Nobody Was Ever Here', 'Тут нікого не було', 'Nobody Was Ever Here'),
  ('You put the chair back. You always put the chair back. 210% shadow damage. 330% on a foe under 35% HP. Ignores resistances.', 'Стілець ви ставите на місце. Стілець ви завжди ставите на місце. 210% шкоди темрявою. 330% по ворогові, у якого менш ніж 35% ОЗ. Ігнорує опори.', 'You put the chair back. You always put the chair back. 210% shadow damage. 330% on a foe under 35% HP. Ignores resistances.'),
  ('Green Rocket', 'Зелена ракета', 'Green Rocket'),
  ('Green means go. Red means go faster. 170% fire damage. Then 35% more every turn for 3 turns.', 'Зелена означає вперед. Червона: швидше вперед. 170% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'Green means go. Red means go faster. 170% fire damage. Then 35% more every turn for 3 turns.'),
  ('Bugle Before Breakfast', 'Сурма до сніданку', 'Bugle Before Breakfast'),
  ('Everybody is awake. Nobody is grateful. You and your party get +12% critical hit chance for 3 turns. It sheds your bleeding, burning and poison. +1 Command.', 'Усі прокинулися. Ніхто не дякує. Ви й ваш загін отримуєте +12% до шансу критичного удару протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту. +1 Авторитету.', 'Everybody is awake. Nobody is grateful. You and your party get +12% critical hit chance for 3 turns. It sheds your bleeding, burning and poison. +1 Command.'),
  ('Mirror on the Hill', 'Дзеркало на пагорбі', 'Mirror on the Hill'),
  ('Two short, one long. It means "hello". The foe only sees the long one. 180% lightning damage. The foe misses its next attack. It fits any step of a plan.', 'Два коротких, один довгий. Це «вітаю». Ворог бачить лише довгий. 180% шкоди блискавкою. Ворог пропускає наступну атаку. Пасує до будь-якого кроку плану.', 'Two short, one long. It means "hello". The foe only sees the long one. 180% lightning damage. The foe misses its next attack. It fits any step of a plan.'),
  ('All Signals at Once', 'Усі сигнали одразу', 'All Signals at Once'),
  ('Three armies are on their way. One of them is bringing laundry. 200% fire damage. You and your party heal 14% of max HP. It is also an order: Strike!, for no Command.', 'Сюди йдуть три війська. Одне несе прання. 200% шкоди вогнем. Ви й ваш загін відновлюєте 14% макс. ОЗ. А ще це наказ «Бий!», і Авторитету він не коштує.', 'Three armies are on their way. One of them is bringing laundry. 200% fire damage. You and your party heal 14% of max HP. It is also an order: Strike!, for no Command.'),
  ('Plant the Banner', 'Поставити стяг', 'Plant the Banner'),
  ('Here. No, a little to the left. The banner stands until you take it up. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and your orders reach everybody. It falls if you step back, or if an announced blow hits you while you are not defending. It costs 1 Command and no turn.', 'Отут. Ні, трохи лівіше. Стяг стоїть, доки ви його не заберете. За кожен хід, який він простояв, щонайбільше 5, ви й ваш загін завдаєте на 4% більше шкоди й отримуєте на 3% менше, а ваші накази чують усі. Він падає, якщо ви відступите або якщо оголошений удар влучить у вас, коли ви не захищаєтеся. Коштує 1 Авторитету й не забирає ходу.', 'Here. No, a little to the left. The banner stands until you take it up. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and your orders reach everybody. It falls if you step back, or if an announced blow hits you while you are not defending. It costs 1 Command and no turn.'),
  ('Charge!', 'В атаку!', 'Charge!'),
  ('You are running. You have a very large flag. You feel wonderful. You take the banner up and run with it: 40% of your attack for every turn it has stood. It takes no turn, and a new banner can be planted 3 turns later.', 'Ви біжите. У вас величезний прапор. Вам дуже добре. Ви забираєте стяг і біжите з ним: 40% вашої атаки за кожен хід, який він простояв. Хід на це не йде, а новий стяг можна поставити за 3 ходи.', 'You are running. You have a very large flag. You feel wonderful. You take the banner up and run with it: 40% of your attack for every turn it has stood. It takes no turn, and a new banner can be planted 3 turns later.'),
  ('Countermand', 'Відставити!', 'Countermand'),
  ('You say it in its own language, in the voice of its mother. The foe forgets the move it has announced and does not strike this turn. It costs 3 Command and no turn. In the ring your rival hits 40% softer in the next turn.', 'Ви кажете це його мовою, голосом його матері. Ворог забуває прийом, який оголосив, і цього ходу не б''є. Коштує 3 Авторитету й не забирає ходу. На арені суперник наступного ходу б''є на 40% слабше.', 'You say it in its own language, in the voice of its mother. The foe forgets the move it has announced and does not strike this turn. It costs 3 Command and no turn. In the ring your rival hits 40% softer in the next turn.'),
  ('Linebreaker', 'Проривник', 'Linebreaker'),
  ('Banner in the front line', 'Стяг у першій лаві', 'Banner in the front line'),
  ('Wherever you put the banner is the front. People come and stand by it, and then it moves forward.', 'Де ви поставили стяг, там і передова. Люди сходяться до нього, а потім він рушає вперед.', 'Wherever you put the banner is the front. People come and stand by it, and then it moves forward.'),
  ('Tactician', 'Тактик', 'Tactician'),
  ('A plan three turns long', 'План на три ходи', 'A plan three turns long'),
  ('You have a map, a pencil and an opinion about what happens next. It is annoying how often you are right.', 'У вас є мапа, олівець і думка про те, що буде далі. Аж прикро, як часто ви маєте рацію.', 'You have a map, a pencil and an opinion about what happens next. It is annoying how often you are right.'),
  ('Banneret', 'Хорунжий', 'Banneret'),
  ('You carry the flag. It is the heaviest thing on the field, and everybody else is allowed a sword.', 'Ви несете прапор. Важчого на полі немає нічого, а всі інші, бачте, з мечами.', 'You carry the flag. It is the heaviest thing on the field, and everybody else is allowed a sword.'),
  ('Lancer', 'Гусар', 'Lancer'),
  ('You were cavalry. The horse retired. You still run in the same way.', 'Ви були в кінноті. Кінь пішов на спочинок. Бігаєте ви й досі так само.', 'You were cavalry. The horse retired. You still run in the same way.'),
  ('Shieldcaptain', 'Щитник', 'Shieldcaptain'),
  ('You do not have a shield. You have eleven, and people attached to them.', 'Щита у вас немає. У вас їх одинадцять, і до кожного додається людина.', 'You do not have a shield. You have eleven, and people attached to them.'),
  ('Drillmaster', 'Муштрар', 'Drillmaster'),
  ('Again. No. Again. That was nearly it. Again.', 'Ще раз. Ні. Ще раз. Майже вийшло. Ще раз.', 'Again. No. Again. That was nearly it. Again.'),
  ('An army walks on its stomach. You have the key to the stomach.', 'Військо крокує животом. Ключ від живота у вас.', 'An army walks on its stomach. You have the key to the stomach.'),
  ('Strategist', 'Стратег', 'Strategist'),
  ('You won this fight last Tuesday, on a tablecloth, with two forks and a pea.', 'Ви виграли цей бій ще у вівторок, на скатертині, двома виделками й горошиною.', 'You won this fight last Tuesday, on a tablecloth, with two forks and a pea.'),
  ('Feinter', 'Дурисвіт', 'Feinter'),
  ('You were never going to do that. You were never going to do this either.', 'Цього ви робити й не збиралися. Цього, до речі, теж.', 'You were never going to do that. You were never going to do this either.'),
  ('Skirmisher', 'Застрільник', 'Skirmisher'),
  ('In, out, in again, and home before anybody has counted you.', 'Туди, назад, іще раз туди й додому, доки вас не порахували.', 'In, out, in again, and home before anybody has counted you.'),
  ('Spymaster', 'Вивідач', 'Spymaster'),
  ('You know what it had for breakfast, who cooked it, and where the cook is now.', 'Ви знаєте, що воно їло на сніданок, хто це готував і де тепер кухар.', 'You know what it had for breakfast, who cooked it, and where the cook is now.'),
  ('Signaller', 'Сигнальник', 'Signaller'),
  ('One flag is attack, two flags is retreat, three flags is laundry.', 'Один прапорець: наступ, два: відступ, три: прання.', 'One flag is attack, two flags is retreat, three flags is laundry.'),
  ('A Voice That Carries', 'Голос, який чути', 'A Voice That Carries'),
  ('Boots with a History', 'Чоботи з біографією', 'Boots with a History'),
  ('Never Asks Twice', 'Двічі не просить', 'Never Asks Twice'),
  ('Regimental Funds', 'Полкова каса', 'Regimental Funds'),
  ('Strong Wrists', 'Міцні зап''ястки', 'Strong Wrists'),
  ('Seen from Everywhere', 'Видно звідусіль', 'Seen from Everywhere'),
  ('Rides Without a Horse', 'Верхи без коня', 'Rides Without a Horse'),
  ('Does Not Brake', 'Не гальмує', 'Does Not Brake'),
  ('Sleeps Standing', 'Спить стоячи', 'Sleeps Standing'),
  ('Dented on Purpose', 'М''яте навмисно', 'Dented on Purpose'),
  ('Up Before the Cock', 'Встає раніше за півня', 'Up Before the Cock'),
  ('Whistle on a String', 'Свисток на мотузці', 'Whistle on a String'),
  ('Key to the Cellar', 'Ключ від льоху', 'Key to the Cellar'),
  ('Nothing Is Wasted', 'Нічого не пропадає', 'Nothing Is Wasted'),
  ('Ink on the Sleeve', 'Чорнило на рукаві', 'Ink on the Sleeve'),
  ('Reads Maps at Dinner', 'Читає мапи за обідом', 'Reads Maps at Dinner'),
  ('Honest Face', 'Чесне обличчя', 'Honest Face'),
  ('Three Hats', 'Три капелюхи', 'Three Hats'),
  ('Light Pack', 'Легкий клунок', 'Light Pack'),
  ('Knows the Back Way', 'Знає обхід', 'Knows the Back Way'),
  ('Forty Ears', 'Сорок вух', 'Forty Ears'),
  ('Burns the Letters', 'Палить листи', 'Burns the Letters'),
  ('Eyes on the Horizon', 'Очі на обрії', 'Eyes on the Horizon'),
  ('Lungs of Brass', 'Мідні легені', 'Lungs of Brass'),
  ('Long Pole', 'Довге держално', 'Long Pole'),
  ('They can see it from the river.', 'Його видно аж від річки.', 'They can see it from the river.'),
  ('Heavy Foot', 'Важка п''ята', 'Heavy Foot'),
  ('It took four people to pull it out. They did not manage.', 'Витягали вчотирьох. Не витягли.', 'It took four people to pull it out. They did not manage.'),
  ('Forward, All of You', 'Уперед, усі', 'Forward, All of You'),
  ('You turn round. They are all looking at you.', 'Ви озираєтеся. Усі дивляться на вас.', 'You turn round. They are all looking at you.'),
  ('First Through the Door', 'Першим у двері', 'First Through the Door'),
  ('It is an honour. They all say so, from behind you.', 'Це честь. Так кажуть усі, стоячи у вас за спиною.', 'It is an honour. They all say so, from behind you.'),
  ('Silk', 'Шовк', 'Silk'),
  ('Canvas', 'Парусина', 'Canvas'),
  ('Holes in the Flag', 'Дірки в прапорі', 'Holes in the Flag'),
  ('You will not let anybody mend them.', 'Зашивати ви нікому не даєте.', 'You will not let anybody mend them.'),
  ('Follow That', 'За ним', 'Follow That'),
  ('It Fits in a Pocket Now', 'Тепер воно влазить у кишеню', 'It Fits in a Pocket Now'),
  ('What is left of it. You still carry the pole.', 'Те, що лишилося. А держално ви носите й досі.', 'What is left of it. You still carry the pole.'),
  ('Where It Stands, We Stand', 'Де він, там і ми', 'Where It Stands, We Stand'),
  ('Somebody asked "why?" once. You put them next to it.', 'Хтось якось спитав «чому?». Ви поставили його поруч.', 'Somebody asked "why?" once. You put them next to it.'),
  ('Run-Up', 'Розгін', 'Run-Up'),
  ('Sudden', 'Зненацька', 'Sudden'),
  ('Lances Broken', 'Зламані списи', 'Lances Broken'),
  ('You keep the ends. There is a shed.', 'Уламки ви бережете. Є окремий сарай.', 'You keep the ends. There is a shed.'),
  ('Through and Out the Other Side', 'Наскрізь і назовні', 'Through and Out the Other Side'),
  ('He Eats Apples Now', 'Він тепер їсть яблука', 'He Eats Apples Now'),
  ('The horse. You visit on Sundays.', 'Кінь. Щонеділі ви до нього навідуєтеся.', 'The horse. You visit on Sundays.'),
  ('Too Late to Move', 'Уже не відскочити', 'Too Late to Move'),
  ('You saw it think about it.', 'Ви бачили, що воно про це подумало.', 'You saw it think about it.'),
  ('Overlap', 'Внакладку', 'Overlap'),
  ('Spikes on It', 'І зі шпичаками', 'Spikes on It'),
  ('Arrows Stuck in It', 'Стріли в ньому', 'Arrows Stuck in It'),
  ('You hang your washing on them.', 'Ви сушите на них білизну.', 'You hang your washing on them.'),
  ('Nobody Gets Past', 'Ніхто не пройде', 'Nobody Gets Past'),
  ('The Gap Is You', 'Щілина тепер ви', 'The Gap Is You'),
  ('Somebody has to be the door.', 'Комусь треба бути дверима.', 'Somebody has to be the door.'),
  ('Eleven Shields and One Umbrella', 'Одинадцять щитів і одна парасоля', 'Eleven Shields and One Umbrella'),
  ('It has saved more lives than the shields. It rains a lot.', 'Життів вона врятувала більше, ніж щити. Дощі тут часті.', 'It has saved more lives than the shields. It rains a lot.'),
  ('By Numbers', 'На раз-два', 'By Numbers'),
  ('By Heart', 'Напам''ять', 'By Heart'),
  ('Recruits Who Cried', 'Новобранці, що плакали', 'Recruits Who Cried'),
  ('They write to you. They have recruits of their own now.', 'Вони вам пишуть. Тепер у них свої новобранці.', 'They write to you. They have recruits of their own now.'),
  ('One More Time', 'Ще разочок', 'One More Time'),
  ('The Whistle Is Broken', 'Свисток зламався', 'The Whistle Is Broken'),
  ('Nobody has noticed. They run anyway.', 'Ніхто не помітив. Однаково біжать.', 'Nobody has noticed. They run anyway.'),
  ('Good. Again', 'Добре. Ще раз', 'Good. Again'),
  ('You said "good". They will tell their children.', 'Ви сказали «добре». Вони розкажуть дітям.', 'You said "good". They will tell their children.'),
  ('Bread', 'Хліб', 'Bread'),
  ('Butter', 'Масло', 'Butter'),
  ('Pots Scrubbed', 'Вишкребені казани', 'Pots Scrubbed'),
  ('Nobody else does the bottoms.', 'Дна ніхто, крім вас, не чистить.', 'Nobody else does the bottoms.'),
  ('There Is Enough', 'Вистачить усім', 'There Is Enough'),
  ('One Barrel You Do Not Open', 'Бочка, яку ви не відкриваєте', 'One Barrel You Do Not Open'),
  ('It says "for later" in your handwriting. You do not remember writing it.', 'На ній вашим почерком «на потім». Ви не пам''ятаєте, щоб писали.', 'It says "for later" in your handwriting. You do not remember writing it.'),
  ('The Last to Eat', 'Їсть останнім', 'The Last to Eat'),
  ('You say that you were not hungry. The pot knows.', 'Ви кажете, що не голодні. Казан знає правду.', 'You say that you were not hungry. The pot knows.'),
  ('Plan A', 'План А', 'Plan A'),
  ('It is the only one with drawings.', 'Єдиний, що з малюнками.', 'It is the only one with drawings.'),
  ('Plan B', 'План Б', 'Plan B'),
  ('It is Plan A, but louder.', 'Це план А, тільки гучніше.', 'It is Plan A, but louder.'),
  ('Everything Is Connected', 'Усе пов''язано', 'Everything Is Connected'),
  ('With string. Red string.', 'Ниткою. Червоною.', 'With string. Red string.'),
  ('No Plan Survives', 'Жоден план не виживає', 'No Plan Survives'),
  ('The first contact is always the hardest.', 'Перша зустріч завжди найважча.', 'The first contact is always the hardest.'),
  ('Long Game', 'Далекий розрахунок', 'Long Game'),
  ('Short Game', 'Близький розрахунок', 'Short Game'),
  ('Tablecloths Ruined', 'Зіпсовані скатертини', 'Tablecloths Ruined'),
  ('The inn keeps them. They have started to frame them.', 'Корчма їх зберігає. Останні вже в рамках.', 'The inn keeps them. They have started to frame them.'),
  ('All According to Plan', 'Усе за планом', 'All According to Plan'),
  ('A Drawer Full of Plans', 'Шухляда, повна планів', 'A Drawer Full of Plans'),
  ('One of them is for this drawer.', 'Один із них якраз для цієї шухляди.', 'One of them is for this drawer.'),
  ('Nothing Left to Decide', 'Вирішувати вже нічого', 'Nothing Left to Decide'),
  ('You go home before the end. You know the end.', 'Ви йдете додому, не дочекавшись кінця. Кінець ви знаєте.', 'You go home before the end. You know the end.'),
  ('Bluff', 'Блеф', 'Bluff'),
  ('Double Bluff', 'Подвійний блеф', 'Double Bluff'),
  ('Battles That Were Elsewhere', 'Битви, що були не там', 'Battles That Were Elsewhere'),
  ('They are still waiting at the bridge.', 'Вони досі чекають біля мосту.', 'They are still waiting at the bridge.'),
  ('You Believed Me', 'Ви мені повірили', 'You Believed Me'),
  ('The Fourth Hat', 'Четвертий капелюх', 'The Fourth Hat'),
  ('Nobody has seen you in it. You have asked.', 'Ніхто вас у ньому не бачив. Ви питали.', 'Nobody has seen you in it. You have asked.'),
  ('It Was the Truth All Along', 'Увесь час це була правда', 'It Was the Truth All Along'),
  ('That is what makes it a good one.', 'Тим вона й хороша.', 'That is what makes it a good one.'),
  ('Hit', 'Удар', 'Hit'),
  ('Run', 'Тікати', 'Run'),
  ('Doors You Left Open', 'Незачинені двері', 'Doors You Left Open'),
  ('There is a draught all over the valley.', 'Протяг гуляє по всій долині.', 'There is a draught all over the valley.'),
  ('Gone Already', 'Вас уже нема', 'Gone Already'),
  ('They Counted Forty', 'Нарахували сорок', 'They Counted Forty'),
  ('There was one of you, and a dog.', 'Були ви, і був собака.', 'There was one of you, and a dog.'),
  ('Back for the Hat', 'Повернутися по капелюха', 'Back for the Hat'),
  ('It is a good hat.', 'Хороший капелюх.', 'It is a good hat.'),
  ('Names', 'Імена', 'Names'),
  ('Places', 'Місця', 'Places'),
  ('Secrets Kept', 'Збережені таємниці', 'Secrets Kept'),
  ('You have forgotten which of them were yours.', 'Котрі з них ваші, ви вже й забули.', 'You have forgotten which of them were yours.'),
  ('It Was Always You', 'Це завжди були ви', 'It Was Always You'),
  ('The Cook Works for You', 'Кухар працює на вас', 'The Cook Works for You'),
  ('So does the breakfast.', 'Сніданок теж.', 'So does the breakfast.'),
  ('Page One Is Missing', 'Бракує першої сторінки', 'Page One Is Missing'),
  ('You know where it is. You are the only one.', 'Де вона, знаєте лише ви.', 'You know where it is. You are the only one.'),
  ('Flags', 'Прапорці', 'Flags'),
  ('Smoke', 'Дим', 'Smoke'),
  ('Messages That Arrived', 'Звістки, що дійшли', 'Messages That Arrived'),
  ('You are more proud of the ones that did not.', 'Більше ви пишаєтеся тими, що не дійшли.', 'You are more proud of the ones that did not.'),
  ('Message Received', 'Прийнято', 'Message Received'),
  ('Somebody Waved Back', 'Хтось помахав у відповідь', 'Somebody Waved Back'),
  ('From the hill with nobody on it.', 'З пагорба, де нікого немає.', 'From the hill with nobody on it.'),
  ('Still Sending', 'Досі передаєте', 'Still Sending'),
  ('The war ended. The bugle has not been told.', 'Війна скінчилася. Сурмі ще не казали.', 'The war ended. The bugle has not been told.'),
  ('Hold Formation', 'Тримати стрій', 'Hold Formation'),
  ('You strike back for 60% of your attack and a shield worth 8% of your health goes up.', 'Ви б''єте у відповідь на 60% вашої атаки, і здіймається щит у 8% вашого здоров''я.', 'You strike back for 60% of your attack and a shield worth 8% of your health goes up.'),
  ('There is a line. It is behind the foe now.', 'Стрій є. Просто тепер він уже за спиною у ворога.', 'There is a line. It is behind the foe now.'),
  ('Get Down!', 'Лягай!', 'Get Down!'),
  ('The blow is halved, the foe is left Off balance and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Втрата рівноваги», а ви відновлюєте 6% мани.', 'The blow is halved, the foe is left Off balance and you recover 6% of your mana.'),
  ('Everybody gets down. The foe is still standing.', 'Усі лежать. Стоїть лише ворог.', 'Everybody gets down. The foe is still standing.'),
  ('On Your Feet', 'Підйом!', 'On Your Feet'),
  ('Whoever it is recovers 12% of their health, and a shield worth 14% goes up.', 'Хто б це не був, відновлює 12% здоров''я, і здіймається щит у 14%.', 'Whoever it is recovers 12% of their health, and a shield worth 14% goes up.'),
  ('Lying down was not in the orders.', 'Лежати ніхто не наказував.', 'Lying down was not in the orders.'),
  ('Holding It Straight', 'Тримати рівно', 'Holding It Straight'),
  ('Linebreaker only. More defense.', 'Лише для Проривника. Більше захисту.', 'Linebreaker only. More defense.'),
  ('Sharpening Pencils', 'Гострити олівці', 'Sharpening Pencils'),
  ('Tactician only. Stronger skills.', 'Лише для Тактика. Сильніші вміння.', 'Tactician only. Stronger skills.'),
  ('Study: A Voice That Carries', 'Вивчення: Голос, який чути', 'Study: A Voice That Carries'),
  ('The bonuses of the A Voice That Carries mastery grow while you wear it.', 'Бонуси майстерності «Голос, який чути» зростають, поки ви її носите.', 'The bonuses of the A Voice That Carries mastery grow while you wear it.'),
  ('Study: Boots with a History', 'Вивчення: Чоботи з біографією', 'Study: Boots with a History'),
  ('The bonuses of the Boots with a History mastery grow while you wear it.', 'Бонуси майстерності «Чоботи з біографією» зростають, поки ви її носите.', 'The bonuses of the Boots with a History mastery grow while you wear it.'),
  ('Study: Never Asks Twice', 'Вивчення: Двічі не просить', 'Study: Never Asks Twice'),
  ('The bonuses of the Never Asks Twice mastery grow while you wear it.', 'Бонуси майстерності «Двічі не просить» зростають, поки ви її носите.', 'The bonuses of the Never Asks Twice mastery grow while you wear it.'),
  ('Study: Regimental Funds', 'Вивчення: Полкова каса', 'Study: Regimental Funds'),
  ('The bonuses of the Regimental Funds mastery grow while you wear it.', 'Бонуси майстерності «Полкова каса» зростають, поки ви її носите.', 'The bonuses of the Regimental Funds mastery grow while you wear it.'),
  ('Carries the Drum', 'Носить барабан', 'Carries the Drum'),
  ('Knows Its Place in Line', 'Знає своє місце в строю', 'Knows Its Place in Line'),
  ('Marches in Step', 'Крокує в ногу', 'Marches in Step'),
  ('Shares the Soup', 'Ділиться юшкою', 'Shares the Soup'),
  ('Every Fourth Step', 'Кожен четвертий крок', 'Every Fourth Step'),
  ('Yes, Sir', 'Слухаюсь', 'Yes, Sir'),
  ('Skill, every 5 turns: does what it is told, for 200% damage.', 'Уміння, кожні 5 ходів: робить, що сказано, на 200% шкоди.', 'Skill, every 5 turns: does what it is told, for 200% damage.'),
  ('Medal on a Ribbon', 'Медаль на стрічці', 'Medal on a Ribbon'),
  ('Good with Maps', 'Тямить у мапах', 'Good with Maps'),
  ('Listens at Doors', 'Слухає під дверима', 'Listens at Doors'),
  ('Two Signals', 'Два сигнали', 'Two Signals'),
  ('Points at Things', 'Показує лапою', 'Points at Things'),
  ('Reserve', 'Резерв', 'Reserve'),
  ('Brings the Dispatches', 'Приносить донесення', 'Brings the Dispatches'),
  ('Skill, every 5 turns: brings good news and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить добрі новини й зцілює вас на 10%.', 'Skill, every 5 turns: brings good news and heals you for 10%.'),
  ('Second in Command', 'Права рука', 'Second in Command'),
  ('Lost Drummer', 'Загублений Барабанщик', 'Lost Drummer'),
  ('Has been drumming the advance for eleven years. The army turned left. Nobody told him.', 'Одинадцять років вибиває наступ. Військо повернуло ліворуч. Йому не сказали.', 'Has been drumming the advance for eleven years. The army turned left. Nobody told him.'),
  ('Marshal trainer', 'Наставник маршалів', 'Marshal trainer'),
  ('A yard with a flagpole and nine geese in two rows. The geese are better at it than you.', 'Подвір''я зі щоглою й дев''ять гусей у два ряди. У гусей виходить краще, ніж у вас.', 'A yard with a flagpole and nine geese in two rows. The geese are better at it than you.'),
  ('Nine Geese and You', 'Дев''ять гусей і ви', 'Nine Geese and You'),
  ('Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.', 'Рівніше. Уже рівно? Тоді вище. Я Агата Гучна, а це моє військо. Дев''ять гусей. Ще жодної поразки, бо ніхто не наважувався. До їхньої кукурудзи внадилися щури. Приберіть із поля п''ятьох, і кричіть при цьому. Я хочу чути вас аж звідси. Якщо горло дере, а ви всміхаєтеся, повертайтеся, дам прапор. А якщо вам ніяково, то Вартові далі по вулиці, і вони дуже тихі люди.', 'Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.'),
  ('Banner Spear', 'Спис зі стягом', 'Banner Spear'),
  ('Two-handed: a long spear with a flag under the point. It hits with your Strength, gives 2% dodge, and strikes a foe that steps in for half a blow. Reach 2.', 'Дворучний: довгий спис із прапором під вістрям. Б''є вашою Силою, дає 2% ухилення й зустрічає ворога, що підступає, на половину удару. Досяжність 2.', 'Two-handed: a long spear with a flag under the point. It hits with your Strength, gives 2% dodge, and strikes a foe that steps in for half a blow. Reach 2.'),
  ('Banner spears', 'Списи зі стягом', 'Banner spears'),
  ('Banner spears, for the Marshal.', 'Списи зі стягом, для Маршала.', 'Banner spears, for the Marshal.'),
  ('Village Banner Spear', 'Сільський спис зі стягом', 'Village Banner Spear'),
  ('Militia Banner Spear', 'Ополченський спис зі стягом', 'Militia Banner Spear'),
  ('Company Banner Spear', 'Ротний спис зі стягом', 'Company Banner Spear'),
  ('Regimental Banner Spear', 'Полковий спис зі стягом', 'Regimental Banner Spear'),
  ('Royal Banner Spear', 'Королівський спис зі стягом', 'Royal Banner Spear'),
  ('Crimson Banner Spear', 'Багряний спис зі стягом', 'Crimson Banner Spear'),
  ('Gilded Banner Spear', 'Позолочений спис зі стягом', 'Gilded Banner Spear'),
  ('Storm-Torn Banner Spear', 'Буремний спис зі стягом', 'Storm-Torn Banner Spear'),
  ('Undefeated Banner Spear', 'Непереможний спис зі стягом', 'Undefeated Banner Spear'),
  ('Last Stand Banner Spear', 'Останній спис зі стягом', 'Last Stand Banner Spear'),
  ('The higher the plume, the easier you are to follow. Also to hit.', 'Що вище перо, то легше йти за вами. І влучати теж.', 'The higher the plume, the easier you are to follow. Also to hit.'),
  ('Goose Plumed Helm', 'Гусячий шолом із пером', 'Goose Plumed Helm'),
  ('Rooster Plumed Helm', 'Півнячий шолом із пером', 'Rooster Plumed Helm'),
  ('Crow Plumed Helm', 'Воронячий шолом із пером', 'Crow Plumed Helm'),
  ('Pheasant Plumed Helm', 'Фазанячий шолом із пером', 'Pheasant Plumed Helm'),
  ('Heron Plumed Helm', 'Чаплиний шолом із пером', 'Heron Plumed Helm'),
  ('Hawk Plumed Helm', 'Яструбиний шолом із пером', 'Hawk Plumed Helm'),
  ('Swan Plumed Helm', 'Лебединий шолом із пером', 'Swan Plumed Helm'),
  ('Eagle Plumed Helm', 'Орлиний шолом із пером', 'Eagle Plumed Helm'),
  ('Peacock Plumed Helm', 'Павиний шолом із пером', 'Peacock Plumed Helm'),
  ('Phoenix Plumed Helm', 'Феніксів шолом із пером', 'Phoenix Plumed Helm'),
  ('Broom with a Flag', 'Мітла з прапорцем', 'Broom with a Flag'),
  ('The flag is a sock. Salute it.', 'Прапорець: шкарпетка. Честь віддавати обов''язково.', 'The flag is a sock. Salute it.'),
  ('Sunday Parade', 'Недільний парад', 'Sunday Parade'),
  ('It only comes out when it is not raining.', 'Дістають, лише коли немає дощу.', 'It only comes out when it is not raining.'),
  ('The Whole Village Is Behind You', 'Усе село за вами', 'The Whole Village Is Behind You'),
  ('About two miles behind you.', 'Десь миль за дві.', 'About two miles behind you.'),
  ('White Flag, Washed Red', 'Білий прапор, пратий з червоним', 'White Flag, Washed Red'),
  ('It was a mistake. It won the war.', 'Сталося випадково. І виграло війну.', 'It was a mistake. It won the war.'),
  ('Turn Left at the Mill', 'Біля млина ліворуч', 'Turn Left at the Mill'),
  ('The embroidery is an order. It is a very old order.', 'Вишитий наказ. Дуже давній наказ.', 'The embroidery is an order. It is a very old order.'),
  ('Borrowed Colours', 'Позичені кольори', 'Borrowed Colours'),
  ('They will want them back.', 'Їх іще попросять назад.', 'They will want them back.'),
  ('Nobody Ran', 'Ніхто не втік', 'Nobody Ran'),
  ('Nobody else was there, but it is still true.', 'Нікого, правда, й не було. Але це правда.', 'Nobody else was there, but it is still true.'),
  ('The Drum Got Here First', 'Барабан дійшов першим', 'The Drum Got Here First'),
  ('There is a dent in the pole where it was right.', 'На держалні вм''ятина. Там він мав рацію.', 'There is a dent in the pole where it was right.'),
  ('Thirteen Buttons', 'Тринадцять ґудзиків', 'Thirteen Buttons'),
  ('One from every coat that did not come home.', 'По одному з кожної шинелі, що не повернулася.', 'One from every coat that did not come home.'),
  ('Hill Number Nine', 'Висота дев''ять', 'Hill Number Nine'),
  ('It has been taken eleven times. It is a nice hill.', 'Її брали одинадцять разів. Гарний пагорб.', 'It has been taken eleven times. It is a nice hill.'),
  ('Orders from Nobody', 'Наказ нізвідки', 'Orders from Nobody'),
  ('Sealed, stamped, and blank inside.', 'Запечатаний, з гербом, а всередині порожньо.', 'Sealed, stamped, and blank inside.'),
  ('After You, General', 'Після вас, генерале', 'After You, General'),
  ('He went. It was the last time he was asked.', 'Він пішов. Більше його не просили.', 'He went. It was the last time he was asked.'),
  ('What They Followed', 'За чим вони йшли', 'What They Followed'),
  ('The cloth is gone. They still follow the pole.', 'Полотна вже немає. За держалном ідуть і досі.', 'The cloth is gone. They still follow the pole.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
