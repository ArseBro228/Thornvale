-- v0.35.0 "The Mimic": the ninth class, the first of ten new ones.
--   Echoes    a special move of a monster, learned by living through it and winning. 20 moves of the common monsters and 60
--             great Echoes, one from the last guardian of every dungeon. They are skills (scope 'echo') with slots of their own.
--   clash     an Echo used on the turn its foe is about to use the same move: the move fails, the foe loses its strike.
--   Ravener   Hunger grows every turn, the next Echo eats it all. Wears hides, the traits of beaten monsters.
--   Doppelganger   Likeness grows every turn; at full, the next Echo is a perfect copy and clashes with anything.
-- New keys in skills.fx that any later class may use:
--   echo: move, of: monster (who teaches it), borrow: x, pierce: 1, seal: turns, mark: [part, turns], counter: part, hold: 1,
--   rewind: turns, feed: n, cleanse: 1
-- New keys on the fight: m_state.cl (turn of a clash), clx (that strike is spent), seal (no moves up to this turn),
--   mk {p, u} (takes p more damage up to turn u), lm / lmt (last special move and its turn), sn (moves seen so far);
--   h_state.ctr {p, t, n} (blows to pay back).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/mimic.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A ninth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''bard''::text%' and pg_get_constraintdef(oid) not like '%''mimic''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''bard''::text', '''bard''::text, ''mimic''::text'));
  end loop;
end $$;
alter table public.skills drop constraint if exists skills_scope_check;
alter table public.skills add constraint skills_scope_check check (scope in ('universal', 'class', 'subclass', 'classless', 'wanderer', 'role', 'echo'));

-- What a Ravener can wear: one for every trait a monster can have.
create table if not exists public.hides (
  trait text primary key references public.monster_traits (id) on delete cascade,
  sort int not null, effects jsonb not null, flavor text not null
);
alter table public.hides enable row level security;
drop policy if exists "hides are public" on public.hides;
create policy "hides are public" on public.hides for select using (true);
grant select on public.hides to anon, authenticated;
create table if not exists public.character_hides (
  character_id uuid not null references public.characters (id) on delete cascade,
  trait text not null references public.hides (trait) on delete cascade,
  worn boolean not null default false,
  primary key (character_id, trait)
);
alter table public.character_hides enable row level security;   -- read through get_my_state only
revoke all on public.character_hides from anon, authenticated;
do $$ begin
  drop trigger if exists content_note_ins on public.hides;
  drop trigger if exists content_note_upd on public.hides;
  drop trigger if exists content_note_del on public.hides;
  drop trigger if exists content_note_trunc on public.hides;
  create trigger content_note_ins after insert on public.hides referencing new table as n for each statement execute function public.content_note_ins();
  create trigger content_note_upd after update on public.hides referencing old table as o new table as n for each statement execute function public.content_note_upd();
  create trigger content_note_del after delete on public.hides referencing old table as o for each statement execute function public.content_note_del();
  create trigger content_note_trunc after truncate on public.hides for each statement execute function public.content_note_trunc();
  insert into public.content_changes (name) values ('hides');
