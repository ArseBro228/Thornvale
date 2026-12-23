-- v0.35.2 "The Oathsworn": the eleventh class.
--   oath     a promise with a condition, sworn at the start of a fight (the first of the three a hero has readied). While it is on,
--            Weight grows by 1 a turn, up to 10, and every Weight adds damage: 2% and 1% more for each seal of the oath.
--   broken   when the hero does what was forsworn: the Weight comes down on them, and nobody believes them for 3 turns (Shame).
--   subclass a Vowkeeper is harder to hurt with every Weight. A Forsworn breaks oaths on purpose and throws the Weight at the foe.
-- New keys in skills.fx: weigh: n, heavy: x, breaks: x, snap: 1, swears: n, absolve: 1, sworn: n, forbid: [x, turns].
-- New keys on the mechanic (h_state.cm): kn [{i, b, s, r}] (readied oaths), o [ids that are on], ob (what breaks them), os (seals),
--   ow (damage for each Weight), ot (turns since sworn), br [broken in this fight], bk {id: [on purpose, not on purpose]}, sh (Shame), sw (By My Word),
--   a0 / a1 (what was done last turn / this turn). On a foe: m_state.fb / the ring's f.fb = forbidden moves.
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/oathsworn.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. An eleventh class, and what it swears
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''artificer''::text%' and pg_get_constraintdef(oid) not like '%''oathsworn''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''artificer''::text', '''artificer''::text, ''oathsworn''::text'));
  end loop;
end $$;

create table if not exists public.oaths (
  id text primary key, class text not null, sort int not null, name text not null,
  words text not null,       -- what the hero says
  rule text not null,        -- what breaks it, for the card
  breaks jsonb not null,     -- back, guard, item, heal, shield, wait, repeat, alt: 1; under: share of health; by: turns
  seals int not null, min_level int not null,
  subclass text references public.subclasses (id) on delete cascade, perk text);   -- a great oath belongs to a keystone
alter table public.oaths enable row level security;
drop policy if exists "oaths are public" on public.oaths;
create policy "oaths are public" on public.oaths for select using (true);
grant select on public.oaths to anon, authenticated;
do $$ begin
  drop trigger if exists content_note_ins on public.oaths;
  drop trigger if exists content_note_upd on public.oaths;
  drop trigger if exists content_note_del on public.oaths;
  drop trigger if exists content_note_trunc on public.oaths;
  create trigger content_note_ins after insert on public.oaths referencing new table as n for each statement execute function public.content_note_ins();
  create trigger content_note_upd after update on public.oaths referencing old table as o new table as n for each statement execute function public.content_note_upd();
  create trigger content_note_del after delete on public.oaths referencing old table as o for each statement execute function public.content_note_del();
  create trigger content_note_trunc after truncate on public.oaths for each statement execute function public.content_note_trunc();
  insert into public.content_changes (name) values ('oaths');
