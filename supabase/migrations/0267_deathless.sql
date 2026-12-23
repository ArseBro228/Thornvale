-- v0.35.7 "The Deathless": the sixteenth class, and the first that is on no list. A hero has to find it.
--   secret    characters.secrets: the hidden classes a hero has found; secret_firsts: who found one before everybody else. What has to be done for it is written only here:
--             lose to the same boss three times, then beat it at night, alone and with nothing from the belt. Until then nobody is told that there is anything to find.
--   crest     the start of the class in the shared tree (w_start_deathless) lies outside, past the Grave Legion. Two small nodes that everybody can see lead there and end at
--             nothing; a hero who knows the secret sees the crest behind them, walks there and may take the class (take_crest). No trainer teaches it.
--   body      a Deathless has candles (3). Once a turn, for no turn, they step out of the body or back into it. Outside: blows go through them, they hit harder, they have no
--             hands for Defend or the belt, nothing heals them, and a candle goes out for every turn that ends there. In the body a candle lights again every four turns.
--   death     a killing blow only takes the body while a candle burns. The ghost fights on as long as the candles do; a kill brings the body back.
--   subclass  Revenant: blows from outside fill the Breath; at 100 the body gets up by itself, and every time leaves a scar that makes the hero stronger. Tear Loose.
--             Ferryman: every turn outside leaves a Coin on the foe; a hero who steps back in collects them. The Crossing.
-- New keys in skills.fx: out: x, toll: x, gone: x, snuff: x, wick: n, coin: n, breath: n, slip: 1; for the two skills at hand: tear: 1, cross: 1.
-- New keys on the mechanic (h_state.cm): wk (candles that burn), wm (candles there are), wt (turns in the body since the last one was lit), gh (1: outside), bh (health of the
--   body while the hero is outside), bo (1: the body is down), bn (1: it fell just now, the turn does not count), gs (turn of the last step), sc (scars), ru (how often the body
--   got up by itself), n (Breath or Coins), rg (1: in the ring). While the hero is outside, hero_hp stands at its full value: nothing is there that could be hurt or healed.
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/deathless.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A sixteenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''augur''::text%' and pg_get_constraintdef(oid) not like '%''deathless''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''augur''::text', '''augur''::text, ''deathless''::text'));
  end loop;
end $$;
select pg_temp.patch('public.skill_tags(public.skills)', '''stop'', ''repay'', ''recall'', ''redeal'']', '''stop'', ''repay'', ''recall'', ''redeal'', ''cross'']');
select pg_temp.patch('public.skill_tags(public.skills)', '''written'', ''toss'', ''sure'']', '''written'', ''toss'', ''sure'', ''tear'']');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------