end $$;
drop trigger if exists zz_perk_bonus_forget on public.character_hides;
create trigger zz_perk_bonus_forget after insert or delete or update on public.character_hides for each statement execute function public.perk_bonus_forget();

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('ravener', 'mimic', 'Ravener', 'Devourer', 'You eat what you beat. Hunger grows every turn and with every special move you see, and your next Echo eats all of it: harder hits, and health back. You can also wear hides, the traits of monsters you have beaten.', '{"dmg_pct":0.08,"hp_pct":0.04}', 17),
('doppelganger', 'mimic', 'Doppelganger', 'Copy', 'You become the one you fight. Likeness grows every turn and with every special move you see, and makes its blows softer. At full Likeness your next Echo is a perfect copy: harder, and it clashes with any special move. In the ring you repeat a rival''s last skill.', '{"dmg_pct":0.04,"dodge":0.04,"tenacity":0.1}', 18)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('stonehide', 'mimic', 'Stonehide', 'You wear the hides of things that do not move. Shields, answered blows, and a body it hurts to hit.', 1, 'ravener'),
('wyrmblood', 'mimic', 'Wyrmblood', 'Something old and hot woke up in your blood. Fire that keeps burning after you are done.', 2, 'ravener'),
('packlord', 'mimic', 'Packlord', 'You learned to howl, and something howled back. Wolves that hunt at your side.', 3, 'ravener'),
('gorger', 'mimic', 'Gorger', 'There is always room. Every blow feeds you, and a wounded foe is only a late dinner.', 4, 'ravener'),
('broodmother', 'mimic', 'Broodmother', 'You carried them a long way. Venomous young that crawl ahead of you, and burst when they must.', 5, 'ravener'),
('copycat', 'mimic', 'Copycat', 'You do what they did, again and again, and a little better each time. Your Echoes come back sooner.', 1, 'doppelganger'),
('facestealer', 'mimic', 'Facestealer', 'Piece by piece you take who they are, until there is not enough left to hit you with.', 2, 'doppelganger'),
('understudy', 'mimic', 'Understudy', 'You know everyone''s part. When somebody in your party falters, you are already standing there.', 3, 'doppelganger'),
('nullblade', 'mimic', 'Nullblade', 'No face, no name, no sound. Cuts that armor does not notice, and silence where the special move should be.', 4, 'doppelganger'),
('echoer', 'mimic', 'Echoer', 'Everything you do happens again, a little later and a little quieter. The foe has to live through it more than once.', 5, 'doppelganger')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (138)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('whipcrack', 'mimic', 'Whipcrack', 'The chain goes out straight and comes back bent. 160% damage.', 1, 4, 1, 'class', null, 'physical', 12, 0, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('shed_skin', 'mimic', 'Shed Skin', 'You leave the torn one on the ground. You heal 15% of max HP. You gain a shield of 10% of max HP.', 5, 5, 5, 'class', null, 'support', 15, 197, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.1, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('chain_pull', 'mimic', 'Chain Pull', 'It comes closer than it wanted to. 150% damage. The foe hits 20% softer for 2 turns.', 10, 6, 10, 'class', null, 'physical', 22, 597, false, 1.5, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('mocking_blows', 'mimic', 'Mocking Blows', 'You hit it the way it hit you. 3 hits of 65%. +1 Hunger or Likeness.', 15, 5, 15, 'class', null, 'physical', 26, 1142, false, 0.65, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"feed":1}'),
('borrowed_strength', 'mimic', 'Borrowed Strength', 'It was using it badly anyway. You recover 10% of mana. You hit 25% harder for 3 turns.', 22, 7, 22, 'class', null, 'support', 30, 2108, false, 0, 1, false, false, 0, 0.1, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.25, 3, null, '{}'),
('every_tooth', 'mimic', 'Every Tooth', 'None of them are yours. 6 hits of 62%.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 0.62, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('second_skin', 'mimic', 'Second Skin', 'The one underneath is harder. You gain a shield of 35% of max HP. You get +15% to every resistance for 3 turns.', 38, 9, 38, 'class', null, 'support', 55, 5055, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 2, 'physical', null, false, 'ward', 0.15, 3, null, '{}'),
('chain_coil', 'mimic', 'Chain Coil', 'Three turns around, and then you lean back. 270% damage. The foe misses its next attack.', 45, 7, 47, 'class', null, 'physical', 65, 7000, false, 2.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('everything_you_taught_me', 'mimic', 'Everything You Taught Me', 'You list it, blow by blow. 360% damage. Your Echoes are ready 2 turns sooner.', 55, 9, 48, 'class', null, 'physical', 60, 10500, false, 3.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"rewind":2}'),
('the_shape_that_ate_them_all', 'mimic', 'The Shape That Ate Them All', 'You let all of them out at once. 4 hits of 155%. You drain 35% of the damage as HP.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 1.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('bite_down', 'mimic', 'Bite Down', 'You stopped being polite about it. 170% damage. You drain 30% of the damage as HP.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 1, 'physical', null, false, null, 0, 0, 'ravener', '{}'),
('monstrous_growth', 'mimic', 'Monstrous Growth', 'Something under your skin turns over. You gain a shield of 15% of max HP. You hit 20% harder for 3 turns.', 13, 6, 73, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'physical', null, false, 'atk', 0.2, 3, 'ravener', '{}'),
('rend_and_swallow', 'mimic', 'Rend and Swallow', 'You do not chew. 130% damage. Then 35% more every turn for 3 turns. +2 Hunger.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'ravener', '{"feed":2}'),
('open_the_jaws', 'mimic', 'Open the Jaws', 'Wider. Wider than that. 200% damage. 340% on a foe under 35% HP. You drain 20% of the damage as HP.', 19, 8, 79, 'role', null, 'physical', 26, 1668, false, 2, 1, false, false, 0, 0, 0, 0, 0.35, 3.4, 0, 0, false, 0.2, 0, 1, 'physical', null, false, null, 0, 0, 'ravener', '{}'),
('borrowed_face', 'mimic', 'Borrowed Face', 'You look at it until you are it. Uses the special move the foe is about to make, or the last one it made, as an Echo of your own, 15% stronger. If there is nothing to copy, it hits for 160%. In the ring it repeats your rival''s last attack skill at 90%.', 10, 6, 70, 'role', null, 'physical', 20, 597, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'doppelganger', '{"borrow":1.15}'),
('stolen_voice', 'mimic', 'Stolen Voice', 'It opens its mouth. Nothing. 130% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'doppelganger', '{"seal":2}'),
('mirror_skin', 'mimic', 'Mirror Skin', 'It can see itself in you, and does not like it. You gain a shield of 20% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'arcane', null, false, null, 0, 0, 'doppelganger', '{"counter":0.7}'),
('wrong_reflection', 'mimic', 'Wrong Reflection', 'It blinks. You do not. 170% arcane damage. The foe misses its next attack.', 19, 8, 79, 'role', null, 'physical', 26, 1668, false, 1.7, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'doppelganger', '{}'),
('set_like_stone', null, 'Set Like Stone', 'You stop moving. It takes them a while to notice. You gain a shield of 30% of max HP. You get +10% to every resistance for 3 turns. +1 Hunger.', 20, 5, 120, 'subclass', 'stonehide', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'physical', null, false, 'ward', 0.1, 3, null, '{"feed":1}'),
('borrowed_shell', null, 'Borrowed Shell', 'The last owner was not using it any more. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.', 26, 6, 126, 'subclass', 'stonehide', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.25, 1, 'physical', null, false, null, 0, 0, null, '{"counter":1}'),
('shoulder_of_the_mountain', null, 'Shoulder of the Mountain', 'It leaned on you. You leaned back. 240% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'stonehide', 'physical', 46, 4034, false, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('nothing_gets_in', null, 'Nothing Gets In', 'You close. Then you fall on it. 320% damage. The foe hits 25% softer for 3 turns. You gain a shield of 30% of max HP.', 40, 9, 140, 'subclass', 'stonehide', 'physical', 65, 5488, true, 3.2, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0.3, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('ember_throat', null, 'Ember Throat', 'You clear your throat. The grass catches. 130% fire damage. Then 45% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'wyrmblood', 'physical', 22, 1810, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('scales_down', null, 'Scales Down', 'You feel them turn, one row after another. You gain a shield of 15% of max HP. You hit 25% harder for 3 turns. +1 Hunger.', 26, 6, 126, 'subclass', 'wyrmblood', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'fire', null, false, 'atk', 0.25, 3, null, '{"feed":1}'),
('breath_of_the_old_one', null, 'Breath of the Old One', 'It has been waiting in there since before there were doors. 3 hits of 95% fire.', 33, 7, 133, 'subclass', 'wyrmblood', 'physical', 46, 4034, false, 0.95, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('burn_the_sky', null, 'Burn the Sky', 'For a while there is no night. 300% fire damage. Then 60% more every turn for 4 turns.', 40, 9, 140, 'subclass', 'wyrmblood', 'physical', 65, 5488, true, 3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 4, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{}'),
('call_the_runt', null, 'Call the Runt', 'Small, and very sure of itself. The Runt fights for you: 55% of your attack every turn for 5 turns.', 20, 5, 120, 'subclass', 'packlord', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.55, 5, false, 0, 0, 1, 'physical', 'The Runt', false, null, 0, 0, null, '{}'),
('hunt_together', null, 'Hunt Together', 'You go left. Nobody has to say it. 2 hits of 105%. +1 Hunger.', 26, 6, 126, 'subclass', 'packlord', 'physical', 34, 2755, false, 1.05, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"feed":1}'),
('the_grey_sisters', null, 'The Grey Sisters', 'They were here first. They let you lead. Grey Sisters fight for you: 95% of your attack every turn for 5 turns.', 33, 7, 133, 'subclass', 'packlord', 'support', 46, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.95, 5, false, 0, 0, 1, 'physical', 'Grey Sisters', false, null, 0, 0, null, '{}'),
('the_whole_pack', null, 'The Whole Pack', 'You counted nine. There are more. 4 hits of 60%. Howling Pack fights for you: 100% of your attack every turn for 5 turns.', 40, 9, 140, 'subclass', 'packlord', 'physical', 65, 5488, true, 0.6, 4, false, false, 0, 0, 0, 0, 0, 0, 1, 5, false, 0, 0, 2, 'physical', 'Howling Pack', false, null, 0, 0, null, '{}'),
('second_helping', null, 'Second Helping', 'You did not ask. 150% damage. You drain 40% of the damage as HP. +1 Hunger.', 20, 5, 120, 'subclass', 'gorger', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.4, 0, 1, 'physical', null, false, null, 0, 0, null, '{"feed":1}'),
('chew_slowly', null, 'Chew Slowly', 'It is better for you. It is worse for it. 90% damage. Then 55% more every turn for 4 turns. You heal 10% of max HP.', 26, 6, 126, 'subclass', 'gorger', 'physical', 34, 2755, false, 0.9, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0.55, 4, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('unhinge', null, 'Unhinge', 'There is a click, and then there is room. 240% damage. You drain 50% of the damage as HP.', 33, 7, 133, 'subclass', 'gorger', 'physical', 46, 4034, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('lick_the_plate', null, 'Lick the Plate', 'Waste is a sin. 290% damage. 480% on a foe under 40% HP. You drain 40% of the damage as HP.', 40, 9, 140, 'subclass', 'gorger', 'physical', 65, 5488, true, 2.9, 1, false, false, 0, 0, 0, 0, 0.4, 4.8, 0, 0, false, 0.4, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('lay_the_clutch', null, 'Lay the Clutch', 'Warm, and already moving. Hatchlings fight for you: 55% of your attack as poison every turn for 5 turns.', 20, 5, 120, 'subclass', 'broodmother', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.55, 5, false, 0, 0, 1, 'poison', 'Hatchlings', false, null, 0, 0, null, '{}'),
('milk_of_the_mother', null, 'Milk of the Mother', 'It is not milk. They do not mind. You heal 18% of max HP. You hit 15% harder for 3 turns.', 26, 6, 126, 'subclass', 'broodmother', 'support', 34, 2755, false, 0, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, 'atk', 0.15, 3, null, '{}'),
('hatching_day', null, 'Hatching Day', 'All of them, all at once. 200% poison damage. +80% if a creature you called is with you; it is used up. +1 Hunger.', 33, 7, 133, 'subclass', 'broodmother', 'physical', 46, 4034, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"detonate":0.8,"feed":1}'),
('they_were_hungry', null, 'They Were Hungry', 'You only had to point. 220% poison damage. Grown Brood fights for you: 105% of your attack as poison every turn for 5 turns.', 40, 9, 140, 'subclass', 'broodmother', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 1.05, 5, false, 0, 0, 2, 'poison', 'Grown Brood', false, null, 0, 0, null, '{}'),
('do_that_again', null, 'Do That Again', 'You were watching the hands. 140% arcane damage. Your Echoes are ready 1 turn sooner.', 20, 5, 120, 'subclass', 'copycat', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"rewind":1}'),
('quick_study', null, 'Quick Study', 'You have it. No, wait. Now you have it. You get +15% critical hit chance for 3 turns. Your Echoes are ready 2 turns sooner. +1 Likeness.', 26, 6, 126, 'subclass', 'copycat', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.15, 3, null, '{"rewind":2,"feed":1}'),
('same_but_better', null, 'Same But Better', 'You fixed the part with the elbow. 4 hits of 65%. +2 Likeness.', 33, 7, 133, 'subclass', 'copycat', 'physical', 46, 4034, false, 0.65, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"feed":2}'),
('i_was_here_first', null, 'I Was Here First', 'You say it with such confidence. 340% arcane damage. Your Echoes are ready 3 turns sooner.', 40, 9, 140, 'subclass', 'copycat', 'physical', 65, 5488, true, 3.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"rewind":3}'),
('take_the_smile', null, 'Take the Smile', 'It looks better on you. 140% arcane damage. The foe hits 25% softer for 3 turns.', 20, 5, 120, 'subclass', 'facestealer', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('wear_it_well', null, 'Wear It Well', 'A little tight around the eyes. You gain a shield of 20% of max HP. You hit 20% harder for 3 turns. +1 Likeness.', 26, 6, 126, 'subclass', 'facestealer', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'arcane', null, false, 'atk', 0.2, 3, null, '{"feed":1}'),
('take_the_name', null, 'Take the Name', 'Somebody calls it. You turn around. 230% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 33, 7, 133, 'subclass', 'facestealer', 'physical', 46, 4034, false, 2.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"seal":2}'),
('nobody_left_inside', null, 'Nobody Left Inside', 'You knock, to be sure. 280% arcane damage. 440% on a foe under 35% HP. The foe hits 30% softer for 2 turns.', 40, 9, 140, 'subclass', 'facestealer', 'physical', 65, 5488, true, 2.8, 1, false, false, 0, 0, 0.3, 2, 0.35, 4.4, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('stand_in', null, 'Stand In', 'Same coat, same walk. Nobody notices. You and your party gain a shield of 18% of max HP.', 20, 5, 120, 'subclass', 'understudy', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.18, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('whispered_line', null, 'Whispered Line', 'From the side, without moving your lips. You and your party recover 10% of mana. You and your party hit 15% harder for 3 turns.', 26, 6, 126, 'subclass', 'understudy', 'support', 34, 2755, false, 0, 1, false, false, 0, 0.1, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, 'atk', 0.15, 3, null, '{}'),
('take_their_place', null, 'Take Their Place', 'You step in where the gap was. 180% arcane damage. You and your party heal 18% of max HP.', 33, 7, 133, 'subclass', 'understudy', 'physical', 46, 4034, false, 1.8, 1, false, false, 0.18, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('the_curtain_stays_up', null, 'The Curtain Stays Up', 'As long as one of you can stand, it is still the first act. You and your party heal 22% of max HP. You and your party gain a shield of 20% of max HP. You and your party get +15% to every resistance for 3 turns.', 40, 9, 140, 'subclass', 'understudy', 'support', 65, 5488, true, 0, 1, false, false, 0.22, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'arcane', null, true, 'ward', 0.15, 3, null, '{}'),
('clean_cut', null, 'Clean Cut', 'It takes a moment to come apart. 150% damage. Ignores resistances.', 20, 5, 120, 'subclass', 'nullblade', 'physical', 22, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"pierce":1}'),
('say_nothing', null, 'Say Nothing', 'You put a finger where its voice was. 170% damage. The foe cannot use special moves for 2 turns. +1 Likeness.', 26, 6, 126, 'subclass', 'nullblade', 'physical', 34, 2755, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"seal":2,"feed":1}'),
('edge_of_nothing', null, 'Edge of Nothing', 'You cannot see the blade from the side. That is the front. 250% damage. Ignores resistances.', 33, 7, 133, 'subclass', 'nullblade', 'physical', 46, 4034, false, 2.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"pierce":1}'),
('the_unnamed_cut', null, 'The Unnamed Cut', 'The school that taught it does not exist. You checked. 260% damage. Ignores resistances. Always a critical hit.', 40, 9, 140, 'subclass', 'nullblade', 'physical', 65, 5488, true, 2.6, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"pierce":1}'),
('once_more_quieter', null, 'Once More, Quieter', 'It hears the blow before it feels it again. 130% arcane damage. Then 45% more every turn for 3 turns.', 20, 5, 120, 'subclass', 'echoer', 'physical', 22, 1810, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 3, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_long_hall', null, 'The Long Hall', 'The sound walks all the way to the end, and turns. 3 hits of 60% arcane. The foe takes 12% more damage for 3 turns. +1 Likeness.', 26, 6, 126, 'subclass', 'echoer', 'physical', 34, 2755, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.12,3],"feed":1}'),
('answer_from_the_well', null, 'Answer From the Well', 'You called down once. This is what came up. 180% arcane damage. Then 70% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'echoer', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 3, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('every_voice_at_once', null, 'Every Voice at Once', 'You can pick out your own, if you listen. 5 hits of 55% arcane. Then 60% more every turn for 4 turns.', 40, 9, 140, 'subclass', 'echoer', 'physical', 65, 5488, true, 0.55, 5, false, false, 0, 0, 0, 0, 0, 0, 0.6, 4, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('ec_pierce', 'mimic', 'Echo: Piercing blow', 'There is armor, and then there is the rest. 180% damage. Ignores resistances.', 1, 5, 200, 'echo', null, 'physical', 18, 0, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"pierce":1,"echo":"pierce"}'),
('ec_heavy', 'mimic', 'Echo: Crushing blow', 'It liked to lift things and put them down. So do you. 250% damage.', 1, 5, 201, 'echo', null, 'physical', 22, 0, false, 2.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"heavy"}'),
('ec_windup', 'mimic', 'Echo: Wind-up', 'Everyone can see it coming. That is the good part. You hit 100% harder for 2 turns. It ends your turn.', 1, 6, 202, 'echo', null, 'support', 16, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, 'atk', 1, 2, null, '{"hold":1,"echo":"windup"}'),
('ec_flurry', 'mimic', 'Echo: Flurry', 'Three of them, before it can count to one. 3 hits of 75%.', 1, 4, 203, 'echo', null, 'physical', 16, 0, false, 0.75, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"flurry"}'),
('ec_bleed', 'mimic', 'Echo: Rending strike', 'You pull on the way out. 120% damage. Then 40% more every turn for 3 turns.', 1, 5, 204, 'echo', null, 'physical', 18, 0, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"bleed"}'),
('ec_burn', 'mimic', 'Echo: Searing strike', 'The trick is to let go in time. 110% fire damage. Then 45% more every turn for 3 turns.', 1, 5, 205, 'echo', null, 'physical', 20, 0, false, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 3, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"burn"}'),
('ec_poison', 'mimic', 'Echo: Venom', 'It tasted bad. You kept some. 90% poison damage. Then 35% more every turn for 4 turns.', 1, 5, 206, 'echo', null, 'physical', 18, 0, false, 0.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 4, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"poison"}'),
('ec_sunder', 'mimic', 'Echo: Sunder', 'Find the seam. There is always a seam. 150% damage. The foe takes 12% more damage for 3 turns.', 1, 6, 207, 'echo', null, 'physical', 20, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"mark":[0.12,3],"echo":"sunder"}'),
('ec_drain', 'mimic', 'Echo: Draining bite', 'You are only taking back what it took from somebody. 160% shadow damage. You drain 60% of the damage as HP.', 1, 6, 208, 'echo', null, 'physical', 22, 0, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"drain"}'),
('ec_mend', 'mimic', 'Echo: Lick wounds', 'Not pretty. It works. You heal 22% of max HP.', 1, 7, 209, 'echo', null, 'support', 20, 0, false, 0, 1, false, false, 0.22, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"mend"}'),
('ec_enfeeble', 'mimic', 'Echo: Chilling roar', 'The cold comes from somewhere under your ribs. 80% frost damage. The foe hits 30% softer for 3 turns.', 1, 6, 210, 'echo', null, 'physical', 18, 0, false, 0.8, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"enfeeble"}'),
('ec_barrier', 'mimic', 'Echo: Barrier', 'You saw how it stood. You stand like that. You gain a shield of 30% of max HP.', 1, 6, 211, 'echo', null, 'support', 20, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"barrier"}'),
('ec_mana_burn', 'mimic', 'Echo: Mana burn', 'It burns blue, and it is not your blue. 110% arcane damage. You recover 25% of mana.', 1, 6, 212, 'echo', null, 'physical', 0, 0, false, 1.1, 1, false, false, 0, 0.25, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"mana_burn"}'),
('ec_silence', 'mimic', 'Echo: Sealing shriek', 'You had to bite your own tongue to learn it. 100% arcane damage. The foe cannot use special moves for 2 turns.', 1, 7, 213, 'echo', null, 'physical', 20, 0, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"seal":2,"echo":"silence"}'),
('ec_daze', 'mimic', 'Echo: Stunning blow', 'Right between the eyes. If it has eyes. 130% damage. The foe misses its next attack.', 1, 7, 214, 'echo', null, 'physical', 24, 0, false, 1.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"daze"}'),
('ec_counter', 'mimic', 'Echo: Counter stance', 'Go on. Your turn. You gain a shield of 8% of max HP. Until your next turn you answer every blow that lands on you for 150% of your attack.', 1, 6, 215, 'echo', null, 'support', 20, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.08, 0, 'physical', null, false, null, 0, 0, null, '{"counter":1.5,"echo":"counter"}'),
('ec_hex', 'mimic', 'Echo: Hex', 'You say its name the way it said yours. 100% arcane damage. The foe takes 20% more damage for 3 turns.', 1, 6, 216, 'echo', null, 'physical', 22, 0, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.2,3],"echo":"hex"}'),
('ec_steal', 'mimic', 'Echo: Snatch', 'Only the good parts. 120% damage. The foe hits 15% softer for 3 turns. You hit 15% harder for 3 turns.', 1, 6, 217, 'echo', null, 'physical', 20, 0, false, 1.2, 1, false, false, 0, 0, 0.15, 3, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, 'atk', 0.15, 3, null, '{"echo":"steal"}'),
('ec_guard', 'mimic', 'Echo: Guard', 'You learned to wait from something that was better at it. You defend this turn. You gain a shield of 12% of max HP.', 1, 5, 218, 'echo', null, 'support', 12, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.12, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"guard"}'),
('ec_rally', 'mimic', 'Echo: Rally', 'You shout. Something in you answers. You heal 10% of max HP. You hit 20% harder for 3 turns. It sheds your bleeding, burning and poison.', 1, 7, 219, 'echo', null, 'support', 22, 0, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, 'atk', 0.2, 3, null, '{"cleanse":1,"echo":"rally"}'),
('ec_g_gnawed_deep', 'mimic', 'Gnawed Through', 'She starts with the door. Then the wall. Then you. 225% damage. The foe takes 17% more damage for 3 turns.', 4, 7, 320, 'echo', null, 'physical', 30, 0, false, 2.25, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"mark":[0.17,3],"echo":"sunder","of":"dg_gnawed_deep_3_g"}'),
('ec_g_rootmaw_warren', 'mimic', 'Old Gnaw''s Patience', 'He has been at the same bone for forty years. 180% damage. Then 60% more every turn for 3 turns.', 8, 6, 321, 'echo', null, 'physical', 27, 0, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"bleed","of":"dg_rootmaw_warren_4_g"}'),
('ec_g_drowned_stair', 'mimic', 'Last Order Under Water', 'Nobody heard it. Everybody obeyed. 120% frost damage. The foe hits 41% softer for 3 turns.', 11, 7, 322, 'echo', null, 'physical', 27, 0, false, 1.2, 1, false, false, 0, 0, 0.41, 3, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"enfeeble","of":"dg_drowned_stair_4_g"}'),
('ec_g_thousand_burrows', 'mimic', 'Mouth of the Hill', 'The hill opens. The hill closes. 375% fire damage.', 11, 6, 323, 'echo', null, 'physical', 33, 0, false, 3.75, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"heavy","of":"dg_thousand_burrows_4_g"}'),
('ec_g_hollow_stair', 'mimic', 'Not Buried Yet', 'You get up. It is a habit by now. You heal 31% of max HP.', 12, 8, 324, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0.31, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"mend","of":"dg_hollow_stair_4_g"}'),
('ec_g_gullet_of_the_tide', 'mimic', 'Brine Kiss', 'Salt first. Then everything else. 240% frost damage. You drain 60% of the damage as HP.', 12, 7, 325, 'echo', null, 'physical', 33, 0, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"drain","of":"dg_gullet_of_the_tide_4_g"}'),
('ec_g_buried_archive', 'mimic', 'Quiet in the Reading Room', 'One finger to the lips. It has worked for nine hundred years. 150% frost damage. The foe cannot use special moves for 3 turns.', 15, 8, 326, 'echo', null, 'physical', 30, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"seal":3,"echo":"silence","of":"dg_buried_archive_4_g"}'),
('ec_g_cinder_stair', 'mimic', 'Unfinished Work', 'The forge was left lit. Somebody meant to come back. 165% fire damage. Then 68% more every turn for 3 turns.', 16, 6, 327, 'echo', null, 'physical', 30, 0, false, 1.65, 1, false, false, 0, 0, 0, 0, 0, 0, 0.68, 3, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"burn","of":"dg_cinder_stair_4_g"}'),
('ec_g_brine_vaults', 'mimic', 'The Tide That Stays', 'It came in once, and it liked it here. You gain a shield of 42% of max HP.', 16, 7, 328, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.42, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"barrier","of":"dg_brine_vaults_4_g"}'),
('ec_g_deepvein_delve', 'mimic', 'Fingers in the Ore', 'It takes what it likes. It likes everything. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 16, 7, 329, 'echo', null, 'physical', 30, 0, false, 1.8, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, 'atk', 0.21, 3, null, '{"echo":"steal","of":"dg_deepvein_delve_4_g"}'),
('ec_g_vault_of_the_ninth_legion', 'mimic', 'The Ninth Stands', 'A flag goes up. Nobody alive is holding it. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 20, 8, 330, 'echo', null, 'support', 33, 0, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'fire', null, false, 'atk', 0.28, 3, null, '{"cleanse":1,"echo":"rally","of":"dg_vault_of_the_ninth_legion_5_g"}'),
('ec_g_sporefall_hollows', 'mimic', 'The King''s Thousand', 'He does not bite. He gives orders. 3 hits of 113% poison.', 20, 5, 331, 'echo', null, 'physical', 24, 0, false, 1.13, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"flurry","of":"dg_sporefall_hollows_5_g"}'),
('ec_g_rime_stair', 'mimic', 'The Long Winter', 'First the quiet. Then the door comes in. You hit 140% harder for 2 turns. It ends your turn.', 20, 7, 332, 'echo', null, 'support', 24, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, 'atk', 1.4, 2, null, '{"hold":1,"echo":"windup","of":"dg_rime_stair_5_g"}'),
('ec_g_barrow_of_the_nine_lamps', 'mimic', 'The Ninth Lamp', 'When it goes out, so do they. 195% shadow damage. The foe misses its next attack.', 23, 8, 333, 'echo', null, 'physical', 36, 0, false, 1.95, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"daze","of":"dg_barrow_of_the_nine_lamps_5_g"}'),
('ec_g_ashmaw_foundry', 'mimic', 'Slag Skin', 'Touch it. He never minded. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 23, 7, 334, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.11, 0, 'fire', null, false, null, 0, 0, null, '{"counter":2.1,"echo":"counter","of":"dg_ashmaw_foundry_5_g"}'),
('ec_g_wreckers_grotto', 'mimic', 'Wreckers'' Hook', 'It has pulled in better ships than this. 180% lightning damage. Then 60% more every turn for 3 turns.', 24, 6, 335, 'echo', null, 'physical', 27, 0, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 0, 'lightning', null, false, null, 0, 0, null, '{"echo":"bleed","of":"dg_wreckers_grotto_5_g"}'),
('ec_g_sunken_colonnade', 'mimic', 'Struck From the Record', 'One line of ink, and it was never here. 150% arcane damage. The foe takes 28% more damage for 3 turns.', 30, 7, 336, 'echo', null, 'physical', 33, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.28,3],"echo":"hex","of":"dg_sunken_colonnade_5_g"}'),
('ec_g_blackdamp_workings', 'mimic', 'Eat the Armor', 'Iron first. The soft part is for later. 225% shadow damage. The foe takes 17% more damage for 3 turns.', 30, 7, 337, 'echo', null, 'physical', 30, 0, false, 2.25, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"mark":[0.17,3],"echo":"sunder","of":"dg_blackdamp_workings_5_g"}'),
('ec_g_forsaken_lode', 'mimic', 'End of the Shift', 'A bell rings, and something comes down. 375% damage.', 30, 6, 338, 'echo', null, 'physical', 33, 0, false, 3.75, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"heavy","of":"dg_forsaken_lode_5_g"}'),
('ec_g_quiet_vaults', 'mimic', 'Keeper of the Key', 'He never lost one. He never opened one either. You defend this turn. You gain a shield of 17% of max HP.', 30, 6, 339, 'echo', null, 'support', 18, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.17, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"guard","of":"dg_quiet_vaults_5_g"}'),
('ec_g_brood_tunnels', 'mimic', 'Breathe In', 'It is already too late to hold it. 135% poison damage. Then 52% more every turn for 4 turns.', 31, 6, 340, 'echo', null, 'physical', 27, 0, false, 1.35, 1, false, false, 0, 0, 0, 0, 0, 0, 0.52, 4, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"poison","of":"dg_brood_tunnels_5_g"}'),
('ec_g_weeping_catacombs', 'mimic', 'Weep for Me', 'It is sorry now. It does not know what for. 120% shadow damage. The foe hits 41% softer for 3 turns.', 32, 7, 341, 'echo', null, 'physical', 27, 0, false, 1.2, 1, false, false, 0, 0, 0.41, 3, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"enfeeble","of":"dg_weeping_catacombs_5_g"}'),
('ec_g_saint_odrans_undercroft', 'mimic', 'Hollow Blessing', 'Both hands on the head. Then he takes it back. 240% shadow damage. You drain 60% of the damage as HP.', 32, 7, 342, 'echo', null, 'physical', 33, 0, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"drain","of":"dg_saint_odrans_undercroft_5_g"}'),
('ec_g_lychfield_barrow', 'mimic', 'The King''s Long Reach', 'There was armor in the way. There was a crown behind it. 270% damage. Ignores resistances.', 33, 6, 343, 'echo', null, 'physical', 27, 0, false, 2.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"pierce":1,"echo":"pierce","of":"dg_lychfield_barrow_5_g"}'),
('ec_g_slag_deeps', 'mimic', 'Never Put Out', 'They tried water. They tried sand. They tried running. 165% fire damage. Then 68% more every turn for 3 turns.', 34, 6, 344, 'echo', null, 'physical', 30, 0, false, 1.65, 1, false, false, 0, 0, 0, 0, 0, 0, 0.68, 3, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"burn","of":"dg_slag_deeps_5_g"}'),
('ec_g_sea_kings_cellar', 'mimic', 'Bell Under the Sea', 'You hear it in your teeth. 195% frost damage. The foe misses its next attack.', 34, 8, 345, 'echo', null, 'physical', 36, 0, false, 1.95, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"daze","of":"dg_sea_kings_cellar_5_g"}'),
('ec_g_halls_of_the_brass_oath', 'mimic', 'Objection Noted', 'It goes into the book. The book hits back. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 34, 7, 346, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.11, 0, 'lightning', null, false, null, 0, 0, null, '{"counter":2.1,"echo":"counter","of":"dg_halls_of_the_brass_oath_5_g"}'),
('ec_g_glaciers_gullet', 'mimic', 'Icefall', 'First one piece of ice. Then the rest of the mountain. 3 hits of 113% frost.', 34, 5, 347, 'echo', null, 'physical', 24, 0, false, 1.13, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"flurry","of":"dg_glaciers_gullet_5_g"}'),
('ec_g_mothers_larder', 'mimic', 'Out of the Old Skin', 'The wounds stay on the floor with it. You heal 31% of max HP.', 35, 8, 348, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0.31, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"mend","of":"dg_mothers_larder_5_g"}'),
('ec_g_imperial_undercourt', 'mimic', 'Unpaid Balance', 'With interest. He wrote it down somewhere. 180% arcane damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 36, 7, 349, 'echo', null, 'physical', 30, 0, false, 1.8, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, 'atk', 0.21, 3, null, '{"echo":"steal","of":"dg_imperial_undercourt_5_g"}'),
('ec_g_singing_shafts', 'mimic', 'Three Knocks', 'One. Two. Nobody waits for three. You hit 140% harder for 2 turns. It ends your turn.', 36, 7, 350, 'echo', null, 'support', 24, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, 'atk', 1.4, 2, null, '{"hold":1,"echo":"windup","of":"dg_singing_shafts_5_g"}'),
('ec_g_cistern_of_a_thousand_steps', 'mimic', 'By Imperial Order', 'The form is correct. The seal is correct. Hand it over. 165% arcane damage. You recover 35% of mana.', 37, 7, 351, 'echo', null, 'physical', 0, 0, false, 1.65, 1, false, false, 0, 0.35, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"mana_burn","of":"dg_cistern_of_a_thousand_steps_5_g"}'),
('ec_g_hammerfall_deeps', 'mimic', 'Blackdamp', 'The lamp goes out first. That is how you know. 135% poison damage. Then 52% more every turn for 4 turns.', 37, 6, 352, 'echo', null, 'physical', 27, 0, false, 1.35, 1, false, false, 0, 0, 0, 0, 0, 0, 0.52, 4, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"poison","of":"dg_hammerfall_deeps_5_g"}'),
('ec_g_shuttered_treasury', 'mimic', 'Shutters Down', 'Nothing gets out. He forgot to ask about in. You defend this turn. You gain a shield of 17% of max HP.', 39, 6, 353, 'echo', null, 'support', 18, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.17, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"guard","of":"dg_shuttered_treasury_5_g"}'),
('ec_g_saltmaw_caves', 'mimic', 'Low Water', 'The sea goes out, and takes its share. 240% frost damage. You drain 60% of the damage as HP.', 41, 7, 354, 'echo', null, 'physical', 33, 0, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"drain","of":"dg_saltmaw_caves_6_g"}'),
('ec_g_lampless_galleries', 'mimic', 'Fool''s Vein', 'It shone. He dug. It shone. 150% shadow damage. The foe takes 28% more damage for 3 turns.', 42, 7, 355, 'echo', null, 'physical', 33, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"mark":[0.28,3],"echo":"hex","of":"dg_lampless_galleries_6_g"}'),
('ec_g_candleless_crypt', 'mimic', 'Behind the Veil', 'She lifts it a little. Nobody has finished a sentence after that. 150% shadow damage. The foe cannot use special moves for 3 turns.', 43, 8, 356, 'echo', null, 'physical', 30, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"seal":3,"echo":"silence","of":"dg_candleless_crypt_6_g"}'),
('ec_g_greeds_end_mine', 'mimic', 'The King Digs Tonight', 'Every pick in the dark goes up at once. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 44, 8, 357, 'echo', null, 'support', 33, 0, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, 'atk', 0.28, 3, null, '{"cleanse":1,"echo":"rally","of":"dg_greeds_end_mine_6_g"}'),
('ec_g_sundered_seam', 'mimic', 'All of the Mountain', 'You borrowed it. Put it down carefully. Or not. 375% damage.', 46, 6, 358, 'echo', null, 'physical', 33, 0, false, 3.75, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"heavy","of":"dg_sundered_seam_6_g"}'),
('ec_g_kelp_cathedral', 'mimic', 'Mother of Pearl', 'Layer on layer, around the thing that hurt. You gain a shield of 42% of max HP.', 47, 7, 359, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.42, 0, 'frost', null, false, null, 0, 0, null, '{"echo":"barrier","of":"dg_kelp_cathedral_6_g"}'),
('ec_g_vaults_of_the_last_vigil', 'mimic', 'Measured for the Box', 'One look. He is never wrong about the length. 270% shadow damage. Ignores resistances.', 48, 6, 360, 'echo', null, 'physical', 27, 0, false, 2.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"pierce":1,"echo":"pierce","of":"dg_vaults_of_the_last_vigil_6_g"}'),
('ec_g_korrins_folly', 'mimic', 'Gallows Pick', 'It was made for rock. It was used for other things. 180% damage. Then 60% more every turn for 3 turns.', 49, 6, 361, 'echo', null, 'physical', 27, 0, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 0, 'physical', null, false, null, 0, 0, null, '{"echo":"bleed","of":"dg_korrins_folly_6_g"}'),
('ec_g_crawling_dark', 'mimic', 'Hung to Cure', 'It needs a few more weeks. He can wait. 120% poison damage. The foe hits 41% softer for 3 turns.', 50, 7, 362, 'echo', null, 'physical', 27, 0, false, 1.2, 1, false, false, 0, 0, 0.41, 3, 0, 0, 0, 0, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"enfeeble","of":"dg_crawling_dark_6_g"}'),
('ec_g_emberwrights_descent', 'mimic', 'One Good Breath', 'In through the leather. Out through everything. 165% fire damage. Then 68% more every turn for 3 turns.', 50, 6, 363, 'echo', null, 'physical', 30, 0, false, 1.65, 1, false, false, 0, 0, 0, 0, 0, 0, 0.68, 3, false, 0, 0, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"burn","of":"dg_emberwrights_descent_6_g"}'),
('ec_g_wardens_deep', 'mimic', 'It Thought of That', 'There is a lock on the inside as well. You gain a shield of 42% of max HP.', 51, 7, 364, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.42, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"barrier","of":"dg_wardens_deep_6_g"}'),
('ec_g_hall_of_tally', 'mimic', 'Seven Goes On', 'One to Six have stopped. Nobody told Seven. 3 hits of 113% lightning.', 53, 5, 365, 'echo', null, 'physical', 24, 0, false, 1.13, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'lightning', null, false, null, 0, 0, null, '{"echo":"flurry","of":"dg_hall_of_tally_6_g"}'),
('ec_g_thornroot_warren', 'mimic', 'Under Every Stone', 'You lift one. You put it back. 135% poison damage. Then 52% more every turn for 4 turns.', 54, 6, 366, 'echo', null, 'physical', 27, 0, false, 1.35, 1, false, false, 0, 0, 0, 0, 0, 0, 0.52, 4, false, 0, 0, 0, 'poison', null, false, null, 0, 0, null, '{"echo":"poison","of":"dg_thornroot_warren_6_g"}'),
('ec_g_lost_mint', 'mimic', 'Struck Anew', 'Your face on it. Somebody else''s metal. 165% arcane damage. You recover 35% of mana.', 55, 7, 367, 'echo', null, 'physical', 0, 0, false, 1.65, 1, false, false, 0, 0.35, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"mana_burn","of":"dg_lost_mint_7_g"}'),
('ec_g_silent_hoist', 'mimic', 'Come and See', 'A small light, a long way down. 150% arcane damage. The foe takes 28% more damage for 3 turns.', 56, 7, 368, 'echo', null, 'physical', 33, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.28,3],"echo":"hex","of":"dg_silent_hoist_7_g"}'),
('ec_g_proctors_descent', 'mimic', 'Audit', 'He takes it apart to see what it cost. 225% arcane damage. The foe takes 17% more damage for 3 turns.', 57, 7, 369, 'echo', null, 'physical', 30, 0, false, 2.25, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"mark":[0.17,3],"echo":"sunder","of":"dg_proctors_descent_7_g"}'),
('ec_g_mycelial_stair', 'mimic', 'Everything Grows Back', 'He is patient, and he is mostly underground. You heal 31% of max HP.', 59, 8, 370, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0.31, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"mend","of":"dg_mycelial_stair_7_g"}'),
('ec_g_underpick_warrens', 'mimic', 'One More Shift', 'They were told it was the last. They were told that before. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 68, 8, 371, 'echo', null, 'support', 33, 0, false, 0, 1, false, false, 0.14, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, 'atk', 0.28, 3, null, '{"cleanse":1,"echo":"rally","of":"dg_underpick_warrens_7_g"}'),
('ec_g_unsung_tombs', 'mimic', 'Wax Over the Door', 'By morning you cannot tell where the door was. You defend this turn. You gain a shield of 17% of max HP.', 66, 6, 372, 'echo', null, 'support', 18, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.17, 0, 'fire', null, false, null, 0, 0, null, '{"echo":"guard","of":"dg_unsung_tombs_7_g"}'),
('ec_g_oathbound_cellars', 'mimic', 'A Promise Is a Promise', 'It was given before there was anyone to hear it. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 60, 7, 373, 'echo', null, 'support', 30, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.11, 0, 'arcane', null, false, null, 0, 0, null, '{"counter":2.1,"echo":"counter","of":"dg_oathbound_cellars_7_g"}'),
('ec_g_mourners_descent', 'mimic', 'Second Burial', 'The first one did not hold. 195% shadow damage. The foe misses its next attack.', 62, 8, 374, 'echo', null, 'physical', 36, 0, false, 1.95, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, null, '{"echo":"daze","of":"dg_mourners_descent_7_g"}'),
('ec_g_glimmer_pits', 'mimic', 'Unstitched', 'One thread. The whole coat. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 70, 7, 375, 'echo', null, 'physical', 30, 0, false, 1.8, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, 'atk', 0.21, 3, null, '{"echo":"steal","of":"dg_glimmer_pits_7_g"}'),
('ec_g_burrowdeep', 'mimic', 'First One Out', 'Nobody saw the others. You hit 140% harder for 2 turns. It ends your turn.', 64, 7, 376, 'echo', null, 'support', 24, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'poison', null, false, 'atk', 1.4, 2, null, '{"hold":1,"echo":"windup","of":"dg_burrowdeep_7_g"}'),
('ec_g_barrow_of_cold_hands', 'mimic', 'Cold Hands', 'There were six of them once. He carries it alone now. 270% frost damage. Ignores resistances.', 67, 6, 377, 'echo', null, 'physical', 27, 0, false, 2.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'frost', null, false, null, 0, 0, null, '{"pierce":1,"echo":"pierce","of":"dg_barrow_of_cold_hands_7_g"}'),
('ec_g_greywick_ossuary', 'mimic', 'Still Awake', 'It has not blinked. It would like to know why you did. 165% arcane damage. You recover 35% of mana.', 63, 7, 378, 'echo', null, 'physical', 0, 0, false, 1.65, 1, false, false, 0, 0.35, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"echo":"mana_burn","of":"dg_greywick_ossuary_7_g"}'),
('ec_g_chittering_pits', 'mimic', 'The Choir Comes In', 'All at once, and a little too early. 150% arcane damage. The foe cannot use special moves for 3 turns.', 60, 8, 379, 'echo', null, 'physical', 30, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"seal":3,"echo":"silence","of":"dg_chittering_pits_7_g"}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_many_shapes', 'mimic', null, 'Many Shapes', '{"atk_pct":0.12,"skill_pct":0.1}', 0),
('m_borrowed_years', 'mimic', null, 'Borrowed Years', '{"hp_pct":0.15,"regen":0.01}', 1),
('m_no_face_of_my_own', 'mimic', null, 'No Face of My Own', '{"crit":0.06,"crit_dmg":0.3,"res_all":-0.06}', 2),
('m_field_notes', 'mimic', null, 'Field Notes', '{"xp_pct":0.1,"loot_pct":0.25,"gold_pct":0.15}', 3),
('m_old_rockfall', 'mimic', 'stonehide', 'Old Rockfall', '{"def_pct":0.15,"hp_pct":0.1}', 4),
('m_weathered', 'mimic', 'stonehide', 'Weathered', '{"res_all":0.08,"thorns":0.2}', 5),
('m_furnace_belly', 'mimic', 'wyrmblood', 'Furnace Belly', '{"dmg_fire":0.15,"atk_pct":0.08}', 6),
('m_cold_blood_hot_head', 'mimic', 'wyrmblood', 'Cold Blood, Hot Head', '{"crit":0.05,"crit_dmg":0.15}', 7),
('m_first_to_eat', 'mimic', 'packlord', 'First to Eat', '{"pet":0.3,"hp_pct":0.05}', 8),
('m_howl_in_the_dark', 'mimic', 'packlord', 'Howl in the Dark', '{"pet":0.15,"atk_pct":0.12}', 9),
('m_never_full', 'mimic', 'gorger', 'Never Full', '{"lifesteal":0.07,"hp_pct":0.08}', 10),
('m_strong_stomach', 'mimic', 'gorger', 'Strong Stomach', '{"tenacity":0.12,"lifesteal":0.04}', 11),
('m_warm_clutch', 'mimic', 'broodmother', 'Warm Clutch', '{"pet":0.25,"dmg_poison":0.1}', 12),
('m_many_mouths', 'mimic', 'broodmother', 'Many Mouths', '{"pet":0.2,"lifesteal":0.04}', 13),
('m_quick_fingers', 'mimic', 'copycat', 'Quick Fingers', '{"skill_pct":0.2,"crit":0.03}', 14),
('m_good_ear', 'mimic', 'copycat', 'Good Ear', '{"skill_pct":0.12,"dodge":0.04}', 15),
('m_borrowed_smile', 'mimic', 'facestealer', 'Borrowed Smile', '{"weaken":0.1,"skill_pct":0.1}', 16),
('m_drawer_of_faces', 'mimic', 'facestealer', 'Drawer of Faces', '{"weaken":0.06,"res_all":0.08}', 17),
('m_knows_every_part', 'mimic', 'understudy', 'Knows Every Part', '{"heal_power":0.25,"hp_pct":0.06}', 18),
('m_from_the_wings', 'mimic', 'understudy', 'From the Wings', '{"heal_power":0.15,"ally_hp":0.05}', 19),
('m_no_sound', 'mimic', 'nullblade', 'No Sound', '{"pen":0.08,"crit":0.04}', 20),
('m_no_trace', 'mimic', 'nullblade', 'No Trace', '{"pen":0.05,"skill_pct":0.12}', 21),
('m_long_corridor', 'mimic', 'echoer', 'Long Corridor', '{"dmg_arcane":0.12,"skill_pct":0.1}', 22),
('m_second_voice', 'mimic', 'echoer', 'Second Voice', '{"skill_pct":0.18,"mregen":0.01}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_ravener_root', null, 1, 0, 'Ravener', 'You eat what you beat. Hunger grows every turn and with every special move you see, and your next Echo eats all of it: harder hits, and health back. You can also wear hides, the traits of monsters you have beaten.', 'multi', 0, 1, 'branch', 'Ravener', 'start', 0, 905, '{}', null, 10, null, 'ravener', '{}', null, null, null, null, null, null),
('b_ravener_t1', null, 1, 1, 'Ravener', null, 'multi', 0, 1, 'branch', 'Ravener', 'minor', 0, 745, '{b_ravener_root}', null, 10, null, 'ravener', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_ravener_t2', null, 1, 2, 'Many Shapes', null, 'multi', 0, 1, 'branch', 'Ravener', 'notable', 0, 625, '{b_ravener_t1}', null, 10, null, 'ravener', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_many_shapes', null, null, null, null, null),
('b_ravener_fork_a', null, 1, 3, 'Bigger Jaws', 'You measured. They still fit.', 'multi', 0, 1, 'branch', 'Ravener', 'fork', -33, 475, '{b_ravener_t2}', null, 12, null, 'ravener', '{"hunger:cap":2}', null, null, null, null, 'b_ravener_fork', null),
('b_ravener_fork_b', null, 1, 4, 'Never Quite Empty', 'There is always a little left at the back.', 'multi', 0, 1, 'branch', 'Ravener', 'fork', 33, 475, '{b_ravener_t2}', null, 12, null, 'ravener', '{"hunger:keep":2}', null, null, null, null, 'b_ravener_fork', null),
('b_ravener_fork', null, 1, 5, 'Ravener', null, 'multi', 0, 1, 'branch', 'Ravener', 'minor', 0, 335, '{b_ravener_t2,b_ravener_fork_a,b_ravener_fork_b}', null, 10, null, 'ravener', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_ravener_m_borrowed_years', null, 1, 6, 'Borrowed Years', null, 'multi', 0, 1, 'branch', 'Ravener', 'notable', -350, 635, '{b_ravener_t1}', null, 10, null, 'ravener', '{"hp_pct":0.075,"regen":0.005}', 'm_borrowed_years', null, null, null, null, null),
('b_ravener_m_no_face_of_my_own', null, 1, 7, 'No Face of My Own', null, 'multi', 0, 1, 'branch', 'Ravener', 'curse', 355, 530, '{b_ravener_t2}', null, 15, null, 'ravener', '{"crit":0.03,"crit_dmg":0.15,"res_all":-0.03}', 'm_no_face_of_my_own', null, null, null, null, null),
('b_ravener_m_field_notes', null, 1, 8, 'Field Notes', null, 'multi', 0, 1, 'branch', 'Ravener', 'notable', -355, 390, '{b_ravener_t2}', null, 25, null, 'ravener', '{"xp_pct":0.05,"loot_pct":0.125,"gold_pct":0.075}', 'm_field_notes', null, null, null, null, null),
('b_ravener_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Ravener', 'graft', 350, 370, '{b_ravener_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'ravener', '{}', null, null, null, null, null, null),
('b_ravener_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Ravener', 'minor', 0, 1090, '{b_ravener_root}', null, 40, null, 'ravener', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_ravener_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Ravener', 'notable', -270, 1190, '{b_ravener_d1}', null, 44, null, 'ravener', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_ravener_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Ravener', 'minor', -450, 1262, '{b_ravener_d2}', null, 48, null, 'ravener', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_ravener_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Ravener', 'notable', -640, 1300, '{b_ravener_d3}', null, 55, null, 'ravener', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_ravener_combo', null, 1, 14, 'Table Manners', 'First you knock. Then you eat.', 'multi', 0, 1, 'branch', 'Ravener', 'combo', 270, 1190, '{b_ravener_d1}', null, 40, null, 'ravener', '{"combo:heal":0.03,"combo:crack":1}', null, null, null, null, null, null),
('b_ravener_curse', null, 1, 15, 'All Stomach', 'You tried medicine once. You ate the jar.', 'multi', 0, 1, 'branch', 'Ravener', 'curse', 620, 1290, '{b_ravener_combo}', null, 50, null, 'ravener', '{"lifesteal":0.08,"any:dmg":0.1,"res_all":-0.12}', null, null, null, null, null, null),
('stonehide_fork_a', 'stonehide', 1, 16, 'Thick Side Out', null, 'multi', 0, 1, 'branch', 'Stonehide', 'fork', -511, 320, '{b_ravener_fork}', 'stonehide', 20, null, 'ravener', '{"shield:taken":-0.1}', null, null, null, null, 'stonehide_fork', null),
('stonehide_fork_b', 'stonehide', 1, 17, 'Rough Side Out', null, 'multi', 0, 1, 'branch', 'Stonehide', 'fork', -445, 320, '{b_ravener_fork}', 'stonehide', 20, null, 'ravener', '{"thorns":0.35}', null, null, null, null, 'stonehide_fork', null),
('stonehide_n0', 'stonehide', 1, 18, 'Stonehide', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -814, 247, '{b_ravener_fork,stonehide_fork_a,stonehide_fork_b}', 'stonehide', 20, null, 'ravener', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('stonehide_k0', 'stonehide', 1, 19, 'Stonehide', null, 'multi', 0, 1, 'branch', 'Stonehide', 'notable', -1010, 110, '{stonehide_n0}', 'stonehide', 20, null, 'ravener', '{"def_pct":0.14}', null, 'stonehide_cap', null, null, null, null),
('stonehide_n1', 'stonehide', 1, 20, 'Stonehide', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -1116, 66, '{stonehide_k0}', 'stonehide', 22, null, 'ravener', '{"def_pct":0.035}', null, 'stonehide_cap', null, null, null, null),
('stonehide_m1', 'stonehide', 1, 21, 'Old Rockfall', null, 'multi', 0, 1, 'branch', 'Stonehide', 'notable', -1160, -40, '{stonehide_n1}', 'stonehide', 20, null, 'ravener', '{"def_pct":0.075,"hp_pct":0.05}', 'm_old_rockfall', 'stonehide_cap', null, null, null, null),
('stonehide_x1', 'stonehide', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -1116, -146, '{stonehide_m1}', 'stonehide', 28, null, 'ravener', '{"def_pct":0.05}', null, 'stonehide_cap', null, null, null, null),
('stonehide_grow', 'stonehide', 1, 23, 'Layer on Layer', 'You have not seen the first one in years.', 'multi', 0, 1, 'branch', 'Stonehide', 'grow', -1010, -190, '{stonehide_x1}', 'stonehide', 30, null, 'ravener', '{"def_pct":0.14}', null, 'stonehide_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('stonehide_x2', 'stonehide', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -904, -146, '{stonehide_grow}', 'stonehide', 32, null, 'ravener', '{"hp_pct":0.06}', null, 'stonehide_cap', null, null, null, null),
('stonehide_m2', 'stonehide', 1, 25, 'Weathered', null, 'multi', 0, 1, 'branch', 'Stonehide', 'notable', -860, -40, '{stonehide_x2}', 'stonehide', 25, null, 'ravener', '{"res_all":0.04,"thorns":0.1}', 'm_weathered', 'stonehide_cap', null, null, null, null),
('stonehide_n2', 'stonehide', 1, 26, 'Stonehide', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -904, 66, '{stonehide_m2,stonehide_k0}', 'stonehide', 25, null, 'ravener', '{"hp_pct":0.05}', null, 'stonehide_cap', null, null, null, null),
('stonehide_cap', 'stonehide', 1, 27, 'Living Boulder', null, 'multi', 0, 1, 'branch', 'Stonehide', 'keystone', -1010, -40, '{stonehide_k0,stonehide_grow}', 'stonehide', 35, null, 'ravener', '{"hp_pct":0.2}', null, null, '{"clash:shield":0.1}', 8, null, null),
('stonehide_x3', 'stonehide', 1, 28, 'Moss Grows on You', 'You let it.', 'multi', 0, 1, 'branch', 'Stonehide', 'notable', -1010, -308, '{stonehide_grow}', 'stonehide', 50, null, 'ravener', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('stonehide_x4', 'stonehide', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -1076, -392, '{stonehide_x3}', 'stonehide', 55, null, 'ravener', '{"def_pct":0.05}', null, null, null, null, null, null),
('stonehide_x5', 'stonehide', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Stonehide', 'minor', -944, -392, '{stonehide_x3}', 'stonehide', 60, null, 'ravener', '{"hp_pct":0.06}', null, null, null, null, null, null),
('stonehide_x6', 'stonehide', 1, 31, 'Older Than the Hill', 'The hill asked how old you were. You said it should ask its mother.', 'multi', 0, 1, 'branch', 'Stonehide', 'keystone', -1010, -482, '{stonehide_x4,stonehide_x5}', 'stonehide', 65, null, 'ravener', '{"hp_pct":0.15,"turn:shield":0.02}', null, null, null, null, null, null),
('wyrmblood_fork_a', 'wyrmblood', 1, 32, 'Slow Smoulder', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'fork', -314, 58, '{b_ravener_fork}', 'wyrmblood', 20, null, 'ravener', '{"dot:turns":2}', null, null, null, null, 'wyrmblood_fork', null),
('wyrmblood_fork_b', 'wyrmblood', 1, 33, 'Held Breath', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'fork', -248, 58, '{b_ravener_fork}', 'wyrmblood', 20, null, 'ravener', '{"single:dmg":0.14}', null, null, null, null, 'wyrmblood_fork', null),
('wyrmblood_n0', 'wyrmblood', 1, 34, 'Wyrmblood', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -476, -231, '{b_ravener_fork,wyrmblood_fork_a,wyrmblood_fork_b}', 'wyrmblood', 20, null, 'ravener', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('wyrmblood_k0', 'wyrmblood', 1, 35, 'Wyrmblood', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'notable', -590, -490, '{wyrmblood_n0}', 'wyrmblood', 20, null, 'ravener', '{"atk_pct":0.1}', null, 'wyrmblood_cap', null, null, null, null),
('wyrmblood_n1', 'wyrmblood', 1, 36, 'Wyrmblood', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -696, -534, '{wyrmblood_k0}', 'wyrmblood', 22, null, 'ravener', '{"atk_pct":0.025}', null, 'wyrmblood_cap', null, null, null, null),
('wyrmblood_m1', 'wyrmblood', 1, 37, 'Furnace Belly', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'notable', -740, -640, '{wyrmblood_n1}', 'wyrmblood', 20, null, 'ravener', '{"dmg_fire":0.075,"atk_pct":0.04}', 'm_furnace_belly', 'wyrmblood_cap', null, null, null, null),
('wyrmblood_x1', 'wyrmblood', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -696, -746, '{wyrmblood_m1}', 'wyrmblood', 28, null, 'ravener', '{"atk_pct":0.04}', null, 'wyrmblood_cap', null, null, null, null),
('wyrmblood_grow', 'wyrmblood', 1, 39, 'Old Fire', 'It was somebody else''s. You kept it going.', 'multi', 0, 1, 'branch', 'Wyrmblood', 'grow', -590, -790, '{wyrmblood_x1}', 'wyrmblood', 30, null, 'ravener', '{"dmg_fire":0.12}', null, 'wyrmblood_cap', null, null, null, '{"deed":"wins","goal":160,"steps":8}'),
('wyrmblood_x2', 'wyrmblood', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -484, -746, '{wyrmblood_grow}', 'wyrmblood', 32, null, 'ravener', '{"skill_pct":0.06}', null, 'wyrmblood_cap', null, null, null, null),
('wyrmblood_m2', 'wyrmblood', 1, 41, 'Cold Blood, Hot Head', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'notable', -440, -640, '{wyrmblood_x2}', 'wyrmblood', 25, null, 'ravener', '{"crit":0.025,"crit_dmg":0.075}', 'm_cold_blood_hot_head', 'wyrmblood_cap', null, null, null, null),
('wyrmblood_n2', 'wyrmblood', 1, 42, 'Wyrmblood', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -484, -534, '{wyrmblood_m2,wyrmblood_k0}', 'wyrmblood', 25, null, 'ravener', '{"skill_pct":0.05}', null, 'wyrmblood_cap', null, null, null, null),
('wyrmblood_cap', 'wyrmblood', 1, 43, 'Heart of the Wyrm', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'keystone', -590, -640, '{wyrmblood_k0,wyrmblood_grow}', 'wyrmblood', 35, null, 'ravener', '{"skill_pct":0.2}', null, null, '{"dot:dmg":0.09}', 8, null, null),
('wyrmblood_x3', 'wyrmblood', 1, 44, 'Smoke From the Nose', 'You tell people it is the cold.', 'multi', 0, 1, 'branch', 'Wyrmblood', 'notable', -590, -908, '{wyrmblood_grow}', 'wyrmblood', 50, null, 'ravener', '{"atk_pct":0.06,"skill_pct":0.08}', null, null, null, null, null, null),
('wyrmblood_x4', 'wyrmblood', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -656, -992, '{wyrmblood_x3}', 'wyrmblood', 55, null, 'ravener', '{"atk_pct":0.04}', null, null, null, null, null, null),
('wyrmblood_x5', 'wyrmblood', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Wyrmblood', 'minor', -524, -992, '{wyrmblood_x3}', 'wyrmblood', 60, null, 'ravener', '{"skill_pct":0.06}', null, null, null, null, null, null),
('wyrmblood_x6', 'wyrmblood', 1, 47, 'The Valley Below', 'It looks so small. It looks so dry.', 'multi', 0, 1, 'branch', 'Wyrmblood', 'keystone', -590, -1082, '{wyrmblood_x4,wyrmblood_x5}', 'wyrmblood', 65, null, 'ravener', '{"skill_pct":0.15,"crit:mana":0.04}', null, null, null, null, null, null),
('packlord_fork_a', 'packlord', 1, 48, 'Teeth First', null, 'multi', 0, 1, 'branch', 'Packlord', 'fork', -33, -64, '{b_ravener_fork}', 'packlord', 20, null, 'ravener', '{"pet:dmg":0.12}', null, null, null, null, 'packlord_fork', null),
('packlord_fork_b', 'packlord', 1, 49, 'Shoulder to Shoulder', null, 'multi', 0, 1, 'branch', 'Packlord', 'fork', 33, -64, '{b_ravener_fork}', 'packlord', 20, null, 'ravener', '{"pet:taken":-0.09}', null, null, null, null, 'packlord_fork', null),
('packlord_n0', 'packlord', 1, 50, 'Packlord', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', 0, -420, '{b_ravener_fork,packlord_fork_a,packlord_fork_b}', 'packlord', 20, null, 'ravener', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('packlord_k0', 'packlord', 1, 51, 'Packlord', null, 'multi', 0, 1, 'branch', 'Packlord', 'notable', 0, -700, '{packlord_n0}', 'packlord', 20, null, 'ravener', '{"pet":0.3}', null, 'packlord_cap', null, null, null, null),
('packlord_n1', 'packlord', 1, 52, 'Packlord', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', -106, -744, '{packlord_k0}', 'packlord', 22, null, 'ravener', '{"pet":0.075}', null, 'packlord_cap', null, null, null, null),
('packlord_m1', 'packlord', 1, 53, 'First to Eat', null, 'multi', 0, 1, 'branch', 'Packlord', 'notable', -150, -850, '{packlord_n1}', 'packlord', 20, null, 'ravener', '{"pet":0.15,"hp_pct":0.025}', 'm_first_to_eat', 'packlord_cap', null, null, null, null),
('packlord_x1', 'packlord', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', -106, -956, '{packlord_m1}', 'packlord', 28, null, 'ravener', '{"pet":0.09}', null, 'packlord_cap', null, null, null, null),
('packlord_grow', 'packlord', 1, 55, 'Pups', 'You do not remember agreeing to this many.', 'multi', 0, 1, 'branch', 'Packlord', 'grow', 0, -1000, '{packlord_x1}', 'packlord', 30, null, 'ravener', '{"pet":0.16,"hp_pct":0.02}', null, 'packlord_cap', null, null, null, '{"deed":"wins","goal":200,"steps":10}'),
('packlord_x2', 'packlord', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', 106, -956, '{packlord_grow}', 'packlord', 32, null, 'ravener', '{"atk_pct":0.04}', null, 'packlord_cap', null, null, null, null),
('packlord_m2', 'packlord', 1, 57, 'Howl in the Dark', null, 'multi', 0, 1, 'branch', 'Packlord', 'notable', 150, -850, '{packlord_x2}', 'packlord', 25, null, 'ravener', '{"pet":0.075,"atk_pct":0.06}', 'm_howl_in_the_dark', 'packlord_cap', null, null, null, null),
('packlord_n2', 'packlord', 1, 58, 'Packlord', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', 106, -744, '{packlord_m2,packlord_k0}', 'packlord', 25, null, 'ravener', '{"atk_pct":0.038}', null, 'packlord_cap', null, null, null, null),
('packlord_cap', 'packlord', 1, 59, 'Alpha', null, 'multi', 0, 1, 'branch', 'Packlord', 'keystone', 0, -850, '{packlord_k0,packlord_grow}', 'packlord', 35, null, 'ravener', '{"atk_pct":0.15}', null, null, '{"kill:heal":0.06}', 8, null, null),
('packlord_x3', 'packlord', 1, 60, 'They Sleep on Your Feet', 'You have learned not to move.', 'multi', 0, 1, 'branch', 'Packlord', 'notable', 0, -1118, '{packlord_grow}', 'packlord', 50, null, 'ravener', '{"pet":0.12,"atk_pct":0.06}', null, null, null, null, null, null),
('packlord_x4', 'packlord', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', -66, -1202, '{packlord_x3}', 'packlord', 55, null, 'ravener', '{"pet":0.09}', null, null, null, null, null, null),
('packlord_x5', 'packlord', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Packlord', 'minor', 66, -1202, '{packlord_x3}', 'packlord', 60, null, 'ravener', '{"atk_pct":0.04}', null, null, null, null, null, null),
('packlord_x6', 'packlord', 1, 63, 'One Howl', 'It starts in one throat.', 'multi', 0, 1, 'branch', 'Packlord', 'keystone', 0, -1292, '{packlord_x4,packlord_x5}', 'packlord', 65, null, 'ravener', '{"atk_pct":0.112,"pet:dmg":0.08,"early:dmg":0.1}', null, null, null, null, null, null),
('gorger_fork_a', 'gorger', 1, 64, 'Big Bites', null, 'multi', 0, 1, 'branch', 'Gorger', 'fork', 248, 58, '{b_ravener_fork}', 'gorger', 20, null, 'ravener', '{"drain:more":0.45}', null, null, null, null, 'gorger_fork', null),
('gorger_fork_b', 'gorger', 1, 65, 'Clean Bones', null, 'multi', 0, 1, 'branch', 'Gorger', 'fork', 314, 58, '{b_ravener_fork}', 'gorger', 20, null, 'ravener', '{"exec:from":0.05,"exec:dmg":0.12}', null, null, null, null, 'gorger_fork', null),
('gorger_n0', 'gorger', 1, 66, 'Gorger', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 476, -231, '{b_ravener_fork,gorger_fork_a,gorger_fork_b}', 'gorger', 20, null, 'ravener', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gorger_k0', 'gorger', 1, 67, 'Gorger', null, 'multi', 0, 1, 'branch', 'Gorger', 'notable', 590, -490, '{gorger_n0}', 'gorger', 20, null, 'ravener', '{"lifesteal":0.05}', null, 'gorger_cap', null, null, null, null),
('gorger_n1', 'gorger', 1, 68, 'Gorger', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 484, -534, '{gorger_k0}', 'gorger', 22, null, 'ravener', '{"lifesteal":0.013}', null, 'gorger_cap', null, null, null, null),
('gorger_m1', 'gorger', 1, 69, 'Never Full', null, 'multi', 0, 1, 'branch', 'Gorger', 'notable', 440, -640, '{gorger_n1}', 'gorger', 20, null, 'ravener', '{"lifesteal":0.035,"hp_pct":0.04}', 'm_never_full', 'gorger_cap', null, null, null, null),
('gorger_x1', 'gorger', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 484, -746, '{gorger_m1}', 'gorger', 28, null, 'ravener', '{"lifesteal":0.02}', null, 'gorger_cap', null, null, null, null),
('gorger_grow', 'gorger', 1, 71, 'Wider Belt', 'You made the last hole yourself.', 'multi', 0, 1, 'branch', 'Gorger', 'grow', 590, -790, '{gorger_x1}', 'gorger', 30, null, 'ravener', '{"hp_pct":0.1}', null, 'gorger_cap', null, null, null, '{"deed":"wins","goal":300,"steps":10}'),
('gorger_x2', 'gorger', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 696, -746, '{gorger_grow}', 'gorger', 32, null, 'ravener', '{"hp_pct":0.06}', null, 'gorger_cap', null, null, null, null),
('gorger_m2', 'gorger', 1, 73, 'Strong Stomach', null, 'multi', 0, 1, 'branch', 'Gorger', 'notable', 740, -640, '{gorger_x2}', 'gorger', 25, null, 'ravener', '{"tenacity":0.06,"lifesteal":0.02}', 'm_strong_stomach', 'gorger_cap', null, null, null, null),
('gorger_n2', 'gorger', 1, 74, 'Gorger', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 696, -534, '{gorger_m2,gorger_k0}', 'gorger', 25, null, 'ravener', '{"hp_pct":0.05}', null, 'gorger_cap', null, null, null, null),
('gorger_cap', 'gorger', 1, 75, 'Bottomless', null, 'multi', 0, 1, 'branch', 'Gorger', 'keystone', 590, -640, '{gorger_k0,gorger_grow}', 'gorger', 35, null, 'ravener', '{"hp_pct":0.2}', null, null, '{"kill:heal":0.07}', 8, null, null),
('gorger_x3', 'gorger', 1, 76, 'Seconds', 'You did not ask. They did not argue.', 'multi', 0, 1, 'branch', 'Gorger', 'notable', 590, -908, '{gorger_grow}', 'gorger', 50, null, 'ravener', '{"lifesteal":0.04,"hp_pct":0.08}', null, null, null, null, null, null),
('gorger_x4', 'gorger', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 524, -992, '{gorger_x3}', 'gorger', 55, null, 'ravener', '{"lifesteal":0.02}', null, null, null, null, null, null),
('gorger_x5', 'gorger', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Gorger', 'minor', 656, -992, '{gorger_x3}', 'gorger', 60, null, 'ravener', '{"hp_pct":0.06}', null, null, null, null, null, null),
('gorger_x6', 'gorger', 1, 79, 'The Table Too', 'It was oak. It was fine.', 'multi', 0, 1, 'branch', 'Gorger', 'keystone', 590, -1082, '{gorger_x4,gorger_x5}', 'gorger', 65, null, 'ravener', '{"hp_pct":0.15,"crit:heal":0.03}', null, null, null, null, null, null),
('broodmother_fork_a', 'broodmother', 1, 80, 'Let Them Grow', null, 'multi', 0, 1, 'branch', 'Broodmother', 'fork', 445, 320, '{b_ravener_fork}', 'broodmother', 20, null, 'ravener', '{"summon:turns":2}', null, null, null, null, 'broodmother_fork', null),
('broodmother_fork_b', 'broodmother', 1, 81, 'Let Them Bite', null, 'multi', 0, 1, 'branch', 'Broodmother', 'fork', 511, 320, '{b_ravener_fork}', 'broodmother', 20, null, 'ravener', '{"dot:power":0.2,"pet:dmg":0.06}', null, null, null, null, 'broodmother_fork', null),
('broodmother_n0', 'broodmother', 1, 82, 'Broodmother', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 814, 247, '{b_ravener_fork,broodmother_fork_a,broodmother_fork_b}', 'broodmother', 20, null, 'ravener', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('broodmother_k0', 'broodmother', 1, 83, 'Broodmother', null, 'multi', 0, 1, 'branch', 'Broodmother', 'notable', 1010, 110, '{broodmother_n0}', 'broodmother', 20, null, 'ravener', '{"pet":0.3}', null, 'broodmother_cap', null, null, null, null),
('broodmother_n1', 'broodmother', 1, 84, 'Broodmother', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 904, 66, '{broodmother_k0}', 'broodmother', 22, null, 'ravener', '{"pet":0.075}', null, 'broodmother_cap', null, null, null, null),
('broodmother_m1', 'broodmother', 1, 85, 'Warm Clutch', null, 'multi', 0, 1, 'branch', 'Broodmother', 'notable', 860, -40, '{broodmother_n1}', 'broodmother', 20, null, 'ravener', '{"pet":0.125,"dmg_poison":0.05}', 'm_warm_clutch', 'broodmother_cap', null, null, null, null),
('broodmother_x1', 'broodmother', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 904, -146, '{broodmother_m1}', 'broodmother', 28, null, 'ravener', '{"pet":0.09}', null, 'broodmother_cap', null, null, null, null),
('broodmother_grow', 'broodmother', 1, 87, 'Shed Skins', 'Small ones. You keep them in a tin.', 'multi', 0, 1, 'branch', 'Broodmother', 'grow', 1010, -190, '{broodmother_x1}', 'broodmother', 30, null, 'ravener', '{"dmg_poison":0.12}', null, 'broodmother_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('broodmother_x2', 'broodmother', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 1116, -146, '{broodmother_grow}', 'broodmother', 32, null, 'ravener', '{"hp_pct":0.06}', null, 'broodmother_cap', null, null, null, null),
('broodmother_m2', 'broodmother', 1, 89, 'Many Mouths', null, 'multi', 0, 1, 'branch', 'Broodmother', 'notable', 1160, -40, '{broodmother_x2}', 'broodmother', 25, null, 'ravener', '{"pet":0.1,"lifesteal":0.02}', 'm_many_mouths', 'broodmother_cap', null, null, null, null),
('broodmother_n2', 'broodmother', 1, 90, 'Broodmother', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 1116, 66, '{broodmother_m2,broodmother_k0}', 'broodmother', 25, null, 'ravener', '{"hp_pct":0.05}', null, 'broodmother_cap', null, null, null, null),
('broodmother_cap', 'broodmother', 1, 91, 'Mother of Many', null, 'multi', 0, 1, 'branch', 'Broodmother', 'keystone', 1010, -40, '{broodmother_k0,broodmother_grow}', 'broodmother', 35, null, 'ravener', '{"hp_pct":0.2}', null, null, '{"pet:dmg":0.08}', 8, null, null),
('broodmother_x3', 'broodmother', 1, 92, 'Every One Has a Name', 'You do not mix them up. They do.', 'multi', 0, 1, 'branch', 'Broodmother', 'notable', 1010, -308, '{broodmother_grow}', 'broodmother', 50, null, 'ravener', '{"pet":0.12,"hp_pct":0.08}', null, null, null, null, null, null),
('broodmother_x4', 'broodmother', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 944, -392, '{broodmother_x3}', 'broodmother', 55, null, 'ravener', '{"pet":0.09}', null, null, null, null, null, null),
('broodmother_x5', 'broodmother', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Broodmother', 'minor', 1076, -392, '{broodmother_x3}', 'broodmother', 60, null, 'ravener', '{"hp_pct":0.06}', null, null, null, null, null, null),
('broodmother_x6', 'broodmother', 1, 95, 'They Come Home', 'Always hungry. Always all of them.', 'multi', 0, 1, 'branch', 'Broodmother', 'keystone', 1010, -482, '{broodmother_x4,broodmother_x5}', 'broodmother', 65, null, 'ravener', '{"hp_pct":0.15,"kill:mana":0.1,"pet:dmg":0.06}', null, null, null, null, null, null),
('b_doppelganger_root', null, 1, 0, 'Doppelganger', 'You become the one you fight. Likeness grows every turn and with every special move you see, and makes its blows softer. At full Likeness your next Echo is a perfect copy: harder, and it clashes with any special move. In the ring you repeat a rival''s last skill.', 'multi', 0, 1, 'branch', 'Doppelganger', 'start', 0, 905, '{}', null, 10, null, 'doppelganger', '{}', null, null, null, null, null, null),
('b_doppelganger_t1', null, 1, 1, 'Doppelganger', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'minor', 0, 745, '{b_doppelganger_root}', null, 10, null, 'doppelganger', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doppelganger_t2', null, 1, 2, 'Many Shapes', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'notable', 0, 625, '{b_doppelganger_t1}', null, 10, null, 'doppelganger', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_many_shapes', null, null, null, null, null),
('b_doppelganger_fork_a', null, 1, 3, 'Good Listener', 'Four things about a person are enough.', 'multi', 0, 1, 'branch', 'Doppelganger', 'fork', -33, 475, '{b_doppelganger_t2}', null, 12, null, 'doppelganger', '{"likeness:need":1}', null, null, null, null, 'b_doppelganger_fork', null),
('b_doppelganger_fork_b', null, 1, 4, 'Better Than the Original', 'They asked which one was real. You voted.', 'multi', 0, 1, 'branch', 'Doppelganger', 'fork', 33, 475, '{b_doppelganger_t2}', null, 12, null, 'doppelganger', '{"likeness:copy":0.25}', null, null, null, null, 'b_doppelganger_fork', null),
('b_doppelganger_fork', null, 1, 5, 'Doppelganger', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'minor', 0, 335, '{b_doppelganger_t2,b_doppelganger_fork_a,b_doppelganger_fork_b}', null, 10, null, 'doppelganger', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_doppelganger_m_borrowed_years', null, 1, 6, 'Borrowed Years', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'notable', -350, 635, '{b_doppelganger_t1}', null, 10, null, 'doppelganger', '{"hp_pct":0.075,"regen":0.005}', 'm_borrowed_years', null, null, null, null, null),
('b_doppelganger_m_no_face_of_my_own', null, 1, 7, 'No Face of My Own', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'curse', 355, 530, '{b_doppelganger_t2}', null, 15, null, 'doppelganger', '{"crit":0.03,"crit_dmg":0.15,"res_all":-0.03}', 'm_no_face_of_my_own', null, null, null, null, null),
('b_doppelganger_m_field_notes', null, 1, 8, 'Field Notes', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'notable', -355, 390, '{b_doppelganger_t2}', null, 25, null, 'doppelganger', '{"xp_pct":0.05,"loot_pct":0.125,"gold_pct":0.075}', 'm_field_notes', null, null, null, null, null),
('b_doppelganger_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Doppelganger', 'graft', 350, 370, '{b_doppelganger_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'doppelganger', '{}', null, null, null, null, null, null),
('b_doppelganger_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'minor', 0, 1090, '{b_doppelganger_root}', null, 40, null, 'doppelganger', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doppelganger_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Doppelganger', 'notable', -270, 1190, '{b_doppelganger_d1}', null, 44, null, 'doppelganger', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_doppelganger_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Doppelganger', 'minor', -450, 1262, '{b_doppelganger_d2}', null, 48, null, 'doppelganger', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_doppelganger_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Doppelganger', 'notable', -640, 1300, '{b_doppelganger_d3}', null, 55, null, 'doppelganger', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_doppelganger_combo', null, 1, 14, 'Finish Their Sentence', 'They hate that.', 'multi', 0, 1, 'branch', 'Doppelganger', 'combo', 270, 1190, '{b_doppelganger_d1}', null, 40, null, 'doppelganger', '{"ans:pow":0.3,"combo:mana":0.03}', null, null, null, null, null, null),
('b_doppelganger_curse', null, 1, 15, 'No Mirror Knows You', 'You looked for a while. It looked for you too.', 'multi', 0, 1, 'branch', 'Doppelganger', 'curse', 620, 1290, '{b_doppelganger_combo}', null, 50, null, 'doppelganger', '{"skill_pct":0.24,"hp_pct":-0.15}', null, null, null, null, null, null),
('copycat_fork_a', 'copycat', 1, 16, 'By Heart', null, 'multi', 0, 1, 'branch', 'Copycat', 'fork', -511, 320, '{b_doppelganger_fork}', 'copycat', 20, null, 'doppelganger', '{"skill:again":0.1}', null, null, null, null, 'copycat_fork', null),
('copycat_fork_b', 'copycat', 1, 17, 'By Ear', null, 'multi', 0, 1, 'branch', 'Copycat', 'fork', -445, 320, '{b_doppelganger_fork}', 'copycat', 20, null, 'doppelganger', '{"echo:dmg":0.16}', null, null, null, null, 'copycat_fork', null),
('copycat_n0', 'copycat', 1, 18, 'Copycat', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -814, 247, '{b_doppelganger_fork,copycat_fork_a,copycat_fork_b}', 'copycat', 20, null, 'doppelganger', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('copycat_k0', 'copycat', 1, 19, 'Copycat', null, 'multi', 0, 1, 'branch', 'Copycat', 'notable', -1010, 110, '{copycat_n0}', 'copycat', 20, null, 'doppelganger', '{"skill_pct":0.15}', null, 'copycat_cap', null, null, null, null),
('copycat_n1', 'copycat', 1, 20, 'Copycat', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -1116, 66, '{copycat_k0}', 'copycat', 22, null, 'doppelganger', '{"skill_pct":0.038}', null, 'copycat_cap', null, null, null, null),
('copycat_m1', 'copycat', 1, 21, 'Quick Fingers', null, 'multi', 0, 1, 'branch', 'Copycat', 'notable', -1160, -40, '{copycat_n1}', 'copycat', 20, null, 'doppelganger', '{"skill_pct":0.1,"crit":0.015}', 'm_quick_fingers', 'copycat_cap', null, null, null, null),
('copycat_x1', 'copycat', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -1116, -146, '{copycat_m1}', 'copycat', 28, null, 'doppelganger', '{"skill_pct":0.06}', null, 'copycat_cap', null, null, null, null),
('copycat_grow', 'copycat', 1, 23, 'Full Notebook', 'You had to buy a second one.', 'multi', 0, 1, 'branch', 'Copycat', 'grow', -1010, -190, '{copycat_x1}', 'copycat', 30, null, 'doppelganger', '{"skill_pct":0.08}', null, 'copycat_cap', null, null, null, '{"deed":"combos","goal":120,"steps":8}'),
('copycat_x2', 'copycat', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -904, -146, '{copycat_grow}', 'copycat', 32, null, 'doppelganger', '{"crit":0.024}', null, 'copycat_cap', null, null, null, null),
('copycat_m2', 'copycat', 1, 25, 'Good Ear', null, 'multi', 0, 1, 'branch', 'Copycat', 'notable', -860, -40, '{copycat_x2}', 'copycat', 25, null, 'doppelganger', '{"skill_pct":0.06,"dodge":0.02}', 'm_good_ear', 'copycat_cap', null, null, null, null),
('copycat_n2', 'copycat', 1, 26, 'Copycat', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -904, 66, '{copycat_m2,copycat_k0}', 'copycat', 25, null, 'doppelganger', '{"crit":0.02}', null, 'copycat_cap', null, null, null, null),
('copycat_cap', 'copycat', 1, 27, 'Perfect Memory', null, 'multi', 0, 1, 'branch', 'Copycat', 'keystone', -1010, -40, '{copycat_k0,copycat_grow}', 'copycat', 35, null, 'doppelganger', '{"crit":0.08}', null, null, '{"clash:mana":0.08}', 8, null, null),
('copycat_x3', 'copycat', 1, 28, 'You Did It First', 'They will not remember it that way.', 'multi', 0, 1, 'branch', 'Copycat', 'notable', -1010, -308, '{copycat_grow}', 'copycat', 50, null, 'doppelganger', '{"skill_pct":0.08,"crit":0.04}', null, null, null, null, null, null),
('copycat_x4', 'copycat', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -1076, -392, '{copycat_x3}', 'copycat', 55, null, 'doppelganger', '{"skill_pct":0.06}', null, null, null, null, null, null),
('copycat_x5', 'copycat', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Copycat', 'minor', -944, -392, '{copycat_x3}', 'copycat', 60, null, 'doppelganger', '{"crit":0.024}', null, null, null, null, null, null),
('copycat_x6', 'copycat', 1, 31, 'Whose Move Was That', 'Yours now.', 'multi', 0, 1, 'branch', 'Copycat', 'keystone', -1010, -482, '{copycat_x4,copycat_x5}', 'copycat', 65, null, 'doppelganger', '{"crit":0.06,"skill:again":0.08}', null, null, null, null, null, null),
('facestealer_fork_a', 'facestealer', 1, 32, 'Keep the Face', null, 'multi', 0, 1, 'branch', 'Facestealer', 'fork', -314, 58, '{b_doppelganger_fork}', 'facestealer', 20, null, 'doppelganger', '{"weak:turns":1,"weak:taken":-0.05}', null, null, null, null, 'facestealer_fork', null),
('facestealer_fork_b', 'facestealer', 1, 33, 'Keep the Teeth', null, 'multi', 0, 1, 'branch', 'Facestealer', 'fork', -248, 58, '{b_doppelganger_fork}', 'facestealer', 20, null, 'doppelganger', '{"weak:dmg":0.12}', null, null, null, null, 'facestealer_fork', null),
('facestealer_n0', 'facestealer', 1, 34, 'Facestealer', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -476, -231, '{b_doppelganger_fork,facestealer_fork_a,facestealer_fork_b}', 'facestealer', 20, null, 'doppelganger', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('facestealer_k0', 'facestealer', 1, 35, 'Facestealer', null, 'multi', 0, 1, 'branch', 'Facestealer', 'notable', -590, -490, '{facestealer_n0}', 'facestealer', 20, null, 'doppelganger', '{"weaken":0.12}', null, 'facestealer_cap', null, null, null, null),
('facestealer_n1', 'facestealer', 1, 36, 'Facestealer', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -696, -534, '{facestealer_k0}', 'facestealer', 22, null, 'doppelganger', '{"weaken":0.03}', null, 'facestealer_cap', null, null, null, null),
('facestealer_m1', 'facestealer', 1, 37, 'Borrowed Smile', null, 'multi', 0, 1, 'branch', 'Facestealer', 'notable', -740, -640, '{facestealer_n1}', 'facestealer', 20, null, 'doppelganger', '{"weaken":0.05,"skill_pct":0.05}', 'm_borrowed_smile', 'facestealer_cap', null, null, null, null),
('facestealer_x1', 'facestealer', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -696, -746, '{facestealer_m1}', 'facestealer', 28, null, 'doppelganger', '{"weaken":0.048}', null, 'facestealer_cap', null, null, null, null),
('facestealer_grow', 'facestealer', 1, 39, 'Row of Hooks', 'One face on each. The last hook is empty.', 'multi', 0, 1, 'branch', 'Facestealer', 'grow', -590, -790, '{facestealer_x1}', 'facestealer', 30, null, 'doppelganger', '{"weaken":0.06}', null, 'facestealer_cap', null, null, null, '{"deed":"close","goal":30,"steps":6}'),
('facestealer_x2', 'facestealer', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -484, -746, '{facestealer_grow}', 'facestealer', 32, null, 'doppelganger', '{"skill_pct":0.06}', null, 'facestealer_cap', null, null, null, null),
('facestealer_m2', 'facestealer', 1, 41, 'Drawer of Faces', null, 'multi', 0, 1, 'branch', 'Facestealer', 'notable', -440, -640, '{facestealer_x2}', 'facestealer', 25, null, 'doppelganger', '{"weaken":0.03,"res_all":0.04}', 'm_drawer_of_faces', 'facestealer_cap', null, null, null, null),
('facestealer_n2', 'facestealer', 1, 42, 'Facestealer', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -484, -534, '{facestealer_m2,facestealer_k0}', 'facestealer', 25, null, 'doppelganger', '{"skill_pct":0.05}', null, 'facestealer_cap', null, null, null, null),
('facestealer_cap', 'facestealer', 1, 43, 'Nobody You Know', null, 'multi', 0, 1, 'branch', 'Facestealer', 'keystone', -590, -640, '{facestealer_k0,facestealer_grow}', 'facestealer', 35, null, 'doppelganger', '{"skill_pct":0.2}', null, null, '{"weak:dmg":0.09}', 8, null, null),
('facestealer_x3', 'facestealer', 1, 44, 'Their Mother Waved', 'You waved back.', 'multi', 0, 1, 'branch', 'Facestealer', 'notable', -590, -908, '{facestealer_grow}', 'facestealer', 50, null, 'doppelganger', '{"weaken":0.08,"skill_pct":0.08}', null, null, null, null, null, null),
('facestealer_x4', 'facestealer', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -656, -992, '{facestealer_x3}', 'facestealer', 55, null, 'doppelganger', '{"weaken":0.048}', null, null, null, null, null, null),
('facestealer_x5', 'facestealer', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Facestealer', 'minor', -524, -992, '{facestealer_x3}', 'facestealer', 60, null, 'doppelganger', '{"skill_pct":0.06}', null, null, null, null, null, null),
('facestealer_x6', 'facestealer', 1, 47, 'Which Grave Is Yours', 'You bring flowers to all of them.', 'multi', 0, 1, 'branch', 'Facestealer', 'keystone', -590, -1082, '{facestealer_x4,facestealer_x5}', 'facestealer', 65, null, 'doppelganger', '{"skill_pct":0.15,"first:taken":-0.4,"weak:taken":-0.06}', null, null, null, null, null, null),
('understudy_fork_a', 'understudy', 1, 48, 'Carry Them', null, 'multi', 0, 1, 'branch', 'Understudy', 'fork', -33, -64, '{b_doppelganger_fork}', 'understudy', 20, null, 'doppelganger', '{"heal:shield":0.3}', null, null, null, null, 'understudy_fork', null),
('understudy_fork_b', 'understudy', 1, 49, 'Push Them', null, 'multi', 0, 1, 'branch', 'Understudy', 'fork', 33, -64, '{b_doppelganger_fork}', 'understudy', 20, null, 'doppelganger', '{"bless:dmg":0.12}', null, null, null, null, 'understudy_fork', null),
('understudy_n0', 'understudy', 1, 50, 'Understudy', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', 0, -420, '{b_doppelganger_fork,understudy_fork_a,understudy_fork_b}', 'understudy', 20, null, 'doppelganger', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('understudy_k0', 'understudy', 1, 51, 'Understudy', null, 'multi', 0, 1, 'branch', 'Understudy', 'notable', 0, -700, '{understudy_n0}', 'understudy', 20, null, 'doppelganger', '{"heal_power":0.2}', null, 'understudy_cap', null, null, null, null),
('understudy_n1', 'understudy', 1, 52, 'Understudy', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', -106, -744, '{understudy_k0}', 'understudy', 22, null, 'doppelganger', '{"heal_power":0.05}', null, 'understudy_cap', null, null, null, null),
('understudy_m1', 'understudy', 1, 53, 'Knows Every Part', null, 'multi', 0, 1, 'branch', 'Understudy', 'notable', -150, -850, '{understudy_n1}', 'understudy', 20, null, 'doppelganger', '{"heal_power":0.125,"hp_pct":0.03}', 'm_knows_every_part', 'understudy_cap', null, null, null, null),
('understudy_x1', 'understudy', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', -106, -956, '{understudy_m1}', 'understudy', 28, null, 'doppelganger', '{"heal_power":0.08}', null, 'understudy_cap', null, null, null, null),
('understudy_grow', 'understudy', 1, 55, 'Every Role', 'You know where everyone should stand.', 'multi', 0, 1, 'branch', 'Understudy', 'grow', 0, -1000, '{understudy_x1}', 'understudy', 30, null, 'doppelganger', '{"heal_power":0.12,"ally_hp":0.05}', null, 'understudy_cap', null, null, null, '{"deed":"party","goal":60,"steps":6}'),
('understudy_x2', 'understudy', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', 106, -956, '{understudy_grow}', 'understudy', 32, null, 'doppelganger', '{"hp_pct":0.06}', null, 'understudy_cap', null, null, null, null),
('understudy_m2', 'understudy', 1, 57, 'From the Wings', null, 'multi', 0, 1, 'branch', 'Understudy', 'notable', 150, -850, '{understudy_x2}', 'understudy', 25, null, 'doppelganger', '{"heal_power":0.075,"ally_hp":0.025}', 'm_from_the_wings', 'understudy_cap', null, null, null, null),
('understudy_n2', 'understudy', 1, 58, 'Understudy', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', 106, -744, '{understudy_m2,understudy_k0}', 'understudy', 25, null, 'doppelganger', '{"hp_pct":0.05}', null, 'understudy_cap', null, null, null, null),
('understudy_cap', 'understudy', 1, 59, 'Nobody Noticed', null, 'multi', 0, 1, 'branch', 'Understudy', 'keystone', 0, -850, '{understudy_k0,understudy_grow}', 'understudy', 35, null, 'doppelganger', '{"hp_pct":0.2}', null, null, '{"bless:taken":-0.08}', 8, null, null),
('understudy_x3', 'understudy', 1, 60, 'The Applause Was for Someone Else', 'You clapped too.', 'multi', 0, 1, 'branch', 'Understudy', 'notable', 0, -1118, '{understudy_grow}', 'understudy', 50, null, 'doppelganger', '{"heal_power":0.16,"hp_pct":0.08}', null, null, null, null, null, null),
('understudy_x4', 'understudy', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', -66, -1202, '{understudy_x3}', 'understudy', 55, null, 'doppelganger', '{"heal_power":0.08}', null, null, null, null, null, null),
('understudy_x5', 'understudy', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Understudy', 'minor', 66, -1202, '{understudy_x3}', 'understudy', 60, null, 'doppelganger', '{"hp_pct":0.06}', null, null, null, null, null, null),
('understudy_x6', 'understudy', 1, 63, 'Ready in the Wings', 'Somebody falls. You are already walking.', 'multi', 0, 1, 'branch', 'Understudy', 'keystone', 0, -1292, '{understudy_x4,understudy_x5}', 'understudy', 65, null, 'doppelganger', '{"hp_pct":0.15,"save:once":0.25}', null, null, null, null, null, null),
('nullblade_fork_a', 'nullblade', 1, 64, 'One Cut Only', null, 'multi', 0, 1, 'branch', 'Nullblade', 'fork', 248, 58, '{b_doppelganger_fork}', 'nullblade', 20, null, 'doppelganger', '{"single:dmg":0.14}', null, null, null, null, 'nullblade_fork', null),
('nullblade_fork_b', 'nullblade', 1, 65, 'Quiet Feet', null, 'multi', 0, 1, 'branch', 'Nullblade', 'fork', 314, 58, '{b_doppelganger_fork}', 'nullblade', 20, null, 'doppelganger', '{"evade:dmg":0.3,"dodge":0.02}', null, null, null, null, 'nullblade_fork', null),
('nullblade_n0', 'nullblade', 1, 66, 'Nullblade', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 476, -231, '{b_doppelganger_fork,nullblade_fork_a,nullblade_fork_b}', 'nullblade', 20, null, 'doppelganger', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('nullblade_k0', 'nullblade', 1, 67, 'Nullblade', null, 'multi', 0, 1, 'branch', 'Nullblade', 'notable', 590, -490, '{nullblade_n0}', 'nullblade', 20, null, 'doppelganger', '{"pen":0.1}', null, 'nullblade_cap', null, null, null, null),
('nullblade_n1', 'nullblade', 1, 68, 'Nullblade', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 484, -534, '{nullblade_k0}', 'nullblade', 22, null, 'doppelganger', '{"pen":0.025}', null, 'nullblade_cap', null, null, null, null),
('nullblade_m1', 'nullblade', 1, 69, 'No Sound', null, 'multi', 0, 1, 'branch', 'Nullblade', 'notable', 440, -640, '{nullblade_n1}', 'nullblade', 20, null, 'doppelganger', '{"pen":0.04,"crit":0.02}', 'm_no_sound', 'nullblade_cap', null, null, null, null),
('nullblade_x1', 'nullblade', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 484, -746, '{nullblade_m1}', 'nullblade', 28, null, 'doppelganger', '{"pen":0.035}', null, 'nullblade_cap', null, null, null, null),
('nullblade_grow', 'nullblade', 1, 71, 'Blank Page', 'No notes. No name. No blood on the floor.', 'multi', 0, 1, 'branch', 'Nullblade', 'grow', 590, -790, '{nullblade_x1}', 'nullblade', 30, null, 'doppelganger', '{"pen":0.07}', null, 'nullblade_cap', null, null, null, '{"deed":"clean","goal":30,"steps":6}'),
('nullblade_x2', 'nullblade', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 696, -746, '{nullblade_grow}', 'nullblade', 32, null, 'doppelganger', '{"crit":0.024}', null, 'nullblade_cap', null, null, null, null),
('nullblade_m2', 'nullblade', 1, 73, 'No Trace', null, 'multi', 0, 1, 'branch', 'Nullblade', 'notable', 740, -640, '{nullblade_x2}', 'nullblade', 25, null, 'doppelganger', '{"pen":0.025,"skill_pct":0.06}', 'm_no_trace', 'nullblade_cap', null, null, null, null),
('nullblade_n2', 'nullblade', 1, 74, 'Nullblade', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 696, -534, '{nullblade_m2,nullblade_k0}', 'nullblade', 25, null, 'doppelganger', '{"crit":0.02}', null, 'nullblade_cap', null, null, null, null),
('nullblade_cap', 'nullblade', 1, 75, 'Nothing There', null, 'multi', 0, 1, 'branch', 'Nullblade', 'keystone', 590, -640, '{nullblade_k0,nullblade_grow}', 'nullblade', 35, null, 'doppelganger', '{"crit":0.08}', null, null, '{"crit:mana":0.03}', 8, null, null),
('nullblade_x3', 'nullblade', 1, 76, 'They Heard Nothing', 'That is what they said, the ones who said anything.', 'multi', 0, 1, 'branch', 'Nullblade', 'notable', 590, -908, '{nullblade_grow}', 'nullblade', 50, null, 'doppelganger', '{"pen":0.06,"crit":0.04}', null, null, null, null, null, null),
('nullblade_x4', 'nullblade', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 524, -992, '{nullblade_x3}', 'nullblade', 55, null, 'doppelganger', '{"pen":0.035}', null, null, null, null, null, null),
('nullblade_x5', 'nullblade', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Nullblade', 'minor', 656, -992, '{nullblade_x3}', 'nullblade', 60, null, 'doppelganger', '{"crit":0.024}', null, null, null, null, null, null),
('nullblade_x6', 'nullblade', 1, 79, 'Not Even a Shadow', 'It left. You did not ask it to stay.', 'multi', 0, 1, 'branch', 'Nullblade', 'keystone', 590, -1082, '{nullblade_x4,nullblade_x5}', 'nullblade', 65, null, 'doppelganger', '{"crit":0.06,"first:taken":-0.35,"crit:heal":0.02}', null, null, null, null, null, null),
('echoer_fork_a', 'echoer', 1, 80, 'Near Wall', null, 'multi', 0, 1, 'branch', 'Echoer', 'fork', 445, 320, '{b_doppelganger_fork}', 'echoer', 20, null, 'doppelganger', '{"dot:burst":0.85}', null, null, null, null, 'echoer_fork', null),
('echoer_fork_b', 'echoer', 1, 81, 'Far Wall', null, 'multi', 0, 1, 'branch', 'Echoer', 'fork', 511, 320, '{b_doppelganger_fork}', 'echoer', 20, null, 'doppelganger', '{"dot:turns":2}', null, null, null, null, 'echoer_fork', null),
('echoer_n0', 'echoer', 1, 82, 'Echoer', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 814, 247, '{b_doppelganger_fork,echoer_fork_a,echoer_fork_b}', 'echoer', 20, null, 'doppelganger', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('echoer_k0', 'echoer', 1, 83, 'Echoer', null, 'multi', 0, 1, 'branch', 'Echoer', 'notable', 1010, 110, '{echoer_n0}', 'echoer', 20, null, 'doppelganger', '{"skill_pct":0.15}', null, 'echoer_cap', null, null, null, null),
('echoer_n1', 'echoer', 1, 84, 'Echoer', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 904, 66, '{echoer_k0}', 'echoer', 22, null, 'doppelganger', '{"skill_pct":0.038}', null, 'echoer_cap', null, null, null, null),
('echoer_m1', 'echoer', 1, 85, 'Long Corridor', null, 'multi', 0, 1, 'branch', 'Echoer', 'notable', 860, -40, '{echoer_n1}', 'echoer', 20, null, 'doppelganger', '{"dmg_arcane":0.06,"skill_pct":0.05}', 'm_long_corridor', 'echoer_cap', null, null, null, null),
('echoer_x1', 'echoer', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 904, -146, '{echoer_m1}', 'echoer', 28, null, 'doppelganger', '{"skill_pct":0.06}', null, 'echoer_cap', null, null, null, null),
('echoer_grow', 'echoer', 1, 87, 'Old Cellar', 'You shouted into it once. It is still answering.', 'multi', 0, 1, 'branch', 'Echoer', 'grow', 1010, -190, '{echoer_x1}', 'echoer', 30, null, 'doppelganger', '{"dmg_arcane":0.12}', null, 'echoer_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('echoer_x2', 'echoer', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 1116, -146, '{echoer_grow}', 'echoer', 32, null, 'doppelganger', '{"atk_pct":0.04}', null, 'echoer_cap', null, null, null, null),
('echoer_m2', 'echoer', 1, 89, 'Second Voice', null, 'multi', 0, 1, 'branch', 'Echoer', 'notable', 1160, -40, '{echoer_x2}', 'echoer', 25, null, 'doppelganger', '{"skill_pct":0.09,"mregen":0.005}', 'm_second_voice', 'echoer_cap', null, null, null, null),
('echoer_n2', 'echoer', 1, 90, 'Echoer', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 1116, 66, '{echoer_m2,echoer_k0}', 'echoer', 25, null, 'doppelganger', '{"atk_pct":0.038}', null, 'echoer_cap', null, null, null, null),
('echoer_cap', 'echoer', 1, 91, 'The Voice Remains', null, 'multi', 0, 1, 'branch', 'Echoer', 'keystone', 1010, -40, '{echoer_k0,echoer_grow}', 'echoer', 35, null, 'doppelganger', '{"atk_pct":0.15}', null, null, '{"dot:dmg":0.09}', 8, null, null),
('echoer_x3', 'echoer', 1, 92, 'Who Said That', 'You did. On Tuesday.', 'multi', 0, 1, 'branch', 'Echoer', 'notable', 1010, -308, '{echoer_grow}', 'echoer', 50, null, 'doppelganger', '{"skill_pct":0.08,"atk_pct":0.06}', null, null, null, null, null, null),
('echoer_x4', 'echoer', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 944, -392, '{echoer_x3}', 'echoer', 55, null, 'doppelganger', '{"skill_pct":0.06}', null, null, null, null, null, null),
('echoer_x5', 'echoer', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Echoer', 'minor', 1076, -392, '{echoer_x3}', 'echoer', 60, null, 'doppelganger', '{"atk_pct":0.04}', null, null, null, null, null, null),
('echoer_x6', 'echoer', 1, 95, 'Silence, Then You', 'It always comes back a little different.', 'multi', 0, 1, 'branch', 'Echoer', 'keystone', 1010, -482, '{echoer_x4,echoer_x5}', 'echoer', 65, null, 'doppelganger', '{"atk_pct":0.112,"fifth:dmg":0.45}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

update public.perks set fx = '{"a_agi":4}', name = 'Agility' where id = 'w_p8';

update public.perks set fx = '{"a_agi":4}', name = 'Agility' where id = 'w_p9';

update public.perks set fx = '{"a_agi":4}', name = 'Agility' where id = 'w_p10';

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('same_to_you', 'mimic', 1, 'Same to You', 'a blow wounds you', 'You strike back for 65% of your attack and your skills are ready one turn sooner.', 'Same place. Same way. A little harder.', '{hit}', false, 12, 4, 'physical', '{"hit":0.65,"cds":1}'),
('seen_it_before', 'mimic', 2, 'Seen It Before', 'an announced blow comes', 'The blow is halved, a shield worth 12% of your health goes up and the foe is left Marked.', 'The ending was known, so nobody stood there.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"shield":0.12,"opens":"marked"}'),
('play_dead', 'mimic', 3, 'Play Dead', 'a blow would kill you', 'You stay on your feet with 10% health and a shield worth 25%. Once a fight.', 'It was a very good death. Practice helps.', '{death}', false, 24, 999, 'physical', '{"save":0.1,"shield":0.25}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'mimic_'), 'mimic', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('mimic_role_ravener', 'mimic', 'class', 'Bottom of the Bowl', 'Ravener only. More skill damage.', 'skill_dmg', 0.03, 8, 450, 10, 4, 'ravener', null, 19),
('mimic_role_doppelganger', 'mimic', 'class', 'Mirror Practice', 'Doppelganger only. Every cooldown is shorter.', 'cdr', 0.02, 8, 450, 10, 4, 'doppelganger', null, 20),
('study_m_many_shapes', 'mimic', 'class', 'Study: Many Shapes', 'The bonuses of the Many Shapes mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_many_shapes', 20),
('study_m_borrowed_years', 'mimic', 'class', 'Study: Borrowed Years', 'The bonuses of the Borrowed Years mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_borrowed_years', 21),
('study_m_no_face_of_my_own', 'mimic', 'class', 'Study: No Face of My Own', 'The bonuses of the No Face of My Own mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_no_face_of_my_own', 22),
('study_m_field_notes', 'mimic', 'class', 'Study: Field Notes', 'The bonuses of the Field Notes mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_field_notes', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('mimic', 'class', 'Ravener'),
('mimic', 'class2', 'Doppelganger')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('mimic_a', 5, 'drain', 1.7, 1, 0.05, null, 'Second Mouth'),
('mimic_b', 4, 'blow', 1.8, 1, null, null, 'Stolen Trick')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_mimic_a_0', 'class', 'mimic', 0, 'Same Step', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_mimic_a_1', 'class', 'mimic', 1, 'Borrowed Hide', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_mimic_a_2', 'class', 'mimic', 2, 'Bared Teeth', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_mimic_a_3', 'class', 'mimic', 3, 'Smells the Wound', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_mimic_a_4', 'class', 'mimic', 4, 'Shared Meal', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_mimic_a_5', 'class', 'mimic', 5, 'Second Mouth', 'Skill, every 5 turns: a bite for 170% damage that heals you 5%.', 1, 'skill', '{"sk_mimic_a":1}'),
('cls_mimic_a_6', 'class', 'mimic', 6, 'Twice the Animal', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_mimic_b_0', 'class2', 'mimic', 0, 'Your Walk', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_mimic_b_1', 'class2', 'mimic', 1, 'Your Voice', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_mimic_b_2', 'class2', 'mimic', 2, 'Your Eyes', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_mimic_b_3', 'class2', 'mimic', 3, 'Every Fourth One Is Real', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_mimic_b_4', 'class2', 'mimic', 4, 'Knows Where It Hurts', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_mimic_b_5', 'class2', 'mimic', 5, 'Stolen Trick', 'Skill, every 4 turns: does what the foe did last, for 180% damage.', 1, 'skill', '{"sk_mimic_b":1}'),
('cls_mimic_b_6', 'class2', 'mimic', 6, 'Nobody Can Tell', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('masked_stranger', 'Masked Stranger', '🎭', 'archer', 'physical', 'strikes', 0.42, 0.42, 0.3, 0, false, 5, 1250, 330, 'Never says a name, never takes the mask off, and fights exactly like whoever is standing opposite.', 13, 'mimic')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_mimic'), s.city, 'Mimic trainer', s.kind, 'mimic', s.area, s.x + 6, s.y + 0, null, s.sort + 1, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'mimic', 'Mimic trainer', f.kind, 'mimic', f.area, 25, 80, 'A Mimic who was somebody else last week. The lessons are good either way.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 38, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_mimic', 'mimic', 'The Borrowed Trick', 'Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.', 1, 'zone', 'mossy_hollow', 3, 1, 15, 30, true, 1, 'mimic')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('chain', 'Chain blade', 'chain', 2, true, false, 0.03, 0, 0.02, 0, 0, 1, 3, 'Two-handed. A blade on a chain: it hits with Agility from 3 steps, +3% crit, +2% dodge. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 19, 'agi', 0, 0, 0.4, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('chains', 'Chain blades', 'weapon', 'Blades on a chain, for the Mimic.', 28)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_chain_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'chain', t.armor_type, 'chains', t.prof_level,
       0, t.dex, 0, 0, t.spirit, 0, 0, 0, t.req_dex, 0, 0, t.spell_power
  from (values (1, 'Bronze Chain Blade'), (2, 'Iron Chain Blade'), (3, 'Steel Chain Blade'), (4, 'Fenforged Chain Blade'), (5, 'Ashsteel Chain Blade'), (6, 'Stormsteel Chain Blade'), (7, 'Thornsteel Chain Blade'), (8, 'Duskiron Chain Blade'), (9, 'Skyforged Chain Blade'), (10, 'Heartstone Chain Blade')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_mask_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'Somebody else''s face, in good leather.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, t.dex, 0, 0, t.spirit, 0, 0, 0, t.req_dex, 0, 0, t.spell_power
  from (values (1, 'Fox Mask'), (2, 'Badger Mask'), (3, 'Boar Mask'), (4, 'Wolf Mask'), (5, 'Bear Mask'), (6, 'Harpy Mask'), (7, 'Wyvern Mask'), (8, 'Basilisk Mask'), (9, 'Griffon Mask'), (10, 'Wyrm Mask')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, agi, value, flavor, wtype, prof) values
('dock_chain', 'Dock Chain', 'weapon', 'trash', 1, 4, 1, 2, 'A hook, a chain and an idea.', 'chain', 'chains') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, agi, vit, value, flavor, wtype, prof, prof_level, req_agi) values
('rat_catchers_line', 'Rat-Catcher''s Line', 'weapon', 'common', 6, 16, 3, 0, 39, 'Nine small hooks. The ninth is for the rat that knows about the other eight.', 'chain', 'chains', 5, 6),
('ferrymans_hook', 'Ferryman''s Hook', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'It has pulled in boats, nets and one bishop.', 'chain', 'chains', 10, 12),
('kennel_chain', 'Kennel Chain', 'weapon', 'common', 16, 40, 4, 1, 224, 'Whatever was on the other end is not there now.', 'chain', 'chains', 20, 17),
('bell_rope_and_clapper', 'Bell Rope and Clapper', 'weapon', 'uncommon', 26, 67, 7, 1, 632, 'It still wants to ring.', 'chain', 'chains', 40, 28),
('grave_robbers_swing', 'Grave Robber''s Swing', 'weapon', 'common', 21, 52, 5, 1, 373, 'Good for locks. Good for whoever locked them.', 'chain', 'chains', 30, 23),
('the_leash', 'The Leash', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'Hold the handle end. It is important to hold the handle end.', 'chain', 'chains', 50, 33),
('anchors_little_brother', 'Anchor''s Little Brother', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'It dreams of the sea floor.', 'chain', 'chains', 50, 39),
('drawbridge_links', 'Drawbridge Links', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'The bridge is still up. Nobody can get it down now.', 'chain', 'chains', 60, 45),
('twice_broken_chain', 'Twice-Broken Chain', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'Both times by the same prisoner.', 'chain', 'chains', 60, 52),
('censer_of_knives', 'Censer of Knives', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It smells of incense and of something else.', 'chain', 'chains', 70, 58),
('wyrm_tether', 'Wyrm Tether', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'The peg is still in the ground. The rope is here. You do the sums.', 'chain', 'chains', 70, 65),
('the_long_goodbye', 'The Long Goodbye', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'It comes back. They do not.', 'chain', 'chains', 80, 71)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, agi = excluded.agi, vit = excluded.vit, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_agi = excluded.req_agi;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_saltgrave', 'rat_catchers_line', 0.02),
('wreckers_strand', 'ferrymans_hook', 0.02),
('kp_marlford', 'kennel_chain', 0.02),
('kp_brine_drownings', 'bell_rope_and_clapper', 0.02),
('kp_grey_battlefields', 'grave_robbers_swing', 0.02),
('kp_kald_glaciers', 'the_leash', 0.02),
('kp_weepdeep', 'anchors_little_brother', 0.02),
('cp_hollowvia', 'drawbridge_links', 0.02),
('cp_old_mistlands', 'twice_broken_chain', 0.02),
('cp_kesh_fire_pits', 'censer_of_knives', 0.02),
('cp_khar_slag_fields', 'wyrm_tether', 0.02),
('cp_first_grey_halls', 'the_long_goodbye', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_chain'), 'shop_featherhat', 'shop_mask'), s.price, s.sort + 1
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 2, 'leather_' || r.tier, 1), r.gold, r.tier, 980 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_chain') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 20, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_mask') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_chain'), 'shop_featherhat', 'shop_mask') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_chain'), 'shop_featherhat', 'shop_mask'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

-- Hides (18)

insert into public.hides (trait, sort, effects, flavor) values
('shell', 1, '{"start:shield":0.14}', 'You start behind it. So did it.'),
('coward', 2, '{"low:shield":0.18}', 'It ran. You learned when.'),
('phasing', 3, '{"first:taken":-0.6}', 'You are not quite here yet.'),
('frenzy', 4, '{"hurt:dmg":0.28}', 'It hurts. Good.'),
('caller', 5, '{"pet":0.12,"ally:dmg":0.04}', 'You shout in a voice that is not yours. They come anyway.'),
('thorns', 6, '{"thorns":0.25}', 'Nobody hugs you now.'),
('pack_leader', 7, '{"ally:dmg":0.05,"hp_pct":0.05}', 'You walk in front. Nobody asked you to stop.'),
('martyr', 8, '{"save:once":0.25}', 'You were going to burst. You changed your mind.'),
('tenacity', 9, '{"tenacity":0.2,"def_pct":0.06}', 'You have been hit by worse. You wear it.'),
('evasive', 10, '{"dodge":0.06}', 'It was never where they thought. Neither are you.'),
('splitter', 11, '{"double_strike":0.12}', 'For a moment there are two of you. Both of them hit.'),
('unbreakable', 12, '{"any:taken":-0.08}', 'It would not break. It wore out in the end. You will not.'),
('regrowth', 13, '{"regen":0.014}', 'You leave a scar, and in the morning it is gone.'),
('devour', 14, '{"lifesteal":0.06}', 'It eats when you do.'),
('hoarder', 15, '{"gold_pct":0.25,"loot_pct":0.12}', 'It has pockets. You did not expect pockets.'),
('adaptive', 16, '{"res_all":0.09}', 'It remembers fire. It remembers frost. It remembers you.'),
('retribution', 17, '{"ans:pow":0.3}', 'It keeps a list.'),
('enrage', 18, '{"ramp:dmg":0.02}', 'It gets worse the longer you wait.')
on conflict (trait) do update set sort = excluded.sort, effects = excluded.effects, flavor = excluded.flavor;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.cm_top(cm jsonb) returns int language plpgsql immutable set search_path = public as $$
begin
  return case cm ->> 'k' when 'hunger' then 5 + public.cm_x(cm, 'hunger:cap')::int when 'likeness' then greatest(2, 5 - public.cm_x(cm, 'likeness:need')::int) else 5 end;
end $$;
/* More Hunger or Likeness, up to its limit. Leaves every other mechanic alone. */
create or replace function public.cm_feed(cm jsonb, p_n int) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  if cm is null or cm ->> 'k' not in ('hunger', 'likeness') then return cm; end if;
  return cm || jsonb_build_object('n', greatest(public.cm_i(cm, 'n'), least(public.cm_top(cm), public.cm_i(cm, 'n') + p_n)));
end $$;
select pg_temp.patch('public.class_base(text)', 'when ''bard'' then array[3,5,3,5,7,5,2]', 'when ''bard'' then array[3,5,3,5,7,5,2] when ''mimic'' then array[3,7,3,6,6,2,3]');
select pg_temp.patch('public.class_name(text)', 'when ''bard'' then ''Bard''', 'when ''bard'' then ''Bard'' when ''mimic'' then ''Mimic''');
select pg_temp.patch('public.class_weapon(text)', 'when ''bard'' then ''travel_lute''', 'when ''bard'' then ''travel_lute'' when ''mimic'' then ''dock_chain''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''bard'' then 15', 'when ''bard'' then 15 when ''mimic'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''bard'' then 15', 'when ''bard'' then 15 when ''mimic'' then 15');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''bard'' then 10 + c.level * 3', 'when ''bard'' then 10 + c.level * 3 when ''mimic'' then 10 + c.level * 3');
select pg_temp.patch('public.char_stats_calc(uuid)', 'pw := case scale when ''int'' then e_int when ''dex'' then e_dex', 'pw := case scale when ''int'' then e_int when ''agi'' then e_agi when ''dex'' then e_dex');
select pg_temp.patch('public.cm_kind(text, text)', 'when ''skald'' then ''skald''', 'when ''ravener'' then ''hunger'' when ''doppelganger'' then ''likeness''
    when ''skald'' then ''skald''');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''chi'' then jsonb_build_object(''name'', ''Chi''', '    when ''hunger'' then jsonb_build_object(''name'', ''Hunger'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''likeness'' then jsonb_build_object(''name'', ''Likeness'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''chi'' then jsonb_build_object(''name'', ''Chi''');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''song'', ''trick'']', '''song'', ''trick'', ''hunger'', ''likeness'']');
select pg_temp.patch('public.summon_shape(text)', 'when p_name in (''Skeleton Warrior''', 'when p_name in (''Hatchlings'') then ''{"hpf":0.10,"reach":1}''
    when p_name in (''Grown Brood'') then ''{"hpf":0.24,"reach":1,"taunt":true}''
    when p_name in (''Grey Sisters'', ''Howling Pack'') then ''{"hpf":0.18,"reach":1}''
    when p_name in (''Skeleton Warrior''');
insert into public.class_balance (class, dmg, hp) values ('mimic', 1.2, 1) on conflict (class) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Echoes: skills with slots of their own, learned from what you beat
-- ---------------------------------------------------------------------------------------------------------------
/* How many common Echoes a Mimic wears. One great Echo has a slot of its own from level 10. */
create or replace function public.echo_slots(p_level int) returns int language sql immutable as $$
  select 1 + (p_level >= 6)::int + (p_level >= 14)::int + (p_level >= 26)::int
$$;
create or replace function public.echo_great_slots(p_level int) returns int language sql immutable as $$ select (p_level >= 10)::int $$;
create or replace function public.hide_slots(p_level int) returns int language sql immutable as $$ select (p_level >= 10)::int + (p_level >= 30)::int $$;
insert into public.combat_tune (key, val, note) values
  ('clash_x', 1.5, 'an Echo that meets the same move of its foe'),
  ('clash_ring_x', 1.35, 'the same between heroes: against the last skill of the rival'),
  ('hunger_eat', 0.1, 'what an Echo gains from each Hunger it eats'),
  ('likeness_copy', 0.4, 'what a perfect copy gains')
on conflict (key) do nothing;

select pg_temp.patch('public.skill_open(public.characters, public.skills)', '(s.scope = ''class'' and s.class = c.class)', '(s.scope in (''class'', ''echo'') and s.class = c.class)');
select pg_temp.patch('public.equip_skill(text, boolean)', '    select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id
     where cs.character_id = c.id and cs.equipped and cs.skill_id <> p_skill and public.skill_open(c, k);
    if used >= public.skill_slots(c.level) then', '    select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id
     where cs.character_id = c.id and cs.equipped and cs.skill_id <> p_skill and public.skill_open(c, k)
       and (k.scope = ''echo'') = (s.scope = ''echo'') and (s.scope <> ''echo'' or (k.fx ? ''of'') = (s.fx ? ''of''));   /* v0350 */
    if s.scope = ''echo'' then
      if s.min_level > c.level then
        raise exception ''You need level % for %'', s.min_level, s.name using detail = public.err_ev(''e_need_level_for'', jsonb_build_array(s.min_level, s.name));
      elsif s.fx ? ''of'' and used >= public.echo_great_slots(c.level) then
        raise exception ''You can wear one great Echo at a time, from level 10. Take the other one off first'' using detail = public.err_ev(''e_echo_great_slot'', ''[]''::jsonb);
      elsif not s.fx ? ''of'' and used >= public.echo_slots(c.level) then
        raise exception ''You already wear % Echoes. Take one off first'', used using detail = public.err_ev(''e_echo_slots_full'', jsonb_build_array(used));
      end if;
    elsif used >= public.skill_slots(c.level) then');
select pg_temp.patch('public.learn_skill(text)', '  if c.level < s.min_level then raise exception ''You need level % to learn %''', '  if s.scope = ''echo'' then   /* v0350 */
    raise exception ''Nobody teaches an Echo. Live through the move, win the fight, and it is yours'' using detail = public.err_ev(''e_echo_not_taught'', ''[]''::jsonb);
  end if;
  if c.level < s.min_level then raise exception ''You need level % to learn %''');
select pg_temp.patch('public.learn_skill(text)', 'where cs.character_id = c.id and cs.equipped and public.skill_open(c, k);', 'where cs.character_id = c.id and cs.equipped and k.scope <> ''echo'' and public.skill_open(c, k);');
select pg_temp.patch('public.initiate_class(uuid, text)', 's.scope <> ''universal''', 's.scope not in (''universal'', ''echo'') /* v0350: what you learned to do stays learned */');
select pg_temp.patch('public.initiate_class(uuid, text)', '  select count(*) into used from public.character_skills where character_id = cid and equipped;', '  update public.character_skills cs set equipped = false from public.skills s   /* v0350 */
   where s.id = cs.skill_id and cs.character_id = cid and cs.equipped and s.scope = ''echo'' and s.class <> cls;
  select count(*) into used from public.character_skills cs join public.skills s on s.id = cs.skill_id where cs.character_id = cid and cs.equipped and s.scope <> ''echo'';');
select pg_temp.patch('public.initiate_class(uuid, text)', '  -- The class''s weapon, in hand.', '  if cls = ''mimic'' then perform public.echo_learn(cid, array[''pierce''], ''{}'', null); end if;   /* v0350 the first Echo */
  -- The class''s weapon, in hand.');

/* What a Mimic takes away from a won fight: Echoes of the moves it lived through, the hide of every trait the foe had, and the
   great Echo of a last guardian. Worn at once while there is room. Returns how many things were new. */
create or replace function public.echo_learn(cid uuid, p_moves text[], p_traits text[], p_monster text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.skills; h public.hides; n int := 0; used int; can boolean; tn text;
begin
  select * into c from public.characters where id = cid;
  if c.class is distinct from 'mimic' then return 0; end if;
  for s in select k.* from public.skills k where k.scope = 'echo' and k.class = c.class
              and ((not k.fx ? 'of' and k.fx ->> 'echo' = any (coalesce(p_moves, '{}'))) or k.fx ->> 'of' = p_monster)
              and not exists (select 1 from public.character_skills x where x.character_id = cid and x.skill_id = k.id) order by k.sort loop
    select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id
     where cs.character_id = cid and cs.equipped and k.scope = 'echo' and k.class = c.class and (k.fx ? 'of') = (s.fx ? 'of');
    can := s.min_level <= c.level and used < case when s.fx ? 'of' then public.echo_great_slots(c.level) else public.echo_slots(c.level) end;
    insert into public.character_skills (character_id, skill_id, equipped, points_paid) values (cid, s.id, can, 0) on conflict do nothing;
    perform public.write_log(cid, 'level', case when can then format('New in your Echo book: %s. You wear it already.', s.name)
      else format('New in your Echo book: %s. Wear it on the Skills page.', s.name) end);
    n := n + 1;
  end loop;
  for h in select x.* from public.hides x where x.trait = any (coalesce(p_traits, '{}'))
              and not exists (select 1 from public.character_hides y where y.character_id = cid and y.trait = x.trait) order by x.sort loop
    can := c.role = 'ravener' and (select count(*) from public.character_hides where character_id = cid and worn) < public.hide_slots(c.level);
    insert into public.character_hides (character_id, trait, worn) values (cid, h.trait, coalesce(can, false)) on conflict do nothing;
    select t.name into tn from public.monster_traits t where t.id = h.trait;
    perform public.write_log(cid, 'level', format('A new hide for your collection: %s.', tn));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.echo_learn(uuid, text[], text[], text) from public, anon, authenticated;

select pg_temp.patch('public.battle_deeds()', '  perform public.deeds_add(new.character_id, o);', '  if new.hero ->> ''class'' = ''mimic'' then   /* v0350 */
    perform public.echo_learn(new.character_id, array(select jsonb_array_elements_text(coalesce(new.m_state -> ''sn'', ''[]''::jsonb))),
      (select m.traits from public.monsters m where m.id = new.monster_id), new.monster_id);
  end if;
  perform public.deeds_add(new.character_id, o);');
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', '  perform public.gear_feed(cid, n);', '  if c.class = ''mimic'' then perform public.echo_learn(cid, case when n >= 2 then m.moves end, m.traits, mid); end if;   /* v0350 */
  perform public.gear_feed(cid, n);');

/* Hides: worn by a Ravener only. */
create or replace function public.hide_magic(cid uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select jsonb_object_agg(z.k, z.v) from (
    select e.key k, sum((e.value #>> '{}')::numeric) v from public.character_hides ch join public.characters c on c.id = ch.character_id
      join public.hides h on h.trait = ch.trait cross join lateral jsonb_each(h.effects) e
     where ch.character_id = cid and ch.worn and c.role = 'ravener' group by e.key) z), '{}'::jsonb);
end $$;
select pg_temp.patch('public.perk_bonus_map(uuid)', 'from jsonb_each(public.gear_magic(cid)) e', 'from jsonb_each(public.gear_magic(cid)) e
      union all   -- v0.35.0: hides
      select e.key, (e.value #>> ''{}'')::numeric from jsonb_each(public.hide_magic(cid)) e');
select pg_temp.patch('public.perk_bonus_v0110_each(uuid, text)', '+ coalesce((public.gear_magic(cid) ->> eff)::numeric, 0)', '+ coalesce((public.hide_magic(cid) ->> eff)::numeric, 0)   /* v0350 */
       + coalesce((public.gear_magic(cid) ->> eff)::numeric, 0)');

create or replace function public.hide_wear(p_trait text, p_worn boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); n int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  if c.role is distinct from 'ravener' then raise exception 'Only a Ravener wears hides' using detail = public.err_ev('e_hide_ravener', '[]'::jsonb); end if;
  if not exists (select 1 from public.character_hides where character_id = c.id and trait = p_trait) then
    raise exception 'You do not have that hide' using detail = public.err_ev('e_hide_unknown', '[]'::jsonb);
  end if;
  if p_worn then
    select count(*) into n from public.character_hides where character_id = c.id and worn and trait <> p_trait;
    if n >= public.hide_slots(c.level) then
      raise exception 'You can wear % hides at your level. Take one off first', public.hide_slots(c.level) using detail = public.err_ev('e_hide_slots', jsonb_build_array(public.hide_slots(c.level)));
    end if;
  end if;
  update public.character_hides set worn = p_worn where character_id = c.id and trait = p_trait;
end $$;
revoke execute on function public.hide_wear(text, boolean) from public, anon;
grant execute on function public.hide_wear(text, boolean) to authenticated;
insert into public.play_rules (fn, kind) values ('hide_wear', 'act') on conflict (fn) do update set kind = excluded.kind;
select pg_temp.patch('public.get_my_state_core()', '    ''tune'', public.tune_map(c.id),', '    ''hides'', (select json_object_agg(h.trait, h.worn) from public.character_hides h where h.character_id = c.id),   /* v0350 */
    ''tune'', public.tune_map(c.id),');

-- The staff test lab: a Mimic made there has the whole book.
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', '    mx := public.skill_slots(c.level);', '    if c.class = ''mimic'' then   /* v0350 */
      perform public.echo_learn(c.id, array(select k.fx ->> ''echo'' from public.skills k where k.scope = ''echo'' and not k.fx ? ''of''), array(select h.trait from public.hides h), null);
    end if;
    mx := public.skill_slots(c.level);');
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', 'and not k.equipped order by', 'and not k.equipped and s.scope <> ''echo'' order by');
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', '(select count(*) from public.character_skills where character_id = c.id and equipped) >= mx',
  '(select count(*) from public.character_skills k join public.skills s on s.id = k.skill_id where k.character_id = c.id and k.equipped and s.scope <> ''echo'') >= mx');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Hunger, Likeness and what an Echo takes from them
-- ---------------------------------------------------------------------------------------------------------------
/* What the next Echo gets: {cm: what is left, x: how much harder, n: Hunger eaten, heal: health back, full: a perfect copy}. */
create or replace function public.echo_charge(cm jsonb) returns jsonb language plpgsql stable set search_path = public as $$
declare n int := public.cm_i(cm, 'n');
begin
  if cm ->> 'k' = 'hunger' and n > 0 then
    return jsonb_build_object('cm', cm || jsonb_build_object('n', least(n, public.cm_x(cm, 'hunger:keep')::int)), 'x', 1 + public.ct('hunger_eat') * n, 'n', n, 'heal', 0.02 * n);
  elsif cm ->> 'k' = 'likeness' and n >= public.cm_top(cm) then
    return jsonb_build_object('cm', cm || '{"n": 0}', 'x', 1 + public.ct('likeness_copy') + public.cm_x(cm, 'likeness:copy'), 'full', true);
  end if;
  return null;
end $$;
/* A skill made stronger (or weaker) as a whole. Blessings, curses and marks move half as much, and never past 60%. */
create or replace function public.skill_scaled(s public.skills, x numeric) returns public.skills language plpgsql immutable set search_path = public as $$
declare h numeric := 1 + (x - 1) / 2;
begin
  if x = 1 then return s; end if;
  s.mult := round(s.mult * x, 4); s.exec_mult := round(s.exec_mult * x, 4); s.dot_pct := round(s.dot_pct * x, 4);
  s.heal_pct := round(s.heal_pct * x, 4); s.shield_pct := round(s.shield_pct * x, 4); s.mana_pct := round(s.mana_pct * x, 4);
  if s.weak_turns > 0 then s.weak_pct := greatest(s.weak_pct, least(0.6, round(s.weak_pct * h, 4))); end if;
  if s.buff_turns > 0 then s.buff_add := round(s.buff_add * h, 4); end if;
  if s.fx ? 'mark' then s.fx := s.fx || jsonb_build_object('mark', jsonb_build_array(round((s.fx -> 'mark' ->> 0)::numeric * h, 3), s.fx -> 'mark' -> 1)); end if;
  if s.fx ? 'counter' then s.fx := s.fx || jsonb_build_object('counter', round((s.fx ->> 'counter')::numeric * x, 3)); end if;
  return s;
end $$;

select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  if cm ->> ''c'' = ''necromancer'' and (coalesce', '  cm := public.cm_feed(cm, 1);   /* v0350: Hunger and Likeness grow by themselves */
  if cm ->> ''c'' = ''necromancer'' and (coalesce');
select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if k = ''hex'' then m := m * (1 + 0.04 * n); end if;', '  if k = ''hex'' then m := m * (1 + 0.04 * n); end if;
  if k = ''hunger'' then m := m * (1 + 0.03 * n); end if;   /* v0350 */');
select pg_temp.patch('public.cm_taken(jsonb)', 'when cm ->> ''k'' = ''grit'' then', 'when cm ->> ''k'' = ''likeness'' then 1 - 0.03 * public.cm_i(cm, ''n'') /* v0350 */ when cm ->> ''k'' = ''grit'' then');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ->> ''k'' = ''grit'' and sk.mult > 0', '    when cm ->> ''k'' = ''likeness'' and sk.fx ? ''echo'' and sk.mult > 0 and public.cm_i(cm, ''n'') >= public.cm_top(cm) then 75   /* v0350 */
    when cm ->> ''k'' = ''hunger'' and sk.fx ? ''echo'' and sk.mult > 0 and public.cm_i(cm, ''n'') >= 4 then 70
    when cm ->> ''k'' = ''grit'' and sk.mult > 0');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', 's.fx ? ''song'' or s.fx ? ''finale''', 's.fx ? ''song'' or s.fx ? ''finale'' or s.fx ? ''echo'' /* v0350 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The foe's special move, and an Echo that meets it
-- ---------------------------------------------------------------------------------------------------------------
/* The special move the foe is about to make this turn, or null. A wind-up and the blow that follows it are one move. */
create or replace function public.foe_move(b public.battles) returns text language plpgsql immutable set search_path = public as $$
declare ms jsonb := coalesce(b.m_state, '{}'::jsonb); mv text := ms ->> 'next';
begin
  if coalesce((ms ->> 'rising')::boolean, false) or (ms ->> 'cl')::int = b.turn or (ms -> 'po' ->> 'k')::int = b.turn then return null; end if;
  if mv is null and b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0 and coalesce((ms ->> 'seal')::int, 0) < b.turn then return 'heavy'; end if;
  return case mv when 'unleash' then 'windup' else mv end;
end $$;
/* The move a monster is about to make (or made last) as an Echo of this skill's own. */
create or replace function public.echo_borrow(sk public.skills, mv text, x numeric, w jsonb) returns public.skills
language plpgsql stable security definer set search_path = public as $$
declare e public.skills;
begin
  select * into e from public.skills where id = 'ec_' || mv;
  if e.id is null then return sk; end if;
  e := public.skill_scaled(public.skill_tune(e, w), x);
  e.id := sk.id; e.name := sk.name; e.mana := sk.mana; e.cooldown := sk.cooldown; e.scope := sk.scope; e.role := sk.role; e.class := sk.class; e.min_level := sk.min_level;
  return e;
end $$;

do $$ begin
  if to_regprocedure('public.battle_use_skill_v0349(public.battles, public.skills)') is null then
    alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0349;
  end if;
  if to_regprocedure('public.battle_monster_strike_v0349(public.battles)') is null then
    alter function public.battle_monster_strike(public.battles) rename to battle_monster_strike_v0349;
  end if;
  if to_regprocedure('public.pvp_use_skill_v0349(public.pvp_fights, integer, integer, public.skills)') is null then
    alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0349;
  end if;
end $$;

create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare fx jsonb := coalesce(sk.fx, '{}'::jsonb); web jsonb := b.hero -> 'web'; mv text; ch jsonb; x numeric := 1; met boolean := false; full_ boolean := false;
        pen0 jsonb; sig text; same boolean; n int; tn int := b.turn; ename text; nm text;
begin
  if b.status <> 'active' or not fx ?| array['echo', 'borrow', 'pierce', 'seal', 'mark', 'counter', 'hold', 'rewind', 'feed', 'cleanse'] then
    return public.battle_use_skill_v0349(b, sk);
  end if;
  mv := public.foe_move(b);
  if fx ? 'borrow' then
    sk := public.echo_borrow(sk, coalesce(mv, b.m_state ->> 'lm'), (fx ->> 'borrow')::numeric, web -> 'w'); fx := sk.fx;
    if fx ? 'echo' then
      ename := 'ec_' || (fx ->> 'echo'); select k.name into ename from public.skills k where k.id = ename;
      b.log := b.log || public.log_ev(tn, 'hero', 'l_echo_borrow', jsonb_build_array(sk.name, ename), format('%s: you do what it does. %s.', sk.name, ename));
    end if;
  end if;
  if fx ? 'echo' then
    ch := public.echo_charge(public.b_cm(b));
    if ch is not null then
      full_ := coalesce((ch ->> 'full')::boolean, false);
      x := (ch ->> 'x')::numeric; b := public.b_cm_set(b, ch -> 'cm');
      if full_ then b.log := b.log || public.log_ev(tn, 'hero', 'l_echo_copy', jsonb_build_array(round((x - 1) * 100)), format('A perfect copy: +%s%%.', round((x - 1) * 100)));
      else b.log := b.log || public.log_ev(tn, 'hero', 'l_echo_eats', jsonb_build_array(ch ->> 'n', round((x - 1) * 100)), format('The Echo eats %s Hunger: +%s%%.', ch ->> 'n', round((x - 1) * 100))); end if;
    end if;
    x := x * (1 + public.soft_log(public.when_n(web, 'echo:dmg'), 1));
    met := mv is not null and not b.stunned and (full_ or mv = fx ->> 'echo');
    if met then
      x := x * public.ct('clash_x'); nm := public.mthe(b);
      b.m_state := (b.m_state - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', tn, 'lm', mv, 'sn', public.seen_with(b.m_state -> 'sn', mv));
      b.log := b.log || public.log_ev(tn, 'hero', 'l_clash', jsonb_build_array(sk.name, nm), format('Clash! %s meets the move head on. %s loses it, and its strike with it.', sk.name, nm));
    end if;
    sk := public.skill_scaled(sk, x); fx := sk.fx;
  end if;
  if fx ? 'pierce' then
    pen0 := jsonb_build_object('pen', b.hero -> 'pen', 'spen', b.hero -> 'spen'); b.hero := b.hero || '{"pen": 99, "spen": 99}';
  end if;
  sig := public.battle_front_sig(b);

  b := public.battle_use_skill_v0349(b, sk);

  if pen0 is not null then b.hero := b.hero || pen0; end if;
  if (ch ->> 'heal')::numeric > 0 and b.hero_hp > 0 then b := public.cm_apply(b, jsonb_build_array(jsonb_build_object('t', 'heal', 'p', ch -> 'heal'))); end if;
  if fx ? 'cleanse' then b := public.cm_apply(b, '[{"t": "cleanse"}]'); end if;
  if fx ? 'feed' and public.b_cm(b) is not null then b := public.b_cm_set(b, public.cm_feed(public.b_cm(b), (fx ->> 'feed')::int)); end if;
  if fx ? 'rewind' then
    b.skill_cds := coalesce((select jsonb_object_agg(key, case when key like 'ec\_%' then greatest(0, value::int - (fx ->> 'rewind')::int) else value::int end) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  end if;
  if b.status <> 'active' then return b; end if;
  if met and web ? 'w' then b := public.web_gift(b, 'clash'); end if;
  if fx ? 'counter' then b.h_state := b.h_state || jsonb_build_object('ctr', jsonb_build_object('p', fx -> 'counter', 't', tn, 'n', 0)); end if;
  if fx ? 'hold' then b.swings_left := least(b.swings_left, 0); end if;
  same := public.battle_front_sig(b) = sig;
  if not same then return b; end if;
  if fx ? 'seal' then
    n := greatest(1, (fx ->> 'seal')::int - public.ms_has(b.m_state, 'tenacity')::int);
    b.m_state := (b.m_state - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('seal', greatest(coalesce((b.m_state ->> 'seal')::int, 0), tn + n - 1));
    b.log := b.log || public.log_ev(tn, 'hero', 'l_sealed', jsonb_build_array(public.mthe(b), n), format('%s cannot use its special moves (turns: %s).', public.mthe(b), n));
  end if;
  if fx ? 'mark' then
    x := (fx -> 'mark' ->> 0)::numeric;
    if (b.m_state -> 'mk' ->> 'u')::int >= tn then x := greatest(x, (b.m_state -> 'mk' ->> 'p')::numeric); end if;
    b.m_state := b.m_state || jsonb_build_object('mk', jsonb_build_object('p', x, 'u', tn + (fx -> 'mark' ->> 1)::int - 1));
    b.log := b.log || public.log_ev(tn, 'hero', 'l_marked_open', jsonb_build_array(public.mthe(b), round(x * 100), fx -> 'mark' ->> 1), format('%s is open: +%s%% damage taken (turns: %s).', public.mthe(b), round(x * 100), fx -> 'mark' ->> 1));
  end if;
  if met then b := public.battle_crack(b, 2); end if;
  return b;
end $$;
/* The moves seen so far in this fight, each once. */
create or replace function public.seen_with(sn jsonb, mv text) returns jsonb language sql immutable as $$
  select case when coalesce(sn, '[]'::jsonb) ? mv then sn else coalesce(sn, '[]'::jsonb) || jsonb_build_array(mv) end
$$;

/* Blows that landed on a hero who stands ready to pay them back, three a turn at most. */
create or replace function public.echo_counter(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c jsonb := b.h_state -> 'ctr'; n int := least(3, coalesce((c ->> 'n')::int, 0));
begin
  if n <= 0 or b.status <> 'active' or b.hero_hp <= 0 or (c ->> 't')::int is distinct from b.turn then return b; end if;
  b.h_state := jsonb_set(b.h_state, '{ctr,n}', '0');
  for i in 1 .. n loop
    exit when b.status <> 'active' or b.hero_hp <= 0;
    b := public.battle_hit(b, (c ->> 'p')::numeric, false, 'You pay it back and hit', 'physical');
  end loop;
  return b;
end $$;

create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare mv text; done boolean; nm text;
begin
  if b.status = 'active' and (b.m_state ->> 'cl')::int = b.turn and (b.m_state ->> 'clx')::int is distinct from b.turn and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    nm := public.mthe(b);
    b.log := b.log || public.log_ev(b.turn, 'monster', 'l_clash_lost', jsonb_build_array(nm), format('%s is still shaking off its own move and does not strike.', nm));
    b.stunned := false;
    if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
    b.m_state := (b.m_state - 'next' - 'counter' - 'hold') || jsonb_build_object('clx', b.turn, 'lmt', b.turn);
    return b;
  end if;
  if b.h_state ? 'ctr' then b.h_state := jsonb_set(b.h_state, '{ctr,n}', '0'); end if;
  if b.hero ->> 'class' = 'mimic' or b.group_id is not null then
    mv := public.foe_move(b);
    done := mv is not null and not (b.stunned and b.turn >= coalesce((b.m_state ->> 'stun_ok')::int, 0));   -- stunned, it does nothing worth learning
  end if;
  b := public.battle_monster_strike_v0349(b);
  if done and b.status in ('active', 'won') then
    b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('lm', mv, 'lmt', b.turn, 'sn', public.seen_with(b.m_state -> 'sn', mv));
  end if;
  return public.echo_counter(b);
end $$;

select pg_temp.patch('public.battle_monster_strike_v0349(public.battles)', '(mv is null and b.monster_heavy is not null and b.turn % b.monster_heavy = 0)', '(mv is null and public.foe_move(b) = ''heavy'' /* v0350 */)');
select pg_temp.patch('public.battle_pack_strike(public.battles, integer)', 'return public.answer_after(b, hp0, n0);', 'return public.answer_after(public.echo_counter(b) /* v0350 */, hp0, n0);');
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)', '  if coalesce((b.h_state ->> ''last'')::int, 0) > 0 then b.h_state := b.h_state || jsonb_build_object(''tl''', '  if b.h_state ? ''ctr'' and coalesce((b.h_state ->> ''last'')::int, 0) + coalesce((b.h_state ->> ''soak'')::int, 0) > 0 then   /* v0350 */
    b.h_state := jsonb_set(b.h_state, ''{ctr,n}'', to_jsonb(coalesce((b.h_state -> ''ctr'' ->> ''n'')::int, 0) + 1));
  end if;
  if coalesce((b.h_state ->> ''last'')::int, 0) > 0 then b.h_state := b.h_state || jsonb_build_object(''tl''');
select pg_temp.patch('public.battle_monster_strike_v0170(public.battles)', 'heavy := (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0) or mv = ''heavy'';',
  'heavy := (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0 and coalesce((ms ->> ''seal'')::int, 0) < b.turn and (ms ->> ''cl'')::int is distinct from b.turn /* v0350 */) or mv = ''heavy'';');
select pg_temp.patch('public.m_heavy_now(public.battles)', '(b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0)', '(b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0
          and coalesce((b.m_state ->> ''seal'')::int, 0) < b.turn and (b.m_state ->> ''cl'')::int is distinct from b.turn /* v0350 */)');
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)', '<> b.turn /* v0345 broken */ then', '<> b.turn /* v0345 broken */ and (b.m_state ->> ''cl'')::int is distinct from b.turn /* v0350 */ then');
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)', 'dmg := least(greatest(1, round(b.dot_dmg * (1 - r)))::int, b.monster_hp);', 'dmg := least(greatest(1, round(b.dot_dmg * (1 - r) * public.foe_marked(b.m_state, b.turn) /* v0350 */))::int, b.monster_hp);');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', 'dmg := least(greatest(1, round(g.dot_dmg * (1 - r)))::int, g.monster_hp);', 'dmg := least(greatest(1, round(g.dot_dmg * (1 - r) * public.foe_marked(g.m_state, g.turn) /* v0350 */))::int, g.monster_hp);');
select pg_temp.patch('public.battle_pets_act(public.battles)', 'public.hn(b, ''atk'') * (p ->> ''power'')::numeric);', 'public.hn(b, ''atk'') * (p ->> ''power'')::numeric) * public.foe_marked(b.m_state, b.turn) /* v0350 */;');
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', 'then public.ct(''broken_x'') else 1 end /* v0345 */ *', 'then public.ct(''broken_x'') else 1 end /* v0345 */ * public.foe_marked(b.m_state, b.turn) /* v0350 */ *');
/* How much more the foe takes while it is marked open. */
create or replace function public.foe_marked(ms jsonb, p_turn int) returns numeric language plpgsql immutable as $$
begin
  if ms -> 'mk' is null or (ms -> 'mk' ->> 'u')::int < p_turn then return 1; end if;
  return 1 + (ms -> 'mk' ->> 'p')::numeric;
end $$;

-- A sealed foe plans nothing, and does not gather itself for its old crushing blow either.
select pg_temp.patch('public.m_plan(jsonb, integer)', '  if coalesce((ms ->> ''unleash'')::boolean, false) then   /* v0226 */', '  if coalesce((ms ->> ''seal'')::int, 0) >= p_turn then ms := ms - ''unleash'';   /* v0350 */
  elsif coalesce((ms ->> ''unleash'')::boolean, false) then   /* v0226 */');
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then', '  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 and coalesce((b.m_state ->> ''seal'')::int, 0) < b.turn /* v0350 */ then');
select pg_temp.patch('public.party_monster_turn(public.party_fights)', '  if g.monster_heavy is not null and g.turn % g.monster_heavy = 0 then', '  if g.monster_heavy is not null and g.turn % g.monster_heavy = 0 and coalesce((g.m_state ->> ''seal'')::int, 0) < g.turn /* v0350 */ then');
-- Every special move that is made feeds a Mimic, whoever it was aimed at.
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  b.turn := b.turn + 1;', '  if (b.m_state ->> ''lmt'')::int = b.turn and b.h_state -> ''cm'' ->> ''k'' in (''hunger'', ''likeness'') then   /* v0350 */
    b := public.b_cm_set(b, public.cm_feed(public.b_cm(b), 1));
  end if;
  b.turn := b.turn + 1;');
-- What belongs to one foe goes with it when the hero turns on another.
select pg_temp.patch('public.battle_target(public.battles, integer)', '''stun_ok'', ''shell_t'', ''atk'');', '''stun_ok'', ''shell_t'', ''atk'', ''mk'', ''seal'', ''cl'', ''clx'' /* v0350 */);');
select pg_temp.patch('public.battle_target(public.battles, integer)', '''stun_ok'', ''shell_t'', ''atk''])', '''stun_ok'', ''shell_t'', ''atk'', ''mk'', ''seal'', ''cl'', ''clx''])');
select pg_temp.patch('public.m_pack_next(jsonb, text, integer)', '''cs'', ''po'' /* v0345 */]', '''cs'', ''po'' /* v0345 */, ''mk'', ''seal'', ''cl'', ''clx'' /* v0350 */]');
select pg_temp.patch('public.m_phase2(jsonb, integer)', '- ''po'' /* v0345 */', '- ''po'' /* v0345 */ - ''mk'' - ''seal'' - ''cl'' - ''clx'' /* v0350 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Auto-Battle knows what a clash is
-- ---------------------------------------------------------------------------------------------------------------
/* A ready Echo that would meet the foe's move this turn. A foe that only guards is not worth the turn. */
create or replace function public.clash_pick(b public.battles) returns text language plpgsql stable security definer set search_path = public as $$
declare mv text; cm jsonb; full_ boolean; r text;
begin
  if b.hero ->> 'class' is distinct from 'mimic' or b.stunned or b.guarding then return null; end if;
  mv := public.foe_move(b);
  if mv is null or mv = 'guard' then return null; end if;
  cm := public.b_cm(b);
  full_ := cm ->> 'k' = 'likeness' and public.cm_i(cm, 'n') >= public.cm_top(cm);
  select s.id into r from public.battle_skills(b) s
   where (s.fx ->> 'echo' = mv or (full_ and s.fx ? 'echo') or s.fx ? 'borrow') and coalesce((b.skill_cds ->> s.id)::int, 0) = 0 and s.mana <= b.mana
     and (b.group_id is not null or public.skill_in_reach(b, s.kind))
   order by s.mult * s.hits desc, s.fx ? 'of' desc, s.sort limit 1;
  return r;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '  return (select q.v from (
select s.id from public.battle_skills(b) s', '  if b.hero ->> ''class'' = ''mimic'' then   /* v0350 */
    declare c text := public.clash_pick(b); begin if c is not null then return c; end if; end;
  end if;
  return (select q.v from (
select s.id from public.battle_skills(b) s');
select pg_temp.patch('public.pick_skill(public.battles)', '     and (not s.fx ? ''hot'' or public.b_cm(b) -> ''hot'' is null)', '     and (not s.fx ? ''hot'' or public.b_cm(b) -> ''hot'' is null)
     and (not s.fx ? ''hold'' or (b.swings_left <= 1 and not exists (select 1 from jsonb_array_elements(coalesce(b.hero -> ''buffs'', ''[]''::jsonb)) y where y ->> ''k'' = s.buff_k)))   /* v0350: with the last blow of a turn */
     and (not s.fx ? ''cleanse'' or b.h_state ?| array[''bleed'', ''burn'', ''poison''] or b.hero_hp < b.hero_max_hp * 0.7)');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'k_def boolean := false;   -- the picked skill', 'k_def boolean := false; cl text;   -- the picked skill');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'where x.stun and coalesce', 'where (x.stun or x.fx ? ''seal'' /* v0350 */) and coalesce');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'coalesce((b.m_state ->> ''stun_ok'')::int, 0) <= b.turn', '(x.fx ? ''seal'' or coalesce((b.m_state ->> ''stun_ok'')::int, 0) <= b.turn)');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', '  select coalesce(bool_or(x.mult > 0 and x.dot_turns = 0', '  if (s ->> ''skill'')::boolean and b.hero ->> ''class'' = ''mimic'' then cl := public.clash_pick(b); sid := coalesce(cl, sid); end if;   /* v0350 */
  select coalesce(bool_or(x.mult > 0 and x.dot_turns = 0');
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'coalesce(bool_or(x.guard or x.stun), false)', 'coalesce(bool_or(x.guard or x.stun or x.fx ? ''seal''), false) or cl is not null');

-- ---------------------------------------------------------------------------------------------------------------
-- 8. The ring: another hero has no announced moves, so an Echo meets the last skill they used
-- ---------------------------------------------------------------------------------------------------------------
/* What kind of move a hero's skill is. */
create or replace function public.skill_move(s public.skills) returns text language plpgsql immutable set search_path = public as $$
begin
  return coalesce(s.fx ->> 'echo', case
    when s.guard then 'guard' when s.stun then 'daze' when s.drain_pct > 0 then 'drain'
    when s.dot_turns > 0 and s.summon is null then case s.dmg_type when 'fire' then 'burn' when 'poison' then 'poison' else 'bleed' end
    when s.exec_below > 0 then 'heavy' when s.weak_turns > 0 then 'enfeeble' when s.mult > 0 and s.hits > 1 then 'flurry'
    when s.mult >= 2.2 then 'heavy' when s.mult > 0 then 'pierce'
    when s.heal_pct > 0 then 'mend' when s.shield_pct > 0 then 'barrier' when s.buff_k is not null then 'rally' when s.mana_pct > 0 then 'mana_burn' end);
end $$;
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''elementalist'' then 0.8 else 1 end', 'when ''elementalist'' then 0.8 when ''ravener'' then 1.35 when ''doppelganger'' then 1.45 /* v0350 */ else 1 end');
/* What the ring makes of an Echo that meets the last skill of a rival (this round or the one before). */
create or replace function public.ring_clash(p public.pvp_fights, ti integer, s public.skills) returns numeric language plpgsql stable set search_path = public as $$
declare ls jsonb := p.state -> 'f' -> ti -> 'last';
begin
  return case when s.fx ->> 'echo' = ls ->> 'mv' and (ls ->> 'r')::int >= (p.state ->> 'round')::int - 1 then public.ct('clash_ring_x') else 1 end;
end $$;
create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; t jsonb; fx jsonb := coalesce(sk.fx, '{}'::jsonb); rd int := (p.state ->> 'round')::int; web jsonb := a -> 'web'; nm text := a ->> 'name'; side text := a ->> 'side';
        ls jsonb; ch jsonb; x numeric := 1; met boolean := false; full_ boolean := false; pen0 jsonb; e public.skills; sid text := sk.id; borrowed boolean := false; j int; n int;
begin
  if p.status <> 'active' then return public.pvp_use_skill_v0349(p, ai, ti, sk); end if;
  t := case when ti is not null and p.state -> 'f' -> ti ->> 'side' <> side then p.state -> 'f' -> ti end;
  ls := t -> 'last';
  if fx ? 'borrow' and ls ->> 'a' is not null then
    select * into e from public.skills where id = ls ->> 'a';
    if e.id is not null then
      borrowed := true;
      e.fx := coalesce((select jsonb_object_agg(z.key, z.value) from jsonb_each(coalesce(e.fx, '{}'::jsonb)) z where z.key in ('pierce', 'seal', 'mark', 'counter', 'crack', 'opens')), '{}'::jsonb)
              || jsonb_build_object('echo', public.skill_move(e));
      if e.summon is not null then e.summon := null; e.dot_pct := 0; e.dot_turns := 0; end if;
      p := public.pvp_say(p, side, format('%s repeats %s, almost as well.', nm, e.name));
      e := public.skill_scaled(e, 0.9);
      e.id := sk.id; e.name := sk.name; e.mana := sk.mana; e.cooldown := sk.cooldown; e.scope := sk.scope; e.role := sk.role; e.class := sk.class; e.subclass := sk.subclass; e.min_level := sk.min_level;
      sk := e; fx := sk.fx;
    end if;
  end if;
  if fx ? 'echo' then
    ch := public.echo_charge(public.p_cm(p, ai));
    if ch is not null then
      full_ := coalesce((ch ->> 'full')::boolean, false); x := (ch ->> 'x')::numeric;
      p := public.pvp_put(p, ai, jsonb_build_object('cm', ch -> 'cm'));
      p := public.pvp_say(p, side, case when full_ then format('A perfect copy by %s: +%s%%.', nm, round((x - 1) * 100)) else format('The Echo of %s eats %s Hunger: +%s%%.', nm, ch ->> 'n', round((x - 1) * 100)) end);
    end if;
    x := x * (1 + public.soft_log(public.when_n(web, 'echo:dmg'), 1));
    met := t is not null and ls ->> 'mv' is not null and (ls ->> 'r')::int >= rd - 1 and (full_ or ls ->> 'mv' = fx ->> 'echo');
    if met then x := x * public.ct('clash_ring_x'); end if;
    sk := public.skill_scaled(sk, x); fx := sk.fx;
  end if;
  if fx ? 'pierce' then
    a := p.state -> 'f' -> ai; pen0 := jsonb_build_object('pen', a -> 'pen', 'spen', a -> 'spen');
    p := public.pvp_put(p, ai, jsonb_build_object('pen', public.pvp_fn(a, 'pen') + 0.5, 'spen', public.pvp_fn(a, 'spen') + 0.5));
  end if;

  p := public.pvp_use_skill_v0349(p, ai, ti, sk);

  if pen0 is not null then p := public.pvp_put(p, ai, pen0); end if;
  -- What a rival may meet or repeat next.
  p := public.pvp_put(p, ai, jsonb_build_object('last', jsonb_strip_nulls(jsonb_build_object('id', sid, 'mv', public.skill_move(sk), 'r', rd,
         'a', case when sk.mult > 0 and not borrowed and not fx ?| array['borrow', 'song', 'form', 'finale', 'detonate'] then sid else a -> 'last' ->> 'a' end))));
  if (ch ->> 'heal')::numeric > 0 then p := public.cm_apply_p(p, ai, ti, jsonb_build_array(jsonb_build_object('t', 'heal', 'p', ch -> 'heal'))); end if;
  if fx ? 'cleanse' then p := public.cm_apply_p(p, ai, ti, '[{"t": "cleanse"}]'); end if;
  if fx ? 'feed' and public.p_cm(p, ai) is not null then p := public.pvp_put(p, ai, jsonb_build_object('cm', public.cm_feed(public.p_cm(p, ai), (fx ->> 'feed')::int))); end if;
  if fx ? 'rewind' then
    p := public.pvp_put(p, ai, jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, case when key like 'ec\_%' then greatest(0, value::int - (fx ->> 'rewind')::int) else value::int end)
           from jsonb_each_text(p.state -> 'f' -> ai -> 'cds')), '{}'::jsonb)));
  end if;
  for j in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop   -- a rival's skill feeds every Mimic who sees it
    a := p.state -> 'f' -> j;
    if a ->> 'side' <> side and a ->> 'out' is null and a -> 'cm' ->> 'k' in ('hunger', 'likeness') then p := public.pvp_put(p, j, jsonb_build_object('cm', public.cm_feed(a -> 'cm', 1))); end if;
  end loop;
  if p.status <> 'active' then return p; end if;
  if fx ? 'counter' then p := public.pvp_put(p, ai, jsonb_build_object('ctr', jsonb_build_object('p', fx -> 'counter', 'n', 0))); end if;
  if fx ? 'hold' then p := public.pvp_put(p, ai, '{"swings": 0}'); end if;
  t := case when t is not null then p.state -> 'f' -> ti end;
  if t is null or t ->> 'out' is not null then return p; end if;
  if met then
    if public.when_n(web, 'clash:heal') + public.when_n(web, 'clash:mana') + public.when_n(web, 'clash:shield') > 0 then p := public.web_gift_p(p, ai, 'clash'); end if;
    p := public.pvp_put(p, ti, jsonb_build_object('cds', coalesce(t -> 'cds', '{}'::jsonb) || jsonb_build_object(ls ->> 'id', public.pvp_fn(t -> 'cds', ls ->> 'id') + 2)));
    p := public.pvp_say(p, side, format('Clash! %s of %s meets the last skill of %s head on. It rests 2 turns longer.', sk.name, nm, t ->> 'name'));
    p := public.pvp_crack(p, ti, 2); t := p.state -> 'f' -> ti;
  end if;
  if fx ? 'seal' then
    p := public.pvp_put(p, ti, jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, value::int + (value::int > 0)::int) from jsonb_each_text(t -> 'cds')), '{}'::jsonb)));
    p := public.pvp_say(p, side, format('The voice of %s is gone for a moment: resting skills rest a turn longer.', t ->> 'name'));
  end if;
  if fx ? 'mark' then
    p := public.pvp_put(p, ti, jsonb_build_object('mk', jsonb_build_object('p', fx -> 'mark' -> 0, 'u', rd + (fx -> 'mark' ->> 1)::int - 1)));
    p := public.pvp_say(p, side, format('%s is open: +%s%% damage taken (turns: %s).', t ->> 'name', round((fx -> 'mark' ->> 0)::numeric * 100), fx -> 'mark' ->> 1));
  end if;
  return p;
end $$;
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  p := public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);', '  mult := mult * public.foe_marked(t, (p.state ->> ''round'')::int);   /* v0350 */
  p := public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);');
select pg_temp.patch('public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', '  if not ready or p.status <> ''active'' then return p; end if;
  t1 := p.state -> ''f'' -> ti;', '  if not ready or p.status <> ''active'' then return p; end if;
  t1 := p.state -> ''f'' -> ti;
  if jsonb_typeof(t1 -> ''ctr'') = ''object'' and t1 ->> ''out'' is null and public.pvp_fn(t1 -> ''ctr'', ''n'') < 3 and public.pvp_fn(p.state -> ''f'' -> ai, ''hits'') > h0 then   /* v0350: every blow is paid back, at half */
    p := public.pvp_put(p, ti, jsonb_build_object(''ctr'', (t1 -> ''ctr'') || jsonb_build_object(''n'', public.pvp_fn(t1 -> ''ctr'', ''n'') + 1)));
    p := public.pvp_hit_v0345(p, ti, ai, public.pvp_fn(t1 -> ''ctr'', ''p'') * 0.5, false, format(''%s pays it back and hits'', t1 ->> ''name''), ''physical'', true);
    if p.status <> ''active'' or p.state -> ''f'' -> ai ->> ''out'' is not null then return p; end if;
    t1 := p.state -> ''f'' -> ti;
  end if;');
-- The ring shows the last skill of everyone, so that a clash is a choice and not a guess.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''po'', e.f -> ''po'' /* v0345 */)', '''po'', e.f -> ''po'' /* v0345 */, ''last'', e.f -> ''last'', ''mk'', e.f -> ''mk'' /* v0350 */)');
-- A hero left to instinct meets the last skill of a rival when an Echo for it is ready.
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)', 's.mult * s.hits * public.combo_gain(', 's.mult * s.hits * public.ring_clash(p, ti, s) /* v0350 */ * public.combo_gain(');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', 'jsonb_build_object(''guard'', false, ''cds'', cds)', 'jsonb_build_object(''guard'', false, ''ctr'', null /* v0350 */, ''cds'', cds)');

-- ---------------------------------------------------------------------------------------------------------------
-- 9. The Localization tab lists the new texts
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare src text := pg_get_functiondef('public.tr_content_rows()'::regprocedure); begin
  if position('public.hides' in src) = 0 then
    execute replace(src, 'union all select ''Skills'', name, ''Answer: '' || id from public.answers', 'union all select ''Skills'', flavor, ''Hide: '' || trait from public.hides
    union all select ''Skills'', name, ''Answer: '' || id from public.answers');
  end if;
  if position('public.hides' in pg_get_functiondef('public.tr_content_rows()'::regprocedure)) = 0 then
    raise exception 'tr_content_rows was not patched';
  end if;
end $$;

-- ---- Ukrainian (written by scripts/l10n0260/gen.mjs) ----
-- Interface, patch notes and journal lines (147)
with t(k, uk, src) as (values
  ('Echo book', 'Книга відлунь', 'Echo book'),
  ('on Hearthmoor Isle. Its story teaches you the game step by step, up to level 6; then a ship takes you to the banner you choose, one way. Next you choose your race. Your class comes in the town, from one of its nine trainers.', 'на острові Гартмур. Його історія крок за кроком навчить вас грати, до 6 рівня; потім корабель відвезе вас до обраного прапора, в один бік. Далі ви обираєте расу. Клас ви отримаєте в місті, в одного з дев''яти наставників.', 'on Hearthmoor Isle. Its story teaches you the game step by step, up to level 6; then a ship takes you to the banner you choose, one way. Next you choose your race. Your class comes in the town, from one of its nine trainers.'),
  ('The nine classes', 'Дев''ять класів', 'The nine classes'),
  ('Learn it from: {0}', 'Так роблять: {0}', 'Learn it from: {0}'),
  ('Nobody you know of does this.', 'Ніхто з відомих вам так не робить.', 'Nobody you know of does this.'),
  ('empty: pick a move below', 'порожньо: оберіть прийом нижче', 'empty: pick a move below'),
  ('great Echo: empty', 'велике Відлуння: порожньо', 'great Echo: empty'),
  ('How Echoes work', 'Як працюють Відлуння', 'How Echoes work'),
  ('Live through a', 'Переживіть', 'Live through a'),
  ('special move', 'особливий прийом', 'special move'),
  ('of a foe, win the fight, and the move is yours. Echoes have', 'ворога, виграйте бій, і прийом ваш. Відлуння мають', 'of a foe, win the fight, and the move is yours. Echoes have'),
  ('slots of their own', 'власні слоти', 'slots of their own'),
  (', so they never take room from your other skills: 1 at first, 2 from level 6, 3 from 14 and 4 from 26.', ', тож ніколи не займають місця інших умінь: спершу 1, з 6 рівня 2, з 14 рівня 3, з 26 рівня 4.', ', so they never take room from your other skills: 1 at first, 2 from level 6, 3 from 14 and 4 from 26.'),
  ('Clash:', 'Зіткнення:', 'Clash:'),
  ('the fight screen shows what the foe is about to do. Use the Echo of that same move in that turn: it hits 50% harder, the foe loses its move and its strike, and its Poise cracks twice.', 'екран бою показує, що ворог збирається зробити. Скористайтеся Відлунням того самого прийому в той самий хід: воно б''є на 50% сильніше, ворог втрачає і прийом, і удар, а його стійка тріскає двічі.', 'the fight screen shows what the foe is about to do. Use the Echo of that same move in that turn: it hits 50% harder, the foe loses its move and its strike, and its Poise cracks twice.'),
  ('The last guardian of each of the sixty dungeons teaches a', 'Останній вартовий кожного з шістдесяти підземель дає', 'The last guardian of each of the sixty dungeons teaches a'),
  ('great Echo', 'велике Відлуння', 'great Echo'),
  ('. You wear one, from level 10.', '. Носити можна одне, з 10 рівня.', '. You wear one, from level 10.'),
  ('Ravener', 'Пожирач', 'Ravener'),
  ('also wears', 'носить також', 'also wears'),
  ('hides', 'шкури', 'hides'),
  (', the traits of monsters it has beaten: one from level 10, two from level 30. Changing what you wear is free outside a fight.', ', тобто риси здоланих монстрів: одну з 10 рівня, дві з 30. Поза боєм міняти їх можна безкоштовно.', ', the traits of monsters it has beaten: one from level 10, two from level 30. Changing what you wear is free outside a fight.'),
  ('empty', 'порожньо', 'empty'),
  ('Only a Ravener wears hides. Yours are kept: every hide you win stays in the book, whatever path you take.', 'Шкури носить лише Пожирач. Ваші нікуди не зникнуть: кожна здобута шкура лишається в книзі, хоч би яким шляхом ви пішли.', 'Only a Ravener wears hides. Yours are kept: every hide you win stays in the book, whatever path you take.'),
  ('Beat one: {0}', 'Її мають: {0}', 'Beat one: {0}'),
  ('both places taken', 'обидва місця зайняті', 'both places taken'),
  ('Every dungeon has one. Beat its last guardian, and its move is yours.', 'У кожному підземеллі є одне. Здолайте його останнього вартового, і прийом ваш.', 'Every dungeon has one. Beat its last guardian, and its move is yours.'),
  ('Moves', 'Прийоми', 'Moves'),
  ('Great Echoes', 'Великі Відлуння', 'Great Echoes'),
  ('from level {0}', 'з {0} рівня', 'from level {0}'),
  ('all slots taken', 'усі слоти зайняті', 'all slots taken'),
  ('great Echo · level {0}', 'велике Відлуння · рівень {0}', 'great Echo · level {0}'),
  ('It takes more damage from everything', 'Воно отримує більше шкоди від усього', 'It takes more damage from everything'),
  ('🎯 open +{0}% · {1}', '🎯 відкритий +{0}% · {1}', '🎯 open +{0}% · {1}'),
  ('It cannot use its special moves', 'Воно не може користуватися особливими прийомами', 'It cannot use its special moves'),
  ('🤐 sealed · {0}', '🤐 запечатано · {0}', '🤐 sealed · {0}'),
  ('💥 Clash: 50% stronger, and it loses this move and its strike', '💥 Зіткнення: на 50% сильніше, а ворог втрачає цей прийом і свій удар', '💥 Clash: 50% stronger, and it loses this move and its strike'),
  ('Nothing: your Echo met its move', 'Нічого: ваше Відлуння зустріло його прийом', 'Nothing: your Echo met its move'),
  ('copies {0}', 'копіює: {0}', 'copies {0}'),
  ('Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to become a Warden, Arcanist, Ranger, Priest, Monk, Necromancer, Druid, Bard or Mimic (see the Classes category).', 'Кожен герой починає <strong>без класу</strong>: море викинуло його біля Уламків «Чайки» під Гартмуром. Уже з 1 рівня виконайте завдання посвяти в наставника у кварталі майстрів класів, щоб стати Вартовим, Арканістом, Рейнджером, Жерцем, Монахом, Некромантом, Друїдом, Бардом або Міміком (див. розділ «Класи»).', 'Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to become a Warden, Arcanist, Ranger, Priest, Monk, Necromancer, Druid, Bard or Mimic (see the Classes category).'),
  ('🎭 The nine classes', '🎭 Дев''ять класів', '🎭 The nine classes'),
  ('A <strong>specialization</strong> is the family of skills you master inside your subclass: every subclass has <strong>five</strong> to choose from, each with its own way to fight (the table below lists all ninety, and the picker on the Skill tree shows their skills). Each has <strong>8 specialist skills</strong> (levels 20, 22, 24, 27, 30, 33, 36 and 40; a Mimic''s have 4, its Echoes do the rest) and a crown of its own on the subclass branch, with 2 masteries and 2 keystones. A hero follows <strong>one</strong> specialization; the old second specialization is gone.', '<strong>Спеціалізація</strong> це родина умінь, яку ви опановуєте у своєму підкласі. Кожен підклас має <strong>п''ять</strong> на вибір, і кожна б''ється по-своєму (у таблиці нижче всі дев''яносто, а вибір на вкладці дерева навичок показує їхні вміння). Кожна має <strong>8 умінь спеціаліста</strong> (рівні 20, 22, 24, 27, 30, 33, 36 і 40; у Міміка їх 4, решту роблять Відлуння) та власну крону на гілці підкласу, з 2 майстерностями й 2 ключовими каменями. Герой іде <strong>однією</strong> спеціалізацією; колишньої другої більше немає.', 'A <strong>specialization</strong> is the family of skills you master inside your subclass: every subclass has <strong>five</strong> to choose from, each with its own way to fight (the table below lists all ninety, and the picker on the Skill tree shows their skills). Each has <strong>8 specialist skills</strong> (levels 20, 22, 24, 27, 30, 33, 36 and 40; a Mimic''s have 4, its Echoes do the rest) and a crown of its own on the subclass branch, with 2 masteries and 2 keystones. A hero follows <strong>one</strong> specialization; the old second specialization is gone.'),
  ('👥 Echoes, clashes and hides', '👥 Відлуння, зіткнення та шкури', '👥 Echoes, clashes and hides'),
  ('<strong>Learning.</strong> A Mimic learns every special move that a foe makes while they fight, once the fight is won. A move that never came (the foe was stunned, or fell first) teaches nothing. Auto-Battle learns the same way, and so does a party fight for every Mimic in it.', '<strong>Навчання.</strong> Мімік вивчає кожен особливий прийом, який ворог зробив у бою з ним, щойно бій виграно. Прийом, що так і не стався (ворога приголомшили або він упав раніше), нічого не навчить. Автобій учиться так само, а в бою загоном учиться кожен Мімік.', '<strong>Learning.</strong> A Mimic learns every special move that a foe makes while they fight, once the fight is won. A move that never came (the foe was stunned, or fell first) teaches nothing. Auto-Battle learns the same way, and so does a party fight for every Mimic in it.'),
  ('<strong>Wearing.</strong> Echoes have slots of their own in the Echo book (Skills, Echo book): 1 at first, 2 from level 6, 3 from 14, 4 from 26, and one more from level 10 for a <strong>great Echo</strong>. There are sixty of those, one for the last guardian of every dungeon.', '<strong>Носіння.</strong> Відлуння мають власні слоти в Книзі відлунь («Уміння», «Книга відлунь»): спершу 1, з 6 рівня 2, з 14 рівня 3, з 26 рівня 4, і ще один з 10 рівня для <strong>великого Відлуння</strong>. Великих шістдесят, по одному від останнього вартового кожного підземелля.', '<strong>Wearing.</strong> Echoes have slots of their own in the Echo book (Skills, Echo book): 1 at first, 2 from level 6, 3 from 14, 4 from 26, and one more from level 10 for a <strong>great Echo</strong>. There are sixty of those, one for the last guardian of every dungeon.'),
  ('<strong>Clash.</strong> The fight screen says what the foe is about to do. An Echo of that same move, used in that turn, is a clash: +50% power, the foe loses the move and its strike, and its Poise cracks twice. A Wind-up and the blow after it are one move. The skill list marks a clash with 💥.', '<strong>Зіткнення.</strong> Екран бою каже, що ворог збирається зробити. Відлуння того самого прийому, використане в той самий хід, дає зіткнення: +50% сили, ворог втрачає і прийом, і удар, а його стійка тріскає двічі. Замах і удар після нього є одним прийомом. У списку вмінь зіткнення позначено знаком 💥.', '<strong>Clash.</strong> The fight screen says what the foe is about to do. An Echo of that same move, used in that turn, is a clash: +50% power, the foe loses the move and its strike, and its Poise cracks twice. A Wind-up and the blow after it are one move. The skill list marks a clash with 💥.'),
  ('<strong>In the ring</strong> every skill counts as one of the twenty moves. A Mimic sees the kind of the rival''s last skill; an Echo of the same kind, used in the same round or the next, clashes with it: +35% power, that skill rests 2 turns longer and the rival''s Poise cracks twice.', '<strong>На арені</strong> кожне вміння вважається одним із двадцяти прийомів. Мімік бачить, якого виду було останнє вміння суперника. Відлуння того самого виду в тому самому чи наступному раунді стикається з ним: +35% сили, те вміння відпочиває на 2 ходи довше, а стійка суперника тріскає двічі.', '<strong>In the ring</strong> every skill counts as one of the twenty moves. A Mimic sees the kind of the rival''s last skill; an Echo of the same kind, used in the same round or the next, clashes with it: +35% power, that skill rests 2 turns longer and the rival''s Poise cracks twice.'),
  ('<strong>Seal</strong> takes special moves away for a few turns (one turn less from a foe with Tenacity; in the ring resting skills rest a turn longer). <strong>Open</strong> means more damage from everybody. <strong>Counter</strong> pays back up to 3 blows a turn, at half strength in the ring.', '<strong>Запечатування</strong> забирає особливі прийоми на кілька ходів (на хід менше у ворога з Твердістю; на арені вміння, що відпочивають, відпочивають на хід довше). <strong>Відкритий</strong> ворог отримує більше шкоди від усіх. <strong>Контрудар</strong> відповідає щонайбільше на 3 удари за хід, на арені вдвічі слабше.', '<strong>Seal</strong> takes special moves away for a few turns (one turn less from a foe with Tenacity; in the ring resting skills rest a turn longer). <strong>Open</strong> means more damage from everybody. <strong>Counter</strong> pays back up to 3 blows a turn, at half strength in the ring.'),
  ('<strong>Hides.</strong> Every trait of a beaten monster becomes a hide in your book. A Ravener wears one from level 10 and two from level 30.', '<strong>Шкури.</strong> Кожна риса здоланого монстра стає шкурою у вашій книзі. Пожирач носить одну з 10 рівня і дві з 30.', '<strong>Hides.</strong> Every trait of a beaten monster becomes a hide in your book. A Ravener wears one from level 10 and two from level 30.'),
  ('If you leave the class, the book stays yours: come back, and every Echo is still in it.', 'Якщо ви покинете клас, книга лишиться вашою: повернетеся, і кожне Відлуння на місці.', 'If you leave the class, the book stays yours: come back, and every Echo is still in it.'),
  ('Move', 'Прийом', 'Move'),
  ('What your Echo of it does', 'Що робить ваше Відлуння', 'What your Echo of it does'),
  ('Monsters that use it', 'Скільки монстрів ним користується', 'Monsters that use it'),
  ('<strong>Weapons.</strong> Scythe: two-handed, cuts with your spell attack (Intellect), +4% crit, reach 2, braces against a foe that steps in. Totem: one-handed, strikes with your spell attack and adds spell damage, +2% dodge, reach 2, the other hand stays free. Lute: two-handed, hits with Dexterity from 4 steps (so a Bard stands in the back row of a party), +2% crit, +3% double strike, a parting chord when you fall back. Chain blade: two-handed, the only weapon that hits with Agility, reach 3, +3% crit, +2% dodge, braces at 40%. Each has its own weapon proficiency. Every tier can also be crafted: scythes (Smithing) and totems (Woodworking) at the Arcane Workshop, lutes (Woodworking) at the Ranged Workshop, chain blades (Smithing) at the Melee Workshop.', '<strong>Зброя.</strong> Коса: дворучна, ріже силою ваших заклять (Інтелект), +4% критичного удару, дальність 2, зустрічає ударом ворога, що підходить. Тотем: одноручний, б''є силою заклять і додає шкоди закляттями, +2% ухилення, дальність 2, друга рука вільна. Лютня: дворучна, б''є Вправністю з 4 кроків (тож Бард стоїть у задньому ряду загону), +2% критичного удару, +3% подвійного удару, прощальний акорд, коли ви відступаєте. Ланцюгове лезо: дворучне, єдина зброя, що б''є Спритністю, дальність 3, +3% критичного удару, +2% ухилення, зустрічає ворога ударом у 40%. Кожна має власне володіння зброєю. Кожен рівень можна й виготовити: коси (Ковальство) й тотеми (Деревообробка) в Чародійській майстерні, лютні (Деревообробка) в Стрілецькій майстерні, ланцюгові леза (Ковальство) в майстерні ближнього бою.', '<strong>Weapons.</strong> Scythe: two-handed, cuts with your spell attack (Intellect), +4% crit, reach 2, braces against a foe that steps in. Totem: one-handed, strikes with your spell attack and adds spell damage, +2% dodge, reach 2, the other hand stays free. Lute: two-handed, hits with Dexterity from 4 steps (so a Bard stands in the back row of a party), +2% crit, +3% double strike, a parting chord when you fall back. Chain blade: two-handed, the only weapon that hits with Agility, reach 3, +3% crit, +2% dodge, braces at 40%. Each has its own weapon proficiency. Every tier can also be crafted: scythes (Smithing) and totems (Woodworking) at the Arcane Workshop, lutes (Woodworking) at the Ranged Workshop, chain blades (Smithing) at the Melee Workshop.'),
  ('<strong>Class headgear.</strong> The Armorer also sells a head piece for each new class, levels 1 to 30, that any hero may wear: the Necromancer''s <em>bone circlet</em> (robe; Intellect and Resolve), the Druid''s <em>antler crown</em> (medium armor; Intellect and Vitality), the Bard''s <em>feathered hat</em> (light armor; Dexterity and Spirit) and the Mimic''s <em>beast mask</em> (light armor; Agility and Vitality, in all ten tiers). They are crafted too: circlets by Tailoring at the Arcane Workshop, crowns by Leatherworking at the Melee Workshop, hats and masks by Leatherworking at the Ranged Workshop.', '<strong>Класові головні убори.</strong> Бронник продає також убір для кожного нового класу, рівні 1–30, і носити його може будь-який герой: <em>кістяний обруч</em> Некроманта (мантія; Інтелект і Рішучість), <em>рогата корона</em> Друїда (середня броня; Інтелект і Живучість), <em>капелюх із пером</em> Барда (легка броня; Вправність і Дух) і <em>звірина маска</em> Міміка (легка броня; Спритність і Живучість, усі десять рівнів). Їх можна й виготовити: обручі Кравецтвом у Чародійській майстерні, корони Шкірництвом у майстерні ближнього бою, капелюхи й маски Шкірництвом у Стрілецькій майстерні.', '<strong>Class headgear.</strong> The Armorer also sells a head piece for each new class, levels 1 to 30, that any hero may wear: the Necromancer''s <em>bone circlet</em> (robe; Intellect and Resolve), the Druid''s <em>antler crown</em> (medium armor; Intellect and Vitality), the Bard''s <em>feathered hat</em> (light armor; Dexterity and Spirit) and the Mimic''s <em>beast mask</em> (light armor; Agility and Vitality, in all ten tiers). They are crafted too: circlets by Tailoring at the Arcane Workshop, crowns by Leatherworking at the Melee Workshop, hats and masks by Leatherworking at the Ranged Workshop.'),
  ('<strong>Mimic:</strong> Agility for everything (your chain blade hits with it, and it brings speed and dodge), then Vitality: you want to live long enough to see what the foe can do. Wear Echoes of the moves you meet most often: Wind-up, Piercing blow and Searing strike are the commonest.', '<strong>Мімік:</strong> Спритність для всього (нею б''є ланцюгове лезо, вона ж дає швидкість і ухилення), потім Живучість: треба прожити досить довго, щоб побачити, що вміє ворог. Носіть Відлуння тих прийомів, які трапляються найчастіше: Замах, Пробивний удар і Пекучий удар найпоширеніші.', '<strong>Mimic:</strong> Agility for everything (your chain blade hits with it, and it brings speed and dodge), then Vitality: you want to live long enough to see what the foe can do. Wear Echoes of the moves you meet most often: Wind-up, Piercing blow and Searing strike are the commonest.'),
  ('Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (Warden 20 + 6 per level; Monk, Druid, Bard and Mimic 10 + 3; Priest 10 + 2; Necromancer 5 + 1).', 'Найбільше ОЗ: 40 + 8 за рівень + 10 за кожне очко Живучості, плюс класовий бонус (Вартовий 20 + 6 за рівень; Монах, Друїд, Бард і Мімік 10 + 3; Жрець 10 + 2; Некромант 5 + 1).', 'Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (Warden 20 + 6 per level; Monk, Druid, Bard and Mimic 10 + 3; Priest 10 + 2; Necromancer 5 + 1).'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Six of these classes are still to come: their crests are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Шість із цих класів ще попереду: їхні герби зачинені, а землі відкриті для всіх. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Six of these classes are still to come: their crests are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus: 25 for Priests, 20 for Arcanists and Necromancers, 15 for Druids, Bards and Mimics, 10 for Monks. Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.', '<strong>Мана</strong> (права половина вашої смуги) оплачує вміння. Найбільше мани: 30, плюс 2 за рівень, плюс 4 за кожне очко Духу, плюс класовий бонус: 25 для Жерців, 20 для Арканістів і Некромантів, 15 для Друїдів, Бардів і Міміків, 10 для Монахів. Мана <strong>не</strong> поповнюється після бою: наступний бій ви починаєте з тим, що лишилося. У бою вона відновлюється на 4% щоходу (більше з Духом і спорядженням), рахуючи смугу лише до 100 + 5 за рівень (150 на 10 рівні, 450 на 70): більша смуга це запас, який можна витратити, а не швидше джерело. Удар, що влучає у вас, дає 4% тієї самої смуги. Між боями мана повільно відновлюється, від нуля до повної за 5 хвилин (здоров''я за 2). Зілля мани, Зосередження, Медитація й тоніки з пояса відновлюють ману, а новий рівень заповнює її.', '<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus: 25 for Priests, 20 for Arcanists and Necromancers, 15 for Druids, Bards and Mimics, 10 for Monks. Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.'),
  ('Halberds, glaives and chain blades', 'Алебарди, глефи та ланцюгові леза', 'Halberds, glaives and chain blades'),
  ('<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class (Warden Bulwark, Arcanist Elementalist, Ranger Marksman, Priest Shepherd, Monk Sage, Necromancer Bonecaller, Druid Wildheart, Bard Troubadour, Mimic Ravener) and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the class''s second branch (Warlord, Occultist, Stalker, Purifier, Striker, Plaguebringer, Thornspeaker, Skald, Doppelganger) from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.', '<strong>Дерево супутника</strong>: кожен супутник має власне дерево і власні очки, 1 за кожен рівень після першого (вкладка Герой › Супутники або таверна › Дерево). Гілки: перша гілка його класу (Вартовий: Оплот, Арканіст: Стихійник, Рейнджер: Стрілець, Жрець: Пастир, Монах: Мудрець, Некромант: Кличник кісток, Друїд: Дике серце, Бард: Трубадур, Мімік: Пожирач) і Захист для всіх; Міць із незвичайної; Узи (бонуси для вас, поки він б''ється поруч) із рідкісної; друга гілка класу (Воєвода, Окультист, Переслідувач, Очисник, Ударник, Носій чуми, Голос терну, Скальд, Двійник) з епічної; Чуття з легендарної; Піднесений для міфічної. З рідкісністю гілки глибшають: визначні вузли на 4-му вузлі (незвичайна), уміння супутника на 6-му (епічна, він сам застосовує їх раз на кілька ходів), ключові вузли на 7-му (легендарна). Вузол відкривається, коли вузол над ним має ранг. Звільнити всі очки в таверні коштує 10 золота за рівень супутника.', '<strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class (Warden Bulwark, Arcanist Elementalist, Ranger Marksman, Priest Shepherd, Monk Sage, Necromancer Bonecaller, Druid Wildheart, Bard Troubadour, Mimic Ravener) and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the class''s second branch (Warlord, Occultist, Stalker, Purifier, Striker, Plaguebringer, Thornspeaker, Skald, Doppelganger) from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4) and chain blades (two-handed, Agility, reach 3). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4) і ланцюгові леза (дворучні, Спритність, дальність 3). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4) and chain blades (two-handed, Agility, reach 3). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes and chain blades too), Armorer (with the class headgear), Fletcher (bows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси й ланцюгові леза), Бронник (із класовими головними уборами), Лучник (луки й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes and chain blades too), Armorer (with the class headgear), Fletcher (bows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets and chain blades, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці й ланцюгові леза, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets and chain blades, heavy and medium armor, every shield (spiked ones too).'),
  ('<strong>Ranged Workshop</strong> (Ysolde Quill): bows, lutes, arrows and light armor (feathered hats and beast masks too).', '<strong>Стрілецька майстерня</strong> (Ізольда Квілл): луки, лютні, стріли й легка броня (також капелюхи з пером і звірині маски).', '<strong>Ranged Workshop</strong> (Ysolde Quill): bows, lutes, arrows and light armor (feathered hats and beast masks too).'),
  ('Nine classes, eighteen subclasses and ninety specializations: what each one does and how to grow into it.', 'Дев''ять класів, вісімнадцять підкласів і дев''яносто спеціалізацій: що вміє кожна і як до неї дорости.', 'Nine classes, eighteen subclasses and ninety specializations: what each one does and how to grow into it.'),
  ('Meets their last skill: 35% stronger, that skill rests 2 turns longer, and their Poise cracks twice.', 'Зустрічає останнє вміння суперника: на 35% сильніше, те вміння відпочиває на 2 ходи довше, а стійка тріскає двічі.', 'Meets their last skill: 35% stronger, that skill rests 2 turns longer, and their Poise cracks twice.'),
  ('💥 clash', '💥 зіткнення', '💥 clash'),
  ('Takes more damage', 'Отримує більше шкоди', 'Takes more damage'),
  ('The kind of move their last skill was. Your Echo of the same move clashes with it: 35% stronger, their skill rests 2 turns longer and their Poise cracks.', 'Яким прийомом було останнє вміння суперника. Ваше Відлуння того самого прийому стикається з ним: на 35% сильніше, вміння суперника відпочиває на 2 ходи довше, а його стійка тріскає.', 'The kind of move their last skill was. Your Echo of the same move clashes with it: 35% stronger, their skill rests 2 turns longer and their Poise cracks.'),
  ('last: {0}', 'останнє: {0}', 'last: {0}'),
  ('Dodge, attack speed and double strikes. A chain blade also strikes with it.', 'Ухилення, швидкість атаки й подвійні удари. Нею ж б''є ланцюгове лезо.', 'Dodge, attack speed and double strikes. A chain blade also strikes with it.'),
  ('Mimic, Ranger, Monk', 'Мімік, Рейнджер, Монах', 'Mimic, Ranger, Monk'),
  ('Your Echoes', 'Ваші Відлуння', 'Your Echoes'),
  ('none worn', 'жодного', 'none worn'),
  ('Fill a free Echo slot', 'Заповнити вільний слот', 'Fill a free Echo slot'),
  ('Open the Echo book', 'Відкрити Книгу відлунь', 'Open the Echo book'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets and chain blades. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці й ланцюгові леза. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets and chain blades. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Tamsin Twice', 'Тамсін Двічі', 'Tamsin Twice'),
  ('Brother Tamsin across the yard says there is only one Tamsin here. So does this one. The lessons are good either way.', 'Брат Тамсін через двір каже, що Тамсін тут лише один. Цей каже те саме. Уроки добрі в обох випадках.', 'Brother Tamsin across the yard says there is only one Tamsin here. So does this one. The lessons are good either way.'),
  ('Chain blades; light armor, the beast mask', 'Ланцюгові леза; легка броня, звірина маска', 'Chain blades; light armor, the beast mask'),
  ('Hunger', 'Голод', 'Hunger'),
  ('Hunger grows every turn; your next Echo eats all of it and heals you.', 'Голод росте щоходу; наступне Відлуння з''їдає його весь і лікує вас.', 'Hunger grows every turn; your next Echo eats all of it and heals you.'),
  ('You gain 1 Hunger every turn, and 1 more for every special move the foe makes (max 5). Each Hunger means 3% more damage. Your next Echo eats all of it: +10% power and 2% of your max HP back for each. A Ravener also wears hides, the traits of monsters you have beaten: one from level 10, two from level 30.', 'Щоходу ви отримуєте 1 Голод і ще 1 за кожен особливий прийом ворога (найбільше 5). Кожен дає +3% шкоди. Наступне Відлуння з''їдає весь Голод: +10% сили й 2% макс. ОЗ назад за кожен. Пожирач носить також шкури, тобто риси здоланих монстрів: одну з 10 рівня, дві з 30.', 'You gain 1 Hunger every turn, and 1 more for every special move the foe makes (max 5). Each Hunger means 3% more damage. Your next Echo eats all of it: +10% power and 2% of your max HP back for each. A Ravener also wears hides, the traits of monsters you have beaten: one from level 10, two from level 30.'),
  ('Likeness', 'Подібність', 'Likeness'),
  ('The more you look like the foe, the softer it hits; at full Likeness your next Echo is a perfect copy.', 'Що більше ви схожі на ворога, то м''якше він б''є; за повної Подібності наступне Відлуння стає досконалою копією.', 'The more you look like the foe, the softer it hits; at full Likeness your next Echo is a perfect copy.'),
  ('You gain 1 Likeness every turn, and 1 more for every special move the foe makes (max 5). Each Likeness means 3% less damage taken. When it is full, your next Echo is a perfect copy: 40% stronger, and it clashes with any special move, not only its own.', 'Щоходу ви отримуєте 1 Подібність і ще 1 за кожен особливий прийом ворога (найбільше 5). Кожна зменшує отриману шкоду на 3%. Коли вона повна, наступне Відлуння стає досконалою копією: на 40% сильніше і стикається з будь-яким особливим прийомом, а не лише зі своїм.', 'You gain 1 Likeness every turn, and 1 more for every special move the foe makes (max 5). Each Likeness means 3% less damage taken. When it is full, your next Echo is a perfect copy: 40% stronger, and it clashes with any special move, not only its own.'),
  ('Echoes', 'Відлуння', 'Echoes'),
  ('Live through a special move and win, and it is yours; throw it back at the right moment and it cancels theirs.', 'Переживіть особливий прийом і переможіть, і він ваш; поверніть його вчасно, і він скасує чужий.', 'Live through a special move and win, and it is yours; throw it back at the right moment and it cancels theirs.'),
  ('Every special move a foe makes while you fight it is yours after the win: it lands in your Echo book on the Skills page, and Echoes have slots of their own (1, then 2 at level 6, 3 at 14, 4 at 26). The last guardian of every dungeon teaches a great Echo, stronger than the common ones, with one more slot from level 10. Clash: use an Echo in the same turn the foe is about to make that very move, and yours is 50% stronger, its move and its strike are lost, and its Poise cracks twice. In the ring an Echo clashes with the last skill your rival used.', 'Кожен особливий прийом, який ворог зробив у бою з вами, після перемоги стає вашим: він потрапляє до Книги відлунь на сторінці «Уміння», а Відлуння мають власні слоти (1, з 6 рівня 2, з 14 рівня 3, з 26 рівня 4). Останній вартовий кожного підземелля дає велике Відлуння, сильніше за звичайні, і для нього є ще один слот з 10 рівня. Зіткнення: скористайтеся Відлунням у той самий хід, коли ворог готує цей прийом, і ваше буде на 50% сильнішим, ворог втратить і прийом, і удар, а його стійка трісне двічі. На арені Відлуння стикається з останнім умінням суперника.', 'Every special move a foe makes while you fight it is yours after the win: it lands in your Echo book on the Skills page, and Echoes have slots of their own (1, then 2 at level 6, 3 at 14, 4 at 26). The last guardian of every dungeon teaches a great Echo, stronger than the common ones, with one more slot from level 10. Clash: use an Echo in the same turn the foe is about to make that very move, and yours is 50% stronger, its move and its strike are lost, and its Poise cracks twice. In the ring an Echo clashes with the last skill your rival used.'),
  ('the Mimic trainer', 'наставника міміків', 'the Mimic trainer'),
  ('🎭 Compare the nine classes', '🎭 Порівняти дев''ять класів', '🎭 Compare the nine classes'),
  ('This decides how you fight. Look at all nine, pick one, and its trainer gives you a few easy fights to prove yourself.', 'Від цього залежить, як ви б''єтеся. Перегляньте всі дев''ять, оберіть один, і його наставник дасть вам кілька легких боїв, щоб ви себе показали.', 'This decides how you fight. Look at all nine, pick one, and its trainer gives you a few easy fights to prove yourself.'),
  ('New in your Echo book: {0}.', 'Нове у вашій Книзі відлунь: {0}.', 'New in your Echo book: {0}.'),
  ('New hides: {0}.', 'Нові шкури: {0}.', 'New hides: {0}.'),
  ('The Mimic', 'Мімік', 'The Mimic'),
  ('A ninth class: the Mimic. It fights with Agility and a chain blade, and it learns by being hit. Its trainer, Tamsin Twice, waits in the Class Masters district, and in every city that has class trainers.', 'Дев''ятий клас: Мімік. Він б''ється Спритністю й ланцюговим лезом і вчиться, отримуючи удари. Його наставник, Тамсін Двічі, чекає у кварталі майстрів класів і в кожному місті, де є наставники класів.', 'A ninth class: the Mimic. It fights with Agility and a chain blade, and it learns by being hit. Its trainer, Tamsin Twice, waits in the Class Masters district, and in every city that has class trainers.'),
  ('Echoes: live through a special move of a monster, win the fight, and the move is yours. Twenty moves are out there. Echoes have slots of their own, so they never take room from your other skills.', 'Відлуння: переживіть особливий прийом монстра, виграйте бій, і прийом ваш. Їх у світі двадцять. Відлуння мають власні слоти, тож ніколи не займають місця інших умінь.', 'Echoes: live through a special move of a monster, win the fight, and the move is yours. Twenty moves are out there. Echoes have slots of their own, so they never take room from your other skills.'),
  ('Sixty great Echoes, one for the last guardian of every dungeon, from Gnawed Through to the ones at level 70. A Mimic wears one of them from level 10.', 'Шістдесят великих Відлунь, по одному від останнього вартового кожного підземелля, від «Прогризено наскрізь» до тих, що на 70 рівні. Мімік носить одне з них із 10 рівня.', 'Sixty great Echoes, one for the last guardian of every dungeon, from Gnawed Through to the ones at level 70. A Mimic wears one of them from level 10.'),
  ('Clash: use the Echo of a move in the very turn the foe is about to make it. Yours hits 50% harder, its move and its strike are lost, and its Poise cracks twice. The fight screen marks the moment.', 'Зіткнення: скористайтеся Відлунням прийому саме в той хід, коли ворог готує цей прийом. Ваше б''є на 50% сильніше, ворог втрачає і прийом, і удар, а його стійка тріскає двічі. Екран бою позначає цю мить.', 'Clash: use the Echo of a move in the very turn the foe is about to make it. Yours hits 50% harder, its move and its strike are lost, and its Poise cracks twice. The fight screen marks the moment.'),
  ('The Ravener eats what it beats. Hunger grows every turn, and the next Echo swallows all of it for more power and health. It also wears hides, the traits of beaten monsters: eighteen of them, from a shell to a pocket full of gold.', 'Пожирач їсте тих, кого здолав. Голод росте щоходу, а наступне Відлуння ковтає його весь і дає більше сили та здоров''я. Він також носить шкури, риси здоланих монстрів: їх вісімнадцять, від панцира до кишені, повної золота.', 'The Ravener eats what it beats. Hunger grows every turn, and the next Echo swallows all of it for more power and health. It also wears hides, the traits of beaten monsters: eighteen of them, from a shell to a pocket full of gold.'),
  ('The Doppelganger becomes the one it fights. The more alike you are, the softer you are hit, and at full Likeness your next Echo is a perfect copy that clashes with anything. Borrowed Face does whatever the foe is about to do.', 'Двійник стає тим, з ким б''ється. Що більше ви схожі, то м''якше вас б''ють, а за повної Подібності наступне Відлуння стає досконалою копією, що стикається з будь-чим. «Позичене обличчя» робить те, що саме збирається зробити ворог.', 'The Doppelganger becomes the one it fights. The more alike you are, the softer you are hit, and at full Likeness your next Echo is a perfect copy that clashes with anything. Borrowed Face does whatever the foe is about to do.'),
  ('Ten specializations: Stonehide, Wyrmblood, Packlord, Gorger and Broodmother; Copycat, Facestealer, Understudy, Nullblade and Echoer. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Кам''яна шкіра, Зміїна кров, Господар зграї, Ненажера й Праматір; Наслідувач, Крадій облич, Дублер, Порожнє лезо й Голос із колодязя. Кожна має власні вміння, крону й листя на двох нових деревах підкласів зі 192 вузлами.', 'Ten specializations: Stonehide, Wyrmblood, Packlord, Gorger and Broodmother; Copycat, Facestealer, Understudy, Nullblade and Echoer. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('In the ring a Mimic clashes with the last skill of its rival and can repeat it. Everyone''s last skill is shown to it under their name.', 'На арені Мімік стикається з останнім умінням суперника й може його повторити. Останнє вміння кожного він бачить під іменем.', 'In the ring a Mimic clashes with the last skill of its rival and can repeat it. Everyone''s last skill is shown to it under their name.'),
  ('New gear: chain blades, the first weapon that hits with Agility, and beast masks, in all ten tiers, at the Weaponsmith, the Armorer and the workshops. Twelve chain blades with a name of their own wait in the wild.', 'Нове спорядження: ланцюгові леза, перша зброя, що б''є Спритністю, і звірині маски, усі десять рівнів, у Зброяра, Бронника й у майстернях. Дванадцять ланцюгових лез із власними іменами чекають у диких землях.', 'New gear: chain blades, the first weapon that hits with Agility, and beast masks, in all ten tiers, at the Weaponsmith, the Armorer and the workshops. Twelve chain blades with a name of their own wait in the wild.'),
  ('Also new: three answers, a hired Masked Stranger at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide with every move and what its Echo does.', 'Ще нове: три відповіді, найманий Незнайомець у масці в таверні, дерево супутника, уроки в наставника і розділ у довіднику з усіма прийомами та їхніми Відлуннями.', 'Also new: three answers, a hired Masked Stranger at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide with every move and what its Echo does.'),
  ('The Mimic''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Міміка на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Mimic''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('chain blades', 'ланцюгові леза', 'chain blades'),
  ('Copy', 'Копія', 'Copy'),
  ('the special move of the foe, as your own Echo', 'особливий прийом ворога як ваше власне Відлуння', 'the special move of the foe, as your own Echo'),
  ('Pierce', 'Пробиття', 'Pierce'),
  ('ignores resistances', 'ігнорує опори', 'ignores resistances'),
  ('Seal', 'Запечатування', 'Seal'),
  ('no special moves for {0} {1}', 'жодних особливих прийомів {0} {1}', 'no special moves for {0} {1}'),
  ('Exposed', 'Відкритий', 'Exposed'),
  ('the foe takes {0} more damage for {1} turns', 'ворог отримує на {0} більше шкоди (ходів: {1})', 'the foe takes {0} more damage for {1} turns'),
  ('Counter', 'Контрудар', 'Counter'),
  ('answers every blow that lands on you for {0} of your attack, until your next turn', 'відповідає на кожен удар по вас на {0} вашої атаки, до вашого наступного ходу', 'answers every blow that lands on you for {0} of your attack, until your next turn'),
  ('ready {0} {1} sooner', 'готові на {0} {1} раніше', 'ready {0} {1} sooner'),
  ('Cleanse', 'Очищення', 'Cleanse'),
  ('sheds your bleeding, burning and poison', 'знімає з вас кровотечу, горіння й отруту', 'sheds your bleeding, burning and poison'),
  ('Slow', 'Повільне', 'Slow'),
  ('ends your turn', 'завершує ваш хід', 'ends your turn'),
  ('Chain blades', 'Ланцюгові леза', 'Chain blades'),
  ('Learns by being hit. Agility and a chain blade; every special move you live through becomes an Echo you can use yourself, and an Echo thrown against the same move cancels it.', 'Вчиться, отримуючи удари. Спритність і ланцюгове лезо; кожен особливий прийом, який ви пережили, стає Відлунням, яким можна користуватися самому, а Відлуння, кинуте проти того самого прийому, скасовує його.', 'Learns by being hit. Agility and a chain blade; every special move you live through becomes an Echo you can use yourself, and an Echo thrown against the same move cancels it.'),
  ('Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade in hand it is your attack too: +1.5 a point.', 'Кожне очко: +0,3% ухилення, +0,6% швидкості атаки та +0,25% шансу вдарити двічі. З ланцюговим лезом у руках це ще й ваша атака: +1,5 за очко.', 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade in hand it is your attack too: +1.5 a point.'),
  ('your Echoes are {0} stronger', 'ваші Відлуння на {0} сильніші', 'your Echoes are {0} stronger'),
  ('every clash heals you for {0} of your max HP', 'кожне зіткнення лікує вас на {0} макс. ОЗ', 'every clash heals you for {0} of your max HP'),
  ('every clash gives back {0} of your mana', 'кожне зіткнення повертає {0} вашої мани', 'every clash gives back {0} of your mana'),
  ('every clash shields you for {0} of your max HP', 'кожне зіткнення дає вам щит у {0} макс. ОЗ', 'every clash shields you for {0} of your max HP'),
  ('you can hold {0} more Hunger', 'ви можете тримати на {0} більше Голоду', 'you can hold {0} more Hunger'),
  ('when an Echo eats your Hunger, {0} of it stays', 'коли Відлуння з''їдає ваш Голод, лишається {0}', 'when an Echo eats your Hunger, {0} of it stays'),
  ('full Likeness comes {0} sooner', 'повна Подібність настає на {0} раніше', 'full Likeness comes {0} sooner'),
  ('a perfect copy is {0} stronger still', 'досконала копія ще на {0} сильніша', 'a perfect copy is {0} stronger still'),
  ('{0} pays it back and hits', '{0} відплачує й б''є', '{0} pays it back and hits'),
  ('{0} repeats {1}, almost as well.', '{0} повторює «{1}», майже так само добре.', '{0} repeats {1}, almost as well.'),
  ('A new hide for your collection: {0}.', 'Нова шкура до вашої колекції: {0}.', 'A new hide for your collection: {0}.'),
  ('A perfect copy by {0}: +{1}%.', 'Досконала копія від {0}: +{1}%.', 'A perfect copy by {0}: +{1}%.'),
  ('Clash! {0} of {1} meets the last skill of {2} head on. It rests 2 turns longer.', 'Зіткнення! {0} від {1} зустрічає останнє вміння {2} лоб у лоб. Воно відпочиває на 2 ходи довше.', 'Clash! {0} of {1} meets the last skill of {2} head on. It rests 2 turns longer.'),
  ('Grey Sisters', 'Сірі сестри', 'Grey Sisters'),
  ('Grown Brood', 'Дорослий виводок', 'Grown Brood'),
  ('Howling Pack', 'Зграя, що виє', 'Howling Pack'),
  ('New in your Echo book: {0}. Wear it on the Skills page.', 'Нове у вашій Книзі відлунь: {0}. Одягніть його на сторінці «Уміння».', 'New in your Echo book: {0}. Wear it on the Skills page.'),
  ('New in your Echo book: {0}. You wear it already.', 'Нове у вашій Книзі відлунь: {0}. Ви вже його носите.', 'New in your Echo book: {0}. You wear it already.'),
  ('The Echo of {0} eats {1} Hunger: +{2}%.', 'Відлуння {0} з''їдає Голод ({1}): +{2}%.', 'The Echo of {0} eats {1} Hunger: +{2}%.'),
  ('The voice of {0} is gone for a moment: resting skills rest a turn longer.', 'Голос {0} на мить зник: уміння, що відпочивають, відпочивають на хід довше.', 'The voice of {0} is gone for a moment: resting skills rest a turn longer.'),
  ('You pay it back and hit', 'Ви відплачуєте й б''єте', 'You pay it back and hit')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (13)
with t(k, uk, src) as (values
  ('l_echo_borrow', '{0}: ви робите те саме, що й воно. {1}.', '{0}: you do what it does. {1}.'),
  ('l_echo_copy', 'Досконала копія: +{0}%.', 'A perfect copy: +{0}%.'),
  ('l_echo_eats', 'Відлуння з''їдає Голод ({0}): +{1}%.', 'The Echo eats {0} Hunger: +{1}%.'),
  ('l_clash', 'Зіткнення! {0} зустрічає прийом лоб у лоб. {1} втрачає його, а з ним і удар.', 'Clash! {0} meets the move head on. {1} loses it, and its strike with it.'),
  ('l_clash_lost', '{0} ще оговтується від власного прийому й не б''є.', '{0} is still shaking off its own move and does not strike.'),
  ('l_sealed', '{0} не може користуватися особливими прийомами (ходів: {1}).', '{0} cannot use its special moves (turns: {1}).'),
  ('l_marked_open', '{0} відкривається: +{1}% отриманої шкоди (ходів: {2}).', '{0} is open: +{1}% damage taken (turns: {2}).'),
  ('e_echo_great_slot', 'Велике Відлуння можна носити одне, з 10 рівня. Спершу зніміть інше', 'You can wear one great Echo at a time, from level 10. Take the other one off first'),
  ('e_echo_slots_full', 'Ви вже носите Відлунь: {0}. Спершу зніміть якесь', 'You already wear {0} Echoes. Take one off first'),
  ('e_echo_not_taught', 'Відлуння ніхто не викладає. Переживіть прийом, виграйте бій, і воно ваше', 'Nobody teaches an Echo. Live through the move, win the fight, and it is yours'),
  ('e_hide_ravener', 'Шкури носить лише Пожирач', 'Only a Ravener wears hides'),
  ('e_hide_unknown', 'У вас немає цієї шкури', 'You do not have that hide'),
  ('e_hide_slots', 'На вашому рівні можна носити шкур: {0}. Спершу зніміть якусь', 'You can wear {0} hides at your level. Take one off first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (549)
with t(k, uk, src) as (values
  ('Whipcrack', 'Ляск ланцюга', 'Whipcrack'),
  ('The chain goes out straight and comes back bent. 160% damage.', 'Ланцюг летить прямо, а повертається кривий. 160% шкоди.', 'The chain goes out straight and comes back bent. 160% damage.'),
  ('Shed Skin', 'Скинути шкіру', 'Shed Skin'),
  ('You leave the torn one on the ground. You heal 15% of max HP. You gain a shield of 10% of max HP.', 'Подерту ви лишаєте на землі. Ви відновлюєте 15% макс. ОЗ. Ви отримуєте щит у 10% макс. ОЗ.', 'You leave the torn one on the ground. You heal 15% of max HP. You gain a shield of 10% of max HP.'),
  ('Chain Pull', 'Ривок ланцюга', 'Chain Pull'),
  ('It comes closer than it wanted to. 150% damage. The foe hits 20% softer for 2 turns.', 'Воно підходить ближче, ніж хотіло. 150% шкоди. Ворог б''є на 20% слабше протягом 2 ходів.', 'It comes closer than it wanted to. 150% damage. The foe hits 20% softer for 2 turns.'),
  ('Mocking Blows', 'Кривляння', 'Mocking Blows'),
  ('You hit it the way it hit you. 3 hits of 65%. +1 Hunger or Likeness.', 'Ви б''єте його так, як воно било вас. 3 удари по 65%. +1 Голоду чи Подібності.', 'You hit it the way it hit you. 3 hits of 65%. +1 Hunger or Likeness.'),
  ('Borrowed Strength', 'Позичена сила', 'Borrowed Strength'),
  ('It was using it badly anyway. You recover 10% of mana. You hit 25% harder for 3 turns.', 'Воно однаково не вміло нею користуватися. Ви відновлюєте 10% мани. Ви б''єте на 25% сильніше протягом 3 ходів.', 'It was using it badly anyway. You recover 10% of mana. You hit 25% harder for 3 turns.'),
  ('Every Tooth', 'Усі зуби', 'Every Tooth'),
  ('None of them are yours. 6 hits of 62%.', 'Жоден із них не ваш. 6 ударів по 62%.', 'None of them are yours. 6 hits of 62%.'),
  ('Second Skin', 'Друга шкіра', 'Second Skin'),
  ('The one underneath is harder. You gain a shield of 35% of max HP. You get +15% to every resistance for 3 turns.', 'Та, що під нею, твердіша. Ви отримуєте щит у 35% макс. ОЗ. Ви отримуєте +15% до кожного опору протягом 3 ходів.', 'The one underneath is harder. You gain a shield of 35% of max HP. You get +15% to every resistance for 3 turns.'),
  ('Chain Coil', 'Ланцюгові кільця', 'Chain Coil'),
  ('Three turns around, and then you lean back. 270% damage. The foe misses its next attack.', 'Три оберти довкола, а тоді ви відхиляєтеся назад. 270% шкоди. Ворог пропускає наступну атаку.', 'Three turns around, and then you lean back. 270% damage. The foe misses its next attack.'),
  ('Everything You Taught Me', 'Усе, чого ти мене навчив', 'Everything You Taught Me'),
  ('You list it, blow by blow. 360% damage. Your Echoes are ready 2 turns sooner.', 'Ви перелічуєте все, удар за ударом. 360% шкоди. Ваші Відлуння готові на 2 ходи раніше.', 'You list it, blow by blow. 360% damage. Your Echoes are ready 2 turns sooner.'),
  ('The Shape That Ate Them All', 'Подоба, що з''їла їх усіх', 'The Shape That Ate Them All'),
  ('You let all of them out at once. 4 hits of 155%. You drain 35% of the damage as HP.', 'Ви випускаєте їх усіх одразу. 4 удари по 155%. Ви поглинаєте 35% шкоди як ОЗ.', 'You let all of them out at once. 4 hits of 155%. You drain 35% of the damage as HP.'),
  ('Bite Down', 'Вчепитися зубами', 'Bite Down'),
  ('You stopped being polite about it. 170% damage. You drain 30% of the damage as HP.', 'Ви більше не вдаєте ввічливість. 170% шкоди. Ви поглинаєте 30% шкоди як ОЗ.', 'You stopped being polite about it. 170% damage. You drain 30% of the damage as HP.'),
  ('Monstrous Growth', 'Потворний ріст', 'Monstrous Growth'),
  ('Something under your skin turns over. You gain a shield of 15% of max HP. You hit 20% harder for 3 turns.', 'Щось під вашою шкірою перевертається на інший бік. Ви отримуєте щит у 15% макс. ОЗ. Ви б''єте на 20% сильніше протягом 3 ходів.', 'Something under your skin turns over. You gain a shield of 15% of max HP. You hit 20% harder for 3 turns.'),
  ('Rend and Swallow', 'Роздерти й проковтнути', 'Rend and Swallow'),
  ('You do not chew. 130% damage. Then 35% more every turn for 3 turns. +2 Hunger.', 'Ви не жуєте. 130% шкоди. Потім ще 35% щоходу протягом 3 ходів. +2 Голоду.', 'You do not chew. 130% damage. Then 35% more every turn for 3 turns. +2 Hunger.'),
  ('Open the Jaws', 'Роззявити пащу', 'Open the Jaws'),
  ('Wider. Wider than that. 200% damage. 340% on a foe under 35% HP. You drain 20% of the damage as HP.', 'Ширше. Ще ширше. 200% шкоди. 340% по ворогові, у якого менш ніж 35% ОЗ. Ви поглинаєте 20% шкоди як ОЗ.', 'Wider. Wider than that. 200% damage. 340% on a foe under 35% HP. You drain 20% of the damage as HP.'),
  ('Borrowed Face', 'Позичене обличчя', 'Borrowed Face'),
  ('You look at it until you are it. Uses the special move the foe is about to make, or the last one it made, as an Echo of your own, 15% stronger. If there is nothing to copy, it hits for 160%. In the ring it repeats your rival''s last attack skill at 90%.', 'Ви дивитеся на нього, доки не стаєте ним. Використовує особливий прийом, до якого ворог готується, або останній, який він зробив, як ваше власне Відлуння, на 15% сильніше. Якщо копіювати нічого, завдає 160% шкоди. На арені повторює останнє бойове вміння суперника на 90% сили.', 'You look at it until you are it. Uses the special move the foe is about to make, or the last one it made, as an Echo of your own, 15% stronger. If there is nothing to copy, it hits for 160%. In the ring it repeats your rival''s last attack skill at 90%.'),
  ('Stolen Voice', 'Викрадений голос', 'Stolen Voice'),
  ('It opens its mouth. Nothing. 130% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 'Воно розтуляє рота. Нічого. 130% шкоди таємною магією. Ворог б''є на 20% слабше протягом 2 ходів. Ворог не може вдаватися до особливих прийомів протягом 2 ходів.', 'It opens its mouth. Nothing. 130% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.'),
  ('Mirror Skin', 'Дзеркальна шкіра', 'Mirror Skin'),
  ('It can see itself in you, and does not like it. You gain a shield of 20% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack.', 'Воно бачить у вас себе, і йому це не до вподоби. Ви отримуєте щит у 20% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 70% вашої атаки.', 'It can see itself in you, and does not like it. You gain a shield of 20% of max HP. Until your next turn you answer every blow that lands on you for 70% of your attack.'),
  ('Wrong Reflection', 'Хибне відображення', 'Wrong Reflection'),
  ('It blinks. You do not. 170% arcane damage. The foe misses its next attack.', 'Воно кліпає. Ви ні. 170% шкоди таємною магією. Ворог пропускає наступну атаку.', 'It blinks. You do not. 170% arcane damage. The foe misses its next attack.'),
  ('Set Like Stone', 'Закам''яніти', 'Set Like Stone'),
  ('You stop moving. It takes them a while to notice. You gain a shield of 30% of max HP. You get +10% to every resistance for 3 turns. +1 Hunger.', 'Ви завмираєте. Вони помічають не одразу. Ви отримуєте щит у 30% макс. ОЗ. Ви отримуєте +10% до кожного опору протягом 3 ходів. +1 Голоду.', 'You stop moving. It takes them a while to notice. You gain a shield of 30% of max HP. You get +10% to every resistance for 3 turns. +1 Hunger.'),
  ('Borrowed Shell', 'Позичений панцир', 'Borrowed Shell'),
  ('The last owner was not using it any more. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.', 'Попередньому власникові він уже ні до чого. Цього ходу ви захищаєтеся. Ви отримуєте щит у 25% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 100% вашої атаки.', 'The last owner was not using it any more. You defend this turn. You gain a shield of 25% of max HP. Until your next turn you answer every blow that lands on you for 100% of your attack.'),
  ('Shoulder of the Mountain', 'Плече гори', 'Shoulder of the Mountain'),
  ('It leaned on you. You leaned back. 240% damage. The foe misses its next attack.', 'Воно налягло на вас. Ви налягли у відповідь. 240% шкоди. Ворог пропускає наступну атаку.', 'It leaned on you. You leaned back. 240% damage. The foe misses its next attack.'),
  ('Nothing Gets In', 'Ніщо не пройде', 'Nothing Gets In'),
  ('You close. Then you fall on it. 320% damage. The foe hits 25% softer for 3 turns. You gain a shield of 30% of max HP.', 'Ви замикаєтеся. А тоді падаєте на нього. 320% шкоди. Ворог б''є на 25% слабше протягом 3 ходів. Ви отримуєте щит у 30% макс. ОЗ.', 'You close. Then you fall on it. 320% damage. The foe hits 25% softer for 3 turns. You gain a shield of 30% of max HP.'),
  ('Ember Throat', 'Жар у горлі', 'Ember Throat'),
  ('You clear your throat. The grass catches. 130% fire damage. Then 45% more every turn for 3 turns.', 'Ви прокашлюєтеся. Трава займається. 130% шкоди вогнем. Потім ще 45% щоходу протягом 3 ходів.', 'You clear your throat. The grass catches. 130% fire damage. Then 45% more every turn for 3 turns.'),
  ('Scales Down', 'Луска донизу', 'Scales Down'),
  ('You feel them turn, one row after another. You gain a shield of 15% of max HP. You hit 25% harder for 3 turns. +1 Hunger.', 'Ви відчуваєте, як вони повертаються, ряд за рядом. Ви отримуєте щит у 15% макс. ОЗ. Ви б''єте на 25% сильніше протягом 3 ходів. +1 Голоду.', 'You feel them turn, one row after another. You gain a shield of 15% of max HP. You hit 25% harder for 3 turns. +1 Hunger.'),
  ('Breath of the Old One', 'Подих Стародавнього', 'Breath of the Old One'),
  ('It has been waiting in there since before there were doors. 3 hits of 95% fire.', 'Він чекав там ще відтоді, як не було дверей. 3 удари по 95% вогнем.', 'It has been waiting in there since before there were doors. 3 hits of 95% fire.'),
  ('Burn the Sky', 'Спалити небо', 'Burn the Sky'),
  ('For a while there is no night. 300% fire damage. Then 60% more every turn for 4 turns.', 'Якийсь час ночі немає. 300% шкоди вогнем. Потім ще 60% щоходу протягом 4 ходів.', 'For a while there is no night. 300% fire damage. Then 60% more every turn for 4 turns.'),
  ('Call the Runt', 'Покликати найменшого', 'Call the Runt'),
  ('Small, and very sure of itself. The Runt fights for you: 55% of your attack every turn for 5 turns.', 'Мале, зате дуже певне себе. Найменший б''ється за вас: 55% вашої атаки щоходу протягом 5 ходів.', 'Small, and very sure of itself. The Runt fights for you: 55% of your attack every turn for 5 turns.'),
  ('The Runt', 'Найменший', 'The Runt'),
  ('Hunt Together', 'Полювати разом', 'Hunt Together'),
  ('You go left. Nobody has to say it. 2 hits of 105%. +1 Hunger.', 'Ви йдете ліворуч. Казати про це не треба. 2 удари по 105%. +1 Голоду.', 'You go left. Nobody has to say it. 2 hits of 105%. +1 Hunger.'),
  ('The Grey Sisters', 'Сірі сестри', 'The Grey Sisters'),
  ('They were here first. They let you lead. Grey Sisters fight for you: 95% of your attack every turn for 5 turns.', 'Вони були тут раніше. Вони дозволяють вам вести. Сірі сестри б''ються за вас: 95% вашої атаки щоходу протягом 5 ходів.', 'They were here first. They let you lead. Grey Sisters fight for you: 95% of your attack every turn for 5 turns.'),
  ('Grey Sisters', 'Сірі сестри', 'Grey Sisters'),
  ('The Whole Pack', 'Уся зграя', 'The Whole Pack'),
  ('You counted nine. There are more. 4 hits of 60%. Howling Pack fights for you: 100% of your attack every turn for 5 turns.', 'Ви нарахували дев''ять. Їх більше. 4 удари по 60%. Зграя, що виє б''ється за вас: 100% вашої атаки щоходу протягом 5 ходів.', 'You counted nine. There are more. 4 hits of 60%. Howling Pack fights for you: 100% of your attack every turn for 5 turns.'),
  ('Howling Pack', 'Зграя, що виє', 'Howling Pack'),
  ('Second Helping', 'Добавка', 'Second Helping'),
  ('You did not ask. 150% damage. You drain 40% of the damage as HP. +1 Hunger.', 'Ви не питали дозволу. 150% шкоди. Ви поглинаєте 40% шкоди як ОЗ. +1 Голоду.', 'You did not ask. 150% damage. You drain 40% of the damage as HP. +1 Hunger.'),
  ('Chew Slowly', 'Жувати повільно', 'Chew Slowly'),
  ('It is better for you. It is worse for it. 90% damage. Then 55% more every turn for 4 turns. You heal 10% of max HP.', 'Для вас так краще. Для нього гірше. 90% шкоди. Потім ще 55% щоходу протягом 4 ходів. Ви відновлюєте 10% макс. ОЗ.', 'It is better for you. It is worse for it. 90% damage. Then 55% more every turn for 4 turns. You heal 10% of max HP.'),
  ('Unhinge', 'Розчепити щелепи', 'Unhinge'),
  ('There is a click, and then there is room. 240% damage. You drain 50% of the damage as HP.', 'Щось клацає, і стає просторо. 240% шкоди. Ви поглинаєте 50% шкоди як ОЗ.', 'There is a click, and then there is room. 240% damage. You drain 50% of the damage as HP.'),
  ('Lick the Plate', 'Вилизати тарілку', 'Lick the Plate'),
  ('Waste is a sin. 290% damage. 480% on a foe under 40% HP. You drain 40% of the damage as HP.', 'Марнувати гріх. 290% шкоди. 480% по ворогові, у якого менш ніж 40% ОЗ. Ви поглинаєте 40% шкоди як ОЗ.', 'Waste is a sin. 290% damage. 480% on a foe under 40% HP. You drain 40% of the damage as HP.'),
  ('Lay the Clutch', 'Відкласти кладку', 'Lay the Clutch'),
  ('Warm, and already moving. Hatchlings fight for you: 55% of your attack as poison every turn for 5 turns.', 'Тепла, і вже ворушиться. Вилупки б''ються за вас: 55% вашої атаки отрутою щоходу протягом 5 ходів.', 'Warm, and already moving. Hatchlings fight for you: 55% of your attack as poison every turn for 5 turns.'),
  ('Hatchlings', 'Вилупки', 'Hatchlings'),
  ('Milk of the Mother', 'Материнське молоко', 'Milk of the Mother'),
  ('It is not milk. They do not mind. You heal 18% of max HP. You hit 15% harder for 3 turns.', 'Це не молоко. Вони не проти. Ви відновлюєте 18% макс. ОЗ. Ви б''єте на 15% сильніше протягом 3 ходів.', 'It is not milk. They do not mind. You heal 18% of max HP. You hit 15% harder for 3 turns.'),
  ('Hatching Day', 'День вилуплення', 'Hatching Day'),
  ('All of them, all at once. 200% poison damage. +80% if a creature you called is with you; it is used up. +1 Hunger.', 'Усі, і всі разом. 200% шкоди отрутою. +80%, якщо поруч є викликана вами істота; вона зникає. +1 Голоду.', 'All of them, all at once. 200% poison damage. +80% if a creature you called is with you; it is used up. +1 Hunger.'),
  ('They Were Hungry', 'Вони були голодні', 'They Were Hungry'),
  ('You only had to point. 220% poison damage. Grown Brood fights for you: 105% of your attack as poison every turn for 5 turns.', 'Вам досить було показати пальцем. 220% шкоди отрутою. Дорослий виводок б''ється за вас: 105% вашої атаки отрутою щоходу протягом 5 ходів.', 'You only had to point. 220% poison damage. Grown Brood fights for you: 105% of your attack as poison every turn for 5 turns.'),
  ('Grown Brood', 'Дорослий виводок', 'Grown Brood'),
  ('Do That Again', 'Ану ще раз', 'Do That Again'),
  ('You were watching the hands. 140% arcane damage. Your Echoes are ready 1 turn sooner.', 'Ви дивилися на руки. 140% шкоди таємною магією. Ваші Відлуння готові на 1 хід раніше.', 'You were watching the hands. 140% arcane damage. Your Echoes are ready 1 turn sooner.'),
  ('Quick Study', 'Швидке навчання', 'Quick Study'),
  ('You have it. No, wait. Now you have it. You get +15% critical hit chance for 3 turns. Your Echoes are ready 2 turns sooner. +1 Likeness.', 'Є. Ні, стривайте. Ось тепер є. Ви отримуєте +15% до шансу критичного удару протягом 3 ходів. Ваші Відлуння готові на 2 ходи раніше. +1 Подібності.', 'You have it. No, wait. Now you have it. You get +15% critical hit chance for 3 turns. Your Echoes are ready 2 turns sooner. +1 Likeness.'),
  ('Same But Better', 'Те саме, тільки краще', 'Same But Better'),
  ('You fixed the part with the elbow. 4 hits of 65%. +2 Likeness.', 'Те місце з ліктем ви виправили. 4 удари по 65%. +2 Подібності.', 'You fixed the part with the elbow. 4 hits of 65%. +2 Likeness.'),
  ('I Was Here First', 'Я тут від початку', 'I Was Here First'),
  ('You say it with such confidence. 340% arcane damage. Your Echoes are ready 3 turns sooner.', 'Ви кажете це так упевнено. 340% шкоди таємною магією. Ваші Відлуння готові на 3 ходи раніше.', 'You say it with such confidence. 340% arcane damage. Your Echoes are ready 3 turns sooner.'),
  ('Take the Smile', 'Забрати усмішку', 'Take the Smile'),
  ('It looks better on you. 140% arcane damage. The foe hits 25% softer for 3 turns.', 'Вам вона личить більше. 140% шкоди таємною магією. Ворог б''є на 25% слабше протягом 3 ходів.', 'It looks better on you. 140% arcane damage. The foe hits 25% softer for 3 turns.'),
  ('Wear It Well', 'Приміряти на себе', 'Wear It Well'),
  ('A little tight around the eyes. You gain a shield of 20% of max HP. You hit 20% harder for 3 turns. +1 Likeness.', 'Трохи тисне довкола очей. Ви отримуєте щит у 20% макс. ОЗ. Ви б''єте на 20% сильніше протягом 3 ходів. +1 Подібності.', 'A little tight around the eyes. You gain a shield of 20% of max HP. You hit 20% harder for 3 turns. +1 Likeness.'),
  ('Take the Name', 'Забрати ім''я', 'Take the Name'),
  ('Somebody calls it. You turn around. 230% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 'Хтось його кличе. Обертаєтеся ви. 230% шкоди таємною магією. Ворог б''є на 20% слабше протягом 2 ходів. Ворог не може вдаватися до особливих прийомів протягом 2 ходів.', 'Somebody calls it. You turn around. 230% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.'),
  ('Nobody Left Inside', 'Усередині нікого', 'Nobody Left Inside'),
  ('You knock, to be sure. 280% arcane damage. 440% on a foe under 35% HP. The foe hits 30% softer for 2 turns.', 'Ви стукаєте, щоб упевнитися. 280% шкоди таємною магією. 440% по ворогові, у якого менш ніж 35% ОЗ. Ворог б''є на 30% слабше протягом 2 ходів.', 'You knock, to be sure. 280% arcane damage. 440% on a foe under 35% HP. The foe hits 30% softer for 2 turns.'),
  ('Stand In', 'Вийти на заміну', 'Stand In'),
  ('Same coat, same walk. Nobody notices. You and your party gain a shield of 18% of max HP.', 'Те саме пальто, та сама хода. Ніхто не помічає. Ви й ваш загін отримуєте щит у 18% макс. ОЗ.', 'Same coat, same walk. Nobody notices. You and your party gain a shield of 18% of max HP.'),
  ('Whispered Line', 'Підказана репліка', 'Whispered Line'),
  ('From the side, without moving your lips. You and your party recover 10% of mana. You and your party hit 15% harder for 3 turns.', 'Збоку, не ворушачи губами. Ви й ваш загін відновлюєте 10% мани. Ви й ваш загін б''єте на 15% сильніше протягом 3 ходів.', 'From the side, without moving your lips. You and your party recover 10% of mana. You and your party hit 15% harder for 3 turns.'),
  ('Take Their Place', 'Стати на їхнє місце', 'Take Their Place'),
  ('You step in where the gap was. 180% arcane damage. You and your party heal 18% of max HP.', 'Ви стаєте туди, де була діра. 180% шкоди таємною магією. Ви й ваш загін відновлюєте 18% макс. ОЗ.', 'You step in where the gap was. 180% arcane damage. You and your party heal 18% of max HP.'),
  ('The Curtain Stays Up', 'Завіса не падає', 'The Curtain Stays Up'),
  ('As long as one of you can stand, it is still the first act. You and your party heal 22% of max HP. You and your party gain a shield of 20% of max HP. You and your party get +15% to every resistance for 3 turns.', 'Доки хоч хтось із вас стоїть, це ще перша дія. Ви й ваш загін відновлюєте 22% макс. ОЗ. Ви й ваш загін отримуєте щит у 20% макс. ОЗ. Ви й ваш загін отримуєте +15% до кожного опору протягом 3 ходів.', 'As long as one of you can stand, it is still the first act. You and your party heal 22% of max HP. You and your party gain a shield of 20% of max HP. You and your party get +15% to every resistance for 3 turns.'),
  ('Clean Cut', 'Чистий розріз', 'Clean Cut'),
  ('It takes a moment to come apart. 150% damage. Ignores resistances.', 'Воно розпадається не одразу. 150% шкоди. Ігнорує опори.', 'It takes a moment to come apart. 150% damage. Ignores resistances.'),
  ('Say Nothing', 'Ні слова', 'Say Nothing'),
  ('You put a finger where its voice was. 170% damage. The foe cannot use special moves for 2 turns. +1 Likeness.', 'Ви кладете палець туди, де був його голос. 170% шкоди. Ворог не може вдаватися до особливих прийомів протягом 2 ходів. +1 Подібності.', 'You put a finger where its voice was. 170% damage. The foe cannot use special moves for 2 turns. +1 Likeness.'),
  ('Edge of Nothing', 'Край нічого', 'Edge of Nothing'),
  ('You cannot see the blade from the side. That is the front. 250% damage. Ignores resistances.', 'Збоку леза не видно. Спереду теж. 250% шкоди. Ігнорує опори.', 'You cannot see the blade from the side. That is the front. 250% damage. Ignores resistances.'),
  ('The Unnamed Cut', 'Безіменний розріз', 'The Unnamed Cut'),
  ('The school that taught it does not exist. You checked. 260% damage. Ignores resistances. Always a critical hit.', 'Школи, що навчала його, не існує. Ви перевіряли. 260% шкоди. Ігнорує опори. Завжди критичний удар.', 'The school that taught it does not exist. You checked. 260% damage. Ignores resistances. Always a critical hit.'),
  ('Once More, Quieter', 'Ще раз, тихіше', 'Once More, Quieter'),
  ('It hears the blow before it feels it again. 130% arcane damage. Then 45% more every turn for 3 turns.', 'Воно чує удар, перш ніж відчути його вдруге. 130% шкоди таємною магією. Потім ще 45% щоходу протягом 3 ходів.', 'It hears the blow before it feels it again. 130% arcane damage. Then 45% more every turn for 3 turns.'),
  ('The Long Hall', 'Довга зала', 'The Long Hall'),
  ('The sound walks all the way to the end, and turns. 3 hits of 60% arcane. The foe takes 12% more damage for 3 turns. +1 Likeness.', 'Звук доходить до самого кінця й повертає назад. 3 удари по 60% таємною магією. Ворог зазнає на 12% більше шкоди протягом 3 ходів. +1 Подібності.', 'The sound walks all the way to the end, and turns. 3 hits of 60% arcane. The foe takes 12% more damage for 3 turns. +1 Likeness.'),
  ('Answer From the Well', 'Відповідь із колодязя', 'Answer From the Well'),
  ('You called down once. This is what came up. 180% arcane damage. Then 70% more every turn for 3 turns.', 'Якось ви гукнули вниз. Ось що піднялося. 180% шкоди таємною магією. Потім ще 70% щоходу протягом 3 ходів.', 'You called down once. This is what came up. 180% arcane damage. Then 70% more every turn for 3 turns.'),
  ('Every Voice at Once', 'Усі голоси разом', 'Every Voice at Once'),
  ('You can pick out your own, if you listen. 5 hits of 55% arcane. Then 60% more every turn for 4 turns.', 'Якщо дослухатися, можна впізнати й свій. 5 ударів по 55% таємною магією. Потім ще 60% щоходу протягом 4 ходів.', 'You can pick out your own, if you listen. 5 hits of 55% arcane. Then 60% more every turn for 4 turns.'),
  ('Echo: Piercing blow', 'Відлуння: Пробивний удар', 'Echo: Piercing blow'),
  ('There is armor, and then there is the rest. 180% damage. Ignores resistances.', 'Є обладунок, а є все інше. 180% шкоди. Ігнорує опори.', 'There is armor, and then there is the rest. 180% damage. Ignores resistances.'),
  ('Echo: Crushing blow', 'Відлуння: Нищівний удар', 'Echo: Crushing blow'),
  ('It liked to lift things and put them down. So do you. 250% damage.', 'Воно любило підняти й опустити. Ви теж. 250% шкоди.', 'It liked to lift things and put them down. So do you. 250% damage.'),
  ('Echo: Wind-up', 'Відлуння: Замах', 'Echo: Wind-up'),
  ('Everyone can see it coming. That is the good part. You hit 100% harder for 2 turns. It ends your turn.', 'Усі бачать, що буде. У цьому вся принада. Ви б''єте на 100% сильніше протягом 2 ходів. Це завершує ваш хід.', 'Everyone can see it coming. That is the good part. You hit 100% harder for 2 turns. It ends your turn.'),
  ('Echo: Flurry', 'Відлуння: Шквал', 'Echo: Flurry'),
  ('Three of them, before it can count to one. 3 hits of 75%.', 'Три, поки воно рахує до одного. 3 удари по 75%.', 'Three of them, before it can count to one. 3 hits of 75%.'),
  ('Echo: Rending strike', 'Відлуння: Роздирний удар', 'Echo: Rending strike'),
  ('You pull on the way out. 120% damage. Then 40% more every turn for 3 turns.', 'Витягуючи, ви смикаєте. 120% шкоди. Потім ще 40% щоходу протягом 3 ходів.', 'You pull on the way out. 120% damage. Then 40% more every turn for 3 turns.'),
  ('Echo: Searing strike', 'Відлуння: Пекучий удар', 'Echo: Searing strike'),
  ('The trick is to let go in time. 110% fire damage. Then 45% more every turn for 3 turns.', 'Головне вчасно відпустити. 110% шкоди вогнем. Потім ще 45% щоходу протягом 3 ходів.', 'The trick is to let go in time. 110% fire damage. Then 45% more every turn for 3 turns.'),
  ('Echo: Venom', 'Відлуння: Отрута', 'Echo: Venom'),
  ('It tasted bad. You kept some. 90% poison damage. Then 35% more every turn for 4 turns.', 'На смак було гидко. Трохи ви лишили. 90% шкоди отрутою. Потім ще 35% щоходу протягом 4 ходів.', 'It tasted bad. You kept some. 90% poison damage. Then 35% more every turn for 4 turns.'),
  ('Echo: Sunder', 'Відлуння: Розлам', 'Echo: Sunder'),
  ('Find the seam. There is always a seam. 150% damage. The foe takes 12% more damage for 3 turns.', 'Знайдіть шов. Шов є завжди. 150% шкоди. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'Find the seam. There is always a seam. 150% damage. The foe takes 12% more damage for 3 turns.'),
  ('Echo: Draining bite', 'Відлуння: Виснажливий укус', 'Echo: Draining bite'),
  ('You are only taking back what it took from somebody. 160% shadow damage. You drain 60% of the damage as HP.', 'Ви лише повертаєте те, що воно в когось забрало. 160% шкоди темрявою. Ви поглинаєте 60% шкоди як ОЗ.', 'You are only taking back what it took from somebody. 160% shadow damage. You drain 60% of the damage as HP.'),
  ('Echo: Lick wounds', 'Відлуння: Зализати рани', 'Echo: Lick wounds'),
  ('Not pretty. It works. You heal 22% of max HP.', 'Негарно. Зате діє. Ви відновлюєте 22% макс. ОЗ.', 'Not pretty. It works. You heal 22% of max HP.'),
  ('Echo: Chilling roar', 'Відлуння: Крижаний рик', 'Echo: Chilling roar'),
  ('The cold comes from somewhere under your ribs. 80% frost damage. The foe hits 30% softer for 3 turns.', 'Холод іде звідкись з-під ваших ребер. 80% шкоди холодом. Ворог б''є на 30% слабше протягом 3 ходів.', 'The cold comes from somewhere under your ribs. 80% frost damage. The foe hits 30% softer for 3 turns.'),
  ('Echo: Barrier', 'Відлуння: Бар''єр', 'Echo: Barrier'),
  ('You saw how it stood. You stand like that. You gain a shield of 30% of max HP.', 'Ви бачили, як воно стояло. Ви стоїте так само. Ви отримуєте щит у 30% макс. ОЗ.', 'You saw how it stood. You stand like that. You gain a shield of 30% of max HP.'),
  ('Echo: Mana burn', 'Відлуння: Спалення мани', 'Echo: Mana burn'),
  ('It burns blue, and it is not your blue. 110% arcane damage. You recover 25% of mana.', 'Горить синім, і це не ваша синь. 110% шкоди таємною магією. Ви відновлюєте 25% мани.', 'It burns blue, and it is not your blue. 110% arcane damage. You recover 25% of mana.'),
  ('Echo: Sealing shriek', 'Відлуння: Запечатувальний вереск', 'Echo: Sealing shriek'),
  ('You had to bite your own tongue to learn it. 100% arcane damage. The foe cannot use special moves for 2 turns.', 'Щоб навчитися, довелося прикусити власний язик. 100% шкоди таємною магією. Ворог не може вдаватися до особливих прийомів протягом 2 ходів.', 'You had to bite your own tongue to learn it. 100% arcane damage. The foe cannot use special moves for 2 turns.'),
  ('Echo: Stunning blow', 'Відлуння: Приголомшливий удар', 'Echo: Stunning blow'),
  ('Right between the eyes. If it has eyes. 130% damage. The foe misses its next attack.', 'Просто між очі. Якщо в нього є очі. 130% шкоди. Ворог пропускає наступну атаку.', 'Right between the eyes. If it has eyes. 130% damage. The foe misses its next attack.'),
  ('Echo: Counter stance', 'Відлуння: Контрстійка', 'Echo: Counter stance'),
  ('Go on. Your turn. You gain a shield of 8% of max HP. Until your next turn you answer every blow that lands on you for 150% of your attack.', 'Ну ж бо. Твоя черга. Ви отримуєте щит у 8% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 150% вашої атаки.', 'Go on. Your turn. You gain a shield of 8% of max HP. Until your next turn you answer every blow that lands on you for 150% of your attack.'),
  ('Echo: Hex', 'Відлуння: Прокляття', 'Echo: Hex'),
  ('You say its name the way it said yours. 100% arcane damage. The foe takes 20% more damage for 3 turns.', 'Ви вимовляєте його ім''я так, як воно вимовило ваше. 100% шкоди таємною магією. Ворог зазнає на 20% більше шкоди протягом 3 ходів.', 'You say its name the way it said yours. 100% arcane damage. The foe takes 20% more damage for 3 turns.'),
  ('Echo: Snatch', 'Відлуння: Вихопити', 'Echo: Snatch'),
  ('Only the good parts. 120% damage. The foe hits 15% softer for 3 turns. You hit 15% harder for 3 turns.', 'Лише найкраще. 120% шкоди. Ворог б''є на 15% слабше протягом 3 ходів. Ви б''єте на 15% сильніше протягом 3 ходів.', 'Only the good parts. 120% damage. The foe hits 15% softer for 3 turns. You hit 15% harder for 3 turns.'),
  ('Echo: Guard', 'Відлуння: Оборона', 'Echo: Guard'),
  ('You learned to wait from something that was better at it. You defend this turn. You gain a shield of 12% of max HP.', 'Чекати вас навчило те, що вміло це краще. Цього ходу ви захищаєтеся. Ви отримуєте щит у 12% макс. ОЗ.', 'You learned to wait from something that was better at it. You defend this turn. You gain a shield of 12% of max HP.'),
  ('Echo: Rally', 'Відлуння: Збір сил', 'Echo: Rally'),
  ('You shout. Something in you answers. You heal 10% of max HP. You hit 20% harder for 3 turns. It sheds your bleeding, burning and poison.', 'Ви кричите. Щось у вас відгукується. Ви відновлюєте 10% макс. ОЗ. Ви б''єте на 20% сильніше протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту.', 'You shout. Something in you answers. You heal 10% of max HP. You hit 20% harder for 3 turns. It sheds your bleeding, burning and poison.'),
  ('Gnawed Through', 'Прогризено наскрізь', 'Gnawed Through'),
  ('She starts with the door. Then the wall. Then you. 225% damage. The foe takes 17% more damage for 3 turns.', 'Вона починає з дверей. Тоді стіна. Тоді ви. 225% шкоди. Ворог зазнає на 17% більше шкоди протягом 3 ходів.', 'She starts with the door. Then the wall. Then you. 225% damage. The foe takes 17% more damage for 3 turns.'),
  ('Old Gnaw''s Patience', 'Терпіння Старого Гриза', 'Old Gnaw''s Patience'),
  ('He has been at the same bone for forty years. 180% damage. Then 60% more every turn for 3 turns.', 'Він гризе ту саму кістку вже сорок років. 180% шкоди. Потім ще 60% щоходу протягом 3 ходів.', 'He has been at the same bone for forty years. 180% damage. Then 60% more every turn for 3 turns.'),
  ('Last Order Under Water', 'Останній наказ під водою', 'Last Order Under Water'),
  ('Nobody heard it. Everybody obeyed. 120% frost damage. The foe hits 41% softer for 3 turns.', 'Ніхто його не почув. Усі виконали. 120% шкоди холодом. Ворог б''є на 41% слабше протягом 3 ходів.', 'Nobody heard it. Everybody obeyed. 120% frost damage. The foe hits 41% softer for 3 turns.'),
  ('Mouth of the Hill', 'Паща пагорба', 'Mouth of the Hill'),
  ('The hill opens. The hill closes. 375% fire damage.', 'Пагорб розтуляється. Пагорб стуляється. 375% шкоди вогнем.', 'The hill opens. The hill closes. 375% fire damage.'),
  ('Not Buried Yet', 'Ще не поховано', 'Not Buried Yet'),
  ('You get up. It is a habit by now. You heal 31% of max HP.', 'Ви встаєте. Це вже звичка. Ви відновлюєте 31% макс. ОЗ.', 'You get up. It is a habit by now. You heal 31% of max HP.'),
  ('Brine Kiss', 'Солоний поцілунок', 'Brine Kiss'),
  ('Salt first. Then everything else. 240% frost damage. You drain 60% of the damage as HP.', 'Спершу сіль. Тоді все інше. 240% шкоди холодом. Ви поглинаєте 60% шкоди як ОЗ.', 'Salt first. Then everything else. 240% frost damage. You drain 60% of the damage as HP.'),
  ('Quiet in the Reading Room', 'Тиша в читальні', 'Quiet in the Reading Room'),
  ('One finger to the lips. It has worked for nine hundred years. 150% frost damage. The foe cannot use special moves for 3 turns.', 'Палець до вуст. Діє вже дев''ятсот років. 150% шкоди холодом. Ворог не може вдаватися до особливих прийомів протягом 3 ходів.', 'One finger to the lips. It has worked for nine hundred years. 150% frost damage. The foe cannot use special moves for 3 turns.'),
  ('Unfinished Work', 'Незавершена робота', 'Unfinished Work'),
  ('The forge was left lit. Somebody meant to come back. 165% fire damage. Then 68% more every turn for 3 turns.', 'Горно лишили запаленим. Хтось збирався повернутися. 165% шкоди вогнем. Потім ще 68% щоходу протягом 3 ходів.', 'The forge was left lit. Somebody meant to come back. 165% fire damage. Then 68% more every turn for 3 turns.'),
  ('The Tide That Stays', 'Приплив, що лишається', 'The Tide That Stays'),
  ('It came in once, and it liked it here. You gain a shield of 42% of max HP.', 'Раз прийшов, і йому тут сподобалося. Ви отримуєте щит у 42% макс. ОЗ.', 'It came in once, and it liked it here. You gain a shield of 42% of max HP.'),
  ('Fingers in the Ore', 'Пальці в руді', 'Fingers in the Ore'),
  ('It takes what it likes. It likes everything. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 'Воно бере, що до вподоби. До вподоби йому все. 180% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів. Ви б''єте на 21% сильніше протягом 3 ходів.', 'It takes what it likes. It likes everything. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.'),
  ('The Ninth Stands', 'Дев''ятий стоїть', 'The Ninth Stands'),
  ('A flag goes up. Nobody alive is holding it. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 'Здіймається прапор. З живих його ніхто не тримає. Ви відновлюєте 14% макс. ОЗ. Ви б''єте на 28% сильніше протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту.', 'A flag goes up. Nobody alive is holding it. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.'),
  ('The King''s Thousand', 'Королівська тисяча', 'The King''s Thousand'),
  ('He does not bite. He gives orders. 3 hits of 113% poison.', 'Він не кусає. Він віддає накази. 3 удари по 113% отрутою.', 'He does not bite. He gives orders. 3 hits of 113% poison.'),
  ('The Long Winter', 'Довга зима', 'The Long Winter'),
  ('First the quiet. Then the door comes in. You hit 140% harder for 2 turns. It ends your turn.', 'Спершу тиша. Тоді влітають двері. Ви б''єте на 140% сильніше протягом 2 ходів. Це завершує ваш хід.', 'First the quiet. Then the door comes in. You hit 140% harder for 2 turns. It ends your turn.'),
  ('The Ninth Lamp', 'Дев''ята лампа', 'The Ninth Lamp'),
  ('When it goes out, so do they. 195% shadow damage. The foe misses its next attack.', 'Коли гасне вона, гаснуть і вони. 195% шкоди темрявою. Ворог пропускає наступну атаку.', 'When it goes out, so do they. 195% shadow damage. The foe misses its next attack.'),
  ('Slag Skin', 'Шлакова шкіра', 'Slag Skin'),
  ('Touch it. He never minded. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 'Торкніться. Він ніколи не був проти. Ви отримуєте щит у 11% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 210% вашої атаки.', 'Touch it. He never minded. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.'),
  ('Wreckers'' Hook', 'Гак берегових розбійників', 'Wreckers'' Hook'),
  ('It has pulled in better ships than this. 180% lightning damage. Then 60% more every turn for 3 turns.', 'Він витягав і кращі кораблі. 180% шкоди блискавкою. Потім ще 60% щоходу протягом 3 ходів.', 'It has pulled in better ships than this. 180% lightning damage. Then 60% more every turn for 3 turns.'),
  ('Struck From the Record', 'Викреслено зі списків', 'Struck From the Record'),
  ('One line of ink, and it was never here. 150% arcane damage. The foe takes 28% more damage for 3 turns.', 'Одна риска чорнилом, і його тут ніколи не було. 150% шкоди таємною магією. Ворог зазнає на 28% більше шкоди протягом 3 ходів.', 'One line of ink, and it was never here. 150% arcane damage. The foe takes 28% more damage for 3 turns.'),
  ('Eat the Armor', 'З''їсти обладунок', 'Eat the Armor'),
  ('Iron first. The soft part is for later. 225% shadow damage. The foe takes 17% more damage for 3 turns.', 'Спершу залізо. М''яке на потім. 225% шкоди темрявою. Ворог зазнає на 17% більше шкоди протягом 3 ходів.', 'Iron first. The soft part is for later. 225% shadow damage. The foe takes 17% more damage for 3 turns.'),
  ('End of the Shift', 'Кінець зміни', 'End of the Shift'),
  ('A bell rings, and something comes down. 375% damage.', 'Дзвонить дзвін, і щось падає згори. 375% шкоди.', 'A bell rings, and something comes down. 375% damage.'),
  ('Keeper of the Key', 'Хранитель ключа', 'Keeper of the Key'),
  ('He never lost one. He never opened one either. You defend this turn. You gain a shield of 17% of max HP.', 'Він жодного не загубив. І жодним нічого не відчинив. Цього ходу ви захищаєтеся. Ви отримуєте щит у 17% макс. ОЗ.', 'He never lost one. He never opened one either. You defend this turn. You gain a shield of 17% of max HP.'),
  ('Breathe In', 'Вдихніть', 'Breathe In'),
  ('It is already too late to hold it. 135% poison damage. Then 52% more every turn for 4 turns.', 'Затримувати подих уже пізно. 135% шкоди отрутою. Потім ще 52% щоходу протягом 4 ходів.', 'It is already too late to hold it. 135% poison damage. Then 52% more every turn for 4 turns.'),
  ('Weep for Me', 'Плач за мною', 'Weep for Me'),
  ('It is sorry now. It does not know what for. 120% shadow damage. The foe hits 41% softer for 3 turns.', 'Йому вже шкода. Чого саме, воно не знає. 120% шкоди темрявою. Ворог б''є на 41% слабше протягом 3 ходів.', 'It is sorry now. It does not know what for. 120% shadow damage. The foe hits 41% softer for 3 turns.'),
  ('Hollow Blessing', 'Порожнє благословення', 'Hollow Blessing'),
  ('Both hands on the head. Then he takes it back. 240% shadow damage. You drain 60% of the damage as HP.', 'Обидві долоні на чоло. Потім він забирає його назад. 240% шкоди темрявою. Ви поглинаєте 60% шкоди як ОЗ.', 'Both hands on the head. Then he takes it back. 240% shadow damage. You drain 60% of the damage as HP.'),
  ('The King''s Long Reach', 'Довга рука короля', 'The King''s Long Reach'),
  ('There was armor in the way. There was a crown behind it. 270% damage. Ignores resistances.', 'На шляху був обладунок. За ним була корона. 270% шкоди. Ігнорує опори.', 'There was armor in the way. There was a crown behind it. 270% damage. Ignores resistances.'),
  ('Never Put Out', 'Не погасити', 'Never Put Out'),
  ('They tried water. They tried sand. They tried running. 165% fire damage. Then 68% more every turn for 3 turns.', 'Пробували водою. Пробували піском. Пробували тікати. 165% шкоди вогнем. Потім ще 68% щоходу протягом 3 ходів.', 'They tried water. They tried sand. They tried running. 165% fire damage. Then 68% more every turn for 3 turns.'),
  ('Bell Under the Sea', 'Дзвін під морем', 'Bell Under the Sea'),
  ('You hear it in your teeth. 195% frost damage. The foe misses its next attack.', 'Його чути зубами. 195% шкоди холодом. Ворог пропускає наступну атаку.', 'You hear it in your teeth. 195% frost damage. The foe misses its next attack.'),
  ('Objection Noted', 'Заперечення занесено', 'Objection Noted'),
  ('It goes into the book. The book hits back. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 'Його записано до книги. Книга дає здачі. Ви отримуєте щит у 11% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 210% вашої атаки.', 'It goes into the book. The book hits back. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.'),
  ('Icefall', 'Льодоспад', 'Icefall'),
  ('First one piece of ice. Then the rest of the mountain. 3 hits of 113% frost.', 'Спершу одна крижина. Тоді решта гори. 3 удари по 113% холодом.', 'First one piece of ice. Then the rest of the mountain. 3 hits of 113% frost.'),
  ('Out of the Old Skin', 'Геть зі старої шкіри', 'Out of the Old Skin'),
  ('The wounds stay on the floor with it. You heal 31% of max HP.', 'Рани лишаються на підлозі разом із нею. Ви відновлюєте 31% макс. ОЗ.', 'The wounds stay on the floor with it. You heal 31% of max HP.'),
  ('Unpaid Balance', 'Неоплачений залишок', 'Unpaid Balance'),
  ('With interest. He wrote it down somewhere. 180% arcane damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 'З відсотками. Він це десь записав. 180% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів. Ви б''єте на 21% сильніше протягом 3 ходів.', 'With interest. He wrote it down somewhere. 180% arcane damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.'),
  ('Three Knocks', 'Три стуки', 'Three Knocks'),
  ('One. Two. Nobody waits for three. You hit 140% harder for 2 turns. It ends your turn.', 'Раз. Два. Третього ніхто не чекає. Ви б''єте на 140% сильніше протягом 2 ходів. Це завершує ваш хід.', 'One. Two. Nobody waits for three. You hit 140% harder for 2 turns. It ends your turn.'),
  ('By Imperial Order', 'З наказу імператора', 'By Imperial Order'),
  ('The form is correct. The seal is correct. Hand it over. 165% arcane damage. You recover 35% of mana.', 'Бланк правильний. Печатка правильна. Віддавайте. 165% шкоди таємною магією. Ви відновлюєте 35% мани.', 'The form is correct. The seal is correct. Hand it over. 165% arcane damage. You recover 35% of mana.'),
  ('Blackdamp', 'Чорний газ', 'Blackdamp'),
  ('The lamp goes out first. That is how you know. 135% poison damage. Then 52% more every turn for 4 turns.', 'Першою гасне лампа. Так і дізнаєтеся. 135% шкоди отрутою. Потім ще 52% щоходу протягом 4 ходів.', 'The lamp goes out first. That is how you know. 135% poison damage. Then 52% more every turn for 4 turns.'),
  ('Shutters Down', 'Віконниці донизу', 'Shutters Down'),
  ('Nothing gets out. He forgot to ask about in. You defend this turn. You gain a shield of 17% of max HP.', 'Назовні нічого не вийде. Про всередину він спитати забув. Цього ходу ви захищаєтеся. Ви отримуєте щит у 17% макс. ОЗ.', 'Nothing gets out. He forgot to ask about in. You defend this turn. You gain a shield of 17% of max HP.'),
  ('Low Water', 'Мала вода', 'Low Water'),
  ('The sea goes out, and takes its share. 240% frost damage. You drain 60% of the damage as HP.', 'Море відходить і забирає свою частку. 240% шкоди холодом. Ви поглинаєте 60% шкоди як ОЗ.', 'The sea goes out, and takes its share. 240% frost damage. You drain 60% of the damage as HP.'),
  ('Fool''s Vein', 'Жила для дурнів', 'Fool''s Vein'),
  ('It shone. He dug. It shone. 150% shadow damage. The foe takes 28% more damage for 3 turns.', 'Воно блищало. Він копав. Воно блищало. 150% шкоди темрявою. Ворог зазнає на 28% більше шкоди протягом 3 ходів.', 'It shone. He dug. It shone. 150% shadow damage. The foe takes 28% more damage for 3 turns.'),
  ('Behind the Veil', 'За серпанком', 'Behind the Veil'),
  ('She lifts it a little. Nobody has finished a sentence after that. 150% shadow damage. The foe cannot use special moves for 3 turns.', 'Вона ледь його піднімає. Після цього ще ніхто не договорив речення. 150% шкоди темрявою. Ворог не може вдаватися до особливих прийомів протягом 3 ходів.', 'She lifts it a little. Nobody has finished a sentence after that. 150% shadow damage. The foe cannot use special moves for 3 turns.'),
  ('The King Digs Tonight', 'Цієї ночі король копає', 'The King Digs Tonight'),
  ('Every pick in the dark goes up at once. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 'У темряві разом здіймаються всі кайла. Ви відновлюєте 14% макс. ОЗ. Ви б''єте на 28% сильніше протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту.', 'Every pick in the dark goes up at once. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.'),
  ('All of the Mountain', 'Уся гора', 'All of the Mountain'),
  ('You borrowed it. Put it down carefully. Or not. 375% damage.', 'Ви її позичили. Поставте обережно. Або ні. 375% шкоди.', 'You borrowed it. Put it down carefully. Or not. 375% damage.'),
  ('Mother of Pearl', 'Перламутр', 'Mother of Pearl'),
  ('Layer on layer, around the thing that hurt. You gain a shield of 42% of max HP.', 'Шар за шаром, довкола того, що боліло. Ви отримуєте щит у 42% макс. ОЗ.', 'Layer on layer, around the thing that hurt. You gain a shield of 42% of max HP.'),
  ('Measured for the Box', 'Мірка на труну', 'Measured for the Box'),
  ('One look. He is never wrong about the length. 270% shadow damage. Ignores resistances.', 'Один погляд. З довжиною він ніколи не помиляється. 270% шкоди темрявою. Ігнорує опори.', 'One look. He is never wrong about the length. 270% shadow damage. Ignores resistances.'),
  ('Gallows Pick', 'Шибеничне кайло', 'Gallows Pick'),
  ('It was made for rock. It was used for other things. 180% damage. Then 60% more every turn for 3 turns.', 'Його робили для каменю. Уживали для іншого. 180% шкоди. Потім ще 60% щоходу протягом 3 ходів.', 'It was made for rock. It was used for other things. 180% damage. Then 60% more every turn for 3 turns.'),
  ('Hung to Cure', 'Підвісити в''ялитися', 'Hung to Cure'),
  ('It needs a few more weeks. He can wait. 120% poison damage. The foe hits 41% softer for 3 turns.', 'Треба ще кілька тижнів. Він почекає. 120% шкоди отрутою. Ворог б''є на 41% слабше протягом 3 ходів.', 'It needs a few more weeks. He can wait. 120% poison damage. The foe hits 41% softer for 3 turns.'),
  ('One Good Breath', 'Один добрий подих', 'One Good Breath'),
  ('In through the leather. Out through everything. 165% fire damage. Then 68% more every turn for 3 turns.', 'Вдих крізь шкіру міхів. Видих крізь усе. 165% шкоди вогнем. Потім ще 68% щоходу протягом 3 ходів.', 'In through the leather. Out through everything. 165% fire damage. Then 68% more every turn for 3 turns.'),
  ('It Thought of That', 'Воно про це подумало', 'It Thought of That'),
  ('There is a lock on the inside as well. You gain a shield of 42% of max HP.', 'Зсередини теж є замок. Ви отримуєте щит у 42% макс. ОЗ.', 'There is a lock on the inside as well. You gain a shield of 42% of max HP.'),
  ('Seven Goes On', 'Сім працює далі', 'Seven Goes On'),
  ('One to Six have stopped. Nobody told Seven. 3 hits of 113% lightning.', 'Від Першого до Шостого вже стали. Сьомому ніхто не сказав. 3 удари по 113% блискавкою.', 'One to Six have stopped. Nobody told Seven. 3 hits of 113% lightning.'),
  ('Under Every Stone', 'Під кожним каменем', 'Under Every Stone'),
  ('You lift one. You put it back. 135% poison damage. Then 52% more every turn for 4 turns.', 'Ви піднімаєте один. Ви кладете його назад. 135% шкоди отрутою. Потім ще 52% щоходу протягом 4 ходів.', 'You lift one. You put it back. 135% poison damage. Then 52% more every turn for 4 turns.'),
  ('Struck Anew', 'Перекарбовано', 'Struck Anew'),
  ('Your face on it. Somebody else''s metal. 165% arcane damage. You recover 35% of mana.', 'Обличчя на ньому ваше. Метал чужий. 165% шкоди таємною магією. Ви відновлюєте 35% мани.', 'Your face on it. Somebody else''s metal. 165% arcane damage. You recover 35% of mana.'),
  ('Come and See', 'Підійдіть і гляньте', 'Come and See'),
  ('A small light, a long way down. 150% arcane damage. The foe takes 28% more damage for 3 turns.', 'Маленьке світло, дуже глибоко внизу. 150% шкоди таємною магією. Ворог зазнає на 28% більше шкоди протягом 3 ходів.', 'A small light, a long way down. 150% arcane damage. The foe takes 28% more damage for 3 turns.'),
  ('Audit', 'Ревізія', 'Audit'),
  ('He takes it apart to see what it cost. 225% arcane damage. The foe takes 17% more damage for 3 turns.', 'Він розбирає його, щоб дізнатися, скільки воно коштувало. 225% шкоди таємною магією. Ворог зазнає на 17% більше шкоди протягом 3 ходів.', 'He takes it apart to see what it cost. 225% arcane damage. The foe takes 17% more damage for 3 turns.'),
  ('Everything Grows Back', 'Усе відростає', 'Everything Grows Back'),
  ('He is patient, and he is mostly underground. You heal 31% of max HP.', 'Він терплячий, і здебільшого він під землею. Ви відновлюєте 31% макс. ОЗ.', 'He is patient, and he is mostly underground. You heal 31% of max HP.'),
  ('One More Shift', 'Ще одна зміна', 'One More Shift'),
  ('They were told it was the last. They were told that before. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.', 'Їм казали, що це остання. Їм і раніше так казали. Ви відновлюєте 14% макс. ОЗ. Ви б''єте на 28% сильніше протягом 3 ходів. Знімає з вас кровотечу, горіння й отруту.', 'They were told it was the last. They were told that before. You heal 14% of max HP. You hit 28% harder for 3 turns. It sheds your bleeding, burning and poison.'),
  ('Wax Over the Door', 'Двері під воском', 'Wax Over the Door'),
  ('By morning you cannot tell where the door was. You defend this turn. You gain a shield of 17% of max HP.', 'На ранок і не скажеш, де були двері. Цього ходу ви захищаєтеся. Ви отримуєте щит у 17% макс. ОЗ.', 'By morning you cannot tell where the door was. You defend this turn. You gain a shield of 17% of max HP.'),
  ('A Promise Is a Promise', 'Обіцянка є обіцянка', 'A Promise Is a Promise'),
  ('It was given before there was anyone to hear it. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.', 'Її дали, коли ще не було кому чути. Ви отримуєте щит у 11% макс. ОЗ. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 210% вашої атаки.', 'It was given before there was anyone to hear it. You gain a shield of 11% of max HP. Until your next turn you answer every blow that lands on you for 210% of your attack.'),
  ('Second Burial', 'Другий похорон', 'Second Burial'),
  ('The first one did not hold. 195% shadow damage. The foe misses its next attack.', 'Перший не втримав. 195% шкоди темрявою. Ворог пропускає наступну атаку.', 'The first one did not hold. 195% shadow damage. The foe misses its next attack.'),
  ('Unstitched', 'Розпорото', 'Unstitched'),
  ('One thread. The whole coat. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.', 'Одна нитка. І все пальто. 180% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів. Ви б''єте на 21% сильніше протягом 3 ходів.', 'One thread. The whole coat. 180% shadow damage. The foe hits 20% softer for 3 turns. You hit 21% harder for 3 turns.'),
  ('First One Out', 'Перший назовні', 'First One Out'),
  ('Nobody saw the others. You hit 140% harder for 2 turns. It ends your turn.', 'Решти ніхто не бачив. Ви б''єте на 140% сильніше протягом 2 ходів. Це завершує ваш хід.', 'Nobody saw the others. You hit 140% harder for 2 turns. It ends your turn.'),
  ('Cold Hands', 'Холодні руки', 'Cold Hands'),
  ('There were six of them once. He carries it alone now. 270% frost damage. Ignores resistances.', 'Колись їх було шестеро. Тепер він несе сам. 270% шкоди холодом. Ігнорує опори.', 'There were six of them once. He carries it alone now. 270% frost damage. Ignores resistances.'),
  ('Still Awake', 'Досі не спить', 'Still Awake'),
  ('It has not blinked. It would like to know why you did. 165% arcane damage. You recover 35% of mana.', 'Воно не кліпнуло. Воно хотіло б знати, чому кліпнули ви. 165% шкоди таємною магією. Ви відновлюєте 35% мани.', 'It has not blinked. It would like to know why you did. 165% arcane damage. You recover 35% of mana.'),
  ('The Choir Comes In', 'Вступає хор', 'The Choir Comes In'),
  ('All at once, and a little too early. 150% arcane damage. The foe cannot use special moves for 3 turns.', 'Усі разом і трохи зарано. 150% шкоди таємною магією. Ворог не може вдаватися до особливих прийомів протягом 3 ходів.', 'All at once, and a little too early. 150% arcane damage. The foe cannot use special moves for 3 turns.'),
  ('Ravener', 'Пожирач', 'Ravener'),
  ('Devourer', 'Пожирач', 'Devourer'),
  ('You eat what you beat. Hunger grows every turn and with every special move you see, and your next Echo eats all of it: harder hits, and health back. You can also wear hides, the traits of monsters you have beaten.', 'Ви їсте тих, кого здолали. Голод росте щоходу та з кожним особливим прийомом, який ви бачите, а ваше наступне Відлуння з''їдає його весь: б''є сильніше й повертає здоров''я. Ви також можете носити шкури, тобто риси здоланих монстрів.', 'You eat what you beat. Hunger grows every turn and with every special move you see, and your next Echo eats all of it: harder hits, and health back. You can also wear hides, the traits of monsters you have beaten.'),
  ('Doppelganger', 'Двійник', 'Doppelganger'),
  ('Copy', 'Копія', 'Copy'),
  ('You become the one you fight. Likeness grows every turn and with every special move you see, and makes its blows softer. At full Likeness your next Echo is a perfect copy: harder, and it clashes with any special move. In the ring you repeat a rival''s last skill.', 'Ви стаєте тим, з ким б''єтеся. Подібність росте щоходу та з кожним особливим прийомом, який ви бачите, і пом''якшує його удари. За повної Подібності ваше наступне Відлуння стає досконалою копією: воно сильніше й стикається з будь-яким особливим прийомом. На арені ви повторюєте останнє вміння суперника.', 'You become the one you fight. Likeness grows every turn and with every special move you see, and makes its blows softer. At full Likeness your next Echo is a perfect copy: harder, and it clashes with any special move. In the ring you repeat a rival''s last skill.'),
  ('Stonehide', 'Кам''яна шкіра', 'Stonehide'),
  ('You wear the hides of things that do not move. Shields, answered blows, and a body it hurts to hit.', 'Ви носите шкури того, що не рухається. Щити, удари у відповідь і тіло, по якому боляче бити.', 'You wear the hides of things that do not move. Shields, answered blows, and a body it hurts to hit.'),
  ('Wyrmblood', 'Зміїна кров', 'Wyrmblood'),
  ('Something old and hot woke up in your blood. Fire that keeps burning after you are done.', 'У вашій крові прокинулося щось давнє й гаряче. Вогонь, що горить і тоді, коли ви вже скінчили.', 'Something old and hot woke up in your blood. Fire that keeps burning after you are done.'),
  ('Packlord', 'Господар зграї', 'Packlord'),
  ('You learned to howl, and something howled back. Wolves that hunt at your side.', 'Ви навчилися вити, і щось завило у відповідь. Вовки, що полюють поруч із вами.', 'You learned to howl, and something howled back. Wolves that hunt at your side.'),
  ('Gorger', 'Ненажера', 'Gorger'),
  ('There is always room. Every blow feeds you, and a wounded foe is only a late dinner.', 'Місце є завжди. Кожен удар вас годує, а поранений ворог це просто пізня вечеря.', 'There is always room. Every blow feeds you, and a wounded foe is only a late dinner.'),
  ('Broodmother', 'Праматір', 'Broodmother'),
  ('You carried them a long way. Venomous young that crawl ahead of you, and burst when they must.', 'Ви довго їх несли. Отруйний виводок, що повзе попереду вас і вибухає, коли треба.', 'You carried them a long way. Venomous young that crawl ahead of you, and burst when they must.'),
  ('Copycat', 'Наслідувач', 'Copycat'),
  ('You do what they did, again and again, and a little better each time. Your Echoes come back sooner.', 'Ви робите те саме, що й вони, знову й знову, і щоразу трохи краще. Ваші Відлуння повертаються швидше.', 'You do what they did, again and again, and a little better each time. Your Echoes come back sooner.'),
  ('Facestealer', 'Крадій облич', 'Facestealer'),
  ('Piece by piece you take who they are, until there is not enough left to hit you with.', 'Шматок за шматком ви забираєте те, ким вони є, доки не лишається чим вас бити.', 'Piece by piece you take who they are, until there is not enough left to hit you with.'),
  ('Understudy', 'Дублер', 'Understudy'),
  ('You know everyone''s part. When somebody in your party falters, you are already standing there.', 'Ви знаєте всі ролі. Коли хтось із вашого загону схибить, ви вже стоїте на його місці.', 'You know everyone''s part. When somebody in your party falters, you are already standing there.'),
  ('Nullblade', 'Порожнє лезо', 'Nullblade'),
  ('No face, no name, no sound. Cuts that armor does not notice, and silence where the special move should be.', 'Ні обличчя, ні імені, ні звуку. Порізи, яких не помічає обладунок, і тиша там, де мав бути особливий прийом.', 'No face, no name, no sound. Cuts that armor does not notice, and silence where the special move should be.'),
  ('Echoer', 'Голос із колодязя', 'Echoer'),
  ('Everything you do happens again, a little later and a little quieter. The foe has to live through it more than once.', 'Усе, що ви робите, стається ще раз, трохи згодом і трохи тихіше. Ворогові доводиться пережити це не раз.', 'Everything you do happens again, a little later and a little quieter. The foe has to live through it more than once.'),
  ('Many Shapes', 'Багато подоб', 'Many Shapes'),
  ('Borrowed Years', 'Позичені роки', 'Borrowed Years'),
  ('No Face of My Own', 'Без власного обличчя', 'No Face of My Own'),
  ('Field Notes', 'Польові нотатки', 'Field Notes'),
  ('Old Rockfall', 'Давній обвал', 'Old Rockfall'),
  ('Weathered', 'Обвітрений камінь', 'Weathered'),
  ('Furnace Belly', 'Жарке черево', 'Furnace Belly'),
  ('Cold Blood, Hot Head', 'Холодна кров, гаряча голова', 'Cold Blood, Hot Head'),
  ('First to Eat', 'Першим до здобичі', 'First to Eat'),
  ('Howl in the Dark', 'Виття в темряві', 'Howl in the Dark'),
  ('Never Full', 'Завжди бракує', 'Never Full'),
  ('Strong Stomach', 'Міцний шлунок', 'Strong Stomach'),
  ('Warm Clutch', 'Тепла кладка', 'Warm Clutch'),
  ('Many Mouths', 'Багато ротів', 'Many Mouths'),
  ('Quick Fingers', 'Спритні пальці', 'Quick Fingers'),
  ('Good Ear', 'Добрий слух', 'Good Ear'),
  ('Borrowed Smile', 'Позичена усмішка', 'Borrowed Smile'),
  ('Drawer of Faces', 'Шухляда облич', 'Drawer of Faces'),
  ('Knows Every Part', 'Усі ролі напам''ять', 'Knows Every Part'),
  ('From the Wings', 'З-за лаштунків', 'From the Wings'),
  ('No Sound', 'Ні звуку', 'No Sound'),
  ('No Trace', 'Ні сліду', 'No Trace'),
  ('Long Corridor', 'Довгий коридор', 'Long Corridor'),
  ('Second Voice', 'Другий голос', 'Second Voice'),
  ('Bigger Jaws', 'Більші щелепи', 'Bigger Jaws'),
  ('You measured. They still fit.', 'Ви поміряли. Вони досі влазять.', 'You measured. They still fit.'),
  ('Never Quite Empty', 'Ніколи не порожньо', 'Never Quite Empty'),
  ('There is always a little left at the back.', 'Десь у глибині завжди трохи лишається.', 'There is always a little left at the back.'),
  ('Table Manners', 'Манери за столом', 'Table Manners'),
  ('First you knock. Then you eat.', 'Спершу ви стукаєте. Потім їсте.', 'First you knock. Then you eat.'),
  ('All Stomach', 'Самий шлунок', 'All Stomach'),
  ('You tried medicine once. You ate the jar.', 'Якось ви скуштували ліки. Разом зі слоїком.', 'You tried medicine once. You ate the jar.'),
  ('Thick Side Out', 'Товстим боком назовні', 'Thick Side Out'),
  ('Rough Side Out', 'Шорстким боком назовні', 'Rough Side Out'),
  ('Layer on Layer', 'Шар на шарі', 'Layer on Layer'),
  ('You have not seen the first one in years.', 'Першого ви не бачили вже багато років.', 'You have not seen the first one in years.'),
  ('Living Boulder', 'Живий валун', 'Living Boulder'),
  ('Moss Grows on You', 'На вас росте мох', 'Moss Grows on You'),
  ('You let it.', 'Ви не проти.', 'You let it.'),
  ('Older Than the Hill', 'Старше за пагорб', 'Older Than the Hill'),
  ('The hill asked how old you were. You said it should ask its mother.', 'Пагорб спитав, скільки вам років. Ви сказали йому спитати в матері.', 'The hill asked how old you were. You said it should ask its mother.'),
  ('Slow Smoulder', 'Повільне тління', 'Slow Smoulder'),
  ('Held Breath', 'Затриманий подих', 'Held Breath'),
  ('Old Fire', 'Старий вогонь', 'Old Fire'),
  ('It was somebody else''s. You kept it going.', 'Він був чужий. Ви не дали йому згаснути.', 'It was somebody else''s. You kept it going.'),
  ('Heart of the Wyrm', 'Серце змія', 'Heart of the Wyrm'),
  ('Smoke From the Nose', 'Дим із носа', 'Smoke From the Nose'),
  ('You tell people it is the cold.', 'Людям ви кажете, що це від холоду.', 'You tell people it is the cold.'),
  ('The Valley Below', 'Долина внизу', 'The Valley Below'),
  ('It looks so small. It looks so dry.', 'Вона така маленька. Вона така суха.', 'It looks so small. It looks so dry.'),
  ('Teeth First', 'Зубами вперед', 'Teeth First'),
  ('Shoulder to Shoulder', 'Плечем до плеча', 'Shoulder to Shoulder'),
  ('Pups', 'Вовченята', 'Pups'),
  ('You do not remember agreeing to this many.', 'Ви не пригадуєте, щоб погоджувалися на стількох.', 'You do not remember agreeing to this many.'),
  ('Alpha', 'Ватаг', 'Alpha'),
  ('They Sleep on Your Feet', 'Вони сплять у вас на ногах', 'They Sleep on Your Feet'),
  ('You have learned not to move.', 'Ви навчилися не ворушитися.', 'You have learned not to move.'),
  ('One Howl', 'Одне виття', 'One Howl'),
  ('It starts in one throat.', 'Воно починається в одному горлі.', 'It starts in one throat.'),
  ('Big Bites', 'Великими шматками', 'Big Bites'),
  ('Clean Bones', 'Чисті кістки', 'Clean Bones'),
  ('Wider Belt', 'Ширший пас', 'Wider Belt'),
  ('You made the last hole yourself.', 'Останню дірку ви пробили самотужки.', 'You made the last hole yourself.'),
  ('Bottomless', 'Бездонне черево', 'Bottomless'),
  ('Seconds', 'Друга порція', 'Seconds'),
  ('You did not ask. They did not argue.', 'Ви не питали. Вони не сперечалися.', 'You did not ask. They did not argue.'),
  ('The Table Too', 'І стіл теж', 'The Table Too'),
  ('It was oak. It was fine.', 'Дубовий. Нічого так.', 'It was oak. It was fine.'),
  ('Let Them Grow', 'Хай ростуть', 'Let Them Grow'),
  ('Let Them Bite', 'Хай кусають', 'Let Them Bite'),
  ('Shed Skins', 'Скинуті шкірки', 'Shed Skins'),
  ('Small ones. You keep them in a tin.', 'Маленькі. Ви тримаєте їх у бляшанці.', 'Small ones. You keep them in a tin.'),
  ('Mother of Many', 'Мати багатьох', 'Mother of Many'),
  ('Every One Has a Name', 'У кожного є ім''я', 'Every One Has a Name'),
  ('You do not mix them up. They do.', 'Ви їх не плутаєте. Вони себе плутають.', 'You do not mix them up. They do.'),
  ('They Come Home', 'Вони вертаються додому', 'They Come Home'),
  ('Always hungry. Always all of them.', 'Завжди голодні. Завжди всі.', 'Always hungry. Always all of them.'),
  ('Good Listener', 'Добрий слухач', 'Good Listener'),
  ('Four things about a person are enough.', 'Досить знати про людину чотири речі.', 'Four things about a person are enough.'),
  ('Better Than the Original', 'Краще за оригінал', 'Better Than the Original'),
  ('They asked which one was real. You voted.', 'Вони спитали, хто з двох справжній. Ви теж проголосували.', 'They asked which one was real. You voted.'),
  ('Finish Their Sentence', 'Договорити за них', 'Finish Their Sentence'),
  ('They hate that.', 'Вони цього терпіти не можуть.', 'They hate that.'),
  ('No Mirror Knows You', 'Жодне дзеркало вас не знає', 'No Mirror Knows You'),
  ('You looked for a while. It looked for you too.', 'Ви довго шукали. Воно теж шукало вас.', 'You looked for a while. It looked for you too.'),
  ('By Heart', 'Напам''ять', 'By Heart'),
  ('By Ear', 'На слух', 'By Ear'),
  ('Full Notebook', 'Списаний зошит', 'Full Notebook'),
  ('You had to buy a second one.', 'Довелося купити другий.', 'You had to buy a second one.'),
  ('Perfect Memory', 'Досконала пам''ять', 'Perfect Memory'),
  ('You Did It First', 'Ви зробили це першими', 'You Did It First'),
  ('They will not remember it that way.', 'Вони запам''ятають це інакше.', 'They will not remember it that way.'),
  ('Whose Move Was That', 'Чий це був прийом', 'Whose Move Was That'),
  ('Yours now.', 'Тепер ваш.', 'Yours now.'),
  ('Keep the Face', 'Лишити собі обличчя', 'Keep the Face'),
  ('Keep the Teeth', 'Лишити собі зуби', 'Keep the Teeth'),
  ('Row of Hooks', 'Рядок гачків', 'Row of Hooks'),
  ('One face on each. The last hook is empty.', 'На кожному обличчя. Останній гачок порожній.', 'One face on each. The last hook is empty.'),
  ('Nobody You Know', 'Хтось незнайомий', 'Nobody You Know'),
  ('Their Mother Waved', 'Їхня мати помахала рукою', 'Their Mother Waved'),
  ('You waved back.', 'Ви помахали у відповідь.', 'You waved back.'),
  ('Which Grave Is Yours', 'Котра могила ваша', 'Which Grave Is Yours'),
  ('You bring flowers to all of them.', 'Ви носите квіти на всі.', 'You bring flowers to all of them.'),
  ('Carry Them', 'Нести їх', 'Carry Them'),
  ('Push Them', 'Підштовхнути їх', 'Push Them'),
  ('Every Role', 'Кожна роль', 'Every Role'),
  ('You know where everyone should stand.', 'Ви знаєте, де хто має стояти.', 'You know where everyone should stand.'),
  ('Nobody Noticed', 'Ніхто й не помітив', 'Nobody Noticed'),
  ('The Applause Was for Someone Else', 'Оплески були не вам', 'The Applause Was for Someone Else'),
  ('You clapped too.', 'Ви теж плескали.', 'You clapped too.'),
  ('Ready in the Wings', 'Напоготові за лаштунками', 'Ready in the Wings'),
  ('Somebody falls. You are already walking.', 'Хтось падає. Ви вже йдете.', 'Somebody falls. You are already walking.'),
  ('One Cut Only', 'Лише один розріз', 'One Cut Only'),
  ('Quiet Feet', 'Тихі ноги', 'Quiet Feet'),
  ('Blank Page', 'Чиста сторінка', 'Blank Page'),
  ('No notes. No name. No blood on the floor.', 'Ні нотаток. Ні імені. Ні крові на підлозі.', 'No notes. No name. No blood on the floor.'),
  ('Nothing There', 'Там нічого немає', 'Nothing There'),
  ('They Heard Nothing', 'Вони нічого не чули', 'They Heard Nothing'),
  ('That is what they said, the ones who said anything.', 'Так вони казали. Ті, хто ще щось казав.', 'That is what they said, the ones who said anything.'),
  ('Not Even a Shadow', 'Навіть тіні немає', 'Not Even a Shadow'),
  ('It left. You did not ask it to stay.', 'Вона пішла. Ви не просили її лишитися.', 'It left. You did not ask it to stay.'),
  ('Near Wall', 'Ближня стіна', 'Near Wall'),
  ('Far Wall', 'Дальня стіна', 'Far Wall'),
  ('Old Cellar', 'Старий льох', 'Old Cellar'),
  ('You shouted into it once. It is still answering.', 'Якось ви гукнули в нього. Він досі відповідає.', 'You shouted into it once. It is still answering.'),
  ('The Voice Remains', 'Голос лишається', 'The Voice Remains'),
  ('Who Said That', 'Хто це сказав', 'Who Said That'),
  ('You did. On Tuesday.', 'Ви. У вівторок.', 'You did. On Tuesday.'),
  ('Silence, Then You', 'Тиша, а тоді ви', 'Silence, Then You'),
  ('It always comes back a little different.', 'Воно щоразу повертається трохи інакшим.', 'It always comes back a little different.'),
  ('Same to You', 'Навзаєм', 'Same to You'),
  ('You strike back for 65% of your attack and your skills are ready one turn sooner.', 'Ви б''єте у відповідь на 65% вашої атаки, а ваші вміння готові на хід раніше.', 'You strike back for 65% of your attack and your skills are ready one turn sooner.'),
  ('Same place. Same way. A little harder.', 'Туди само. Так само. Трохи сильніше.', 'Same place. Same way. A little harder.'),
  ('Seen It Before', 'Це ми вже бачили', 'Seen It Before'),
  ('The blow is halved, a shield worth 12% of your health goes up and the foe is left Marked.', 'Удар удвічі слабший, здіймається щит у 12% вашого здоров''я, а ворог отримує Мітку.', 'The blow is halved, a shield worth 12% of your health goes up and the foe is left Marked.'),
  ('The ending was known, so nobody stood there.', 'Кінець був відомий, тож там уже ніхто не стояв.', 'The ending was known, so nobody stood there.'),
  ('Play Dead', 'Прикинутися мертвим', 'Play Dead'),
  ('You stay on your feet with 10% health and a shield worth 25%. Once a fight.', 'Ви лишаєтеся на ногах із 10% здоров''я та щитом у 25%. Раз за бій.', 'You stay on your feet with 10% health and a shield worth 25%. Once a fight.'),
  ('It was a very good death. Practice helps.', 'Смерть вийшла дуже гарна. Тренування допомогли.', 'It was a very good death. Practice helps.'),
  ('Bottom of the Bowl', 'Дно миски', 'Bottom of the Bowl'),
  ('Ravener only. More skill damage.', 'Лише для Пожирача. Більше шкоди від умінь.', 'Ravener only. More skill damage.'),
  ('Mirror Practice', 'Вправи перед дзеркалом', 'Mirror Practice'),
  ('Doppelganger only. Every cooldown is shorter.', 'Лише для Двійника. Кожне перезаряджання коротше.', 'Doppelganger only. Every cooldown is shorter.'),
  ('Study: Many Shapes', 'Вивчення: Багато подоб', 'Study: Many Shapes'),
  ('The bonuses of the Many Shapes mastery grow while you wear it.', 'Бонуси майстерності «Багато подоб» зростають, поки ви її носите.', 'The bonuses of the Many Shapes mastery grow while you wear it.'),
  ('Study: Borrowed Years', 'Вивчення: Позичені роки', 'Study: Borrowed Years'),
  ('The bonuses of the Borrowed Years mastery grow while you wear it.', 'Бонуси майстерності «Позичені роки» зростають, поки ви її носите.', 'The bonuses of the Borrowed Years mastery grow while you wear it.'),
  ('Study: No Face of My Own', 'Вивчення: Без власного обличчя', 'Study: No Face of My Own'),
  ('The bonuses of the No Face of My Own mastery grow while you wear it.', 'Бонуси майстерності «Без власного обличчя» зростають, поки ви її носите.', 'The bonuses of the No Face of My Own mastery grow while you wear it.'),
  ('Study: Field Notes', 'Вивчення: Польові нотатки', 'Study: Field Notes'),
  ('The bonuses of the Field Notes mastery grow while you wear it.', 'Бонуси майстерності «Польові нотатки» зростають, поки ви її носите.', 'The bonuses of the Field Notes mastery grow while you wear it.'),
  ('Same Step', 'Крок у крок', 'Same Step'),
  ('Borrowed Hide', 'Позичена шкура', 'Borrowed Hide'),
  ('Bared Teeth', 'Вишкірені зуби', 'Bared Teeth'),
  ('Smells the Wound', 'Чує рану', 'Smells the Wound'),
  ('Shared Meal', 'Спільна трапеза', 'Shared Meal'),
  ('Second Mouth', 'Другий рот', 'Second Mouth'),
  ('Skill, every 5 turns: a bite for 170% damage that heals you 5%.', 'Уміння, кожні 5 ходів: укус на 170% шкоди, що зцілює вас на 5%.', 'Skill, every 5 turns: a bite for 170% damage that heals you 5%.'),
  ('Twice the Animal', 'Удвічі більший звір', 'Twice the Animal'),
  ('Your Walk', 'Ваша хода', 'Your Walk'),
  ('Your Voice', 'Ваш голос', 'Your Voice'),
  ('Your Eyes', 'Ваші очі', 'Your Eyes'),
  ('Every Fourth One Is Real', 'Кожен четвертий справжній', 'Every Fourth One Is Real'),
  ('Knows Where It Hurts', 'Знає, де болить', 'Knows Where It Hurts'),
  ('Stolen Trick', 'Украдений фокус', 'Stolen Trick'),
  ('Skill, every 4 turns: does what the foe did last, for 180% damage.', 'Уміння, кожні 4 ходи: повторює останнє, що зробив ворог, на 180% шкоди.', 'Skill, every 4 turns: does what the foe did last, for 180% damage.'),
  ('Nobody Can Tell', 'Ніхто не відрізнить', 'Nobody Can Tell'),
  ('Masked Stranger', 'Незнайомець у масці', 'Masked Stranger'),
  ('Never says a name, never takes the mask off, and fights exactly like whoever is standing opposite.', 'Ніколи не називає імені, ніколи не знімає маски й б''ється точнісінько так, як той, хто навпроти.', 'Never says a name, never takes the mask off, and fights exactly like whoever is standing opposite.'),
  ('Mimic trainer', 'Наставник міміків', 'Mimic trainer'),
  ('A Mimic who was somebody else last week. The lessons are good either way.', 'Мімік, що минулого тижня був кимось іншим. Уроки добрі в обох випадках.', 'A Mimic who was somebody else last week. The lessons are good either way.'),
  ('The Borrowed Trick', 'Позичений фокус', 'The Borrowed Trick'),
  ('Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.', 'Перемогти в бою може будь-хто. Я хочу, щоб ви його роздивилися. Ідіть до Мохової Улоговини, переможіть тричі й придивіться, як вони це роблять: куди йде вага, що роблять ноги перед зубами. А тоді вертайтеся й зробіть це зі мною.', 'Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.'),
  ('Chain blade', 'Ланцюгове лезо', 'Chain blade'),
  ('Two-handed. A blade on a chain: it hits with Agility from 3 steps, +3% crit, +2% dodge. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 'Дворучне. Лезо на ланцюгу: б''є Спритністю з 3 кроків, +3% до крит. удару, +2% до ухилення. Відсіч: ворог, що підступає ближче в межах вашої досяжності, отримує безкоштовний удар на 40%.', 'Two-handed. A blade on a chain: it hits with Agility from 3 steps, +3% crit, +2% dodge. Brace: a foe that steps closer inside your reach takes a free strike at 40%.'),
  ('Chain blades', 'Ланцюгові леза', 'Chain blades'),
  ('Blades on a chain, for the Mimic.', 'Леза на ланцюгу, для Міміка.', 'Blades on a chain, for the Mimic.'),
  ('Bronze Chain Blade', 'Бронзове ланцюгове лезо', 'Bronze Chain Blade'),
  ('Iron Chain Blade', 'Залізне ланцюгове лезо', 'Iron Chain Blade'),
  ('Steel Chain Blade', 'Сталеве ланцюгове лезо', 'Steel Chain Blade'),
  ('Fenforged Chain Blade', 'Болотоковане ланцюгове лезо', 'Fenforged Chain Blade'),
  ('Ashsteel Chain Blade', 'Попелосталеве ланцюгове лезо', 'Ashsteel Chain Blade'),
  ('Stormsteel Chain Blade', 'Грозосталеве ланцюгове лезо', 'Stormsteel Chain Blade'),
  ('Thornsteel Chain Blade', 'Терносталеве ланцюгове лезо', 'Thornsteel Chain Blade'),
  ('Duskiron Chain Blade', 'Сутінкове ланцюгове лезо', 'Duskiron Chain Blade'),
  ('Skyforged Chain Blade', 'Небосталеве ланцюгове лезо', 'Skyforged Chain Blade'),
  ('Heartstone Chain Blade', 'Серцекам''яне ланцюгове лезо', 'Heartstone Chain Blade'),
  ('Somebody else''s face, in good leather.', 'Чуже обличчя з доброї шкіри.', 'Somebody else''s face, in good leather.'),
  ('Fox Mask', 'Маска лисиці', 'Fox Mask'),
  ('Badger Mask', 'Маска борсука', 'Badger Mask'),
  ('Boar Mask', 'Маска вепра', 'Boar Mask'),
  ('Wolf Mask', 'Маска вовка', 'Wolf Mask'),
  ('Bear Mask', 'Маска ведмедя', 'Bear Mask'),
  ('Harpy Mask', 'Маска гарпії', 'Harpy Mask'),
  ('Wyvern Mask', 'Маска віверни', 'Wyvern Mask'),
  ('Basilisk Mask', 'Маска василіска', 'Basilisk Mask'),
  ('Griffon Mask', 'Маска грифона', 'Griffon Mask'),
  ('Wyrm Mask', 'Маска змія', 'Wyrm Mask'),
  ('Dock Chain', 'Портовий ланцюг', 'Dock Chain'),
  ('A hook, a chain and an idea.', 'Гак, ланцюг і задум.', 'A hook, a chain and an idea.'),
  ('Rat-Catcher''s Line', 'Щуроловова снасть', 'Rat-Catcher''s Line'),
  ('Nine small hooks. The ninth is for the rat that knows about the other eight.', 'Дев''ять малих гачків. Дев''ятий для щура, що знає про решту вісім.', 'Nine small hooks. The ninth is for the rat that knows about the other eight.'),
  ('Ferryman''s Hook', 'Перевізників гак', 'Ferryman''s Hook'),
  ('It has pulled in boats, nets and one bishop.', 'Він витягав човни, сіті й одного єпископа.', 'It has pulled in boats, nets and one bishop.'),
  ('Kennel Chain', 'Псарний ланцюг', 'Kennel Chain'),
  ('Whatever was on the other end is not there now.', 'Того, що було на другому кінці, там уже немає.', 'Whatever was on the other end is not there now.'),
  ('Bell Rope and Clapper', 'Мотузка й серце дзвону', 'Bell Rope and Clapper'),
  ('It still wants to ring.', 'Воно досі хоче дзвонити.', 'It still wants to ring.'),
  ('Grave Robber''s Swing', 'Розмах могильного злодія', 'Grave Robber''s Swing'),
  ('Good for locks. Good for whoever locked them.', 'Добре на замки. Добре й на тих, хто їх замкнув.', 'Good for locks. Good for whoever locked them.'),
  ('The Leash', 'Повідець', 'The Leash'),
  ('Hold the handle end. It is important to hold the handle end.', 'Тримайте за руків''я. Дуже важливо тримати саме за руків''я.', 'Hold the handle end. It is important to hold the handle end.'),
  ('Anchor''s Little Brother', 'Менший брат якоря', 'Anchor''s Little Brother'),
  ('It dreams of the sea floor.', 'Йому сниться морське дно.', 'It dreams of the sea floor.'),
  ('Drawbridge Links', 'Ланки звідного мосту', 'Drawbridge Links'),
  ('The bridge is still up. Nobody can get it down now.', 'Міст досі піднятий. Опустити його вже нічим.', 'The bridge is still up. Nobody can get it down now.'),
  ('Twice-Broken Chain', 'Двічі розірваний ланцюг', 'Twice-Broken Chain'),
  ('Both times by the same prisoner.', 'Обидва рази тим самим в''язнем.', 'Both times by the same prisoner.'),
  ('Censer of Knives', 'Кадило з ножів', 'Censer of Knives'),
  ('It smells of incense and of something else.', 'Пахне ладаном і чимось іще.', 'It smells of incense and of something else.'),
  ('Wyrm Tether', 'Зміїна прив''язь', 'Wyrm Tether'),
  ('The peg is still in the ground. The rope is here. You do the sums.', 'Кілок досі в землі. Прив''язь тут. Далі рахуйте самі.', 'The peg is still in the ground. The rope is here. You do the sums.'),
  ('The Long Goodbye', 'Довге прощання', 'The Long Goodbye'),
  ('It comes back. They do not.', 'Воно повертається. Вони ні.', 'It comes back. They do not.'),
  ('You start behind it. So did it.', 'Ви починаєте за ним. Воно теж так починало.', 'You start behind it. So did it.'),
  ('It ran. You learned when.', 'Воно тікало. Ви навчилися, коли саме.', 'It ran. You learned when.'),
  ('You are not quite here yet.', 'Вас тут іще не зовсім.', 'You are not quite here yet.'),
  ('It hurts. Good.', 'Болить. Добре.', 'It hurts. Good.'),
  ('You shout in a voice that is not yours. They come anyway.', 'Ви кричите чужим голосом. Вони однаково приходять.', 'You shout in a voice that is not yours. They come anyway.'),
  ('Nobody hugs you now.', 'Тепер вас ніхто не обіймає.', 'Nobody hugs you now.'),
  ('You walk in front. Nobody asked you to stop.', 'Ви йдете попереду. Ніхто не просив вас зупинитися.', 'You walk in front. Nobody asked you to stop.'),
  ('You were going to burst. You changed your mind.', 'Ви збиралися вибухнути. Ви передумали.', 'You were going to burst. You changed your mind.'),
  ('You have been hit by worse. You wear it.', 'Вас били й сильніше. Тепер ви це носите.', 'You have been hit by worse. You wear it.'),
  ('It was never where they thought. Neither are you.', 'Воно ніколи не було там, де думали. Ви теж.', 'It was never where they thought. Neither are you.'),
  ('For a moment there are two of you. Both of them hit.', 'На мить вас двоє. Б''ють обоє.', 'For a moment there are two of you. Both of them hit.'),
  ('It would not break. It wore out in the end. You will not.', 'Воно не ламалося. Урешті зносилося. Ви не зноситеся.', 'It would not break. It wore out in the end. You will not.'),
  ('You leave a scar, and in the morning it is gone.', 'Лишається шрам, а на ранок його нема.', 'You leave a scar, and in the morning it is gone.'),
  ('It eats when you do.', 'Воно їсть, коли їсте ви.', 'It eats when you do.'),
  ('It has pockets. You did not expect pockets.', 'У ній є кишені. Кишень ви не чекали.', 'It has pockets. You did not expect pockets.'),
  ('It remembers fire. It remembers frost. It remembers you.', 'Вона пам''ятає вогонь. Вона пам''ятає холод. Вона пам''ятає вас.', 'It remembers fire. It remembers frost. It remembers you.'),
  ('It keeps a list.', 'Вона веде список.', 'It keeps a list.'),
  ('It gets worse the longer you wait.', 'Що довше ви чекаєте, то гірше.', 'It gets worse the longer you wait.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