end $$;
select pg_temp.patch('public.tr_content_rows()', 'union all select ''Skills'', name, ''Answer: '' || id from public.answers', 'union all select ''Skills'', name, ''Oath: '' || id from public.oaths
    union all select ''Skills'', words, ''Oath, the words: '' || name from public.oaths
    union all select ''Skills'', rule, ''Oath, what breaks it: '' || name from public.oaths
    union all select ''Skills'', name, ''Answer: '' || id from public.answers');

select pg_temp.patch('public.skill_tags(public.skills)', 'case when s.buff_k = ''ward'' then ''Resist'' end', 'case when s.buff_k = ''ward'' or s.fx ? ''sworn'' then ''Resist'' end');

alter table public.characters add column if not exists oaths text[] not null default '{}';           -- readied, in order, three at most
alter table public.characters add column if not exists oath_book jsonb not null default '{}'::jsonb;   -- {id: {k: fights won with it, s: broken on purpose, b: broken}}

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------
-- ---- data (written by scripts/newclass/build.mjs) ----
-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('vowkeeper', 'oathsworn', 'Vowkeeper', 'Kept oaths', 'What you say, you do. The longer you keep an oath, the heavier you hit and the less you feel. Pick the promise you can keep, and then keep it.', '{"hp_pct":0.08,"def_pct":0.08,"dmg_pct":0.04}', 21),
('forsworn', 'oathsworn', 'Forsworn', 'Broken oaths', 'An oath is a loaded thing. You swear it, you let it grow heavy, and then you break it over somebody. There is always another one to swear.', '{"dmg_pct":0.1,"crit":0.03,"tenacity":0.05}', 22)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('judge', 'oathsworn', 'Judge', 'You swear for both of you. The foe was not asked, and it costs the foe more.', 1, 'vowkeeper'),
('pilgrim', 'oathsworn', 'Pilgrim', 'It is a long road, and you are walking all of it. Bring somebody. Bring bread.', 2, 'vowkeeper'),
('silentiary', 'oathsworn', 'Silentiary', 'You gave up talking. Everything you did not say is still in there, and it wants out.', 3, 'vowkeeper'),
('martyr', 'oathsworn', 'Martyr', 'Somebody has to be hit. You keep raising your hand.', 4, 'vowkeeper'),
('gatewarden', 'oathsworn', 'Gatewarden', 'There is a gate behind you. Nobody has ever seen it, because nobody has ever got past you.', 5, 'vowkeeper'),
('perjurer', 'oathsworn', 'Perjurer', 'It is all true until the last sentence. That one is for the foe.', 1, 'forsworn'),
('turncoat', 'oathsworn', 'Turncoat', 'You have fought for everybody. They were all very grateful, up to a point.', 2, 'forsworn'),
('avenger', 'oathsworn', 'Avenger', 'You swore not to do this. That was before the farm.', 3, 'forsworn'),
('renegade', 'oathsworn', 'Renegade', 'You left the order, the army and the choir. You kept the sword and one good song.', 4, 'forsworn'),
('blackguard', 'oathsworn', 'Blackguard', 'You broke the first oath a long time ago. It gets easier. That is the frightening part.', 5, 'forsworn')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (60)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('first_word', 'oathsworn', 'First Word', 'You say it with the flat of the blade. It is understood. 150% damage. +1 Weight while an oath is on you.', 1, 4, 1, 'class', null, 'physical', 10, 0, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"weigh":1}'),
('no_means_no', 'oathsworn', 'No Means No', 'You said it politely the first time. 130% damage. The foe hits 20% softer for 2 turns.', 5, 5, 5, 'class', null, 'physical', 15, 197, false, 1.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('your_bit_of_ground', 'oathsworn', 'Your Bit of Ground', 'The ground is the same everywhere. This bit is yours. You gain a shield of 18% of max HP. +1 Weight while an oath is on you.', 10, 6, 10, 'class', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.18, 1, 'physical', null, false, null, 0, 0, null, '{"weigh":1}'),
('heavy_words', 'oathsworn', 'Heavy Words', 'They fall slowly. They do land. 140% damage. +14% for each Weight you carry.', 15, 6, 15, 'class', null, 'physical', 26, 1142, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"heavy":0.14}'),
('look_me_in_the_eye', 'oathsworn', 'Look Me in the Eye', 'It is hard to look away from somebody who means it. 150% arcane damage. For 3 turns every special move of the foe costs it 80% of your attack.', 22, 7, 22, 'class', null, 'physical', 30, 2108, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"forbid":[0.8,3]}'),
('bell_without_a_tongue', 'oathsworn', 'Bell Without a Tongue', 'Nobody hears it. Everybody turns around. 220% damage. The foe misses its next attack.', 30, 8, 30, 'class', null, 'physical', 50, 3463, true, 2.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('clear_conscience', 'oathsworn', 'Clear Conscience', 'You sleep well. It shows. You heal 24% of max HP. It sheds your bleeding, burning and poison. +1 Weight while an oath is on you.', 38, 9, 38, 'class', null, 'support', 45, 5055, true, 0, 1, false, false, 0.24, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"cleanse":1,"weigh":1}'),
('said_three_times', 'oathsworn', 'Said Three Times', 'The third time is for you. 3 hits of 95%. +1 Weight while an oath is on you.', 45, 7, 47, 'class', null, 'physical', 60, 7000, false, 0.95, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"weigh":1}'),
('here_and_no_further', 'oathsworn', 'Here and No Further', 'There is no line. They stop at it. 220% damage. The foe hits 25% softer for 3 turns. You gain a shield of 15% of max HP.', 55, 9, 48, 'class', null, 'physical', 65, 10500, false, 2.2, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0.15, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('the_last_promise', 'oathsworn', 'The Last Promise', 'You kept it for the end. You keep everything. 250% damage. +22% for each Weight you carry.', 65, 10, 49, 'class', null, 'physical', 95, 15000, false, 2.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"heavy":0.22}'),
('long_patience', 'oathsworn', 'Long Patience', 'You can wait. There is a chair, and you are not using it. You get +10% to every resistance for 3 turns. +3 Weight while an oath is on you.', 10, 6, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'ward', 0.1, 3, 'vowkeeper', '{"weigh":3}'),
('held_to_it', 'oathsworn', 'Held to It', 'It is not the sword they lean away from. 150% damage. +10% for each Weight you carry.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'vowkeeper', '{"heavy":0.1}'),
('unmoved', 'oathsworn', 'Unmoved', 'They push. It is good exercise for them. You heal 8% of max HP. You gain a shield of 16% of max HP.', 16, 6, 76, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0.08, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.16, 1, 'physical', null, false, null, 0, 0, 'vowkeeper', '{}'),
('a_reminder', 'oathsworn', 'A Reminder', 'You do not raise your voice. You raise the other thing. 180% damage. The foe takes 12% more damage for 3 turns.', 19, 7, 79, 'role', null, 'physical', 26, 1668, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'vowkeeper', '{"mark":[0.12,3]}'),
('fingers_crossed', 'oathsworn', 'Fingers Crossed', 'Behind your back. It counts. You get +10% critical hit chance for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 10, 6, 70, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'crit', 0.1, 3, 'forsworn', '{"swears":2}'),
('under_the_table', 'oathsworn', 'Under the Table', 'You were still shaking hands. 160% damage. The foe hits 15% softer for 2 turns.', 13, 6, 73, 'role', null, 'physical', 20, 909, false, 1.6, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'forsworn', '{}'),
('technically', 'oathsworn', 'Technically', 'You never said which door. 130% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +40% for each Weight, and all of it is spent.', 16, 6, 76, 'role', null, 'physical', 24, 1267, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'forsworn', '{"breaks":0.4}'),
('nobody_is_perfect', 'oathsworn', 'Nobody Is Perfect', 'You forgive yourself. It takes a moment. You heal 16% of max HP. Ends your Shame, and every oath you broke in this fight can be sworn again.', 19, 7, 79, 'role', null, 'support', 26, 1668, false, 0, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, 'forsworn', '{"absolve":1}'),
('order_in_the_room', null, 'Order in the Room', 'You have not even lifted the hammer. 140% arcane damage. For 3 turns every special move of the foe costs it 120% of your attack.', 20, 5, 120, 'subclass', 'judge', 'physical', 22, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"forbid":[1.2,3]}'),
('exhibit_one', null, 'Exhibit One', 'It still has its teeth in. 180% damage. The foe takes 15% more damage for 3 turns.', 26, 6, 126, 'subclass', 'judge', 'physical', 34, 2755, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"mark":[0.15,3]}'),
('overruled', null, 'Overruled', 'Whatever it was about to say. 180% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 33, 7, 133, 'subclass', 'judge', 'physical', 46, 4034, false, 1.8, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"seal":2}'),
('the_sentence', null, 'The Sentence', 'It is short. Most of them are. 220% damage. 340% on a foe under 35% HP. +12% for each Weight you carry.', 40, 9, 140, 'subclass', 'judge', 'physical', 65, 5488, true, 2.2, 1, false, false, 0, 0, 0, 0, 0.35, 3.4, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"heavy":0.12}'),
('good_boots', null, 'Good Boots', 'You have had them for nine years. Nine years, four soles. You heal 10% of max HP. You hit 15% harder for 3 turns. +1 Weight while an oath is on you.', 20, 5, 120, 'subclass', 'pilgrim', 'support', 22, 1810, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.15, 3, null, '{"weigh":1}'),
('walking_stick', null, 'Walking Stick', 'It is also for dogs. 170% damage. You drain 30% of the damage as HP.', 26, 6, 126, 'subclass', 'pilgrim', 'physical', 34, 2755, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('shared_loaf', null, 'Shared Loaf', 'You break it badly. They get the big half. You and your party heal 20% of max HP. You and your party recover 5% of mana.', 33, 7, 133, 'subclass', 'pilgrim', 'support', 46, 4034, false, 0, 1, false, false, 0.2, 0.05, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('the_road_goes_on', null, 'The Road Goes On', 'You do not stop for this. You barely slow down. 230% arcane damage. +12% for each Weight you carry. You heal 16% of max HP.', 40, 9, 140, 'subclass', 'pilgrim', 'physical', 65, 5488, true, 2.3, 1, false, false, 0.16, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"heavy":0.12}'),
('finger_to_the_lips', null, 'Finger to the Lips', 'It works on birds, too. 140% arcane damage. The foe misses its next attack.', 20, 5, 120, 'subclass', 'silentiary', 'physical', 22, 1810, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('unsaid', null, 'Unsaid', 'They are still waiting for the end of the sentence. You hit 20% harder for 3 turns. +2 Weight while an oath is on you.', 26, 6, 126, 'subclass', 'silentiary', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'atk', 0.2, 3, null, '{"weigh":2}'),
('empty_chapel', null, 'Empty Chapel', 'You can hear the dust. 200% arcane damage. The foe hits 20% softer for 3 turns.', 33, 7, 133, 'subclass', 'silentiary', 'physical', 46, 4034, false, 2, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('eleven_years', null, 'Eleven Years', 'One word. You had been saving it. 260% arcane damage. +26% for each Weight you carry.', 40, 9, 140, 'subclass', 'silentiary', 'physical', 65, 5488, true, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"heavy":0.26}'),
('over_here', null, 'Over Here', 'You tap your chest twice. You get +15% to every resistance for 3 turns. Until your next turn you answer every blow that lands on you for 60% of your attack. +1 Weight while an oath is on you.', 20, 5, 120, 'subclass', 'martyr', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'ward', 0.15, 3, null, '{"counter":0.6,"weigh":1}'),
('old_wound', null, 'Old Wound', 'It hurts. That is how you know where it is. 220% damage. It costs you 6% of your max HP. +1 Weight while an oath is on you.', 26, 6, 126, 'subclass', 'martyr', 'physical', 34, 2755, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"hp_cost":0.06,"weigh":1}'),
('red_thread', null, 'Red Thread', 'You pull. It is tied to both of you. 170% damage. The foe hits 15% softer for 2 turns. You drain 50% of the damage as HP.', 33, 7, 133, 'subclass', 'martyr', 'physical', 46, 4034, false, 1.7, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0.5, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('all_of_it', null, 'All of It', 'You were not going to need it afterwards. 300% fire damage. +20% for each Weight you carry. It costs you 12% of your max HP.', 40, 9, 140, 'subclass', 'martyr', 'physical', 65, 5488, true, 3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"hp_cost":0.12,"heavy":0.2}'),
('closed', null, 'Closed', 'There is a sign. You are the sign. You defend this turn. You gain a shield of 20% of max HP. +1 Weight while an oath is on you.', 20, 5, 120, 'subclass', 'gatewarden', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.2, 1, 'physical', null, false, null, 0, 0, null, '{"weigh":1}'),
('door_in_the_face', null, 'Door in the Face', 'You closed it quickly. That was the whole trick. 180% damage. The foe misses its next attack.', 26, 6, 126, 'subclass', 'gatewarden', 'physical', 34, 2755, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('who_goes_there', null, 'Who Goes There', 'You know who. You like to ask. 150% damage. The foe takes 10% more damage for 3 turns. You gain a shield of 14% of max HP.', 33, 7, 133, 'subclass', 'gatewarden', 'physical', 46, 4034, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.14, 1, 'physical', null, false, null, 0, 0, null, '{"mark":[0.1,3]}'),
('not_tonight', null, 'Not Tonight', 'You have said it to kings. 230% damage. +14% for each Weight you carry. You gain a shield of 25% of max HP.', 40, 9, 140, 'subclass', 'gatewarden', 'physical', 65, 5488, true, 2.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 2, 'physical', null, false, null, 0, 0, null, '{"heavy":0.14}'),
('hand_on_the_book', null, 'Hand on the Book', 'It is a cookbook. Nobody looked. You get +12% critical hit chance for 3 turns. You swear the next oath of your list at once, with 3 Weight on it. If an oath is on you already, it gains the Weight.', 20, 5, 120, 'subclass', 'perjurer', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'crit', 0.12, 3, null, '{"swears":3}'),
('home_all_night', null, 'Home All Night', 'Your neighbour will confirm it. Your neighbour is also you. 190% shadow damage. The foe takes 12% more damage for 3 turns.', 26, 6, 126, 'subclass', 'perjurer', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"mark":[0.12,3]}'),
('cross_examination', null, 'Cross-Examination', 'You ask the same thing four times and write down the difference. 4 hits of 60% arcane.', 33, 7, 133, 'subclass', 'perjurer', 'physical', 46, 4034, false, 0.6, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('every_word_of_it', null, 'Every Word of It', 'You even cried a little. 200% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. Always a critical hit.', 40, 9, 140, 'subclass', 'perjurer', 'physical', 65, 5488, true, 2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"breaks":0.45}'),
('coat_inside_out', null, 'Coat Inside Out', 'Red outside, green inside. You do not ask who wears green. You gain a shield of 18% of max HP. You get +12% to every resistance for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.', 20, 5, 120, 'subclass', 'turncoat', 'support', 22, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.18, 1, 'shadow', null, false, 'ward', 0.12, 3, null, '{"absolve":1}'),
('nothing_personal', null, 'Nothing Personal', 'It never is. That is what they mind. 190% damage. The foe hits 15% softer for 3 turns.', 26, 6, 126, 'subclass', 'turncoat', 'physical', 34, 2755, false, 1.9, 1, false, false, 0, 0, 0.15, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('between_two_chairs', null, 'Between Two Chairs', 'You are comfortable there. 2 hits of 90%. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 33, 7, 133, 'subclass', 'turncoat', 'physical', 46, 4034, false, 0.9, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"swears":2}'),
('from_the_inside', null, 'From the Inside', 'They had such a good gate. 190% shadow damage. Ignores resistances. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent.', 40, 9, 140, 'subclass', 'turncoat', 'physical', 65, 5488, true, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"breaks":0.45,"pierce":1}'),
('the_list', null, 'The List', 'It is short. It was longer. 180% damage. The foe takes 15% more damage for 3 turns.', 20, 5, 120, 'subclass', 'avenger', 'physical', 22, 1810, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"mark":[0.15,3]}'),
('you_remember_me', null, 'You Remember Me', 'It does not. It will. 170% damage. You drain 40% of the damage as HP.', 26, 6, 126, 'subclass', 'avenger', 'physical', 34, 2755, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.4, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('the_ninth_winter', null, 'The Ninth Winter', 'You counted them at the same window. 210% frost damage. Then 35% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'avenger', 'physical', 46, 4034, false, 2.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('for_all_of_them', null, 'For All of Them', 'You say the names. It takes a while. The foe waits. 170% fire damage. 300% on a foe under 40% HP. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent.', 40, 9, 140, 'subclass', 'avenger', 'physical', 65, 5488, true, 1.7, 1, false, false, 0, 0, 0, 0, 0.4, 3, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"breaks":0.42}'),
('torn_badge', null, 'Torn Badge', 'There is still thread on the sleeve. 2 hits of 90%. The foe hits 15% softer for 2 turns. The foe cannot use special moves for 1 turn.', 20, 5, 120, 'subclass', 'renegade', 'physical', 22, 1810, false, 0.9, 2, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"seal":1}'),
('house_rules', null, 'House Rules', 'There are two. The second one changes. You hit 25% harder for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.', 26, 6, 126, 'subclass', 'renegade', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.25, 3, null, '{"absolve":1}'),
('door_off_its_hinges', null, 'Door Off Its Hinges', 'You were asked to leave. You took it with you. 220% damage. Ignores resistances.', 33, 7, 133, 'subclass', 'renegade', 'physical', 46, 4034, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"pierce":1}'),
('burn_the_colours', null, 'Burn the Colours', 'It was heavier than it looked. It always had been. 2 hits of 95% fire. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent. Then 40% more every turn for 3 turns.', 40, 9, 140, 'subclass', 'renegade', 'physical', 65, 5488, true, 0.95, 2, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"breaks":0.42}'),
('rust_and_roses', null, 'Rust and Roses', 'You kept the crest. You painted over the motto. 170% shadow damage. The foe hits 20% softer for 3 turns.', 20, 5, 120, 'subclass', 'blackguard', 'physical', 22, 1810, false, 1.7, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('bad_company', null, 'Bad Company', 'They look up when you come in. Then they look down. You hit 20% harder for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 26, 6, 126, 'subclass', 'blackguard', 'support', 34, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'atk', 0.2, 3, null, '{"swears":2}'),
('black_water', null, 'Black Water', 'From the well behind the castle. You know what is in it. You put it there. 140% poison damage. Then 45% more every turn for 4 turns.', 33, 7, 133, 'subclass', 'blackguard', 'physical', 46, 4034, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 4, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('the_knight_who_did_not_come', null, 'The Knight Who Did Not Come', 'They lit a lamp for you. It is still burning. 210% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. The foe hits 30% softer for 3 turns.', 40, 9, 140, 'subclass', 'blackguard', 'physical', 65, 5488, true, 2.1, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"breaks":0.45}'),
('my_word', 'oathsworn', 'By My Word', 'You say it once more, slower. For this turn and the next every Weight counts double, and nothing you do or suffer breaks your oath. It takes 5 Weight, keeps all of it, and costs no mana and no turn.', 10, 7, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, 'vowkeeper', '{"sworn":2}'),
('break_it', 'oathsworn', 'Break It', 'You knew you would. You only waited for the right moment. Breaks your own oath on purpose and throws all its Weight at the foe: 35% shadow damage for each Weight, and a tenth more for every seal after the first. It takes 3 Weight at least. No pain, no Shame: you can swear the next oath at once.', 10, 2, 191, 'kit', null, 'physical', 0, 0, false, 0.35, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'shadow', null, false, null, 0, 0, 'forsworn', '{"breaks":0.35,"snap":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_clear_voice', 'oathsworn', null, 'Clear Voice', '{"atk_pct":0.12,"skill_pct":0.1}', 0),
('m_straight_back', 'oathsworn', null, 'Straight Back', '{"hp_pct":0.15,"def_pct":0.06}', 1),
('m_nothing_to_lose', 'oathsworn', null, 'Nothing to Lose', '{"crit":0.06,"crit_dmg":0.3,"hp_pct":-0.06}', 2),
('m_credit_at_the_inn', 'oathsworn', null, 'Credit at the Inn', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_dry_voice', 'oathsworn', 'judge', 'Dry Voice', '{"atk_pct":0.1,"crit":0.04}', 4),
('m_both_sides_heard', 'oathsworn', 'judge', 'Both Sides Heard', '{"skill_pct":0.12,"pen":0.04}', 5),
('m_blisters_long_gone', 'oathsworn', 'pilgrim', 'Blisters Long Gone', '{"hp_pct":0.12,"regen":0.01}', 6),
('m_nothing_in_the_bag', 'oathsworn', 'pilgrim', 'Nothing in the Bag', '{"heal_power":0.2,"def_pct":0.06}', 7),
('m_felt_soles', 'oathsworn', 'silentiary', 'Felt Soles', '{"skill_pct":0.14,"dodge":0.03}', 8),
('m_written_down_instead', 'oathsworn', 'silentiary', 'Written Down Instead', '{"mana_pct":0.2,"res_all":0.05}', 9),
('m_scar_tissue', 'oathsworn', 'martyr', 'Scar Tissue', '{"hp_pct":0.14,"thorns":0.15}', 10),
('m_it_only_hurts_twice', 'oathsworn', 'martyr', 'It Only Hurts Twice', '{"lifesteal":0.03,"hp_pct":0.06}', 11),
('m_keys_on_a_ring', 'oathsworn', 'gatewarden', 'Keys on a Ring', '{"def_pct":0.12,"hp_pct":0.08}', 12),
('m_slow_to_open', 'oathsworn', 'gatewarden', 'Slow to Open', '{"res_all":0.06,"tenacity":0.1}', 13),
('m_straight_face', 'oathsworn', 'perjurer', 'Straight Face', '{"crit":0.05,"skill_pct":0.08}', 14),
('m_good_memory_for_lies', 'oathsworn', 'perjurer', 'Good Memory for Lies', '{"crit_dmg":0.25,"skill_pct":0.06}', 15),
('m_packed_bag_by_the_door', 'oathsworn', 'turncoat', 'Packed Bag by the Door', '{"dodge":0.05,"atk_pct":0.06}', 16),
('m_two_flags', 'oathsworn', 'turncoat', 'Two Flags', '{"atk_pct":0.1,"crit":0.03}', 17),
('m_kept_the_boots', 'oathsworn', 'avenger', 'Kept the Boots', '{"atk_pct":0.1,"lifesteal":0.02}', 18),
('m_does_not_sleep_much', 'oathsworn', 'avenger', 'Does Not Sleep Much', '{"crit_dmg":0.2,"atk_pct":0.06}', 19),
('m_answers_to_nobody', 'oathsworn', 'renegade', 'Answers to Nobody', '{"pen":0.06,"atk_pct":0.05}', 20),
('m_quick_goodbye', 'oathsworn', 'renegade', 'Quick Goodbye', '{"double_strike":0.06,"crit":0.03}', 21),
('m_closed_visor', 'oathsworn', 'blackguard', 'Closed Visor', '{"weaken":0.08,"hp_pct":0.08}', 22),
('m_no_songs_about_you', 'oathsworn', 'blackguard', 'No Songs About You', '{"hp_pct":0.1,"dmg_shadow":0.1}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- Oaths (19)

insert into public.oaths (id, class, sort, name, words, rule, breaks, seals, min_level, subclass, perk) values
('not_one_step', 'oathsworn', 1, 'Not One Step Back', 'I will not take one step back.', 'Broken if you fall back.', '{"back":1}', 1, 1, null, null),
('open_hands', 'oathsworn', 2, 'Open Hands', 'I will not cover my face.', 'Broken if you Defend, with a skill or without.', '{"guard":1}', 1, 1, null, null),
('dry_lips', 'oathsworn', 3, 'Dry Lips', 'Not a drop until it is over.', 'Broken if you use anything from your belt.', '{"item":1}', 1, 5, null, null),
('no_mending', 'oathsworn', 4, 'No Mending', 'What is torn stays torn.', 'Broken if you heal with a skill or a medicine.', '{"heal":1}', 2, 8, null, null),
('before_the_candle', 'oathsworn', 5, 'Before the Candle', 'It will be over before this candle is.', 'Broken if the foe still stands after 8 turns.', '{"by":8}', 2, 12, null, null),
('never_twice', 'oathsworn', 6, 'Never Twice', 'I will not do the same thing twice.', 'Broken if you do the same thing twice in a row. Two attacks count too.', '{"repeat":1}', 3, 16, null, null),
('always_forward', 'oathsworn', 7, 'Always Forward', 'The only way is that way.', 'Broken if you fall back, Defend, wait or use anything from your belt.', '{"back":1,"guard":1,"item":1,"wait":1}', 2, 22, null, null),
('head_high', 'oathsworn', 8, 'Head High', 'You will not see me kneel.', 'Broken if your health falls below 50%.', '{"under":0.5}', 3, 28, null, null),
('nothing_between', 'oathsworn', 9, 'Nothing Between Us', 'There will be nothing between us.', 'Broken if you Defend, raise a shield or fall back.', '{"guard":1,"shield":1,"back":1}', 3, 36, null, null),
('the_verdict', 'oathsworn', 10, 'The Verdict', 'I have heard enough. Six turns.', 'Broken if the foe still stands after 6 turns.', '{"by":6}', 4, 35, 'judge', 'judge_cap'),
('bread_and_water', 'oathsworn', 11, 'Bread and Water', 'Bread, water and the road.', 'Broken if you use anything from your belt, raise a shield or Defend.', '{"item":1,"shield":1,"guard":1}', 4, 35, 'pilgrim', 'pilgrim_cap'),
('silence', 'oathsworn', 12, 'Silence', 'I will not use two words where one will do.', 'Broken if you use two skills in a row. Strike between them, or wait.', '{"alt":1}', 4, 35, 'silentiary', 'silentiary_cap'),
('let_it_bleed', 'oathsworn', 13, 'Let It Bleed', 'I will carry it as it is.', 'Broken if you heal, raise a shield or Defend.', '{"heal":1,"shield":1,"guard":1}', 4, 35, 'martyr', 'martyr_cap'),
('not_past_me', 'oathsworn', 14, 'Not Past Me', 'Nobody goes past me.', 'Broken if you fall back, or if your health falls below 40%.', '{"back":1,"under":0.4}', 4, 35, 'gatewarden', 'gatewarden_cap'),
('the_whole_truth', 'oathsworn', 15, 'The Whole Truth', 'The truth, the whole truth and so on.', 'Broken if you do the same thing twice in a row, or use anything from your belt.', '{"repeat":1,"item":1}', 4, 35, 'perjurer', 'perjurer_cap'),
('until_the_wind', 'oathsworn', 16, 'Until the Wind Turns', 'I am with you until the wind turns.', 'Broken if you use anything from your belt, or if the foe still stands after 6 turns.', '{"item":1,"by":6}', 4, 35, 'turncoat', 'turncoat_cap'),
('no_rest', 'oathsworn', 17, 'No Rest', 'I will rest when it is done.', 'Broken if you heal, Defend or use anything from your belt.', '{"heal":1,"guard":1,"item":1}', 4, 35, 'avenger', 'avenger_cap'),
('never_again', 'oathsworn', 18, 'Never Again', 'Never again.', 'Broken if you fall back, Defend or raise a shield.', '{"back":1,"guard":1,"shield":1}', 4, 35, 'renegade', 'renegade_cap'),
('no_quarter', 'oathsworn', 19, 'No Quarter', 'No quarter. I will not ask for it, either.', 'Broken if you heal, raise a shield or fall back.', '{"heal":1,"shield":1,"back":1}', 4, 35, 'blackguard', 'blackguard_cap')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, words = excluded.words, rule = excluded.rule, breaks = excluded.breaks, seals = excluded.seals, min_level = excluded.min_level, subclass = excluded.subclass, perk = excluded.perk;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_vowkeeper_root', null, 1, 0, 'Vowkeeper', 'What you say, you do. The longer you keep an oath, the heavier you hit and the less you feel. Pick the promise you can keep, and then keep it.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'start', 0, 905, '{}', null, 10, null, 'vowkeeper', '{}', null, null, null, null, null, null),
('b_vowkeeper_t1', null, 1, 1, 'Vowkeeper', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'minor', 0, 745, '{b_vowkeeper_root}', null, 10, null, 'vowkeeper', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_vowkeeper_t2', null, 1, 2, 'Clear Voice', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'notable', 0, 625, '{b_vowkeeper_t1}', null, 10, null, 'vowkeeper', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_clear_voice', null, null, null, null, null),
('b_vowkeeper_fork_a', null, 1, 3, 'Two Candles', 'One for each promise.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'fork', -33, 475, '{b_vowkeeper_t2}', null, 12, null, 'vowkeeper', '{"oath:two":1}', null, null, null, null, 'b_vowkeeper_fork', null),
('b_vowkeeper_fork_b', null, 1, 4, 'An Old Promise', 'You made it before breakfast.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'fork', 33, 475, '{b_vowkeeper_t2}', null, 12, null, 'vowkeeper', '{"oath:start":3}', null, null, null, null, 'b_vowkeeper_fork', null),
('b_vowkeeper_fork', null, 1, 5, 'Vowkeeper', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'minor', 0, 335, '{b_vowkeeper_t2,b_vowkeeper_fork_a,b_vowkeeper_fork_b}', null, 10, null, 'vowkeeper', '{"res_all":0.02,"def_pct":0.04}', null, null, null, null, null, null),
('b_vowkeeper_m_straight_back', null, 1, 6, 'Straight Back', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'notable', -350, 635, '{b_vowkeeper_t1}', null, 10, null, 'vowkeeper', '{"hp_pct":0.075,"def_pct":0.03}', 'm_straight_back', null, null, null, null, null),
('b_vowkeeper_m_nothing_to_lose', null, 1, 7, 'Nothing to Lose', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'curse', 355, 530, '{b_vowkeeper_t2}', null, 15, null, 'vowkeeper', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_nothing_to_lose', null, null, null, null, null),
('b_vowkeeper_m_credit_at_the_inn', null, 1, 8, 'Credit at the Inn', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'notable', -355, 390, '{b_vowkeeper_t2}', null, 25, null, 'vowkeeper', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_credit_at_the_inn', null, null, null, null, null),
('b_vowkeeper_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'graft', 350, 370, '{b_vowkeeper_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'vowkeeper', '{}', null, null, null, null, null, null),
('b_vowkeeper_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'minor', 0, 1090, '{b_vowkeeper_root}', null, 40, null, 'vowkeeper', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_vowkeeper_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'notable', -270, 1190, '{b_vowkeeper_d1}', null, 44, null, 'vowkeeper', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_vowkeeper_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Vowkeeper', 'minor', -450, 1262, '{b_vowkeeper_d2}', null, 48, null, 'vowkeeper', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_vowkeeper_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'notable', -640, 1300, '{b_vowkeeper_d3}', null, 55, null, 'vowkeeper', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_vowkeeper_combo', null, 1, 14, 'As Agreed', 'It is in writing. It is in several places.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'combo', 270, 1190, '{b_vowkeeper_d1}', null, 40, null, 'vowkeeper', '{"combo:shield":0.03,"oath:pow":0.05}', null, null, null, null, null, null),
('b_vowkeeper_curse', null, 1, 15, 'Rope Around the Neck', 'It was your idea. It keeps you honest.', 'multi', 0, 1, 'branch', 'Vowkeeper', 'curse', 620, 1290, '{b_vowkeeper_combo}', null, 50, null, 'vowkeeper', '{"oath:pow":0.25,"hp_pct":-0.12}', null, null, null, null, null, null),
('judge_fork_a', 'judge', 1, 16, 'Strict', null, 'multi', 0, 1, 'branch', 'Judge', 'fork', -511, 320, '{b_vowkeeper_fork}', 'judge', 20, null, 'vowkeeper', '{"forbid:pow":0.4}', null, null, null, null, 'judge_fork', null),
('judge_fork_b', 'judge', 1, 17, 'Fair', null, 'multi', 0, 1, 'branch', 'Judge', 'fork', -445, 320, '{b_vowkeeper_fork}', 'judge', 20, null, 'vowkeeper', '{"hi:dmg":0.12}', null, null, null, null, 'judge_fork', null),
('judge_n0', 'judge', 1, 18, 'Judge', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -814, 247, '{b_vowkeeper_fork,judge_fork_a,judge_fork_b}', 'judge', 20, null, 'vowkeeper', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('judge_k0', 'judge', 1, 19, 'Judge', null, 'multi', 0, 1, 'branch', 'Judge', 'notable', -1010, 110, '{judge_n0}', 'judge', 20, null, 'vowkeeper', '{"atk_pct":0.1}', null, 'judge_cap', null, null, null, null),
('judge_n1', 'judge', 1, 20, 'Judge', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -1116, 66, '{judge_k0}', 'judge', 22, null, 'vowkeeper', '{"atk_pct":0.025}', null, 'judge_cap', null, null, null, null),
('judge_m1', 'judge', 1, 21, 'Dry Voice', null, 'multi', 0, 1, 'branch', 'Judge', 'notable', -1160, -40, '{judge_n1}', 'judge', 20, null, 'vowkeeper', '{"atk_pct":0.05,"crit":0.02}', 'm_dry_voice', 'judge_cap', null, null, null, null),
('judge_x1', 'judge', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -1116, -146, '{judge_m1}', 'judge', 28, null, 'vowkeeper', '{"atk_pct":0.04}', null, 'judge_cap', null, null, null, null),
('judge_grow', 'judge', 1, 23, 'Closed Cases', 'You remember the numbers. You try not to remember the names.', 'multi', 0, 1, 'branch', 'Judge', 'grow', -1010, -190, '{judge_x1}', 'judge', 30, null, 'vowkeeper', '{"atk_pct":0.09}', null, 'judge_cap', null, null, null, '{"deed":"wins","goal":200,"steps":8}'),
('judge_x2', 'judge', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -904, -146, '{judge_grow}', 'judge', 32, null, 'vowkeeper', '{"crit":0.024}', null, 'judge_cap', null, null, null, null),
('judge_m2', 'judge', 1, 25, 'Both Sides Heard', null, 'multi', 0, 1, 'branch', 'Judge', 'notable', -860, -40, '{judge_x2}', 'judge', 25, null, 'vowkeeper', '{"skill_pct":0.06,"pen":0.02}', 'm_both_sides_heard', 'judge_cap', null, null, null, null),
('judge_n2', 'judge', 1, 26, 'Judge', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -904, 66, '{judge_m2,judge_k0}', 'judge', 25, null, 'vowkeeper', '{"crit":0.02}', null, 'judge_cap', null, null, null, null),
('judge_cap', 'judge', 1, 27, 'The Verdict', 'It gives you a great oath. "I have heard enough. Six turns."', 'multi', 0, 1, 'branch', 'Judge', 'keystone', -1010, -40, '{judge_k0,judge_grow}', 'judge', 35, null, 'vowkeeper', '{"crit":0.08}', null, null, '{"forbid:pow":0.25}', 8, null, null),
('judge_x3', 'judge', 1, 28, 'The Door Was Locked', 'So how did it get in? Nobody has an answer.', 'multi', 0, 1, 'branch', 'Judge', 'notable', -1010, -308, '{judge_grow}', 'judge', 50, null, 'vowkeeper', '{"atk_pct":0.06,"crit":0.04}', null, null, null, null, null, null),
('judge_x4', 'judge', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -1076, -392, '{judge_x3}', 'judge', 55, null, 'vowkeeper', '{"atk_pct":0.04}', null, null, null, null, null, null),
('judge_x5', 'judge', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Judge', 'minor', -944, -392, '{judge_x3}', 'judge', 60, null, 'vowkeeper', '{"crit":0.024}', null, null, null, null, null, null),
('judge_x6', 'judge', 1, 31, 'No Appeal', 'There was a higher court once. You are what is left of it.', 'multi', 0, 1, 'branch', 'Judge', 'keystone', -1010, -482, '{judge_x4,judge_x5}', 'judge', 65, null, 'vowkeeper', '{"crit":0.06,"oath:pow":0.1,"lo:dmg":0.12}', null, null, null, null, null, null),
('pilgrim_fork_a', 'pilgrim', 1, 32, 'The Long Way', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'fork', -314, 58, '{b_vowkeeper_fork}', 'pilgrim', 20, null, 'vowkeeper', '{"oath:mend":0.012}', null, null, null, null, 'pilgrim_fork', null),
('pilgrim_fork_b', 'pilgrim', 1, 33, 'The Short Way', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'fork', -248, 58, '{b_vowkeeper_fork}', 'pilgrim', 20, null, 'vowkeeper', '{"long:dmg":0.14}', null, null, null, null, 'pilgrim_fork', null),
('pilgrim_n0', 'pilgrim', 1, 34, 'Pilgrim', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -476, -231, '{b_vowkeeper_fork,pilgrim_fork_a,pilgrim_fork_b}', 'pilgrim', 20, null, 'vowkeeper', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('pilgrim_k0', 'pilgrim', 1, 35, 'Pilgrim', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'notable', -590, -490, '{pilgrim_n0}', 'pilgrim', 20, null, 'vowkeeper', '{"hp_pct":0.2}', null, 'pilgrim_cap', null, null, null, null),
('pilgrim_n1', 'pilgrim', 1, 36, 'Pilgrim', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -696, -534, '{pilgrim_k0}', 'pilgrim', 22, null, 'vowkeeper', '{"hp_pct":0.05}', null, 'pilgrim_cap', null, null, null, null),
('pilgrim_m1', 'pilgrim', 1, 37, 'Blisters Long Gone', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'notable', -740, -640, '{pilgrim_n1}', 'pilgrim', 20, null, 'vowkeeper', '{"hp_pct":0.06,"regen":0.005}', 'm_blisters_long_gone', 'pilgrim_cap', null, null, null, null),
('pilgrim_x1', 'pilgrim', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -696, -746, '{pilgrim_m1}', 'pilgrim', 28, null, 'vowkeeper', '{"hp_pct":0.06}', null, 'pilgrim_cap', null, null, null, null),
('pilgrim_grow', 'pilgrim', 1, 39, 'Stamps in the Book', 'One for each holy place. Two are from inns.', 'multi', 0, 1, 'branch', 'Pilgrim', 'grow', -590, -790, '{pilgrim_x1}', 'pilgrim', 30, null, 'vowkeeper', '{"hp_pct":0.1}', null, 'pilgrim_cap', null, null, null, '{"deed":"long","goal":60,"steps":6}'),
('pilgrim_x2', 'pilgrim', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -484, -746, '{pilgrim_grow}', 'pilgrim', 32, null, 'vowkeeper', '{"heal_power":0.08}', null, 'pilgrim_cap', null, null, null, null),
('pilgrim_m2', 'pilgrim', 1, 41, 'Nothing in the Bag', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'notable', -440, -640, '{pilgrim_x2}', 'pilgrim', 25, null, 'vowkeeper', '{"heal_power":0.1,"def_pct":0.03}', 'm_nothing_in_the_bag', 'pilgrim_cap', null, null, null, null),
('pilgrim_n2', 'pilgrim', 1, 42, 'Pilgrim', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -484, -534, '{pilgrim_m2,pilgrim_k0}', 'pilgrim', 25, null, 'vowkeeper', '{"heal_power":0.075}', null, 'pilgrim_cap', null, null, null, null),
('pilgrim_cap', 'pilgrim', 1, 43, 'Bread and Water', 'It gives you a great oath. "Bread, water and the road."', 'multi', 0, 1, 'branch', 'Pilgrim', 'keystone', -590, -640, '{pilgrim_k0,pilgrim_grow}', 'pilgrim', 35, null, 'vowkeeper', '{"heal_power":0.3}', null, null, '{"oath:mend":0.006}', 8, null, null),
('pilgrim_x3', 'pilgrim', 1, 44, 'Somebody Left the Door Open', 'There was soup.', 'multi', 0, 1, 'branch', 'Pilgrim', 'notable', -590, -908, '{pilgrim_grow}', 'pilgrim', 50, null, 'vowkeeper', '{"hp_pct":0.08,"heal_power":0.16}', null, null, null, null, null, null),
('pilgrim_x4', 'pilgrim', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -656, -992, '{pilgrim_x3}', 'pilgrim', 55, null, 'vowkeeper', '{"hp_pct":0.06}', null, null, null, null, null, null),
('pilgrim_x5', 'pilgrim', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Pilgrim', 'minor', -524, -992, '{pilgrim_x3}', 'pilgrim', 60, null, 'vowkeeper', '{"heal_power":0.08}', null, null, null, null, null, null),
('pilgrim_x6', 'pilgrim', 1, 47, 'You Are Already There', 'You only noticed when you sat down.', 'multi', 0, 1, 'branch', 'Pilgrim', 'keystone', -590, -1082, '{pilgrim_x4,pilgrim_x5}', 'pilgrim', 65, null, 'vowkeeper', '{"heal_power":0.225,"save:once":0.25}', null, null, null, null, null, null),
('silentiary_fork_a', 'silentiary', 1, 48, 'Nothing to Add', null, 'multi', 0, 1, 'branch', 'Silentiary', 'fork', -33, -64, '{b_vowkeeper_fork}', 'silentiary', 20, null, 'vowkeeper', '{"oath:pow":0.15}', null, null, null, null, 'silentiary_fork', null),
('silentiary_fork_b', 'silentiary', 1, 49, 'A Nod', null, 'multi', 0, 1, 'branch', 'Silentiary', 'fork', 33, -64, '{b_vowkeeper_fork}', 'silentiary', 20, null, 'vowkeeper', '{"skill:free":0.1}', null, null, null, null, 'silentiary_fork', null),
('silentiary_n0', 'silentiary', 1, 50, 'Silentiary', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', 0, -420, '{b_vowkeeper_fork,silentiary_fork_a,silentiary_fork_b}', 'silentiary', 20, null, 'vowkeeper', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('silentiary_k0', 'silentiary', 1, 51, 'Silentiary', null, 'multi', 0, 1, 'branch', 'Silentiary', 'notable', 0, -700, '{silentiary_n0}', 'silentiary', 20, null, 'vowkeeper', '{"skill_pct":0.15}', null, 'silentiary_cap', null, null, null, null),
('silentiary_n1', 'silentiary', 1, 52, 'Silentiary', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', -106, -744, '{silentiary_k0}', 'silentiary', 22, null, 'vowkeeper', '{"skill_pct":0.038}', null, 'silentiary_cap', null, null, null, null),
('silentiary_m1', 'silentiary', 1, 53, 'Felt Soles', null, 'multi', 0, 1, 'branch', 'Silentiary', 'notable', -150, -850, '{silentiary_n1}', 'silentiary', 20, null, 'vowkeeper', '{"skill_pct":0.07,"dodge":0.015}', 'm_felt_soles', 'silentiary_cap', null, null, null, null),
('silentiary_x1', 'silentiary', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', -106, -956, '{silentiary_m1}', 'silentiary', 28, null, 'vowkeeper', '{"skill_pct":0.06}', null, 'silentiary_cap', null, null, null, null),
('silentiary_grow', 'silentiary', 1, 55, 'Years Without a Word', 'The first was the hardest. Then people stopped asking.', 'multi', 0, 1, 'branch', 'Silentiary', 'grow', 0, -1000, '{silentiary_x1}', 'silentiary', 30, null, 'vowkeeper', '{"skill_pct":0.09}', null, 'silentiary_cap', null, null, null, '{"deed":"clean","goal":60,"steps":6}'),
('silentiary_x2', 'silentiary', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', 106, -956, '{silentiary_grow}', 'silentiary', 32, null, 'vowkeeper', '{"res_all":0.048}', null, 'silentiary_cap', null, null, null, null),
('silentiary_m2', 'silentiary', 1, 57, 'Written Down Instead', null, 'multi', 0, 1, 'branch', 'Silentiary', 'notable', 150, -850, '{silentiary_x2}', 'silentiary', 25, null, 'vowkeeper', '{"mana_pct":0.1,"res_all":0.025}', 'm_written_down_instead', 'silentiary_cap', null, null, null, null),
('silentiary_n2', 'silentiary', 1, 58, 'Silentiary', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', 106, -744, '{silentiary_m2,silentiary_k0}', 'silentiary', 25, null, 'vowkeeper', '{"res_all":0.03}', null, 'silentiary_cap', null, null, null, null),
('silentiary_cap', 'silentiary', 1, 59, 'Silence', 'It gives you a great oath. "I will not use two words where one will do."', 'multi', 0, 1, 'branch', 'Silentiary', 'keystone', 0, -850, '{silentiary_k0,silentiary_grow}', 'silentiary', 35, null, 'vowkeeper', '{"res_all":0.12}', null, null, '{"single:dmg":0.1}', 8, null, null),
('silentiary_x3', 'silentiary', 1, 60, 'You Hear Everything', 'People talk when nobody answers.', 'multi', 0, 1, 'branch', 'Silentiary', 'notable', 0, -1118, '{silentiary_grow}', 'silentiary', 50, null, 'vowkeeper', '{"skill_pct":0.08,"res_all":0.08}', null, null, null, null, null, null),
('silentiary_x4', 'silentiary', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', -66, -1202, '{silentiary_x3}', 'silentiary', 55, null, 'vowkeeper', '{"skill_pct":0.06}', null, null, null, null, null, null),
('silentiary_x5', 'silentiary', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Silentiary', 'minor', 66, -1202, '{silentiary_x3}', 'silentiary', 60, null, 'vowkeeper', '{"res_all":0.048}', null, null, null, null, null, null),
('silentiary_x6', 'silentiary', 1, 63, 'The Second Word', 'There was one more. You did not mention it.', 'multi', 0, 1, 'branch', 'Silentiary', 'keystone', 0, -1292, '{silentiary_x4,silentiary_x5}', 'silentiary', 65, null, 'vowkeeper', '{"res_all":0.09,"skill:again":0.08}', null, null, null, null, null, null),
('martyr_fork_a', 'martyr', 1, 64, 'Slowly', null, 'multi', 0, 1, 'branch', 'Martyr', 'fork', 248, 58, '{b_vowkeeper_fork}', 'martyr', 20, null, 'vowkeeper', '{"hurt:taken":-0.14}', null, null, null, null, 'martyr_fork', null),
('martyr_fork_b', 'martyr', 1, 65, 'All at Once', null, 'multi', 0, 1, 'branch', 'Martyr', 'fork', 314, 58, '{b_vowkeeper_fork}', 'martyr', 20, null, 'vowkeeper', '{"hurt:dmg":0.18}', null, null, null, null, 'martyr_fork', null),
('martyr_n0', 'martyr', 1, 66, 'Martyr', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 476, -231, '{b_vowkeeper_fork,martyr_fork_a,martyr_fork_b}', 'martyr', 20, null, 'vowkeeper', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('martyr_k0', 'martyr', 1, 67, 'Martyr', null, 'multi', 0, 1, 'branch', 'Martyr', 'notable', 590, -490, '{martyr_n0}', 'martyr', 20, null, 'vowkeeper', '{"thorns":0.35}', null, 'martyr_cap', null, null, null, null),
('martyr_n1', 'martyr', 1, 68, 'Martyr', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 484, -534, '{martyr_k0}', 'martyr', 22, null, 'vowkeeper', '{"thorns":0.088}', null, 'martyr_cap', null, null, null, null),
('martyr_m1', 'martyr', 1, 69, 'Scar Tissue', null, 'multi', 0, 1, 'branch', 'Martyr', 'notable', 440, -640, '{martyr_n1}', 'martyr', 20, null, 'vowkeeper', '{"hp_pct":0.07,"thorns":0.075}', 'm_scar_tissue', 'martyr_cap', null, null, null, null),
('martyr_x1', 'martyr', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 484, -746, '{martyr_m1}', 'martyr', 28, null, 'vowkeeper', '{"thorns":0.13}', null, 'martyr_cap', null, null, null, null),
('martyr_grow', 'martyr', 1, 71, 'Candles', 'Somebody lights them for you. You have asked who.', 'multi', 0, 1, 'branch', 'Martyr', 'grow', 590, -790, '{martyr_x1}', 'martyr', 30, null, 'vowkeeper', '{"hp_pct":0.1}', null, 'martyr_cap', null, null, null, '{"deed":"close","goal":40,"steps":8}'),
('martyr_x2', 'martyr', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 696, -746, '{martyr_grow}', 'martyr', 32, null, 'vowkeeper', '{"hp_pct":0.06}', null, 'martyr_cap', null, null, null, null),
('martyr_m2', 'martyr', 1, 73, 'It Only Hurts Twice', null, 'multi', 0, 1, 'branch', 'Martyr', 'notable', 740, -640, '{martyr_x2}', 'martyr', 25, null, 'vowkeeper', '{"lifesteal":0.015,"hp_pct":0.03}', 'm_it_only_hurts_twice', 'martyr_cap', null, null, null, null),
('martyr_n2', 'martyr', 1, 74, 'Martyr', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 696, -534, '{martyr_m2,martyr_k0}', 'martyr', 25, null, 'vowkeeper', '{"hp_pct":0.05}', null, 'martyr_cap', null, null, null, null),
('martyr_cap', 'martyr', 1, 75, 'Let It Bleed', 'It gives you a great oath. "I will carry it as it is."', 'multi', 0, 1, 'branch', 'Martyr', 'keystone', 590, -640, '{martyr_k0,martyr_grow}', 'martyr', 35, null, 'vowkeeper', '{"hp_pct":0.2}', null, null, '{"oath:calm":0.004}', 8, null, null),
('martyr_x3', 'martyr', 1, 76, 'They Kept the Shirt', 'You would have liked it back.', 'multi', 0, 1, 'branch', 'Martyr', 'notable', 590, -908, '{martyr_grow}', 'martyr', 50, null, 'vowkeeper', '{"thorns":0.28,"hp_pct":0.08}', null, null, null, null, null, null),
('martyr_x4', 'martyr', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 524, -992, '{martyr_x3}', 'martyr', 55, null, 'vowkeeper', '{"thorns":0.13}', null, null, null, null, null, null),
('martyr_x5', 'martyr', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Martyr', 'minor', 656, -992, '{martyr_x3}', 'martyr', 60, null, 'vowkeeper', '{"hp_pct":0.06}', null, null, null, null, null, null),
('martyr_x6', 'martyr', 1, 79, 'Not Today, Either', 'You had already said goodbye. Twice.', 'multi', 0, 1, 'branch', 'Martyr', 'keystone', 590, -1082, '{martyr_x4,martyr_x5}', 'martyr', 65, null, 'vowkeeper', '{"hp_pct":0.15,"low:shield":0.25,"oath:mend":0.006}', null, null, null, null, null, null),
('gatewarden_fork_a', 'gatewarden', 1, 80, 'Oak', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'fork', 445, 320, '{b_vowkeeper_fork}', 'gatewarden', 20, null, 'vowkeeper', '{"oath:calm":0.006}', null, null, null, null, 'gatewarden_fork', null),
('gatewarden_fork_b', 'gatewarden', 1, 81, 'Iron', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'fork', 511, 320, '{b_vowkeeper_fork}', 'gatewarden', 20, null, 'vowkeeper', '{"thorns":0.35}', null, null, null, null, 'gatewarden_fork', null),
('gatewarden_n0', 'gatewarden', 1, 82, 'Gatewarden', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 814, 247, '{b_vowkeeper_fork,gatewarden_fork_a,gatewarden_fork_b}', 'gatewarden', 20, null, 'vowkeeper', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('gatewarden_k0', 'gatewarden', 1, 83, 'Gatewarden', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'notable', 1010, 110, '{gatewarden_n0}', 'gatewarden', 20, null, 'vowkeeper', '{"def_pct":0.14}', null, 'gatewarden_cap', null, null, null, null),
('gatewarden_n1', 'gatewarden', 1, 84, 'Gatewarden', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 904, 66, '{gatewarden_k0}', 'gatewarden', 22, null, 'vowkeeper', '{"def_pct":0.035}', null, 'gatewarden_cap', null, null, null, null),
('gatewarden_m1', 'gatewarden', 1, 85, 'Keys on a Ring', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'notable', 860, -40, '{gatewarden_n1}', 'gatewarden', 20, null, 'vowkeeper', '{"def_pct":0.06,"hp_pct":0.04}', 'm_keys_on_a_ring', 'gatewarden_cap', null, null, null, null),
('gatewarden_x1', 'gatewarden', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 904, -146, '{gatewarden_m1}', 'gatewarden', 28, null, 'vowkeeper', '{"def_pct":0.05}', null, 'gatewarden_cap', null, null, null, null),
('gatewarden_grow', 'gatewarden', 1, 87, 'Dents in the Gate', 'Each at a different height. One of them is very low, and it bothers you.', 'multi', 0, 1, 'branch', 'Gatewarden', 'grow', 1010, -190, '{gatewarden_x1}', 'gatewarden', 30, null, 'vowkeeper', '{"def_pct":0.14}', null, 'gatewarden_cap', null, null, null, '{"deed":"blows","goal":500,"steps":10}'),
('gatewarden_x2', 'gatewarden', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 1116, -146, '{gatewarden_grow}', 'gatewarden', 32, null, 'vowkeeper', '{"hp_pct":0.06}', null, 'gatewarden_cap', null, null, null, null),
('gatewarden_m2', 'gatewarden', 1, 89, 'Slow to Open', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'notable', 1160, -40, '{gatewarden_x2}', 'gatewarden', 25, null, 'vowkeeper', '{"res_all":0.03,"tenacity":0.05}', 'm_slow_to_open', 'gatewarden_cap', null, null, null, null),
('gatewarden_n2', 'gatewarden', 1, 90, 'Gatewarden', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 1116, 66, '{gatewarden_m2,gatewarden_k0}', 'gatewarden', 25, null, 'vowkeeper', '{"hp_pct":0.05}', null, 'gatewarden_cap', null, null, null, null),
('gatewarden_cap', 'gatewarden', 1, 91, 'Not Past Me', 'It gives you a great oath. "Nobody goes past me."', 'multi', 0, 1, 'branch', 'Gatewarden', 'keystone', 1010, -40, '{gatewarden_k0,gatewarden_grow}', 'gatewarden', 35, null, 'vowkeeper', '{"hp_pct":0.2}', null, null, '{"shield:dmg":0.09}', 8, null, null),
('gatewarden_x3', 'gatewarden', 1, 92, 'It Was Never Locked', 'Nobody tried the handle.', 'multi', 0, 1, 'branch', 'Gatewarden', 'notable', 1010, -308, '{gatewarden_grow}', 'gatewarden', 50, null, 'vowkeeper', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('gatewarden_x4', 'gatewarden', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 944, -392, '{gatewarden_x3}', 'gatewarden', 55, null, 'vowkeeper', '{"def_pct":0.05}', null, null, null, null, null, null),
('gatewarden_x5', 'gatewarden', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Gatewarden', 'minor', 1076, -392, '{gatewarden_x3}', 'gatewarden', 60, null, 'vowkeeper', '{"hp_pct":0.06}', null, null, null, null, null, null),
('gatewarden_x6', 'gatewarden', 1, 95, 'The Other Side of the Door', 'You have never looked. It is not your side.', 'multi', 0, 1, 'branch', 'Gatewarden', 'keystone', 1010, -482, '{gatewarden_x4,gatewarden_x5}', 'gatewarden', 65, null, 'vowkeeper', '{"hp_pct":0.15,"turn:shield":0.02}', null, null, null, null, null, null),
('b_forsworn_root', null, 1, 0, 'Forsworn', 'An oath is a loaded thing. You swear it, you let it grow heavy, and then you break it over somebody. There is always another one to swear.', 'multi', 0, 1, 'branch', 'Forsworn', 'start', 0, 905, '{}', null, 10, null, 'forsworn', '{}', null, null, null, null, null, null),
('b_forsworn_t1', null, 1, 1, 'Forsworn', null, 'multi', 0, 1, 'branch', 'Forsworn', 'minor', 0, 745, '{b_forsworn_root}', null, 10, null, 'forsworn', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_forsworn_t2', null, 1, 2, 'Clear Voice', null, 'multi', 0, 1, 'branch', 'Forsworn', 'notable', 0, 625, '{b_forsworn_t1}', null, 10, null, 'forsworn', '{"atk_pct":0.06,"skill_pct":0.05}', 'm_clear_voice', null, null, null, null, null),
('b_forsworn_fork_a', null, 1, 3, 'Loose Ends', 'You never finish anything. It is very useful.', 'multi', 0, 1, 'branch', 'Forsworn', 'fork', -33, 475, '{b_forsworn_t2}', null, 12, null, 'forsworn', '{"oath:keep":2}', null, null, null, null, 'b_forsworn_fork', null),
('b_forsworn_fork_b', null, 1, 4, 'Slam the Door', 'They heard it in the kitchen.', 'multi', 0, 1, 'branch', 'Forsworn', 'fork', 33, 475, '{b_forsworn_t2}', null, 12, null, 'forsworn', '{"oath:break":0.2}', null, null, null, null, 'b_forsworn_fork', null),
('b_forsworn_fork', null, 1, 5, 'Forsworn', null, 'multi', 0, 1, 'branch', 'Forsworn', 'minor', 0, 335, '{b_forsworn_t2,b_forsworn_fork_a,b_forsworn_fork_b}', null, 10, null, 'forsworn', '{"res_all":0.02,"atk_pct":0.04}', null, null, null, null, null, null),
('b_forsworn_m_straight_back', null, 1, 6, 'Straight Back', null, 'multi', 0, 1, 'branch', 'Forsworn', 'notable', -350, 635, '{b_forsworn_t1}', null, 10, null, 'forsworn', '{"hp_pct":0.075,"def_pct":0.03}', 'm_straight_back', null, null, null, null, null),
('b_forsworn_m_nothing_to_lose', null, 1, 7, 'Nothing to Lose', null, 'multi', 0, 1, 'branch', 'Forsworn', 'curse', 355, 530, '{b_forsworn_t2}', null, 15, null, 'forsworn', '{"crit":0.03,"crit_dmg":0.15,"hp_pct":-0.03}', 'm_nothing_to_lose', null, null, null, null, null),
('b_forsworn_m_credit_at_the_inn', null, 1, 8, 'Credit at the Inn', null, 'multi', 0, 1, 'branch', 'Forsworn', 'notable', -355, 390, '{b_forsworn_t2}', null, 25, null, 'forsworn', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_credit_at_the_inn', null, null, null, null, null),
('b_forsworn_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Forsworn', 'graft', 350, 370, '{b_forsworn_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'forsworn', '{}', null, null, null, null, null, null),
('b_forsworn_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Forsworn', 'minor', 0, 1090, '{b_forsworn_root}', null, 40, null, 'forsworn', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_forsworn_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Forsworn', 'notable', -270, 1190, '{b_forsworn_d1}', null, 44, null, 'forsworn', '{"atk_pct":0.048,"skill_pct":0.04}', null, null, null, null, null, null),
('b_forsworn_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Forsworn', 'minor', -450, 1262, '{b_forsworn_d2}', null, 48, null, 'forsworn', '{"hp_pct":0.04,"atk_pct":0.03}', null, null, null, null, null, null),
('b_forsworn_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Forsworn', 'notable', -640, 1300, '{b_forsworn_d3}', null, 55, null, 'forsworn', '{"atk_pct":0.06,"skill_pct":0.05}', null, null, null, null, null, null),
('b_forsworn_combo', null, 1, 14, 'Two Stories at Once', 'Both are good. Only one has you in it.', 'multi', 0, 1, 'branch', 'Forsworn', 'combo', 270, 1190, '{b_forsworn_d1}', null, 40, null, 'forsworn', '{"combo:mana":0.03,"oath:break":0.08}', null, null, null, null, null, null),
('b_forsworn_curse', null, 1, 15, 'Nobody Believes You', 'This once it was true.', 'multi', 0, 1, 'branch', 'Forsworn', 'curse', 620, 1290, '{b_forsworn_combo}', null, 50, null, 'forsworn', '{"oath:break":0.35,"res_all":-0.1}', null, null, null, null, null, null),
('perjurer_fork_a', 'perjurer', 1, 16, 'A Small Lie', null, 'multi', 0, 1, 'branch', 'Perjurer', 'fork', -511, 320, '{b_forsworn_fork}', 'perjurer', 20, null, 'forsworn', '{"oath:keep":1}', null, null, null, null, 'perjurer_fork', null),
('perjurer_fork_b', 'perjurer', 1, 17, 'A Big Lie', null, 'multi', 0, 1, 'branch', 'Perjurer', 'fork', -445, 320, '{b_forsworn_fork}', 'perjurer', 20, null, 'forsworn', '{"oath:break":0.18}', null, null, null, null, 'perjurer_fork', null),
('perjurer_n0', 'perjurer', 1, 18, 'Perjurer', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -814, 247, '{b_forsworn_fork,perjurer_fork_a,perjurer_fork_b}', 'perjurer', 20, null, 'forsworn', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('perjurer_k0', 'perjurer', 1, 19, 'Perjurer', null, 'multi', 0, 1, 'branch', 'Perjurer', 'notable', -1010, 110, '{perjurer_n0}', 'perjurer', 20, null, 'forsworn', '{"crit":0.06}', null, 'perjurer_cap', null, null, null, null),
('perjurer_n1', 'perjurer', 1, 20, 'Perjurer', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -1116, 66, '{perjurer_k0}', 'perjurer', 22, null, 'forsworn', '{"crit":0.015}', null, 'perjurer_cap', null, null, null, null),
('perjurer_m1', 'perjurer', 1, 21, 'Straight Face', null, 'multi', 0, 1, 'branch', 'Perjurer', 'notable', -1160, -40, '{perjurer_n1}', 'perjurer', 20, null, 'forsworn', '{"crit":0.025,"skill_pct":0.04}', 'm_straight_face', 'perjurer_cap', null, null, null, null),
('perjurer_x1', 'perjurer', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -1116, -146, '{perjurer_m1}', 'perjurer', 28, null, 'forsworn', '{"crit":0.024}', null, 'perjurer_cap', null, null, null, null),
('perjurer_grow', 'perjurer', 1, 23, 'Names You Have Used', 'One of them still gets letters.', 'multi', 0, 1, 'branch', 'Perjurer', 'grow', -1010, -190, '{perjurer_x1}', 'perjurer', 30, null, 'forsworn', '{"crit":0.05}', null, 'perjurer_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('perjurer_x2', 'perjurer', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -904, -146, '{perjurer_grow}', 'perjurer', 32, null, 'forsworn', '{"skill_pct":0.06}', null, 'perjurer_cap', null, null, null, null),
('perjurer_m2', 'perjurer', 1, 25, 'Good Memory for Lies', null, 'multi', 0, 1, 'branch', 'Perjurer', 'notable', -860, -40, '{perjurer_x2}', 'perjurer', 25, null, 'forsworn', '{"crit_dmg":0.125,"skill_pct":0.03}', 'm_good_memory_for_lies', 'perjurer_cap', null, null, null, null),
('perjurer_n2', 'perjurer', 1, 26, 'Perjurer', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -904, 66, '{perjurer_m2,perjurer_k0}', 'perjurer', 25, null, 'forsworn', '{"skill_pct":0.05}', null, 'perjurer_cap', null, null, null, null),
('perjurer_cap', 'perjurer', 1, 27, 'The Whole Truth', 'It gives you a great oath. "The truth, the whole truth and so on."', 'multi', 0, 1, 'branch', 'Perjurer', 'keystone', -1010, -40, '{perjurer_k0,perjurer_grow}', 'perjurer', 35, null, 'forsworn', '{"skill_pct":0.2}', null, null, '{"crit:mana":0.03}', 8, null, null),
('perjurer_x3', 'perjurer', 1, 28, 'They Believed You', 'You had not planned any further than that.', 'multi', 0, 1, 'branch', 'Perjurer', 'notable', -1010, -308, '{perjurer_grow}', 'perjurer', 50, null, 'forsworn', '{"crit":0.04,"skill_pct":0.08}', null, null, null, null, null, null),
('perjurer_x4', 'perjurer', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -1076, -392, '{perjurer_x3}', 'perjurer', 55, null, 'forsworn', '{"crit":0.024}', null, null, null, null, null, null),
('perjurer_x5', 'perjurer', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Perjurer', 'minor', -944, -392, '{perjurer_x3}', 'perjurer', 60, null, 'forsworn', '{"skill_pct":0.06}', null, null, null, null, null, null),
('perjurer_x6', 'perjurer', 1, 31, 'Witness for Both Sides', 'Two chairs, one coat. You had to be quick.', 'multi', 0, 1, 'branch', 'Perjurer', 'keystone', -1010, -482, '{perjurer_x4,perjurer_x5}', 'perjurer', 65, null, 'forsworn', '{"skill_pct":0.15,"oath:keep":1,"oath:break":0.08}', null, null, null, null, null, null),
('turncoat_fork_a', 'turncoat', 1, 32, 'Smile', null, 'multi', 0, 1, 'branch', 'Turncoat', 'fork', -314, 58, '{b_forsworn_fork}', 'turncoat', 20, null, 'forsworn', '{"evade:dmg":0.25}', null, null, null, null, 'turncoat_fork', null),
('turncoat_fork_b', 'turncoat', 1, 33, 'Shrug', null, 'multi', 0, 1, 'branch', 'Turncoat', 'fork', -248, 58, '{b_forsworn_fork}', 'turncoat', 20, null, 'forsworn', '{"oath:cover":0.012}', null, null, null, null, 'turncoat_fork', null),
('turncoat_n0', 'turncoat', 1, 34, 'Turncoat', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -476, -231, '{b_forsworn_fork,turncoat_fork_a,turncoat_fork_b}', 'turncoat', 20, null, 'forsworn', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('turncoat_k0', 'turncoat', 1, 35, 'Turncoat', null, 'multi', 0, 1, 'branch', 'Turncoat', 'notable', -590, -490, '{turncoat_n0}', 'turncoat', 20, null, 'forsworn', '{"dodge":0.06}', null, 'turncoat_cap', null, null, null, null),
('turncoat_n1', 'turncoat', 1, 36, 'Turncoat', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -696, -534, '{turncoat_k0}', 'turncoat', 22, null, 'forsworn', '{"dodge":0.015}', null, 'turncoat_cap', null, null, null, null),
('turncoat_m1', 'turncoat', 1, 37, 'Packed Bag by the Door', null, 'multi', 0, 1, 'branch', 'Turncoat', 'notable', -740, -640, '{turncoat_n1}', 'turncoat', 20, null, 'forsworn', '{"dodge":0.025,"atk_pct":0.03}', 'm_packed_bag_by_the_door', 'turncoat_cap', null, null, null, null),
('turncoat_x1', 'turncoat', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -696, -746, '{turncoat_m1}', 'turncoat', 28, null, 'forsworn', '{"dodge":0.024}', null, 'turncoat_cap', null, null, null, null),
('turncoat_grow', 'turncoat', 1, 39, 'Old Uniforms', 'They all still fit.', 'multi', 0, 1, 'branch', 'Turncoat', 'grow', -590, -790, '{turncoat_x1}', 'turncoat', 30, null, 'forsworn', '{"dodge":0.05}', null, 'turncoat_cap', null, null, null, '{"deed":"clean","goal":60,"steps":6}'),
('turncoat_x2', 'turncoat', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -484, -746, '{turncoat_grow}', 'turncoat', 32, null, 'forsworn', '{"atk_pct":0.04}', null, 'turncoat_cap', null, null, null, null),
('turncoat_m2', 'turncoat', 1, 41, 'Two Flags', null, 'multi', 0, 1, 'branch', 'Turncoat', 'notable', -440, -640, '{turncoat_x2}', 'turncoat', 25, null, 'forsworn', '{"atk_pct":0.05,"crit":0.015}', 'm_two_flags', 'turncoat_cap', null, null, null, null),
('turncoat_n2', 'turncoat', 1, 42, 'Turncoat', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -484, -534, '{turncoat_m2,turncoat_k0}', 'turncoat', 25, null, 'forsworn', '{"atk_pct":0.038}', null, 'turncoat_cap', null, null, null, null),
('turncoat_cap', 'turncoat', 1, 43, 'Until the Wind Turns', 'It gives you a great oath. "I am with you until the wind turns."', 'multi', 0, 1, 'branch', 'Turncoat', 'keystone', -590, -640, '{turncoat_k0,turncoat_grow}', 'turncoat', 35, null, 'forsworn', '{"atk_pct":0.15}', null, null, '{"oath:cover":0.008}', 8, null, null),
('turncoat_x3', 'turncoat', 1, 44, 'Both Armies Cheered', 'For different reasons.', 'multi', 0, 1, 'branch', 'Turncoat', 'notable', -590, -908, '{turncoat_grow}', 'turncoat', 50, null, 'forsworn', '{"dodge":0.04,"atk_pct":0.06}', null, null, null, null, null, null),
('turncoat_x4', 'turncoat', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -656, -992, '{turncoat_x3}', 'turncoat', 55, null, 'forsworn', '{"dodge":0.024}', null, null, null, null, null, null),
('turncoat_x5', 'turncoat', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Turncoat', 'minor', -524, -992, '{turncoat_x3}', 'turncoat', 60, null, 'forsworn', '{"atk_pct":0.04}', null, null, null, null, null, null),
('turncoat_x6', 'turncoat', 1, 47, 'The Third Side', 'You started it. It has two members and a song.', 'multi', 0, 1, 'branch', 'Turncoat', 'keystone', -590, -1082, '{turncoat_x4,turncoat_x5}', 'turncoat', 65, null, 'forsworn', '{"atk_pct":0.112,"oath:cover":0.01,"early:dmg":0.12}', null, null, null, null, null, null),
('avenger_fork_a', 'avenger', 1, 48, 'Cold', null, 'multi', 0, 1, 'branch', 'Avenger', 'fork', -33, -64, '{b_forsworn_fork}', 'avenger', 20, null, 'forsworn', '{"hi:dmg":0.12}', null, null, null, null, 'avenger_fork', null),
('avenger_fork_b', 'avenger', 1, 49, 'Hot', null, 'multi', 0, 1, 'branch', 'Avenger', 'fork', 33, -64, '{b_forsworn_fork}', 'avenger', 20, null, 'forsworn', '{"hurt:dmg":0.18}', null, null, null, null, 'avenger_fork', null),
('avenger_n0', 'avenger', 1, 50, 'Avenger', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', 0, -420, '{b_forsworn_fork,avenger_fork_a,avenger_fork_b}', 'avenger', 20, null, 'forsworn', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('avenger_k0', 'avenger', 1, 51, 'Avenger', null, 'multi', 0, 1, 'branch', 'Avenger', 'notable', 0, -700, '{avenger_n0}', 'avenger', 20, null, 'forsworn', '{"atk_pct":0.1}', null, 'avenger_cap', null, null, null, null),
('avenger_n1', 'avenger', 1, 52, 'Avenger', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', -106, -744, '{avenger_k0}', 'avenger', 22, null, 'forsworn', '{"atk_pct":0.025}', null, 'avenger_cap', null, null, null, null),
('avenger_m1', 'avenger', 1, 53, 'Kept the Boots', null, 'multi', 0, 1, 'branch', 'Avenger', 'notable', -150, -850, '{avenger_n1}', 'avenger', 20, null, 'forsworn', '{"atk_pct":0.05,"lifesteal":0.01}', 'm_kept_the_boots', 'avenger_cap', null, null, null, null),
('avenger_x1', 'avenger', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', -106, -956, '{avenger_m1}', 'avenger', 28, null, 'forsworn', '{"atk_pct":0.04}', null, 'avenger_cap', null, null, null, null),
('avenger_grow', 'avenger', 1, 55, 'Crossed-Out Names', 'You use a ruler.', 'multi', 0, 1, 'branch', 'Avenger', 'grow', 0, -1000, '{avenger_x1}', 'avenger', 30, null, 'forsworn', '{"atk_pct":0.09}', null, 'avenger_cap', null, null, null, '{"deed":"wins","goal":250,"steps":10}'),
('avenger_x2', 'avenger', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', 106, -956, '{avenger_grow}', 'avenger', 32, null, 'forsworn', '{"lifesteal":0.02}', null, 'avenger_cap', null, null, null, null),
('avenger_m2', 'avenger', 1, 57, 'Does Not Sleep Much', null, 'multi', 0, 1, 'branch', 'Avenger', 'notable', 150, -850, '{avenger_x2}', 'avenger', 25, null, 'forsworn', '{"crit_dmg":0.1,"atk_pct":0.03}', 'm_does_not_sleep_much', 'avenger_cap', null, null, null, null),
('avenger_n2', 'avenger', 1, 58, 'Avenger', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', 106, -744, '{avenger_m2,avenger_k0}', 'avenger', 25, null, 'forsworn', '{"lifesteal":0.023}', null, 'avenger_cap', null, null, null, null),
('avenger_cap', 'avenger', 1, 59, 'No Rest', 'It gives you a great oath. "I will rest when it is done."', 'multi', 0, 1, 'branch', 'Avenger', 'keystone', 0, -850, '{avenger_k0,avenger_grow}', 'avenger', 35, null, 'forsworn', '{"lifesteal":0.09}', null, null, '{"lo:dmg":0.1}', 8, null, null),
('avenger_x3', 'avenger', 1, 60, 'The Dog Knew First', 'It stood up before you knocked.', 'multi', 0, 1, 'branch', 'Avenger', 'notable', 0, -1118, '{avenger_grow}', 'avenger', 50, null, 'forsworn', '{"atk_pct":0.06,"lifesteal":0.04}', null, null, null, null, null, null),
('avenger_x4', 'avenger', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', -66, -1202, '{avenger_x3}', 'avenger', 55, null, 'forsworn', '{"atk_pct":0.04}', null, null, null, null, null, null),
('avenger_x5', 'avenger', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Avenger', 'minor', 66, -1202, '{avenger_x3}', 'avenger', 60, null, 'forsworn', '{"lifesteal":0.02}', null, null, null, null, null, null),
('avenger_x6', 'avenger', 1, 63, 'What Now', 'You had not thought that far. You sit down for a bit.', 'multi', 0, 1, 'branch', 'Avenger', 'keystone', 0, -1292, '{avenger_x4,avenger_x5}', 'avenger', 65, null, 'forsworn', '{"lifesteal":0.068,"kill:cds":1,"oath:break":0.08}', null, null, null, null, null, null),
('renegade_fork_a', 'renegade', 1, 64, 'Loud', null, 'multi', 0, 1, 'branch', 'Renegade', 'fork', 248, 58, '{b_forsworn_fork}', 'renegade', 20, null, 'forsworn', '{"multi:dmg":0.16}', null, null, null, null, 'renegade_fork', null),
('renegade_fork_b', 'renegade', 1, 65, 'Quiet', null, 'multi', 0, 1, 'branch', 'Renegade', 'fork', 314, 58, '{b_forsworn_fork}', 'renegade', 20, null, 'forsworn', '{"single:dmg":0.14}', null, null, null, null, 'renegade_fork', null),
('renegade_n0', 'renegade', 1, 66, 'Renegade', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 476, -231, '{b_forsworn_fork,renegade_fork_a,renegade_fork_b}', 'renegade', 20, null, 'forsworn', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('renegade_k0', 'renegade', 1, 67, 'Renegade', null, 'multi', 0, 1, 'branch', 'Renegade', 'notable', 590, -490, '{renegade_n0}', 'renegade', 20, null, 'forsworn', '{"pen":0.1}', null, 'renegade_cap', null, null, null, null),
('renegade_n1', 'renegade', 1, 68, 'Renegade', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 484, -534, '{renegade_k0}', 'renegade', 22, null, 'forsworn', '{"pen":0.025}', null, 'renegade_cap', null, null, null, null),
('renegade_m1', 'renegade', 1, 69, 'Answers to Nobody', null, 'multi', 0, 1, 'branch', 'Renegade', 'notable', 440, -640, '{renegade_n1}', 'renegade', 20, null, 'forsworn', '{"pen":0.03,"atk_pct":0.025}', 'm_answers_to_nobody', 'renegade_cap', null, null, null, null),
('renegade_x1', 'renegade', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 484, -746, '{renegade_m1}', 'renegade', 28, null, 'forsworn', '{"pen":0.035}', null, 'renegade_cap', null, null, null, null),
('renegade_grow', 'renegade', 1, 71, 'Wanted Posters', 'The nose is never right.', 'multi', 0, 1, 'branch', 'Renegade', 'grow', 590, -790, '{renegade_x1}', 'renegade', 30, null, 'forsworn', '{"atk_pct":0.09}', null, 'renegade_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('renegade_x2', 'renegade', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 696, -746, '{renegade_grow}', 'renegade', 32, null, 'forsworn', '{"double_strike":0.045}', null, 'renegade_cap', null, null, null, null),
('renegade_m2', 'renegade', 1, 73, 'Quick Goodbye', null, 'multi', 0, 1, 'branch', 'Renegade', 'notable', 740, -640, '{renegade_x2}', 'renegade', 25, null, 'forsworn', '{"double_strike":0.03,"crit":0.015}', 'm_quick_goodbye', 'renegade_cap', null, null, null, null),
('renegade_n2', 'renegade', 1, 74, 'Renegade', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 696, -534, '{renegade_m2,renegade_k0}', 'renegade', 25, null, 'forsworn', '{"double_strike":0.038}', null, 'renegade_cap', null, null, null, null),
('renegade_cap', 'renegade', 1, 75, 'Never Again', 'It gives you a great oath. "Never again."', 'multi', 0, 1, 'branch', 'Renegade', 'keystone', 590, -640, '{renegade_k0,renegade_grow}', 'renegade', 35, null, 'forsworn', '{"double_strike":0.15}', null, null, '{"multi:dmg":0.1}', 8, null, null),
('renegade_x3', 'renegade', 1, 76, 'They Kept Your Chair', 'It is in the corner, facing the wall.', 'multi', 0, 1, 'branch', 'Renegade', 'notable', 590, -908, '{renegade_grow}', 'renegade', 50, null, 'forsworn', '{"pen":0.06,"double_strike":0.08}', null, null, null, null, null, null),
('renegade_x4', 'renegade', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 524, -992, '{renegade_x3}', 'renegade', 55, null, 'forsworn', '{"pen":0.035}', null, null, null, null, null, null),
('renegade_x5', 'renegade', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Renegade', 'minor', 656, -992, '{renegade_x3}', 'renegade', 60, null, 'forsworn', '{"double_strike":0.045}', null, null, null, null, null, null),
('renegade_x6', 'renegade', 1, 79, 'The Song Without the Words', 'You still hum it. You stop when you notice.', 'multi', 0, 1, 'branch', 'Renegade', 'keystone', 590, -1082, '{renegade_x4,renegade_x5}', 'renegade', 65, null, 'forsworn', '{"double_strike":0.112,"oath:break":0.18}', null, null, null, null, null, null),
('blackguard_fork_a', 'blackguard', 1, 80, 'Fear', null, 'multi', 0, 1, 'branch', 'Blackguard', 'fork', 445, 320, '{b_forsworn_fork}', 'blackguard', 20, null, 'forsworn', '{"weak:dmg":0.14}', null, null, null, null, 'blackguard_fork', null),
('blackguard_fork_b', 'blackguard', 1, 81, 'Pity', null, 'multi', 0, 1, 'branch', 'Blackguard', 'fork', 511, 320, '{b_forsworn_fork}', 'blackguard', 20, null, 'forsworn', '{"weak:taken":-0.1}', null, null, null, null, 'blackguard_fork', null),
('blackguard_n0', 'blackguard', 1, 82, 'Blackguard', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 814, 247, '{b_forsworn_fork,blackguard_fork_a,blackguard_fork_b}', 'blackguard', 20, null, 'forsworn', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('blackguard_k0', 'blackguard', 1, 83, 'Blackguard', null, 'multi', 0, 1, 'branch', 'Blackguard', 'notable', 1010, 110, '{blackguard_n0}', 'blackguard', 20, null, 'forsworn', '{"weaken":0.12}', null, 'blackguard_cap', null, null, null, null),
('blackguard_n1', 'blackguard', 1, 84, 'Blackguard', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 904, 66, '{blackguard_k0}', 'blackguard', 22, null, 'forsworn', '{"weaken":0.03}', null, 'blackguard_cap', null, null, null, null),
('blackguard_m1', 'blackguard', 1, 85, 'Closed Visor', null, 'multi', 0, 1, 'branch', 'Blackguard', 'notable', 860, -40, '{blackguard_n1}', 'blackguard', 20, null, 'forsworn', '{"weaken":0.04,"hp_pct":0.04}', 'm_closed_visor', 'blackguard_cap', null, null, null, null),
('blackguard_x1', 'blackguard', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 904, -146, '{blackguard_m1}', 'blackguard', 28, null, 'forsworn', '{"weaken":0.048}', null, 'blackguard_cap', null, null, null, null),
('blackguard_grow', 'blackguard', 1, 87, 'Horses You Outlived', 'You remember every name. Nobody would believe it.', 'multi', 0, 1, 'branch', 'Blackguard', 'grow', 1010, -190, '{blackguard_x1}', 'blackguard', 30, null, 'forsworn', '{"hp_pct":0.1}', null, 'blackguard_cap', null, null, null, '{"deed":"wins","goal":200,"steps":8}'),
('blackguard_x2', 'blackguard', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 1116, -146, '{blackguard_grow}', 'blackguard', 32, null, 'forsworn', '{"hp_pct":0.06}', null, 'blackguard_cap', null, null, null, null),
('blackguard_m2', 'blackguard', 1, 89, 'No Songs About You', null, 'multi', 0, 1, 'branch', 'Blackguard', 'notable', 1160, -40, '{blackguard_x2}', 'blackguard', 25, null, 'forsworn', '{"hp_pct":0.05,"dmg_shadow":0.05}', 'm_no_songs_about_you', 'blackguard_cap', null, null, null, null),
('blackguard_n2', 'blackguard', 1, 90, 'Blackguard', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 1116, 66, '{blackguard_m2,blackguard_k0}', 'blackguard', 25, null, 'forsworn', '{"hp_pct":0.05}', null, 'blackguard_cap', null, null, null, null),
('blackguard_cap', 'blackguard', 1, 91, 'No Quarter', 'It gives you a great oath. "No quarter. I will not ask for it, either."', 'multi', 0, 1, 'branch', 'Blackguard', 'keystone', 1010, -40, '{blackguard_k0,blackguard_grow}', 'blackguard', 35, null, 'forsworn', '{"hp_pct":0.2}', null, null, '{"weak:dmg":0.08}', 8, null, null),
('blackguard_x3', 'blackguard', 1, 92, 'Eat Your Soup, or Else', 'Your name goes at the end.', 'multi', 0, 1, 'branch', 'Blackguard', 'notable', 1010, -308, '{blackguard_grow}', 'blackguard', 50, null, 'forsworn', '{"weaken":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('blackguard_x4', 'blackguard', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 944, -392, '{blackguard_x3}', 'blackguard', 55, null, 'forsworn', '{"weaken":0.048}', null, null, null, null, null, null),
('blackguard_x5', 'blackguard', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Blackguard', 'minor', 1076, -392, '{blackguard_x3}', 'blackguard', 60, null, 'forsworn', '{"hp_pct":0.06}', null, null, null, null, null, null),
('blackguard_x6', 'blackguard', 1, 95, 'The Armour Walks Home', 'You are fairly sure you are still in it.', 'multi', 0, 1, 'branch', 'Blackguard', 'keystone', 1010, -482, '{blackguard_x4,blackguard_x5}', 'blackguard', 65, null, 'forsworn', '{"hp_pct":0.15,"oath:cover":0.012,"oath:pain":0.4}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('i_beg_your_pardon', 'oathsworn', 1, 'I Beg Your Pardon', 'a blow wounds you', 'You strike back for 70% of your attack and leave the foe Off balance.', 'It was about to apologise. Too slow.', '{hit}', false, 12, 4, 'physical', '{"hit":0.7,"opens":"offbalance"}'),
('heard_you_coming', 'oathsworn', 2, 'Heard It Before', 'an announced blow comes', 'The blow is halved, a shield worth 10% of your health goes up and the foe is left Marked.', 'Threats are promises too. This one is not kept.', '{heavy}', false, 18, 6, 'arcane', '{"brace":true,"shield":0.1,"opens":"marked"}'),
('one_more_thing', 'oathsworn', 3, 'One More Thing', 'you fall below 35% health', 'You hit for 110% of your attack, and a shield worth 16% of your health goes up.', 'It thought the conversation was over.', '{low}', false, 24, 10, 'physical', '{"hit":1.1,"shield":0.16}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'oathsworn_'), 'oathsworn', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('oathsworn_role_vowkeeper', 'oathsworn', 'class', 'Standing Practice', 'Vowkeeper only. More armor.', 'def_pct', 0.02, 8, 450, 10, 4, 'vowkeeper', null, 19),
('oathsworn_role_forsworn', 'oathsworn', 'class', 'Lying to a Mirror', 'Forsworn only. More damage.', 'atk_pct', 0.02, 8, 450, 10, 4, 'forsworn', null, 20),
('study_m_clear_voice', 'oathsworn', 'class', 'Study: Clear Voice', 'The bonuses of the Clear Voice mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_clear_voice', 20),
('study_m_straight_back', 'oathsworn', 'class', 'Study: Straight Back', 'The bonuses of the Straight Back mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_straight_back', 21),
('study_m_nothing_to_lose', 'oathsworn', 'class', 'Study: Nothing to Lose', 'The bonuses of the Nothing to Lose mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_nothing_to_lose', 22),
('study_m_credit_at_the_inn', 'oathsworn', 'class', 'Study: Credit at the Inn', 'The bonuses of the Credit at the Inn mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_credit_at_the_inn', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('oathsworn', 'class', 'Vowkeeper'),
('oathsworn', 'class2', 'Forsworn')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('oathsworn_a', 5, 'blow', 2, 1, null, null, 'Good as Its Word'),
('oathsworn_b', 5, 'mend', null, null, 0.1, null, 'Found It in the Kitchen')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_oathsworn_a_0', 'class', 'oathsworn', 0, 'Sits When Told', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_oathsworn_a_1', 'class', 'oathsworn', 1, 'Waits by the Door', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_oathsworn_a_2', 'class', 'oathsworn', 2, 'Never Lets Go of a Stick', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_oathsworn_a_3', 'class', 'oathsworn', 3, 'Means It the Fourth Time', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_oathsworn_a_4', 'class', 'oathsworn', 4, 'Smells a Lie', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_oathsworn_a_5', 'class', 'oathsworn', 5, 'Good as Its Word', 'Skill, every 5 turns: bites and does not let go, for 200% damage.', 1, 'skill', '{"sk_oathsworn_a":1}'),
('cls_oathsworn_a_6', 'class', 'oathsworn', 6, 'Your Oldest Promise', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_oathsworn_b_0', 'class2', 'oathsworn', 0, 'Eats the Letters', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_oathsworn_b_1', 'class2', 'oathsworn', 1, 'Was Never on the Bed', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_oathsworn_b_2', 'class2', 'oathsworn', 2, 'Looks Innocent', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_oathsworn_b_3', 'class2', 'oathsworn', 3, 'Sworn to Somebody Else First', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_oathsworn_b_4', 'class2', 'oathsworn', 4, 'Comes Back Anyway', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_oathsworn_b_5', 'class2', 'oathsworn', 5, 'Found It in the Kitchen', 'Skill, every 5 turns: brings something that was not yours and heals you for 10%.', 1, 'skill', '{"sk_oathsworn_b":1}'),
('cls_oathsworn_b_6', 'class2', 'oathsworn', 6, 'Answers to Three Names', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('retired_headsman', 'Retired Headsman', '🪓', 'fighter', 'physical', 'swings', 0.6, 0.5, 0.5, 0, false, 12, 2800, 560, 'Thirty years, and never late for an appointment. Keeps bees now. The bees are fine.', 8, 'oathsworn')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_oathsworn'), s.city, 'Oathsworn trainer', s.kind, 'oathsworn', s.area, s.x + 12, s.y + 0, null, s.sort + 3, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'oathsworn', 'Oathsworn trainer', f.kind, 'oathsworn', f.area, 50, 24, 'A bare room with one chair. Whoever swears, stands.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 40, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, reward_class) values
('init_oathsworn', 'oathsworn', 'Three, Not Four', 'People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.', 1, 'kill', 'thornrat', 3, 1, 15, 30, true, 1, 'oathsworn')
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, repeatable = excluded.repeatable, sort = excluded.sort, reward_class = excluded.reward_class;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('vowblade', 'Vowblade', 'vowblade', 2, true, false, 0, 0, 0, 0, 0.05, 0.95, 2, 'Two-handed, plain and heavy, with a promise cut into the steel. It hits with your Resolve and half of your Strength, and 5% of its blows stun. Reach 2, 5% slower. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 21, 'resolve', 0, 0, 0.4, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('vowblades', 'Vowblades', 'weapon', 'Vowblades, for the Oathsworn.', 30)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_vowblade_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'vowblade', t.armor_type, 'vowblades', t.prof_level,
       t.spirit, 0, 0, 0, 0, 0, t.dex, t.req_dex, 0, 0, 0, t.spell_power
  from (values (1, 'Plain Vowblade'), (2, 'Honest Vowblade'), (3, 'Sober Vowblade'), (4, 'Faithful Vowblade'), (5, 'Solemn Vowblade'), (6, 'Unbending Vowblade'), (7, 'Binding Vowblade'), (8, 'Unspoken Vowblade'), (9, 'Lifelong Vowblade'), (10, 'Last Vowblade')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_blindfold_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'You see less. You promise more.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, 0, 0, 0, t.spirit, 0, t.dex, round(t.req_dex * 0.5)::int, 0, 0, 0, t.spell_power
  from (values (1, 'Sackcloth Blindfold'), (2, 'Linen Blindfold'), (3, 'Woollen Blindfold'), (4, 'Felt Blindfold'), (5, 'Stitched Blindfold'), (6, 'Velvet Blindfold'), (7, 'Silk Blindfold'), (8, 'Dusk Blindfold'), (9, 'Cloudspun Blindfold'), (10, 'Starless Blindfold')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, resolve, value, flavor, wtype, prof) values
('notched_vowblade', 'Notched Vowblade', 'weapon', 'trash', 1, 4, 1, 2, 'One notch for every promise. Somebody was busy.', 'vowblade', 'vowblades') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, resolve, str, value, flavor, wtype, prof, prof_level, req_str) values
('sunday_best', 'Sunday Best', 'weapon', 'common', 6, 16, 3, 0, 39, 'It comes out four times a year.', 'vowblade', 'vowblades', 5, 3),
('handshake', 'Handshake', 'weapon', 'uncommon', 11, 30, 5, 0, 127, 'Firm. A little too firm.', 'vowblade', 'vowblades', 10, 6),
('the_smiths_apology', 'The Smith''s Apology', 'weapon', 'common', 16, 40, 4, 1, 224, 'He had promised it for spring. He did not say which.', 'vowblade', 'vowblades', 20, 9),
('word_of_a_stranger', 'Word of a Stranger', 'weapon', 'uncommon', 21, 55, 7, 1, 421, 'He came back. Nobody had expected that.', 'vowblade', 'vowblades', 30, 12),
('kneeler', 'Kneeler', 'weapon', 'common', 26, 64, 5, 1, 559, 'You lean on it. That is what the wear is from.', 'vowblade', 'vowblades', 40, 14),
('brides_second_thought', 'Bride''s Second Thought', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'She said yes. Then she went to the armoury.', 'vowblade', 'vowblades', 50, 17),
('until_further_notice', 'Until Further Notice', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'There has been no further notice.', 'vowblade', 'vowblades', 50, 20),
('weight_of_the_crown', 'Weight of the Crown', 'weapon', 'uncommon', 42, 111, 10, 2, 1590, 'They melted it down. It weighs the same.', 'vowblade', 'vowblades', 60, 23),
('a_fathers_permission', 'A Father''s Permission', 'weapon', 'rare', 48, 137, 14, 2, 3283, 'It took one afternoon and both his doors.', 'vowblade', 'vowblades', 60, 26),
('ashes_of_the_contract', 'Ashes of the Contract', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'The paper burned. The part about the sword did not.', 'vowblade', 'vowblades', 70, 30),
('nobodys_heir', 'Nobody''s Heir', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'It has outlived eleven families and does not talk about them.', 'vowblade', 'vowblades', 70, 33),
('the_unkept', 'The Unkept', 'weapon', 'rare', 66, 191, 17, 3, 6118, 'One promise is cut into it. The end is missing.', 'vowblade', 'vowblades', 80, 36)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, resolve = excluded.resolve, str = excluded.str, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_str = excluded.req_str;

insert into public.zone_loot (zone_id, item_id, chance) values
('old_mill_road', 'sunday_best', 0.02),
('gull_isles_place', 'handshake', 0.02),
('thornspire', 'the_smiths_apology', 0.02),
('ashen_steppe', 'word_of_a_stranger', 0.02),
('burned_steppe_place', 'kneeler', 0.02),
('underforge', 'brides_second_thought', 0.02),
('kp_voidreach', 'until_further_notice', 0.02),
('cp_giant_sinks', 'weight_of_the_crown', 0.02),
('cp_reed_old_road', 'a_fathers_permission', 0.02),
('cp_ash_singing_flats', 'ashes_of_the_contract', 0.02),
('cp_glasshollow', 'nobodys_heir', 0.02),
('cp_heartwild', 'the_unkept', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'weaponsmith' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_vowblade'), 'shop_featherhat', 'shop_blindfold'), s.price, s.sort + 3
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 1), r.gold, r.tier, 440 + r.tier, 'smithing', r.prof_level, 'melee'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_vowblade') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 50, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_blindfold') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_vowblade'), 'shop_featherhat', 'shop_blindfold') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_vowblade'), 'shop_featherhat', 'shop_blindfold'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''artificer'' then array[3,3,6,7,6,2,3]', 'when ''artificer'' then array[3,3,6,7,6,2,3] when ''oathsworn'' then array[5,2,2,7,3,3,8]');
select pg_temp.patch('public.class_name(text)', 'when ''artificer'' then ''Artificer''', 'when ''artificer'' then ''Artificer'' when ''oathsworn'' then ''Oathsworn''');
select pg_temp.patch('public.class_weapon(text)', 'when ''artificer'' then ''cracked_crossbow''', 'when ''artificer'' then ''cracked_crossbow'' when ''oathsworn'' then ''notched_vowblade''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''artificer'' then 15', 'when ''artificer'' then 15 when ''oathsworn'' then 10');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''artificer'' then 15', 'when ''artificer'' then 15 when ''oathsworn'' then 10');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''artificer'' then 10 + c.level * 3', 'when ''artificer'' then 10 + c.level * 3 when ''oathsworn'' then 15 + c.level * 4');
-- A blade that hits with Resolve and half of the Strength behind it (heavy armor gives Strength).
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''dex'' then e_dex else e_str end;', 'when ''dex'' then e_dex when ''resolve'' then e_res + e_str * 0.5 else e_str end;');
insert into public.class_balance (class, dmg, hp) values ('oathsworn', 2.6, 0.95) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('oath_weight', 0.02, 'damage that each Weight adds whatever the oath'),
  ('oath_seal', 0.01, 'damage that each Weight adds for every seal of the oath'),
  ('oath_star', 0.05, 'how much more an oath gives for each star in the oath book'),
  ('oath_pain', 0.025, 'part of max HP that each Weight costs when an oath is broken'),
  ('oath_shame', 0.2, 'damage lost while nobody believes you'),
  ('oath_throw', 0.35, 'what each Weight of a Forsworn does to the foe when the oath breaks by accident, in attacks'),
  ('forbid_ring', 0.5, 'forbidden moves in the ring, where every skill counts as one')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The oath itself: pure arithmetic on the mechanic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''siegewright'' then ''steam''', 'when ''vowkeeper'' then ''vow'' when ''forsworn'' then ''breaker''   /* v0352 */
    when ''siegewright'' then ''steam''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''artificer'' then ''steam'' end', 'when cls = ''artificer'' then ''steam'' when cls = ''oathsworn'' then ''vow'' end');
select pg_temp.patch('public.cm_top(jsonb)', 'case cm ->> ''k'' when ''steam''', 'case cm ->> ''k'' when ''vow'' then 10 when ''breaker'' then 10 /* v0352 */ when ''steam''');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''steam'' then jsonb_build_object', '    when ''vow'' then jsonb_build_object(''name'', ''Weight'', ''n'', public.cm_i(cm, ''n''), ''max'', 10)
    when ''breaker'' then jsonb_build_object(''name'', ''Weight'', ''n'', public.cm_i(cm, ''n''), ''max'', 10)
    when ''steam'' then jsonb_build_object');

/* Stars of an oath in the book: at 10, 50 and 200 fights won with it (or times it was broken on purpose). */
create or replace function public.oath_stars(p_book jsonb, p_id text) returns int language plpgsql immutable set search_path = public as $$
declare n int := coalesce((p_book -> p_id ->> 'k')::int, 0) + coalesce((p_book -> p_id ->> 's')::int, 0);
begin
  return (n >= 10)::int + (n >= 50)::int + (n >= 200)::int;
end $$;
/* Does this hero know this oath? */
create or replace function public.oath_known(c public.characters, o public.oaths) returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return o.class = c.class and o.min_level <= c.level
     and (o.perk is null or exists (select 1 from public.character_perks p where p.character_id = c.id and p.perk_id = o.perk));
end $$;
/* The oaths a hero carries into a fight, three at most: the ones they chose, in their order, then a great oath, then the ones that are easy to keep. */
create or replace function public.oaths_ready(cid uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.characters; r jsonb;
begin
  select * into c from public.characters where id = cid;
  select jsonb_agg(jsonb_build_object('i', q.id, 'b', q.breaks, 's', q.seals, 'r', public.oath_stars(c.oath_book, q.id)) order by q.k) into r
    from (select o.*, row_number() over (order by array_position(c.oaths, o.id) nulls last, o.perk is null, o.breaks ?| array['by', 'alt', 'repeat', 'under', 'heal'], o.seals desc, o.min_level desc, o.sort) k
            from public.oaths o where public.oath_known(c, o)) q
   where q.k <= 3;
  return coalesce(r, '[]'::jsonb);
end $$;
revoke execute on function public.oaths_ready(uuid) from public, anon, authenticated;

/* What the oaths that are on add up to. */
create or replace function public.oath_sum(cm jsonb) returns jsonb language plpgsql stable set search_path = public as $$
declare x jsonb; y record; b jsonb := '{}'; s int := 0; r int := 0;
begin
  if jsonb_array_length(coalesce(cm -> 'o', '[]'::jsonb)) = 0 then return cm - 'o' - 'ob' - 'os' - 'ow' - 'ot'; end if;
  for x in select e from jsonb_array_elements(cm -> 'kn') e where cm -> 'o' ? (e ->> 'i') loop
    s := s + (x ->> 's')::int; r := greatest(r, (x ->> 'r')::int);
    for y in select * from jsonb_each(x -> 'b') loop
      b := b || jsonb_build_object(y.key, case when not b ? y.key then y.value when y.key = 'by' then to_jsonb(least((b ->> 'by')::numeric, y.value::numeric))
                                               when y.key = 'under' then to_jsonb(greatest((b ->> 'under')::numeric, y.value::numeric)) else y.value end);
    end loop;
  end loop;
  return cm || jsonb_build_object('ob', b, 'os', s, 'ow', round((public.ct('oath_weight') + public.ct('oath_seal') * s) * (1 + public.ct('oath_star') * r) * (1 + public.cm_x(cm, 'oath:pow')), 4));
end $$;
/* Why this oath cannot be sworn now; null when it can. Once every readied oath was broken in this fight, all of them can be sworn again. */
create or replace function public.oath_refuse(cm jsonb, p_id text) returns text language plpgsql immutable set search_path = public as $$
begin
  if cm is null or not exists (select 1 from jsonb_array_elements(coalesce(cm -> 'kn', '[]'::jsonb)) e where e ->> 'i' = p_id) then return 'none'; end if;
  if cm -> 'o' ? p_id then return 'on'; end if;
  if jsonb_array_length(coalesce(cm -> 'o', '[]'::jsonb)) >= 1 + public.cm_x(cm, 'oath:two')::int then return 'one'; end if;
  if public.cm_i(cm, 'sh') > 0 then return 'shame'; end if;
  if coalesce(cm -> 'br', '[]'::jsonb) ? p_id and exists (select 1 from jsonb_array_elements(cm -> 'kn') e where not coalesce(cm -> 'br', '[]'::jsonb) ? (e ->> 'i') and not coalesce(cm -> 'o', '[]'::jsonb) ? (e ->> 'i')) then return 'broken'; end if;
  return null;
end $$;
/* The next oath of the list that can be sworn; p_hp is the share of health left. */
create or replace function public.oath_next(cm jsonb, p_hp numeric) returns text language plpgsql immutable set search_path = public as $$
declare r text;
begin
  select e.x ->> 'i' into r from jsonb_array_elements(coalesce(cm -> 'kn', '[]'::jsonb)) with ordinality e(x, k)
   where public.oath_refuse(cm, e.x ->> 'i') is null and coalesce((e.x -> 'b' ->> 'under')::numeric + 0.1, 0) < p_hp order by e.k limit 1;
  return r;
end $$;
/* It is sworn, with p_n Weight on it (and what was kept of the last one). */
create or replace function public.oath_put(cm jsonb, p_id text, p_n int) returns jsonb language plpgsql stable set search_path = public as $$
declare first boolean := jsonb_array_length(coalesce(cm -> 'o', '[]'::jsonb)) = 0;
begin
  if coalesce(cm -> 'br', '[]'::jsonb) ? p_id then cm := cm - 'br'; end if;   -- the list starts over
  cm := cm || jsonb_build_object('o', coalesce(cm -> 'o', '[]'::jsonb) || to_jsonb(p_id), 'n', least(10, public.cm_i(cm, 'n') + p_n));
  if first then cm := cm || '{"ot": 0}'; end if;
  return public.oath_sum(cm);
end $$;
/* It is broken. On purpose: no Shame, and a part of the Weight may stay for the next oath. */
create or replace function public.oath_off(cm jsonb, p_own boolean) returns jsonb language plpgsql stable set search_path = public as $$
declare bk jsonb := coalesce(cm -> 'bk', '{}'::jsonb); x text; i int := case when p_own then 0 else 1 end;
begin
  for x in select jsonb_array_elements_text(coalesce(cm -> 'o', '[]'::jsonb)) loop
    bk := bk || jsonb_build_object(x, jsonb_set(coalesce(bk -> x, '[0, 0]'::jsonb), array[i::text], to_jsonb((coalesce(bk -> x, '[0, 0]'::jsonb) ->> i)::int + 1)));
  end loop;
  return public.oath_sum(cm || jsonb_build_object('br', coalesce(cm -> 'br', '[]'::jsonb) || coalesce(cm -> 'o', '[]'::jsonb), 'bk', bk, 'o', '[]'::jsonb,
    'n', case when p_own then least(public.cm_i(cm, 'n'), public.cm_x(cm, 'oath:keep')::int) else 0 end,
    'sh', case when p_own then 0 when cm ->> 'k' = 'breaker' then 1 else 3 end));
end $$;
/* What of the oath this deed would break; null when it is kept. sk is the skill that is used, heals says that a thing from the belt heals. */
create or replace function public.oath_would(cm jsonb, act text, sk public.skills, heals boolean default false) returns text language plpgsql immutable set search_path = public as $$
declare b jsonb := cm -> 'ob'; skill boolean := act like 'skill:%';
begin
  if b is null or public.cm_i(cm, 'sw') > 0 or (skill and coalesce(sk.fx, '{}'::jsonb) ?| array['breaks', 'sworn']) then return null; end if;
  if b ? 'back' and act = 'retreat' then return 'back'; end if;
  if b ? 'guard' and (act in ('guard', 'defend') or (skill and sk.guard)) then return 'guard'; end if;
  if b ? 'item' and (act in ('bandage', 'potion') or act like 'use:%') then return 'item'; end if;
  if b ? 'heal' and (heals or act = 'bandage' or (skill and (sk.heal_pct > 0 or sk.fx ? 'hot'))) then return 'heal'; end if;
  if b ? 'shield' and skill and sk.shield_pct > 0 then return 'shield'; end if;
  if b ? 'wait' and act = 'skip' then return 'wait'; end if;
  if b ? 'repeat' and act <> 'advance' and act = cm ->> 'a0' then return 'repeat'; end if;
  if b ? 'alt' and skill and cm ->> 'a0' like 'skill:%' then return 'alt'; end if;
  return null;
end $$;
/* The same in words, for the fight log. */
create or replace function public.oath_why(p_why text) returns text language plpgsql immutable set search_path = public as $$
begin
  return case p_why when 'back' then 'You fell back.' when 'guard' then 'You covered yourself.' when 'item' then 'You reached for your belt.' when 'heal' then 'You healed.'
    when 'shield' then 'You raised a shield.' when 'wait' then 'You waited.' when 'repeat' then 'You did the same thing twice.' when 'alt' then 'Two skills in a row.'
    when 'under' then 'You have lost too much blood.' else 'It took too long.' end;
end $$;
/* The end of a turn: what was done moves back a turn, Shame and By My Word run down, a kept oath grows heavier. */
create or replace function public.oath_tick(cm jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
begin
  if cm ? 'a1' then cm := (cm - 'a1') || jsonb_build_object('a0', cm -> 'a1'); end if;
  if public.cm_i(cm, 'sh') > 0 then cm := cm || jsonb_build_object('sh', public.cm_i(cm, 'sh') - 1); end if;
  if public.cm_i(cm, 'sw') > 0 then cm := cm || jsonb_build_object('sw', public.cm_i(cm, 'sw') - 1); end if;
  if cm ? 'ob' then cm := cm || jsonb_build_object('n', least(10, public.cm_i(cm, 'n') + 1), 'ot', public.cm_i(cm, 'ot') + 1); end if;
  return cm;
end $$;
/* How hard a break on purpose hits, for each part of the attack the skill gives to a Weight. */
create or replace function public.oath_blow(cm jsonb, p_x numeric) returns numeric language plpgsql immutable set search_path = public as $$
begin
  return p_x * public.cm_i(cm, 'n') * (1 + 0.1 * greatest(0, public.cm_i(cm, 'os') - 1)) * (1 + public.cm_x(cm, 'oath:break'));
end $$;
/* Will the oath run out of time soon? Then a Forsworn had better break it first. */
create or replace function public.oath_late(cm jsonb) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return coalesce(public.cm_i(cm, 'ot') + 2 >= (cm -> 'ob' ->> 'by')::int and public.cm_i(cm, 'n') >= 3, false);
end $$;

select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''vial'', ''mix'']', '''vial'', ''mix'', ''oath'', ''forbid'']');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''', '  if cm ? ''kn'' then   /* v0352: an old promise is heavy from the start, and there may be two */
    if cm ? ''ob'' and x ? ''oath:start'' then cm := cm || jsonb_build_object(''n'', least(10, public.cm_i(cm, ''n'') + (x ->> ''oath:start'')::int)); end if;
    if cm ? ''ob'' and x ? ''oath:two'' and public.oath_next(cm, coalesce((cm ->> ''hp0'')::numeric, 1)) is not null then cm := public.oath_put(cm, public.oath_next(cm, coalesce((cm ->> ''hp0'')::numeric, 1)), 0);
    else cm := public.oath_sum(cm); end if;
    cm := cm - ''hp0'';
  end if;
  if cm ->> ''k'' = ''opening'' and x ? ''opening:start''');
select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if k = ''hunger'' then', '  if cm ? ''kn'' then   /* v0352 */
    if cm ? ''ob'' then m := m * (1 + (cm ->> ''ow'')::numeric * n * case when public.cm_i(cm, ''sw'') > 0 then 2 else 1 end); end if;
    if public.cm_i(cm, ''sh'') > 0 then m := m * (1 - public.ct(''oath_shame'')); end if;
  end if;
  if k = ''hunger'' then');
select pg_temp.patch('public.cm_taken(jsonb)', '(case when cm ->> ''k'' = ''likeness''', '(case when cm ->> ''k'' = ''vow'' and cm ? ''ob'' then greatest(0.5, 1 - (0.01 + public.cm_x(cm, ''oath:calm'')) * public.cm_i(cm, ''n'') * case when public.cm_i(cm, ''sw'') > 0 then 2 else 1 end) /* v0352 */ when cm ->> ''k'' = ''likeness''');
select pg_temp.patch('public.cm_refuse(jsonb, public.skills, integer, numeric, numeric)', '  if sk.fx ? ''vent'' and', '  if sk.fx ? ''snap'' and (not cm ? ''ob'' or public.cm_i(cm, ''n'') < 3) then return format(''%s needs an oath with 3 Weight on it'', sk.name); end if;   /* v0352 */
  if sk.fx ? ''sworn'' and (not cm ? ''ob'' or public.cm_i(cm, ''n'') < 5) then return format(''%s needs an oath with 5 Weight on it'', sk.name); end if;
  if sk.fx ? ''vent'' and');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if k in (''steam'', ''flask'') then   /* v0351 */
    if sk.fx ? ''vent''', '  if cm ? ''kn'' and dmg then   /* v0352 */
    if sk.fx ? ''heavy'' and cm ? ''ob'' and n > 0 then
      m := m * (1 + (sk.fx ->> ''heavy'')::numeric * n * case when public.cm_i(cm, ''sw'') > 0 then 2 else 1 end / (sk.mult * greatest(1, sk.hits)));
    elsif sk.fx ? ''breaks'' and cm ? ''ob'' then
      m := m * (1 + public.oath_blow(cm, (sk.fx ->> ''breaks'')::numeric) / (sk.mult * greatest(1, sk.hits)));
      if public.cm_x(cm, ''oath:cover'') > 0 and n > 0 then rnow := rnow || jsonb_build_array(jsonb_build_object(''t'', ''shield'', ''p'', round(public.cm_x(cm, ''oath:cover'') * n, 4))); end if;
      lg := lg || to_jsonb(format(''Your oath goes with the blow: %s Weight.'', n));
      cm := public.oath_off(cm, true);
    end if;
  end if;
  if k in (''steam'', ''flask'') then   /* v0351 */
    if sk.fx ? ''vent''');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if k in (''steam'', ''flask'') then   /* v0351: defending', '  if cm ? ''kn'' and kind = ''skill'' then   /* v0352 */
    if sk.fx ? ''absolve'' then cm := (cm - ''br'') || ''{"sh": 0}''; end if;
    if sk.fx ? ''swears'' then
      if cm ? ''ob'' then cm := cm || jsonb_build_object(''n'', least(10, public.cm_i(cm, ''n'') + (sk.fx ->> ''swears'')::int));
      elsif public.oath_next(cm - ''sh'', 1) is not null then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''swear'', ''n'', sk.fx -> ''swears'')); end if;
    end if;
    if sk.fx ? ''weigh'' and cm ? ''ob'' then cm := cm || jsonb_build_object(''n'', least(10, public.cm_i(cm, ''n'') + (sk.fx ->> ''weigh'')::int)); end if;
  end if;
  if k in (''steam'', ''flask'') then   /* v0351: defending');
select pg_temp.patch('public.cm_tick(jsonb, jsonb)', '  if k in (''steam'', ''flask'') then   /* v0351 */
    cm := public.vial_fill', '  if cm ? ''kn'' then   /* v0352 */
    cm := public.oath_tick(cm);
    if cm ? ''ob'' and cm -> ''ob'' ? ''by'' and public.cm_i(cm, ''ot'') >= (cm -> ''ob'' ->> ''by'')::int and public.cm_i(cm, ''sw'') = 0 then
      rid := rid || ''[{"t": "unsworn", "why": "by"}]''::jsonb;
    elsif cm ? ''ob'' and public.cm_x(cm, ''oath:mend'') > 0 then
      rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''heal'', ''p'', public.cm_x(cm, ''oath:mend''), ''why'', ''oath''));
    end if;
  end if;
  if k in (''steam'', ''flask'') then   /* v0351 */
    cm := public.vial_fill');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when sk.fx ? ''vent'' then', '    when sk.fx ? ''breaks'' then case when cm ? ''ob'' and (public.cm_i(cm, ''n'') >= 6 or public.oath_late(cm)) then 74 else 0 end   /* v0352 */
    when sk.fx ? ''swears'' and cm ? ''kn'' and not cm ? ''ob'' then 66
    when sk.fx ? ''heavy'' and cm ? ''ob'' and public.cm_i(cm, ''n'') >= 6 then 62
    when sk.fx ? ''vent'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
/* It is said out loud. p_n is the Weight it starts with. */
create or replace function public.oath_say(b public.battles, p_id text, p_n int default 0) returns public.battles language plpgsql security definer set search_path = public as $$
declare o public.oaths;
begin
  select * into o from public.oaths where id = p_id;
  b := public.b_cm_set(b, public.oath_put(public.b_cm(b), p_id, p_n));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_oath_sworn', jsonb_build_array(o.name, o.words), format('You swear an oath, %s: "%s"', o.name, o.words));
  return b;
end $$;
/* The oath is broken without the hero wanting it. */
create or replace function public.oath_break(b public.battles, p_why text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); n int := public.cm_i(cm, 'n'); d int; nm text; own boolean := cm ->> 'k' = 'breaker'; at numeric;
begin
  select string_agg(o.name, ', ' order by o.sort) into nm from public.oaths o where cm -> 'o' ? o.id;
  at := public.ct('oath_throw') * n * 0.5 * (1 + public.cm_x(cm, 'oath:break'));
  d := greatest(0, least(b.hero_hp - 1, round(b.hero_max_hp * n * public.ct('oath_pain') * case when own then 0.5 else 1 end * greatest(0, 1 - public.cm_x(cm, 'oath:pain')))))::int;
  b := public.b_cm_set(b, public.oath_off(cm, false));
  b.hero_hp := b.hero_hp - d;
  b.log := b.log || public.log_ev(b.turn, 'monster', 'l_oath_broken', jsonb_build_array(public.oath_why(p_why), nm, d), format('%s Your oath is broken: %s. It costs you %s HP.', public.oath_why(p_why), nm, d));
  if own and n > 0 then b := public.cm_m_dmg(b, public.hn(b, 'atk') * at, 'shadow', 'Half of it falls on the foe'); end if;
  return b;
end $$;
/* Has something happened to the hero that breaks the oath? Asked when a turn begins. */
create or replace function public.oath_watch(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if b.status = 'active' and cm -> 'ob' ? 'under' and public.cm_i(cm, 'sw') = 0 and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp * (cm -> 'ob' ->> 'under')::numeric then
    return public.oath_break(b, 'under');
  end if;
  return b;
end $$;
/* By My Word: no turn, no mana, once in seven turns. */
create or replace function public.oath_word(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s public.skills; no text;
begin
  select * into s from public.battle_skills(b) k where k.id = 'my_word';
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> s.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', s.name, (b.skill_cds ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (b.skill_cds ->> s.id)::int));
  end if;
  no := public.cm_refuse(cm, s, b.turn, b.hero_hp, b.hero_max_hp);
  if no is not null then raise exception '%', no; end if;
  b := public.b_cm_set(b, cm || jsonb_build_object('sw', s.fx -> 'sworn'));
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown);
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_oath_word', '[]'::jsonb, 'By your word: every Weight counts double, and nothing can break your oath this turn and the next.');
  return b;
end $$;
/* Auto-Battle keeps the oath: another thing is done instead, unless it is a matter of life and death. */
create or replace function public.oath_instead(b public.battles, act text, sk public.skills, heals boolean) returns text language plpgsql stable security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); hp numeric := b.hero_hp::numeric / greatest(1, b.hero_max_hp); why text := public.oath_would(cm, act, sk, heals);
begin
  if why is null or act = 'flee' or hp < 0.3 or (why = 'guard' and hp < 0.5) then return act; end if;
  if public.oath_would(cm, 'attack', null) is null then return 'attack'; end if;
  if public.oath_would(cm, 'guard', null) is null then return 'guard'; end if;
  return act;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0351(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0351; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb; sk public.skills; why text; heals boolean := false; id text; no text;
begin
  if b.hero ->> 'class' is distinct from 'oathsworn' then
    if act like 'swear:%' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    return public.battle_act_v0351(b, act);
  end if;
  cm := public.b_cm(b);
  -- Swearing takes no turn.
  if act like 'swear:%' then
    if b.status <> 'active' then return b; end if;
    id := substr(act, 7); no := public.oath_refuse(cm, id);
    if no is null then return public.oath_say(b, id); end if;
    if no = 'one' then raise exception 'You are under an oath already' using detail = public.err_ev('e_oath_one', '[]'::jsonb); end if;
    if no = 'on' then raise exception 'You are under this oath already' using detail = public.err_ev('e_oath_on', '[]'::jsonb); end if;
    if no = 'shame' then raise exception 'Nobody believes you yet: % turns', public.cm_i(cm, 'sh') using detail = public.err_ev('e_oath_shame', jsonb_build_array(public.cm_i(cm, 'sh'))); end if;
    if no = 'broken' then raise exception 'You broke this oath in this fight. Swear another one first' using detail = public.err_ev('e_oath_broken', '[]'::jsonb); end if;
    raise exception 'You did not bring this oath' using detail = public.err_ev('e_oath_none', '[]'::jsonb);
  end if;
  if b.status <> 'active' or cm is null or not cm ? 'kn' or act like '%@%' or act like 'target:%' then return public.battle_act_v0351(b, act); end if;

  if b.mode = 'auto' then   -- on instinct the next oath is sworn at once, and By My Word is said when it pays
    id := public.oath_next(cm, b.hero_hp::numeric / greatest(1, b.hero_max_hp));
    if id is not null then b := public.oath_say(b, id); cm := public.b_cm(b); end if;
    if cm ->> 'k' = 'vow' and b.hero ->> 'role' = 'vowkeeper' and public.cm_i(cm, 'n') >= 7 and public.cm_i(cm, 'sw') = 0 and coalesce((b.skill_cds ->> 'my_word')::int, 0) = 0
       and b.monster_hp > public.hn(b, 'atk') * 3 and coalesce((b.hero ->> 'level')::int, 1) >= 10 then
      b := public.oath_word(b); cm := public.b_cm(b);
    end if;
  end if;
  if act = 'skill:my_word' then return public.oath_word(b); end if;
  if act = 'skill' then act := coalesce('skill:' || public.pick_skill(b), 'skill'); end if;
  if act like 'skill:%' then select * into sk from public.battle_skills(b) s where s.id = substr(act, 7);
  elsif act like 'use:%' then heals := coalesce((select k.heal_pct > 0 from public.consumables k where k.id = substr(act, 5)), false);
  elsif act = 'defend' then act := 'guard'; end if;
  if b.mode = 'auto' then
    id := act; act := public.oath_instead(b, act, sk, heals);
    if act <> id then sk := null; heals := false; end if;
  end if;
  if act = 'attack' and b.group_id is null and b.distance > public.hero_reach(b) then act := 'advance'; end if;
  why := public.oath_would(cm, act, sk, heals);
  if why is not null then b := public.oath_break(b, why); end if;
  if b.status <> 'active' then return b; end if;
  if act like 'skill:%' or act in ('attack', 'guard', 'skip', 'retreat') then b := public.b_cm_set(b, public.b_cm(b) || jsonb_build_object('a1', act));
  else b := public.b_cm_set(b, public.b_cm(b) || '{"a1": "else"}'); end if;
  return public.battle_act_v0351(b, act);
end $$;
select pg_temp.patch('public.battle_begin_turn(public.battles)', '  b.turn := b.turn + 1;
  if b.turn > lim then', '  if b.h_state -> ''cm'' ? ''ob'' and b.turn > 0 then b := public.oath_watch(b); end if;   /* v0352 */
  b.turn := b.turn + 1;
  if b.turn > lim then');
select pg_temp.patch('public.fight_action_v0177(text)', '    elsif p_action <> ''tick'' and g.status', '    elsif p_action <> ''tick'' and p_action not like ''swear:%'' /* v0352 */ and g.status');
select pg_temp.patch('public.fight_action_v0177(text)', 'if p_action not like ''target:%'' and', 'if p_action not like ''target:%'' and p_action not like ''swear:%'' /* v0352 */ and');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''burst'' then', '    elsif t = ''unsworn'' then if public.b_cm(b) ? ''ob'' then b := public.oath_break(b, x ->> ''why''); end if;   /* v0352 */
    elsif t = ''swear'' then
      b := public.b_cm_set(b, public.b_cm(b) || ''{"sh": 0}'');
      nm := public.oath_next(public.b_cm(b), b.hero_hp::numeric / greatest(1, b.hero_max_hp));
      if nm is not null then b := public.oath_say(b, nm, (x ->> ''n'')::int); end if;
    elsif t = ''burst'' then');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', 'when ''roots'' then public.log_ev', 'when ''oath'' then public.log_ev(b.turn, ''hero'', ''l_oath_mends'', jsonb_build_array(h), format(''Your word holds you up (+%s HP).'', h)) when ''roots'' then public.log_ev');

-- The first oath is sworn as the fight begins.
select pg_temp.patch('public.battle_cm_on_insert()', 'jsonb_build_object(''cm'', public.cm_new(c.class, c.role));
  end if;', 'jsonb_build_object(''cm'', public.cm_new(c.class, c.role));
  end if;
  if c.class = ''oathsworn'' then   /* v0352 */
    declare cm jsonb := (new.h_state -> ''cm'') || jsonb_build_object(''kn'', public.oaths_ready(new.character_id), ''hp0'', round(new.hero_hp::numeric / greatest(1, new.hero_max_hp), 2)); id text; o public.oaths;
    begin
      id := public.oath_next(cm, (cm ->> ''hp0'')::numeric);
      if id is not null then
        cm := public.oath_put(cm, id, 0);
        select * into o from public.oaths where oaths.id = cm -> ''o'' ->> 0;
        new.log := coalesce(new.log, ''[]''::jsonb) || public.log_ev(new.turn, ''hero'', ''l_oath_sworn'', jsonb_build_array(o.name, o.words), format(''You swear an oath, %s: "%s"'', o.name, o.words));
      end if;
      new.h_state := new.h_state || jsonb_build_object(''cm'', cm);
    end;
  end if;');

-- Forbidden moves: a foe that makes a special move pays for it.
select pg_temp.patch('public.battle_use_skill(public.battles, public.skills)', '''burst'', ''wind'', ''mix'']', '''burst'', ''wind'', ''mix'', ''forbid'']');
select pg_temp.patch('public.battle_use_skill(public.battles, public.skills)', '  if fx ? ''burst'' then b := public.boiler_burst(b, greatest(6, public.cm_i(cm, ''n''))); end if;
  return b;', '  if fx ? ''burst'' then b := public.boiler_burst(b, greatest(6, public.cm_i(cm, ''n''))); end if;
  if fx ? ''forbid'' and b.status = ''active'' and b.monster_hp > 0 then   /* v0352 */
    n := (fx -> ''forbid'' ->> 1)::int;
    b.m_state := coalesce(b.m_state, ''{}''::jsonb) || jsonb_build_object(''fb'', jsonb_build_object(''d'', greatest(1, round(least(1e9, public.hn(b, ''atk'') * coalesce((b.hero ->> ''magic'')::numeric, 1) * (fx -> ''forbid'' ->> 0)::numeric * (1 + public.cm_x(cm, ''forbid:pow''))))), ''u'', tn + n - 1));
    b.log := b.log || public.log_ev(tn, ''hero'', ''l_forbidden'', jsonb_build_array(public.mthe(b), n), format(''%s is forbidden every special move for %s turns.'', public.mthe(b), n));
  end if;
  return b;');
select pg_temp.patch('public.battle_monster_strike(public.battles)', 'if b.hero ->> ''class'' = ''mimic'' or b.group_id is not null then', 'if b.hero ->> ''class'' = ''mimic'' or b.group_id is not null or b.m_state ? ''fb'' /* v0352 */ then');
select pg_temp.patch('public.battle_monster_strike(public.battles)', '  return public.echo_counter(b);', '  if done and b.status = ''active'' and (b.m_state -> ''fb'' ->> ''u'')::int >= b.turn then   /* v0352 */
    b := public.cm_m_dmg(b, (b.m_state -> ''fb'' ->> ''d'')::numeric, ''arcane'', ''It was told not to'');
  end if;
  return public.echo_counter(b);');

/* Is this the moment for a skill of an Oathsworn? */
create or replace function public.oath_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
declare cm jsonb; n int; hp numeric;
begin
  if b.hero ->> 'class' is distinct from 'oathsworn' then return true; end if;
  cm := public.b_cm(b); n := public.cm_i(cm, 'n'); hp := b.hero_hp::numeric / greatest(1, b.hero_max_hp);
  if s.fx ? 'sworn' then return false; end if;   -- said for free (battle_act)
  if s.fx ? 'breaks' then
    return n >= 5 or public.oath_late(cm) or (not cm ? 'ob' and s.mult >= 1) or (cm ? 'ob' and n >= 3 and b.monster_hp < public.hn(b, 'atk') * (s.mult + public.oath_blow(cm, (s.fx ->> 'breaks')::numeric)) * 0.7);
  end if;
  return public.oath_would(cm, 'skill:' || s.id, s) is null or (hp < 0.35 and (s.heal_pct > 0 or s.shield_pct > 0 or s.guard));
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.mach_wise(b, s)   /* v0351 */', '     and public.mach_wise(b, s)   /* v0351 */
     and public.oath_wise(b, s)   /* v0352 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The oath book and the choice of three
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.oath_deed(b public.battles) returns void language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); bk jsonb; b0 jsonb; x record; id text; one jsonb; nm text;
begin
  if cm is null or not cm ? 'kn' or b.character_id is null then return; end if;
  select oath_book into b0 from public.characters where characters.id = b.character_id;
  bk := coalesce(b0, '{}'::jsonb);
  if b.status = 'won' then
    for id in select jsonb_array_elements_text(coalesce(cm -> 'o', '[]'::jsonb)) loop
      one := coalesce(bk -> id, '{}'::jsonb); bk := bk || jsonb_build_object(id, one || jsonb_build_object('k', coalesce((one ->> 'k')::int, 0) + 1));
    end loop;
  end if;
  for x in select * from jsonb_each(coalesce(cm -> 'bk', '{}'::jsonb)) loop
    one := coalesce(bk -> x.key, '{}'::jsonb);
    bk := bk || jsonb_build_object(x.key, one || jsonb_build_object('s', coalesce((one ->> 's')::int, 0) + (x.value ->> 0)::int, 'b', coalesce((one ->> 'b')::int, 0) + (x.value ->> 1)::int));
  end loop;
  if bk is distinct from b0 then
    update public.characters set oath_book = bk where characters.id = b.character_id;
    for x in select * from jsonb_each(bk) loop
      if public.oath_stars(bk, x.key) > public.oath_stars(b0, x.key) then
        select o.name into nm from public.oaths o where o.id = x.key;
        perform public.write_log(b.character_id, 'level', format('Your oath %s has %s of 3 stars in the oath book now.', nm, public.oath_stars(bk, x.key)));
      end if;
    end loop;
  end if;
end $$;
revoke execute on function public.oath_deed(public.battles) from public, anon, authenticated;
select pg_temp.patch('public.battle_conclude(public.battles)', '  b.ended_at := now();
', '  b.ended_at := now();
  if b.hero ->> ''class'' = ''oathsworn'' then perform public.oath_deed(b); end if;   /* v0352 */
');

-- The oath book says what a Weight is worth, so the client is told what the tree adds to it.
select pg_temp.patch('public.tune_map(uuid)', '''long:dmg'', ''short:dmg'']', '''long:dmg'', ''short:dmg'', ''oath:pow'']');
create or replace function public.set_oaths(p_oaths text[]) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); o public.oaths; x text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  if coalesce(cardinality(p_oaths), 0) > 3 or (select count(distinct u) from unnest(p_oaths) u) <> coalesce(cardinality(p_oaths), 0) then
    raise exception 'Three oaths, and no more' using detail = public.err_ev('e_oaths_three', '[]'::jsonb);
  end if;
  foreach x in array coalesce(p_oaths, '{}') loop
    select * into o from public.oaths where id = x;
    if o.id is null or not public.oath_known(c, o) then raise exception 'You do not know this oath yet' using detail = public.err_ev('e_oath_unknown', '[]'::jsonb); end if;
  end loop;
  update public.characters set oaths = coalesce(p_oaths, '{}') where id = c.id;
end $$;
revoke execute on function public.set_oaths(text[]) from public, anon;
grant execute on function public.set_oaths(text[]) to authenticated;
insert into public.play_rules (fn, kind) values ('set_oaths', 'act') on conflict (fn) do update set kind = excluded.kind;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_role_hp(text)', 'when ''siegewright'' then 1.7', 'when ''vowkeeper'' then 1.2 when ''forsworn'' then 1.15 /* v0352 */ when ''siegewright'' then 1.7');
create or replace function public.oath_say_p(p public.pvp_fights, i int, p_id text, p_n int default 0) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare o public.oaths; f jsonb := p.state -> 'f' -> i;
begin
  select * into o from public.oaths where id = p_id;
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.oath_put(f -> 'cm', p_id, p_n)));
  return public.pvp_say(p, f ->> 'side', format('%s swears an oath, %s: "%s"', f ->> 'name', o.name, o.words));
end $$;
create or replace function public.oath_break_p(p public.pvp_fights, i int, p_why text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; n int := public.cm_i(cm, 'n'); d int; nm text; own boolean := cm ->> 'k' = 'breaker'; at numeric; ti int;
begin
  select string_agg(o.name, ', ' order by o.sort) into nm from public.oaths o where cm -> 'o' ? o.id;
  at := public.ct('oath_throw') * n * 0.5 * (1 + public.cm_x(cm, 'oath:break'));
  d := greatest(0, least(public.pvp_fn(f, 'hp') - 1, round(public.pvp_fn(f, 'max') * n * public.ct('oath_pain') * case when own then 0.5 else 1 end * greatest(0, 1 - public.cm_x(cm, 'oath:pain')))))::int;
  p := public.pvp_put(p, i, jsonb_build_object('cm', public.oath_off(cm, false), 'hp', public.pvp_fn(f, 'hp') - d));
  p := public.pvp_say(p, f ->> 'side', format('%s breaks an oath, %s. It costs them %s HP.', f ->> 'name', nm, d));
  ti := public.pvp_target(p, i, -1);
  if own and n > 0 and ti is not null then
    p := public.pvp_hit(p, i, ti, at, false, format('Half of the oath of %s hits', f ->> 'name'), 'shadow', true);
    p := public.pvp_check_end(p);
  end if;
  return p;
end $$;
create or replace function public.oath_watch_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm';
begin
  if p.status = 'active' and cm -> 'ob' ? 'under' and public.cm_i(cm, 'sw') = 0 and public.pvp_fn(f, 'hp') > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * (cm -> 'ob' ->> 'under')::numeric then
    return public.oath_break_p(p, i, 'under');
  end if;
  return p;
end $$;
create or replace function public.oath_word_p(p public.pvp_fights, i int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; s public.skills; no text;
begin
  select * into s from public.pvp_skills((f ->> 'id')::uuid) k where k.id = 'my_word';
  if s.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> s.id)::int, 0) > 0 then raise exception '% is ready in % turns', s.name, (f -> 'cds' ->> s.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(s.name, (f -> 'cds' ->> s.id)::int)); end if;
  no := public.cm_refuse(f -> 'cm', s, (p.state ->> 'round')::int, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max'));
  if no is not null then raise exception '%', no; end if;
  p := public.pvp_put(p, i, jsonb_build_object('cm', (f -> 'cm') || jsonb_build_object('sw', s.fx -> 'sworn'), 'cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(s.id, s.cooldown)));
  return public.pvp_say(p, f ->> 'side', format('%s says it again, slower: every Weight counts double, and nothing can break the oath for two turns.', f ->> 'name'));
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0351(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0351; end if;
  if to_regprocedure('public.pvp_use_skill_v0351(public.pvp_fights, integer, integer, public.skills)') is null then alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0351; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; cm jsonb := f -> 'cm'; sk public.skills; heals boolean := false; why text; no text; id text;
begin
  if p.status <> 'active' or cm is null or not cm ? 'kn' then
    if act like 'swear:%' then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
    return public.pvp_do_v0351(p, ai, act, p_target);
  end if;
  if act like 'swear:%' then
    id := substr(act, 7); no := public.oath_refuse(cm, id);
    if no is null then return public.oath_say_p(p, ai, id); end if;
    if no = 'one' then raise exception 'You are under an oath already' using detail = public.err_ev('e_oath_one', '[]'::jsonb); end if;
    if no = 'on' then raise exception 'You are under this oath already' using detail = public.err_ev('e_oath_on', '[]'::jsonb); end if;
    if no = 'shame' then raise exception 'Nobody believes you yet: % turns', public.cm_i(cm, 'sh') using detail = public.err_ev('e_oath_shame', jsonb_build_array(public.cm_i(cm, 'sh'))); end if;
    if no = 'broken' then raise exception 'You broke this oath in this fight. Swear another one first' using detail = public.err_ev('e_oath_broken', '[]'::jsonb); end if;
    raise exception 'You did not bring this oath' using detail = public.err_ev('e_oath_none', '[]'::jsonb);
  end if;
  if act = 'yield' then return public.pvp_do_v0351(p, ai, act, p_target); end if;
  if coalesce((f ->> 'ai')::boolean, false) then   -- on instinct
    id := public.oath_next(cm, public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max')));
    if id is not null then p := public.oath_say_p(p, ai, id); cm := p.state -> 'f' -> ai -> 'cm'; end if;
    if cm ->> 'k' = 'vow' and f ->> 'role' = 'vowkeeper' and public.cm_i(cm, 'n') >= 5 and public.cm_i(cm, 'sw') = 0 and coalesce((f -> 'cds' ->> 'my_word')::int, 0) = 0 and public.pvp_fn(f, 'level') >= 10 then
      p := public.oath_word_p(p, ai); cm := p.state -> 'f' -> ai -> 'cm';
    end if;
  end if;
  if act = 'skill:my_word' then return public.oath_word_p(p, ai); end if;
  if act like 'skill:%' then select * into sk from public.pvp_skills((f ->> 'id')::uuid) s where s.id = substr(act, 7);
  elsif act like 'use:%' then heals := coalesce((select k.heal_pct > 0 from public.consumables k where k.id = substr(act, 5)), false);
  elsif act = 'defend' then act := 'guard'; end if;
  if act = 'attack' and public.pvp_is_duel(p) and coalesce((p.state ->> 'dist')::int, 0) > public.pvp_fn(f, 'reach') then act := 'advance'; end if;
  why := public.oath_would(cm, act, sk, heals);
  if why is not null then p := public.oath_break_p(p, ai, why); end if;
  if p.status <> 'active' then return p; end if;
  p := public.pvp_put(p, ai, jsonb_build_object('cm', (p.state -> 'f' -> ai -> 'cm') || jsonb_build_object('a1', case when act like 'skill:%' or act in ('attack', 'guard', 'skip', 'retreat') then act else 'else' end)));
  return public.pvp_do_v0351(p, ai, act, p_target);
end $$;
create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; fx jsonb := coalesce(sk.fx, '{}'::jsonb); rd int := (p.state ->> 'round')::int; fb jsonb := a -> 'fb'; t jsonb; j int; acted boolean;
begin
  p := public.pvp_use_skill_v0351(p, ai, ti, sk);
  if p.status <> 'active' then return p; end if;
  t := case when ti is not null then p.state -> 'f' -> ti end;
  if fx ? 'forbid' and t is not null and t ->> 'side' <> a ->> 'side' and t ->> 'out' is null then
    select coalesce(bool_or(e.x::int = ti and e.k - 1 < (p.state ->> 'pos')::int), false) into acted from jsonb_array_elements_text(p.state -> 'order') with ordinality e(x, k);
    p := public.pvp_put(p, ti, jsonb_build_object('fb', jsonb_build_object('by', ai, 'x', (fx -> 'forbid' ->> 0)::numeric * (1 + public.cm_x(a -> 'cm', 'forbid:pow')) * public.ct('forbid_ring'),
           'u', rd + (fx -> 'forbid' ->> 1)::int - 1 + acted::int)));
    p := public.pvp_say(p, a ->> 'side', format('%s is forbidden every skill for %s turns.', t ->> 'name', fx -> 'forbid' ->> 1));
  end if;
  if fb is not null and jsonb_typeof(fb) = 'object' and (fb ->> 'u')::int >= rd and a ->> 'out' is null then   -- a skill in spite of it
    j := (fb ->> 'by')::int;
    if p.state -> 'f' -> j ->> 'out' is null then
      p := public.pvp_hit(p, j, ai, (fb ->> 'x')::numeric, false, format('%s was told not to:', a ->> 'name'), 'arcane', true);
      p := public.pvp_check_end(p);
    end if;
  end if;
  return p;
end $$;
select pg_temp.patch('public.pvp_act(bigint, text, integer)', '  if public.pvp_fn(p.state -> ''f'' -> i, ''swings'') >= public.pvp_fn', '  if p_action not like ''swear:%'' /* v0352 */ and public.pvp_fn(p.state -> ''f'' -> i, ''swings'') >= public.pvp_fn');
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''burst'' then', '    elsif tx = ''unsworn'' then if a -> ''cm'' ? ''ob'' then p := public.oath_break_p(p, ai, x ->> ''why''); end if;   /* v0352 */
    elsif tx = ''swear'' then
      p := public.pvp_put(p, ai, jsonb_build_object(''cm'', (a -> ''cm'') || ''{"sh": 0}''));
      tx := public.oath_next(p.state -> ''f'' -> ai -> ''cm'', public.pvp_fn(a, ''hp'') / greatest(1, public.pvp_fn(a, ''max'')));
      if tx is not null then p := public.oath_say_p(p, ai, tx, (x ->> ''n'')::int); end if;
    elsif tx = ''burst'' then');
select pg_temp.patch('public.pvp_begin(public.pvp_fights, timestamp with time zone)', '    f := p.state -> ''f'' -> i;
    if public.pvp_fn(f, ''stun'') > 0 then', '    f := p.state -> ''f'' -> i;
    if f -> ''cm'' ? ''ob'' then p := public.oath_watch_p(p, i); exit when p.status <> ''active''; f := p.state -> ''f'' -> i; end if;   /* v0352 */
    if public.pvp_fn(f, ''stun'') > 0 then');
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', '    f := f || jsonb_build_object(''cm'', public.cm_new(c.class, c.role));
', '    f := f || jsonb_build_object(''cm'', public.cm_new(c.class, c.role));
    if c.class = ''oathsworn'' then   /* v0352: the first oath is sworn on the way in */
      f := f || jsonb_build_object(''cm'', (f -> ''cm'') || jsonb_build_object(''kn'', public.oaths_ready(cid)));
      if public.oath_next(f -> ''cm'', 1) is not null then f := f || jsonb_build_object(''cm'', public.oath_put(f -> ''cm'', public.oath_next(f -> ''cm'', 1), 0)); end if;
    end if;
');
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when s.fx ? ''vent'' then', '       + case when f -> ''cm'' ? ''kn'' then case when s.fx ? ''sworn'' then -500 when s.fx ? ''snap'' and public.cm_i(f -> ''cm'', ''n'') < 6 and not public.oath_late(f -> ''cm'') then -500 when s.fx ? ''breaks'' and f -> ''cm'' ? ''ob'' and public.cm_i(f -> ''cm'', ''n'') < 4 then -60 when public.oath_would(f -> ''cm'', ''skill:'' || s.id, s) is not null then -90 else greatest(0, public.cm_priority(f -> ''cm'', s)) end else 0 end   /* v0352 */
       + case when s.fx ? ''vent'' then');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', '''mk'', e.f -> ''mk'' /* v0350 */', '''mk'', e.f -> ''mk'' /* v0350 */, ''fb'', e.f -> ''fb'' /* v0352 */');

-- ---- Ukrainian (written by scripts/l10n0262/gen.mjs) ----
-- Interface, patch notes and journal lines (150)
with t(k, uk, src) as (values
  ('If it makes a special move all the same, it takes this much arcane damage', 'Якщо він усе ж зробить особливий прийом, то отримає стільки шкоди чарами', 'If it makes a special move all the same, it takes this much arcane damage'),
  ('✗ Breaks your oath', '✗ Порушить вашу клятву', '✗ Breaks your oath'),
  ('⚖ breaks your oath on purpose: +{0}% of attack', '⚖ навмисно порушує вашу клятву: +{0}% атаки', '⚖ breaks your oath on purpose: +{0}% of attack'),
  ('⚖ your Weight adds {0}% of attack', '⚖ ваша Вага додає {0}% атаки', '⚖ your Weight adds {0}% of attack'),
  ('⚖ +{0} Weight', '⚖ +{0} Ваги', '⚖ +{0} Weight'),
  ('⚖ swears your next oath with {0} Weight on it', '⚖ складає вашу наступну клятву одразу з {0} Ваги', '⚖ swears your next oath with {0} Weight on it'),
  ('needs {0} Weight', 'потрібно {0} Ваги', 'needs {0} Weight'),
  ('forbidden: {0} damage', 'заборонено: {0} шкоди', 'forbidden: {0} damage'),
  ('📜 Oaths, Weight and seals', '📜 Клятви, Вага й печатки', '📜 Oaths, Weight and seals'),
  ('<strong>Swearing.</strong> An Oathsworn brings three oaths into every fight and stands under one at a time. The first is sworn before the first blow. Whenever you are under none, you can swear another, and it takes no turn. Each oath says what you will not do.', '<strong>Скласти клятву.</strong> Клятвеник бере в кожен бій три клятви, а діє щоразу лише одна. Першу складено ще до першого удару. Щойно ви лишаєтеся без клятви, можна скласти іншу, і хід на це не йде. Кожна клятва каже, чого ви не робитимете.', '<strong>Swearing.</strong> An Oathsworn brings three oaths into every fight and stands under one at a time. The first is sworn before the first blow. Whenever you are under none, you can swear another, and it takes no turn. Each oath says what you will not do.'),
  ('<strong>Weight.</strong> Every turn you keep your oath adds 1 Weight, 10 at most, and some skills add more. A Weight is worth 3% damage with one seal on the oath, 4% with two, 5% with three and 6% with four. Harder promises carry more seals.', '<strong>Вага.</strong> Кожен хід, коли клятви дотримано, додає 1 Ваги, щонайбільше 10, а деякі вміння додають більше. Одиниця Ваги дає 3% шкоди, якщо на клятві одна печатка, 4% з двома, 5% з трьома й 6% з чотирма. Що важча обіцянка, то більше на ній печаток.', '<strong>Weight.</strong> Every turn you keep your oath adds 1 Weight, 10 at most, and some skills add more. A Weight is worth 3% damage with one seal on the oath, 4% with two, 5% with three and 6% with four. Harder promises carry more seals.'),
  ('<strong>Kept.</strong> For every Oathsworn but the Forsworn each Weight also takes 1% off the blows against you. A <strong>Vowkeeper</strong> can say <strong>By My Word</strong> (key V, level 10) from 5 Weight up: this turn and the next every Weight counts double and nothing can break the oath. It takes no turn and no mana.', '<strong>Дотримана.</strong> Для всіх Клятвеників, окрім Зречених, кожна одиниця Ваги ще й на 1% послаблює удари по вас. <strong>Словодержець</strong> від 5 Ваги може дати <strong>Слово честі</strong> (клавіша V, рівень 10): цього й наступного ходу вся Вага важить удвічі, і ніщо не порушить клятви. Ні ходу, ні мани це не коштує.', '<strong>Kept.</strong> For every Oathsworn but the Forsworn each Weight also takes 1% off the blows against you. A <strong>Vowkeeper</strong> can say <strong>By My Word</strong> (key V, level 10) from 5 Weight up: this turn and the next every Weight counts double and nothing can break the oath. It takes no turn and no mana.'),
  ('<strong>Broken by accident.</strong> All the Weight falls on you: 2.5% of your max HP for each, though never the last of it. Then comes <strong>Shame</strong>: 3 turns with 20% less damage and no new oath. A cracked seal on a button warns you that pressing it breaks your oath.', '<strong>Порушена ненароком.</strong> Уся Вага падає на вас: 2,5% вашого макс. здоров''я за кожну одиницю, хоча останнього вона не забирає. Далі приходить <strong>Ганьба</strong>: 3 ходи на 20% менше шкоди й жодної нової клятви. Тріснута печатка на кнопці попереджає: натиснете, і клятву порушено.', '<strong>Broken by accident.</strong> All the Weight falls on you: 2.5% of your max HP for each, though never the last of it. Then comes <strong>Shame</strong>: 3 turns with 20% less damage and no new oath. A cracked seal on a button warns you that pressing it breaks your oath.'),
  ('<strong>Broken on purpose.</strong> A <strong>Forsworn</strong> has <strong>Break It</strong> (key V, level 10): from 3 Weight up it ends the oath and throws 35% of your attack at the foe for every Weight, a tenth more for every seal after the first. No pain, no Shame, and the next oath can be sworn at once. Technically and one skill of every specialization break oaths too. When an oath of theirs breaks by accident, it hurts half as much, the foe gets half of the blow and the Shame is over in a turn.', '<strong>Порушена навмисно.</strong> <strong>Зречений</strong> має вміння <strong>Порушити клятву</strong> (клавіша V, рівень 10): від 3 Ваги воно обриває клятву й кидає у ворога 35% вашої атаки за кожну одиницю Ваги, і ще на десяту частину більше за кожну печатку після першої. Ні болю, ні Ганьби, і наступну клятву можна скласти одразу. Клятви порушують також «Формально» й по одному вмінню кожної спеціалізації. А якщо клятва Зреченого порушиться ненароком, болю вдвічі менше, половину удару дістає ворог, а Ганьба минає за хід.', '<strong>Broken on purpose.</strong> A <strong>Forsworn</strong> has <strong>Break It</strong> (key V, level 10): from 3 Weight up it ends the oath and throws 35% of your attack at the foe for every Weight, a tenth more for every seal after the first. No pain, no Shame, and the next oath can be sworn at once. Technically and one skill of every specialization break oaths too. When an oath of theirs breaks by accident, it hurts half as much, the foe gets half of the blow and the Shame is over in a turn.'),
  ('<strong>One after the other.</strong> An oath broken in this fight can be sworn again only when all the others you brought are broken as well.', '<strong>По черзі.</strong> Порушену в цьому бою клятву можна скласти знову, лише коли порушено й усі інші, які ви взяли з собою.', '<strong>One after the other.</strong> An oath broken in this fight can be sworn again only when all the others you brought are broken as well.'),
  ('<strong>Forbidden moves.</strong> Some skills forbid the foe its special moves. It may make them all the same, but each one costs it arcane damage. In the ring this counts for every skill of your rival.', '<strong>Заборонені прийоми.</strong> Деякі вміння забороняють ворогові особливі прийоми. Він може зробити їх усупереч забороні, але кожен коштуватиме йому шкоди чарами. На арені це стосується кожного вміння суперника.', '<strong>Forbidden moves.</strong> Some skills forbid the foe its special moves. It may make them all the same, but each one costs it arcane damage. In the ring this counts for every skill of your rival.'),
  ('<strong>The oath book</strong> on the Skills page holds your oaths and the order in which you swear them. Fights won with an oath earn it stars, and so does breaking it on purpose: at 10, 50 and 200 it gets one, worth 5% of its Weight.', '<strong>Книга клятв</strong> на сторінці «Уміння» зберігає ваші клятви й порядок, у якому ви їх складаєте. За бої, виграні з клятвою, вона здобуває зірки, і за навмисні порушення теж: на 10, 50 і 200 вона отримує по одній, і кожна додає 5% до її Ваги.', '<strong>The oath book</strong> on the Skills page holds your oaths and the order in which you swear them. Fights won with an oath earn it stars, and so does breaking it on purpose: at 10, 50 and 200 it gets one, worth 5% of its Weight.'),
  ('<strong>The ten great oaths</strong> have four seals each. Every specialization has one, behind the keystone of its crown on the subclass tree.', '<strong>Десять великих клятв</strong> мають по чотири печатки. У кожної спеціалізації є своя, за ключовим каменем її крони на дереві підкласу.', '<strong>The ten great oaths</strong> have four seals each. Every specialization has one, behind the keystone of its crown on the subclass tree.'),
  ('<strong>Auto-Battle</strong> swears your oaths in order and does not break them for nothing: only when your health is low.', '<strong>Автобій</strong> складає ваші клятви по черзі й не порушує їх без потреби: лише коли у вас мало здоров''я.', '<strong>Auto-Battle</strong> swears your oaths in order and does not break them for nothing: only when your health is low.'),
  ('Oath', 'Клятва', 'Oath'),
  ('What breaks it', 'Що її порушує', 'What breaks it'),
  ('Seals', 'Печатки', 'Seals'),
  ('<strong>Vowblade and blindfold.</strong> The vowblade is the Oathsworn''s: two-handed, the only weapon that hits with Resolve, and with half of your Strength on top. Reach 2, 5% of its blows stun, 5% slower than most, and it braces against a foe that steps in at 40%. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The blindfold is heavy headgear with Resolve and Vitality, in all ten tiers.', '<strong>Меч клятви й пов''язка.</strong> Меч клятви належить Клятвеникам: дворучний, єдина зброя, що б''є Рішучістю, а на додачу й половиною вашої Сили. Дальність 2, 5% ударів приголомшують, на 5% повільніший за більшість, а ворога, що підходить, зустрічає вільним ударом на 40%. Його продає Зброяр, а виготовляють Ковальством у Майстерні ближнього бою. Пов''язка на очі: важкий головний убір із Рішучістю й Живучістю, усі десять ступенів.', '<strong>Vowblade and blindfold.</strong> The vowblade is the Oathsworn''s: two-handed, the only weapon that hits with Resolve, and with half of your Strength on top. Reach 2, 5% of its blows stun, 5% slower than most, and it braces against a foe that steps in at 40%. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The blindfold is heavy headgear with Resolve and Vitality, in all ten tiers.'),
  ('<strong>Oathsworn:</strong> Resolve for everything: your vowblade hits with it, and spells and poison slide off you. Then Vitality, and Strength where your armor brings it. Start with oaths you would keep anyway. A Vowkeeper picks one that lasts the whole fight; a Forsworn picks the one with the most seals that survives five turns, breaks it, and swears the next.', '<strong>Клятвеник:</strong> Рішучість для всього: нею б''є ваш меч клятви, а закляття й отрута сповзають із вас. Далі Живучість, а Силу дасть сама броня. Почніть із клятв, яких ви й так дотрималися б. Словодержець бере ту, що протримається весь бій; Зречений бере ту, на якій найбільше печаток і яка витримає п''ять ходів, порушує її та складає наступну.', '<strong>Oathsworn:</strong> Resolve for everything: your vowblade hits with it, and spells and poison slide off you. Then Vitality, and Strength where your armor brings it. Start with oaths you would keep anyway. A Vowkeeper picks one that lasts the whole fight; a Forsworn picks the one with the most seals that survives five turns, breaks it, and swears the next.'),
  ('Two-handed swords, vowblades, mauls and warpicks; short spears and quarterstaves; scythes and totems', 'Дворучні мечі, мечі клятви, кувалди й бойові кирки; короткі списи й бойові палиці; коси й тотеми', 'Two-handed swords, vowblades, mauls and warpicks; short spears and quarterstaves; scythes and totems'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own) and vowblades (two-handed, Resolve, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої) і мечі клятви (дворучні, Рішучість, дальність 2). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own) and vowblades (two-handed, Resolve, reach 2). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades and vowblades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза й мечі клятви), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми й лютні), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades and vowblades too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems and lutes), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades and vowblades, heavy and medium armor, every shield (spiked ones too).', '<strong>Майстерня ближнього бою</strong> (Бранн Залізна Рука): мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза й мечі клятви, важка й середня броня, усі щити (шипасті теж).', '<strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades and vowblades, heavy and medium armor, every shield (spiked ones too).'),
  ('Oath book', 'Книга клятв', 'Oath book'),
  ('You bring three oaths into a fight. The first is sworn before the first blow, and after a break you choose the next one: it takes no turn. In Auto-Battle they are sworn in this order.', 'Ви берете в бій три клятви. Першу складено ще до першого удару, а після порушення ви обираєте наступну: хід на це не йде. В Автобої їх складають у цьому порядку.', 'You bring three oaths into a fight. The first is sworn before the first blow, and after a break you choose the next one: it takes no turn. In Auto-Battle they are sworn in this order.'),
  ('The more seals an oath has, the more each Weight is worth. A fight won with an oath counts for its stars, and so does breaking it on purpose: at 10, 50 and 200 it gets a star, and its Weight is worth 5% more.', 'Що більше на клятві печаток, то більше дає кожна одиниця Ваги. Бій, виграний із клятвою, наближає її зірку, і навмисне порушення теж: на 10, 50 і 200 вона отримує зірку, і її Вага дає на 5% більше.', 'The more seals an oath has, the more each Weight is worth. A fight won with an oath counts for its stars, and so does breaking it on purpose: at 10, 50 and 200 it gets a star, and its Weight is worth 5% more.'),
  ('The great oaths have four seals. Each lies behind the keystone of one crown of your subclass tree.', 'На великих клятвах по чотири печатки. Кожна лежить за ключовим каменем однієї з крон вашого дерева підкласу.', 'The great oaths have four seals. Each lies behind the keystone of one crown of your subclass tree.'),
  ('always with you, in no slot', 'завжди з вами, місця не займає', 'always with you, in no slot'),
  ('Other oaths. Tap one you know to bring it along.', 'Інші клятви. Торкніться тієї, яку знаєте, щоб узяти її з собою.', 'Other oaths. Tap one you know to bring it along.'),
  ('Sworn first', 'Перша', 'Sworn first'),
  ('Sworn second', 'Друга', 'Sworn second'),
  ('Sworn third', 'Третя', 'Sworn third'),
  ('🔒 the keystone of the {0} crown', '🔒 ключовий камінь крони «{0}»', '🔒 the keystone of the {0} crown'),
  ('“{0}”', '«{0}»', '“{0}”'),
  ('{0} seals', 'Печаток: {0}', '{0} seals'),
  ('+{0}% damage a turn', '+{0}% шкоди за хід', '+{0}% damage a turn'),
  ('{0} of {1} to the next star', '{0} з {1} до наступної зірки', '{0} of {1} to the next star'),
  ('All three stars', 'Усі три зірки', 'All three stars'),
  ('When to swear it', 'Коли її складати', 'When to swear it'),
  ('Weight', 'Вага', 'Weight'),
  ('Every turn you keep your oath adds 1 Weight. Each Weight means more damage, and more with every seal: 3% with one seal, 6% with four. As long as you keep it, a Weight also takes 1% off the blows against you (not for a Forsworn).', 'Кожен хід, коли клятви дотримано, додає 1 Ваги. Кожна одиниця збільшує шкоду, і що більше печаток, то дужче: 3% з однією, 6% з чотирма. Доки ви тримаєте клятву, одиниця Ваги ще й на 1% послаблює удари по вас (але не для Зреченого).', 'Every turn you keep your oath adds 1 Weight. Each Weight means more damage, and more with every seal: 3% with one seal, 6% with four. As long as you keep it, a Weight also takes 1% off the blows against you (not for a Forsworn).'),
  ('Break it by accident and all the Weight falls on you: 2.5% of your max HP for each, and 3 turns of Shame. A Forsworn gets half of that, gives half the blow to the foe and is ashamed for 1 turn.', 'Порушите її ненароком, і вся Вага впаде на вас: 2,5% вашого макс. здоров''я за кожну одиницю та 3 ходи Ганьби. Зреченому дістається половина, ще половину удару отримує ворог, а Ганьба триває 1 хід.', 'Break it by accident and all the Weight falls on you: 2.5% of your max HP for each, and 3 turns of Shame. A Forsworn gets half of that, gives half the blow to the foe and is ashamed for 1 turn.'),
  ('nobody believes you yet', 'вам ще не вірять', 'nobody believes you yet'),
  ('broken in this fight', 'порушена в цьому бою', 'broken in this fight'),
  ('one oath at a time', 'одна клятва за раз', 'one oath at a time'),
  ('sworn already', 'уже складена', 'sworn already'),
  ('{0}% shadow damage', '{0}% шкоди темрявою', '{0}% shadow damage'),
  ('takes no turn', 'хід не витрачається', 'takes no turn'),
  ('Nothing can break it for {0}.', 'Ніщо її не порушить: {0}.', 'Nothing can break it for {0}.'),
  ('Nobody believes you yet.', 'Вам ще ніхто не вірить.', 'Nobody believes you yet.'),
  ('Nothing is written here.', 'Тут нічого не написано.', 'Nothing is written here.'),
  ('Shame: you deal 20% less damage and cannot swear for {0}.', 'Ганьба: на 20% менше шкоди й жодної клятви, {0}.', 'Shame: you deal 20% less damage and cannot swear for {0}.'),
  ('Swear an oath: it takes no turn.', 'Складіть клятву: хід на це не йде.', 'Swear an oath: it takes no turn.'),
  ('Weight {0} of {1}', 'Вага: {0} з {1}', 'Weight {0} of {1}'),
  ('{0}% less taken', 'на {0}% слабші удари по вас', '{0}% less taken'),
  ('What it costs you if it breaks by accident', 'Скільки коштуватиме вам ненавмисне порушення', 'What it costs you if it breaks by accident'),
  ('−{0}% HP if it breaks', '−{0}% ОЗ, якщо порушите', '−{0}% HP if it breaks'),
  ('Weight comes with an oath.', 'Вага приходить разом із клятвою.', 'Weight comes with an oath.'),
  ('A second oath', 'Друга клятва', 'A second oath'),
  ('Your oaths', 'Ваші клятви', 'Your oaths'),
  ('Breaks your oath', 'Порушить вашу клятву', 'Breaks your oath'),
  ('Every skill they use all the same hurts them', 'Кожне вміння, застосоване всупереч забороні, їм шкодить', 'Every skill they use all the same hurts them'),
  ('forbidden', 'заборонено', 'forbidden'),
  ('+{0}% of attack', '+{0}% атаки', '+{0}% of attack'),
  ('Resistance to fire, frost, lightning, shadow and arcane, and shaking off bleeds, burns, seals and dazes. Attack with a vowblade.', 'Опір вогню, морозу, блискавці, темряві й чарам, а також здатність скидати кровотечі, опіки, печаті й запаморочення. Атака мечем клятви.', 'Resistance to fire, frost, lightning, shadow and arcane, and shaking off bleeds, burns, seals and dazes. Attack with a vowblade.'),
  ('Oathsworn; everyone else a little, more against bosses', 'Клятвеник; усім іншим потроху, а проти босів більше', 'Oathsworn; everyone else a little, more against bosses'),
  ('Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades and vowblades. Crafted pieces roll quality and rarity, so they can beat the shop.', 'Мечі, сокири, кинджали, булави, древкова зброя, бойові палиці, кастети, шипасті рукавиці, ланцюгові леза й мечі клятви. Виготовлені речі мають випадкову якість і рідкісність, тож можуть бути кращими за крамничні.', 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades and vowblades. Crafted pieces roll quality and rarity, so they can beat the shop.'),
  ('Aldous Plainword', 'Олдос Прямослов', 'Aldous Plainword'),
  ('He sits on nothing, because there is one chair and it is for people who are tired. He says good morning as if he had thought it over.', 'Він стоїть, бо стілець тут один, і він для втомлених. «Доброго ранку» він каже так, ніби довго це обмірковував.', 'He sits on nothing, because there is one chair and it is for people who are tired. He says good morning as if he had thought it over.'),
  ('Vowblades; heavy armor, the blindfold', 'Мечі клятви; важка броня, пов''язка на очі', 'Vowblades; heavy armor, the blindfold'),
  ('+15, +4 a level', '+15, +4 за рівень', '+15, +4 a level'),
  ('The longer you keep your oath, the heavier you hit and the less you feel.', 'Що довше ви тримаєте клятву, то важче б''єте й то менше відчуваєте.', 'The longer you keep your oath, the heavier you hit and the less you feel.'),
  ('Every turn you keep your oath adds 1 Weight (max 10). A Weight is worth 3% damage with one seal, 4% with two, 5% with three and 6% with four, and 1% less damage taken. From 5 Weight you can say By My Word (level 10): for two turns every Weight counts double and nothing breaks your oath. Broken by accident, it costs you 2.5% of your max HP for each Weight and leaves you with 3 turns of Shame: 20% less damage, and no new oath.', 'Кожен хід, коли клятви дотримано, додає 1 Ваги (щонайбільше 10). Одиниця Ваги дає 3% шкоди з однією печаткою, 4% з двома, 5% з трьома й 6% з чотирма, а удари по вас слабшають на 1%. Від 5 Ваги можна дати Слово честі (рівень 10): два ходи Вага важить удвічі, і ніщо не порушить клятви. Порушена ненароком, вона коштує 2,5% вашого макс. здоров''я за кожну одиницю Ваги й лишає 3 ходи Ганьби: на 20% менше шкоди й жодної нової клятви.', 'Every turn you keep your oath adds 1 Weight (max 10). A Weight is worth 3% damage with one seal, 4% with two, 5% with three and 6% with four, and 1% less damage taken. From 5 Weight you can say By My Word (level 10): for two turns every Weight counts double and nothing breaks your oath. Broken by accident, it costs you 2.5% of your max HP for each Weight and leaves you with 3 turns of Shame: 20% less damage, and no new oath.'),
  ('Swear, let it grow heavy, break it over somebody, swear the next one.', 'Складіть клятву, дайте їй обважніти, зламайте об когось, складіть наступну.', 'Swear, let it grow heavy, break it over somebody, swear the next one.'),
  ('Your oaths grow like those of every Oathsworn: 1 Weight for each turn (max 10), and 3 to 6% damage for each. Yours are made to be broken. Break It (level 10, from 3 Weight) and a few more skills end the oath on purpose and throw all its Weight at the foe, harder with every seal: no pain, no Shame, and the next oath can be sworn at once. An oath that breaks by accident hurts you half as much, gives half the blow to the foe and shames you for 1 turn. A kept Weight does not soften the blows against you.', 'Ваші клятви важчають, як і в кожного Клятвеника: 1 Ваги за хід (щонайбільше 10), і від 3 до 6% шкоди за кожну одиницю. Але ваші створені, щоб їх порушувати. «Порушити клятву» (рівень 10, від 3 Ваги) та ще кілька вмінь обривають її навмисно й кидають усю Вагу на ворога, дужче з кожною печаткою: ні болю, ні Ганьби, і наступну можна скласти одразу. Порушена ненароком, клятва болить удвічі менше, половину удару дістає ворог, а Ганьба триває 1 хід. Ударів по вас ваша Вага не послаблює.', 'Your oaths grow like those of every Oathsworn: 1 Weight for each turn (max 10), and 3 to 6% damage for each. Yours are made to be broken. Break It (level 10, from 3 Weight) and a few more skills end the oath on purpose and throw all its Weight at the foe, harder with every seal: no pain, no Shame, and the next oath can be sworn at once. An oath that breaks by accident hurts you half as much, gives half the blow to the foe and shames you for 1 turn. A kept Weight does not soften the blows against you.'),
  ('Weight {0}/10', 'Вага {0}/10', 'Weight {0}/10'),
  ('Shame · {0}', 'Ганьба · {0}', 'Shame · {0}'),
  ('Broke an oath: deals 20% less damage and cannot swear another one yet', 'Порушена клятва: на 20% менше шкоди, і нової поки не скласти', 'Broke an oath: deals 20% less damage and cannot swear another one yet'),
  ('By my word · {0}', 'Слово честі · {0}', 'By my word · {0}'),
  ('Every Weight counts double, and nothing can break the oath', 'Уся Вага важить удвічі, і ніщо не порушить клятви', 'Every Weight counts double, and nothing can break the oath'),
  ('Oaths', 'Клятви', 'Oaths'),
  ('You swear an oath as the fight begins. Every turn you keep it makes you heavier; breaking it hurts.', 'На початку бою ви складаєте клятву. Кожен хід, коли її дотримано, додає вам Ваги; порушити її боляче.', 'You swear an oath as the fight begins. Every turn you keep it makes you heavier; breaking it hurts.'),
  ('You bring three oaths into a fight and stand under one at a time. The first is sworn before the first blow; swearing another takes no turn. Each says what you will not do: fall back, Defend, reach for your belt, let your health fall below half. Every turn you keep it adds 1 Weight (max 10), and each Weight is worth 3% damage with one seal, up to 6% with four; the harder an oath is to keep, the more seals it has. Break it by accident and the Weight falls on you: 2.5% of your max HP for each, and Shame for 3 turns (20% less damage, no new oath). The oath book on the Skills page counts the fights won with each oath: at 10, 50 and 200 it gets a star, worth 5% of its Weight.', 'Ви берете в бій три клятви, а діє щоразу одна. Першу складено до першого удару; скласти іншу можна без витрати ходу. Кожна каже, чого ви не робитимете: не відступите, не захищатиметеся, не потягнетеся до пояса, не дасте здоров''ю впасти нижче половини. Кожен хід, коли її дотримано, додає 1 Ваги (щонайбільше 10), і одиниця Ваги дає 3% шкоди з однією печаткою й до 6% з чотирма; що важче дотримати клятви, то більше на ній печаток. Порушите її ненароком, і Вага впаде на вас: 2,5% вашого макс. здоров''я за кожну одиницю та 3 ходи Ганьби (на 20% менше шкоди й жодної нової клятви). Книга клятв на сторінці «Уміння» рахує бої, виграні з кожною клятвою: на 10, 50 і 200 вона отримує зірку, що додає 5% до її Ваги.', 'You bring three oaths into a fight and stand under one at a time. The first is sworn before the first blow; swearing another takes no turn. Each says what you will not do: fall back, Defend, reach for your belt, let your health fall below half. Every turn you keep it adds 1 Weight (max 10), and each Weight is worth 3% damage with one seal, up to 6% with four; the harder an oath is to keep, the more seals it has. Break it by accident and the Weight falls on you: 2.5% of your max HP for each, and Shame for 3 turns (20% less damage, no new oath). The oath book on the Skills page counts the fights won with each oath: at 10, 50 and 200 it gets a star, worth 5% of its Weight.'),
  ('the Oathsworn trainer', 'наставника Клятвеників', 'the Oathsworn trainer'),
  ('{0}: star {1} of 3 in your oath book.', '{0}: зірка {1} з 3 у вашій книзі клятв.', '{0}: star {1} of 3 in your oath book.'),
  ('The Oathsworn', 'Клятвеник', 'The Oathsworn'),
  ('An eleventh class: the Oathsworn. It fights with Resolve and a two-handed vowblade, in heavy armor. Its trainer, Aldous Plainword, waits in the Class Masters district, and in every city that has class trainers.', 'Одинадцятий клас: Клятвеник. Він б''ється Рішучістю й дворучним мечем клятви, у важкій броні. Його наставник, Олдос Прямослов, чекає у кварталі майстрів класів і в кожному місті, де є наставники.', 'An eleventh class: the Oathsworn. It fights with Resolve and a two-handed vowblade, in heavy armor. Its trainer, Aldous Plainword, waits in the Class Masters district, and in every city that has class trainers.'),
  ('Oaths: you swear one before the first blow. I will not take one step back. Not a drop until it is over. It will be over before this candle is. Nineteen of them, and you bring three into a fight.', 'Клятви: одну ви складаєте ще до першого удару. Я не зроблю ні кроку назад. Ні краплі, доки це не скінчиться. Усе скінчиться раніше, ніж ця свічка. Їх дев''ятнадцять, і три ви берете в бій.', 'Oaths: you swear one before the first blow. I will not take one step back. Not a drop until it is over. It will be over before this candle is. Nineteen of them, and you bring three into a fight.'),
  ('Weight: every turn you keep your oath makes you hit harder. Harder promises carry more seals, and with four seals each turn is worth twice as much. Break your word by accident and all of it falls on you, followed by three turns of Shame.', 'Вага: кожен хід, коли клятви дотримано, робить ваші удари сильнішими. Що важча обіцянка, то більше на ній печаток, а з чотирма печатками хід важить удвічі більше. Порушите слово ненароком, і вся Вага впаде на вас, а слідом прийдуть три ходи Ганьби.', 'Weight: every turn you keep your oath makes you hit harder. Harder promises carry more seals, and with four seals each turn is worth twice as much. Break your word by accident and all of it falls on you, followed by three turns of Shame.'),
  ('The Vowkeeper keeps the oath. The heavier it is, the less they feel. By My Word doubles the Weight for two turns, and nothing in the world can break the oath while it lasts.', 'Словодержець тримає клятву. Що вона важча, то менше він відчуває. Слово честі подвоює Вагу на два ходи, і доки воно діє, ніщо у світі не порушить клятви.', 'The Vowkeeper keeps the oath. The heavier it is, the less they feel. By My Word doubles the Weight for two turns, and nothing in the world can break the oath while it lasts.'),
  ('The Forsworn breaks it on purpose. Break It throws all the Weight at the foe, with no pain and no Shame, and the next oath can be sworn in the same turn.', 'Зречений порушує її навмисно. «Порушити клятву» кидає всю Вагу на ворога, без болю й без Ганьби, а наступну клятву можна скласти того ж ходу.', 'The Forsworn breaks it on purpose. Break It throws all the Weight at the foe, with no pain and no Shame, and the next oath can be sworn in the same turn.'),
  ('Forbidden moves: a Judge can tell the foe not to use its special moves. It may do it all the same. It will regret it.', 'Заборонені прийоми: Суддя може заборонити ворогові особливі прийоми. Той може й не послухатися. І пошкодує.', 'Forbidden moves: a Judge can tell the foe not to use its special moves. It may do it all the same. It will regret it.'),
  ('The oath book on the Skills page keeps your three oaths in order and counts the fights won with each. Ten great oaths wait behind the keystones of the subclass trees, one for each specialization.', 'Книга клятв на сторінці «Уміння» тримає ваші три клятви по порядку й рахує бої, виграні з кожною. Десять великих клятв чекають за ключовими каменями дерев підкласів, по одній на спеціалізацію.', 'The oath book on the Skills page keeps your three oaths in order and counts the fights won with each. Ten great oaths wait behind the keystones of the subclass trees, one for each specialization.'),
  ('In a fight your oath lies in front of you on a sheet of paper, with its seals. A cracked seal on a button means that pressing it breaks the oath.', 'У бою ваша клятва лежить перед вами на аркуші паперу, з печатками. Тріснута печатка на кнопці означає, що натиснути її означає порушити клятву.', 'In a fight your oath lies in front of you on a sheet of paper, with its seals. A cracked seal on a button means that pressing it breaks the oath.'),
  ('Ten specializations: Judge, Pilgrim, Silentiary, Martyr and Gatewarden; Perjurer, Turncoat, Avenger, Renegade and Blackguard. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.', 'Десять спеціалізацій: Суддя, Прочанин, Мовчальник, Мученик і Брамник; Лжесвідок, Перекинчик, Месник, Відступник і Чорний лицар. У кожної свої вміння, крона й листя на двох нових деревах підкласів зі 192 вузлами.', 'Ten specializations: Judge, Pilgrim, Silentiary, Martyr and Gatewarden; Perjurer, Turncoat, Avenger, Renegade and Blackguard. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.'),
  ('Oaths work in the ring, in party fights and in battles for a land too, and your rival can read yours. Auto-Battle keeps its word.', 'Клятви діють і на арені, і в боях загоном, і в битвах за землю, а суперник бачить вашу. Автобій слово тримає.', 'Oaths work in the ring, in party fights and in battles for a land too, and your rival can read yours. Auto-Battle keeps its word.'),
  ('New gear: vowblades and blindfolds in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve vowblades with a name of their own wait in the wild.', 'Нове спорядження: мечі клятви й пов''язки на очі всіх десяти ступенів, у Зброяра, Бронника й Майстерні ближнього бою. Дванадцять мечів із власними іменами чекають у диких землях.', 'New gear: vowblades and blindfolds in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve vowblades with a name of their own wait in the wild.'),
  ('Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about oaths in the guide.', 'Також нове: три відповіді, супутник для найму в таверні з власним деревом, уроки в наставника й розділ про клятви в посібнику.', 'Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about oaths in the guide.'),
  ('The Oathsworn''s crest on the Thornweb is open. Its portraits are still being painted.', 'Герб Клятвеника на Терновій Мережі відкрито. Його портрети ще малюють.', 'The Oathsworn''s crest on the Thornweb is open. Its portraits are still being painted.'),
  ('+{0} on the oath you are under', '+{0} на клятву, що діє', '+{0} on the oath you are under'),
  ('swears your next oath with {0} Weight on it, or adds {1} to the one you are under', 'складає вашу наступну клятву одразу з {0} Ваги або додає {1} до тієї, що діє', 'swears your next oath with {0} Weight on it, or adds {1} to the one you are under'),
  ('+{0} of attack for each', '+{0} атаки за кожну одиницю', '+{0} of attack for each'),
  ('Breaks', 'Порушує', 'Breaks'),
  ('your oath, on purpose: {0} of attack for each Weight, and a tenth more for every seal after the first', 'вашу клятву, навмисно: {0} атаки за кожну одиницю Ваги й ще на десяту частину більше за кожну печатку після першої', 'your oath, on purpose: {0} of attack for each Weight, and a tenth more for every seal after the first'),
  ('your oath, on purpose: +{0} of attack for each Weight, and a tenth more for every seal after the first', 'вашу клятву, навмисно: +{0} атаки за кожну одиницю Ваги й ще на десяту частину більше за кожну печатку після першої', 'your oath, on purpose: +{0} of attack for each Weight, and a tenth more for every seal after the first'),
  ('sheds your Shame, and every broken oath can be sworn again', 'знімає Ганьбу, і кожну порушену клятву можна скласти знову', 'sheds your Shame, and every broken oath can be sworn again'),
  ('Forbids', 'Забороняє', 'Forbids'),
  ('special moves for {0} turns: each one the foe makes all the same costs it {1} of your attack', 'особливі прийоми, ходів: {0}. Кожен, що його ворог усе ж зробить, коштує йому {1} вашої атаки', 'special moves for {0} turns: each one the foe makes all the same costs it {1} of your attack'),
  ('cannot be broken for {0} turns, and its Weight counts double', 'не порушиться стільки ходів: {0}, а Вага важить удвічі', 'cannot be broken for {0} turns, and its Weight counts double'),
  ('Vowblades', 'Мечі клятви', 'Vowblades'),
  ('Swears an oath before the first blow and grows heavier with every turn it is kept. Resolve and a vowblade; keep your word until nothing moves you, or break it over somebody.', 'Складає клятву ще до першого удару й важчає з кожним ходом, коли її дотримано. Рішучість і меч клятви; тримайте слово, доки вас ніщо не зрушить, або зламайте його об когось.', 'Swears an oath before the first blow and grows heavier with every turn it is kept. Resolve and a vowblade; keep your word until nothing moves you, or break it over somebody.'),
  ('Each point: +1.5 attack with swords, axes, maces, hammers and polearms (half of that with a vowblade), +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.', 'Кожне очко: +1,5 атаки мечами, сокирами, булавами, молотами й древковою зброєю (з мечем клятви вдвічі менше), +0,1% пробиття броні та +0,1% блоку зі щитом у руці. Кожні 4 очки: +1 броні. Кожні 5 очок: +1 місце в сумці.', 'Each point: +1.5 attack with swords, axes, maces, hammers and polearms (half of that with a vowblade), +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.'),
  ('Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often. With a vowblade in hand it is your attack too: +1.5 a point.', 'Підвищує ваш опір шкоді від вогню, морозу, блискавки, темряви й чарів, а також стійкість: кровотечі, опіки, отрута й реви діють на вас слабше, а печаті й запаморочення ви скидаєте частіше. З мечем клятви в руках це ще й ваша атака: +1,5 за очко.', 'Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often. With a vowblade in hand it is your attack too: +1.5 a point.'),
  ('every Weight adds {0} more damage', 'кожна одиниця Ваги додає на {0} більше шкоди', 'every Weight adds {0} more damage'),
  ('your first oath starts with {0} Weight', 'перша клятва починається з {0} Ваги', 'your first oath starts with {0} Weight'),
  ('you can be under two oaths at once: their seals add up, and what breaks one breaks both', 'можуть діяти дві клятви водночас: їхні печатки додаються, а що порушує одну, порушує обидві', 'you can be under two oaths at once: their seals add up, and what breaks one breaks both'),
  ('every Weight takes {0} more off the blows against you', 'кожна одиниця Ваги послаблює удари по вас ще на {0}', 'every Weight takes {0} more off the blows against you'),
  ('every turn you keep your oath heals {0} of your max HP', 'кожен хід, коли клятви дотримано, повертає {0} вашого макс. здоров''я', 'every turn you keep your oath heals {0} of your max HP'),
  ('an oath you break hits {0} harder', 'порушена вами клятва б''є на {0} сильніше', 'an oath you break hits {0} harder'),
  ('after you break an oath on purpose, {0} Weight stays for the next one', 'після навмисного порушення {0} Ваги лишається для наступної клятви', 'after you break an oath on purpose, {0} Weight stays for the next one'),
  ('an oath you break on purpose gives a shield of {0} of your max HP for each Weight', 'навмисне порушення дає щит у {0} вашого макс. здоров''я за кожну одиницю Ваги', 'an oath you break on purpose gives a shield of {0} of your max HP for each Weight'),
  ('an oath broken by accident hurts you {0} less', 'клятва, порушена ненароком, шкодить вам на {0} менше', 'an oath broken by accident hurts you {0} less'),
  ('your forbidden moves cost the foe {0} more', 'заборонені вами прийоми коштують ворогові на {0} більше', 'your forbidden moves cost the foe {0} more'),
  ('{0} breaks an oath, {1}. It costs them {2} HP.', '{0} порушує клятву, {1}. Це коштує {2} ОЗ.', '{0} breaks an oath, {1}. It costs them {2} HP.'),
  ('{0} is forbidden every skill for {1} turns.', '{0}: усі вміння заборонено, ходів: {1}.', '{0} is forbidden every skill for {1} turns.'),
  ('{0} needs an oath with 3 Weight on it', '{0}: потрібна клятва, на якій є 3 Ваги', '{0} needs an oath with 3 Weight on it'),
  ('{0} needs an oath with 5 Weight on it', '{0}: потрібна клятва, на якій є 5 Ваги', '{0} needs an oath with 5 Weight on it'),
  ('{0} says it again, slower: every Weight counts double, and nothing can break the oath for two turns.', '{0} каже це ще раз, повільніше: два ходи Вага важить удвічі, і ніщо не порушить клятви.', '{0} says it again, slower: every Weight counts double, and nothing can break the oath for two turns.'),
  ('{0} swears an oath, {1}: "{2}"', '{0} складає клятву, {1}: «{2}»', '{0} swears an oath, {1}: "{2}"'),
  ('{0} was told not to:', '{0} порушує заборону:', '{0} was told not to:'),
  ('Half of it falls on the foe', 'Половина падає на ворога', 'Half of it falls on the foe'),
  ('Half of the oath of {0} hits', 'Половина клятви, яку порушує {0}, б''є', 'Half of the oath of {0} hits'),
  ('It took too long.', 'Це тривало надто довго.', 'It took too long.'),
  ('It was told not to', 'Йому ж заборонили', 'It was told not to'),
  ('Two skills in a row.', 'Два вміння поспіль.', 'Two skills in a row.'),
  ('You covered yourself.', 'Ви захищалися.', 'You covered yourself.'),
  ('You did the same thing twice.', 'Ви двічі зробили те саме.', 'You did the same thing twice.'),
  ('You fell back.', 'Ви відступили.', 'You fell back.'),
  ('You have lost too much blood.', 'Ви втратили забагато крові.', 'You have lost too much blood.'),
  ('You healed.', 'Ви зцілилися.', 'You healed.'),
  ('You raised a shield.', 'Ви здійняли щит.', 'You raised a shield.'),
  ('You reached for your belt.', 'Ви потяглися до пояса.', 'You reached for your belt.'),
  ('You waited.', 'Ви чекали.', 'You waited.'),
  ('Your oath {0} has {1} of 3 stars in the oath book now.', 'Клятва «{0}» тепер має {1} з 3 зірок у книзі клятв.', 'Your oath {0} has {1} of 3 stars in the oath book now.'),
  ('Your oath goes with the blow: {0} Weight.', 'Ваша клятва летить разом з ударом: {0} Ваги.', 'Your oath goes with the blow: {0} Weight.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (12)
with t(k, uk, src) as (values
  ('e_oath_broken', 'Цю клятву ви в цьому бою вже порушили. Спершу складіть іншу', 'You broke this oath in this fight. Swear another one first'),
  ('e_oath_none', 'Цієї клятви ви з собою не взяли', 'You did not bring this oath'),
  ('e_oath_on', 'Ця клятва вже діє', 'You are under this oath already'),
  ('e_oath_one', 'Одна клятва вже діє', 'You are under an oath already'),
  ('e_oath_shame', 'Вам ще ніхто не вірить, ходів: {0}', 'Nobody believes you yet: {0} turns'),
  ('e_oath_unknown', 'Ви ще не знаєте цієї клятви', 'You do not know this oath yet'),
  ('e_oaths_three', 'Три клятви, не більше', 'Three oaths, and no more'),
  ('l_forbidden', '{0}: особливі прийоми заборонено, ходів: {1}.', '{0} is forbidden every special move for {1} turns.'),
  ('l_oath_broken', '{0} Вашу клятву порушено: {1}. Це коштує вам {2} ОЗ.', '{0} Your oath is broken: {1}. It costs you {2} HP.'),
  ('l_oath_mends', 'Ваше слово тримає вас на ногах (+{0} ОЗ).', 'Your word holds you up (+{0} HP).'),
  ('l_oath_sworn', 'Ви складаєте клятву, {0}: «{1}»', 'You swear an oath, {0}: "{1}"'),
  ('l_oath_word', 'Слово честі: цього й наступного ходу Вага важить удвічі, і ніщо не порушить вашої клятви.', 'By your word: every Weight counts double, and nothing can break your oath this turn and the next.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (426)
with t(k, uk, src) as (values
  ('First Word', 'Перше слово', 'First Word'),
  ('You say it with the flat of the blade. It is understood. 150% damage. +1 Weight while an oath is on you.', 'Ви кажете його пласким боком клинка. Вас розуміють. 150% шкоди. +1 Ваги, якщо діє клятва.', 'You say it with the flat of the blade. It is understood. 150% damage. +1 Weight while an oath is on you.'),
  ('No Means No', 'Ні означає ні', 'No Means No'),
  ('You said it politely the first time. 130% damage. The foe hits 20% softer for 2 turns.', 'Першого разу ви сказали це ввічливо. 130% шкоди. Ворог б''є на 20% слабше протягом 2 ходів.', 'You said it politely the first time. 130% damage. The foe hits 20% softer for 2 turns.'),
  ('Your Bit of Ground', 'Ваш клаптик землі', 'Your Bit of Ground'),
  ('The ground is the same everywhere. This bit is yours. You gain a shield of 18% of max HP. +1 Weight while an oath is on you.', 'Земля всюди однакова. Цей клаптик ваш. Ви отримуєте щит у 18% макс. ОЗ. +1 Ваги, якщо діє клятва.', 'The ground is the same everywhere. This bit is yours. You gain a shield of 18% of max HP. +1 Weight while an oath is on you.'),
  ('Heavy Words', 'Важкі слова', 'Heavy Words'),
  ('They fall slowly. They do land. 140% damage. +14% for each Weight you carry.', 'Падають вони повільно. Але падають. 140% шкоди. +14% за кожну одиницю Ваги.', 'They fall slowly. They do land. 140% damage. +14% for each Weight you carry.'),
  ('Look Me in the Eye', 'Дивіться мені в очі', 'Look Me in the Eye'),
  ('It is hard to look away from somebody who means it. 150% arcane damage. For 3 turns every special move of the foe costs it 80% of your attack.', 'Важко відвести погляд від того, хто каже всерйоз. 150% шкоди таємною магією. Протягом 3 ходів кожен особливий прийом ворога коштує йому 80% вашої атаки.', 'It is hard to look away from somebody who means it. 150% arcane damage. For 3 turns every special move of the foe costs it 80% of your attack.'),
  ('Bell Without a Tongue', 'Дзвін без язика', 'Bell Without a Tongue'),
  ('Nobody hears it. Everybody turns around. 220% damage. The foe misses its next attack.', 'Його ніхто не чує. Усі обертаються. 220% шкоди. Ворог пропускає наступну атаку.', 'Nobody hears it. Everybody turns around. 220% damage. The foe misses its next attack.'),
  ('Clear Conscience', 'Чисте сумління', 'Clear Conscience'),
  ('You sleep well. It shows. You heal 24% of max HP. It sheds your bleeding, burning and poison. +1 Weight while an oath is on you.', 'Ви добре спите. Це помітно. Ви відновлюєте 24% макс. ОЗ. Знімає з вас кровотечу, горіння й отруту. +1 Ваги, якщо діє клятва.', 'You sleep well. It shows. You heal 24% of max HP. It sheds your bleeding, burning and poison. +1 Weight while an oath is on you.'),
  ('Said Three Times', 'Сказано тричі', 'Said Three Times'),
  ('The third time is for you. 3 hits of 95%. +1 Weight while an oath is on you.', 'Третій раз це вже для вас. 3 удари по 95%. +1 Ваги, якщо діє клятва.', 'The third time is for you. 3 hits of 95%. +1 Weight while an oath is on you.'),
  ('Here and No Further', 'Досі й не далі', 'Here and No Further'),
  ('There is no line. They stop at it. 220% damage. The foe hits 25% softer for 3 turns. You gain a shield of 15% of max HP.', 'Лінії немає. Вони спиняються на ній. 220% шкоди. Ворог б''є на 25% слабше протягом 3 ходів. Ви отримуєте щит у 15% макс. ОЗ.', 'There is no line. They stop at it. 220% damage. The foe hits 25% softer for 3 turns. You gain a shield of 15% of max HP.'),
  ('The Last Promise', 'Остання обіцянка', 'The Last Promise'),
  ('You kept it for the end. You keep everything. 250% damage. +22% for each Weight you carry.', 'Ви берегли її на кінець. Ви все бережете. 250% шкоди. +22% за кожну одиницю Ваги.', 'You kept it for the end. You keep everything. 250% damage. +22% for each Weight you carry.'),
  ('Long Patience', 'Довге терпіння', 'Long Patience'),
  ('You can wait. There is a chair, and you are not using it. You get +10% to every resistance for 3 turns. +3 Weight while an oath is on you.', 'Ви вмієте чекати. Є стілець, але ви на нього не сідаєте. Ви отримуєте +10% до кожного опору протягом 3 ходів. +3 Ваги, якщо діє клятва.', 'You can wait. There is a chair, and you are not using it. You get +10% to every resistance for 3 turns. +3 Weight while an oath is on you.'),
  ('Held to It', 'Слово тримає', 'Held to It'),
  ('It is not the sword they lean away from. 150% damage. +10% for each Weight you carry.', 'Відхиляються вони не від меча. 150% шкоди. +10% за кожну одиницю Ваги.', 'It is not the sword they lean away from. 150% damage. +10% for each Weight you carry.'),
  ('Unmoved', 'Нерушно', 'Unmoved'),
  ('They push. It is good exercise for them. You heal 8% of max HP. You gain a shield of 16% of max HP.', 'Вони штовхають. Їм це на користь. Ви відновлюєте 8% макс. ОЗ. Ви отримуєте щит у 16% макс. ОЗ.', 'They push. It is good exercise for them. You heal 8% of max HP. You gain a shield of 16% of max HP.'),
  ('A Reminder', 'Нагадування', 'A Reminder'),
  ('You do not raise your voice. You raise the other thing. 180% damage. The foe takes 12% more damage for 3 turns.', 'Голосу ви не підвищуєте. Ви підносите дещо інше. 180% шкоди. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'You do not raise your voice. You raise the other thing. 180% damage. The foe takes 12% more damage for 3 turns.'),
  ('Fingers Crossed', 'Схрещені пальці', 'Fingers Crossed'),
  ('Behind your back. It counts. You get +10% critical hit chance for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 'За спиною. Це рахується. Ви отримуєте +10% до шансу критичного удару протягом 3 ходів. Ви одразу складаєте наступну клятву зі свого списку, і на ній уже 2 Ваги. Якщо клятва вже діє, Вагу отримує вона.', 'Behind your back. It counts. You get +10% critical hit chance for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.'),
  ('Under the Table', 'Попід столом', 'Under the Table'),
  ('You were still shaking hands. 160% damage. The foe hits 15% softer for 2 turns.', 'Ви ще тиснули одне одному руки. 160% шкоди. Ворог б''є на 15% слабше протягом 2 ходів.', 'You were still shaking hands. 160% damage. The foe hits 15% softer for 2 turns.'),
  ('Technically', 'Формально', 'Technically'),
  ('You never said which door. 130% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +40% for each Weight, and all of it is spent.', 'Ви не казали, які саме двері. 130% шкоди темрявою. Навмисно порушує вашу клятву, без болю й без Ганьби: +40% за кожну одиницю Ваги, і вся вона витрачається.', 'You never said which door. 130% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +40% for each Weight, and all of it is spent.'),
  ('Nobody Is Perfect', 'Усі ми люди', 'Nobody Is Perfect'),
  ('You forgive yourself. It takes a moment. You heal 16% of max HP. Ends your Shame, and every oath you broke in this fight can be sworn again.', 'Ви собі пробачаєте. Це забирає мить. Ви відновлюєте 16% макс. ОЗ. Знімає з вас Ганьбу, і кожну порушену в цьому бою клятву можна скласти знову.', 'You forgive yourself. It takes a moment. You heal 16% of max HP. Ends your Shame, and every oath you broke in this fight can be sworn again.'),
  ('Order in the Room', 'Тиша в залі', 'Order in the Room'),
  ('You have not even lifted the hammer. 140% arcane damage. For 3 turns every special move of the foe costs it 120% of your attack.', 'Ви ще й молотка не підняли. 140% шкоди таємною магією. Протягом 3 ходів кожен особливий прийом ворога коштує йому 120% вашої атаки.', 'You have not even lifted the hammer. 140% arcane damage. For 3 turns every special move of the foe costs it 120% of your attack.'),
  ('Exhibit One', 'Речовий доказ', 'Exhibit One'),
  ('It still has its teeth in. 180% damage. The foe takes 15% more damage for 3 turns.', 'У ньому ще стирчать зуби. 180% шкоди. Ворог зазнає на 15% більше шкоди протягом 3 ходів.', 'It still has its teeth in. 180% damage. The foe takes 15% more damage for 3 turns.'),
  ('Overruled', 'Відхилено', 'Overruled'),
  ('Whatever it was about to say. 180% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.', 'Хай що воно там збиралося сказати. 180% шкоди таємною магією. Ворог б''є на 20% слабше протягом 2 ходів. Ворог не може вдаватися до особливих прийомів протягом 2 ходів.', 'Whatever it was about to say. 180% arcane damage. The foe hits 20% softer for 2 turns. The foe cannot use special moves for 2 turns.'),
  ('The Sentence', 'Остаточне рішення', 'The Sentence'),
  ('It is short. Most of them are. 220% damage. 340% on a foe under 35% HP. +12% for each Weight you carry.', 'Воно коротке. Вони майже всі короткі. 220% шкоди. 340% по ворогові, у якого менш ніж 35% ОЗ. +12% за кожну одиницю Ваги.', 'It is short. Most of them are. 220% damage. 340% on a foe under 35% HP. +12% for each Weight you carry.'),
  ('Good Boots', 'Добрі чоботи', 'Good Boots'),
  ('You have had them for nine years. Nine years, four soles. You heal 10% of max HP. You hit 15% harder for 3 turns. +1 Weight while an oath is on you.', 'Вони у вас дев''ять років. Дев''ять років, четверо підошов. Ви відновлюєте 10% макс. ОЗ. Ви б''єте на 15% сильніше протягом 3 ходів. +1 Ваги, якщо діє клятва.', 'You have had them for nine years. Nine years, four soles. You heal 10% of max HP. You hit 15% harder for 3 turns. +1 Weight while an oath is on you.'),
  ('Walking Stick', 'Дорожній ціпок', 'Walking Stick'),
  ('It is also for dogs. 170% damage. You drain 30% of the damage as HP.', 'Від собак теж помічний. 170% шкоди. Ви поглинаєте 30% шкоди як ОЗ.', 'It is also for dogs. 170% damage. You drain 30% of the damage as HP.'),
  ('Shared Loaf', 'Хліб навпіл', 'Shared Loaf'),
  ('You break it badly. They get the big half. You and your party heal 20% of max HP. You and your party recover 5% of mana.', 'Ділите ви невдало. Їм дістається більша половина. Ви й ваш загін відновлюєте 20% макс. ОЗ. Ви й ваш загін відновлюєте 5% мани.', 'You break it badly. They get the big half. You and your party heal 20% of max HP. You and your party recover 5% of mana.'),
  ('The Road Goes On', 'Дорога триває', 'The Road Goes On'),
  ('You do not stop for this. You barely slow down. 230% arcane damage. +12% for each Weight you carry. You heal 16% of max HP.', 'Ви через це не спиняєтеся. Ледве збавляєте крок. 230% шкоди таємною магією. +12% за кожну одиницю Ваги. Ви відновлюєте 16% макс. ОЗ.', 'You do not stop for this. You barely slow down. 230% arcane damage. +12% for each Weight you carry. You heal 16% of max HP.'),
  ('Finger to the Lips', 'Палець до губ', 'Finger to the Lips'),
  ('It works on birds, too. 140% arcane damage. The foe misses its next attack.', 'На птахів теж діє. 140% шкоди таємною магією. Ворог пропускає наступну атаку.', 'It works on birds, too. 140% arcane damage. The foe misses its next attack.'),
  ('Unsaid', 'Недомовлене', 'Unsaid'),
  ('They are still waiting for the end of the sentence. You hit 20% harder for 3 turns. +2 Weight while an oath is on you.', 'Там досі чекають на кінець речення. Ви б''єте на 20% сильніше протягом 3 ходів. +2 Ваги, якщо діє клятва.', 'They are still waiting for the end of the sentence. You hit 20% harder for 3 turns. +2 Weight while an oath is on you.'),
  ('Empty Chapel', 'Порожня каплиця', 'Empty Chapel'),
  ('You can hear the dust. 200% arcane damage. The foe hits 20% softer for 3 turns.', 'Чути, як сідає порох. 200% шкоди таємною магією. Ворог б''є на 20% слабше протягом 3 ходів.', 'You can hear the dust. 200% arcane damage. The foe hits 20% softer for 3 turns.'),
  ('Eleven Years', 'Одинадцять років', 'Eleven Years'),
  ('One word. You had been saving it. 260% arcane damage. +26% for each Weight you carry.', 'Одне слово. Ви його берегли. 260% шкоди таємною магією. +26% за кожну одиницю Ваги.', 'One word. You had been saving it. 260% arcane damage. +26% for each Weight you carry.'),
  ('Over Here', 'Сюди', 'Over Here'),
  ('You tap your chest twice. You get +15% to every resistance for 3 turns. Until your next turn you answer every blow that lands on you for 60% of your attack. +1 Weight while an oath is on you.', 'Ви двічі плескаєте себе по грудях. Ви отримуєте +15% до кожного опору протягом 3 ходів. До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на 60% вашої атаки. +1 Ваги, якщо діє клятва.', 'You tap your chest twice. You get +15% to every resistance for 3 turns. Until your next turn you answer every blow that lands on you for 60% of your attack. +1 Weight while an oath is on you.'),
  ('Old Wound', 'Стара рана', 'Old Wound'),
  ('It hurts. That is how you know where it is. 220% damage. It costs you 6% of your max HP. +1 Weight while an oath is on you.', 'Болить. Так ви й знаєте, де вона. 220% шкоди. Це коштує вам 6% макс. ОЗ. +1 Ваги, якщо діє клятва.', 'It hurts. That is how you know where it is. 220% damage. It costs you 6% of your max HP. +1 Weight while an oath is on you.'),
  ('Red Thread', 'Червона нитка', 'Red Thread'),
  ('You pull. It is tied to both of you. 170% damage. The foe hits 15% softer for 2 turns. You drain 50% of the damage as HP.', 'Ви тягнете. Вона прив''язана до обох. 170% шкоди. Ворог б''є на 15% слабше протягом 2 ходів. Ви поглинаєте 50% шкоди як ОЗ.', 'You pull. It is tied to both of you. 170% damage. The foe hits 15% softer for 2 turns. You drain 50% of the damage as HP.'),
  ('All of It', 'Усе без решти', 'All of It'),
  ('You were not going to need it afterwards. 300% fire damage. +20% for each Weight you carry. It costs you 12% of your max HP.', 'Потім воно вам і не знадобилося б. 300% шкоди вогнем. +20% за кожну одиницю Ваги. Це коштує вам 12% макс. ОЗ.', 'You were not going to need it afterwards. 300% fire damage. +20% for each Weight you carry. It costs you 12% of your max HP.'),
  ('Closed', 'Зачинено', 'Closed'),
  ('There is a sign. You are the sign. You defend this turn. You gain a shield of 20% of max HP. +1 Weight while an oath is on you.', 'Є табличка. Табличка це ви. Цього ходу ви захищаєтеся. Ви отримуєте щит у 20% макс. ОЗ. +1 Ваги, якщо діє клятва.', 'There is a sign. You are the sign. You defend this turn. You gain a shield of 20% of max HP. +1 Weight while an oath is on you.'),
  ('Door in the Face', 'Дверима по носі', 'Door in the Face'),
  ('You closed it quickly. That was the whole trick. 180% damage. The foe misses its next attack.', 'Ви швидко зачинили. У цьому вся хитрість. 180% шкоди. Ворог пропускає наступну атаку.', 'You closed it quickly. That was the whole trick. 180% damage. The foe misses its next attack.'),
  ('Who Goes There', 'Хто йде', 'Who Goes There'),
  ('You know who. You like to ask. 150% damage. The foe takes 10% more damage for 3 turns. You gain a shield of 14% of max HP.', 'Ви знаєте хто. Вам подобається питати. 150% шкоди. Ворог зазнає на 10% більше шкоди протягом 3 ходів. Ви отримуєте щит у 14% макс. ОЗ.', 'You know who. You like to ask. 150% damage. The foe takes 10% more damage for 3 turns. You gain a shield of 14% of max HP.'),
  ('Not Tonight', 'Не сьогодні', 'Not Tonight'),
  ('You have said it to kings. 230% damage. +14% for each Weight you carry. You gain a shield of 25% of max HP.', 'Ви казали це й королям. 230% шкоди. +14% за кожну одиницю Ваги. Ви отримуєте щит у 25% макс. ОЗ.', 'You have said it to kings. 230% damage. +14% for each Weight you carry. You gain a shield of 25% of max HP.'),
  ('Hand on the Book', 'Рука на книзі', 'Hand on the Book'),
  ('It is a cookbook. Nobody looked. You get +12% critical hit chance for 3 turns. You swear the next oath of your list at once, with 3 Weight on it. If an oath is on you already, it gains the Weight.', 'Це куховарська книга. Ніхто не глянув. Ви отримуєте +12% до шансу критичного удару протягом 3 ходів. Ви одразу складаєте наступну клятву зі свого списку, і на ній уже 3 Ваги. Якщо клятва вже діє, Вагу отримує вона.', 'It is a cookbook. Nobody looked. You get +12% critical hit chance for 3 turns. You swear the next oath of your list at once, with 3 Weight on it. If an oath is on you already, it gains the Weight.'),
  ('Home All Night', 'Увесь вечір удома', 'Home All Night'),
  ('Your neighbour will confirm it. Your neighbour is also you. 190% shadow damage. The foe takes 12% more damage for 3 turns.', 'Сусід підтвердить. Сусід це теж ви. 190% шкоди темрявою. Ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'Your neighbour will confirm it. Your neighbour is also you. 190% shadow damage. The foe takes 12% more damage for 3 turns.'),
  ('Cross-Examination', 'Перехресний допит', 'Cross-Examination'),
  ('You ask the same thing four times and write down the difference. 4 hits of 60% arcane.', 'Ви питаєте те саме чотири рази й записуєте різницю. 4 удари по 60% таємною магією.', 'You ask the same thing four times and write down the difference. 4 hits of 60% arcane.'),
  ('Every Word of It', 'До останнього слова', 'Every Word of It'),
  ('You even cried a little. 200% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. Always a critical hit.', 'Ви навіть трохи поплакали. 200% шкоди темрявою. Навмисно порушує вашу клятву, без болю й без Ганьби: +45% за кожну одиницю Ваги, і вся вона витрачається. Завжди критичний удар.', 'You even cried a little. 200% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. Always a critical hit.'),
  ('Coat Inside Out', 'Кожух навиворіт', 'Coat Inside Out'),
  ('Red outside, green inside. You do not ask who wears green. You gain a shield of 18% of max HP. You get +12% to every resistance for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.', 'Зверху червоний, зсередини зелений. Хто носить зелене, ви не питаєте. Ви отримуєте щит у 18% макс. ОЗ. Ви отримуєте +12% до кожного опору протягом 3 ходів. Знімає з вас Ганьбу, і кожну порушену в цьому бою клятву можна скласти знову.', 'Red outside, green inside. You do not ask who wears green. You gain a shield of 18% of max HP. You get +12% to every resistance for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.'),
  ('Nothing Personal', 'Нічого особистого', 'Nothing Personal'),
  ('It never is. That is what they mind. 190% damage. The foe hits 15% softer for 3 turns.', 'Воно завжди так. Це їх і ображає. 190% шкоди. Ворог б''є на 15% слабше протягом 3 ходів.', 'It never is. That is what they mind. 190% damage. The foe hits 15% softer for 3 turns.'),
  ('Between Two Chairs', 'Між двох стільців', 'Between Two Chairs'),
  ('You are comfortable there. 2 hits of 90%. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 'Вам там зручно. 2 удари по 90%. Ви одразу складаєте наступну клятву зі свого списку, і на ній уже 2 Ваги. Якщо клятва вже діє, Вагу отримує вона.', 'You are comfortable there. 2 hits of 90%. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.'),
  ('From the Inside', 'Зсередини', 'From the Inside'),
  ('They had such a good gate. 190% shadow damage. Ignores resistances. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent.', 'У них була така добра брама. 190% шкоди темрявою. Ігнорує опори. Навмисно порушує вашу клятву, без болю й без Ганьби: +45% за кожну одиницю Ваги, і вся вона витрачається.', 'They had such a good gate. 190% shadow damage. Ignores resistances. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent.'),
  ('The List', 'Список', 'The List'),
  ('It is short. It was longer. 180% damage. The foe takes 15% more damage for 3 turns.', 'Він короткий. Був довший. 180% шкоди. Ворог зазнає на 15% більше шкоди протягом 3 ходів.', 'It is short. It was longer. 180% damage. The foe takes 15% more damage for 3 turns.'),
  ('You Remember Me', 'Ви мене пам''ятаєте', 'You Remember Me'),
  ('It does not. It will. 170% damage. You drain 40% of the damage as HP.', 'Воно не пам''ятає. Запам''ятає. 170% шкоди. Ви поглинаєте 40% шкоди як ОЗ.', 'It does not. It will. 170% damage. You drain 40% of the damage as HP.'),
  ('The Ninth Winter', 'Дев''ята зима', 'The Ninth Winter'),
  ('You counted them at the same window. 210% frost damage. Then 35% more every turn for 3 turns.', 'Ви лічили їх біля того самого вікна. 210% шкоди холодом. Потім ще 35% щоходу протягом 3 ходів.', 'You counted them at the same window. 210% frost damage. Then 35% more every turn for 3 turns.'),
  ('For All of Them', 'За них усіх', 'For All of Them'),
  ('You say the names. It takes a while. The foe waits. 170% fire damage. 300% on a foe under 40% HP. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent.', 'Ви називаєте імена. Це довго. Ворог чекає. 170% шкоди вогнем. 300% по ворогові, у якого менш ніж 40% ОЗ. Навмисно порушує вашу клятву, без болю й без Ганьби: +42% за кожну одиницю Ваги, і вся вона витрачається.', 'You say the names. It takes a while. The foe waits. 170% fire damage. 300% on a foe under 40% HP. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent.'),
  ('Torn Badge', 'Зірвана відзнака', 'Torn Badge'),
  ('There is still thread on the sleeve. 2 hits of 90%. The foe hits 15% softer for 2 turns. The foe cannot use special moves for 1 turn.', 'На рукаві ще висять нитки. 2 удари по 90%. Ворог б''є на 15% слабше протягом 2 ходів. Ворог не може вдаватися до особливих прийомів протягом 1 ходу.', 'There is still thread on the sleeve. 2 hits of 90%. The foe hits 15% softer for 2 turns. The foe cannot use special moves for 1 turn.'),
  ('House Rules', 'Власні правила', 'House Rules'),
  ('There are two. The second one changes. You hit 25% harder for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.', 'Їх два. Друге міняється. Ви б''єте на 25% сильніше протягом 3 ходів. Знімає з вас Ганьбу, і кожну порушену в цьому бою клятву можна скласти знову.', 'There are two. The second one changes. You hit 25% harder for 3 turns. Ends your Shame, and every oath you broke in this fight can be sworn again.'),
  ('Door Off Its Hinges', 'Двері з петель', 'Door Off Its Hinges'),
  ('You were asked to leave. You took it with you. 220% damage. Ignores resistances.', 'Вас попросили вийти. Двері ви забрали з собою. 220% шкоди. Ігнорує опори.', 'You were asked to leave. You took it with you. 220% damage. Ignores resistances.'),
  ('Burn the Colours', 'Спалити прапор', 'Burn the Colours'),
  ('It was heavier than it looked. It always had been. 2 hits of 95% fire. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent. Then 40% more every turn for 3 turns.', 'Він був важчий, ніж здавався. І так завжди. 2 удари по 95% вогнем. Навмисно порушує вашу клятву, без болю й без Ганьби: +42% за кожну одиницю Ваги, і вся вона витрачається. Потім ще 40% щоходу протягом 3 ходів.', 'It was heavier than it looked. It always had been. 2 hits of 95% fire. Breaks your own oath on purpose, with no pain and no Shame: +42% for each Weight, and all of it is spent. Then 40% more every turn for 3 turns.'),
  ('Rust and Roses', 'Іржа й троянди', 'Rust and Roses'),
  ('You kept the crest. You painted over the motto. 170% shadow damage. The foe hits 20% softer for 3 turns.', 'Герб ви лишили. Девіз зафарбували. 170% шкоди темрявою. Ворог б''є на 20% слабше протягом 3 ходів.', 'You kept the crest. You painted over the motto. 170% shadow damage. The foe hits 20% softer for 3 turns.'),
  ('Bad Company', 'Лиха компанія', 'Bad Company'),
  ('They look up when you come in. Then they look down. You hit 20% harder for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.', 'Коли ви входите, на вас дивляться. Потім дивляться в підлогу. Ви б''єте на 20% сильніше протягом 3 ходів. Ви одразу складаєте наступну клятву зі свого списку, і на ній уже 2 Ваги. Якщо клятва вже діє, Вагу отримує вона.', 'They look up when you come in. Then they look down. You hit 20% harder for 3 turns. You swear the next oath of your list at once, with 2 Weight on it. If an oath is on you already, it gains the Weight.'),
  ('Black Water', 'Чорна вода', 'Black Water'),
  ('From the well behind the castle. You know what is in it. You put it there. 140% poison damage. Then 45% more every turn for 4 turns.', 'З криниці за замком. Ви знаєте, що в ній. Ви туди це й кинули. 140% шкоди отрутою. Потім ще 45% щоходу протягом 4 ходів.', 'From the well behind the castle. You know what is in it. You put it there. 140% poison damage. Then 45% more every turn for 4 turns.'),
  ('The Knight Who Did Not Come', 'Лицар, який не прийшов', 'The Knight Who Did Not Come'),
  ('They lit a lamp for you. It is still burning. 210% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. The foe hits 30% softer for 3 turns.', 'Для вас запалили лампу. Вона досі горить. 210% шкоди темрявою. Навмисно порушує вашу клятву, без болю й без Ганьби: +45% за кожну одиницю Ваги, і вся вона витрачається. Ворог б''є на 30% слабше протягом 3 ходів.', 'They lit a lamp for you. It is still burning. 210% shadow damage. Breaks your own oath on purpose, with no pain and no Shame: +45% for each Weight, and all of it is spent. The foe hits 30% softer for 3 turns.'),
  ('By My Word', 'Слово честі', 'By My Word'),
  ('You say it once more, slower. For this turn and the next every Weight counts double, and nothing you do or suffer breaks your oath. It takes 5 Weight, keeps all of it, and costs no mana and no turn.', 'Ви кажете це ще раз, повільніше. Цього й наступного ходу кожна одиниця Ваги важить удвічі, і ніщо не порушить вашої клятви. Потрібно 5 Ваги, уся вона лишається з вами. Мана й хід не витрачаються.', 'You say it once more, slower. For this turn and the next every Weight counts double, and nothing you do or suffer breaks your oath. It takes 5 Weight, keeps all of it, and costs no mana and no turn.'),
  ('Break It', 'Порушити клятву', 'Break It'),
  ('You knew you would. You only waited for the right moment. Breaks your own oath on purpose and throws all its Weight at the foe: 35% shadow damage for each Weight, and a tenth more for every seal after the first. It takes 3 Weight at least. No pain, no Shame: you can swear the next oath at once.', 'Ви знали, що так буде. Чекали лише слушної миті. Навмисно порушує вашу клятву й кидає всю її Вагу на ворога: 35% шкоди темрявою за кожну одиницю Ваги й ще на десяту частину більше за кожну печатку після першої. Потрібно щонайменше 3 Ваги. Ні болю, ні Ганьби: наступну клятву можна скласти одразу.', 'You knew you would. You only waited for the right moment. Breaks your own oath on purpose and throws all its Weight at the foe: 35% shadow damage for each Weight, and a tenth more for every seal after the first. It takes 3 Weight at least. No pain, no Shame: you can swear the next oath at once.'),
  ('Vowkeeper', 'Словодержець', 'Vowkeeper'),
  ('Kept oaths', 'Дотримані клятви', 'Kept oaths'),
  ('What you say, you do. The longer you keep an oath, the heavier you hit and the less you feel. Pick the promise you can keep, and then keep it.', 'Сказано, отже зроблено. Що довше ви тримаєте клятву, то важче б''єте й то менше відчуваєте. Оберіть обіцянку, яку зможете дотримати, і дотримайте.', 'What you say, you do. The longer you keep an oath, the heavier you hit and the less you feel. Pick the promise you can keep, and then keep it.'),
  ('Forsworn', 'Зречений', 'Forsworn'),
  ('Broken oaths', 'Порушені клятви', 'Broken oaths'),
  ('An oath is a loaded thing. You swear it, you let it grow heavy, and then you break it over somebody. There is always another one to swear.', 'Клятва заряджена. Ви складаєте її, чекаєте, доки вона обважніє, і ламаєте об когось. Скласти наступну можна завжди.', 'An oath is a loaded thing. You swear it, you let it grow heavy, and then you break it over somebody. There is always another one to swear.'),
  ('Judge', 'Суддя', 'Judge'),
  ('You swear for both of you. The foe was not asked, and it costs the foe more.', 'Ви складаєте клятву за обох. Ворога не питали, а коштує вона йому дорожче.', 'You swear for both of you. The foe was not asked, and it costs the foe more.'),
  ('Pilgrim', 'Прочанин', 'Pilgrim'),
  ('It is a long road, and you are walking all of it. Bring somebody. Bring bread.', 'Дорога довга, і ви пройдете її всю. Візьміть когось. Візьміть хліба.', 'It is a long road, and you are walking all of it. Bring somebody. Bring bread.'),
  ('Silentiary', 'Мовчальник', 'Silentiary'),
  ('You gave up talking. Everything you did not say is still in there, and it wants out.', 'Ви відмовилися від розмов. Усе несказане досі всередині й проситься назовні.', 'You gave up talking. Everything you did not say is still in there, and it wants out.'),
  ('Somebody has to be hit. You keep raising your hand.', 'Когось мусять ударити. Ви щоразу підносите руку.', 'Somebody has to be hit. You keep raising your hand.'),
  ('Gatewarden', 'Брамник', 'Gatewarden'),
  ('There is a gate behind you. Nobody has ever seen it, because nobody has ever got past you.', 'За вами є брама. Її ніхто не бачив, бо повз вас ще ніхто не пройшов.', 'There is a gate behind you. Nobody has ever seen it, because nobody has ever got past you.'),
  ('Perjurer', 'Лжесвідок', 'Perjurer'),
  ('It is all true until the last sentence. That one is for the foe.', 'Усе це правда аж до останнього речення. Воно для ворога.', 'It is all true until the last sentence. That one is for the foe.'),
  ('Turncoat', 'Перекинчик', 'Turncoat'),
  ('You have fought for everybody. They were all very grateful, up to a point.', 'Ви билися за всіх. Усі були дуже вдячні, до певної миті.', 'You have fought for everybody. They were all very grateful, up to a point.'),
  ('Avenger', 'Месник', 'Avenger'),
  ('You swore not to do this. That was before the farm.', 'Ви клялися цього не робити. То було ще до хутора.', 'You swore not to do this. That was before the farm.'),
  ('Renegade', 'Відступник', 'Renegade'),
  ('You left the order, the army and the choir. You kept the sword and one good song.', 'Ви пішли з ордену, з війська й з хору. Лишили собі меч і одну добру пісню.', 'You left the order, the army and the choir. You kept the sword and one good song.'),
  ('Blackguard', 'Чорний лицар', 'Blackguard'),
  ('You broke the first oath a long time ago. It gets easier. That is the frightening part.', 'Першу клятву ви порушили давно. Далі легше. Це й лякає.', 'You broke the first oath a long time ago. It gets easier. That is the frightening part.'),
  ('Clear Voice', 'Ясний голос', 'Clear Voice'),
  ('Straight Back', 'Рівна спина', 'Straight Back'),
  ('Nothing to Lose', 'Втрачати нічого', 'Nothing to Lose'),
  ('Credit at the Inn', 'Борг у корчмі', 'Credit at the Inn'),
  ('Dry Voice', 'Сухий голос', 'Dry Voice'),
  ('Both Sides Heard', 'Вислухано обох', 'Both Sides Heard'),
  ('Blisters Long Gone', 'Мозолі давно зійшли', 'Blisters Long Gone'),
  ('Nothing in the Bag', 'Порожня торба', 'Nothing in the Bag'),
  ('Felt Soles', 'Повстяні підошви', 'Felt Soles'),
  ('Written Down Instead', 'Натомість записано', 'Written Down Instead'),
  ('Scar Tissue', 'Рубець на рубці', 'Scar Tissue'),
  ('It Only Hurts Twice', 'Болить лише двічі', 'It Only Hurts Twice'),
  ('Keys on a Ring', 'В''язка ключів', 'Keys on a Ring'),
  ('Slow to Open', 'Відчиняється неохоче', 'Slow to Open'),
  ('Straight Face', 'Кам''яне обличчя', 'Straight Face'),
  ('Good Memory for Lies', 'Пам''ять на брехню', 'Good Memory for Lies'),
  ('Packed Bag by the Door', 'Торба біля дверей', 'Packed Bag by the Door'),
  ('Two Flags', 'Два прапори', 'Two Flags'),
  ('Kept the Boots', 'Чоботи збережено', 'Kept the Boots'),
  ('Does Not Sleep Much', 'Мало спить', 'Does Not Sleep Much'),
  ('Answers to Nobody', 'Ні перед ким не звітує', 'Answers to Nobody'),
  ('Quick Goodbye', 'Коротке прощання', 'Quick Goodbye'),
  ('Closed Visor', 'Опущене забрало', 'Closed Visor'),
  ('No Songs About You', 'Про вас не співають', 'No Songs About You'),
  ('Not One Step Back', 'Ні кроку назад', 'Not One Step Back'),
  ('I will not take one step back.', 'Я не зроблю ні кроку назад.', 'I will not take one step back.'),
  ('Broken if you fall back.', 'Порушиться, якщо ви відступите.', 'Broken if you fall back.'),
  ('Open Hands', 'Розкриті долоні', 'Open Hands'),
  ('I will not cover my face.', 'Я не затулю обличчя.', 'I will not cover my face.'),
  ('Broken if you Defend, with a skill or without.', 'Порушиться, якщо ви захищатиметеся, з умінням чи без.', 'Broken if you Defend, with a skill or without.'),
  ('Dry Lips', 'Сухі губи', 'Dry Lips'),
  ('Not a drop until it is over.', 'Ні краплі, доки це не скінчиться.', 'Not a drop until it is over.'),
  ('Broken if you use anything from your belt.', 'Порушиться, якщо ви візьмете будь-що з пояса.', 'Broken if you use anything from your belt.'),
  ('No Mending', 'Без латок', 'No Mending'),
  ('What is torn stays torn.', 'Що порвано, те порвано.', 'What is torn stays torn.'),
  ('Broken if you heal with a skill or a medicine.', 'Порушиться, якщо ви зцілитеся вмінням чи ліками.', 'Broken if you heal with a skill or a medicine.'),
  ('Before the Candle', 'Поки горить свічка', 'Before the Candle'),
  ('It will be over before this candle is.', 'Усе скінчиться раніше, ніж ця свічка.', 'It will be over before this candle is.'),
  ('Broken if the foe still stands after 8 turns.', 'Порушиться, якщо за 8 ходів ворог ще стоятиме.', 'Broken if the foe still stands after 8 turns.'),
  ('Never Twice', 'Ніколи двічі', 'Never Twice'),
  ('I will not do the same thing twice.', 'Я не зроблю того самого двічі.', 'I will not do the same thing twice.'),
  ('Broken if you do the same thing twice in a row. Two attacks count too.', 'Порушиться, якщо ви двічі поспіль зробите те саме. Дві атаки теж рахуються.', 'Broken if you do the same thing twice in a row. Two attacks count too.'),
  ('Always Forward', 'Тільки вперед', 'Always Forward'),
  ('The only way is that way.', 'Шлях лише один, отуди.', 'The only way is that way.'),
  ('Broken if you fall back, Defend, wait or use anything from your belt.', 'Порушиться, якщо ви відступите, захиститеся, зачекаєте чи візьмете щось із пояса.', 'Broken if you fall back, Defend, wait or use anything from your belt.'),
  ('Head High', 'З піднятою головою', 'Head High'),
  ('You will not see me kneel.', 'На колінах ви мене не побачите.', 'You will not see me kneel.'),
  ('Broken if your health falls below 50%.', 'Порушиться, якщо ваше здоров''я впаде нижче 50%.', 'Broken if your health falls below 50%.'),
  ('Nothing Between Us', 'Нічого між нами', 'Nothing Between Us'),
  ('There will be nothing between us.', 'Між нами не буде нічого.', 'There will be nothing between us.'),
  ('Broken if you Defend, raise a shield or fall back.', 'Порушиться, якщо ви захиститеся, здіймете щит чи відступите.', 'Broken if you Defend, raise a shield or fall back.'),
  ('It gives you a great oath. "I have heard enough. Six turns."', 'Він дає вам велику клятву. «Досить слухати. Шість ходів.»', 'It gives you a great oath. "I have heard enough. Six turns."'),
  ('The Verdict', 'Вирок', 'The Verdict'),
  ('I have heard enough. Six turns.', 'Досить слухати. Шість ходів.', 'I have heard enough. Six turns.'),
  ('Broken if the foe still stands after 6 turns.', 'Порушиться, якщо за 6 ходів ворог ще стоятиме.', 'Broken if the foe still stands after 6 turns.'),
  ('It gives you a great oath. "Bread, water and the road."', 'Він дає вам велику клятву. «Хліб, вода й дорога.»', 'It gives you a great oath. "Bread, water and the road."'),
  ('Bread and Water', 'Хліб і вода', 'Bread and Water'),
  ('Bread, water and the road.', 'Хліб, вода й дорога.', 'Bread, water and the road.'),
  ('Broken if you use anything from your belt, raise a shield or Defend.', 'Порушиться, якщо ви візьмете щось із пояса, здіймете щит чи захиститеся.', 'Broken if you use anything from your belt, raise a shield or Defend.'),
  ('It gives you a great oath. "I will not use two words where one will do."', 'Він дає вам велику клятву. «Де вистачить одного слова, я не скажу двох.»', 'It gives you a great oath. "I will not use two words where one will do."'),
  ('Silence', 'Мовчання', 'Silence'),
  ('I will not use two words where one will do.', 'Де вистачить одного слова, я не скажу двох.', 'I will not use two words where one will do.'),
  ('Broken if you use two skills in a row. Strike between them, or wait.', 'Порушиться, якщо ви застосуєте два вміння поспіль. Ударте між ними або зачекайте.', 'Broken if you use two skills in a row. Strike between them, or wait.'),
  ('It gives you a great oath. "I will carry it as it is."', 'Він дає вам велику клятву. «Я понесу це таким, як воно є.»', 'It gives you a great oath. "I will carry it as it is."'),
  ('Let It Bleed', 'Нехай кровить', 'Let It Bleed'),
  ('I will carry it as it is.', 'Я понесу це таким, як воно є.', 'I will carry it as it is.'),
  ('Broken if you heal, raise a shield or Defend.', 'Порушиться, якщо ви зцілитеся, здіймете щит чи захиститеся.', 'Broken if you heal, raise a shield or Defend.'),
  ('It gives you a great oath. "Nobody goes past me."', 'Він дає вам велику клятву. «Повз мене не пройде ніхто.»', 'It gives you a great oath. "Nobody goes past me."'),
  ('Not Past Me', 'Не повз мене', 'Not Past Me'),
  ('Nobody goes past me.', 'Повз мене не пройде ніхто.', 'Nobody goes past me.'),
  ('Broken if you fall back, or if your health falls below 40%.', 'Порушиться, якщо ви відступите або ваше здоров''я впаде нижче 40%.', 'Broken if you fall back, or if your health falls below 40%.'),
  ('It gives you a great oath. "The truth, the whole truth and so on."', 'Він дає вам велику клятву. «Правда, уся правда й так далі.»', 'It gives you a great oath. "The truth, the whole truth and so on."'),
  ('The Whole Truth', 'Уся правда', 'The Whole Truth'),
  ('The truth, the whole truth and so on.', 'Правда, уся правда й так далі.', 'The truth, the whole truth and so on.'),
  ('Broken if you do the same thing twice in a row, or use anything from your belt.', 'Порушиться, якщо ви двічі поспіль зробите те саме або візьмете щось із пояса.', 'Broken if you do the same thing twice in a row, or use anything from your belt.'),
  ('It gives you a great oath. "I am with you until the wind turns."', 'Він дає вам велику клятву. «Я з вами, доки вітер не змінився.»', 'It gives you a great oath. "I am with you until the wind turns."'),
  ('Until the Wind Turns', 'Доки вітер не змінився', 'Until the Wind Turns'),
  ('I am with you until the wind turns.', 'Я з вами, доки вітер не змінився.', 'I am with you until the wind turns.'),
  ('Broken if you use anything from your belt, or if the foe still stands after 6 turns.', 'Порушиться, якщо ви візьмете щось із пояса або за 6 ходів ворог ще стоятиме.', 'Broken if you use anything from your belt, or if the foe still stands after 6 turns.'),
  ('It gives you a great oath. "I will rest when it is done."', 'Він дає вам велику клятву. «Спочину, коли все скінчиться.»', 'It gives you a great oath. "I will rest when it is done."'),
  ('No Rest', 'Без спочинку', 'No Rest'),
  ('I will rest when it is done.', 'Спочину, коли все скінчиться.', 'I will rest when it is done.'),
  ('Broken if you heal, Defend or use anything from your belt.', 'Порушиться, якщо ви зцілитеся, захиститеся чи візьмете щось із пояса.', 'Broken if you heal, Defend or use anything from your belt.'),
  ('It gives you a great oath. "Never again."', 'Він дає вам велику клятву. «Більше ніколи.»', 'It gives you a great oath. "Never again."'),
  ('Never Again', 'Більше ніколи', 'Never Again'),
  ('Never again.', 'Більше ніколи.', 'Never again.'),
  ('Broken if you fall back, Defend or raise a shield.', 'Порушиться, якщо ви відступите, захиститеся чи здіймете щит.', 'Broken if you fall back, Defend or raise a shield.'),
  ('It gives you a great oath. "No quarter. I will not ask for it, either."', 'Він дає вам велику клятву. «Пощади не буде. І просити її не збираюся.»', 'It gives you a great oath. "No quarter. I will not ask for it, either."'),
  ('No Quarter', 'Без пощади', 'No Quarter'),
  ('No quarter. I will not ask for it, either.', 'Пощади не буде. І просити її не збираюся.', 'No quarter. I will not ask for it, either.'),
  ('Broken if you heal, raise a shield or fall back.', 'Порушиться, якщо ви зцілитеся, здіймете щит чи відступите.', 'Broken if you heal, raise a shield or fall back.'),
  ('Two Candles', 'Дві свічки', 'Two Candles'),
  ('One for each promise.', 'По одній на кожну обіцянку.', 'One for each promise.'),
  ('An Old Promise', 'Давня обіцянка', 'An Old Promise'),
  ('You made it before breakfast.', 'Ви дали її ще до сніданку.', 'You made it before breakfast.'),
  ('As Agreed', 'Як домовлено', 'As Agreed'),
  ('It is in writing. It is in several places.', 'Це записано. У кількох місцях.', 'It is in writing. It is in several places.'),
  ('Rope Around the Neck', 'Мотузка на шиї', 'Rope Around the Neck'),
  ('It was your idea. It keeps you honest.', 'Це була ваша думка. Дуже дисциплінує.', 'It was your idea. It keeps you honest.'),
  ('Strict', 'Суворо', 'Strict'),
  ('Fair', 'По совісті', 'Fair'),
  ('Closed Cases', 'Закриті справи', 'Closed Cases'),
  ('You remember the numbers. You try not to remember the names.', 'Номери ви пам''ятаєте. Імена намагаєтеся забути.', 'You remember the numbers. You try not to remember the names.'),
  ('The Door Was Locked', 'Двері були замкнені', 'The Door Was Locked'),
  ('So how did it get in? Nobody has an answer.', 'То як воно ввійшло? Відповіді ні в кого немає.', 'So how did it get in? Nobody has an answer.'),
  ('No Appeal', 'Без права оскарження', 'No Appeal'),
  ('There was a higher court once. You are what is left of it.', 'Колись був і вищий суд. Ви те, що від нього лишилося.', 'There was a higher court once. You are what is left of it.'),
  ('The Long Way', 'Довгою дорогою', 'The Long Way'),
  ('The Short Way', 'Навпростець', 'The Short Way'),
  ('Stamps in the Book', 'Відбитки в книжечці', 'Stamps in the Book'),
  ('One for each holy place. Two are from inns.', 'По одному за кожне святе місце. Два з корчем.', 'One for each holy place. Two are from inns.'),
  ('Somebody Left the Door Open', 'Хтось лишив двері відчиненими', 'Somebody Left the Door Open'),
  ('There was soup.', 'Там була юшка.', 'There was soup.'),
  ('You Are Already There', 'Ви вже прийшли', 'You Are Already There'),
  ('You only noticed when you sat down.', 'Помітили аж тоді, коли сіли.', 'You only noticed when you sat down.'),
  ('Nothing to Add', 'Додати нічого', 'Nothing to Add'),
  ('A Nod', 'Кивок', 'A Nod'),
  ('Years Without a Word', 'Роки без слова', 'Years Without a Word'),
  ('The first was the hardest. Then people stopped asking.', 'Перший був найважчий. Потім люди перестали питати.', 'The first was the hardest. Then people stopped asking.'),
  ('You Hear Everything', 'Ви чуєте все', 'You Hear Everything'),
  ('People talk when nobody answers.', 'Люди балакають, коли їм не відповідають.', 'People talk when nobody answers.'),
  ('The Second Word', 'Друге слово', 'The Second Word'),
  ('There was one more. You did not mention it.', 'Було ще одне. Ви про нього не згадували.', 'There was one more. You did not mention it.'),
  ('Slowly', 'Поволі', 'Slowly'),
  ('All at Once', 'Одразу', 'All at Once'),
  ('Candles', 'Свічки', 'Candles'),
  ('Somebody lights them for you. You have asked who.', 'Хтось запалює їх за вас. Ви питали хто.', 'Somebody lights them for you. You have asked who.'),
  ('They Kept the Shirt', 'Сорочку зберегли', 'They Kept the Shirt'),
  ('You would have liked it back.', 'Ви б хотіли її назад.', 'You would have liked it back.'),
  ('Not Today, Either', 'І не сьогодні', 'Not Today, Either'),
  ('You had already said goodbye. Twice.', 'Ви вже попрощалися. Двічі.', 'You had already said goodbye. Twice.'),
  ('Oak', 'Дуб', 'Oak'),
  ('Iron', 'Залізо', 'Iron'),
  ('Dents in the Gate', 'Вм''ятини на брамі', 'Dents in the Gate'),
  ('Each at a different height. One of them is very low, and it bothers you.', 'Кожна на іншій висоті. Одна зовсім низько, і вона не дає вам спокою.', 'Each at a different height. One of them is very low, and it bothers you.'),
  ('It Was Never Locked', 'Вона й не була замкнена', 'It Was Never Locked'),
  ('Nobody tried the handle.', 'Ручку ніхто не смикав.', 'Nobody tried the handle.'),
  ('The Other Side of the Door', 'По той бік дверей', 'The Other Side of the Door'),
  ('You have never looked. It is not your side.', 'Ви туди не заглядали. То не ваш бік.', 'You have never looked. It is not your side.'),
  ('Loose Ends', 'Вільні кінці', 'Loose Ends'),
  ('You never finish anything. It is very useful.', 'Ви нічого не доводите до кінця. Це дуже зручно.', 'You never finish anything. It is very useful.'),
  ('Slam the Door', 'Грюкнути дверима', 'Slam the Door'),
  ('They heard it in the kitchen.', 'Чули навіть на кухні.', 'They heard it in the kitchen.'),
  ('Two Stories at Once', 'Дві історії водночас', 'Two Stories at Once'),
  ('Both are good. Only one has you in it.', 'Обидві добрі. Ви є лише в одній.', 'Both are good. Only one has you in it.'),
  ('Nobody Believes You', 'Вам ніхто не вірить', 'Nobody Believes You'),
  ('This once it was true.', 'Цього разу то була правда.', 'This once it was true.'),
  ('A Small Lie', 'Дрібна брехня', 'A Small Lie'),
  ('A Big Lie', 'Велика брехня', 'A Big Lie'),
  ('Names You Have Used', 'Імена, якими ви звалися', 'Names You Have Used'),
  ('One of them still gets letters.', 'На одне з них досі приходять листи.', 'One of them still gets letters.'),
  ('They Believed You', 'Вам повірили', 'They Believed You'),
  ('You had not planned any further than that.', 'Далі цього ви не загадували.', 'You had not planned any further than that.'),
  ('Witness for Both Sides', 'Свідок обох сторін', 'Witness for Both Sides'),
  ('Two chairs, one coat. You had to be quick.', 'Два стільці, один плащ. Довелося поспішати.', 'Two chairs, one coat. You had to be quick.'),
  ('Smile', 'Усмішка', 'Smile'),
  ('Shrug', 'Знизати плечима', 'Shrug'),
  ('Old Uniforms', 'Старі мундири', 'Old Uniforms'),
  ('They all still fit.', 'Усі досі впору.', 'They all still fit.'),
  ('Both Armies Cheered', 'Раділи обидва війська', 'Both Armies Cheered'),
  ('For different reasons.', 'Кожне через своє.', 'For different reasons.'),
  ('The Third Side', 'Третя сторона', 'The Third Side'),
  ('You started it. It has two members and a song.', 'Її заснували ви. Там двоє людей і пісня.', 'You started it. It has two members and a song.'),
  ('Cold', 'Холодно', 'Cold'),
  ('Hot', 'Гаряче', 'Hot'),
  ('Crossed-Out Names', 'Викреслені імена', 'Crossed-Out Names'),
  ('You use a ruler.', 'Ви користуєтеся лінійкою.', 'You use a ruler.'),
  ('The Dog Knew First', 'Пес знав перший', 'The Dog Knew First'),
  ('It stood up before you knocked.', 'Він підвівся ще до того, як ви постукали.', 'It stood up before you knocked.'),
  ('What Now', 'І що тепер', 'What Now'),
  ('You had not thought that far. You sit down for a bit.', 'Так далеко ви не думали. Сідаєте на хвильку.', 'You had not thought that far. You sit down for a bit.'),
  ('Loud', 'Голосно', 'Loud'),
  ('Quiet', 'Тихо', 'Quiet'),
  ('Wanted Posters', 'Оголошення про розшук', 'Wanted Posters'),
  ('The nose is never right.', 'Ніс завжди не той.', 'The nose is never right.'),
  ('They Kept Your Chair', 'Ваш стілець лишили', 'They Kept Your Chair'),
  ('It is in the corner, facing the wall.', 'Стоїть у кутку, обличчям до стіни.', 'It is in the corner, facing the wall.'),
  ('The Song Without the Words', 'Пісня без слів', 'The Song Without the Words'),
  ('You still hum it. You stop when you notice.', 'Ви досі її мугикаєте. Помітите, то й замовкнете.', 'You still hum it. You stop when you notice.'),
  ('Fear', 'Страх', 'Fear'),
  ('Pity', 'Жаль', 'Pity'),
  ('Horses You Outlived', 'Коні, яких ви пережили', 'Horses You Outlived'),
  ('You remember every name. Nobody would believe it.', 'Ви пам''ятаєте всі імена. Ніхто б не повірив.', 'You remember every name. Nobody would believe it.'),
  ('Eat Your Soup, or Else', 'Їж юшку, бо прийде', 'Eat Your Soup, or Else'),
  ('Your name goes at the end.', 'Наприкінці називають вас.', 'Your name goes at the end.'),
  ('The Armour Walks Home', 'Обладунок іде додому', 'The Armour Walks Home'),
  ('You are fairly sure you are still in it.', 'Ви майже певні, що ви ще в ньому.', 'You are fairly sure you are still in it.'),
  ('I Beg Your Pardon', 'Перепрошую', 'I Beg Your Pardon'),
  ('You strike back for 70% of your attack and leave the foe Off balance.', 'Ви б''єте у відповідь на 70% вашої атаки й лишаєте ворогові стан «Втрата рівноваги».', 'You strike back for 70% of your attack and leave the foe Off balance.'),
  ('It was about to apologise. Too slow.', 'Воно саме збиралося вибачитися. Запізно.', 'It was about to apologise. Too slow.'),
  ('Heard It Before', 'Уже чули', 'Heard It Before'),
  ('The blow is halved, a shield worth 10% of your health goes up and the foe is left Marked.', 'Удар удвічі слабший, здіймається щит у 10% вашого здоров''я, а на ворогові лишається Мітка.', 'The blow is halved, a shield worth 10% of your health goes up and the foe is left Marked.'),
  ('Threats are promises too. This one is not kept.', 'Погроза теж обіцянка. Цієї не дотримано.', 'Threats are promises too. This one is not kept.'),
  ('One More Thing', 'І ще одне', 'One More Thing'),
  ('You hit for 110% of your attack, and a shield worth 16% of your health goes up.', 'Ви б''єте на 110% вашої атаки, і здіймається щит у 16% вашого здоров''я.', 'You hit for 110% of your attack, and a shield worth 16% of your health goes up.'),
  ('It thought the conversation was over.', 'Воно думало, що розмову закінчено.', 'It thought the conversation was over.'),
  ('Standing Practice', 'Вправа на стояння', 'Standing Practice'),
  ('Vowkeeper only. More armor.', 'Лише для Словодержця. Більше броні.', 'Vowkeeper only. More armor.'),
  ('Lying to a Mirror', 'Брехати дзеркалу', 'Lying to a Mirror'),
  ('Forsworn only. More damage.', 'Лише для Зреченого. Більше шкоди.', 'Forsworn only. More damage.'),
  ('Study: Clear Voice', 'Вивчення: Ясний голос', 'Study: Clear Voice'),
  ('The bonuses of the Clear Voice mastery grow while you wear it.', 'Бонуси майстерності «Ясний голос» зростають, поки ви її носите.', 'The bonuses of the Clear Voice mastery grow while you wear it.'),
  ('Study: Straight Back', 'Вивчення: Рівна спина', 'Study: Straight Back'),
  ('The bonuses of the Straight Back mastery grow while you wear it.', 'Бонуси майстерності «Рівна спина» зростають, поки ви її носите.', 'The bonuses of the Straight Back mastery grow while you wear it.'),
  ('Study: Nothing to Lose', 'Вивчення: Втрачати нічого', 'Study: Nothing to Lose'),
  ('The bonuses of the Nothing to Lose mastery grow while you wear it.', 'Бонуси майстерності «Втрачати нічого» зростають, поки ви її носите.', 'The bonuses of the Nothing to Lose mastery grow while you wear it.'),
  ('Study: Credit at the Inn', 'Вивчення: Борг у корчмі', 'Study: Credit at the Inn'),
  ('The bonuses of the Credit at the Inn mastery grow while you wear it.', 'Бонуси майстерності «Борг у корчмі» зростають, поки ви її носите.', 'The bonuses of the Credit at the Inn mastery grow while you wear it.'),
  ('Sits When Told', 'Сідає, коли скажуть', 'Sits When Told'),
  ('Waits by the Door', 'Чекає під дверима', 'Waits by the Door'),
  ('Never Lets Go of a Stick', 'Палиці не віддасть', 'Never Lets Go of a Stick'),
  ('Means It the Fourth Time', 'На четвертий раз серйозно', 'Means It the Fourth Time'),
  ('Smells a Lie', 'Чує брехню', 'Smells a Lie'),
  ('Good as Its Word', 'Слово тримає і лапу теж', 'Good as Its Word'),
  ('Skill, every 5 turns: bites and does not let go, for 200% damage.', 'Уміння, кожні 5 ходів: кусає й не відпускає, 200% шкоди.', 'Skill, every 5 turns: bites and does not let go, for 200% damage.'),
  ('Your Oldest Promise', 'Ваша найдавніша обіцянка', 'Your Oldest Promise'),
  ('Eats the Letters', 'Їсть листи', 'Eats the Letters'),
  ('Was Never on the Bed', 'На ліжку не лежало', 'Was Never on the Bed'),
  ('Looks Innocent', 'Дивиться невинно', 'Looks Innocent'),
  ('Sworn to Somebody Else First', 'Спершу клялося комусь іншому', 'Sworn to Somebody Else First'),
  ('Comes Back Anyway', 'Усе одно повертається', 'Comes Back Anyway'),
  ('Found It in the Kitchen', 'Знайдено на кухні', 'Found It in the Kitchen'),
  ('Skill, every 5 turns: brings something that was not yours and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить щось чуже й зцілює вас на 10%.', 'Skill, every 5 turns: brings something that was not yours and heals you for 10%.'),
  ('Answers to Three Names', 'Озивається на три імена', 'Answers to Three Names'),
  ('Retired Headsman', 'Кат на спочинку', 'Retired Headsman'),
  ('Thirty years, and never late for an appointment. Keeps bees now. The bees are fine.', 'Тридцять років, і жодного запізнення. Тепер тримає бджіл. Бджолам нічого не бракує.', 'Thirty years, and never late for an appointment. Keeps bees now. The bees are fine.'),
  ('Oathsworn trainer', 'Наставник клятвеників', 'Oathsworn trainer'),
  ('A bare room with one chair. Whoever swears, stands.', 'Порожня кімната з одним стільцем. Хто складає клятву, той стоїть.', 'A bare room with one chair. Whoever swears, stands.'),
  ('Three, Not Four', 'Три, а не чотири', 'Three, Not Four'),
  ('People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.', 'Люди стають там, де ви стоїте, і обіцяють мені місяць із неба. Місяць мені ні до чого. Мені треба, щоб на стежці поменшало на трьох тернощурів. Тож спершу скажіть уголос: три. Тоді йдіть і зробіть. Не два, бо втома. Не чотири, бо гордощі. Повертайтеся, коли сказане й зроблене зійдуться. Оце й уся наука. Решта така сама, тільки довша.', 'People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.'),
  ('Vowblade', 'Меч клятви', 'Vowblade'),
  ('Two-handed, plain and heavy, with a promise cut into the steel. It hits with your Resolve and half of your Strength, and 5% of its blows stun. Reach 2, 5% slower. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 'Дворучний, простий і важкий, на сталі вирізано обіцянку. Б''є вашою Рішучістю й половиною вашої Сили, 5% ударів приголомшують. Досяжність 2, на 5% повільніший. Відсіч: ворог, що підступає ближче в межах вашої досяжності, отримує безкоштовний удар на 40%.', 'Two-handed, plain and heavy, with a promise cut into the steel. It hits with your Resolve and half of your Strength, and 5% of its blows stun. Reach 2, 5% slower. Brace: a foe that steps closer inside your reach takes a free strike at 40%.'),
  ('Vowblades', 'Мечі клятви', 'Vowblades'),
  ('Vowblades, for the Oathsworn.', 'Мечі клятви, для Клятвеника.', 'Vowblades, for the Oathsworn.'),
  ('Plain Vowblade', 'Простий меч клятви', 'Plain Vowblade'),
  ('Honest Vowblade', 'Чесний меч клятви', 'Honest Vowblade'),
  ('Sober Vowblade', 'Тверезий меч клятви', 'Sober Vowblade'),
  ('Faithful Vowblade', 'Вірний меч клятви', 'Faithful Vowblade'),
  ('Solemn Vowblade', 'Урочистий меч клятви', 'Solemn Vowblade'),
  ('Unbending Vowblade', 'Незгинний меч клятви', 'Unbending Vowblade'),
  ('Binding Vowblade', 'Обов''язковий меч клятви', 'Binding Vowblade'),
  ('Unspoken Vowblade', 'Безмовний меч клятви', 'Unspoken Vowblade'),
  ('Lifelong Vowblade', 'Довічний меч клятви', 'Lifelong Vowblade'),
  ('Last Vowblade', 'Останній меч клятви', 'Last Vowblade'),
  ('You see less. You promise more.', 'Бачите менше. Обіцяєте більше.', 'You see less. You promise more.'),
  ('Sackcloth Blindfold', 'Мішковинна пов''язка', 'Sackcloth Blindfold'),
  ('Linen Blindfold', 'Лляна пов''язка', 'Linen Blindfold'),
  ('Woollen Blindfold', 'Вовняна пов''язка', 'Woollen Blindfold'),
  ('Felt Blindfold', 'Повстяна пов''язка', 'Felt Blindfold'),
  ('Stitched Blindfold', 'Гаптована пов''язка', 'Stitched Blindfold'),
  ('Velvet Blindfold', 'Оксамитова пов''язка', 'Velvet Blindfold'),
  ('Silk Blindfold', 'Шовкова пов''язка', 'Silk Blindfold'),
  ('Dusk Blindfold', 'Присмеркова пов''язка', 'Dusk Blindfold'),
  ('Cloudspun Blindfold', 'Хмарна пов''язка', 'Cloudspun Blindfold'),
  ('Starless Blindfold', 'Беззоряна пов''язка', 'Starless Blindfold'),
  ('Notched Vowblade', 'Пощерблений меч клятви', 'Notched Vowblade'),
  ('One notch for every promise. Somebody was busy.', 'По щербині на кожну обіцянку. Хтось не нудьгував.', 'One notch for every promise. Somebody was busy.'),
  ('Sunday Best', 'Святкове вбрання', 'Sunday Best'),
  ('It comes out four times a year.', 'Його дістають чотири рази на рік.', 'It comes out four times a year.'),
  ('Handshake', 'Рукостискання', 'Handshake'),
  ('Firm. A little too firm.', 'Міцне. Трохи заміцне.', 'Firm. A little too firm.'),
  ('The Smith''s Apology', 'Вибачення коваля', 'The Smith''s Apology'),
  ('He had promised it for spring. He did not say which.', 'Він обіцяв до весни. Не уточнив, до котрої.', 'He had promised it for spring. He did not say which.'),
  ('Word of a Stranger', 'Слово незнайомця', 'Word of a Stranger'),
  ('He came back. Nobody had expected that.', 'Він повернувся. Цього ніхто не чекав.', 'He came back. Nobody had expected that.'),
  ('Kneeler', 'Для колін', 'Kneeler'),
  ('You lean on it. That is what the wear is from.', 'На нього спираються. Звідти й потертість.', 'You lean on it. That is what the wear is from.'),
  ('Bride''s Second Thought', 'Друга думка нареченої', 'Bride''s Second Thought'),
  ('She said yes. Then she went to the armoury.', 'Вона сказала «так». Потім пішла до зброярні.', 'She said yes. Then she went to the armoury.'),
  ('Until Further Notice', 'До подальшого повідомлення', 'Until Further Notice'),
  ('There has been no further notice.', 'Подальшого повідомлення не було.', 'There has been no further notice.'),
  ('Weight of the Crown', 'Вага корони', 'Weight of the Crown'),
  ('They melted it down. It weighs the same.', 'Її переплавили. Важить стільки ж.', 'They melted it down. It weighs the same.'),
  ('A Father''s Permission', 'Батьківський дозвіл', 'A Father''s Permission'),
  ('It took one afternoon and both his doors.', 'Пішло пів дня й обоє його дверей.', 'It took one afternoon and both his doors.'),
  ('Ashes of the Contract', 'Попіл договору', 'Ashes of the Contract'),
  ('The paper burned. The part about the sword did not.', 'Папір згорів. Те місце, де про меч, ні.', 'The paper burned. The part about the sword did not.'),
  ('Nobody''s Heir', 'Нічий спадкоємець', 'Nobody''s Heir'),
  ('It has outlived eleven families and does not talk about them.', 'Він пережив одинадцять родин і про них не говорить.', 'It has outlived eleven families and does not talk about them.'),
  ('The Unkept', 'Недотримана', 'The Unkept'),
  ('One promise is cut into it. The end is missing.', 'На ньому вирізано одну обіцянку. Кінця бракує.', 'One promise is cut into it. The end is missing.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