-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('revenant', 'deathless', 'Revenant', 'Gets up again', 'They have buried you three times. The third time you helped.', '{"dmg_pct":0.12,"tenacity":0.03}', 31),
('ferryman', 'deathless', 'Ferryman', 'Takes everybody across', 'The boat leaves when it is full. It is nearly always full.', '{"dmg_pct":0.05,"hp_pct":0.05,"spen":0.03}', 32)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('digger', 'deathless', 'Digger', 'You know every inch of the ground from below.', 1, 'revenant'),
('bogbody', 'deathless', 'Bogbody', 'The bog keeps things fresh. You are the proof.', 2, 'revenant'),
('patchwork', 'deathless', 'Patchwork', 'Most of you is yours. You have stopped checking which part.', 3, 'revenant'),
('headless', 'deathless', 'Headless', 'You left it somewhere. It will be where you last had it on.', 4, 'revenant'),
('scarecrow', 'deathless', 'Scarecrow', 'You stand in a field and nobody comes. It is not what you wanted from death.', 5, 'revenant'),
('tollkeeper', 'deathless', 'Tollkeeper', 'Two coins. No, those two were for getting in.', 1, 'ferryman'),
('riverman', 'deathless', 'Riverman', 'The river has no name. It answers to you.', 2, 'ferryman'),
('mourner', 'deathless', 'Mourner', 'You cry at every funeral. You are usually the reason for it.', 3, 'ferryman'),
('candlemaker', 'deathless', 'Candlemaker', 'Everybody has a candle somewhere. You made most of them. Some are short.', 4, 'ferryman'),
('coffinmaker', 'deathless', 'Coffinmaker', 'You never have to ask people their size. It makes them nervous.', 5, 'ferryman')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (60)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('first_shovel', 'deathless', 'First Shovel', 'The ground is soft today. So is the foe. 150% damage.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('loose_earth', 'deathless', 'Loose Earth', 'Straight into the eyes. You have had worse in yours. 130% damage. The foe hits 20% softer for 3 turns.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 1.3, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('light_one_for_me', 'deathless', 'Light One for Me', 'Nobody did. You brought your own. You gain a shield of 10% of max HP. Lights one of your candles again.', 10, 7, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.1, 1, 'arcane', null, false, null, 0, 0, null, '{"wick":1}'),
('through_the_wall', 'deathless', 'Through the Wall', 'Doors are for people with elbows. 150% shadow damage. +60% while you are out of your body.', 15, 6, 15, 'class', null, 'physical', 24, 1142, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"out":0.6}'),
('a_cold_handshake', 'deathless', 'A Cold Handshake', 'You are pleased to meet them. They are not. 140% frost damage. Then 35% more every turn for 3 turns.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('what_the_body_forgot', 'deathless', 'What the Body Forgot', 'To breathe in. There. And out. You heal 22% of max HP. It sheds your bleeding, burning and poison.', 30, 8, 30, 'class', null, 'support', 50, 3463, true, 0, 1, false, false, 0.22, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"cleanse":1}'),
('six_feet', 'deathless', 'Six Feet', 'You measure it with the foe. 170% damage. The foe misses its next attack.', 38, 9, 38, 'class', null, 'physical', 45, 5055, true, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('blow_out_the_candle', 'deathless', 'Blow Out the Candle', 'It gets dark. Then something hits you, says the foe. 170% shadow damage. If you have more than one candle, one goes out for it: +110%.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"snuff":1.1}'),
('still_here', 'deathless', 'Still Here', 'You have been told about it. You were busy. 170% shadow damage. Up to +120%, the more health your body has lost.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"gone":1.2}'),
('the_last_shift', 'deathless', 'The Last Shift', 'It ends when everybody is lying down. You are the only one who gets up again. 210% shadow damage. Then 35% more every turn for 3 turns. +50% while you are out of your body.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"out":0.5}'),
('not_today_either', 'deathless', 'Not Today Either', 'You say it every time. So far you have been right. 150% damage. +15 Breath.', 10, 5, 70, 'role', null, 'physical', 20, 597, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'revenant', '{"breath":15}'),
('fingernails', 'deathless', 'Fingernails', 'They keep growing. Nobody tells you that before. 3 hits of 55%.', 13, 5, 73, 'role', null, 'physical', 20, 909, false, 0.55, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'revenant', '{}'),
('the_first_breath', 'deathless', 'The First Breath', 'It hurts. It is supposed to. 140% shadow damage. You drain 20% of the damage as HP. +20 Breath.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, 'revenant', '{"breath":20}'),
('up_you_get', 'deathless', 'Up You Get', 'You say it to yourself. It works about half of the time. 160% shadow damage. Up to +90%, the more health your body has lost.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'revenant', '{"gone":0.9}'),
('exact_change_please', 'deathless', 'Exact Change, Please', 'You do not give any back. It would be a precedent. 140% damage. Leaves a Coin on the foe.', 10, 5, 70, 'role', null, 'physical', 20, 597, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'ferryman', '{"coin":1}'),
('the_boat_rocks', 'deathless', 'The Boat Rocks', 'Sit down. No, in the middle. 150% frost damage. The foe hits 20% softer for 3 turns.', 13, 5, 73, 'role', null, 'physical', 20, 909, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, 'ferryman', '{}'),
('mind_the_step', 'deathless', 'Mind the Step', 'There is no step. That is the point of the warning. 140% shadow damage. Then you step out of your body, if a candle burns.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'ferryman', '{"slip":1}'),
('everybody_pays', 'deathless', 'Everybody Pays', 'Kings have tried it with credit. 140% shadow damage. +20% for each Coin on the foe.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'ferryman', '{"toll":0.2}'),
('straight_edges', null, 'Straight Edges', 'It is a matter of pride. Nobody has ever seen them from your side. 160% damage. Then 30% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'digger', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('mind_the_roots', null, 'Mind the Roots', 'You did not mean the roots of the tree. 3 hits of 60%.', 26, 6, 126, 'subclass', 'digger', 'physical', 34, 2755, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('a_stone_on_top', null, 'A Stone on Top', 'It has a name on it already. You had some time. 170% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'digger', 'physical', 46, 4034, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('overtime', null, 'Overtime', 'You are not paid for this one. You enjoy it. 200% shadow damage. Up to +100%, the more health your body has lost.', 40, 9, 140, 'subclass', 'digger', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"gone":1}'),
('peat_under_the_nails', null, 'Peat Under the Nails', 'It has been there since before the calendar. 140% poison damage. Then 40% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'bogbody', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('come_in_it_is_warm', null, 'Come In, It Is Warm', 'It is not warm. It is only very slow. 160% poison damage. The foe hits 20% softer for 3 turns.', 26, 6, 126, 'subclass', 'bogbody', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('something_holds_your_foot', null, 'Something Holds Your Foot', 'It is you. You are also the one who says so. 170% damage. You drain 25% of the damage as HP.', 33, 7, 133, 'subclass', 'bogbody', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('a_thousand_years_of_rain', null, 'A Thousand Years of Rain', 'All of it was kept. 190% poison damage. Then 45% more every turn for 3 turns. +20 Breath.', 40, 9, 140, 'subclass', 'bogbody', 'physical', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 3, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{"breath":20}'),
('one_more_stitch', null, 'One More Stitch', 'You bite off the thread. The thread bites back. You heal 14% of max HP. +15 Breath.', 20, 5, 120, 'subclass', 'patchwork', 'support', 22, 1810, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"breath":15}'),
('the_wrong_arm', null, 'The Wrong Arm', 'It is stronger than the old one. It has its own opinions. 160% damage. Up to +90%, the more health your body has lost.', 26, 6, 126, 'subclass', 'patchwork', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"gone":0.9}'),
('pull_the_thread', null, 'Pull the Thread', 'Not yours. You learned that one the hard way. 160% damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'patchwork', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('good_as_new', null, 'Good as New', 'Nobody has ever seen new. That helps. 190% shadow damage. The foe misses its next attack. +20 Breath.', 40, 9, 140, 'subclass', 'patchwork', 'physical', 65, 5488, true, 1.9, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"breath":20}'),
('lend_me_yours', null, 'Lend Me Yours', 'You will bring it back. When you find the other one. 160% damage. If you have more than one candle, one goes out for it: +80%.', 20, 5, 120, 'subclass', 'headless', 'physical', 22, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"snuff":0.8}'),
('the_pumpkin', null, 'The Pumpkin', 'It is not a good likeness. It is on fire, too. 150% fire damage. Then 35% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'headless', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('look_no_hat', null, 'Look, No Hat', 'They look. That is all the time you need. 170% fire damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'headless', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('heads_will_roll', null, 'Heads Will Roll', 'You know where to. You have been there to look. 180% fire damage. 300% on a foe under 30% HP.', 40, 9, 140, 'subclass', 'headless', 'physical', 65, 5488, true, 1.8, 1, false, false, 0, 0, 0, 0, 0.3, 3, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{}'),
('arms_out', null, 'Arms Out', 'It looks silly. It has never failed. You defend this turn. You gain a shield of 14% of max HP. +15 Breath.', 20, 5, 120, 'subclass', 'scarecrow', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.14, 1, 'physical', null, false, null, 0, 0, null, '{"breath":15}'),
('three_hundred_crows', null, 'Three Hundred Crows', 'You were supposed to keep them off. You made friends. 4 hits of 55% shadow.', 26, 6, 126, 'subclass', 'scarecrow', 'physical', 34, 2755, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('straw_in_the_eyes', null, 'Straw in the Eyes', 'It is not the straw. It is what was in it. 170% damage. The foe hits 25% softer for 3 turns.', 33, 7, 133, 'subclass', 'scarecrow', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('it_moved', null, 'It Moved', 'Only a little. Only when they looked away. 200% shadow damage. The foe misses its next attack.', 40, 9, 140, 'subclass', 'scarecrow', 'physical', 65, 5488, true, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('anything_to_declare', null, 'Anything to Declare', 'One sword, in the stomach. You write it down. 150% damage. Then 35% more every turn for 3 turns. Leaves a Coin on the foe.', 20, 5, 120, 'subclass', 'tollkeeper', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"coin":1}'),
('a_late_fee', null, 'A Late Fee', 'They should have died on Monday. 150% damage. +22% for each Coin on the foe.', 26, 6, 126, 'subclass', 'tollkeeper', 'physical', 34, 2755, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"toll":0.22}'),
('the_gate_comes_down', null, 'The Gate Comes Down', 'You had said that it would. Quietly. 170% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'tollkeeper', 'physical', 46, 4034, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('paid_in_full', null, 'Paid in Full', 'You give them a receipt. It is very small and very final. 190% shadow damage. Leaves 2 Coins on the foe.', 40, 9, 140, 'subclass', 'tollkeeper', 'physical', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"coin":2}'),
('still_water', null, 'Still Water', 'It is quite still. It is what is under it that moves. 150% frost damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'riverman', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('pull_harder', null, 'Pull Harder', 'You are speaking to the oar. It is the only one that listens. 160% frost damage. +60% while you are out of your body.', 26, 6, 126, 'subclass', 'riverman', 'physical', 34, 2755, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"out":0.6}'),
('no_other_bank', null, 'No Other Bank', 'You tell them halfway across. It is kinder. 170% shadow damage. The foe hits 25% softer for 3 turns.', 33, 7, 133, 'subclass', 'riverman', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('the_whole_river', null, 'The Whole River', 'It stands up. It has wanted to for a long time. 200% frost damage. The foe misses its next attack.', 40, 9, 140, 'subclass', 'riverman', 'physical', 65, 5488, true, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'frost', null, false, null, 0, 0, null, '{}'),
('two_minutes_of_silence', null, 'Two Minutes of Silence', 'You use them. The foe was thinking about somebody. 150% shadow damage. The foe hits 25% softer for 3 turns.', 20, 5, 120, 'subclass', 'mourner', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('you_were_so_young', null, 'You Were So Young', 'The foe is not dead yet. You like to be early. 140% shadow damage. Then 40% more every turn for 3 turns.', 26, 6, 126, 'subclass', 'mourner', 'physical', 34, 2755, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('a_wet_handkerchief', null, 'A Wet Handkerchief', 'It is for you. It is always for you. You heal 15% of max HP. Leaves a Coin on the foe.', 33, 7, 133, 'subclass', 'mourner', 'support', 46, 4034, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"coin":1}'),
('everybody_speaks_well_of_you', null, 'Everybody Speaks Well of You', 'From now on. 200% shadow damage. You drain 25% of the damage as HP.', 40, 9, 140, 'subclass', 'mourner', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('hot_wax', null, 'Hot Wax', 'It does not hurt after a while. It is the while that hurts. 150% fire damage. Then 35% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'candlemaker', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('another_box_of_them', null, 'Another Box of Them', 'They were on sale. That should have told you something. You hit 18% harder for 3 turns. Lights one of your candles again.', 26, 6, 126, 'subclass', 'candlemaker', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.18, 3, null, '{"wick":1}'),
('at_both_ends', null, 'At Both Ends', 'Yours, naturally. 160% fire damage. If you have more than one candle, one goes out for it: +100%.', 33, 7, 133, 'subclass', 'candlemaker', 'physical', 46, 4034, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{"snuff":1}'),
('ten_thousand_little_lights', null, 'Ten Thousand Little Lights', 'You know whose they are. You blow. 200% fire damage. +50% while you are out of your body. Leaves a Coin on the foe.', 40, 9, 140, 'subclass', 'candlemaker', 'physical', 65, 5488, true, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"out":0.5,"coin":1}'),
('just_your_size', null, 'Just Your Size', 'You had it ready. You have had it ready for years. 150% damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'coffinmaker', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('try_the_lid', null, 'Try the Lid', 'It is quiet in there. You stay a little longer than you need to. You defend this turn. You gain a shield of 18% of max HP.', 26, 6, 126, 'subclass', 'coffinmaker', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.18, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('four_nails', null, 'Four Nails', 'The fifth is for the picture. 4 hits of 50%. Leaves a Coin on the foe.', 33, 7, 133, 'subclass', 'coffinmaker', 'physical', 46, 4034, false, 0.5, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"coin":1}'),
('solid_oak', null, 'Solid Oak', 'They do not make them like this any more. You do. 180% damage. The foe misses its next attack. You gain a shield of 10% of max HP.', 40, 9, 140, 'subclass', 'coffinmaker', 'physical', 65, 5488, true, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.1, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('tear_loose', 'deathless', 'Tear Loose', 'You are attached to your body. This is how you stop. You tear yourself out of your body and strike the foe for 40% of your attack, and for up to 160% more, the more health your body has lost. If you are out already, you only strike. It costs no turn.', 10, 5, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, 'revenant', '{"tear":1}'),
('the_crossing', 'deathless', 'The Crossing', 'It is not far. It only feels far on the way back. You blow out a candle, step out of your body and take the foe with you: it does not strike this turn, and you leave 2 Coins on it. You need two candles. It costs no turn.', 10, 8, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, 'ferryman', '{"cross":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_does_not_need_the_oil', 'deathless', null, 'Does Not Need the Oil', '{"atk_pct":0.1,"hp_pct":0.06}', 0),
('m_a_good_place_to_lie_down', 'deathless', null, 'A Good Place to Lie Down', '{"hp_pct":0.14,"res_all":0.04}', 1),
('m_nobody_is_counting', 'deathless', null, 'Nobody Is Counting', '{"skill_pct":0.15,"crit_dmg":0.15,"heal_power":-0.1}', 2),
('m_buried_with_it', 'deathless', null, 'Buried with It', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_calluses', 'deathless', 'digger', 'Calluses', '{"atk_pct":0.1,"hp_pct":0.05}', 4),
('m_knows_what_is_under_there', 'deathless', 'digger', 'Knows What Is Under There', '{"pen":0.06,"crit":0.02}', 5),
('m_well_preserved', 'deathless', 'bogbody', 'Well Preserved', '{"hp_pct":0.1,"res_all":0.04}', 6),
('m_drinks_with_the_roots', 'deathless', 'bogbody', 'Drinks with the Roots', '{"lifesteal":0.04,"hp_pct":0.05}', 7),
('m_double_seam', 'deathless', 'patchwork', 'Double Seam', '{"hp_pct":0.1,"def_pct":0.05}', 8),
('m_two_left_hands', 'deathless', 'patchwork', 'Two Left Hands', '{"atk_pct":0.1,"double_strike":0.03}', 9),
('m_cannot_be_told', 'deathless', 'headless', 'Cannot Be Told', '{"crit":0.04,"res_all":0.03}', 10),
('m_a_lighter_rider', 'deathless', 'headless', 'A Lighter Rider', '{"crit_dmg":0.25,"dodge":0.02}', 11),
('m_nothing_to_hit', 'deathless', 'scarecrow', 'Nothing to Hit', '{"dodge":0.04,"hp_pct":0.05}', 12),
('m_bad_for_business', 'deathless', 'scarecrow', 'Bad for Business', '{"weaken":0.08,"atk_pct":0.05}', 13),
('m_counts_by_ear', 'deathless', 'tollkeeper', 'Counts by Ear', '{"crit":0.04,"gold_pct":0.1}', 14),
('m_bites_every_coin', 'deathless', 'tollkeeper', 'Bites Every Coin', '{"pen":0.06,"crit":0.02}', 15),
('m_wet_to_the_knees', 'deathless', 'riverman', 'Wet to the Knees', '{"skill_pct":0.1,"mana_pct":0.08}', 16),
('m_sleeps_in_the_boat', 'deathless', 'riverman', 'Sleeps in the Boat', '{"hp_pct":0.1,"res_all":0.03}', 17),
('m_black_suits_you', 'deathless', 'mourner', 'Black Suits You', '{"weaken":0.08,"hp_pct":0.05}', 18),
('m_stays_for_the_meal', 'deathless', 'mourner', 'Stays for the Meal', '{"lifesteal":0.04,"atk_pct":0.05}', 19),
('m_beeswax', 'deathless', 'candlemaker', 'Beeswax', '{"atk_pct":0.1,"res_all":0.03}', 20),
('m_fingers_that_do_not_burn', 'deathless', 'candlemaker', 'Fingers That Do Not Burn', '{"skill_pct":0.1,"crit":0.02}', 21),
('m_measures_twice', 'deathless', 'coffinmaker', 'Measures Twice', '{"def_pct":0.1,"hp_pct":0.05}', 22),
('m_sawdust_in_the_beard', 'deathless', 'coffinmaker', 'Sawdust in the Beard', '{"hp_pct":0.1,"thorns":0.08}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_revenant_root', null, 1, 0, 'Revenant', 'They have buried you three times. The third time you helped.', 'multi', 0, 1, 'branch', 'Revenant', 'start', 0, 905, '{}', null, 10, null, 'revenant', '{}', null, null, null, null, null, null),
('b_revenant_t1', null, 1, 1, 'Revenant', null, 'multi', 0, 1, 'branch', 'Revenant', 'minor', 0, 745, '{b_revenant_root}', null, 10, null, 'revenant', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_revenant_t2', null, 1, 2, 'Does Not Need the Oil', null, 'multi', 0, 1, 'branch', 'Revenant', 'notable', 0, 625, '{b_revenant_t1}', null, 10, null, 'revenant', '{"atk_pct":0.05,"hp_pct":0.03}', 'm_does_not_need_the_oil', null, null, null, null, null),
('b_revenant_fork_a', null, 1, 3, 'Light Sleeper', 'A spade three fields away is enough.', 'multi', 0, 1, 'branch', 'Revenant', 'fork', -33, 475, '{b_revenant_t2}', null, 12, null, 'revenant', '{"breath:start":25}', null, null, null, null, 'b_revenant_fork', null),
('b_revenant_fork_b', null, 1, 4, 'Heavy Sleeper', 'You wake up rested. The century is a different one.', 'multi', 0, 1, 'branch', 'Revenant', 'fork', 33, 475, '{b_revenant_t2}', null, 12, null, 'revenant', '{"ghost:rise":0.1}', null, null, null, null, 'b_revenant_fork', null),
('b_revenant_fork', null, 1, 5, 'Revenant', null, 'multi', 0, 1, 'branch', 'Revenant', 'minor', 0, 335, '{b_revenant_t2,b_revenant_fork_a,b_revenant_fork_b}', null, 10, null, 'revenant', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_revenant_m_a_good_place_to_lie_down', null, 1, 6, 'A Good Place to Lie Down', null, 'multi', 0, 1, 'branch', 'Revenant', 'notable', -350, 635, '{b_revenant_t1}', null, 10, null, 'revenant', '{"hp_pct":0.07,"res_all":0.02}', 'm_a_good_place_to_lie_down', null, null, null, null, null),
('b_revenant_m_nobody_is_counting', null, 1, 7, 'Nobody Is Counting', null, 'multi', 0, 1, 'branch', 'Revenant', 'curse', 355, 530, '{b_revenant_t2}', null, 15, null, 'revenant', '{"skill_pct":0.075,"crit_dmg":0.075,"heal_power":-0.05}', 'm_nobody_is_counting', null, null, null, null, null),
('b_revenant_m_buried_with_it', null, 1, 8, 'Buried with It', null, 'multi', 0, 1, 'branch', 'Revenant', 'notable', -355, 390, '{b_revenant_t2}', null, 25, null, 'revenant', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_buried_with_it', null, null, null, null, null),
('b_revenant_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Revenant', 'graft', 350, 370, '{b_revenant_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'revenant', '{}', null, null, null, null, null, null),
('b_revenant_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Revenant', 'minor', 0, 1090, '{b_revenant_root}', null, 40, null, 'revenant', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_revenant_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Revenant', 'notable', -270, 1190, '{b_revenant_d1}', null, 44, null, 'revenant', '{"atk_pct":0.04,"hp_pct":0.024}', null, null, null, null, null, null),
('b_revenant_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Revenant', 'minor', -450, 1262, '{b_revenant_d2}', null, 48, null, 'revenant', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_revenant_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Revenant', 'notable', -640, 1300, '{b_revenant_d3}', null, 55, null, 'revenant', '{"atk_pct":0.05,"hp_pct":0.03}', null, null, null, null, null, null),
('b_revenant_combo', null, 1, 14, 'Old Bones, New Habits', 'The left one clicks. You have begun to like it.', 'multi', 0, 1, 'branch', 'Revenant', 'combo', 270, 1190, '{b_revenant_d1}', null, 40, null, 'revenant', '{"combo:dmg":0.05,"scar:dmg":0.03}', null, null, null, null, null, null),
('b_revenant_curse', null, 1, 15, 'Somebody Else''s Grave', 'The name on it is spelled right. It is not yours.', 'multi', 0, 1, 'branch', 'Revenant', 'curse', 620, 1290, '{b_revenant_combo}', null, 50, null, 'revenant', '{"scar:dmg":0.05,"ghost:dmg":0.12,"hp_pct":-0.12}', null, null, null, null, null, null),
('digger_fork_a', 'digger', 1, 16, 'Long Handle', null, 'multi', 0, 1, 'branch', 'Digger', 'fork', -511, 320, '{b_revenant_fork}', 'digger', 20, null, 'revenant', '{"ghost:dmg":0.12}', null, null, null, null, 'digger_fork', null),
('digger_fork_b', 'digger', 1, 17, 'Short Handle', null, 'multi', 0, 1, 'branch', 'Digger', 'fork', -445, 320, '{b_revenant_fork}', 'digger', 20, null, 'revenant', '{"tear:dmg":0.4}', null, null, null, null, 'digger_fork', null),
('digger_n0', 'digger', 1, 18, 'Digger', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -814, 247, '{b_revenant_fork,digger_fork_a,digger_fork_b}', 'digger', 20, null, 'revenant', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('digger_k0', 'digger', 1, 19, 'Digger', null, 'multi', 0, 1, 'branch', 'Digger', 'notable', -1010, 110, '{digger_n0}', 'digger', 20, null, 'revenant', '{"atk_pct":0.1}', null, 'digger_cap', null, null, null, null),
('digger_n1', 'digger', 1, 20, 'Digger', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -1116, 66, '{digger_k0}', 'digger', 22, null, 'revenant', '{"atk_pct":0.025}', null, 'digger_cap', null, null, null, null),
('digger_m1', 'digger', 1, 21, 'Calluses', null, 'multi', 0, 1, 'branch', 'Digger', 'notable', -1160, -40, '{digger_n1}', 'digger', 20, null, 'revenant', '{"atk_pct":0.05,"hp_pct":0.025}', 'm_calluses', 'digger_cap', null, null, null, null),
('digger_x1', 'digger', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -1116, -146, '{digger_m1}', 'digger', 28, null, 'revenant', '{"atk_pct":0.04}', null, 'digger_cap', null, null, null, null),
('digger_grow', 'digger', 1, 23, 'Graves Dug', 'One of them is a pond now. The family is very happy with it.', 'multi', 0, 1, 'branch', 'Digger', 'grow', -1010, -190, '{digger_x1}', 'digger', 30, null, 'revenant', '{"atk_pct":0.08}', null, 'digger_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('digger_x2', 'digger', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -904, -146, '{digger_grow}', 'digger', 32, null, 'revenant', '{"pen":0.035}', null, 'digger_cap', null, null, null, null),
('digger_m2', 'digger', 1, 25, 'Knows What Is Under There', null, 'multi', 0, 1, 'branch', 'Digger', 'notable', -860, -40, '{digger_x2}', 'digger', 25, null, 'revenant', '{"pen":0.03,"crit":0.01}', 'm_knows_what_is_under_there', 'digger_cap', null, null, null, null),
('digger_n2', 'digger', 1, 26, 'Digger', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -904, 66, '{digger_m2,digger_k0}', 'digger', 25, null, 'revenant', '{"pen":0.025}', null, 'digger_cap', null, null, null, null),
('digger_cap', 'digger', 1, 27, 'To the Bottom', null, 'multi', 0, 1, 'branch', 'Digger', 'keystone', -1010, -40, '{digger_k0,digger_grow}', 'digger', 35, null, 'revenant', '{"pen":0.1}', null, null, '{"tear:dmg":0.15}', 8, null, null),
('digger_x3', 'digger', 1, 28, 'Water at Four Feet', 'You dig on. It is only a colder kind of ground.', 'multi', 0, 1, 'branch', 'Digger', 'notable', -1010, -308, '{digger_grow}', 'digger', 50, null, 'revenant', '{"atk_pct":0.06,"pen":0.06}', null, null, null, null, null, null),
('digger_x4', 'digger', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -1076, -392, '{digger_x3}', 'digger', 55, null, 'revenant', '{"atk_pct":0.04}', null, null, null, null, null, null),
('digger_x5', 'digger', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Digger', 'minor', -944, -392, '{digger_x3}', 'digger', 60, null, 'revenant', '{"pen":0.035}', null, null, null, null, null, null),
('digger_x6', 'digger', 1, 31, 'And Then a Little Deeper', 'Something down there says good evening.', 'multi', 0, 1, 'branch', 'Digger', 'keystone', -1010, -482, '{digger_x4,digger_x5}', 'digger', 65, null, 'revenant', '{"pen":0.075,"tear:dmg":0.3,"ghost:dmg":0.08}', null, null, null, null, null, null),
('bogbody_fork_a', 'bogbody', 1, 32, 'Deep Water', null, 'multi', 0, 1, 'branch', 'Bogbody', 'fork', -314, 58, '{b_revenant_fork}', 'bogbody', 20, null, 'revenant', '{"ghost:heal":0.06}', null, null, null, null, 'bogbody_fork', null),
('bogbody_fork_b', 'bogbody', 1, 33, 'Shallow Water', null, 'multi', 0, 1, 'branch', 'Bogbody', 'fork', -248, 58, '{b_revenant_fork}', 'bogbody', 20, null, 'revenant', '{"breath:gain":0.2}', null, null, null, null, 'bogbody_fork', null),
('bogbody_n0', 'bogbody', 1, 34, 'Bogbody', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -476, -231, '{b_revenant_fork,bogbody_fork_a,bogbody_fork_b}', 'bogbody', 20, null, 'revenant', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('bogbody_k0', 'bogbody', 1, 35, 'Bogbody', null, 'multi', 0, 1, 'branch', 'Bogbody', 'notable', -590, -490, '{bogbody_n0}', 'bogbody', 20, null, 'revenant', '{"hp_pct":0.2}', null, 'bogbody_cap', null, null, null, null),
('bogbody_n1', 'bogbody', 1, 36, 'Bogbody', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -696, -534, '{bogbody_k0}', 'bogbody', 22, null, 'revenant', '{"hp_pct":0.05}', null, 'bogbody_cap', null, null, null, null),
('bogbody_m1', 'bogbody', 1, 37, 'Well Preserved', null, 'multi', 0, 1, 'branch', 'Bogbody', 'notable', -740, -640, '{bogbody_n1}', 'bogbody', 20, null, 'revenant', '{"hp_pct":0.05,"res_all":0.02}', 'm_well_preserved', 'bogbody_cap', null, null, null, null),
('bogbody_x1', 'bogbody', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -696, -746, '{bogbody_m1}', 'bogbody', 28, null, 'revenant', '{"hp_pct":0.06}', null, 'bogbody_cap', null, null, null, null),
('bogbody_grow', 'bogbody', 1, 39, 'Winters in the Peat', 'You remember the good ones. There was one.', 'multi', 0, 1, 'branch', 'Bogbody', 'grow', -590, -790, '{bogbody_x1}', 'bogbody', 30, null, 'revenant', '{"hp_pct":0.09}', null, 'bogbody_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('bogbody_x2', 'bogbody', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -484, -746, '{bogbody_grow}', 'bogbody', 32, null, 'revenant', '{"lifesteal":0.02}', null, 'bogbody_cap', null, null, null, null),
('bogbody_m2', 'bogbody', 1, 41, 'Drinks with the Roots', null, 'multi', 0, 1, 'branch', 'Bogbody', 'notable', -440, -640, '{bogbody_x2}', 'bogbody', 25, null, 'revenant', '{"lifesteal":0.02,"hp_pct":0.025}', 'm_drinks_with_the_roots', 'bogbody_cap', null, null, null, null),
('bogbody_n2', 'bogbody', 1, 42, 'Bogbody', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -484, -534, '{bogbody_m2,bogbody_k0}', 'bogbody', 25, null, 'revenant', '{"lifesteal":0.023}', null, 'bogbody_cap', null, null, null, null),
('bogbody_cap', 'bogbody', 1, 43, 'Still Warm in the Middle', null, 'multi', 0, 1, 'branch', 'Bogbody', 'keystone', -590, -640, '{bogbody_k0,bogbody_grow}', 'bogbody', 35, null, 'revenant', '{"lifesteal":0.09}', null, null, '{"ghost:heal":0.02}', 8, null, null),
('bogbody_x3', 'bogbody', 1, 44, 'Moss on the Eyes', 'It does not matter. You have seen most of it.', 'multi', 0, 1, 'branch', 'Bogbody', 'notable', -590, -908, '{bogbody_grow}', 'bogbody', 50, null, 'revenant', '{"hp_pct":0.08,"lifesteal":0.04}', null, null, null, null, null, null),
('bogbody_x4', 'bogbody', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -656, -992, '{bogbody_x3}', 'bogbody', 55, null, 'revenant', '{"hp_pct":0.06}', null, null, null, null, null, null),
('bogbody_x5', 'bogbody', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Bogbody', 'minor', -524, -992, '{bogbody_x3}', 'bogbody', 60, null, 'revenant', '{"lifesteal":0.02}', null, null, null, null, null, null),
('bogbody_x6', 'bogbody', 1, 47, 'The Bog Gives Back', 'Not everything. But it asked about you first.', 'multi', 0, 1, 'branch', 'Bogbody', 'keystone', -590, -1082, '{bogbody_x4,bogbody_x5}', 'bogbody', 65, null, 'revenant', '{"lifesteal":0.068,"ghost:rise":0.15,"ghost:heal":0.04}', null, null, null, null, null, null),
('patchwork_fork_a', 'patchwork', 1, 48, 'Spare Parts', null, 'multi', 0, 1, 'branch', 'Patchwork', 'fork', -33, -64, '{b_revenant_fork}', 'patchwork', 20, null, 'revenant', '{"scar:max":1}', null, null, null, null, 'patchwork_fork', null),
('patchwork_fork_b', 'patchwork', 1, 49, 'Waxed Thread', null, 'multi', 0, 1, 'branch', 'Patchwork', 'fork', 33, -64, '{b_revenant_fork}', 'patchwork', 20, null, 'revenant', '{"scar:dmg":0.06}', null, null, null, null, 'patchwork_fork', null),
('patchwork_n0', 'patchwork', 1, 50, 'Patchwork', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', 0, -420, '{b_revenant_fork,patchwork_fork_a,patchwork_fork_b}', 'patchwork', 20, null, 'revenant', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('patchwork_k0', 'patchwork', 1, 51, 'Patchwork', null, 'multi', 0, 1, 'branch', 'Patchwork', 'notable', 0, -700, '{patchwork_n0}', 'patchwork', 20, null, 'revenant', '{"hp_pct":0.2}', null, 'patchwork_cap', null, null, null, null),
('patchwork_n1', 'patchwork', 1, 52, 'Patchwork', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', -106, -744, '{patchwork_k0}', 'patchwork', 22, null, 'revenant', '{"hp_pct":0.05}', null, 'patchwork_cap', null, null, null, null),
('patchwork_m1', 'patchwork', 1, 53, 'Double Seam', null, 'multi', 0, 1, 'branch', 'Patchwork', 'notable', -150, -850, '{patchwork_n1}', 'patchwork', 20, null, 'revenant', '{"hp_pct":0.05,"def_pct":0.025}', 'm_double_seam', 'patchwork_cap', null, null, null, null),
('patchwork_x1', 'patchwork', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', -106, -956, '{patchwork_m1}', 'patchwork', 28, null, 'revenant', '{"hp_pct":0.06}', null, 'patchwork_cap', null, null, null, null),
('patchwork_grow', 'patchwork', 1, 55, 'Seams', 'Somebody embroidered a flower on one. You pretend that you have not seen it.', 'multi', 0, 1, 'branch', 'Patchwork', 'grow', 0, -1000, '{patchwork_x1}', 'patchwork', 30, null, 'revenant', '{"hp_pct":0.09}', null, 'patchwork_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('patchwork_x2', 'patchwork', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', 106, -956, '{patchwork_grow}', 'patchwork', 32, null, 'revenant', '{"atk_pct":0.04}', null, 'patchwork_cap', null, null, null, null),
('patchwork_m2', 'patchwork', 1, 57, 'Two Left Hands', null, 'multi', 0, 1, 'branch', 'Patchwork', 'notable', 150, -850, '{patchwork_x2}', 'patchwork', 25, null, 'revenant', '{"atk_pct":0.05,"double_strike":0.015}', 'm_two_left_hands', 'patchwork_cap', null, null, null, null),
('patchwork_n2', 'patchwork', 1, 58, 'Patchwork', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', 106, -744, '{patchwork_m2,patchwork_k0}', 'patchwork', 25, null, 'revenant', '{"atk_pct":0.038}', null, 'patchwork_cap', null, null, null, null),
('patchwork_cap', 'patchwork', 1, 59, 'It Holds', null, 'multi', 0, 1, 'branch', 'Patchwork', 'keystone', 0, -850, '{patchwork_k0,patchwork_grow}', 'patchwork', 35, null, 'revenant', '{"atk_pct":0.15}', null, null, '{"scar:dmg":0.02}', 8, null, null),
('patchwork_x3', 'patchwork', 1, 60, 'The Heart Is Borrowed', 'It beats faster near a certain house. You walk past quickly.', 'multi', 0, 1, 'branch', 'Patchwork', 'notable', 0, -1118, '{patchwork_grow}', 'patchwork', 50, null, 'revenant', '{"hp_pct":0.08,"atk_pct":0.06}', null, null, null, null, null, null),
('patchwork_x4', 'patchwork', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', -66, -1202, '{patchwork_x3}', 'patchwork', 55, null, 'revenant', '{"hp_pct":0.06}', null, null, null, null, null, null),
('patchwork_x5', 'patchwork', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Patchwork', 'minor', 66, -1202, '{patchwork_x3}', 'patchwork', 60, null, 'revenant', '{"atk_pct":0.04}', null, null, null, null, null, null),
('patchwork_x6', 'patchwork', 1, 63, 'Whoever You Were', 'All of them say good morning.', 'multi', 0, 1, 'branch', 'Patchwork', 'keystone', 0, -1292, '{patchwork_x4,patchwork_x5}', 'patchwork', 65, null, 'revenant', '{"atk_pct":0.112,"scar:dmg":0.04,"ghost:rise":0.1}', null, null, null, null, null, null),
('headless_fork_a', 'headless', 1, 64, 'Carried Under the Arm', null, 'multi', 0, 1, 'branch', 'Headless', 'fork', 248, 58, '{b_revenant_fork}', 'headless', 20, null, 'revenant', '{"ghost:max":1}', null, null, null, null, 'headless_fork', null),
('headless_fork_b', 'headless', 1, 65, 'Kept on a Shelf', null, 'multi', 0, 1, 'branch', 'Headless', 'fork', 314, 58, '{b_revenant_fork}', 'headless', 20, null, 'revenant', '{"ghost:dmg":0.12}', null, null, null, null, 'headless_fork', null),
('headless_n0', 'headless', 1, 66, 'Headless', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 476, -231, '{b_revenant_fork,headless_fork_a,headless_fork_b}', 'headless', 20, null, 'revenant', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('headless_k0', 'headless', 1, 67, 'Headless', null, 'multi', 0, 1, 'branch', 'Headless', 'notable', 590, -490, '{headless_n0}', 'headless', 20, null, 'revenant', '{"crit":0.06}', null, 'headless_cap', null, null, null, null),
('headless_n1', 'headless', 1, 68, 'Headless', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 484, -534, '{headless_k0}', 'headless', 22, null, 'revenant', '{"crit":0.015}', null, 'headless_cap', null, null, null, null),
('headless_m1', 'headless', 1, 69, 'Cannot Be Told', null, 'multi', 0, 1, 'branch', 'Headless', 'notable', 440, -640, '{headless_n1}', 'headless', 20, null, 'revenant', '{"crit":0.02,"res_all":0.015}', 'm_cannot_be_told', 'headless_cap', null, null, null, null),
('headless_x1', 'headless', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 484, -746, '{headless_m1}', 'headless', 28, null, 'revenant', '{"crit":0.024}', null, 'headless_cap', null, null, null, null),
('headless_grow', 'headless', 1, 71, 'Heads Tried On', 'One nearly fitted. It would not stop talking.', 'multi', 0, 1, 'branch', 'Headless', 'grow', 590, -790, '{headless_x1}', 'headless', 30, null, 'revenant', '{"crit":0.05}', null, 'headless_cap', null, null, null, '{"deed":"crits","goal":500,"steps":10}'),
('headless_x2', 'headless', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 696, -746, '{headless_grow}', 'headless', 32, null, 'revenant', '{"crit_dmg":0.12}', null, 'headless_cap', null, null, null, null),
('headless_m2', 'headless', 1, 73, 'A Lighter Rider', null, 'multi', 0, 1, 'branch', 'Headless', 'notable', 740, -640, '{headless_x2}', 'headless', 25, null, 'revenant', '{"crit_dmg":0.125,"dodge":0.01}', 'm_a_lighter_rider', 'headless_cap', null, null, null, null),
('headless_n2', 'headless', 1, 74, 'Headless', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 696, -534, '{headless_m2,headless_k0}', 'headless', 25, null, 'revenant', '{"crit_dmg":0.088}', null, 'headless_cap', null, null, null, null),
('headless_cap', 'headless', 1, 75, 'The Midnight Post', null, 'multi', 0, 1, 'branch', 'Headless', 'keystone', 590, -640, '{headless_k0,headless_grow}', 'headless', 35, null, 'revenant', '{"crit_dmg":0.35}', null, null, '{"ghost:dmg":0.05}', 8, null, null),
('headless_x3', 'headless', 1, 76, 'The Horse Has Not Noticed', 'You do not want to be the one to tell it.', 'multi', 0, 1, 'branch', 'Headless', 'notable', 590, -908, '{headless_grow}', 'headless', 50, null, 'revenant', '{"crit":0.04,"crit_dmg":0.14}', null, null, null, null, null, null),
('headless_x4', 'headless', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 524, -992, '{headless_x3}', 'headless', 55, null, 'revenant', '{"crit":0.024}', null, null, null, null, null, null),
('headless_x5', 'headless', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Headless', 'minor', 656, -992, '{headless_x3}', 'headless', 60, null, 'revenant', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('headless_x6', 'headless', 1, 79, 'Found It', 'It was with the other left boots.', 'multi', 0, 1, 'branch', 'Headless', 'keystone', 590, -1082, '{headless_x4,headless_x5}', 'headless', 65, null, 'revenant', '{"crit_dmg":0.262,"ghost:dmg":0.12,"breath:start":20}', null, null, null, null, null, null),
('scarecrow_fork_a', 'scarecrow', 1, 80, 'Full of Straw', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'fork', 445, 320, '{b_revenant_fork}', 'scarecrow', 20, null, 'revenant', '{"ghost:shield":0.07}', null, null, null, null, 'scarecrow_fork', null),
('scarecrow_fork_b', 'scarecrow', 1, 81, 'Full of Mice', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'fork', 511, 320, '{b_revenant_fork}', 'scarecrow', 20, null, 'revenant', '{"breath:gain":0.2}', null, null, null, null, 'scarecrow_fork', null),
('scarecrow_n0', 'scarecrow', 1, 82, 'Scarecrow', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 814, 247, '{b_revenant_fork,scarecrow_fork_a,scarecrow_fork_b}', 'scarecrow', 20, null, 'revenant', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('scarecrow_k0', 'scarecrow', 1, 83, 'Scarecrow', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'notable', 1010, 110, '{scarecrow_n0}', 'scarecrow', 20, null, 'revenant', '{"dodge":0.06}', null, 'scarecrow_cap', null, null, null, null),
('scarecrow_n1', 'scarecrow', 1, 84, 'Scarecrow', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 904, 66, '{scarecrow_k0}', 'scarecrow', 22, null, 'revenant', '{"dodge":0.015}', null, 'scarecrow_cap', null, null, null, null),
('scarecrow_m1', 'scarecrow', 1, 85, 'Nothing to Hit', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'notable', 860, -40, '{scarecrow_n1}', 'scarecrow', 20, null, 'revenant', '{"dodge":0.02,"hp_pct":0.025}', 'm_nothing_to_hit', 'scarecrow_cap', null, null, null, null),
('scarecrow_x1', 'scarecrow', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 904, -146, '{scarecrow_m1}', 'scarecrow', 28, null, 'revenant', '{"dodge":0.024}', null, 'scarecrow_cap', null, null, null, null),
('scarecrow_grow', 'scarecrow', 1, 87, 'Quiet Harvests', 'Not one seed was lost. Not one reaper was found.', 'multi', 0, 1, 'branch', 'Scarecrow', 'grow', 1010, -190, '{scarecrow_x1}', 'scarecrow', 30, null, 'revenant', '{"def_pct":0.08}', null, 'scarecrow_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('scarecrow_x2', 'scarecrow', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 1116, -146, '{scarecrow_grow}', 'scarecrow', 32, null, 'revenant', '{"weaken":0.048}', null, 'scarecrow_cap', null, null, null, null),
('scarecrow_m2', 'scarecrow', 1, 89, 'Bad for Business', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'notable', 1160, -40, '{scarecrow_x2}', 'scarecrow', 25, null, 'revenant', '{"weaken":0.04,"atk_pct":0.025}', 'm_bad_for_business', 'scarecrow_cap', null, null, null, null),
('scarecrow_n2', 'scarecrow', 1, 90, 'Scarecrow', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 1116, 66, '{scarecrow_m2,scarecrow_k0}', 'scarecrow', 25, null, 'revenant', '{"weaken":0.04}', null, 'scarecrow_cap', null, null, null, null),
('scarecrow_cap', 'scarecrow', 1, 91, 'Do Not Look Behind You', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'keystone', 1010, -40, '{scarecrow_k0,scarecrow_grow}', 'scarecrow', 35, null, 'revenant', '{"weaken":0.16}', null, null, '{"ghost:shield":0.03}', 8, null, null),
('scarecrow_x3', 'scarecrow', 1, 92, 'The Coat Is Older', 'It had an owner before you. It misses them.', 'multi', 0, 1, 'branch', 'Scarecrow', 'notable', 1010, -308, '{scarecrow_grow}', 'scarecrow', 50, null, 'revenant', '{"dodge":0.04,"weaken":0.08}', null, null, null, null, null, null),
('scarecrow_x4', 'scarecrow', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 944, -392, '{scarecrow_x3}', 'scarecrow', 55, null, 'revenant', '{"dodge":0.024}', null, null, null, null, null, null),
('scarecrow_x5', 'scarecrow', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Scarecrow', 'minor', 1076, -392, '{scarecrow_x3}', 'scarecrow', 60, null, 'revenant', '{"weaken":0.048}', null, null, null, null, null, null),
('scarecrow_x6', 'scarecrow', 1, 95, 'An Empty Field', 'The pole is still there. You are not on it.', 'multi', 0, 1, 'branch', 'Scarecrow', 'keystone', 1010, -482, '{scarecrow_x4,scarecrow_x5}', 'scarecrow', 65, null, 'revenant', '{"weaken":0.12,"ghost:shield":0.05,"ghost:max":1}', null, null, null, null, null, null),
('b_ferryman_root', null, 1, 0, 'Ferryman', 'The boat leaves when it is full. It is nearly always full.', 'multi', 0, 1, 'branch', 'Ferryman', 'start', 0, 905, '{}', null, 10, null, 'ferryman', '{}', null, null, null, null, null, null),
('b_ferryman_t1', null, 1, 1, 'Ferryman', null, 'multi', 0, 1, 'branch', 'Ferryman', 'minor', 0, 745, '{b_ferryman_root}', null, 10, null, 'ferryman', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_ferryman_t2', null, 1, 2, 'Does Not Need the Oil', null, 'multi', 0, 1, 'branch', 'Ferryman', 'notable', 0, 625, '{b_ferryman_t1}', null, 10, null, 'ferryman', '{"atk_pct":0.05,"hp_pct":0.03}', 'm_does_not_need_the_oil', null, null, null, null, null),
('b_ferryman_fork_a', null, 1, 3, 'Two for the Eyes', 'It is the custom. You did not make it up. You only collect.', 'multi', 0, 1, 'branch', 'Ferryman', 'fork', -33, 475, '{b_ferryman_t2}', null, 12, null, 'ferryman', '{"coin:start":1}', null, null, null, null, 'b_ferryman_fork', null),
('b_ferryman_fork_b', null, 1, 4, 'One under the Tongue', 'It makes them quiet on the way over.', 'multi', 0, 1, 'branch', 'Ferryman', 'fork', 33, 475, '{b_ferryman_t2}', null, 12, null, 'ferryman', '{"coin:toll":0.25}', null, null, null, null, 'b_ferryman_fork', null),
('b_ferryman_fork', null, 1, 5, 'Ferryman', null, 'multi', 0, 1, 'branch', 'Ferryman', 'minor', 0, 335, '{b_ferryman_t2,b_ferryman_fork_a,b_ferryman_fork_b}', null, 10, null, 'ferryman', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_ferryman_m_a_good_place_to_lie_down', null, 1, 6, 'A Good Place to Lie Down', null, 'multi', 0, 1, 'branch', 'Ferryman', 'notable', -350, 635, '{b_ferryman_t1}', null, 10, null, 'ferryman', '{"hp_pct":0.07,"res_all":0.02}', 'm_a_good_place_to_lie_down', null, null, null, null, null),
('b_ferryman_m_nobody_is_counting', null, 1, 7, 'Nobody Is Counting', null, 'multi', 0, 1, 'branch', 'Ferryman', 'curse', 355, 530, '{b_ferryman_t2}', null, 15, null, 'ferryman', '{"skill_pct":0.075,"crit_dmg":0.075,"heal_power":-0.05}', 'm_nobody_is_counting', null, null, null, null, null),
('b_ferryman_m_buried_with_it', null, 1, 8, 'Buried with It', null, 'multi', 0, 1, 'branch', 'Ferryman', 'notable', -355, 390, '{b_ferryman_t2}', null, 25, null, 'ferryman', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_buried_with_it', null, null, null, null, null),
('b_ferryman_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Ferryman', 'graft', 350, 370, '{b_ferryman_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'ferryman', '{}', null, null, null, null, null, null),
('b_ferryman_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Ferryman', 'minor', 0, 1090, '{b_ferryman_root}', null, 40, null, 'ferryman', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_ferryman_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Ferryman', 'notable', -270, 1190, '{b_ferryman_d1}', null, 44, null, 'ferryman', '{"atk_pct":0.04,"hp_pct":0.024}', null, null, null, null, null, null),
('b_ferryman_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Ferryman', 'minor', -450, 1262, '{b_ferryman_d2}', null, 48, null, 'ferryman', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_ferryman_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Ferryman', 'notable', -640, 1300, '{b_ferryman_d3}', null, 55, null, 'ferryman', '{"atk_pct":0.05,"hp_pct":0.03}', null, null, null, null, null, null),
('b_ferryman_combo', null, 1, 14, 'Return Tickets', 'You sell them. Nobody has asked for the money back.', 'multi', 0, 1, 'branch', 'Ferryman', 'combo', 270, 1190, '{b_ferryman_d1}', null, 40, null, 'ferryman', '{"combo:dmg":0.05,"coin:dmg":0.01}', null, null, null, null, null, null),
('b_ferryman_curse', null, 1, 15, 'A Hole in the Boat', 'You stand on it. It has been years.', 'multi', 0, 1, 'branch', 'Ferryman', 'curse', 620, 1290, '{b_ferryman_combo}', null, 50, null, 'ferryman', '{"coin:toll":0.3,"coin:dmg":0.015,"def_pct":-0.12}', null, null, null, null, null, null),
('tollkeeper_fork_a', 'tollkeeper', 1, 16, 'Big Purse', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'fork', -511, 320, '{b_ferryman_fork}', 'tollkeeper', 20, null, 'ferryman', '{"coin:cap":1}', null, null, null, null, 'tollkeeper_fork', null),
('tollkeeper_fork_b', 'tollkeeper', 1, 17, 'Small Print', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'fork', -445, 320, '{b_ferryman_fork}', 'tollkeeper', 20, null, 'ferryman', '{"coin:dmg":0.012}', null, null, null, null, 'tollkeeper_fork', null),
('tollkeeper_n0', 'tollkeeper', 1, 18, 'Tollkeeper', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -814, 247, '{b_ferryman_fork,tollkeeper_fork_a,tollkeeper_fork_b}', 'tollkeeper', 20, null, 'ferryman', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('tollkeeper_k0', 'tollkeeper', 1, 19, 'Tollkeeper', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'notable', -1010, 110, '{tollkeeper_n0}', 'tollkeeper', 20, null, 'ferryman', '{"crit":0.06}', null, 'tollkeeper_cap', null, null, null, null),
('tollkeeper_n1', 'tollkeeper', 1, 20, 'Tollkeeper', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -1116, 66, '{tollkeeper_k0}', 'tollkeeper', 22, null, 'ferryman', '{"crit":0.015}', null, 'tollkeeper_cap', null, null, null, null),
('tollkeeper_m1', 'tollkeeper', 1, 21, 'Counts by Ear', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'notable', -1160, -40, '{tollkeeper_n1}', 'tollkeeper', 20, null, 'ferryman', '{"crit":0.02,"gold_pct":0.05}', 'm_counts_by_ear', 'tollkeeper_cap', null, null, null, null),
('tollkeeper_x1', 'tollkeeper', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -1116, -146, '{tollkeeper_m1}', 'tollkeeper', 28, null, 'ferryman', '{"crit":0.024}', null, 'tollkeeper_cap', null, null, null, null),
('tollkeeper_grow', 'tollkeeper', 1, 23, 'Tolls Taken', 'Nobody knows where the money goes. You do not know either.', 'multi', 0, 1, 'branch', 'Tollkeeper', 'grow', -1010, -190, '{tollkeeper_x1}', 'tollkeeper', 30, null, 'ferryman', '{"crit":0.05}', null, 'tollkeeper_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('tollkeeper_x2', 'tollkeeper', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -904, -146, '{tollkeeper_grow}', 'tollkeeper', 32, null, 'ferryman', '{"pen":0.035}', null, 'tollkeeper_cap', null, null, null, null),
('tollkeeper_m2', 'tollkeeper', 1, 25, 'Bites Every Coin', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'notable', -860, -40, '{tollkeeper_x2}', 'tollkeeper', 25, null, 'ferryman', '{"pen":0.03,"crit":0.01}', 'm_bites_every_coin', 'tollkeeper_cap', null, null, null, null),
('tollkeeper_n2', 'tollkeeper', 1, 26, 'Tollkeeper', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -904, 66, '{tollkeeper_m2,tollkeeper_k0}', 'tollkeeper', 25, null, 'ferryman', '{"pen":0.025}', null, 'tollkeeper_cap', null, null, null, null),
('tollkeeper_cap', 'tollkeeper', 1, 27, 'No Exceptions', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'keystone', -1010, -40, '{tollkeeper_k0,tollkeeper_grow}', 'tollkeeper', 35, null, 'ferryman', '{"pen":0.1}', null, null, '{"coin:dmg":0.006}', 8, null, null),
('tollkeeper_x3', 'tollkeeper', 1, 28, 'A King Once Paid Double', 'He wanted to come back. You said that you would ask.', 'multi', 0, 1, 'branch', 'Tollkeeper', 'notable', -1010, -308, '{tollkeeper_grow}', 'tollkeeper', 50, null, 'ferryman', '{"crit":0.04,"pen":0.06}', null, null, null, null, null, null),
('tollkeeper_x4', 'tollkeeper', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -1076, -392, '{tollkeeper_x3}', 'tollkeeper', 55, null, 'ferryman', '{"crit":0.024}', null, null, null, null, null, null),
('tollkeeper_x5', 'tollkeeper', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Tollkeeper', 'minor', -944, -392, '{tollkeeper_x3}', 'tollkeeper', 60, null, 'ferryman', '{"pen":0.035}', null, null, null, null, null, null),
('tollkeeper_x6', 'tollkeeper', 1, 31, 'The Last Coin in the World', 'You have it. It is not for sale.', 'multi', 0, 1, 'branch', 'Tollkeeper', 'keystone', -1010, -482, '{tollkeeper_x4,tollkeeper_x5}', 'tollkeeper', 65, null, 'ferryman', '{"pen":0.075,"coin:cap":1,"coin:toll":0.2}', null, null, null, null, null, null),
('riverman_fork_a', 'riverman', 1, 32, 'Slow Current', null, 'multi', 0, 1, 'branch', 'Riverman', 'fork', -314, 58, '{b_ferryman_fork}', 'riverman', 20, null, 'ferryman', '{"ghost:light":1}', null, null, null, null, 'riverman_fork', null),
('riverman_fork_b', 'riverman', 1, 33, 'Fast Current', null, 'multi', 0, 1, 'branch', 'Riverman', 'fork', -248, 58, '{b_ferryman_fork}', 'riverman', 20, null, 'ferryman', '{"ghost:dmg":0.12}', null, null, null, null, 'riverman_fork', null),
('riverman_n0', 'riverman', 1, 34, 'Riverman', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -476, -231, '{b_ferryman_fork,riverman_fork_a,riverman_fork_b}', 'riverman', 20, null, 'ferryman', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('riverman_k0', 'riverman', 1, 35, 'Riverman', null, 'multi', 0, 1, 'branch', 'Riverman', 'notable', -590, -490, '{riverman_n0}', 'riverman', 20, null, 'ferryman', '{"skill_pct":0.15}', null, 'riverman_cap', null, null, null, null),
('riverman_n1', 'riverman', 1, 36, 'Riverman', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -696, -534, '{riverman_k0}', 'riverman', 22, null, 'ferryman', '{"skill_pct":0.038}', null, 'riverman_cap', null, null, null, null),
('riverman_m1', 'riverman', 1, 37, 'Wet to the Knees', null, 'multi', 0, 1, 'branch', 'Riverman', 'notable', -740, -640, '{riverman_n1}', 'riverman', 20, null, 'ferryman', '{"skill_pct":0.05,"mana_pct":0.04}', 'm_wet_to_the_knees', 'riverman_cap', null, null, null, null),
('riverman_x1', 'riverman', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -696, -746, '{riverman_m1}', 'riverman', 28, null, 'ferryman', '{"skill_pct":0.06}', null, 'riverman_cap', null, null, null, null),
('riverman_grow', 'riverman', 1, 39, 'Crossings', 'You have never seen the same passenger twice. It is in the rules.', 'multi', 0, 1, 'branch', 'Riverman', 'grow', -590, -790, '{riverman_x1}', 'riverman', 30, null, 'ferryman', '{"skill_pct":0.08}', null, 'riverman_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('riverman_x2', 'riverman', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -484, -746, '{riverman_grow}', 'riverman', 32, null, 'ferryman', '{"hp_pct":0.06}', null, 'riverman_cap', null, null, null, null),
('riverman_m2', 'riverman', 1, 41, 'Sleeps in the Boat', null, 'multi', 0, 1, 'branch', 'Riverman', 'notable', -440, -640, '{riverman_x2}', 'riverman', 25, null, 'ferryman', '{"hp_pct":0.05,"res_all":0.015}', 'm_sleeps_in_the_boat', 'riverman_cap', null, null, null, null),
('riverman_n2', 'riverman', 1, 42, 'Riverman', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -484, -534, '{riverman_m2,riverman_k0}', 'riverman', 25, null, 'ferryman', '{"hp_pct":0.05}', null, 'riverman_cap', null, null, null, null),
('riverman_cap', 'riverman', 1, 43, 'Both Banks at Once', null, 'multi', 0, 1, 'branch', 'Riverman', 'keystone', -590, -640, '{riverman_k0,riverman_grow}', 'riverman', 35, null, 'ferryman', '{"hp_pct":0.2}', null, null, '{"ghost:mana":0.02}', 8, null, null),
('riverman_x3', 'riverman', 1, 44, 'It Flows Uphill at Night', 'You have decided not to mention it.', 'multi', 0, 1, 'branch', 'Riverman', 'notable', -590, -908, '{riverman_grow}', 'riverman', 50, null, 'ferryman', '{"skill_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('riverman_x4', 'riverman', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -656, -992, '{riverman_x3}', 'riverman', 55, null, 'ferryman', '{"skill_pct":0.06}', null, null, null, null, null, null),
('riverman_x5', 'riverman', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Riverman', 'minor', -524, -992, '{riverman_x3}', 'riverman', 60, null, 'ferryman', '{"hp_pct":0.06}', null, null, null, null, null, null),
('riverman_x6', 'riverman', 1, 47, 'The Sea at the End', 'Nobody has asked what is there. You would have told them.', 'multi', 0, 1, 'branch', 'Riverman', 'keystone', -590, -1082, '{riverman_x4,riverman_x5}', 'riverman', 65, null, 'ferryman', '{"hp_pct":0.15,"ghost:dmg":0.1,"ghost:max":1}', null, null, null, null, null, null),
('mourner_fork_a', 'mourner', 1, 48, 'Real Tears', null, 'multi', 0, 1, 'branch', 'Mourner', 'fork', -33, -64, '{b_ferryman_fork}', 'mourner', 20, null, 'ferryman', '{"coin:heal":0.02}', null, null, null, null, 'mourner_fork', null),
('mourner_fork_b', 'mourner', 1, 49, 'Paid Tears', null, 'multi', 0, 1, 'branch', 'Mourner', 'fork', 33, -64, '{b_ferryman_fork}', 'mourner', 20, null, 'ferryman', '{"coin:dmg":0.012}', null, null, null, null, 'mourner_fork', null),
('mourner_n0', 'mourner', 1, 50, 'Mourner', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', 0, -420, '{b_ferryman_fork,mourner_fork_a,mourner_fork_b}', 'mourner', 20, null, 'ferryman', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('mourner_k0', 'mourner', 1, 51, 'Mourner', null, 'multi', 0, 1, 'branch', 'Mourner', 'notable', 0, -700, '{mourner_n0}', 'mourner', 20, null, 'ferryman', '{"weaken":0.12}', null, 'mourner_cap', null, null, null, null),
('mourner_n1', 'mourner', 1, 52, 'Mourner', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', -106, -744, '{mourner_k0}', 'mourner', 22, null, 'ferryman', '{"weaken":0.03}', null, 'mourner_cap', null, null, null, null),
('mourner_m1', 'mourner', 1, 53, 'Black Suits You', null, 'multi', 0, 1, 'branch', 'Mourner', 'notable', -150, -850, '{mourner_n1}', 'mourner', 20, null, 'ferryman', '{"weaken":0.04,"hp_pct":0.025}', 'm_black_suits_you', 'mourner_cap', null, null, null, null),
('mourner_x1', 'mourner', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', -106, -956, '{mourner_m1}', 'mourner', 28, null, 'ferryman', '{"weaken":0.048}', null, 'mourner_cap', null, null, null, null),
('mourner_grow', 'mourner', 1, 55, 'Names You Remember', 'You say one of them every night. There are enough.', 'multi', 0, 1, 'branch', 'Mourner', 'grow', 0, -1000, '{mourner_x1}', 'mourner', 30, null, 'ferryman', '{"hp_pct":0.09}', null, 'mourner_cap', null, null, null, '{"deed":"night","goal":60,"steps":10}'),
('mourner_x2', 'mourner', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', 106, -956, '{mourner_grow}', 'mourner', 32, null, 'ferryman', '{"lifesteal":0.02}', null, 'mourner_cap', null, null, null, null),
('mourner_m2', 'mourner', 1, 57, 'Stays for the Meal', null, 'multi', 0, 1, 'branch', 'Mourner', 'notable', 150, -850, '{mourner_x2}', 'mourner', 25, null, 'ferryman', '{"lifesteal":0.02,"atk_pct":0.025}', 'm_stays_for_the_meal', 'mourner_cap', null, null, null, null),
('mourner_n2', 'mourner', 1, 58, 'Mourner', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', 106, -744, '{mourner_m2,mourner_k0}', 'mourner', 25, null, 'ferryman', '{"lifesteal":0.023}', null, 'mourner_cap', null, null, null, null),
('mourner_cap', 'mourner', 1, 59, 'The Longest Goodbye', null, 'multi', 0, 1, 'branch', 'Mourner', 'keystone', 0, -850, '{mourner_k0,mourner_grow}', 'mourner', 35, null, 'ferryman', '{"lifesteal":0.09}', null, null, '{"coin:heal":0.008}', 8, null, null),
('mourner_x3', 'mourner', 1, 60, 'A Chair Left Empty', 'Nobody sits on it. Somebody does.', 'multi', 0, 1, 'branch', 'Mourner', 'notable', 0, -1118, '{mourner_grow}', 'mourner', 50, null, 'ferryman', '{"weaken":0.08,"lifesteal":0.04}', null, null, null, null, null, null),
('mourner_x4', 'mourner', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', -66, -1202, '{mourner_x3}', 'mourner', 55, null, 'ferryman', '{"weaken":0.048}', null, null, null, null, null, null),
('mourner_x5', 'mourner', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Mourner', 'minor', 66, -1202, '{mourner_x3}', 'mourner', 60, null, 'ferryman', '{"lifesteal":0.02}', null, null, null, null, null, null),
('mourner_x6', 'mourner', 1, 63, 'Who Cries for the Mourner', 'You had hoped that nobody would ask.', 'multi', 0, 1, 'branch', 'Mourner', 'keystone', 0, -1292, '{mourner_x4,mourner_x5}', 'mourner', 65, null, 'ferryman', '{"lifesteal":0.068,"coin:heal":0.015,"ghost:heal":0.05}', null, null, null, null, null, null),
('candlemaker_fork_a', 'candlemaker', 1, 64, 'One More in the Pocket', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'fork', 248, 58, '{b_ferryman_fork}', 'candlemaker', 20, null, 'ferryman', '{"ghost:max":1}', null, null, null, null, 'candlemaker_fork', null),
('candlemaker_fork_b', 'candlemaker', 1, 65, 'A Longer Wick', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'fork', 314, 58, '{b_ferryman_fork}', 'candlemaker', 20, null, 'ferryman', '{"ghost:light":1}', null, null, null, null, 'candlemaker_fork', null),
('candlemaker_n0', 'candlemaker', 1, 66, 'Candlemaker', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 476, -231, '{b_ferryman_fork,candlemaker_fork_a,candlemaker_fork_b}', 'candlemaker', 20, null, 'ferryman', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('candlemaker_k0', 'candlemaker', 1, 67, 'Candlemaker', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'notable', 590, -490, '{candlemaker_n0}', 'candlemaker', 20, null, 'ferryman', '{"atk_pct":0.1}', null, 'candlemaker_cap', null, null, null, null),
('candlemaker_n1', 'candlemaker', 1, 68, 'Candlemaker', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 484, -534, '{candlemaker_k0}', 'candlemaker', 22, null, 'ferryman', '{"atk_pct":0.025}', null, 'candlemaker_cap', null, null, null, null),
('candlemaker_m1', 'candlemaker', 1, 69, 'Beeswax', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'notable', 440, -640, '{candlemaker_n1}', 'candlemaker', 20, null, 'ferryman', '{"atk_pct":0.05,"res_all":0.015}', 'm_beeswax', 'candlemaker_cap', null, null, null, null),
('candlemaker_x1', 'candlemaker', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 484, -746, '{candlemaker_m1}', 'candlemaker', 28, null, 'ferryman', '{"atk_pct":0.04}', null, 'candlemaker_cap', null, null, null, null),
('candlemaker_grow', 'candlemaker', 1, 71, 'Candles Poured', 'One is taller than you. It is for somebody nice.', 'multi', 0, 1, 'branch', 'Candlemaker', 'grow', 590, -790, '{candlemaker_x1}', 'candlemaker', 30, null, 'ferryman', '{"atk_pct":0.08}', null, 'candlemaker_cap', null, null, null, '{"deed":"combos","goal":300,"steps":10}'),
('candlemaker_x2', 'candlemaker', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 696, -746, '{candlemaker_grow}', 'candlemaker', 32, null, 'ferryman', '{"skill_pct":0.06}', null, 'candlemaker_cap', null, null, null, null),
('candlemaker_m2', 'candlemaker', 1, 73, 'Fingers That Do Not Burn', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'notable', 740, -640, '{candlemaker_x2}', 'candlemaker', 25, null, 'ferryman', '{"skill_pct":0.05,"crit":0.01}', 'm_fingers_that_do_not_burn', 'candlemaker_cap', null, null, null, null),
('candlemaker_n2', 'candlemaker', 1, 74, 'Candlemaker', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 696, -534, '{candlemaker_m2,candlemaker_k0}', 'candlemaker', 25, null, 'ferryman', '{"skill_pct":0.05}', null, 'candlemaker_cap', null, null, null, null),
('candlemaker_cap', 'candlemaker', 1, 75, 'Lit from Below', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'keystone', 590, -640, '{candlemaker_k0,candlemaker_grow}', 'candlemaker', 35, null, 'ferryman', '{"skill_pct":0.2}', null, null, '{"ghost:dmg":0.05}', 8, null, null),
('candlemaker_x3', 'candlemaker', 1, 76, 'The Draught Under the Door', 'That is how it happens, mostly.', 'multi', 0, 1, 'branch', 'Candlemaker', 'notable', 590, -908, '{candlemaker_grow}', 'candlemaker', 50, null, 'ferryman', '{"atk_pct":0.06,"skill_pct":0.08}', null, null, null, null, null, null),
('candlemaker_x4', 'candlemaker', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 524, -992, '{candlemaker_x3}', 'candlemaker', 55, null, 'ferryman', '{"atk_pct":0.04}', null, null, null, null, null, null),
('candlemaker_x5', 'candlemaker', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Candlemaker', 'minor', 656, -992, '{candlemaker_x3}', 'candlemaker', 60, null, 'ferryman', '{"skill_pct":0.06}', null, null, null, null, null, null),
('candlemaker_x6', 'candlemaker', 1, 79, 'Yours Is Over There', 'You have never looked. It is the only rule you made.', 'multi', 0, 1, 'branch', 'Candlemaker', 'keystone', 590, -1082, '{candlemaker_x4,candlemaker_x5}', 'candlemaker', 65, null, 'ferryman', '{"skill_pct":0.15,"ghost:max":1,"ghost:mana":0.04}', null, null, null, null, null, null),
('coffinmaker_fork_a', 'coffinmaker', 1, 80, 'Lined with Velvet', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'fork', 445, 320, '{b_ferryman_fork}', 'coffinmaker', 20, null, 'ferryman', '{"ghost:shield":0.07}', null, null, null, null, 'coffinmaker_fork', null),
('coffinmaker_fork_b', 'coffinmaker', 1, 81, 'Lined with Lead', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'fork', 511, 320, '{b_ferryman_fork}', 'coffinmaker', 20, null, 'ferryman', '{"ghost:heal":0.06}', null, null, null, null, 'coffinmaker_fork', null),
('coffinmaker_n0', 'coffinmaker', 1, 82, 'Coffinmaker', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 814, 247, '{b_ferryman_fork,coffinmaker_fork_a,coffinmaker_fork_b}', 'coffinmaker', 20, null, 'ferryman', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('coffinmaker_k0', 'coffinmaker', 1, 83, 'Coffinmaker', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'notable', 1010, 110, '{coffinmaker_n0}', 'coffinmaker', 20, null, 'ferryman', '{"def_pct":0.14}', null, 'coffinmaker_cap', null, null, null, null),
('coffinmaker_n1', 'coffinmaker', 1, 84, 'Coffinmaker', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 904, 66, '{coffinmaker_k0}', 'coffinmaker', 22, null, 'ferryman', '{"def_pct":0.035}', null, 'coffinmaker_cap', null, null, null, null),
('coffinmaker_m1', 'coffinmaker', 1, 85, 'Measures Twice', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'notable', 860, -40, '{coffinmaker_n1}', 'coffinmaker', 20, null, 'ferryman', '{"def_pct":0.05,"hp_pct":0.025}', 'm_measures_twice', 'coffinmaker_cap', null, null, null, null),
('coffinmaker_x1', 'coffinmaker', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 904, -146, '{coffinmaker_m1}', 'coffinmaker', 28, null, 'ferryman', '{"def_pct":0.05}', null, 'coffinmaker_cap', null, null, null, null),
('coffinmaker_grow', 'coffinmaker', 1, 87, 'Boxes Sold', 'No complaints. You are proud of that every time.', 'multi', 0, 1, 'branch', 'Coffinmaker', 'grow', 1010, -190, '{coffinmaker_x1}', 'coffinmaker', 30, null, 'ferryman', '{"def_pct":0.08}', null, 'coffinmaker_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('coffinmaker_x2', 'coffinmaker', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 1116, -146, '{coffinmaker_grow}', 'coffinmaker', 32, null, 'ferryman', '{"hp_pct":0.06}', null, 'coffinmaker_cap', null, null, null, null),
('coffinmaker_m2', 'coffinmaker', 1, 89, 'Sawdust in the Beard', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'notable', 1160, -40, '{coffinmaker_x2}', 'coffinmaker', 25, null, 'ferryman', '{"hp_pct":0.05,"thorns":0.04}', 'm_sawdust_in_the_beard', 'coffinmaker_cap', null, null, null, null),
('coffinmaker_n2', 'coffinmaker', 1, 90, 'Coffinmaker', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 1116, 66, '{coffinmaker_m2,coffinmaker_k0}', 'coffinmaker', 25, null, 'ferryman', '{"hp_pct":0.05}', null, 'coffinmaker_cap', null, null, null, null),
('coffinmaker_cap', 'coffinmaker', 1, 91, 'Built to Last', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'keystone', 1010, -40, '{coffinmaker_k0,coffinmaker_grow}', 'coffinmaker', 35, null, 'ferryman', '{"hp_pct":0.2}', null, null, '{"ghost:shield":0.03}', 8, null, null),
('coffinmaker_x3', 'coffinmaker', 1, 92, 'One Was Returned', 'It was too small. You have made him sit since then.', 'multi', 0, 1, 'branch', 'Coffinmaker', 'notable', 1010, -308, '{coffinmaker_grow}', 'coffinmaker', 50, null, 'ferryman', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('coffinmaker_x4', 'coffinmaker', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 944, -392, '{coffinmaker_x3}', 'coffinmaker', 55, null, 'ferryman', '{"def_pct":0.05}', null, null, null, null, null, null),
('coffinmaker_x5', 'coffinmaker', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Coffinmaker', 'minor', 1076, -392, '{coffinmaker_x3}', 'coffinmaker', 60, null, 'ferryman', '{"hp_pct":0.06}', null, null, null, null, null, null),
('coffinmaker_x6', 'coffinmaker', 1, 95, 'Room for Two', 'It was meant kindly.', 'multi', 0, 1, 'branch', 'Coffinmaker', 'keystone', 1010, -482, '{coffinmaker_x4,coffinmaker_x5}', 'coffinmaker', 65, null, 'ferryman', '{"hp_pct":0.15,"ghost:shield":0.06,"coin:start":1}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('nobody_home', 'deathless', 1, 'Nobody Home', 'a blow wounds you', 'You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'The blow lands on somebody who is not there.', '{hit}', false, 12, 4, 'shadow', '{"hit":0.6,"shield":0.06}'),
('already_been_there', 'deathless', 2, 'Already Been There', 'an announced blow comes', 'The blow is halved, the foe is left Chilled and you recover 5% of your health.', 'A Deathless has seen that one before, from both sides.', '{heavy}', false, 18, 6, 'frost', '{"brace":true,"heal":0.05,"opens":"chilled"}'),
('the_wrong_name', 'deathless', 3, 'The Wrong Name', 'a blow would kill you', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'The list says somebody else. It happens.', '{death}', false, 24, 999, 'shadow', '{"save":0.12,"mana":0.1}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'deathless_'), 'deathless', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('deathless_role_revenant', 'deathless', 'class', 'Knocking from the Inside', 'Revenant only. More attack.', 'atk_pct', 0.02, 8, 450, 10, 4, 'revenant', null, 19),
('deathless_role_ferryman', 'deathless', 'class', 'The Other Oar', 'Ferryman only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'ferryman', null, 20),
('study_m_does_not_need_the_oil', 'deathless', 'class', 'Study: Does Not Need the Oil', 'The bonuses of the Does Not Need the Oil mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_does_not_need_the_oil', 20),
('study_m_a_good_place_to_lie_down', 'deathless', 'class', 'Study: A Good Place to Lie Down', 'The bonuses of the A Good Place to Lie Down mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_a_good_place_to_lie_down', 21),
('study_m_nobody_is_counting', 'deathless', 'class', 'Study: Nobody Is Counting', 'The bonuses of the Nobody Is Counting mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_nobody_is_counting', 22),
('study_m_buried_with_it', 'deathless', 'class', 'Study: Buried with It', 'The bonuses of the Buried with It mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_buried_with_it', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('deathless', 'class', 'Revenant'),
('deathless', 'class2', 'Ferryman')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('deathless_a', 5, 'mend', null, null, 0.1, null, 'Waits until You Get Up'),
('deathless_b', 5, 'blow', 2, 1, null, null, 'Fetches the Oar')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_deathless_a_0', 'class', 'deathless', 0, 'Digs It Up Again', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_deathless_a_1', 'class', 'deathless', 1, 'Barks at Nothing', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_deathless_a_2', 'class', 'deathless', 2, 'It Was Not Nothing', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_deathless_a_3', 'class', 'deathless', 3, 'Lies on the Grave', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_deathless_a_4', 'class', 'deathless', 4, 'Three Heads Would Help', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_deathless_a_5', 'class', 'deathless', 5, 'Waits until You Get Up', 'Skill, every 5 turns: waits, wags and heals you for 10%.', 1, 'skill', '{"sk_deathless_a":1}'),
('cls_deathless_a_6', 'class', 'deathless', 6, 'Good, and Dead, and Good', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_deathless_b_0', 'class2', 'deathless', 0, 'Smells the Water', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_deathless_b_1', 'class2', 'deathless', 1, 'Sits in the Bow', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_deathless_b_2', 'class2', 'deathless', 2, 'Shakes Itself Dry', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_deathless_b_3', 'class2', 'deathless', 3, 'Checks the Tickets', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_deathless_b_4', 'class2', 'deathless', 4, 'Will Not Leave the Boat', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_deathless_b_5', 'class2', 'deathless', 5, 'Fetches the Oar', 'Skill, every 5 turns: brings the oar at full speed for 200% damage.', 1, 'skill', '{"sk_deathless_b":1}'),
('cls_deathless_b_6', 'class2', 'deathless', 6, 'Has Been Across and Back', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('graveyard_dog', 'Graveyard Dog', '🐕', 'fighter', 'physical', 'fetches', 0.45, 0.6, 0.4, 0, false, 13, 2900, 570, 'It belongs to nobody who is alive. It is very well fed. You have decided not to think about that.', 13, 'deathless')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_deathless'), s.city, 'The gravedigger''s hut', s.kind, 'deathless', s.area, s.x + 13, s.y + -4, null, s.sort + 8, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'deathless', 'The gravedigger''s hut', f.kind, 'deathless', f.area, 74, 40, 'A hut behind the last wall. The door is low, so that everybody who comes in has to bow. Tolliver finds it funny.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 45, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('gravespade', 'Grave Spade', 'gravespade', 2, true, false, 0.02, 0, 0, 0, 0.05, 0.95, 2, 'Two-handed: a gravedigger''s spade with a good edge on it. It hits with your Vitality and half of your Strength. +2% critical chance, and one blow in twenty stuns. Reach 2.', 26, 'vit', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('gravespades', 'Grave spades', 'weapon', 'Grave spades. The Weaponsmith does not know who asked for them.', 36)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_gravespade_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'gravespade', t.armor_type, 'gravespades', t.prof_level,
       t.spirit, 0, 0, 0, t.dex, 0, 0, round(t.req_dex * 0.9)::int, 0, 0, 0, t.spell_power
  from (values (1, 'Garden Spade'), (2, 'Village Spade'), (3, 'Churchyard Spade'), (4, 'Plague Spade'), (5, 'Barrow Spade'), (6, 'Bone-Handled Spade'), (7, 'Black Iron Spade'), (8, 'Moonless Spade'), (9, 'Royal Crypt Spade'), (10, 'Last Spade')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_shroud_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'It fits everybody. That is what it is for.', t.wtype, t.armor_type, t.prof, t.prof_level,
       t.spirit, 0, 0, 0, t.dex, 0, 0, round(t.req_dex * 0.5)::int, 0, 0, 0, t.spell_power
  from (values (1, 'Linen Shroud'), (2, 'Homespun Shroud'), (3, 'Muddy Shroud'), (4, 'Hemmed Shroud'), (5, 'Waxed Shroud'), (6, 'Pilgrim Shroud'), (7, 'Silken Shroud'), (8, 'Moth-Grey Shroud'), (9, 'Queen''s Shroud'), (10, 'Empty Shroud')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, vit, value, flavor, wtype, prof) values
('borrowed_spade', 'Borrowed Spade', 'weapon', 'trash', 1, 4, 1, 2, 'It was leaning against a stone. The stone has your birthday on it.', 'gravespade', 'gravespades') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, vit, str, value, flavor, wtype, prof, prof_level, req_str) values
('grandmothers_garden_spade', 'Grandmother''s Garden Spade', 'weapon', 'common', 6, 16, 3, 0, 39, 'The roses were always the best in the street. Nobody asked.', 'gravespade', 'gravespades', 5, 3),
('half_past_the_funeral', 'Half Past the Funeral', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'The last owner was late once. He was not late a second time.', 'gravespade', 'gravespades', 10, 6),
('turnip_lifter', 'Turnip Lifter', 'weapon', 'common', 16, 40, 4, 1, 224, 'It says so on the handle. The turnips had buttons.', 'gravespade', 'gravespades', 20, 9),
('one_for_the_king', 'One for the King', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'He was buried with it. He did not dig himself out with it.', 'gravespade', 'gravespades', 30, 12),
('wet_clay', 'Wet Clay', 'weapon', 'common', 26, 64, 5, 1, 559, 'It never comes off. After a while you stop trying.', 'gravespade', 'gravespades', 40, 14),
('what_the_monks_planted', 'What the Monks Planted', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'It did come up. That was the trouble.', 'gravespade', 'gravespades', 50, 17),
('short_work', 'Short Work', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'The blade is short. The conversations are shorter.', 'gravespade', 'gravespades', 50, 20),
('the_legions_only_spade', 'The Legion''s Only Spade', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'Six thousand men and one spade. It has a lot to tell.', 'gravespade', 'gravespades', 60, 23),
('down_to_the_sea', 'Down to the Sea', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'Somebody started in the mountains. He got there.', 'gravespade', 'gravespades', 60, 26),
('warm_on_one_side', 'Warm on One Side', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It is not the side in the sun.', 'gravespade', 'gravespades', 70, 30),
('frozen_ground', 'Frozen Ground', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'You have to wait for spring, they said. You did not wait.', 'gravespade', 'gravespades', 70, 33),
('room_for_one_more', 'Room for One More', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'There always is. You have looked.', 'gravespade', 'gravespades', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, vit = excluded.vit, str = excluded.str, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_str = excluded.req_str;

insert into public.zone_loot (zone_id, item_id, chance) values
('eastmarch_place', 'grandmothers_garden_spade', 0.02),
('lanternglade_place', 'half_past_the_funeral', 0.02),
('kp_mossring', 'turnip_lifter', 0.02),
('kp_kingbarrow', 'one_for_the_king', 0.02),
('kp_drownmist', 'wet_clay', 0.02),
('kp_greycloister', 'what_the_monks_planted', 0.02),
('geode_hollow_place', 'short_work', 0.02),
('cp_pale_barrows', 'the_legions_only_spade', 0.02),
('cp_sunkcrag', 'down_to_the_sea', 0.02),
('cp_obsidsands', 'warm_on_one_side', 0.02),
('cp_thornrime', 'frozen_ground', 0.02),
('cp_gnarl_old_hunt', 'room_for_one_more', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_gravespade'), 'shop_featherhat', 'shop_shroud'), s.price, s.sort + 8
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2), r.gold, r.tier, 600 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_gravespade') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 80, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_shroud') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_gravespade'), 'shop_featherhat', 'shop_shroud') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_gravespade'), 'shop_featherhat', 'shop_shroud'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''augur'' then array[2,3,6,5,3,8,3]', 'when ''augur'' then array[2,3,6,5,3,8,3] when ''deathless'' then array[6,3,2,9,3,3,4]');
select pg_temp.patch('public.class_name(text)', 'when ''augur'' then ''Augur''', 'when ''augur'' then ''Augur'' when ''deathless'' then ''Deathless''');
select pg_temp.patch('public.class_weapon(text)', 'when ''augur'' then ''fifty_one_cards''', 'when ''augur'' then ''fifty_one_cards'' when ''deathless'' then ''borrowed_spade''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''augur'' then 16', 'when ''augur'' then 16 when ''deathless'' then 12');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''augur'' then 16', 'when ''augur'' then 16 when ''deathless'' then 12');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''augur'' then 10 + c.level * 3', 'when ''augur'' then 10 + c.level * 3 when ''deathless'' then 12 + c.level * 4');
-- A grave spade hits with Vitality and half of Strength.
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''spirit'' then e_spi + case when wt = ''deck''', 'when ''vit'' then e_vit + e_str * 0.5 /* v0357 */ when ''spirit'' then e_spi + case when wt = ''deck''');
insert into public.class_balance (class, dmg, hp) values ('deathless', 1.75, 0.6) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('ghost_candles', 3, 'candles of a Deathless'),
  ('ghost_relight', 4, 'turns in the body until one of them burns again'),
  ('ghost_dmg', 0.2, 'damage a Deathless adds outside the body'),
  ('ghost_kill', 0.35, 'health the body gets up with after a kill'),
  ('ghost_home', 0.1, 'health left when a fight ends and the body is still down'),
  ('ghost_ring', 2, 'candles in the ring: none of them lights again there'),
  ('ghost_ring_atk', 0.283, 'in the ring: the part of their attack a Deathless brings'),
  ('ghost_ring_atk_level', 0.0167, 'and how much more for each level (0.55 at least, 1 at most)'),
  ('ghost_ring_hp', -0.2, 'the same for health'),
  ('ghost_ring_hp_level', 0.03, 'and for each level (0.45 at least, 1 at most)'),
  ('ghost_ring_taken', 0.5, 'the part of a blow a fighter outside the body still takes in the ring'),
  ('breath_hit', 15, 'Revenant: Breath for an attack from outside'),
  ('breath_skill', 25, 'the same for a skill'),
  ('breath_dmg', 0.002, 'damage that every point of Breath adds'),
  ('breath_rise', 0.4, 'health the body gets up with at 100 Breath'),
  ('breath_rises', 3, 'how often in one fight'),
  ('scar_dmg', 0.12, 'damage that every scar adds'),
  ('scar_max', 3, 'scars that count'),
  ('tear_base', 0.4, 'Tear Loose: part of the attack'),
  ('tear_gone', 1.6, 'and how much more when the body has no health left'),
  ('coin_dmg', 0.05, 'Ferryman: damage that every Coin on the foe adds'),
  ('coin_toll', 0.4, 'part of the attack that every collected Coin hits with'),
  ('coin_light', 2, 'with so many collected Coins a candle lights again (not in the ring)'),
  ('coin_heal', 0.04, 'health that every collected Coin brings'),
  ('coin_cap', 4, 'Coins a foe can carry'),
  ('cross_coins', 2, 'Coins The Crossing leaves')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Candles, Breath and Coins: arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''doomreader'' then ''doom''', 'when ''revenant'' then ''breath'' when ''ferryman'' then ''coins''   /* v0357 */
    when ''doomreader'' then ''doom''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''augur'' then ''cards'' end', 'when cls = ''augur'' then ''cards'' when cls = ''deathless'' then ''ghost'' end');
select pg_temp.patch('public.cm_new(text, text)', '/* v0354, v0355 */,', '/* v0354, v0355 */, ''wk'', case when cls = ''deathless'' then public.ct(''ghost_candles'')::int end, ''wm'', case when cls = ''deathless'' then public.ct(''ghost_candles'')::int end /* v0357 */,');
select pg_temp.patch('public.cm_top(jsonb)', 'when ''cards'' then 5', 'when ''breath'' then 100 when ''coins'' then public.ct(''coin_cap'')::int + public.cm_x(cm, ''coin:cap'')::int when ''ghost'' then public.cm_i(cm, ''wm'') /* v0357 */ when ''cards'' then 5');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''cards'' then jsonb_build_object', '    when ''breath'' then jsonb_build_object(''name'', ''Breath'', ''n'', public.cm_i(cm, ''n''), ''max'', 100)
    when ''coins'' then jsonb_build_object(''name'', ''Coins'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''ghost'' then jsonb_build_object(''name'', ''Candles'', ''n'', public.cm_i(cm, ''wk''), ''max'', public.cm_i(cm, ''wm''))
    when ''cards'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''row'', ''dice'', ''toss'']', '''row'', ''dice'', ''toss'', ''ghost'', ''breath'', ''scar'', ''tear'', ''coin'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''dice:dmg'', ''toss:dmg'')', '''dice:dmg'', ''toss:dmg'', ''ghost:dmg'', ''scar:dmg'', ''tear:dmg'', ''coin:dmg'')');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''c'' = ''augur'' and x ? ''sure:start''', '  if cm ? ''wk'' then   /* v0357: in the ring no more than one candle more */
    if x ? ''ghost:max'' then cm := cm || jsonb_build_object(''wm'', public.cm_i(cm, ''wm'') + case when cm ? ''rg'' then 1 else (x ->> ''ghost:max'')::int end); cm := cm || jsonb_build_object(''wk'', cm -> ''wm''); end if;
    if cm ->> ''k'' = ''breath'' and x ? ''breath:start'' then cm := cm || jsonb_build_object(''n'', least(100, (x ->> ''breath:start'')::int)); end if;
    if cm ->> ''k'' = ''coins'' and x ? ''coin:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), (x ->> ''coin:start'')::int)); end if;
  end if;
  if cm ->> ''c'' = ''augur'' and x ? ''sure:start''');
select pg_temp.patch('public.tune_map(uuid)', '''omen:dmg'', ''row:dmg'']', '''omen:dmg'', ''row:dmg'', ''ghost:dmg'', ''ghost:light'', ''ghost:rise'', ''scar:dmg'', ''scar:max'', ''tear:dmg'', ''coin:dmg'', ''coin:toll'', ''coin:heal'', ''coin:cap'', ''ghost:heal'']');

/* Why the step out of the body or back into it is not possible now. */
create or replace function public.ghost_refuse(cm jsonb, turn int) returns text language plpgsql immutable set search_path = public as $$
begin
  if cm is null or not cm ? 'wk' then return 'none'; end if;
  if cm ? 'bo' then return 'down'; end if;
  if (cm ->> 'gs')::int = turn then return 'done'; end if;
  if not cm ? 'gh' and public.cm_i(cm, 'wk') <= 0 then return 'dark'; end if;
  return null;
end $$;
/* What part of the health the body has lost: 1 when it lies on the ground. */
create or replace function public.ghost_gone(cm jsonb, hp numeric, mx numeric) returns numeric language plpgsql immutable set search_path = public as $$
begin
  if cm ? 'bo' then return 1; end if;
  return greatest(0, least(1, 1 - coalesce((cm ->> 'bh')::numeric, hp) / greatest(1, mx)));
end $$;
create or replace function public.breath_add(cm jsonb, p_n numeric) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return cm || jsonb_build_object('n', greatest(0, least(100, public.cm_i(cm, 'n') + round(p_n * (1 + public.cm_x(cm, 'breath:gain')))::int)));
end $$;
create or replace function public.coin_add(cm jsonb, p_n int) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  return cm || jsonb_build_object('n', greatest(0, least(public.cm_top(cm), public.cm_i(cm, 'n') + p_n)));
end $$;
/* The body is there again, with bh health (null: whatever it had). */
create or replace function public.ghost_in(cm jsonb) returns jsonb language plpgsql immutable as $$
begin
  return cm - array['gh', 'bh', 'bo', 'bn'] || '{"wt": 0}';
end $$;
/* How hard every collected Coin hits, and Tear Loose. */
create or replace function public.coin_blow(cm jsonb) returns numeric language plpgsql stable set search_path = public as $$
begin
  return public.ct('coin_toll') * (1 + public.cm_x(cm, 'coin:toll')) * public.cm_i(cm, 'n');
end $$;
create or replace function public.tear_blow(cm jsonb, p_gone numeric) returns numeric language plpgsql stable set search_path = public as $$
begin
  return (public.ct('tear_base') + public.ct('tear_gone') * p_gone) * (1 + public.cm_x(cm, 'tear:dmg'));
end $$;
create or replace function public.scar_n(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return least(public.cm_i(cm, 'sc'), public.ct('scar_max')::int + public.cm_x(cm, 'scar:max')::int);
end $$;
select pg_temp.patch('public.act_free(text)', '''skill:it_is_written'',', '''skill:tear_loose'', ''skill:the_crossing'', ''skill:it_is_written'',');

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ->> ''c'' = ''augur'' then   /* v0356 */', '  if cm ? ''wk'' then   /* v0357 */
    m := m * (1 + (public.ct(''scar_dmg'') + public.cm_x(cm, ''scar:dmg'')) * public.scar_n(cm));
    if cm ? ''gh'' then m := m * (1 + public.ct(''ghost_dmg'') + public.cm_x(cm, ''ghost:dmg'')); end if;
    if k = ''breath'' then m := m * (1 + public.ct(''breath_dmg'') * n); end if;
    if k = ''coins'' then m := m * (1 + (public.ct(''coin_dmg'') + public.cm_x(cm, ''coin:dmg'')) * n); end if;
  end if;
  if cm ->> ''c'' = ''augur'' then   /* v0356 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ->> ''c'' = ''augur'' then   /* v0356 */', '  if cm ? ''wk'' and dmg then   /* v0357 */
    if sk.fx ? ''out'' and cm ? ''gh'' then m := m * (1 + (sk.fx ->> ''out'')::numeric / (sk.mult * greatest(1, sk.hits))); end if;
    if sk.fx ? ''gone'' then m := m * (1 + (sk.fx ->> ''gone'')::numeric * public.ghost_gone(cm, coalesce((ctx ->> ''hp'')::numeric, 1), coalesce((ctx ->> ''max'')::numeric, 1)) / (sk.mult * greatest(1, sk.hits))); end if;
    if sk.fx ? ''toll'' and k = ''coins'' and n > 0 then m := m * (1 + (sk.fx ->> ''toll'')::numeric * n / (sk.mult * greatest(1, sk.hits))); end if;
    if sk.fx ? ''snuff'' and public.cm_i(cm, ''wk'') > 1 then
      m := m * (1 + (sk.fx ->> ''snuff'')::numeric / (sk.mult * greatest(1, sk.hits)));
      cm := cm || jsonb_build_object(''wk'', public.cm_i(cm, ''wk'') - 1);
      lg := lg || to_jsonb(''One of your candles goes out, and its light goes into the blow.''::text);
    end if;
  end if;
  if cm ->> ''c'' = ''augur'' then   /* v0356 */');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ->> ''c'' = ''augur'' and kind = ''skill'' then   /* v0356 */', '  if cm ? ''wk'' then   /* v0357 */
    if k = ''breath'' then
      if cm ? ''gh'' and dmg and landed > 0 then cm := public.breath_add(cm, public.ct(case kind when ''basic'' then ''breath_hit'' else ''breath_skill'' end)); end if;
      if kind = ''skill'' and sk.fx ? ''breath'' then cm := public.breath_add(cm, (sk.fx ->> ''breath'')::numeric); end if;
      if cm ? ''bo'' and public.cm_i(cm, ''n'') >= 100 and public.cm_i(cm, ''ru'') < public.ct(''breath_rises'') then rid := rid || ''[{"t": "rise"}]''::jsonb; end if;
    end if;
    if kind = ''skill'' then
      if sk.fx ? ''coin'' and k = ''coins'' then cm := public.coin_add(cm, (sk.fx ->> ''coin'')::int); end if;
      if sk.fx ? ''wick'' then cm := cm || jsonb_build_object(''wk'', least(public.cm_i(cm, ''wm''), public.cm_i(cm, ''wk'') + (sk.fx ->> ''wick'')::int)); end if;
      if sk.fx ? ''slip'' and not cm ? ''gh'' and public.cm_i(cm, ''wk'') > 0 then rid := rid || ''[{"t": "slip"}]''::jsonb; end if;
    end if;
  end if;
  if cm ->> ''c'' = ''augur'' and kind = ''skill'' then   /* v0356 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ->> ''k'' = ''luck'' and length(cm ->> ''rw'') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> ''rw'') || public.card_suit(sk)) ->> ''k'' = ''same''', '    when cm ? ''wk'' and sk.fx ? ''toll'' and public.cm_i(cm, ''n'') >= 3 then 64   /* v0357 */
    when cm ? ''wk'' and sk.fx ? ''out'' and cm ? ''gh'' then 60
    when cm ? ''wk'' and sk.fx ? ''gone'' and (cm ? ''bo'' or (cm ? ''bh'' and public.cm_i(cm, ''bh'') < public.cm_i(cm, ''bm'') / 2)) then 62
    when cm ? ''wk'' and sk.fx ? ''wick'' and public.cm_i(cm, ''wk'') < public.cm_i(cm, ''wm'') then 45
    when cm ->> ''k'' = ''luck'' and length(cm ->> ''rw'') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> ''rw'') || public.card_suit(sk)) ->> ''k'' = ''same''');
select pg_temp.patch('public.cm_taken(jsonb)', 'case when cm ? ''oh'' then', 'case when cm ? ''gh'' then public.ct(''ghost_ring_taken'') /* v0357: only the ring asks this of somebody outside */ when cm ? ''oh'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 4b. A shroud counts as medium armor (every line was copied from a light hat)
-- ---------------------------------------------------------------------------------------------------------------
update public.item_templates t set armor_type = b.armor_type, prof = b.prof, def = b.def
  from generate_series(1, 10) g join public.item_templates b on b.id = 'shop_medium_head_' || g where t.id = 'shop_shroud_' || g;
update public.recipes r set inputs = b.inputs, prof = b.prof, station = b.station
  from generate_series(1, 10) g join public.recipes b on b.id = 'r_shop_medium_head_' || g where r.id = 'r_shop_shroud_' || g;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* Out of the body. p_free: the step of the turn; a skill that takes the hero out does not count as one. */
create or replace function public.ghost_out(b public.battles, p_free boolean) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if cm is null or cm ? 'gh' or public.cm_i(cm, 'wk') <= 0 or b.hero_hp <= 0 then return b; end if;
  b := public.b_cm_set(b, cm || jsonb_build_object('gh', 1, 'bh', b.hero_hp, 'bm', b.hero_max_hp) || case when p_free then jsonb_build_object('gs', b.turn) else '{}'::jsonb end);
  b.hero_hp := b.hero_max_hp; b.guarding := false;
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_out', '[]'::jsonb, 'You step out of your body. It stays where it is and looks surprised.');
  return b;
end $$;
/* Back into the body. Whoever steps back in collects the Coins; whoever is put back by the last candle does not. */
create or replace function public.ghost_home(b public.battles, p_free boolean) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := 0; h int; blow numeric; lit boolean;
begin
  if cm is null or not cm ? 'gh' or cm ? 'bo' then return b; end if;
  if p_free and cm ->> 'k' = 'coins' then n := public.cm_i(cm, 'n'); blow := public.coin_blow(cm); end if;
  h := public.cm_i(cm, 'bh');
  b.hero_hp := greatest(1, least(b.hero_max_hp, h + round(b.hero_max_hp * n * (public.ct('coin_heal') + public.cm_x(cm, 'coin:heal')) * (1 + public.hn(b, 'heal_pow')))))::int;
  lit := n >= public.ct('coin_light') and public.cm_i(cm, 'wk') < public.cm_i(cm, 'wm');
  cm := public.ghost_in(cm) || case when p_free then jsonb_build_object('gs', b.turn) else '{}'::jsonb end || case when n > 0 then '{"n": 0}'::jsonb else '{}'::jsonb end
        || case when lit then jsonb_build_object('wk', public.cm_i(cm, 'wk') + 1) else '{}'::jsonb end;
  b := public.b_cm_set(b, cm);
  b.log := b.log || case when p_free then public.log_ev(b.turn, 'hero', 'l_ghost_in', '[]'::jsonb, 'You step back into your body. It has gone cold in the meantime.')
                         else public.log_ev(b.turn, 'hero', 'l_ghost_dark', '[]'::jsonb, 'The last candle goes out. You are back in your body.') end;
  if n > 0 then
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_coin_take', jsonb_build_array(n, b.hero_hp - h), format('You collect what you are owed: Coins %s, and +%s HP.', n, b.hero_hp - h));
    if lit then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_light', jsonb_build_array(cm -> 'wk', cm -> 'wm'), format('A candle burns again (%s of %s).', cm ->> 'wk', cm ->> 'wm')); end if;
    b := public.cm_m_dmg(b, public.hn(b, 'atk') * blow, 'shadow', 'The toll is paid');
  end if;
  return b;
end $$;
/* The body gets up: after a kill, or by itself at 100 Breath. */
create or replace function public.ghost_rise(b public.battles, p_why text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if cm is null or not cm ? 'bo' then return b; end if;
  b.hero_hp := greatest(1, least(b.hero_max_hp, round(b.hero_max_hp * (public.ct(case p_why when 'kill' then 'ghost_kill' else 'breath_rise' end) + public.cm_x(cm, 'ghost:rise')))))::int;
  cm := public.ghost_in(cm) || jsonb_build_object('wk', greatest(1, public.cm_i(cm, 'wk')), 'gs', b.turn);
  if p_why = 'breath' then
    cm := cm || jsonb_build_object('n', 0, 'ru', public.cm_i(cm, 'ru') + 1, 'sc', public.cm_i(cm, 'sc') + 1);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_breath', jsonb_build_array(b.hero_hp), format('Enough Breath for one more life. Your body gets up with %s HP and a new scar.', b.hero_hp));
  else
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_kill', jsonb_build_array(b.hero_hp), format('Something leaves, and you take its place in the queue: your body gets up with %s HP.', b.hero_hp));
  end if;
  return public.b_cm_set(b, cm);
end $$;
/* Something died: a body that is down gets up, and after the last one everybody goes home. */
create or replace function public.ghost_kill(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if public.b_cm(b) ? 'bo' then return public.ghost_rise(b, 'kill'); end if;
  if b.status = 'won' then b.hero_hp := greatest(1, public.cm_i(public.b_cm(b), 'bh')); b := public.b_cm_set(b, public.ghost_in(public.b_cm(b))); end if;
  return b;
end $$;
/* The fight is over, whoever ended it. */
create or replace function public.ghost_settle(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  b.hero_hp := case when b.status = 'lost' then 0 when cm ? 'bo' then greatest(1, round(b.hero_max_hp * public.ct(case b.status when 'won' then 'ghost_kill' else 'ghost_home' end))) else greatest(1, public.cm_i(cm, 'bh')) end::int;
  return public.b_cm_set(b, public.ghost_in(cm));
end $$;
/* A killing blow, and a candle still burns: only the body falls. */
create or replace function public.ghost_fall(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if b.hero_hp > 0 or b.status <> 'active' or cm ? 'gh' or public.cm_i(cm, 'wk') <= 0 then return b; end if;
  b.hero_hp := b.hero_max_hp;
  b.h_state := (b.h_state - 'bleed' - 'burn' - 'poison') || jsonb_build_object('sf', 'g', 'cm', cm || jsonb_build_object('gh', 1, 'bh', 0, 'bm', b.hero_max_hp, 'bo', 1, 'bn', 1));
  return b;
end $$;
select pg_temp.patch('public.soul_fall(public.battles)', 'begin
  if b.hero_hp > 0', 'begin
  if cm ? ''wk'' then return public.ghost_fall(b); end if;   /* v0357 */
  if b.hero_hp > 0');
select pg_temp.patch('public.soul_fell(public.battles)', '  b.log := b.log || case when b.h_state ->> ''sf'' = ''d''', '  b.log := b.log || case when b.h_state ->> ''sf'' = ''g'' then public.log_ev(b.turn, ''monster'', ''l_ghost_fell'', ''[]''::jsonb, ''Your body falls. You do not.'')   /* v0357 */
                         when b.h_state ->> ''sf'' = ''d''');
select pg_temp.patch('public.soul_hp(public.battles)', '  return b.hero_hp;', '  if b.h_state -> ''cm'' ? ''bh'' then return (public.ghost_settle(b)).hero_hp; end if;   /* v0357 */
  return b.hero_hp;');
alter function public.soul_hp(public.battles) stable;
select pg_temp.patch('public.battle_hurt_v0345(public.battles, numeric, text, boolean)', 'if b.hero_hp <= 0 and cm ? ''oh'' then', 'if b.hero_hp <= 0 and cm ?| array[''oh'', ''wk''] /* v0357 */ then');
select pg_temp.patch('public.battle_h_tick(public.battles)', 'if b.hero_hp <= 0 and hs -> ''cm'' ? ''oh'' then', 'if b.hero_hp <= 0 and hs -> ''cm'' ?| array[''oh'', ''wk''] /* v0357 */ then');
-- What the body has waits for the hero to come back.
select pg_temp.patch('public.battle_h_tick(public.battles)', 'array[''bleed'', ''burn'', ''poison''] loop
    if hs ? k then', 'array[''bleed'', ''burn'', ''poison''] loop
    if hs ? k and not coalesce(hs -> ''cm'' ? ''gh'', false) /* v0357 */ then');
-- Nobody is there who could be hurt.
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)', 'begin
  if b.hero -> ''web'' ? ''w'' then raw', 'begin
  if b.h_state -> ''cm'' ? ''gh'' then b.h_state := b.h_state || ''{"last": 0, "soak": 0, "lastr": 0, "blk": false}''; return b; end if;   /* v0357 */
  if b.hero -> ''web'' ? ''w'' then raw');
select pg_temp.patch('public.battle_hit_v0170(public.battles, numeric, boolean, text, text)', '''counter'')::boolean, false) and public.in_melee(b) then', '''counter'')::boolean, false) and public.in_melee(b) and not coalesce(b.h_state -> ''cm'' ? ''gh'', false) /* v0357 */ then');
select pg_temp.patch('public.battle_monster_strike_v0170(public.battles)', '      for i in 1 .. nhit loop
', '      for i in 1 .. nhit loop
        if b.h_state -> ''cm'' ? ''gh'' then   /* v0357 */
          b.log := b.log || public.log_ev(b.turn, ''monster'', ''l_ghost_through'', jsonb_build_array(nm), format(''%s strikes, and the blow goes right through you.'', nm));
          exit;
        end if;
');
select pg_temp.patch('public.battle_pack_strike_v0345(public.battles, integer)', '    if public.rnd() < public.hn(b, ''dodge'') then', '    if b.h_state -> ''cm'' ? ''gh'' then   /* v0357 */
      b.log := b.log || public.log_ev(b.turn, ''monster'', ''l_ghost_through'', jsonb_build_array(nm), format(''%s strikes, and the blow goes right through you.'', nm));
      continue;
    end if;
    if public.rnd() < public.hn(b, ''dodge'') then');
-- An answer is for a blow that would land.
select pg_temp.patch('public.answer_ready(public.battles, text[])', 'begin
  if an is null', 'begin
  if b.h_state -> ''cm'' ? ''gh'' then return null; end if;   /* v0357 */
  if an is null');
select pg_temp.patch('public.when_battle(public.battles)', 'if b.hero_hp < b.hero_max_hp * 0.35 then c := c || ''hurt''::text; elsif b.hero_hp >= b.hero_max_hp * 0.95', 'if coalesce((b.h_state -> ''cm'' ->> ''bh'')::int, b.hero_hp) /* v0357 */ < b.hero_max_hp * 0.35 then c := c || ''hurt''::text; elsif coalesce((b.h_state -> ''cm'' ->> ''bh'')::int, b.hero_hp) >= b.hero_max_hp * 0.95');
select pg_temp.patch('public.battle_m_down(public.battles)', '  b := public.battle_m_down_v0170(b);
', '  b := public.battle_m_down_v0170(b);
  if b.h_state -> ''cm'' ? ''gh'' and (b.status = ''won'' or b.m_state ->> ''phase'' is not distinct from ph) then b := public.ghost_kill(b); end if;   /* v0357 */
');
select pg_temp.patch('public.battle_conclude(public.battles)', '  if b.ended_at is not null then return b; end if;
', '  if b.ended_at is not null then return b; end if;
  if b.h_state -> ''cm'' ? ''gh'' then b := public.ghost_settle(b); end if;   /* v0357 */
');
/* A turn begins: candles burn down outside and light again in the body. */
create or replace function public.ghost_begin(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int; x numeric;
begin
  if not cm ? 'gh' then
    if public.cm_i(cm, 'wk') >= public.cm_i(cm, 'wm') then return b; end if;
    cm := cm || jsonb_build_object('wt', public.cm_i(cm, 'wt') + 1);
    if public.cm_i(cm, 'wt') >= greatest(1, public.ct('ghost_relight') - public.cm_x(cm, 'ghost:light')) then
      cm := cm || jsonb_build_object('wt', 0, 'wk', public.cm_i(cm, 'wk') + 1);
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_light', jsonb_build_array(cm -> 'wk', cm -> 'wm'), format('A candle burns again (%s of %s).', cm ->> 'wk', cm ->> 'wm'));
    end if;
    return public.b_cm_set(b, cm);
  end if;
  if cm ? 'bo' and cm ->> 'k' = 'breath' and public.cm_i(cm, 'n') >= 100 and public.cm_i(cm, 'ru') < public.ct('breath_rises') then return public.ghost_rise(b, 'breath'); end if;
  if cm ? 'bn' then return public.b_cm_set(b, cm - 'bn'); end if;
  -- A turn has ended outside.
  if cm ->> 'k' = 'coins' and not cm ? 'bo' then
    n := public.cm_i(cm, 'n'); cm := public.coin_add(cm, 1);
    if public.cm_i(cm, 'n') > n then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_coin_leave', jsonb_build_array(cm -> 'n'), format('One Coin more for the way over (%s).', cm ->> 'n')); end if;
  end if;
  x := public.cm_x(cm, 'ghost:heal');
  if x > 0 and not cm ? 'bo' then cm := cm || jsonb_build_object('bh', least(b.hero_max_hp, public.cm_i(cm, 'bh') + round(b.hero_max_hp * x * (1 + public.hn(b, 'heal_pow'))))::int); end if;
  x := public.cm_x(cm, 'ghost:shield');
  if x > 0 then b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp * x))::int; end if;
  x := public.cm_x(cm, 'ghost:mana');
  if x > 0 then b.mana := least(b.max_mana, b.mana + round(b.max_mana * x))::int; end if;
  if cm ? 'bo' and cm ->> 'k' = 'coins' and public.cm_i(cm, 'wk') <= 1 and public.cm_i(cm, 'n') > 0 then
    cm := cm || jsonb_build_object('n', public.cm_i(cm, 'n') - 1);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_coin_burn', jsonb_build_array(cm -> 'n'), format('The last candle flickers. You pay it with a Coin (%s left).', cm ->> 'n'));
  else cm := cm || jsonb_build_object('wk', public.cm_i(cm, 'wk') - 1); end if;
  b := public.b_cm_set(b, cm);
  if public.cm_i(cm, 'wk') > 0 then return b; end if;
  if not cm ? 'bo' then return public.ghost_home(b, false); end if;
  if b.group_id is not null then   -- a party fight has no hook for somebody who falls here: a friend holds the last light
    b.hero_hp := 1;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_held', '[]'::jsonb, 'The last candle goes out. Somebody pulls you to your feet: you are back in your body, with 1 HP.');
    return public.b_cm_set(b, public.ghost_in(cm));
  end if;
  b.status := 'lost'; b.hero_hp := 0;
  b.log := b.log || public.log_ev(b.turn, 'monster', 'l_ghost_end', '[]'::jsonb, 'The last candle goes out.');
  b.log := b.log || public.log_ev(b.turn, 'info', 'l_fall', '[]'::jsonb, 'You fall.');
  return b;
end $$;
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.h_state -> ''cm'' ->> ''c'' = ''augur'' then b := public.hand_begin(b); end if;   /* v0356 */', '  if b.h_state -> ''cm'' ->> ''c'' = ''augur'' then b := public.hand_begin(b); end if;   /* v0356 */
  if b.h_state -> ''cm'' ? ''wk'' then b := public.ghost_begin(b); if b.status <> ''active'' then return b; end if; end if;   /* v0357 */');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''draw'' then   /* v0356 */', '    elsif t = ''rise'' then b := public.ghost_rise(b, ''breath'');   /* v0357 */
    elsif t = ''slip'' then if b.status = ''active'' then b := public.ghost_out(b, false); end if;
    elsif t = ''draw'' then   /* v0356 */');

create or replace function public.ghost_step(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); no text := public.ghost_refuse(cm, b.turn);
begin
  if no is null then return case when cm ? 'gh' then public.ghost_home(b, true) else public.ghost_out(b, true) end; end if;
  if no = 'done' then raise exception 'You have been through that door once this turn' using detail = public.err_ev('e_ghost_done', '[]'::jsonb); end if;
  if no = 'down' then raise exception 'Your body is down. There is nothing to step back into' using detail = public.err_ev('e_ghost_down', '[]'::jsonb); end if;
  if no = 'dark' then raise exception 'No candle burns' using detail = public.err_ev('e_ghost_dark', '[]'::jsonb); end if;
  raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb);
end $$;
/* Tear Loose and The Crossing: no turn. */
create or replace function public.ghost_kit(b public.battles, p_id text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s public.skills; blow numeric;
begin
  select * into s from public.battle_skills(b) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  if s.fx ? 'cross' and public.cm_i(cm, 'wk') < 2 then raise exception 'You need two burning candles for that' using detail = public.err_ev('e_ghost_two', '[]'::jsonb); end if;
  if not cm ? 'gh' and public.cm_i(cm, 'wk') < 1 then raise exception 'No candle burns' using detail = public.err_ev('e_ghost_dark', '[]'::jsonb); end if;
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  if s.fx ? 'tear' then
    blow := public.tear_blow(cm, public.ghost_gone(cm, b.hero_hp, b.hero_max_hp));
    b := public.ghost_out(b, false);
    return public.cm_m_dmg(b, public.hn(b, 'atk') * blow, 'shadow', 'You tear yourself loose');
  end if;
  b := public.b_cm_set(b, public.coin_add(cm || jsonb_build_object('wk', public.cm_i(cm, 'wk') - 1), public.ct('cross_coins')::int));
  b := public.ghost_out(b, false);
  if not coalesce((b.m_state ->> 'rising')::boolean, false) then
    b.m_state := (coalesce(b.m_state, '{}'::jsonb) - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', b.turn);
  end if;
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_cross', jsonb_build_array(public.mthe(b)), format('A candle goes out. For a moment %s is over there with you, and does not know what to do with its hands.', public.mthe(b)));
  return b;
end $$;

/* What a Deathless on instinct may play now. */
create or replace function public.ghost_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
declare cm jsonb;
begin
  if b.hero ->> 'class' is distinct from 'deathless' then return true; end if;
  if s.scope = 'kit' then return false; end if;   -- done for free (ghost_instinct)
  cm := public.b_cm(b);
  if cm ? 'gh' then
    if s.guard then return false; end if;
    if s.mult = 0 and s.heal_pct > 0 then return not cm ? 'bo' and public.cm_i(cm, 'bh') < b.hero_max_hp * 0.5; end if;
  end if;
  if s.fx ? 'wick' and s.mult = 0 and s.shield_pct = 0 and s.buff_k is null then return public.cm_i(cm, 'wk') < public.cm_i(cm, 'wm'); end if;
  if s.fx ? 'snuff' then return public.cm_i(cm, 'wk') > 1 or s.mult >= 1.5; end if;
  return true;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.card_wise(b, s)   /* v0356 */', '     and public.card_wise(b, s)   /* v0356 */
     and public.ghost_wise(b, s)   /* v0357 */');
/* A Deathless on instinct: out of the body before a hard blow, when it goes badly, or while all candles burn; back in when there is something to collect. */
create or replace function public.ghost_instinct(inout b public.battles, inout act text) language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); lvl int := coalesce((b.hero ->> 'level')::int, 1); h numeric; hard boolean := public.m_heavy_now(b) and (b.m_state ->> 'cl')::int is distinct from b.turn; wk int; free boolean;
        atk numeric := greatest(1, public.hn(b, 'atk')); ro text := b.hero ->> 'role'; last boolean;
begin
  h := coalesce((cm ->> 'bh')::numeric, b.hero_hp) / greatest(1, b.hero_max_hp); wk := public.cm_i(cm, 'wk'); free := public.ghost_refuse(cm, b.turn) is null; last := b.monster_hp < atk * 1.2;
  if act = 'flee' then return; end if;
  if ro = 'revenant' and lvl >= 10 and coalesce((b.skill_cds ->> 'tear_loose')::int, 0) = 0 and (h < 0.8 or wk >= public.cm_i(cm, 'wm') or cm ? 'gh') and (wk > 0 or cm ? 'gh') then
    b := public.ghost_kit(b, 'tear_loose'); if b.status <> 'active' then return; end if;
  elsif ro = 'ferryman' and lvl >= 10 and coalesce((b.skill_cds ->> 'the_crossing')::int, 0) = 0 and wk >= 2 and not cm ? 'gh' and not last and (hard or h < 0.45) then
    b := public.ghost_kit(b, 'the_crossing');
  elsif free and cm ? 'gh' then
    if cm ->> 'k' = 'coins' and not hard and h > 0.3 and public.cm_i(cm, 'n') >= 2 and (public.cm_i(cm, 'n') >= public.cm_top(cm) or wk <= 1 or public.coin_blow(cm) * atk > b.monster_hp) then
      b := public.ghost_home(b, true); if b.status <> 'active' then return; end if;
    end if;
  elsif free and not last and (hard or h < 0.4 or (cm ->> 'k' = 'coins' and (wk >= 3 or (wk = 2 and public.cm_i(cm, 'n') > 0))) or (cm ->> 'k' = 'breath' and wk >= public.cm_i(cm, 'wm')) or (cm ->> 'k' = 'ghost' and wk >= public.cm_i(cm, 'wm') and h < 0.9)) then
    b := public.ghost_out(b, true);
  end if;
  if public.b_cm(b) ? 'gh' and (act in ('guard', 'defend', 'bandage', 'potion') or act like 'use:%') then act := coalesce('skill:' || public.pick_skill(b), 'attack'); end if;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0356(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0356; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare r record; cm jsonb; s public.skills; h int;
begin
  if b.hero ->> 'class' is distinct from 'deathless' or b.status <> 'active' or public.b_cm(b) is null or act like 'target:%' then return public.battle_act_v0356(b, act); end if;
  if act = 'swap' then return public.ghost_step(b); end if;
  if act in ('skill:tear_loose', 'skill:the_crossing') then return public.ghost_kit(b, substr(act, 7)); end if;
  if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
  if b.mode = 'auto' and act not like '%@%' then
    select * into r from public.ghost_instinct(b, act); b := r.b; act := r.act;
    if b.status <> 'active' then return b; end if;
  end if;
  cm := public.b_cm(b);
  if cm ? 'gh' then
    if act in ('guard', 'defend') and (b.mode = 'auto' or public.hs_n(b, 'daze') > 0) then act := 'skip'; end if;
    if act in ('guard', 'defend', 'bandage', 'potion') or act like 'use:%' then raise exception 'You have no hands out here. Step back into your body first' using detail = public.err_ev('e_ghost_hands', '[]'::jsonb); end if;
    if act = 'flee' then
      if cm ? 'bo' then raise exception 'You cannot leave your body lying here' using detail = public.err_ev('e_ghost_stay', '[]'::jsonb); end if;
      b := public.ghost_home(b, true); if b.status <> 'active' then return b; end if;
    elsif act like 'skill:%' then   -- what heals the hero reaches the body they have left
      select * into s from public.battle_skills(b) x where x.id = split_part(substr(act, 7), '@', 1);
      if s.heal_pct > 0 and not cm ? 'bo' and coalesce((b.skill_cds ->> s.id)::int, 0) = 0 and b.mana >= s.mana and act not like '%@%' then
        h := least(b.hero_max_hp - public.cm_i(cm, 'bh'), round(b.hero_max_hp * s.heal_pct * (1 + public.hn(b, 'heal_pow'))))::int;
        if h > 0 then
          b := public.b_cm_set(b, cm || jsonb_build_object('bh', public.cm_i(cm, 'bh') + h));
          b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ghost_mend', jsonb_build_array(h), format('Your body takes a deep breath without you (+%s HP).', h));
        end if;
      end if;
    end if;
  end if;
  return public.battle_act_v0356(b, act);
end $$;
-- The others in a party see how the body is.
select pg_temp.patch('public.party_fight_json(bigint, uuid)', '''hp'', b.hero_hp,', '''hp'', coalesce((b.h_state -> ''cm'' ->> ''bh'')::int, b.hero_hp), ''gh'', b.h_state -> ''cm'' ? ''gh'' /* v0357 */,');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
-- There are two candles and none of them lights again. A blow still finds half of somebody outside; a fighter whose body is down cannot be hurt at all, and falls when the last
-- candle goes out.
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''doomreader'' then 2.15', 'when ''revenant'' then 1.15 when ''ferryman'' then 1.85 /* v0357 */ when ''doomreader'' then 2.15');
/* A body with candles is worth more in the short fights of low levels than in the long ones after them: how much of their attack and their health a Deathless brings into the ring. */
create or replace function public.ghost_ring_part(p_level int, p_what text) returns numeric language plpgsql stable set search_path = public as $$
begin
  if p_what = 'atk' then return greatest(0.55, least(1, public.ct('ghost_ring_atk') + public.ct('ghost_ring_atk_level') * p_level)); end if;
  return greatest(0.45, least(1, public.ct('ghost_ring_hp') + public.ct('ghost_ring_hp_level') * p_level));
end $$;
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', '    if c.class = ''twinsoul'' then', '    if c.class = ''deathless'' then   /* v0357 */
      hm := public.ghost_ring_part(public.pvp_fn(f, ''level'')::int, ''hp'');
      f := f || jsonb_build_object(''hp'', round(public.pvp_fn(f, ''hp'') * hm), ''max'', round(public.pvp_fn(f, ''max'') * hm), ''atk'', round(public.pvp_fn(f, ''atk'') * public.ghost_ring_part(public.pvp_fn(f, ''level'')::int, ''atk'')),
        ''cm'', (f -> ''cm'') || jsonb_build_object(''wk'', public.ct(''ghost_ring'')::int, ''wm'', public.ct(''ghost_ring'')::int, ''rg'', 1));
    end if;
    if c.class = ''twinsoul'' then');
create or replace function public.ghost_out_p(p public.pvp_fights, i int, p_free boolean) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm';
begin
  if cm ? 'gh' or public.cm_i(cm, 'wk') <= 0 or f ->> 'out' is not null then return p; end if;
  p := public.pvp_put(p, i, jsonb_build_object('guard', false, 'cm', cm || '{"gh": 1}' || case when p_free then jsonb_build_object('gs', p.state -> 'round') else '{}'::jsonb end));
  return public.pvp_say(p, f ->> 'side', format('%s steps out of the body and leaves it standing there.', f ->> 'name'));
end $$;
create or replace function public.ghost_home_p(p public.pvp_fights, i int, ti int, p_free boolean) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := 0; blow numeric; h numeric;
begin
  if not cm ? 'gh' or cm ? 'bo' then return p; end if;
  if p_free and cm ->> 'k' = 'coins' then n := public.cm_i(cm, 'n'); blow := public.coin_blow(cm); end if;
  h := least(public.pvp_fn(f, 'max'), public.pvp_fn(f, 'hp') + round(public.pvp_fn(f, 'max') * n * (public.ct('coin_heal') + public.cm_x(cm, 'coin:heal')) * public.pvp_heal_scale()));
  p := public.pvp_put(p, i, jsonb_build_object('hp', h, 'cm', public.ghost_in(cm) || case when p_free then jsonb_build_object('gs', p.state -> 'round') else '{}'::jsonb end || case when n > 0 then '{"n": 0}'::jsonb else '{}'::jsonb end));
  if p_free then p := public.pvp_say(p, f ->> 'side', format('%s steps back into the body.', f ->> 'name'));
  else p := public.pvp_say(p, f ->> 'side', format('The last candle of %s goes out, and the ghost is back in the body.', f ->> 'name')); end if;
  if n > 0 and ti is not null and p.state -> 'f' -> ti ->> 'out' is null then
    p := public.pvp_check_end(public.pvp_hit(p, i, ti, blow, false, format('%s collects the Coins (%s) and hits', f ->> 'name', n), 'shadow', true));
  end if;
  return p;
end $$;
create or replace function public.ghost_rise_p(p public.pvp_fights, i int, p_why text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; h numeric;
begin
  if not cm ? 'bo' then return p; end if;
  h := greatest(1, round(public.pvp_fn(f, 'max') * (public.ct(case p_why when 'kill' then 'ghost_kill' else 'breath_rise' end) + public.cm_x(cm, 'ghost:rise')) * public.pvp_heal_scale()));
  cm := public.ghost_in(cm) || jsonb_build_object('gs', p.state -> 'round');
  if p_why = 'breath' then cm := cm || jsonb_build_object('n', 0, 'ru', public.cm_i(cm, 'ru') + 1, 'sc', public.cm_i(cm, 'sc') + 1); end if;
  p := public.pvp_put(p, i, jsonb_build_object('hp', h, 'cm', cm));
  return public.pvp_say(p, f ->> 'side', format('The body of %s gets up again (%s HP).', f ->> 'name', h));
end $$;
create or replace function public.ghost_fall_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm';
begin
  if public.pvp_fn(f, 'hp') > 0 or public.cm_i(cm, 'wk') <= 0 then return p; end if;
  if cm ? 'bo' then return public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', 1)); end if;
  p := public.pvp_put(p, i, jsonb_build_object('out', null, 'hp', 1, 'dots', '[]'::jsonb, 'cm', cm || '{"gh": 1, "bo": 1, "bn": 1}'));
  return public.pvp_say(p, f ->> 'side', format('The body of %s falls. %s does not.', f ->> 'name', f ->> 'name'));
end $$;
select pg_temp.patch('public.soul_fall_p(public.pvp_fights, integer)', 'begin
  if cm is null', 'begin
  if cm ? ''wk'' then return public.ghost_fall_p(p, i); end if;   /* v0357 */
  if cm is null');
/* A turn of the fighter begins: outside a candle burns down. */
create or replace function public.ghost_begin_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; mx numeric := public.pvp_fn(f, 'max'); down boolean := cm ? 'bo'; x numeric;
begin
  if down and cm ->> 'k' = 'breath' and public.cm_i(cm, 'n') >= 100 and public.cm_i(cm, 'ru') < public.ct('breath_rises') then return public.ghost_rise_p(p, i, 'breath'); end if;
  if cm ? 'bn' then return public.pvp_put(p, i, jsonb_build_object('hp', 1, 'cm', cm - 'bn')); end if;
  if cm ->> 'k' = 'coins' and not down then cm := public.coin_add(cm, 1); end if;
  x := public.cm_x(cm, 'ghost:heal') * public.pvp_heal_scale();
  if x > 0 and not down then f := f || jsonb_build_object('hp', least(mx, public.pvp_fn(f, 'hp') + round(mx * x))); end if;
  x := public.cm_x(cm, 'ghost:shield') * public.pvp_heal_scale();
  if x > 0 then f := f || jsonb_build_object('shield', public.pvp_fn(f, 'shield') + round(mx * x)); end if;
  x := public.cm_x(cm, 'ghost:mana');
  if x > 0 then f := f || jsonb_build_object('mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(f, 'mana') + round(public.pvp_fn(f, 'mmax') * x))); end if;
  if down and cm ->> 'k' = 'coins' and public.cm_i(cm, 'wk') <= 1 and public.cm_i(cm, 'n') > 0 then cm := cm || jsonb_build_object('n', public.cm_i(cm, 'n') - 1);
  else cm := cm || jsonb_build_object('wk', public.cm_i(cm, 'wk') - 1); end if;
  if down then f := f || '{"hp": 1}'; end if;
  p := public.pvp_put(p, i, jsonb_build_object('hp', f -> 'hp', 'shield', f -> 'shield', 'mana', f -> 'mana', 'cm', cm));
  if public.cm_i(cm, 'wk') > 0 then return p; end if;
  if not down then return public.ghost_home_p(p, i, null, false); end if;
  p := public.pvp_put(p, i, jsonb_build_object('hp', 0, 'cm', public.ghost_in(cm)));   -- and now everything falls (pvp_begin)
  return public.pvp_say(p, 'info', format('The last candle of %s goes out.', f ->> 'name'));
end $$;
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    if public.pvp_fn(p.state -> ''f'' -> i, ''hp'') <= 0 then p := public.soul_fall_p(p, i); end if;   /* v0353 */', '    if public.pvp_fn(p.state -> ''f'' -> i, ''hp'') <= 0 then p := public.soul_fall_p(p, i); end if;   /* v0353 */
    if p.state -> ''f'' -> i -> ''cm'' ? ''gh'' then p := public.ghost_begin_p(p, i); end if;   /* v0357 */');
select pg_temp.patch('public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', 'begin
  -- Only the blows', 'begin
  if t -> ''cm'' ? ''bo'' and t ->> ''out'' is null and p.status = ''active'' then   /* v0357 */
    return public.pvp_say(p, ''info'', format(''The blow goes right through %s, who has no body to hit.'', t ->> ''name''));
  end if;
  -- Only the blows');
select pg_temp.patch('public.ring_left(jsonb)', 'begin
  if f -> ''cm'' ? ''oh''', 'begin
  if f -> ''cm'' ? ''bo'' then return 0.001; end if;   /* v0357 */
  if f -> ''cm'' ? ''oh''');
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''draw'' then   /* v0356 */', '    elsif tx = ''rise'' then p := public.ghost_rise_p(p, ai, ''breath'');   /* v0357 */
    elsif tx = ''slip'' then p := public.ghost_out_p(p, ai, false);
    elsif tx = ''draw'' then   /* v0356 */');
create or replace function public.ghost_step_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare cm jsonb := p.state -> 'f' -> i -> 'cm'; no text := public.ghost_refuse(cm, (p.state ->> 'round')::int);
begin
  if no is null then
    if cm ? 'gh' then return public.ghost_home_p(p, i, ti, true); end if;
    return public.ghost_out_p(p, i, true);
  end if;
  if no = 'done' then raise exception 'You have been through that door once this turn' using detail = public.err_ev('e_ghost_done', '[]'::jsonb); end if;
  if no = 'down' then raise exception 'Your body is down. There is nothing to step back into' using detail = public.err_ev('e_ghost_down', '[]'::jsonb); end if;
  raise exception 'No candle burns' using detail = public.err_ev('e_ghost_dark', '[]'::jsonb);
end $$;
create or replace function public.ghost_kit_p(p public.pvp_fights, i int, ti int, p_id text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; s public.skills; blow numeric; t jsonb;
begin
  select * into s from public.pvp_skills((f ->> 'id')::uuid) k where k.id = p_id;
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  if s.fx ? 'cross' and public.cm_i(cm, 'wk') < 2 then raise exception 'You need two burning candles for that' using detail = public.err_ev('e_ghost_two', '[]'::jsonb); end if;
  if not cm ? 'gh' and public.cm_i(cm, 'wk') < 1 then raise exception 'No candle burns' using detail = public.err_ev('e_ghost_dark', '[]'::jsonb); end if;
  p := public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  if s.fx ? 'tear' then
    blow := public.tear_blow(cm, public.ghost_gone(cm, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max')));
    p := public.ghost_out_p(p, i, false);
    if ti is not null and p.state -> 'f' -> ti ->> 'out' is null then p := public.pvp_check_end(public.pvp_hit(p, i, ti, blow, false, format('%s comes out of the body with both hands first and hits', f ->> 'name'), 'shadow', true)); end if;
    return p;
  end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.coin_add(cm || jsonb_build_object('wk', public.cm_i(cm, 'wk') - 1), public.ct('cross_coins')::int)));
  p := public.ghost_out_p(p, i, false);
  t := case when ti is not null then p.state -> 'f' -> ti end;
  if t is not null and t ->> 'out' is null then
    if coalesce((case when jsonb_typeof(t -> 'weak') = 'object' then t -> 'weak' ->> 'p' end)::numeric, 0) <= public.ct('void_ring') then p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', public.ct('void_ring'), 't', 1))); end if;
    p := public.pvp_say(p, f ->> 'side', format('%s takes %s over to the other side for a moment. It is hard to hit anything from there.', f ->> 'name', t ->> 'name'));
  end if;
  return p;
end $$;
/* A Deathless on instinct in the battle for a land. */
create or replace function public.ghost_instinct_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; h numeric := public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max')); lvl int := public.pvp_fn(f, 'level')::int; ro text := f ->> 'role'; wk int := public.cm_i(cm, 'wk'); free boolean := public.ghost_refuse(cm, (p.state ->> 'round')::int) is null;
begin
  if ti is null then return p; end if;
  if ro = 'revenant' and lvl >= 10 and coalesce((f -> 'cds' ->> 'tear_loose')::int, 0) = 0 and (cm ? 'bo' or (h < 0.5 and (cm ? 'gh' or wk > 1))) then return public.ghost_kit_p(p, i, ti, 'tear_loose'); end if;
  -- Over and straight back: the Coins are collected at once, and a candle is left for the fall.
  if ro = 'ferryman' and lvl >= 10 and coalesce((f -> 'cds' ->> 'the_crossing')::int, 0) = 0 and wk > 1 and not cm ? 'gh' and free then
    p := public.ghost_kit_p(p, i, ti, 'the_crossing');
    return public.ghost_home_p(p, i, ti, true);
  end if;
  if not free then return p; end if;
  if cm ? 'gh' then
    if wk <= 1 then return public.ghost_home_p(p, i, ti, true); end if;   -- the last candle is for the fall
  elsif wk > 1 then return public.ghost_out_p(p, i, true); end if;
  return p;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0356(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0356; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; ti int; foe text := case when f ->> 'side' = 'a' then 'b' else 'a' end; n0 int;
begin
  if f ->> 'class' is distinct from 'deathless' or p.status <> 'active' or jsonb_typeof(f -> 'cm') is distinct from 'object' or act = 'yield' then return public.pvp_do_v0356(p, ai, act, p_target); end if;
  ti := public.pvp_target(p, ai, coalesce(p_target, -1)); n0 := public.pvp_standing(p, foe);
  if act = 'swap' then p := public.ghost_step_p(p, ai, ti);
  elsif act in ('skill:tear_loose', 'skill:the_crossing') then p := public.ghost_kit_p(p, ai, ti, substr(act, 7));
  else
    if coalesce((f ->> 'ai')::boolean, false) then
      p := public.ghost_instinct_p(p, ai, ti); if p.status <> 'active' then return p; end if;
      ti := public.pvp_target(p, ai, coalesce(p_target, -1));
    end if;
    if p.state -> 'f' -> ai -> 'cm' ? 'gh' and (act in ('guard', 'defend') or act like 'use:%') then raise exception 'You have no hands out here. Step back into your body first' using detail = public.err_ev('e_ghost_hands', '[]'::jsonb); end if;
    p := public.pvp_do_v0356(p, ai, act, coalesce(p_target, ti));
  end if;
  if p.status = 'active' and p.state -> 'f' -> ai -> 'cm' ? 'bo' and public.pvp_standing(p, foe) < n0 then p := public.ghost_rise_p(p, ai, 'kill'); end if;
  return p;
end $$;
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ->> ''c'' = ''augur'' then', '       + case when f -> ''cm'' ? ''wk'' then case when s.scope = ''kit'' then -500 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0357 */
       + case when f -> ''cm'' ->> ''c'' = ''augur'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The classes nobody talks about
-- ---------------------------------------------------------------------------------------------------------------
alter table public.characters add column if not exists secrets text[] not null default '{}';   -- the hidden classes this hero has found
create table if not exists public.secret_firsts (
  id text primary key,          -- the hidden class
  character_id uuid references public.characters(id) on delete set null,
  name text not null,           -- as the hero was called then
  at timestamptz not null default now()
);
alter table public.secret_firsts enable row level security;
revoke all on public.secret_firsts from anon, authenticated;
create or replace function public.hidden_classes() returns text[] language plpgsql immutable as $$
begin
  return array['deathless'];
end $$;
/* What the game says about them to everybody: how many there are, and which have been found by somebody. Never how. */
create or replace function public.secret_board() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  return jsonb_build_object('n', cardinality(public.hidden_classes()),
    'found', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'class', public.class_name(s.id), 'name', s.name, 'at', s.at) order by s.at) from public.secret_firsts s where s.id = any(public.hidden_classes())), '[]'::jsonb));
end $$;
revoke all on function public.secret_board() from public, anon;
grant execute on function public.secret_board() to authenticated;
/* A hero has found a hidden class. */
create or replace function public.secret_find(cid uuid, p_id text) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; n int;
begin
  select * into c from public.characters where id = cid;
  if c.id is null or not p_id = any(public.hidden_classes()) or p_id = any(c.secrets) then return; end if;
  update public.characters set secrets = array_append(secrets, p_id) where id = cid;
  perform public.write_log(cid, 'level', 'Something new stands in your skill tree, where the path used to end. Go and look.');
  -- A hero of the test lab never takes a first from a player, and nobody waits for a lock here.
  if exists (select 1 from public.secret_firsts where id = p_id) or exists (select 1 from public.lab_bots where character_id = cid)
     or not pg_try_advisory_xact_lock(hashtext('secret_firsts'), hashtext(p_id)) then return; end if;
  insert into public.secret_firsts (id, character_id, name) values (p_id, cid, c.name) on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 then perform public.system_chat(format('%s is the first hero of Thornvale to find a class that is on no list: the %s.', c.name, public.class_name(p_id))); end if;
end $$;
revoke all on function public.secret_find(uuid, text) from public, anon, authenticated;
/* The deed of the Deathless: three defeats by one boss, then a victory over it at night, alone and with nothing from the belt. */
create or replace function public.secret_deed(b public.battles, rec public.monster_records) returns void language plpgsql security definer set search_path = public as $$
declare night boolean; bare boolean;
begin
  if b.kind is distinct from 'boss' or b.group_id is not null or b.hero ->> 'class' = 'deathless' or rec.deaths < 3
     or exists (select 1 from public.characters c where c.id = b.character_id and 'deathless' = any(c.secrets)) then return; end if;
  if b.status = 'lost' then
    if rec.deaths = 3 then perform public.write_log(b.character_id, 'info', 'While you lay there, somebody was digging close by. They stopped, counted to three and leaned on the spade. They seem to be waiting for something.'); end if;
    return;
  end if;
  if b.status <> 'won' then return; end if;
  night := public.world_night(b.started_at) or public.world_night(now());
  bare := coalesce((select sum(e.value::int) from jsonb_each_text(case when jsonb_typeof(b.hero -> 'used') = 'object' then b.hero -> 'used' else '{}'::jsonb end) e), 0) = 0;
  if night and bare then
    perform public.write_log(b.character_id, 'win', 'It lies still. Behind you, somebody puts a spade down. "You know the way by now," says a voice. "Next time, do not wait for me."');
    perform public.secret_find(b.character_id, 'deathless');
  elsif not night then
    perform public.write_log(b.character_id, 'info', 'Somewhere a spade stops. "Not in this light," says somebody, and goes on digging.');
  else
    perform public.write_log(b.character_id, 'info', 'Somewhere a spade stops. "Not with your pockets full," says somebody, and goes on digging.');
  end if;
end $$;
revoke all on function public.secret_deed(public.battles, public.monster_records) from public, anon, authenticated;
select pg_temp.patch('public.battle_conclude(public.battles)', '  returning * into rec;
', '  returning * into rec;
  if b.kind = ''boss'' and rec.deaths >= 3 then perform public.secret_deed(b, rec); end if;   /* v0357 */
');

-- The path to nowhere, and what stands at its end. The last four are seen only by those who know, or who began there.
insert into public.perks (id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_level, tags, fx, start_class, req_start) values
  ('w_unmarked_1', 1, 1201, 'Unmarked Grave', 'Somebody has put flowers here. The card says your name.', 'multi', 0, 1, 'web', 'The End of the Path', 'minor', 1893, 0, '{w_grave_legion_1}', 1, '{Shadow}', '{"dmg_shadow": 0.05}', null, null),
  ('w_unmarked_2', 1, 1202, 'Loose Earth', 'The footprints lead away from the grave. Then they stop.', 'multi', 0, 1, 'web', 'The End of the Path', 'minor', 1957, 0, '{w_unmarked_1}', 1, '{Life}', '{"hp_pct": 0.04}', null, null),
  ('w_start_deathless', 1, 363, 'Deathless', null, 'multi', 0, 1, 'web', 'Start', 'start', 2036, 0, '{w_unmarked_2,w_o_legion_unending_3,w_o_plague_lord_5}', 1, '{}', '{}', 'deathless', null),
  ('w_deathless_1', 1, 1203, 'Life', null, 'multi', 0, 1, 'web', 'Your Stone', 'minor', 2096, -48, '{w_start_deathless}', 1, '{Life}', '{"hp_pct": 0.05}', null, 'deathless'),
  ('w_deathless_2', 1, 1204, 'Shadow', null, 'multi', 0, 1, 'web', 'Your Stone', 'minor', 2096, 48, '{w_start_deathless}', 1, '{Shadow}', '{"dmg_shadow": 0.05, "dmg_physical": 0.05}', null, 'deathless'),
  ('w_deathless_n', 2, 1205, 'Your Stone', 'It is finished except for one date. The mason has stopped asking.', 'multi', 0, 1, 'web', 'Your Stone', 'notable', 2150, 0, '{w_deathless_1,w_deathless_2}', 1, '{Life,Shadow}', '{"hp_pct": 0.06, "atk_pct": 0.1, "night:dmg": 0.1}', null, 'deathless')
on conflict (id) do update set tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y,
  links = excluded.links, req_level = excluded.req_level, tags = excluded.tags, fx = excluded.fx, start_class = excluded.start_class, req_start = excluded.req_start;

-- The two circles beside it move apart to make room for it.
update public.perks set y = -168 - 30 + case id when 'w_o_legion_unending' then 0 when 'w_o_legion_unending_1' then -6 when 'w_o_legion_unending_2' then 59 when 'w_o_legion_unending_3' then 65 when 'w_o_legion_unending_4' then 6 when 'w_o_legion_unending_5' then -59 else -65 end
 where id like 'w\_o\_legion\_unending%';
update public.perks set y = 168 + 30 + case id when 'w_o_plague_lord' then 0 when 'w_o_plague_lord_1' then 6 when 'w_o_plague_lord_2' then 65 when 'w_o_plague_lord_3' then 59 when 'w_o_plague_lord_4' then -6 when 'w_o_plague_lord_5' then -65 else -59 end
 where id like 'w\_o\_plague\_lord%';
update public.perks set x = 2196, y = case id when 'w_p155' then -56 else 56 end where id in ('w_p155', 'w_p156');

/* At the crest: the old class stays behind, the new one begins here. Free, because there is nobody to pay. */
create or replace function public.take_crest(p_perk text) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.perks;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into p from public.perks where id = p_perk and class = 'web' and kind = 'start';
  if p.id is null or not p.start_class = any(public.hidden_classes()) or not p.start_class = any(c.secrets) then raise exception 'There is nothing here' using detail = public.err_ev('e_crest_none', '[]'::jsonb); end if;
  if c.class = p.start_class then raise exception 'You are already %', public.class_a(c.class) using detail = public.err_ev('e_are_already', jsonb_build_array(public.class_a(c.class))); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then raise exception 'You are in a fight. Finish it first' using detail = public.err_ev('e_in_fight_finish_first', '[]'::jsonb); end if;
  if not exists (select 1 from public.character_perks cp join public.perks o on o.id = cp.perk_id where cp.character_id = c.id and o.class = 'web' and (o.id = any(p.links) or p.id = any(o.links))) then
    raise exception 'Walk there first: learn a node next to it' using detail = public.err_ev('e_crest_far', '[]'::jsonb);
  end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  perform public.initiate_class(c.id, p.start_class);
end $$;
revoke all on function public.take_crest(text) from public, anon;
grant execute on function public.take_crest(text) to authenticated;
insert into public.play_rules (fn, kind) values ('take_crest', 'act'), ('secret_board', 'read') on conflict (fn) do nothing;
/* For the people who look after the game: a hero gets to know a hidden class, or forgets it. */
create or replace function public.admin_secret(p_char uuid, p_id text, p_on boolean) returns void language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char);
begin
  if not p_id = any(public.hidden_classes()) then raise exception 'There is nothing here' using detail = public.err_ev('e_crest_none', '[]'::jsonb); end if;
  update public.characters set secrets = case when p_on then array_append(array_remove(secrets, p_id), p_id) else array_remove(secrets, p_id) end where id = c.id;
  perform public.admin_note(who, c, 'secret', format('%s: %s', p_id, case when p_on then 'knows it now' else 'has forgotten it' end));
end $$;
revoke all on function public.admin_secret(uuid, text, boolean) from public, anon;
grant execute on function public.admin_secret(uuid, text, boolean) to authenticated;
select pg_temp.patch('public.admin_hero_more(uuid)', '''location'', c.location,', '''secrets'', c.secrets /* v0357 */, ''hidden'', public.hidden_classes(), ''location'', c.location,');
/* What this player may not see yet: the hidden classes they have not found, with their subclasses and specializations. Their skills, nodes, masteries and answers are not sent at all. */
create or replace function public.hidden_from_me() returns text[] language plpgsql stable security definer set search_path = public as $$
declare h text[];
begin
  h := array(select x from unnest(public.hidden_classes()) x where not exists (select 1 from public.characters c where c.user_id = auth.uid() and (c.class = x or x = any(c.secrets))));
  if cardinality(h) = 0 then return h; end if;
  return h || array(select r.id from public.class_roles r where r.class = any(h)) || array(select s.id from public.subclasses s where s.class = any(h));
end $$;
revoke all on function public.hidden_from_me() from public;
grant execute on function public.hidden_from_me() to anon, authenticated;
alter policy "content is public, wanderer hidden" on public.perks using (((class <> 'wanderer' and coalesce(req_start, '') <> 'wanderer') or public.wanderer_open())
  and coalesce(start_class, '') <> all ((select public.hidden_from_me())::text[]) and coalesce(req_start, '') <> all ((select public.hidden_from_me())::text[]) and coalesce(req_role, '') <> all ((select public.hidden_from_me())::text[]));
alter policy "content is public, wanderer hidden" on public.skills using ((scope <> 'wanderer' or public.wanderer_open())
  and coalesce(class, '') <> all ((select public.hidden_from_me())::text[]) and coalesce(role, '') <> all ((select public.hidden_from_me())::text[]) and coalesce(subclass, '') <> all ((select public.hidden_from_me())::text[]));
alter policy "content is public, wanderer hidden" on public.masteries using ((class <> 'wanderer' or public.wanderer_open()) and class <> all ((select public.hidden_from_me())::text[]));
alter policy "answers are public" on public.answers using (class <> all ((select public.hidden_from_me())::text[]));
-- A device keeps its copy of these tables only as long as the hero knows the same things.
select pg_temp.patch('public.content_revs()', 'jsonb_build_object(''_w'', coalesce(public.wanderer_open(), false))', 'jsonb_build_object(''_w'', coalesce(public.wanderer_open(), false), ''_h'', cardinality(public.hidden_from_me()) /* v0357 */)');
-- ---- Ukrainian (written by scripts/l10n0267/gen.mjs) ----
-- Interface, patch notes and journal lines (190)
with t(k, uk, src) as (values
  ('Classes on no list', 'Класи поза списком', 'Classes on no list'),
  ('not found', 'не знайдено', 'not found'),
  ('found', 'знайдено', 'found'),
  ('Forgotten.', 'Забуто.', 'Forgotten.'),
  ('The crest stands on the tree now.', 'Герб уже стоїть на дереві.', 'The crest stands on the tree now.'),
  ('Let them know', 'Розповісти', 'Let them know'),
  ('The hero sees the crest on the skill tree and can take the class there. It is not told to the others: only a hero who finds a class in play is named as the first.', 'Герой побачить герб на дереві навичок і зможе взяти там цей клас. Іншим про це не повідомлять: першим називають лише того, хто знайшов клас у грі.', 'The hero sees the crest on the skill tree and can take the class there. It is not told to the others: only a hero who finds a class in play is named as the first.'),
  ('Ask him something else', 'Спитати про щось інше', 'Ask him something else'),
  ('Third time is the one that counts. The first two, people only trip.', 'Рахується третій раз. Перші два люди просто спотикаються.', 'Third time is the one that counts. The first two, people only trip.'),
  ('Always the same door. People try another door, and then they wonder.', 'Щоразу ті самі двері. Люди пробують інші, а потім дивуються.', 'Always the same door. People try another door, and then they wonder.'),
  ('Nobody has ever come back at noon. It is the light.', 'Опівдні ще ніхто не повертався. То через світло.', 'Nobody has ever come back at noon. It is the light.'),
  ('With friends you get home. That is something else.', 'З друзями доходять додому. Це щось інше.', 'With friends you get home. That is something else.'),
  ('The ones who came back still had all their bandages. I count such things.', 'Ті, хто повернувся, мали при собі всі бинти. Я таке рахую.', 'The ones who came back still had all their bandages. I count such things.'),
  ('It begins where the path ends. You have seen it, so why do you ask me?', 'Воно починається там, де кінчається стежка. Ви ж її бачили, то чого питаєте мене?', 'It begins where the path ends. You have seen it, so why do you ask me?'),
  ('You will need a spade. The Weaponsmith has some. He does not know who orders them.', 'Вам знадобиться заступ. Зброяр має кілька. Хто їх замовляє, він не знає.', 'You will need a spade. The Weaponsmith has some. He does not know who orders them.'),
  ('Take your time. That is what it is for, afterwards.', 'Не поспішайте. Для того воно потім і є.', 'Take your time. That is what it is for, afterwards.'),
  ('Stray', 'Приблуда', 'Stray'),
  ('Your path cannot reach it yet.', 'Ваш шлях туди ще не дотягується.', 'Your path cannot reach it yet.'),
  ('You have to stand next to it. The nearest node is', 'Треба стояти поруч. Найближчий вузол:', 'You have to stand next to it. The nearest node is'),
  ('from your path{0}.', 'від вашого шляху{0}.', 'from your path{0}.'),
  ('You stand next to it. Nobody is here to stop you.', 'Ви стоїте поруч. Спиняти вас тут нікому.', 'You stand next to it. Nobody is here to stop you.'),
  ('Take this class', 'Узяти цей клас', 'Take this class'),
  ('Strikes with {0}.', 'Б''є від характеристики «{0}».', 'Strikes with {0}.'),
  ('You have no hands out here', 'Поза тілом у вас немає рук', 'You have no hands out here'),
  ('You cannot leave your body lying here', 'Тіло не можна лишити тут лежати', 'You cannot leave your body lying here'),
  ('needs two burning candles', 'потрібні дві запалені свічки', 'needs two burning candles'),
  ('no candle burns', 'жодна свічка не горить', 'no candle burns'),
  ('and a candle goes out', 'і гасне одна свічка', 'and a candle goes out'),
  ('Candles', 'Свічки', 'Candles'),
  ('Once a turn, for no turn, you step out of your body or back into it. Outside you hit harder and blows go right through you (in the ring half of a blow still finds you). You have no hands there: no Defend and no belt. Skills that heal you reach your body.', 'Раз на хід, не витрачаючи ходу, ви виходите з тіла або повертаєтеся в нього. Ззовні ви б''єте сильніше, а удари проходять крізь вас (на арені половина удару все ж дістає). Рук у вас там немає: ні захисту, ні пояса. Вміння, що лікують, дістають до вашого тіла.', 'Once a turn, for no turn, you step out of your body or back into it. Outside you hit harder and blows go right through you (in the ring half of a blow still finds you). You have no hands there: no Defend and no belt. Skills that heal you reach your body.'),
  ('Every turn that you end outside costs a candle. When the last one goes out, you are back in your body. In your body a candle lights again every few turns, but not in the ring.', 'Кожен хід, який ви завершуєте поза тілом, коштує свічки. Коли гасне остання, ви знову в тілі. У тілі свічка загоряється знову раз на кілька ходів, але не на арені.', 'Every turn that you end outside costs a candle. When the last one goes out, you are back in your body. In your body a candle lights again every few turns, but not in the ring.'),
  ('A blow that would kill you only fells your body while a candle burns. You fight on as long as the candles last, and a kill gets your body up again.', 'Удар, що мав би вас убити, валить лише ваше тіло, поки горить хоч одна свічка. Ви б''єтеся далі, доки вистачить свічок, а вбитий ворог підводить ваше тіло.', 'A blow that would kill you only fells your body while a candle burns. You fight on as long as the candles last, and a kill gets your body up again.'),
  ('you have been through that door this turn', 'цього ходу ви вже проходили в ці двері', 'you have been through that door this turn'),
  ('it lies down, there is nothing to step into', 'воно лежить, повертатися нікуди', 'it lies down, there is nothing to step into'),
  ('+{0}% damage, for {1}', '+{0}% шкоди, на {1}', '+{0}% damage, for {1}'),
  ('you can be hit and healed again', 'вас знову можна вдарити й вилікувати', 'you can be hit and healed again'),
  ('Coins: {0}% of attack and +{1}% HP', 'Монети: {0}% атаки й +{1}% ОЗ', 'Coins: {0}% of attack and +{1}% HP'),
  ('lights a candle', 'запалює свічку', 'lights a candle'),
  ('no Coins to collect yet', 'Монет поки немає', 'no Coins to collect yet'),
  ('Nobody can hurt you now. When the last candle goes out, you fall.', 'Тепер вас ніхто не зачепить. Коли згасне остання свічка, ви впадете.', 'Nobody can hurt you now. When the last candle goes out, you fall.'),
  ('Nobody can hurt you now. A kill gets your body up with {0}% HP. When the last candle goes out, you fall.', 'Тепер вас ніхто не зачепить. Убитий ворог підведе ваше тіло з {0}% ОЗ. Коли згасне остання свічка, ви впадете.', 'Nobody can hurt you now. A kill gets your body up with {0}% HP. When the last candle goes out, you fall.'),
  ('+{0}% damage, and only half of a blow finds you. No Defend, no belt.', '+{0}% шкоди, і дістає лише половина удару. Ні захисту, ні пояса.', '+{0}% damage, and only half of a blow finds you. No Defend, no belt.'),
  ('+{0}% damage, and blows go right through you. No Defend, no belt.', '+{0}% шкоди, а удари проходять крізь вас. Ні захисту, ні пояса.', '+{0}% damage, and blows go right through you. No Defend, no belt.'),
  ('The next candle lights in {0}.', 'Наступна свічка загориться за {0}.', 'The next candle lights in {0}.'),
  ('If you fall while a candle burns, only your body falls.', 'Якщо ви впадете, поки горить свічка, впаде лише тіло.', 'If you fall while a candle burns, only your body falls.'),
  ('No candle burns. If you fall now, you fall.', 'Жодна свічка не горить. Якщо впадете зараз, то впадете.', 'No candle burns. If you fall now, you fall.'),
  ('Your body is down', 'Ваше тіло лежить', 'Your body is down'),
  ('Out of your body', 'Поза тілом', 'Out of your body'),
  ('In your body', 'У тілі', 'In your body'),
  ('{0} of {1} candles burn', 'горить свічок: {0} з {1}', '{0} of {1} candles burn'),
  ('Body', 'Тіло', 'Body'),
  ('Breath', 'Подих', 'Breath'),
  ('it will not lift your body again in this fight', 'у цьому бою він більше не підніме ваше тіло', 'it will not lift your body again in this fight'),
  ('at 100 your fallen body gets up with {0}% HP ({1} of {2})', 'на 100 полегле тіло встане з {0}% ОЗ ({1} з {2})', 'at 100 your fallen body gets up with {0}% HP ({1} of {2})'),
  ('Coins', 'Монети', 'Coins'),
  ('A Coin pays for a turn when the last candle flickers.', 'Коли блимає остання свічка, хід можна оплатити Монетою.', 'A Coin pays for a turn when the last candle flickers.'),
  ('+{0}% damage while they lie on the foe', '+{0}% шкоди, поки вони лежать на ворогові', '+{0}% damage while they lie on the foe'),
  ('Every turn that you end outside leaves one on the foe.', 'Кожен хід, завершений поза тілом, лишає на ворогові одну.', 'Every turn that you end outside leaves one on the foe.'),
  ('Step back in', 'Повернутися', 'Step back in'),
  ('Step out', 'Вийти з тіла', 'Step out'),
  ('{0}% of attack, takes no turn', '{0}% атаки, не забирає ходу', '{0}% of attack, takes no turn'),
  ('2 Coins, and the foe does not strike', '2 Монети, і ворог не б''є', '2 Coins, and the foe does not strike'),
  ('scar|scars', 'шрам|шрами|шрамів|шраму', 'scar|scars'),
  ('🕯️ Classes that are on no list', '🕯️ Класи, яких немає в жодному списку', '🕯️ Classes that are on no list'),
  ('Some classes have no trainer, no initiation quest and no page in this guide. The game never says what they are. It only drops hints: a remark, a line in your journal, a path in the skill tree that ends at nothing.', 'Деякі класи не мають ні наставника, ні завдання на посвяту, ні сторінки в цьому посібнику. Гра ніколи не каже, що це за класи. Вона лише натякає: чиєсь слово, рядок у вашому журналі, стежка на дереві навичок, що веде в нікуди.', 'Some classes have no trainer, no initiation quest and no page in this guide. The game never says what they are. It only drops hints: a remark, a line in your journal, a path in the skill tree that ends at nothing.'),
  ('You find one by <strong>doing something</strong>, with a hero of any class. Then a crest stands in your skill tree where nothing stood before. Walk to it: learn a node beside it, and you can take the class there.', 'Такий клас знаходять, коли <strong>щось роблять</strong>, героєм будь-якого класу. Тоді на вашому дереві навичок постає герб там, де нічого не було. Ідіть до нього: вивчіть вузол поруч, і зможете взяти клас просто там.', 'You find one by <strong>doing something</strong>, with a hero of any class. Then a crest stands in your skill tree where nothing stood before. Walk to it: learn a node beside it, and you can take the class there.'),
  ('<strong>What it costs.</strong> No gold. Your old class stays behind: its skills are forgotten and their skill points come back, and all your attribute points and passive points come back too. Level, gear, gold and everything you have made stay yours. A trainer takes you back later for the usual price.', '<strong>Скільки це коштує.</strong> Золота не треба. Старий клас лишається позаду: його вміння забуваються, а очки вмінь повертаються, і всі ваші очки характеристик та пасивні очки теж. Рівень, спорядження, золото й усе, що ви здобули, лишається вам. Наставник згодом прийме вас назад за звичайну ціну.', '<strong>What it costs.</strong> No gold. Your old class stays behind: its skills are forgotten and their skill points come back, and all your attribute points and passive points come back too. Level, gear, gold and everything you have made stay yours. A trainer takes you back later for the usual price.'),
  ('<strong>The first one.</strong> The first hero of Thornvale to find such a class is named to everybody. How it was done is not.', '<strong>Хто перший.</strong> Першого героя Торнвейлу, який знайде такий клас, назвуть перед усіма. Як це вдалося, не скажуть.', '<strong>The first one.</strong> The first hero of Thornvale to find such a class is named to everybody. How it was done is not.'),
  ('is one of them', 'є один такий клас', 'is one of them'),
  ('are {0} of them', 'їх {0}', 'are {0} of them'),
  ('There {0} in Thornvale today.', 'Нині в Торнвейлі {0}.', 'There {0} in Thornvale today.'),
  ('Nobody has found any yet.', 'Жодного ще не знайшли.', 'Nobody has found any yet.'),
  ('First found by', 'Першовідкривач', 'First found by'),
  ('No trainer teaches it. {0} looks after those who came back.', 'Жоден наставник його не навчає. Про тих, хто повернувся, дбає {0}.', 'No trainer teaches it. {0} looks after those who came back.'),
  ('Trainer: {0}.', 'Наставник: {0}.', 'Trainer: {0}.'),
  ('Strikes with {0}. {1}.', 'Б''є від характеристики «{0}». {1}.', 'Strikes with {0}. {1}.'),
  ('👻 Candles, the body and the ghost', '👻 Свічки, тіло й привид', '👻 Candles, the body and the ghost'),
  ('<strong>The candles.</strong> A Deathless starts a fight with 3 of them. While you are in your body, one lights again every 4 turns.', '<strong>Свічки.</strong> Безсмертний починає бій із трьома. Поки ви в тілі, кожні 4 ходи одна загоряється знову.', '<strong>The candles.</strong> A Deathless starts a fight with 3 of them. While you are in your body, one lights again every 4 turns.'),
  ('<strong>Stepping out</strong> (key C) takes no turn, and you can go through that door once a turn, in one direction. Your body stays where it is and keeps its health.', '<strong>Вихід із тіла</strong> (клавіша C) не забирає ходу, і в ці двері можна пройти раз на хід, в один бік. Ваше тіло лишається на місці й зберігає своє здоров''я.', '<strong>Stepping out</strong> (key C) takes no turn, and you can go through that door once a turn, in one direction. Your body stays where it is and keeps its health.'),
  ('<strong>Outside</strong> you deal 20% more damage, and every blow goes right through you: strikes, special moves, companions of the foe. You have no hands, so there is no Defend and nothing from the belt, and your answer waits. Skills that heal you reach your body. Bleeding, burning and poison wait there too.', '<strong>Ззовні</strong> ви завдаєте на 20% більше шкоди, а кожен удар проходить крізь вас: атаки, особливі прийоми, супутники ворога. Рук у вас немає, тож немає ні захисту, ні речей із пояса, а ваша відповідь чекає. Вміння, що лікують вас, дістають до тіла. Кровотеча, горіння й отрута теж чекають там.', '<strong>Outside</strong> you deal 20% more damage, and every blow goes right through you: strikes, special moves, companions of the foe. You have no hands, so there is no Defend and nothing from the belt, and your answer waits. Skills that heal you reach your body. Bleeding, burning and poison wait there too.'),
  ('<strong>Every turn that you end outside costs a candle.</strong> When the last one goes out, you are back in your body, and there is no light left for a fall.', '<strong>Кожен хід, завершений поза тілом, коштує свічки.</strong> Коли гасне остання, ви знову в тілі, і на випадок падіння світла вже немає.', '<strong>Every turn that you end outside costs a candle.</strong> When the last one goes out, you are back in your body, and there is no light left for a fall.'),
  ('<strong>The fall.</strong> A blow that would kill you only fells your body while a candle burns. You go on as a ghost, and nobody can hurt you. If a foe dies in that time, your body gets up with 35% of your max HP. If the last candle goes out first, you fall like everybody else. The turn in which your body falls costs no candle.', '<strong>Падіння.</strong> Удар, що мав би вас убити, валить лише ваше тіло, поки горить свічка. Ви б''єтеся далі привидом, і ніхто вас не зачепить. Якщо за цей час загине ворог, ваше тіло встане з 35% макс. ОЗ. Якщо перед тим згасне остання свічка, ви впадете, як усі. Хід, у який падає тіло, свічки не коштує.', '<strong>The fall.</strong> A blow that would kill you only fells your body while a candle burns. You go on as a ghost, and nobody can hurt you. If a foe dies in that time, your body gets up with 35% of your max HP. If the last candle goes out first, you fall like everybody else. The turn in which your body falls costs no candle.'),
  ('<strong>Revenant: Breath.</strong> An attack that lands from outside gives 15 Breath, a skill 25, and each point adds 0.2% damage. If your body is down and you have 100, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight. Each time leaves a <strong>scar</strong>: 12% more damage until the fight is over. <strong>Tear Loose</strong> (key V, level 10): you leave your body with a blow of 40% of your attack, and of up to 160% more, the more health your body has lost. No turn, ready again 5 turns later.', '<strong>Невпокій: Подих.</strong> Атака, що влучає ззовні, дає 15 Подиху, вміння 25, і кожна одиниця додає 0,2% шкоди. Якщо ваше тіло лежить, а ви маєте 100, воно саме встає на початку вашого ходу з 40% макс. ОЗ, тричі за бій. Щоразу лишається <strong>шрам</strong>: на 12% більше шкоди до кінця бою. <strong>Вирватися</strong> (клавіша V, рівень 10): ви покидаєте тіло ударом на 40% вашої атаки, і ще до 160% зверху: що більше здоров''я втратило тіло, то сильніше. Не забирає ходу, знову готове за 5 ходів.', '<strong>Revenant: Breath.</strong> An attack that lands from outside gives 15 Breath, a skill 25, and each point adds 0.2% damage. If your body is down and you have 100, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight. Each time leaves a <strong>scar</strong>: 12% more damage until the fight is over. <strong>Tear Loose</strong> (key V, level 10): you leave your body with a blow of 40% of your attack, and of up to 160% more, the more health your body has lost. No turn, ready again 5 turns later.'),
  ('<strong>Ferryman: Coins.</strong> Every turn that you end outside leaves a Coin on the foe, 4 at most, and each adds 5% damage. Step back in yourself and you collect: 40% of your attack and 4% of your max HP for each Coin, and from 2 Coins on a candle lights again. If the last candle puts you back, the Coins stay there. If your body is down, a Coin pays for a turn when the last candle flickers. <strong>The Crossing</strong> (key V, level 10): a candle goes out, you step out and take the foe with you. It drops the move it has announced and does not strike this turn, and 2 Coins lie on it. No turn, two candles needed, ready again 8 turns later.', '<strong>Перевізник: Монети.</strong> Кожен хід, завершений поза тілом, лишає на ворогові Монету, щонайбільше 4, і кожна додає 5% шкоди. Поверніться в тіло самі, і ви їх зберете: 40% вашої атаки й 4% макс. ОЗ за кожну, а від 2 Монет знову загоряється свічка. Якщо вас повертає остання свічка, Монети лишаються на місці. Якщо тіло лежить, Монета оплачує хід, коли блимає остання свічка. <strong>Переправа</strong> (клавіша V, рівень 10): гасне свічка, ви виходите з тіла й забираєте ворога з собою. Він забуває оголошений прийом, цього ходу не б''є, і на ньому лежать 2 Монети. Не забирає ходу, потребує двох свічок, знову готова за 8 ходів.', '<strong>Ferryman: Coins.</strong> Every turn that you end outside leaves a Coin on the foe, 4 at most, and each adds 5% damage. Step back in yourself and you collect: 40% of your attack and 4% of your max HP for each Coin, and from 2 Coins on a candle lights again. If the last candle puts you back, the Coins stay there. If your body is down, a Coin pays for a turn when the last candle flickers. <strong>The Crossing</strong> (key V, level 10): a candle goes out, you step out and take the foe with you. It drops the move it has announced and does not strike this turn, and 2 Coins lie on it. No turn, two candles needed, ready again 8 turns later.'),
  ('<strong>In a party</strong> the others see how your body is. When your last candle goes out and your body is down, somebody pulls you up with 1 HP.', '<strong>У загоні</strong> інші бачать, що з вашим тілом. Коли гасне ваша остання свічка, а тіло лежить, хтось піднімає вас з 1 ОЗ.', '<strong>In a party</strong> the others see how your body is. When your last candle goes out and your body is down, somebody pulls you up with 1 HP.'),
  ('<strong>In the ring</strong> you have 2 candles and none of them lights again by itself. Half of every blow still finds you outside, but nothing finds you when your body is down. You bring a part of your attack and health there, less at low levels than at high ones.', '<strong>На арені</strong> у вас 2 свічки, і жодна не загоряється сама. Половина кожного удару дістає вас і ззовні, але ніщо не дістане, коли тіло лежить. Атаку й здоров''я ви приносите туди не повністю: на низьких рівнях меншу частину, ніж на високих.', '<strong>In the ring</strong> you have 2 candles and none of them lights again by itself. Half of every blow still finds you outside, but nothing finds you when your body is down. You bring a part of your attack and health there, less at low levels than at high ones.'),
  ('<strong>Auto-Battle</strong> steps out before a hard blow, when it goes badly and while all candles burn. A Ferryman comes back for the Coins.', '<strong>Автобій</strong> виходить із тіла перед важким ударом, коли справи кепські й поки горять усі свічки. Перевізник повертається по Монети.', '<strong>Auto-Battle</strong> steps out before a hard blow, when it goes badly and while all candles burn. A Ferryman comes back for the Coins.'),
  ('<strong>Grave spade and shroud.</strong> The grave spade is two-handed and hits with Vitality, and with half of your Strength on top. Reach 2, +2% critical chance, one blow in twenty stuns, 5% slower than most. The Weaponsmith sells it and does not know who asked for it, and it is crafted by Smithing at the Melee Workshop. The shroud belongs to the medium armor and carries Vitality and Strength, in all ten tiers, at the Armorer. It fits everybody.', '<strong>Заступ і саван.</strong> Заступ дворучний, б''є від Живучості, а зверху додає половину вашої Сили. Дальність 2, +2% до шансу критичного удару, кожен двадцятий удар приголомшує, на 5% повільніший за більшість зброї. Його продає Зброяр і не знає, хто таке замовляв, а виготовляють його Ковальством у Майстерні ближнього бою. Саван належить до середньої броні й дає Живучість та Силу, у всіх десяти тирах, у Бронника. Він пасує всім.', '<strong>Grave spade and shroud.</strong> The grave spade is two-handed and hits with Vitality, and with half of your Strength on top. Reach 2, +2% critical chance, one blow in twenty stuns, 5% slower than most. The Weaponsmith sells it and does not know who asked for it, and it is crafted by Smithing at the Melee Workshop. The shroud belongs to the medium armor and carries Vitality and Strength, in all ten tiers, at the Armorer. It fits everybody.'),
  ('<strong>Deathless:</strong> Vitality for everything: your spade hits with it, and it is your health. Then Strength where your spade and your armor ask for it. Step out when a heavy blow is announced, and step back in before the last candle is gone, so that one is left for the fall. A Revenant lets the body take a beating first and tears loose when there is little of it left. A Ferryman goes out for two turns, comes back for the Coins and lights a candle with them.', '<strong>Безсмертний:</strong> Живучість на все: нею б''є ваш заступ, і вона ж ваше здоров''я. Далі Сила, скільки просять заступ і броня. Виходьте з тіла, коли оголошено важкий удар, і повертайтеся, перш ніж згасне остання свічка, щоб одна лишилася на випадок падіння. Невпокій спершу дає тілу добряче дістати й виривається, коли від нього мало що лишилося. Перевізник виходить на два ходи, повертається по Монети й запалює ними свічку.', '<strong>Deathless:</strong> Vitality for everything: your spade hits with it, and it is your health. Then Strength where your spade and your armor ask for it. Step out when a heavy blow is announced, and step back in before the last candle is gone, so that one is left for the fall. A Revenant lets the body take a beating first and tears loose when there is little of it left. A Ferryman goes out for two turns, comes back for the Coins and lights a candle with them.'),
  ('Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,193 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.', 'Усі класи мають <strong>одне велике пасивне дерево, Тернову Мережу</strong>: 1193 вузли, на сторінці «Уміння» у вкладці «Дерево навичок». Кожен клас має на кільці <strong>власний герб</strong>. Ви починаєте звідти й можете брати лише вузли, що торкаються вже ваших, тож ростете куди забажаєте, навіть углиб земель іншого класу.', 'Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,193 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Далеко за Могильним легіоном два малі вузли ведуть у нікуди. Хтось же їх там поставив. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('Two-handed swords, vowblades, twinblades, banner spears, clock hands, grave spades, mauls and warpicks; short spears and quarterstaves; scythes and totems', 'Дворучні мечі, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи, кувалди й бойові кирки; короткі списи й бойові палиці; коси й тотеми', 'Two-handed swords, vowblades, twinblades, banner spears, clock hands, grave spades, mauls and warpicks; short spears and quarterstaves; scythes and totems'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2), годинникові стрілки (дворучні, Інтелект, дальність 2), заступи (дворучні, Живучість, дальність 2) і колоди карт (дворучні, Дух, дальність 4). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки й заступи), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки й заступи, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades, heavy and medium armor, every shield (spiked ones too).'),
  ('+10 max HP a point, some armor, a little healing each turn and poison resistance. Attack with a grave spade.', '+10 макс. ОЗ за очко, трохи броні, трохи лікування щоходу й опір отруті. Атака заступом.', '+10 max HP a point, some armor, a little healing each turn and poison resistance. Attack with a grave spade.'),
  ('Something new stands in your skill tree', 'На вашому дереві навичок стоїть щось нове', 'Something new stands in your skill tree'),
  ('Two nodes out there have always led nowhere. Now somebody has put up a crest behind them, and the name on it is not on any list in Hearthmoor.', 'Два вузли далеко скраю завжди вели в нікуди. Тепер хтось поставив за ними герб, і такого імені немає в жодному списку Гартмура.', 'Two nodes out there have always led nowhere. Now somebody has put up a crest behind them, and the name on it is not on any list in Hearthmoor.'),
  ('Nobody will teach you this class, and nobody will ask you for gold. Walk to the crest, and it is yours if you want it.', 'Ніхто вас цього класу не навчить і ніхто не попросить золота. Дійдіть до герба, і він ваш, якщо хочете.', 'Nobody will teach you this class, and nobody will ask you for gold. Walk to the crest, and it is yours if you want it.'),
  ('Show me', 'Покажіть', 'Show me'),
  ('A crest that is on no list', 'Герб поза списком', 'A crest that is on no list'),
  ('Only for those who began here', 'Лише для тих, хто починав тут', 'Only for those who began here'),
  ('Leave your class and become {0}? Your class skills are forgotten and their skill points come back. All your attribute points and passive points come back too, and your tree begins again at this crest. Level, gear and gold stay. It costs nothing, and a trainer will take you back for the usual price.', 'Залишити свій клас заради нового ({0})? Вміння класу забудуться, а їхні очки повернуться. Усі ваші очки характеристик і пасивні очки теж повернуться, а дерево почнеться знову від цього герба. Рівень, спорядження й золото лишаються. Це нічого не коштує, а наставник прийме вас назад за звичайну ціну.', 'Leave your class and become {0}? Your class skills are forgotten and their skill points come back. All your attribute points and passive points come back too, and your tree begins again at this crest. Level, gear and gold stay. It costs nothing, and a trainer will take you back for the usual price.'),
  ('A class that is on no list', 'Клас, якого немає в жодному списку', 'A class that is on no list'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки й заступи. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands and grave spades. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Old Tolliver', 'Старий Толлівер', 'Old Tolliver'),
  ('He digs. He does not ask for whom, and he does not look surprised when somebody asks him for a cup of tea afterwards.', 'Він копає. Не питає, для кого, і не дивується, коли хтось потім просить у нього чашку чаю.', 'He digs. He does not ask for whom, and he does not look surprised when somebody asks him for a cup of tea afterwards.'),
  ('Grave spades; medium armor, the shroud', 'Заступи; середня броня, саван', 'Grave spades; medium armor, the shroud'),
  ('Blows from outside fill your lungs. With full ones a fallen body gets up by itself, and every scar makes you stronger.', 'Удари ззовні наповнюють ваші легені. З повними полегле тіло встає саме, і кожен шрам робить вас сильнішими.', 'Blows from outside fill your lungs. With full ones a fallen body gets up by itself, and every scar makes you stronger.'),
  ('Every attack that lands while you are out of your body gives 15 Breath, a skill 25. Each point adds 0.2% damage. If your body is down and you have 100 Breath, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight at most. Each time leaves a scar: 12% more damage until the fight is over. Tear Loose (level 10) takes no turn: you tear yourself out of your body and strike for 40% of your attack, and for up to 160% more, the more health your body has lost. It is ready again 5 turns later.', 'Кожна атака, що влучає, поки ви поза тілом, дає 15 Подиху, вміння 25. Кожна одиниця додає 0,2% шкоди. Якщо ваше тіло лежить, а ви маєте 100 Подиху, воно саме встає на початку вашого ходу з 40% макс. ОЗ, щонайбільше тричі за бій. Щоразу лишається шрам: на 12% більше шкоди до кінця бою. Вирватися (рівень 10) не забирає ходу: ви вириваєтеся з тіла й б''єте на 40% вашої атаки, і ще до 160% зверху: що більше здоров''я втратило тіло, то сильніше. Знову готове за 5 ходів.', 'Every attack that lands while you are out of your body gives 15 Breath, a skill 25. Each point adds 0.2% damage. If your body is down and you have 100 Breath, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight at most. Each time leaves a scar: 12% more damage until the fight is over. Tear Loose (level 10) takes no turn: you tear yourself out of your body and strike for 40% of your attack, and for up to 160% more, the more health your body has lost. It is ready again 5 turns later.'),
  ('Every turn outside leaves a Coin on the foe. Step back into your body and collect.', 'Кожен хід поза тілом лишає на ворогові Монету. Поверніться в тіло й зберіть їх.', 'Every turn outside leaves a Coin on the foe. Step back into your body and collect.'),
  ('Every turn that you end out of your body leaves a Coin on the foe, 4 at most, and each of them adds 5% damage. Step back into your body yourself and you collect them: 40% of your attack and 4% of your max HP for each, and from 2 Coins on a candle lights again (not in the ring). If the last candle puts you back, the Coins stay where they are. If your body is down, a Coin pays for a turn when the last candle flickers. The Crossing (level 10) takes no turn: you blow out a candle, step out and take the foe with you. It does not strike this turn, and 2 Coins lie on it. You need two candles, and it is ready again 8 turns later.', 'Кожен хід, завершений поза тілом, лишає на ворогові Монету, щонайбільше 4, і кожна додає 5% шкоди. Поверніться в тіло самі, і ви їх зберете: 40% вашої атаки й 4% макс. ОЗ за кожну, а від 2 Монет знову загоряється свічка (не на арені). Якщо вас повертає остання свічка, Монети лишаються на місці. Якщо тіло лежить, Монета оплачує хід, коли блимає остання свічка. Переправа (рівень 10) не забирає ходу: ви задуваєте свічку, виходите з тіла й забираєте ворога з собою. Цього ходу він не б''є, і на ньому лежать 2 Монети. Потрібні дві свічки, і знову вона готова за 8 ходів.', 'Every turn that you end out of your body leaves a Coin on the foe, 4 at most, and each of them adds 5% damage. Step back into your body yourself and you collect them: 40% of your attack and 4% of your max HP for each, and from 2 Coins on a candle lights again (not in the ring). If the last candle puts you back, the Coins stay where they are. If your body is down, a Coin pays for a turn when the last candle flickers. The Crossing (level 10) takes no turn: you blow out a candle, step out and take the foe with you. It does not strike this turn, and 2 Coins lie on it. You need two candles, and it is ready again 8 turns later.'),
  ('Candles {0}/{1}', 'Свічки {0}/{1}', 'Candles {0}/{1}'),
  ('the body is down', 'тіло лежить', 'the body is down'),
  ('Nobody can hurt them now. They fall when the last candle goes out', 'Зачепити нічого. Впаде, коли згасне остання свічка', 'Nobody can hurt them now. They fall when the last candle goes out'),
  ('out of the body', 'поза тілом', 'out of the body'),
  ('Hits harder, and only half of every blow finds them', 'Б''є сильніше, а сам удар дістає лише наполовину', 'Hits harder, and only half of every blow finds them'),
  ('Breath {0}/100', 'Подих {0}/100', 'Breath {0}/100'),
  ('scars: {0}', 'шрами: {0}', 'scars: {0}'),
  ('Each scar adds 12% damage until the fight is over', 'Кожен шрам додає 12% шкоди до кінця бою', 'Each scar adds 12% damage until the fight is over'),
  ('Coins {0}/{1}', 'Монети {0}/{1}', 'Coins {0}/{1}'),
  ('Step out of your body and fight as a ghost for as long as your candles burn. A blow that kills you only fells your body.', 'Вийдіть із тіла й бийтеся привидом, поки горять ваші свічки. Удар, що вас убиває, валить лише тіло.', 'Step out of your body and fight as a ghost for as long as your candles burn. A blow that kills you only fells your body.'),
  ('You start a fight with 3 candles. Once a turn, and for no turn, you step out of your body or back into it. Outside you deal 20% more damage and blows go right through you, but you have no hands: no Defend and no belt. Your health stays in your body, and skills that heal you reach it there. Every turn that you end outside costs a candle, and when the last one goes out, you are back in your body. In your body a candle lights again every 4 turns. A blow that would kill you only fells your body while a candle burns: you fight on until the candles are gone, and a kill gets your body up again with 35% of your max HP. In the ring you have 2 candles, none of them lights again, and half of every blow still finds you outside.', 'Ви починаєте бій із 3 свічками. Раз на хід, не витрачаючи ходу, ви виходите з тіла або повертаєтеся в нього. Ззовні ви завдаєте на 20% більше шкоди, а удари проходять крізь вас, та рук у вас немає: ні захисту, ні пояса. Здоров''я лишається в тілі, і вміння, що лікують, дістають до нього. Кожен хід, завершений поза тілом, коштує свічки, а коли гасне остання, ви знову в тілі. У тілі свічка загоряється знову кожні 4 ходи. Удар, що мав би вас убити, валить лише тіло, поки горить свічка: ви б''єтеся далі, доки не згаснуть усі, а вбитий ворог підводить ваше тіло з 35% макс. ОЗ. На арені у вас 2 свічки, жодна не загоряється знову, і половина кожного удару дістає вас і ззовні.', 'You start a fight with 3 candles. Once a turn, and for no turn, you step out of your body or back into it. Outside you deal 20% more damage and blows go right through you, but you have no hands: no Defend and no belt. Your health stays in your body, and skills that heal you reach it there. Every turn that you end outside costs a candle, and when the last one goes out, you are back in your body. In your body a candle lights again every 4 turns. A blow that would kill you only fells your body while a candle burns: you fight on until the candles are gone, and a kill gets your body up again with 35% of your max HP. In the ring you have 2 candles, none of them lights again, and half of every blow still finds you outside.'),
  ('You are {0} now. Nobody has seen it.', 'Тепер ваш клас: {0}. Ніхто цього не бачив.', 'You are {0} now. Nobody has seen it.'),
  ('the gravedigger', 'гробар', 'the gravedigger'),
  ('Somebody Is Digging', 'Хтось копає', 'Somebody Is Digging'),
  ('There is a class in Thornvale that is on no list. No trainer teaches it, the guide does not describe it, and we are not going to tell you what it is. It is for you to find, with a hero of any class.', 'У Торнвейлі є клас, якого немає в жодному списку. Жоден наставник його не навчає, посібник його не описує, і ми не скажемо вам, що це. Знайти його маєте ви, героєм будь-якого класу.', 'There is a class in Thornvale that is on no list. No trainer teaches it, the guide does not describe it, and we are not going to tell you what it is. It is for you to find, with a hero of any class.'),
  ('What we can say: far out on the Thornweb, past the Grave Legion, there are two new nodes. They lead nowhere.', 'Що ми можемо сказати: далеко на Терновій Мережі, за Могильним легіоном, є два нові вузли. Вони ведуть у нікуди.', 'What we can say: far out on the Thornweb, past the Grave Legion, there are two new nodes. They lead nowhere.'),
  ('A small hut has been built behind the last wall of the Class Masters district. The gravedigger, Old Tolliver, answers questions there. They are not always the questions you have asked.', 'За останнім муром кварталу майстрів класів збудували малу хатину. Гробар, старий Толлівер, відповідає там на запитання. Не завжди на ті, які ви поставили.', 'A small hut has been built behind the last wall of the Class Masters district. The gravedigger, Old Tolliver, answers questions there. They are not always the questions you have asked.'),
  ('Watch your journal. Somebody may have a word for you when a fight has gone badly, or when it has gone well.', 'Стежте за журналом. Можливо, хтось матиме для вас слово, коли бій скінчиться погано або коли він скінчиться добре.', 'Watch your journal. Somebody may have a word for you when a fight has gone badly, or when it has gone well.'),
  ('The first hero of Thornvale to find the class is named to everybody. How it was done stays between them and whoever was watching.', 'Першого героя Торнвейлу, який знайде цей клас, назвуть перед усіма. Як це вдалося, лишиться між цим героєм і тим, хто дивився.', 'The first hero of Thornvale to find the class is named to everybody. How it was done stays between them and whoever was watching.'),
  ('Whoever finds it may keep their old class. Taking the new one costs no gold: the points you have spent come back, and level and gear stay.', 'Хто його знайде, може лишитися при старому класі. Новий не коштує золота: витрачені очки повертаються, а рівень і спорядження лишаються.', 'Whoever finds it may keep their old class. Taking the new one costs no gold: the points you have spent come back, and level and gear stay.'),
  ('The Weaponsmith sells grave spades in all ten tiers. They hit with Vitality, and he does not know who asked for them. The Armorer has shrouds, which fit everybody. Twelve spades with a name of their own lie about in the wild, mostly where you would expect them.', 'Зброяр продає заступи в усіх десяти тирах. Вони б''ють від Живучості, а хто їх замовляв, він не знає. У Бронника є савани, які пасують усім. Дванадцять заступів із власними іменами лежать десь у диких землях, здебільшого там, де ви б їх і шукали.', 'The Weaponsmith sells grave spades in all ten tiers. They hit with Vitality, and he does not know who asked for them. The Armorer has shrouds, which fit everybody. Twelve spades with a name of their own lie about in the wild, mostly where you would expect them.'),
  ('A dog has been sitting by the door of the tavern for days. It is for hire. Marda has written "stray" on the card, because she had to write something.', 'Біля дверей таверни вже кілька днів сидить пес. Його можна найняти. Марда написала на картці «приблуда», бо щось же треба було написати.', 'A dog has been sitting by the door of the tavern for days. It is for hire. Marda has written "stray" on the card, because she had to write something.'),
  ('The guide has a page about classes that are on no list, and says how many of them there are and who found them.', 'У посібнику є сторінка про класи поза списком: скільки їх і хто їх знайшов.', 'The guide has a page about classes that are on no list, and says how many of them there are and who found them.'),
  ('grave spades', 'заступи', 'grave spades'),
  ('Outside', 'Ззовні', 'Outside'),
  ('+{0} of attack while you are out of your body', '+{0} атаки, поки ви поза своїм тілом', '+{0} of attack while you are out of your body'),
  ('Your body', 'Ваше тіло', 'Your body'),
  ('up to +{0} of attack, the more health it has lost', 'до +{0} атаки: що більше здоров''я воно втратило, то сильніше', 'up to +{0} of attack, the more health it has lost'),
  ('+{0} of attack, and one of them goes out; never the last one', '+{0} атаки, і одна з них гасне; остання ніколи', '+{0} of attack, and one of them goes out; never the last one'),
  ('lit again: {0}', 'загоряється знову: {0}', 'lit again: {0}'),
  ('+{0} on the foe', '+{0} на ворогові', '+{0} on the foe'),
  ('+{0} of attack for each one on the foe, and none is spent', '+{0} атаки за кожну на ворогові, і жодна не витрачається', '+{0} of attack for each one on the foe, and none is spent'),
  ('you step out of your body, if a candle burns', 'ви виходите з тіла, якщо горить свічка', 'you step out of your body, if a candle burns'),
  ('{0} of attack, and up to {1} more, the more health your body has lost', '{0} атаки, і ще до {1} зверху: що більше здоров''я втратило ваше тіло, то сильніше', '{0} of attack, and up to {1} more, the more health your body has lost'),
  ('+2 on the foe', '+2 на ворогові', '+2 on the foe'),
  ('one goes out, and you need two', 'одна гасне, а потрібні дві', 'one goes out, and you need two'),
  ('Grave spades', 'Заступи', 'Grave spades'),
  ('Deathless', 'Безсмертний', 'Deathless'),
  ('Has been dead and did not think much of it. Vitality and a grave spade; step out of your body and fight as a ghost for as long as your candles burn, and let the blows go right through you.', 'Має за плечима смерть і не бачить у ній нічого особливого. Живучість і заступ; виходьте з тіла й бийтеся привидом, поки горять ваші свічки, а удари хай проходять крізь вас.', 'Has been dead and did not think much of it. Vitality and a grave spade; step out of your body and fight as a ghost for as long as your candles burn, and let the blows go right through you.'),
  ('Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance. With a grave spade in hand it is your attack too: +1.5 a point.', 'Кожне очко: +10 здоров''я й трохи більше відновлення здоров''я щоходу в бою. Кожні 2 очки: +1 броні. Також підвищує опір отруті. З заступом у руках це ще й ваша атака: +1,5 за очко.', 'Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance. With a grave spade in hand it is your attack too: +1.5 a point.'),
  ('you have {0} candle more', 'ви маєте на {0} свічку більше', 'you have {0} candle more'),
  ('out of your body you hit {0} harder still', 'поза тілом ви б''єте ще на {0} сильніше', 'out of your body you hit {0} harder still'),
  ('in your body a candle lights again {0} turn sooner', 'у тілі свічка загоряється знову на {0} хід раніше', 'in your body a candle lights again {0} turn sooner'),
  ('your body gets up with {0} more of its max HP', 'ваше тіло встає, маючи на {0} більше макс. ОЗ', 'your body gets up with {0} more of its max HP'),
  ('every turn that you end out of your body heals it for {0} of its max HP', 'кожен хід, завершений поза тілом, лікує його на {0} макс. ОЗ', 'every turn that you end out of your body heals it for {0} of its max HP'),
  ('every turn that you end out of your body raises a shield of {0} of your max HP', 'кожен хід, завершений поза тілом, дає щит у {0} вашого макс. ОЗ', 'every turn that you end out of your body raises a shield of {0} of your max HP'),
  ('every turn that you end out of your body returns {0} of your max mana', 'кожен хід, завершений поза тілом, повертає {0} вашої макс. мани', 'every turn that you end out of your body returns {0} of your max mana'),
  ('you start a fight with {0} Breath', 'ви починаєте бій із {0} Подиху', 'you start a fight with {0} Breath'),
  ('you gain {0} more Breath', 'ви отримуєте на {0} більше Подиху', 'you gain {0} more Breath'),
  ('each scar adds {0} more damage', 'кожен шрам додає ще {0} шкоди', 'each scar adds {0} more damage'),
  ('{0} scar more counts', 'рахується на {0} шрам більше', '{0} scar more counts'),
  ('Tear Loose hits {0} harder', '«Вирватися» б''є на {0} сильніше', 'Tear Loose hits {0} harder'),
  ('your foe starts a fight with {0} of your Coins on it', 'ворог починає бій із {0} вашими Монетами на собі', 'your foe starts a fight with {0} of your Coins on it'),
  ('a foe can carry {0} Coin more', 'на ворогові вміщається на {0} Монету більше', 'a foe can carry {0} Coin more'),
  ('each Coin on the foe adds {0} more damage', 'кожна Монета на ворогові додає ще {0} шкоди', 'each Coin on the foe adds {0} more damage'),
  ('the Coins you collect hit {0} harder', 'зібрані Монети б''ють на {0} сильніше', 'the Coins you collect hit {0} harder'),
  ('each Coin you collect heals {0} more of your max HP', 'кожна зібрана Монета лікує ще {0} вашого макс. ОЗ', 'each Coin you collect heals {0} more of your max HP'),
  ('{0} collects the Coins ({1}) and hits', '{0} збирає Монети ({1}) і б''є', '{0} collects the Coins ({1}) and hits'),
  ('{0} comes out of the body with both hands first and hits', '{0} виходить із тіла руками вперед і б''є', '{0} comes out of the body with both hands first and hits'),
  ('{0} is the first hero of Thornvale to find a class that is on no list: the {1}.', '{0}: перший герой Торнвейлу, який знайшов клас поза списком: {1}.', '{0} is the first hero of Thornvale to find a class that is on no list: the {1}.'),
  ('{0} steps back into the body.', '{0} повертається в тіло.', '{0} steps back into the body.'),
  ('{0} steps out of the body and leaves it standing there.', '{0} виходить із тіла й лишає його стояти.', '{0} steps out of the body and leaves it standing there.'),
  ('{0} takes {1} over to the other side for a moment. It is hard to hit anything from there.', '{0} на мить переправляє на той бік: {1}. Звідти важко комусь зацідити.', '{0} takes {1} over to the other side for a moment. It is hard to hit anything from there.'),
  ('has forgotten it', 'більше його не знає', 'has forgotten it'),
  ('It lies still. Behind you, somebody puts a spade down. "You know the way by now," says a voice. "Next time, do not wait for me."', 'Воно лежить нерухомо. За вашою спиною хтось відкладає заступ. «Дорогу ви вже знаєте», каже голос. «Наступного разу мене не чекайте».', 'It lies still. Behind you, somebody puts a spade down. "You know the way by now," says a voice. "Next time, do not wait for me."'),
  ('knows it now', 'тепер його знає', 'knows it now'),
  ('One of your candles goes out, and its light goes into the blow.', 'Одна з ваших свічок гасне, і її світло йде в удар.', 'One of your candles goes out, and its light goes into the blow.'),
  ('Something new stands in your skill tree, where the path used to end. Go and look.', 'На вашому дереві навичок стоїть щось нове, там, де кінчалася стежка. Підіть погляньте.', 'Something new stands in your skill tree, where the path used to end. Go and look.'),
  ('Somewhere a spade stops. "Not in this light," says somebody, and goes on digging.', 'Десь спиняється заступ. «Не при такому світлі», каже хтось і копає далі.', 'Somewhere a spade stops. "Not in this light," says somebody, and goes on digging.'),
  ('Somewhere a spade stops. "Not with your pockets full," says somebody, and goes on digging.', 'Десь спиняється заступ. «Не з повними кишенями», каже хтось і копає далі.', 'Somewhere a spade stops. "Not with your pockets full," says somebody, and goes on digging.'),
  ('The blow goes right through {0}, who has no body to hit.', 'Удар проходить наскрізь: {0} не має тіла, в яке можна влучити.', 'The blow goes right through {0}, who has no body to hit.'),
  ('The body of {0} falls. {1} does not.', 'Тіло падає ({0}). {1} не падає.', 'The body of {0} falls. {1} does not.'),
  ('The body of {0} gets up again ({1} HP).', 'Тіло знову встає: {0} ({1} ОЗ).', 'The body of {0} gets up again ({1} HP).'),
  ('The last candle of {0} goes out, and the ghost is back in the body.', 'Гасне остання свічка, і привид знову в тілі: {0}.', 'The last candle of {0} goes out, and the ghost is back in the body.'),
  ('The last candle of {0} goes out.', 'Гасне остання свічка: {0}.', 'The last candle of {0} goes out.'),
  ('The toll is paid', 'Плату внесено', 'The toll is paid'),
  ('While you lay there, somebody was digging close by. They stopped, counted to three and leaned on the spade. They seem to be waiting for something.', 'Поки ви лежали, хтось копав зовсім поруч. Потім перестав, порахував до трьох і сперся на заступ. Здається, він на щось чекає.', 'While you lay there, somebody was digging close by. They stopped, counted to three and leaned on the spade. They seem to be waiting for something.'),
  ('You tear yourself loose', 'Ви вириваєтеся з тіла', 'You tear yourself loose')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (24)
with t(k, uk, src) as (values
  ('e_crest_far', 'Спершу дійдіть туди: вивчіть вузол поруч', 'Walk there first: learn a node next to it'),
  ('e_crest_none', 'Тут нічого немає', 'There is nothing here'),
  ('e_ghost_dark', 'Жодна свічка не горить', 'No candle burns'),
  ('e_ghost_done', 'Цього ходу ви вже проходили в ці двері', 'You have been through that door once this turn'),
  ('e_ghost_down', 'Ваше тіло лежить. Повертатися нікуди', 'Your body is down. There is nothing to step back into'),
  ('e_ghost_hands', 'Поза тілом у вас немає рук. Спершу поверніться в тіло', 'You have no hands out here. Step back into your body first'),
  ('e_ghost_stay', 'Тіло не можна лишити тут лежати', 'You cannot leave your body lying here'),
  ('e_ghost_two', 'Для цього потрібні дві запалені свічки', 'You need two burning candles for that'),
  ('e_in_fight_finish_first', 'Ви в бою. Спершу завершіть його', 'You are in a fight. Finish it first'),
  ('l_coin_burn', 'Остання свічка блимає. Ви платите їй Монетою (лишилося {0}).', 'The last candle flickers. You pay it with a Coin ({0} left).'),
  ('l_coin_leave', 'Ще одна Монета на дорогу ({0}).', 'One Coin more for the way over ({0}).'),
  ('l_coin_take', 'Ви забираєте своє: Монети {0} і +{1} ОЗ.', 'You collect what you are owed: Coins {0}, and +{1} HP.'),
  ('l_ghost_breath', 'Подиху стане ще на одне життя. Ваше тіло встає з {0} ОЗ і новим шрамом.', 'Enough Breath for one more life. Your body gets up with {0} HP and a new scar.'),
  ('l_ghost_cross', 'Гасне свічка. На мить {0} опиняється з вами на тому боці й не знає, куди подіти руки.', 'A candle goes out. For a moment {0} is over there with you, and does not know what to do with its hands.'),
  ('l_ghost_dark', 'Гасне остання свічка. Ви знову в тілі.', 'The last candle goes out. You are back in your body.'),
  ('l_ghost_end', 'Гасне остання свічка.', 'The last candle goes out.'),
  ('l_ghost_fell', 'Ваше тіло падає. Ви ні.', 'Your body falls. You do not.'),
  ('l_ghost_held', 'Гасне остання свічка. Хтось ставить вас на ноги: ви знову в тілі, з 1 ОЗ.', 'The last candle goes out. Somebody pulls you to your feet: you are back in your body, with 1 HP.'),
  ('l_ghost_in', 'Ви повертаєтеся в тіло. Воно тим часом вистигло.', 'You step back into your body. It has gone cold in the meantime.'),
  ('l_ghost_kill', 'Хтось іде, і ви займаєте його місце в черзі: ваше тіло встає з {0} ОЗ.', 'Something leaves, and you take its place in the queue: your body gets up with {0} HP.'),
  ('l_ghost_light', 'Свічка знову горить ({0} з {1}).', 'A candle burns again ({0} of {1}).'),
  ('l_ghost_mend', 'Ваше тіло глибоко зітхає без вас (+{0} ОЗ).', 'Your body takes a deep breath without you (+{0} HP).'),
  ('l_ghost_out', 'Ви виходите з тіла. Воно лишається стояти й має здивований вигляд.', 'You step out of your body. It stays where it is and looks surprised.'),
  ('l_ghost_through', '{0} б''є, і удар проходить крізь вас.', '{0} strikes, and the blow goes right through you.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (374)
with t(k, uk, src) as (values
  ('First Shovel', 'Перша лопата', 'First Shovel'),
  ('The ground is soft today. So is the foe. 150% damage.', 'Земля сьогодні м''яка. Ворог теж. 150% шкоди.', 'The ground is soft today. So is the foe. 150% damage.'),
  ('Loose Earth', 'Пухка земля', 'Loose Earth'),
  ('Straight into the eyes. You have had worse in yours. 130% damage. The foe hits 20% softer for 3 turns.', 'Просто в очі. У ваших бувало й гірше. 130% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'Straight into the eyes. You have had worse in yours. 130% damage. The foe hits 20% softer for 3 turns.'),
  ('Light One for Me', 'Поставте й за мене', 'Light One for Me'),
  ('Nobody did. You brought your own. You gain a shield of 10% of max HP. Lights one of your candles again.', 'Ніхто не поставив. Ви принесли свою. Ви отримуєте щит у 10% макс. ОЗ. Знову запалює одну вашу свічку.', 'Nobody did. You brought your own. You gain a shield of 10% of max HP. Lights one of your candles again.'),
  ('Through the Wall', 'Крізь стіну', 'Through the Wall'),
  ('Doors are for people with elbows. 150% shadow damage. +60% while you are out of your body.', 'Двері для тих, у кого є лікті. 150% шкоди темрявою. +60%, поки ви поза своїм тілом.', 'Doors are for people with elbows. 150% shadow damage. +60% while you are out of your body.'),
  ('A Cold Handshake', 'Холодний потиск', 'A Cold Handshake'),
  ('You are pleased to meet them. They are not. 140% frost damage. Then 35% more every turn for 3 turns.', 'Вам приємно познайомитися. Їм не дуже. 140% шкоди холодом. Потім ще 35% щоходу протягом 3 ходів.', 'You are pleased to meet them. They are not. 140% frost damage. Then 35% more every turn for 3 turns.'),
  ('What the Body Forgot', 'Про що забуло тіло', 'What the Body Forgot'),
  ('To breathe in. There. And out. You heal 22% of max HP. It sheds your bleeding, burning and poison.', 'Вдихнути. Отак. І видихнути. Ви відновлюєте 22% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту.', 'To breathe in. There. And out. You heal 22% of max HP. It sheds your bleeding, burning and poison.'),
  ('Six Feet', 'Два метри', 'Six Feet'),
  ('You measure it with the foe. 170% damage. The foe misses its next attack.', 'Міряєте ви ворогом. 170% шкоди. Ворог пропускає наступну атаку.', 'You measure it with the foe. 170% damage. The foe misses its next attack.'),
  ('Blow Out the Candle', 'Задути свічку', 'Blow Out the Candle'),
  ('It gets dark. Then something hits you, says the foe. 170% shadow damage. If you have more than one candle, one goes out for it: +110%.', 'Стає темно. А тоді щось б''є, каже ворог. 170% шкоди темрявою. Якщо у вас більше ніж одна свічка, одна з них гасне: +110%.', 'It gets dark. Then something hits you, says the foe. 170% shadow damage. If you have more than one candle, one goes out for it: +110%.'),
  ('Still Here', 'І досі тут', 'Still Here'),
  ('You have been told about it. You were busy. 170% shadow damage. Up to +120%, the more health your body has lost.', 'Вам про це казали. Ви були зайняті. 170% шкоди темрявою. До +120%: що більше здоров''я втратило ваше тіло, то сильніше.', 'You have been told about it. You were busy. 170% shadow damage. Up to +120%, the more health your body has lost.'),
  ('The Last Shift', 'Остання зміна', 'The Last Shift'),
  ('It ends when everybody is lying down. You are the only one who gets up again. 210% shadow damage. Then 35% more every turn for 3 turns. +50% while you are out of your body.', 'Вона скінчиться, коли всі ляжуть. Устанете лише ви. 210% шкоди темрявою. Потім ще 35% щоходу протягом 3 ходів. +50%, поки ви поза своїм тілом.', 'It ends when everybody is lying down. You are the only one who gets up again. 210% shadow damage. Then 35% more every turn for 3 turns. +50% while you are out of your body.'),
  ('Not Today Either', 'І не сьогодні', 'Not Today Either'),
  ('You say it every time. So far you have been right. 150% damage. +15 Breath.', 'Ви кажете це щоразу. Поки що справджується. 150% шкоди. +15 Подиху.', 'You say it every time. So far you have been right. 150% damage. +15 Breath.'),
  ('Fingernails', 'Нігті', 'Fingernails'),
  ('They keep growing. Nobody tells you that before. 3 hits of 55%.', 'Вони ростуть і далі. Наперед про це ніхто не каже. 3 удари по 55%.', 'They keep growing. Nobody tells you that before. 3 hits of 55%.'),
  ('The First Breath', 'Перший подих', 'The First Breath'),
  ('It hurts. It is supposed to. 140% shadow damage. You drain 20% of the damage as HP. +20 Breath.', 'Боляче. Так і має бути. 140% шкоди темрявою. Ви поглинаєте 20% шкоди як ОЗ. +20 Подиху.', 'It hurts. It is supposed to. 140% shadow damage. You drain 20% of the damage as HP. +20 Breath.'),
  ('Up You Get', 'Уставайте', 'Up You Get'),
  ('You say it to yourself. It works about half of the time. 160% shadow damage. Up to +90%, the more health your body has lost.', 'Це ви самі собі. Діє десь через раз. 160% шкоди темрявою. До +90%: що більше здоров''я втратило ваше тіло, то сильніше.', 'You say it to yourself. It works about half of the time. 160% shadow damage. Up to +90%, the more health your body has lost.'),
  ('Exact Change, Please', 'Без решти, будь ласка', 'Exact Change, Please'),
  ('You do not give any back. It would be a precedent. 140% damage. Leaves a Coin on the foe.', 'Решти ви не даєте. А то всі захочуть. 140% шкоди. Лишає на ворогові Монету.', 'You do not give any back. It would be a precedent. 140% damage. Leaves a Coin on the foe.'),
  ('The Boat Rocks', 'Човен хитається', 'The Boat Rocks'),
  ('Sit down. No, in the middle. 150% frost damage. The foe hits 20% softer for 3 turns.', 'Сядьте. Ні, посередині. 150% шкоди холодом. Ворог б''є на 20% слабше протягом 3 ходів.', 'Sit down. No, in the middle. 150% frost damage. The foe hits 20% softer for 3 turns.'),
  ('Mind the Step', 'Обережно, сходинка', 'Mind the Step'),
  ('There is no step. That is the point of the warning. 140% shadow damage. Then you step out of your body, if a candle burns.', 'Сходинки немає. Тому й обережно. 140% шкоди темрявою. Потім ви виходите з тіла, якщо горить хоч одна свічка.', 'There is no step. That is the point of the warning. 140% shadow damage. Then you step out of your body, if a candle burns.'),
  ('Everybody Pays', 'Платять усі', 'Everybody Pays'),
  ('Kings have tried it with credit. 140% shadow damage. +20% for each Coin on the foe.', 'Королі пробували в борг. 140% шкоди темрявою. +20% за кожну Монету на ворогові.', 'Kings have tried it with credit. 140% shadow damage. +20% for each Coin on the foe.'),
  ('Straight Edges', 'Рівні краї', 'Straight Edges'),
  ('It is a matter of pride. Nobody has ever seen them from your side. 160% damage. Then 30% more every turn for 3 turns.', 'Це справа честі. З вашого боку їх ніхто не бачив. 160% шкоди. Потім ще 30% щоходу протягом 3 ходів.', 'It is a matter of pride. Nobody has ever seen them from your side. 160% damage. Then 30% more every turn for 3 turns.'),
  ('Mind the Roots', 'Обережно, коріння', 'Mind the Roots'),
  ('You did not mean the roots of the tree. 3 hits of 60%.', 'Ви мали на увазі не дерево. 3 удари по 60%.', 'You did not mean the roots of the tree. 3 hits of 60%.'),
  ('A Stone on Top', 'Камінь зверху', 'A Stone on Top'),
  ('It has a name on it already. You had some time. 170% damage. The foe misses its next attack.', 'Ім''я на ньому вже є. Ви мали час. 170% шкоди. Ворог пропускає наступну атаку.', 'It has a name on it already. You had some time. 170% damage. The foe misses its next attack.'),
  ('Overtime', 'Понаднормово', 'Overtime'),
  ('You are not paid for this one. You enjoy it. 200% shadow damage. Up to +100%, the more health your body has lost.', 'За цю вам не платять. Це для душі. 200% шкоди темрявою. До +100%: що більше здоров''я втратило ваше тіло, то сильніше.', 'You are not paid for this one. You enjoy it. 200% shadow damage. Up to +100%, the more health your body has lost.'),
  ('Peat Under the Nails', 'Торф під нігтями', 'Peat Under the Nails'),
  ('It has been there since before the calendar. 140% poison damage. Then 40% more every turn for 3 turns.', 'Він там іще з часів до календаря. 140% шкоди отрутою. Потім ще 40% щоходу протягом 3 ходів.', 'It has been there since before the calendar. 140% poison damage. Then 40% more every turn for 3 turns.'),
  ('Come In, It Is Warm', 'Заходьте, тепло', 'Come In, It Is Warm'),
  ('It is not warm. It is only very slow. 160% poison damage. The foe hits 20% softer for 3 turns.', 'Не тепло. Просто дуже повільно. 160% шкоди отрутою. Ворог б''є на 20% слабше протягом 3 ходів.', 'It is not warm. It is only very slow. 160% poison damage. The foe hits 20% softer for 3 turns.'),
  ('Something Holds Your Foot', 'Щось тримає за ногу', 'Something Holds Your Foot'),
  ('It is you. You are also the one who says so. 170% damage. You drain 25% of the damage as HP.', 'Це ви. І кажете це теж ви. 170% шкоди. Ви поглинаєте 25% шкоди як ОЗ.', 'It is you. You are also the one who says so. 170% damage. You drain 25% of the damage as HP.'),
  ('A Thousand Years of Rain', 'Тисяча років дощу', 'A Thousand Years of Rain'),
  ('All of it was kept. 190% poison damage. Then 45% more every turn for 3 turns. +20 Breath.', 'І все збереглося. 190% шкоди отрутою. Потім ще 45% щоходу протягом 3 ходів. +20 Подиху.', 'All of it was kept. 190% poison damage. Then 45% more every turn for 3 turns. +20 Breath.'),
  ('One More Stitch', 'Ще один стібок', 'One More Stitch'),
  ('You bite off the thread. The thread bites back. You heal 14% of max HP. +15 Breath.', 'Ви відкушуєте нитку. Нитка теж кусає. Ви відновлюєте 14% макс. ОЗ. +15 Подиху.', 'You bite off the thread. The thread bites back. You heal 14% of max HP. +15 Breath.'),
  ('The Wrong Arm', 'Не та рука', 'The Wrong Arm'),
  ('It is stronger than the old one. It has its own opinions. 160% damage. Up to +90%, the more health your body has lost.', 'Вона дужча за попередню. І має свою думку. 160% шкоди. До +90%: що більше здоров''я втратило ваше тіло, то сильніше.', 'It is stronger than the old one. It has its own opinions. 160% damage. Up to +90%, the more health your body has lost.'),
  ('Pull the Thread', 'Потягнути за нитку', 'Pull the Thread'),
  ('Not yours. You learned that one the hard way. 160% damage. Then 35% more every turn for 3 turns.', 'Не за свою. Це ви вже знаєте. 160% шкоди. Потім ще 35% щоходу протягом 3 ходів.', 'Not yours. You learned that one the hard way. 160% damage. Then 35% more every turn for 3 turns.'),
  ('Good as New', 'Як нове', 'Good as New'),
  ('Nobody has ever seen new. That helps. 190% shadow damage. The foe misses its next attack. +20 Breath.', 'Нового ніхто й не бачив. Це помагає. 190% шкоди темрявою. Ворог пропускає наступну атаку. +20 Подиху.', 'Nobody has ever seen new. That helps. 190% shadow damage. The foe misses its next attack. +20 Breath.'),
  ('Lend Me Yours', 'Позичте вашу', 'Lend Me Yours'),
  ('You will bring it back. When you find the other one. 160% damage. If you have more than one candle, one goes out for it: +80%.', 'Ви повернете. Щойно знайдеться та друга. 160% шкоди. Якщо у вас більше ніж одна свічка, одна з них гасне: +80%.', 'You will bring it back. When you find the other one. 160% damage. If you have more than one candle, one goes out for it: +80%.'),
  ('The Pumpkin', 'Гарбуз', 'The Pumpkin'),
  ('It is not a good likeness. It is on fire, too. 150% fire damage. Then 35% more every turn for 3 turns.', 'Не дуже схоже. Та ще й горить. 150% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'It is not a good likeness. It is on fire, too. 150% fire damage. Then 35% more every turn for 3 turns.'),
  ('Look, No Hat', 'Гляньте, без капелюха', 'Look, No Hat'),
  ('They look. That is all the time you need. 170% fire damage. The foe hits 20% softer for 3 turns.', 'Вони дивляться. Більше часу й не треба. 170% шкоди вогнем. Ворог б''є на 20% слабше протягом 3 ходів.', 'They look. That is all the time you need. 170% fire damage. The foe hits 20% softer for 3 turns.'),
  ('Heads Will Roll', 'Полетять голови', 'Heads Will Roll'),
  ('You know where to. You have been there to look. 180% fire damage. 300% on a foe under 30% HP.', 'Ви знаєте куди. Ви там шукали. 180% шкоди вогнем. 300% по ворогові, у якого менш ніж 30% ОЗ.', 'You know where to. You have been there to look. 180% fire damage. 300% on a foe under 30% HP.'),
  ('Arms Out', 'Руки в боки', 'Arms Out'),
  ('It looks silly. It has never failed. You defend this turn. You gain a shield of 14% of max HP. +15 Breath.', 'Вигляд дурнуватий. Але ще ні разу не підвело. Цього ходу ви захищаєтеся. Ви отримуєте щит у 14% макс. ОЗ. +15 Подиху.', 'It looks silly. It has never failed. You defend this turn. You gain a shield of 14% of max HP. +15 Breath.'),
  ('Three Hundred Crows', 'Триста ворон', 'Three Hundred Crows'),
  ('You were supposed to keep them off. You made friends. 4 hits of 55% shadow.', 'Ви мали їх відганяти. Ви потоваришували. 4 удари по 55% темрявою.', 'You were supposed to keep them off. You made friends. 4 hits of 55% shadow.'),
  ('Straw in the Eyes', 'Солома в очі', 'Straw in the Eyes'),
  ('It is not the straw. It is what was in it. 170% damage. The foe hits 25% softer for 3 turns.', 'Річ не в соломі. Річ у тому, що в ній жило. 170% шкоди. Ворог б''є на 25% слабше протягом 3 ходів.', 'It is not the straw. It is what was in it. 170% damage. The foe hits 25% softer for 3 turns.'),
  ('It Moved', 'Воно ворухнулося', 'It Moved'),
  ('Only a little. Only when they looked away. 200% shadow damage. The foe misses its next attack.', 'Трошки. І лише коли відвернулися. 200% шкоди темрявою. Ворог пропускає наступну атаку.', 'Only a little. Only when they looked away. 200% shadow damage. The foe misses its next attack.'),
  ('Anything to Declare', 'Щось декларуєте?', 'Anything to Declare'),
  ('One sword, in the stomach. You write it down. 150% damage. Then 35% more every turn for 3 turns. Leaves a Coin on the foe.', 'Один меч, у животі. Ви записуєте. 150% шкоди. Потім ще 35% щоходу протягом 3 ходів. Лишає на ворогові Монету.', 'One sword, in the stomach. You write it down. 150% damage. Then 35% more every turn for 3 turns. Leaves a Coin on the foe.'),
  ('A Late Fee', 'Пеня', 'A Late Fee'),
  ('They should have died on Monday. 150% damage. +22% for each Coin on the foe.', 'Треба було вмирати в понеділок. 150% шкоди. +22% за кожну Монету на ворогові.', 'They should have died on Monday. 150% damage. +22% for each Coin on the foe.'),
  ('The Gate Comes Down', 'Шлагбаум опускається', 'The Gate Comes Down'),
  ('You had said that it would. Quietly. 170% damage. The foe misses its next attack.', 'Ви попереджали. Тихенько. 170% шкоди. Ворог пропускає наступну атаку.', 'You had said that it would. Quietly. 170% damage. The foe misses its next attack.'),
  ('Paid in Full', 'Сплачено повністю', 'Paid in Full'),
  ('You give them a receipt. It is very small and very final. 190% shadow damage. Leaves 2 Coins on the foe.', 'Ви даєте квитанцію. Маленьку й остаточну. 190% шкоди темрявою. Лишає на ворогові 2 Монети.', 'You give them a receipt. It is very small and very final. 190% shadow damage. Leaves 2 Coins on the foe.'),
  ('Still Water', 'Тиха вода', 'Still Water'),
  ('It is quite still. It is what is under it that moves. 150% frost damage. Then 35% more every turn for 3 turns.', 'Вода не ворухнеться. Ворушиться те, що під нею. 150% шкоди холодом. Потім ще 35% щоходу протягом 3 ходів.', 'It is quite still. It is what is under it that moves. 150% frost damage. Then 35% more every turn for 3 turns.'),
  ('Pull Harder', 'Гребіть дужче', 'Pull Harder'),
  ('You are speaking to the oar. It is the only one that listens. 160% frost damage. +60% while you are out of your body.', 'Це ви до весла. Воно єдине слухається. 160% шкоди холодом. +60%, поки ви поза своїм тілом.', 'You are speaking to the oar. It is the only one that listens. 160% frost damage. +60% while you are out of your body.'),
  ('No Other Bank', 'Іншого берега немає', 'No Other Bank'),
  ('You tell them halfway across. It is kinder. 170% shadow damage. The foe hits 25% softer for 3 turns.', 'Ви кажете про це посеред річки. Так милосердніше. 170% шкоди темрявою. Ворог б''є на 25% слабше протягом 3 ходів.', 'You tell them halfway across. It is kinder. 170% shadow damage. The foe hits 25% softer for 3 turns.'),
  ('The Whole River', 'Уся річка', 'The Whole River'),
  ('It stands up. It has wanted to for a long time. 200% frost damage. The foe misses its next attack.', 'Вона встає. Давно вже хотіла. 200% шкоди холодом. Ворог пропускає наступну атаку.', 'It stands up. It has wanted to for a long time. 200% frost damage. The foe misses its next attack.'),
  ('Two Minutes of Silence', 'Хвилина мовчання', 'Two Minutes of Silence'),
  ('You use them. The foe was thinking about somebody. 150% shadow damage. The foe hits 25% softer for 3 turns.', 'Ви її не гаєте. А ворог саме когось згадував. 150% шкоди темрявою. Ворог б''є на 25% слабше протягом 3 ходів.', 'You use them. The foe was thinking about somebody. 150% shadow damage. The foe hits 25% softer for 3 turns.'),
  ('You Were So Young', 'Ви були такі молоді', 'You Were So Young'),
  ('The foe is not dead yet. You like to be early. 140% shadow damage. Then 40% more every turn for 3 turns.', 'Ворог іще живий. Ви любите приходити заздалегідь. 140% шкоди темрявою. Потім ще 40% щоходу протягом 3 ходів.', 'The foe is not dead yet. You like to be early. 140% shadow damage. Then 40% more every turn for 3 turns.'),
  ('A Wet Handkerchief', 'Мокра хустинка', 'A Wet Handkerchief'),
  ('It is for you. It is always for you. You heal 15% of max HP. Leaves a Coin on the foe.', 'Це вам. Вона завжди для вас. Ви відновлюєте 15% макс. ОЗ. Лишає на ворогові Монету.', 'It is for you. It is always for you. You heal 15% of max HP. Leaves a Coin on the foe.'),
  ('Everybody Speaks Well of You', 'Про вас кажуть лише добре', 'Everybody Speaks Well of You'),
  ('From now on. 200% shadow damage. You drain 25% of the damage as HP.', 'Відтепер. 200% шкоди темрявою. Ви поглинаєте 25% шкоди як ОЗ.', 'From now on. 200% shadow damage. You drain 25% of the damage as HP.'),
  ('Hot Wax', 'Гарячий віск', 'Hot Wax'),
  ('It does not hurt after a while. It is the while that hurts. 150% fire damage. Then 35% more every turn for 3 turns.', 'Згодом не болить. Болить доти. 150% шкоди вогнем. Потім ще 35% щоходу протягом 3 ходів.', 'It does not hurt after a while. It is the while that hurts. 150% fire damage. Then 35% more every turn for 3 turns.'),
  ('Another Box of Them', 'Ще одна коробка', 'Another Box of Them'),
  ('They were on sale. That should have told you something. You hit 18% harder for 3 turns. Lights one of your candles again.', 'Вони були зі знижкою. Це мало б насторожити. Ви б''єте на 18% сильніше протягом 3 ходів. Знову запалює одну вашу свічку.', 'They were on sale. That should have told you something. You hit 18% harder for 3 turns. Lights one of your candles again.'),
  ('At Both Ends', 'З обох кінців', 'At Both Ends'),
  ('Yours, naturally. 160% fire damage. If you have more than one candle, one goes out for it: +100%.', 'Свою, звісно. 160% шкоди вогнем. Якщо у вас більше ніж одна свічка, одна з них гасне: +100%.', 'Yours, naturally. 160% fire damage. If you have more than one candle, one goes out for it: +100%.'),
  ('Ten Thousand Little Lights', 'Десять тисяч вогників', 'Ten Thousand Little Lights'),
  ('You know whose they are. You blow. 200% fire damage. +50% while you are out of your body. Leaves a Coin on the foe.', 'Ви знаєте, чиї вони. І дмухаєте. 200% шкоди вогнем. +50%, поки ви поза своїм тілом. Лишає на ворогові Монету.', 'You know whose they are. You blow. 200% fire damage. +50% while you are out of your body. Leaves a Coin on the foe.'),
  ('Just Your Size', 'Саме ваш розмір', 'Just Your Size'),
  ('You had it ready. You have had it ready for years. 150% damage. The foe hits 20% softer for 3 turns.', 'Вона вже готова. Давно вже готова. 150% шкоди. Ворог б''є на 20% слабше протягом 3 ходів.', 'You had it ready. You have had it ready for years. 150% damage. The foe hits 20% softer for 3 turns.'),
  ('Try the Lid', 'Приміряти віко', 'Try the Lid'),
  ('It is quiet in there. You stay a little longer than you need to. You defend this turn. You gain a shield of 18% of max HP.', 'Там тихо. Ви лежите трохи довше, ніж треба. Цього ходу ви захищаєтеся. Ви отримуєте щит у 18% макс. ОЗ.', 'It is quiet in there. You stay a little longer than you need to. You defend this turn. You gain a shield of 18% of max HP.'),
  ('Four Nails', 'Чотири цвяхи', 'Four Nails'),
  ('The fifth is for the picture. 4 hits of 50%. Leaves a Coin on the foe.', 'П''ятий для портрета. 4 удари по 50%. Лишає на ворогові Монету.', 'The fifth is for the picture. 4 hits of 50%. Leaves a Coin on the foe.'),
  ('Solid Oak', 'Масив дуба', 'Solid Oak'),
  ('They do not make them like this any more. You do. 180% damage. The foe misses its next attack. You gain a shield of 10% of max HP.', 'Таких більше не роблять. Крім вас. 180% шкоди. Ворог пропускає наступну атаку. Ви отримуєте щит у 10% макс. ОЗ.', 'They do not make them like this any more. You do. 180% damage. The foe misses its next attack. You gain a shield of 10% of max HP.'),
  ('Tear Loose', 'Вирватися', 'Tear Loose'),
  ('You are attached to your body. This is how you stop. You tear yourself out of your body and strike the foe for 40% of your attack, and for up to 160% more, the more health your body has lost. If you are out already, you only strike. It costs no turn.', 'Ви прив''язані до свого тіла. Ось так відв''язуються. Ви вириваєтеся з тіла і б''єте ворога на 40% вашої атаки, і ще до 160% зверху: що більше здоров''я втратило тіло, то сильніше. Якщо ви вже назовні, ви просто б''єте. Не забирає ходу.', 'You are attached to your body. This is how you stop. You tear yourself out of your body and strike the foe for 40% of your attack, and for up to 160% more, the more health your body has lost. If you are out already, you only strike. It costs no turn.'),
  ('The Crossing', 'Переправа', 'The Crossing'),
  ('It is not far. It only feels far on the way back. You blow out a candle, step out of your body and take the foe with you: it does not strike this turn, and you leave 2 Coins on it. You need two candles. It costs no turn.', 'Це недалеко. Далеко лише назад. Ви гасите свічку, виходите з тіла й забираєте ворога з собою: цього ходу він не б''є, а ви лишаєте на ньому 2 Монети. Потрібні дві свічки. Не забирає ходу.', 'It is not far. It only feels far on the way back. You blow out a candle, step out of your body and take the foe with you: it does not strike this turn, and you leave 2 Coins on it. You need two candles. It costs no turn.'),
  ('Revenant', 'Невпокій', 'Revenant'),
  ('Gets up again', 'Знову встає', 'Gets up again'),
  ('They have buried you three times. The third time you helped.', 'Вас ховали тричі. За третім разом ви помагали.', 'They have buried you three times. The third time you helped.'),
  ('Ferryman', 'Перевізник', 'Ferryman'),
  ('Takes everybody across', 'Перевозить усіх', 'Takes everybody across'),
  ('The boat leaves when it is full. It is nearly always full.', 'Човен відходить, коли повний. Повний він майже завжди.', 'The boat leaves when it is full. It is nearly always full.'),
  ('Digger', 'Копач', 'Digger'),
  ('You know every inch of the ground from below.', 'Ви знаєте кожну п''ядь землі. Знизу.', 'You know every inch of the ground from below.'),
  ('Bogbody', 'Болотяник', 'Bogbody'),
  ('The bog keeps things fresh. You are the proof.', 'Болото добре зберігає. Ви тому доказ.', 'The bog keeps things fresh. You are the proof.'),
  ('Patchwork', 'Клаптяник', 'Patchwork'),
  ('Most of you is yours. You have stopped checking which part.', 'Здебільшого ви це ви. Де саме, ви вже не перевіряєте.', 'Most of you is yours. You have stopped checking which part.'),
  ('Headless', 'Безголовий', 'Headless'),
  ('You left it somewhere. It will be where you last had it on.', 'Десь ви її лишили. Мабуть, там, де востаннє була на плечах.', 'You left it somewhere. It will be where you last had it on.'),
  ('Scarecrow', 'Опудало', 'Scarecrow'),
  ('You stand in a field and nobody comes. It is not what you wanted from death.', 'Ви стоїте в полі, і ніхто не йде. Не цього ви чекали від смерті.', 'You stand in a field and nobody comes. It is not what you wanted from death.'),
  ('Tollkeeper', 'Митник', 'Tollkeeper'),
  ('Two coins. No, those two were for getting in.', 'Дві монети. Ні, ті дві були за вхід.', 'Two coins. No, those two were for getting in.'),
  ('Riverman', 'Річковик', 'Riverman'),
  ('The river has no name. It answers to you.', 'Річка не має імені. Але на вас вона відгукується.', 'The river has no name. It answers to you.'),
  ('Mourner', 'Голосій', 'Mourner'),
  ('You cry at every funeral. You are usually the reason for it.', 'Ви плачете на кожному похороні. Здебільшого через вас його й улаштували.', 'You cry at every funeral. You are usually the reason for it.'),
  ('Candlemaker', 'Свічкар', 'Candlemaker'),
  ('Everybody has a candle somewhere. You made most of them. Some are short.', 'Десь горить свічка кожного. Більшість зробили ви. Деякі вийшли короткі.', 'Everybody has a candle somewhere. You made most of them. Some are short.'),
  ('Coffinmaker', 'Трунар', 'Coffinmaker'),
  ('You never have to ask people their size. It makes them nervous.', 'Ви ніколи не питаєте людей про розмір. Вони й так нервують.', 'You never have to ask people their size. It makes them nervous.'),
  ('Does Not Need the Oil', 'Обійдеться без олії', 'Does Not Need the Oil'),
  ('A Good Place to Lie Down', 'Гарне місце прилягти', 'A Good Place to Lie Down'),
  ('Nobody Is Counting', 'Ніхто не рахує', 'Nobody Is Counting'),
  ('Buried with It', 'Поховано разом', 'Buried with It'),
  ('Calluses', 'Мозолі', 'Calluses'),
  ('Knows What Is Under There', 'Знає, що там унизу', 'Knows What Is Under There'),
  ('Well Preserved', 'Добре збереглися', 'Well Preserved'),
  ('Drinks with the Roots', 'П''є разом із корінням', 'Drinks with the Roots'),
  ('Double Seam', 'Подвійний шов', 'Double Seam'),
  ('Two Left Hands', 'Дві ліві руки', 'Two Left Hands'),
  ('Cannot Be Told', 'Нічого не чує', 'Cannot Be Told'),
  ('A Lighter Rider', 'Легший вершник', 'A Lighter Rider'),
  ('Nothing to Hit', 'Нема по чому бити', 'Nothing to Hit'),
  ('Bad for Business', 'Шкодить торгівлі', 'Bad for Business'),
  ('Counts by Ear', 'Лічить на слух', 'Counts by Ear'),
  ('Bites Every Coin', 'Пробує на зуб', 'Bites Every Coin'),
  ('Wet to the Knees', 'Мокрі по коліна', 'Wet to the Knees'),
  ('Sleeps in the Boat', 'Спить у човні', 'Sleeps in the Boat'),
  ('Black Suits You', 'Вам личить чорне', 'Black Suits You'),
  ('Stays for the Meal', 'Лишається на поминки', 'Stays for the Meal'),
  ('Beeswax', 'Бджолиний віск', 'Beeswax'),
  ('Fingers That Do Not Burn', 'Пальці, що не горять', 'Fingers That Do Not Burn'),
  ('Measures Twice', 'Міряє двічі', 'Measures Twice'),
  ('Sawdust in the Beard', 'Тирса в бороді', 'Sawdust in the Beard'),
  ('Light Sleeper', 'Чутливо спить', 'Light Sleeper'),
  ('A spade three fields away is enough.', 'Досить лопати за три поля звідси.', 'A spade three fields away is enough.'),
  ('Heavy Sleeper', 'Міцно спить', 'Heavy Sleeper'),
  ('You wake up rested. The century is a different one.', 'Ви прокидаєтеся відпочилі. Століття вже інше.', 'You wake up rested. The century is a different one.'),
  ('Old Bones, New Habits', 'Старі кістки, нові звички', 'Old Bones, New Habits'),
  ('The left one clicks. You have begun to like it.', 'Ліва клацає. Вам уже подобається.', 'The left one clicks. You have begun to like it.'),
  ('Somebody Else''s Grave', 'Чужа могила', 'Somebody Else''s Grave'),
  ('The name on it is spelled right. It is not yours.', 'Ім''я написане правильно. Але не ваше.', 'The name on it is spelled right. It is not yours.'),
  ('Long Handle', 'Довгий держак', 'Long Handle'),
  ('Short Handle', 'Короткий держак', 'Short Handle'),
  ('Graves Dug', 'Викопані могили', 'Graves Dug'),
  ('One of them is a pond now. The family is very happy with it.', 'В одній тепер ставок. Родина дуже задоволена.', 'One of them is a pond now. The family is very happy with it.'),
  ('To the Bottom', 'До самого дна', 'To the Bottom'),
  ('Water at Four Feet', 'Вода на метрі', 'Water at Four Feet'),
  ('You dig on. It is only a colder kind of ground.', 'Ви копаєте далі. Це просто холодніша земля.', 'You dig on. It is only a colder kind of ground.'),
  ('And Then a Little Deeper', 'І ще трохи глибше', 'And Then a Little Deeper'),
  ('Something down there says good evening.', 'Щось там унизу каже «добрий вечір».', 'Something down there says good evening.'),
  ('Deep Water', 'Глибока вода', 'Deep Water'),
  ('Shallow Water', 'Мілка вода', 'Shallow Water'),
  ('Winters in the Peat', 'Зими в торфі', 'Winters in the Peat'),
  ('You remember the good ones. There was one.', 'Гарні ви пам''ятаєте. Була одна.', 'You remember the good ones. There was one.'),
  ('Still Warm in the Middle', 'Усередині ще тепло', 'Still Warm in the Middle'),
  ('Moss on the Eyes', 'Мох на очах', 'Moss on the Eyes'),
  ('It does not matter. You have seen most of it.', 'Байдуже. Майже все ви вже бачили.', 'It does not matter. You have seen most of it.'),
  ('The Bog Gives Back', 'Болото повертає', 'The Bog Gives Back'),
  ('Not everything. But it asked about you first.', 'Не все. Але спершу спитало про вас.', 'Not everything. But it asked about you first.'),
  ('Spare Parts', 'Запчастини', 'Spare Parts'),
  ('Waxed Thread', 'Вощена нитка', 'Waxed Thread'),
  ('Seams', 'Шви', 'Seams'),
  ('Somebody embroidered a flower on one. You pretend that you have not seen it.', 'На одному хтось вишив квітку. Ви вдаєте, що не бачили.', 'Somebody embroidered a flower on one. You pretend that you have not seen it.'),
  ('It Holds', 'Тримається', 'It Holds'),
  ('The Heart Is Borrowed', 'Серце позичене', 'The Heart Is Borrowed'),
  ('It beats faster near a certain house. You walk past quickly.', 'Біля однієї хати б''ється швидше. Ви минаєте її хутко.', 'It beats faster near a certain house. You walk past quickly.'),
  ('Whoever You Were', 'Ким би ви не були', 'Whoever You Were'),
  ('All of them say good morning.', 'Усі вони кажуть «доброго ранку».', 'All of them say good morning.'),
  ('Carried Under the Arm', 'Під пахвою', 'Carried Under the Arm'),
  ('Kept on a Shelf', 'На полиці', 'Kept on a Shelf'),
  ('Heads Tried On', 'Приміряні голови', 'Heads Tried On'),
  ('One nearly fitted. It would not stop talking.', 'Одна майже підійшла. Але не замовкала.', 'One nearly fitted. It would not stop talking.'),
  ('The Midnight Post', 'Опівнічна пошта', 'The Midnight Post'),
  ('The Horse Has Not Noticed', 'Кінь не помітив', 'The Horse Has Not Noticed'),
  ('You do not want to be the one to tell it.', 'Казати йому ви не хочете.', 'You do not want to be the one to tell it.'),
  ('Found It', 'Знайшлася', 'Found It'),
  ('It was with the other left boots.', 'Лежала поруч із лівими чобітьми.', 'It was with the other left boots.'),
  ('Full of Straw', 'Повне соломи', 'Full of Straw'),
  ('Full of Mice', 'Повне мишей', 'Full of Mice'),
  ('Quiet Harvests', 'Тихі жнива', 'Quiet Harvests'),
  ('Not one seed was lost. Not one reaper was found.', 'Не пропало жодне зернятко. Не знайшлося жодного женця.', 'Not one seed was lost. Not one reaper was found.'),
  ('Do Not Look Behind You', 'Не озирайтеся', 'Do Not Look Behind You'),
  ('The Coat Is Older', 'Пальто старше', 'The Coat Is Older'),
  ('It had an owner before you. It misses them.', 'До вас у нього був хазяїн. Воно сумує.', 'It had an owner before you. It misses them.'),
  ('An Empty Field', 'Порожнє поле', 'An Empty Field'),
  ('The pole is still there. You are not on it.', 'Жердина на місці. А вас на ній немає.', 'The pole is still there. You are not on it.'),
  ('Two for the Eyes', 'Дві на очі', 'Two for the Eyes'),
  ('It is the custom. You did not make it up. You only collect.', 'Такий звичай. Не ви його вигадали. Ви лише збираєте.', 'It is the custom. You did not make it up. You only collect.'),
  ('One under the Tongue', 'Одна під язик', 'One under the Tongue'),
  ('It makes them quiet on the way over.', 'Дорогою вони тоді мовчать.', 'It makes them quiet on the way over.'),
  ('Return Tickets', 'Квитки назад', 'Return Tickets'),
  ('You sell them. Nobody has asked for the money back.', 'Ви їх продаєте. Грошей назад ще ніхто не просив.', 'You sell them. Nobody has asked for the money back.'),
  ('A Hole in the Boat', 'Діра в човні', 'A Hole in the Boat'),
  ('You stand on it. It has been years.', 'Ви на ній стоїте. Уже котрий рік.', 'You stand on it. It has been years.'),
  ('Big Purse', 'Великий гаманець', 'Big Purse'),
  ('Small Print', 'Дрібний шрифт', 'Small Print'),
  ('Tolls Taken', 'Зібране мито', 'Tolls Taken'),
  ('Nobody knows where the money goes. You do not know either.', 'Ніхто не знає, куди йдуть гроші. Ви теж.', 'Nobody knows where the money goes. You do not know either.'),
  ('No Exceptions', 'Без винятків', 'No Exceptions'),
  ('A King Once Paid Double', 'Один король заплатив удвічі', 'A King Once Paid Double'),
  ('He wanted to come back. You said that you would ask.', 'Хотів назад. Ви обіцяли спитати.', 'He wanted to come back. You said that you would ask.'),
  ('The Last Coin in the World', 'Остання монета на світі', 'The Last Coin in the World'),
  ('You have it. It is not for sale.', 'Вона у вас. Не продається.', 'You have it. It is not for sale.'),
  ('Slow Current', 'Повільна течія', 'Slow Current'),
  ('Fast Current', 'Швидка течія', 'Fast Current'),
  ('Crossings', 'Переправи', 'Crossings'),
  ('You have never seen the same passenger twice. It is in the rules.', 'Двічі ту саму людину ви ще не везли. Так у правилах.', 'You have never seen the same passenger twice. It is in the rules.'),
  ('Both Banks at Once', 'Обидва береги водночас', 'Both Banks at Once'),
  ('It Flows Uphill at Night', 'Уночі тече вгору', 'It Flows Uphill at Night'),
  ('You have decided not to mention it.', 'Ви вирішили про це не казати.', 'You have decided not to mention it.'),
  ('The Sea at the End', 'Наприкінці море', 'The Sea at the End'),
  ('Nobody has asked what is there. You would have told them.', 'Ніхто не питав, що там. А ви б сказали.', 'Nobody has asked what is there. You would have told them.'),
  ('Real Tears', 'Справжні сльози', 'Real Tears'),
  ('Paid Tears', 'Платні сльози', 'Paid Tears'),
  ('Names You Remember', 'Імена, які ви пам''ятаєте', 'Names You Remember'),
  ('You say one of them every night. There are enough.', 'Щоночі ви кажете одне. Вистачить надовго.', 'You say one of them every night. There are enough.'),
  ('The Longest Goodbye', 'Найдовше прощання', 'The Longest Goodbye'),
  ('A Chair Left Empty', 'Порожній стілець', 'A Chair Left Empty'),
  ('Nobody sits on it. Somebody does.', 'Ніхто на ньому не сидить. Хтось таки сидить.', 'Nobody sits on it. Somebody does.'),
  ('Who Cries for the Mourner', 'Хто плаче за голосієм', 'Who Cries for the Mourner'),
  ('You had hoped that nobody would ask.', 'Ви сподівалися, що ніхто не спитає.', 'You had hoped that nobody would ask.'),
  ('One More in the Pocket', 'Ще одна в кишені', 'One More in the Pocket'),
  ('A Longer Wick', 'Довший ґніт', 'A Longer Wick'),
  ('Candles Poured', 'Вилиті свічки', 'Candles Poured'),
  ('One is taller than you. It is for somebody nice.', 'Одна вища за вас. Вона для когось приємного.', 'One is taller than you. It is for somebody nice.'),
  ('Lit from Below', 'Світло знизу', 'Lit from Below'),
  ('The Draught Under the Door', 'Протяг з-під дверей', 'The Draught Under the Door'),
  ('That is how it happens, mostly.', 'Найчастіше так воно й стається.', 'That is how it happens, mostly.'),
  ('Yours Is Over There', 'Ваша он там', 'Yours Is Over There'),
  ('You have never looked. It is the only rule you made.', 'Ви ще не дивилися. Це єдине правило, яке ви вигадали.', 'You have never looked. It is the only rule you made.'),
  ('Lined with Velvet', 'Оббита оксамитом', 'Lined with Velvet'),
  ('Lined with Lead', 'Оббита свинцем', 'Lined with Lead'),
  ('Boxes Sold', 'Продані скрині', 'Boxes Sold'),
  ('No complaints. You are proud of that every time.', 'Жодної скарги. Щоразу приємно.', 'No complaints. You are proud of that every time.'),
  ('Built to Last', 'На віки', 'Built to Last'),
  ('One Was Returned', 'Одну повернули', 'One Was Returned'),
  ('It was too small. You have made him sit since then.', 'Була замала. Відтоді він у вас сидить.', 'It was too small. You have made him sit since then.'),
  ('Room for Two', 'Місця на двох', 'Room for Two'),
  ('It was meant kindly.', 'Це було від щирого серця.', 'It was meant kindly.'),
  ('Nobody Home', 'Нікого немає', 'Nobody Home'),
  ('You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'Ви б''єте у відповідь на 60% вашої атаки, і здіймається щит у 6% здоров''я.', 'You strike back for 60% of your attack, and a shield worth 6% of your health goes up.'),
  ('The blow lands on somebody who is not there.', 'Удар влучає в того, кого там немає.', 'The blow lands on somebody who is not there.'),
  ('Already Been There', 'Уже там бували', 'Already Been There'),
  ('The blow is halved, the foe is left Chilled and you recover 5% of your health.', 'Удар удвічі слабший, ворог лишається у стані «Обмороження», а ви відновлюєте 5% здоров''я.', 'The blow is halved, the foe is left Chilled and you recover 5% of your health.'),
  ('A Deathless has seen that one before, from both sides.', 'Безсмертні таке вже бачили, і з того боку теж.', 'A Deathless has seen that one before, from both sides.'),
  ('The Wrong Name', 'Не те ім''я', 'The Wrong Name'),
  ('Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров''я й відновлюєте 10% мани.', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.'),
  ('The list says somebody else. It happens.', 'У списку хтось інший. Буває.', 'The list says somebody else. It happens.'),
  ('Knocking from the Inside', 'Стукати зсередини', 'Knocking from the Inside'),
  ('Revenant only. More attack.', 'Лише для Невпокоя. Більше атаки.', 'Revenant only. More attack.'),
  ('The Other Oar', 'Друге весло', 'The Other Oar'),
  ('Ferryman only. Stronger skills.', 'Лише для Перевізника. Сильніші вміння.', 'Ferryman only. Stronger skills.'),
  ('Study: Does Not Need the Oil', 'Вивчення: Обійдеться без олії', 'Study: Does Not Need the Oil'),
  ('The bonuses of the Does Not Need the Oil mastery grow while you wear it.', 'Бонуси майстерності «Обійдеться без олії» зростають, поки ви її носите.', 'The bonuses of the Does Not Need the Oil mastery grow while you wear it.'),
  ('Study: A Good Place to Lie Down', 'Вивчення: Гарне місце прилягти', 'Study: A Good Place to Lie Down'),
  ('The bonuses of the A Good Place to Lie Down mastery grow while you wear it.', 'Бонуси майстерності «Гарне місце прилягти» зростають, поки ви її носите.', 'The bonuses of the A Good Place to Lie Down mastery grow while you wear it.'),
  ('Study: Nobody Is Counting', 'Вивчення: Ніхто не рахує', 'Study: Nobody Is Counting'),
  ('The bonuses of the Nobody Is Counting mastery grow while you wear it.', 'Бонуси майстерності «Ніхто не рахує» зростають, поки ви її носите.', 'The bonuses of the Nobody Is Counting mastery grow while you wear it.'),
  ('Study: Buried with It', 'Вивчення: Поховано разом', 'Study: Buried with It'),
  ('The bonuses of the Buried with It mastery grow while you wear it.', 'Бонуси майстерності «Поховано разом» зростають, поки ви її носите.', 'The bonuses of the Buried with It mastery grow while you wear it.'),
  ('Digs It Up Again', 'Знову викопує', 'Digs It Up Again'),
  ('Barks at Nothing', 'Гавкає в порожнечу', 'Barks at Nothing'),
  ('It Was Not Nothing', 'Там не порожньо', 'It Was Not Nothing'),
  ('Lies on the Grave', 'Лежить на могилі', 'Lies on the Grave'),
  ('Three Heads Would Help', 'Три голови не завадили б', 'Three Heads Would Help'),
  ('Waits until You Get Up', 'Чекає, поки ви встанете', 'Waits until You Get Up'),
  ('Skill, every 5 turns: waits, wags and heals you for 10%.', 'Уміння, кожні 5 ходів: чекає, виляє хвостом і зцілює вас на 10%.', 'Skill, every 5 turns: waits, wags and heals you for 10%.'),
  ('Good, and Dead, and Good', 'Хороше, і мертве, і хороше', 'Good, and Dead, and Good'),
  ('Smells the Water', 'Чує воду', 'Smells the Water'),
  ('Sits in the Bow', 'Сидить на носі', 'Sits in the Bow'),
  ('Shakes Itself Dry', 'Обтрушується', 'Shakes Itself Dry'),
  ('Checks the Tickets', 'Перевіряє квитки', 'Checks the Tickets'),
  ('Will Not Leave the Boat', 'Не лишає човна', 'Will Not Leave the Boat'),
  ('Fetches the Oar', 'Приносить весло', 'Fetches the Oar'),
  ('Skill, every 5 turns: brings the oar at full speed for 200% damage.', 'Уміння, кожні 5 ходів: приносить весло з розгону на 200% шкоди.', 'Skill, every 5 turns: brings the oar at full speed for 200% damage.'),
  ('Has Been Across and Back', 'Бувало там і назад', 'Has Been Across and Back'),
  ('Graveyard Dog', 'Цвинтарний Пес', 'Graveyard Dog'),
  ('It belongs to nobody who is alive. It is very well fed. You have decided not to think about that.', 'Живих хазяїв у нього немає. Пес дуже вгодований. Ви вирішили про це не думати.', 'It belongs to nobody who is alive. It is very well fed. You have decided not to think about that.'),
  ('The gravedigger''s hut', 'Хатина гробаря', 'The gravedigger''s hut'),
  ('A hut behind the last wall. The door is low, so that everybody who comes in has to bow. Tolliver finds it funny.', 'Хатина за останнім муром. Двері низькі, тож кожен, хто заходить, кланяється. Толліверові смішно.', 'A hut behind the last wall. The door is low, so that everybody who comes in has to bow. Tolliver finds it funny.'),
  ('Grave Spade', 'Заступ', 'Grave Spade'),
  ('Two-handed: a gravedigger''s spade with a good edge on it. It hits with your Vitality and half of your Strength. +2% critical chance, and one blow in twenty stuns. Reach 2.', 'Дворучна: лопата гробаря з добрим вістрям. Б''є вашою Живучістю й половиною Сили. +2% до шансу критичного удару, а кожен двадцятий удар оглушує. Досяжність 2.', 'Two-handed: a gravedigger''s spade with a good edge on it. It hits with your Vitality and half of your Strength. +2% critical chance, and one blow in twenty stuns. Reach 2.'),
  ('Grave spades', 'Заступи', 'Grave spades'),
  ('Grave spades. The Weaponsmith does not know who asked for them.', 'Заступи. Зброяр не знає, хто їх замовив.', 'Grave spades. The Weaponsmith does not know who asked for them.'),
  ('Garden Spade', 'Садовий заступ', 'Garden Spade'),
  ('Village Spade', 'Сільський заступ', 'Village Spade'),
  ('Churchyard Spade', 'Цвинтарний заступ', 'Churchyard Spade'),
  ('Plague Spade', 'Чумний заступ', 'Plague Spade'),
  ('Barrow Spade', 'Курганний заступ', 'Barrow Spade'),
  ('Bone-Handled Spade', 'Кістяний заступ', 'Bone-Handled Spade'),
  ('Black Iron Spade', 'Чорний заступ', 'Black Iron Spade'),
  ('Moonless Spade', 'Безмісячний заступ', 'Moonless Spade'),
  ('Royal Crypt Spade', 'Королівський заступ', 'Royal Crypt Spade'),
  ('Last Spade', 'Останній заступ', 'Last Spade'),
  ('It fits everybody. That is what it is for.', 'Він пасує всім. На те він і є.', 'It fits everybody. That is what it is for.'),
  ('Linen Shroud', 'Лляний саван', 'Linen Shroud'),
  ('Homespun Shroud', 'Домотканий саван', 'Homespun Shroud'),
  ('Muddy Shroud', 'Болотяний саван', 'Muddy Shroud'),
  ('Hemmed Shroud', 'Підрублений саван', 'Hemmed Shroud'),
  ('Waxed Shroud', 'Вощений саван', 'Waxed Shroud'),
  ('Pilgrim Shroud', 'Паломницький саван', 'Pilgrim Shroud'),
  ('Silken Shroud', 'Шовковий саван', 'Silken Shroud'),
  ('Moth-Grey Shroud', 'Сірий саван', 'Moth-Grey Shroud'),
  ('Queen''s Shroud', 'Королевин саван', 'Queen''s Shroud'),
  ('Empty Shroud', 'Порожній саван', 'Empty Shroud'),
  ('Borrowed Spade', 'Позичений заступ', 'Borrowed Spade'),
  ('It was leaning against a stone. The stone has your birthday on it.', 'Стояв, прихилений до каменя. На камені ваш день народження.', 'It was leaning against a stone. The stone has your birthday on it.'),
  ('Grandmother''s Garden Spade', 'Бабусина садова лопата', 'Grandmother''s Garden Spade'),
  ('The roses were always the best in the street. Nobody asked.', 'Троянди були найкращі на вулиці. Ніхто не питав чому.', 'The roses were always the best in the street. Nobody asked.'),
  ('Half Past the Funeral', 'Пів на похорон', 'Half Past the Funeral'),
  ('The last owner was late once. He was not late a second time.', 'Попередній власник якось запізнився. Удруге він не запізнився.', 'The last owner was late once. He was not late a second time.'),
  ('Turnip Lifter', 'Викопувач ріпи', 'Turnip Lifter'),
  ('It says so on the handle. The turnips had buttons.', 'Так написано на держаку. Ріпа була з ґудзиками.', 'It says so on the handle. The turnips had buttons.'),
  ('One for the King', 'Одна для короля', 'One for the King'),
  ('He was buried with it. He did not dig himself out with it.', 'Його з нею поховали. Викопувався він не нею.', 'He was buried with it. He did not dig himself out with it.'),
  ('Wet Clay', 'Мокра глина', 'Wet Clay'),
  ('It never comes off. After a while you stop trying.', 'Вона не відмивається. Згодом ви перестаєте пробувати.', 'It never comes off. After a while you stop trying.'),
  ('What the Monks Planted', 'Що садили ченці', 'What the Monks Planted'),
  ('It did come up. That was the trouble.', 'І воно зійшло. Отоді й почалося.', 'It did come up. That was the trouble.'),
  ('Short Work', 'Недовга робота', 'Short Work'),
  ('The blade is short. The conversations are shorter.', 'Лезо коротке. Розмови ще коротші.', 'The blade is short. The conversations are shorter.'),
  ('The Legion''s Only Spade', 'Єдина лопата легіону', 'The Legion''s Only Spade'),
  ('Six thousand men and one spade. It has a lot to tell.', 'Шість тисяч людей і одна лопата. Їй є що розповісти.', 'Six thousand men and one spade. It has a lot to tell.'),
  ('Down to the Sea', 'До самого моря', 'Down to the Sea'),
  ('Somebody started in the mountains. He got there.', 'Хтось почав у горах. І таки докопав.', 'Somebody started in the mountains. He got there.'),
  ('Warm on One Side', 'З одного боку тепла', 'Warm on One Side'),
  ('It is not the side in the sun.', 'І це не той бік, що на сонці.', 'It is not the side in the sun.'),
  ('Frozen Ground', 'Мерзла земля', 'Frozen Ground'),
  ('You have to wait for spring, they said. You did not wait.', 'Треба чекати весни, казали вам. Ви не чекали.', 'You have to wait for spring, they said. You did not wait.'),
  ('Room for One More', 'Іще на одного', 'Room for One More'),
  ('There always is. You have looked.', 'Завжди знайдеться. Ви перевіряли.', 'There always is. You have looked.'),
  ('Your Stone', 'Ваш камінь', 'Your Stone'),
  ('It is finished except for one date. The mason has stopped asking.', 'Бракує лише однієї дати. Каменяр перестав питати.', 'It is finished except for one date. The mason has stopped asking.'),
  ('Somebody has put flowers here. The card says your name.', 'Хтось поклав сюди квіти. На картці ваше ім''я.', 'Somebody has put flowers here. The card says your name.'),
  ('The End of the Path', 'Кінець стежки', 'The End of the Path'),
  ('The footprints lead away from the grave. Then they stop.', 'Сліди ведуть від могили. А тоді уриваються.', 'The footprints lead away from the grave. Then they stop.'),
  ('Unmarked Grave', 'Безіменна могила', 'Unmarked Grave')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
