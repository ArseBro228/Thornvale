-- v0.35.9 "The Unwritten": the eighteenth class, and the third that is on no list.
--   secret    a hero who has landed six different grand combos has found the class (combo_note). Its crest stands in the middle of the shared tree.
--   desk      an Unwritten has no skills. It writes them: twelve empty pages (skills wr_1 .. wr_12, scope 'page', open by level), and on each a skill joined from two pages of the
--             hero's own Combo book (table hero_pages). Skill (A, B) reads the combo state of A (cashes it in), strikes with the element of B and leaves the state of B; how it strikes
--             comes from the element of A (table page_words). B can be a grand combo: a Great Work, one from level 25, two from level 45.
--   inks      what a hero of this class learns with skill points are inks (skills with fx.ink): never equipped, each used in one written skill at a time.
--   sentence  a written skill that finds the state it reads adds a Word (+5% each, 5 at most), one that finds nothing begins a new sentence. A Great Work spends the sentence.
--             Rewrite: the state on the foe becomes another one, for no turn, every 3 turns.
--   subclass  Rhymester: the same element twice in a row rhymes (+25%, then the pair is closed); Refrain. Proofreader: every Word read leaves a Correction on the foe; Strike It Out.
-- New keys in skills.fx: page: n, ink: {...}, reads: state or '*', great: grand combo id, luck: [from, to], thread: 1, rhymes: 1, word: n, stain: n, voids: 1, refr: 1 (the Refrain); kit: refrain: 1, strikes: 1.
-- New keys on the mechanic (h_state.cm): uw (1: an Unwritten), n (Words), rd (the skill being used has found its state), ut (element that would rhyme), us (last written skill used),
--   ur (turn of the last Rewrite), um (Corrections on the foe).
-- The rows between the two "data" marks are written by scripts/newclass/build.mjs from scripts/newclass/unwritten.mjs. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. An eighteenth class
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare r record; begin
  for r in select conrelid::regclass t, conname n, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%''tidecaller''::text%' and pg_get_constraintdef(oid) not like '%''unwritten''::text%' loop
    execute format('alter table %s drop constraint %I', r.t, r.n);
    execute format('alter table %s add constraint %I %s', r.t, r.n, replace(r.d, '''tidecaller''::text', '''tidecaller''::text, ''unwritten''::text'));
  end loop;
end $$;
alter table public.skills drop constraint if exists skills_scope_check;
alter table public.skills add constraint skills_scope_check check (scope = any (array['universal', 'class', 'subclass', 'classless', 'wanderer', 'role', 'echo', 'kit', 'page']));
select pg_temp.patch('public.skill_tags(public.skills)', '''cross'', ''shoal'', ''spring'']', '''cross'', ''shoal'', ''spring'', ''strikes'', ''ink'', ''page'']');
select pg_temp.patch('public.skill_tags(public.skills)', '''sure'', ''tear'']', '''sure'', ''tear'', ''refrain'']');
select pg_temp.patch('public.skill_tags(public.skills)', 'in (''ranger'', ''augur'')', 'in (''ranger'', ''augur'', ''unwritten'')');

-- How a written skill is said (id: an element, or a grand combo) and what a draft is called (draft_1 ..). Only the server reads it.
create table if not exists public.page_words (id text primary key, sort int not null, words text not null, m jsonb);
alter table public.page_words enable row level security;
revoke all on public.page_words from anon, authenticated;
-- What the heroes have written: a and b are pages of the Combo book (combos.id; b may be a grand_combos.id), ink is a skill.
create table if not exists public.hero_pages (
  character_id uuid not null references public.characters (id) on delete cascade,
  skill_id text not null references public.skills (id),
  name text not null,
  a text not null,
  b text not null,
  ink text references public.skills (id),
  at timestamptz not null default now(),
  primary key (character_id, skill_id),
  unique (character_id, a, b)
);
alter table public.hero_pages enable row level security;
revoke all on public.hero_pages from anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the class is made of
-- ---------------------------------------------------------------------------------------------------------------

-- ---- data (written by scripts/newclass/build.mjs) ----
-- How a written skill is said, and what a draft is called (31)

insert into public.page_words (id, sort, words, m) values
('physical', 1, 'Said plainly, and meant.', '{"m":1.6}'),
('fire', 2, 'It goes on burning after the full stop.', '{"m":1.25,"dot":[0.3,3]}'),
('frost', 3, 'It is said coldly, and the foe loses heart.', '{"m":1.35,"weak":[0.18,3]}'),
('lightning', 4, 'Three short words, one after another.', '{"m":0.54,"h":3}'),
('poison', 5, 'It sounds harmless. It is not.', '{"m":1.05,"dot":[0.42,3]}'),
('shadow', 6, 'It takes back more than it says.', '{"m":1.3,"drain":0.3}'),
('arcane', 7, 'You read it aloud, and the words stand in front of you.', '{"m":1.35,"shield":0.08}'),
('the_long_burn', 8, 'The whole book is on fire. It reads better this way.', '{"m":1.5,"dot":[0.6,3]}'),
('black_sun', 9, 'A poem about the sun. The sun has heard it and left.', '{"m":1.8,"heal":0.18}'),
('grave_bell', 10, 'It rings once for every word you used.', '{"m":1.9,"weak":[0.3,3]}'),
('plague_wind', 11, 'Please do not breathe in while reading.', '{"m":1.5,"dot":[0.55,3],"weak":[0.12,2]}'),
('the_red_feast', 12, 'A cookbook. You are nearly sure.', '{"m":1.9,"drain":0.5}'),
('mountainfall', 13, 'Volume one weighs eleven tons.', '{"m":1.9,"stun":1,"crack":3}'),
('day_of_judgment', 14, 'Everybody is in it. The foe is on page two.', '{"m":1.9,"shield":0.2}'),
('curtain_of_stars', 15, 'There is applause. It is the stars.', '{"m":2,"mana":0.2}'),
('the_wild_hunt', 16, 'It has four chapters, and all of them are running.', '{"m":0.55,"h":4}'),
('the_pale_rider', 17, 'You wrote the last page first. It is about the foe.', '{"m":1.7,"exec":[0.35,1.8]}'),
('the_unmaking', 18, 'Every word in it is crossed out. It still says something.', '{"m":2.3,"pierce":1}'),
('winters_grave', 19, 'It snows from the first line to the last.', '{"m":1.75,"weak":[0.35,3]}'),
('draft_1', 100, 'First Draft', null),
('draft_2', 101, 'Second Draft', null),
('draft_3', 102, 'Third Draft', null),
('draft_4', 103, 'Fourth Draft', null),
('draft_5', 104, 'Fifth Draft', null),
('draft_6', 105, 'Sixth Draft', null),
('draft_7', 106, 'Seventh Draft', null),
('draft_8', 107, 'Eighth Draft', null),
('draft_9', 108, 'Ninth Draft', null),
('draft_10', 109, 'Tenth Draft', null),
('draft_11', 110, 'Eleventh Draft', null),
('draft_12', 111, 'Twelfth Draft', null)
on conflict (id) do update set sort = excluded.sort, words = excluded.words, m = excluded.m;

-- Subclasses and specializations

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('rhymester', 'unwritten', 'Rhymester', 'Says everything twice', 'It does not have to be good. It has to rhyme.', '{"dmg_pct":0.1,"crit":0.03,"hp_pct":0.02}', 35),
('proofreader', 'unwritten', 'Proofreader', 'Finds what is wrong with the foe', 'There is a mistake on every page. This one has teeth.', '{"dmg_pct":0.14,"spen":0.03,"def_pct":0.05,"hp_pct":0.03}', 36)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

insert into public.subclasses (id, class, name, description, sort, role) values
('epitaphist', 'unwritten', 'Epitaphist', 'You write the last line first. The rest is a formality.', 1, 'rhymester'),
('lullabist', 'unwritten', 'Lullabist', 'You sing them to sleep. Some of them wake up again.', 2, 'rhymester'),
('wallscribbler', 'unwritten', 'Wallscribbler', 'Paper costs money. Walls are everywhere.', 3, 'rhymester'),
('love_letterist', 'unwritten', 'Love-Letterist', 'You write them for other people. The answers come to you.', 4, 'rhymester'),
('nonsensist', 'unwritten', 'Nonsensist', 'The moon wears a hat of soup. The foe thinks about it a moment too long.', 5, 'rhymester'),
('footnoter', 'unwritten', 'Footnoter', 'The book is four pages long. The notes are nine hundred.', 1, 'proofreader'),
('censor', 'unwritten', 'Censor', 'You take out what is not fit to be read. Today that is the foe.', 2, 'proofreader'),
('lexicographer', 'unwritten', 'Lexicographer', 'You know every word there is. You are waiting for a chance to use the last one.', 3, 'proofreader'),
('formfiller', 'unwritten', 'Form-Filler', 'You cannot be killed today. You have no appointment.', 4, 'proofreader'),
('plagiarist', 'unwritten', 'Plagiarist', 'Everything has been written already. You are only sorting it.', 5, 'proofreader')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- Skills (72)

insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('black_ink', 'unwritten', 'Black Ink', 'It is black. That is all it promises. Ink: 15% more damage.', 1, 0, 1, 'class', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.15}}'),
('red_ink', 'unwritten', 'Red Ink', 'Somebody gave it up of their own free will. Mostly. Ink: 20% of your attack more every turn for 3 turns.', 5, 0, 5, 'class', null, 'support', 0, 197, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dot":[0.2,3]}}'),
('watered_down_ink', 'unwritten', 'Watered-Down Ink', 'You made it last longer. Now it drips. Ink: you heal 8% of max HP.', 10, 0, 10, 'class', null, 'support', 0, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"heal":0.08}}'),
('ink_that_bites', 'unwritten', 'Ink That Bites', 'Keep the lid on. It knows how to open it. Ink: 10% more damage; the foe hits 12% softer for 2 turns.', 15, 0, 15, 'class', null, 'support', 0, 1142, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"weak":[0.12,2]}}'),
('invisible_ink', 'unwritten', 'Invisible Ink', 'The foe reads the letter twice and finds nothing. Then it finds it. Ink: 10% more damage; it ignores resistances.', 22, 0, 22, 'class', null, 'support', 0, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"pierce":1}}'),
('ink_of_nine_squid', 'unwritten', 'Ink of Nine Squid', 'The tenth was the one who talked them into it. Ink: 10% more damage; you gain a shield of 12% of max HP.', 30, 0, 30, 'class', null, 'support', 0, 3463, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"shield":0.12}}'),
('quick_drying_ink', 'unwritten', 'Quick-Drying Ink', 'It is dry before you have finished thinking. Ink: 10% more damage; ready 1 turn sooner.', 38, 0, 38, 'class', null, 'support', 0, 5055, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"cd":-1}}'),
('gold_ink', 'unwritten', 'Gold Ink', 'It says the same thing. It says it to richer people. Ink: 45% more damage; 50% more mana.', 45, 0, 47, 'class', null, 'support', 0, 7000, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.45,"cost":0.5}}'),
('between_the_lines', 'unwritten', 'Between the Lines', 'There is always something there. Sometimes it is a hair. Ink: the skill reads whatever state is on the foe.', 55, 0, 48, 'class', null, 'support', 0, 10500, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"any":1}}'),
('the_authors_own', 'unwritten', 'The Author''s Own', 'You know whose blood it is. You were there. Ink: 65% more damage; it costs you 5% of your max HP.', 65, 0, 49, 'class', null, 'support', 0, 15000, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.65,"hp":0.05}}'),
('ink_with_honey', 'unwritten', 'Ink with Honey', 'It sticks to everything. People lick the page. Ink: 5% more damage; you drain 20% of the damage as HP.', 10, 0, 70, 'role', null, 'support', 0, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'rhymester', '{"ink":{"dmg":0.05,"drain":0.2}}'),
('a_pun_nobody_asked_for', 'unwritten', 'A Pun Nobody Asked For', 'There is a silence. Then something falls over. Ink: 10% more damage; it rhymes with everything.', 13, 0, 73, 'role', null, 'support', 0, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'rhymester', '{"ink":{"dmg":0.1,"rhymes":1}}'),
('loud_ink', 'unwritten', 'Loud Ink', 'You can hear it through the envelope. Ink: the blow comes in 2 parts and is 25% stronger in all.', 16, 0, 76, 'role', null, 'support', 0, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'rhymester', '{"ink":{"hits":[2,0.25]}}'),
('one_word_more', 'unwritten', 'One Word More', 'It was finished. You could not leave it alone. Ink: 1 Word more in your sentence.', 19, 0, 79, 'role', null, 'support', 0, 1668, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'rhymester', '{"ink":{"word":1}}'),
('red_pencil', 'unwritten', 'Red Pencil', 'It is the third one today. It is still morning. Ink: 1 Correction more on the foe.', 10, 0, 70, 'role', null, 'support', 0, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'proofreader', '{"ink":{"stain":1}}'),
('blotting_paper', 'unwritten', 'Blotting Paper', 'It soaks up ink, tears and most of the blood. Ink: you gain a shield of 8% of max HP; you shed your bleeding, burning and poison.', 13, 0, 73, 'role', null, 'support', 0, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'proofreader', '{"ink":{"shield":0.08,"cleanse":1}}'),
('in_the_margin', 'unwritten', 'In the Margin', 'A small sign. It means: here. It means: why? Ink: the foe takes 12% more damage for 3 turns.', 16, 0, 76, 'role', null, 'support', 0, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'proofreader', '{"ink":{"mark":[0.12,3]}}'),
('underlined_twice', 'unwritten', 'Underlined Twice', 'Once is an opinion. Twice is a wound. Ink: 5% more damage; it is always a critical hit.', 19, 0, 79, 'role', null, 'support', 0, 1668, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'proofreader', '{"ink":{"dmg":0.05,"crit":1}}'),
('here_lies', null, 'Here Lies', 'You leave room for the name. Not much room. Ink: 5% more damage; 1.6 times the damage on a foe under 30% HP.', 20, 0, 120, 'subclass', 'epitaphist', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.05,"exec":[0.3,1.6]}}'),
('carved_not_written', null, 'Carved, Not Written', 'It takes longer. So does getting over it. Ink: 25% more damage; it leaves Bleeding, whatever the page says.', 26, 0, 126, 'subclass', 'epitaphist', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.25,"opens":"bleeding"}}'),
('only_good_things', null, 'Only Good Things', 'You are thinking. It takes a while. Ink: 10% more damage; the foe hits 15% softer for 3 turns; it leaves Cursed, whatever the page says.', 33, 0, 133, 'subclass', 'epitaphist', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"opens":"cursed","weak":[0.15,3]}}'),
('a_large_stone', null, 'A Large Stone', 'There is room for one more. It was cheaper that way. Ink: 25% more damage; 1.7 times the damage on a foe under 35% HP.', 40, 0, 140, 'subclass', 'epitaphist', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.25,"exec":[0.35,1.7]}}'),
('hush_now', null, 'Hush Now', 'It works on bears. You have a bear to thank for the scar. Ink: the foe hits 18% softer for 3 turns; you heal 3% of max HP.', 20, 0, 120, 'subclass', 'lullabist', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"weak":[0.18,3],"heal":0.03}}'),
('warm_milk', null, 'Warm Milk', 'You stir the ink with it. Do not drink from the wrong cup. Ink: you heal 12% of max HP.', 26, 0, 126, 'subclass', 'lullabist', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"heal":0.12}}'),
('the_ninth_sheep', null, 'The Ninth Sheep', 'It looks back. The foe loses count. Ink: the foe misses its next attack; ready 2 turns later.', 33, 0, 133, 'subclass', 'lullabist', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"stun":1,"cd":2}}'),
('the_hundredth_verse', null, 'The Hundredth Verse', 'Nobody has ever heard the end of it awake. Ink: 10% more damage; 30% of your attack more every turn for 4 turns; you heal 6% of max HP.', 40, 0, 140, 'subclass', 'lullabist', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"dot":[0.3,4],"heal":0.06}}'),
('chalk', null, 'Chalk', 'It washes off. By then everybody has read it. Ink: 10% more damage; ready 1 turn sooner.', 20, 0, 120, 'subclass', 'wallscribbler', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"cd":-1}}'),
('somebody_is_coming', null, 'Somebody Is Coming', 'You write faster. The letters get their coats on. Ink: the blow comes in 3 parts and is 25% stronger in all.', 26, 0, 126, 'subclass', 'wallscribbler', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"hits":[3,0.25]}}'),
('somebody_was_here', null, 'Somebody Was Here', 'It is not signed. It is under the foe''s own window. Ink: 5% more damage; the foe takes 12% more damage for 3 turns; it leaves Marked, whatever the page says.', 33, 0, 133, 'subclass', 'wallscribbler', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.05,"opens":"marked","mark":[0.12,3]}}'),
('three_storeys_high', null, 'Three Storeys High', 'You can read it from the next town. They have complained. Ink: 20% more damage; it is always a critical hit.', 40, 0, 140, 'subclass', 'wallscribbler', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.2,"crit":1}}'),
('scented_ink', null, 'Scented Ink', 'Violets. Under the violets: something else. Ink: 5% more damage; you heal 7% of max HP.', 20, 0, 120, 'subclass', 'love_letterist', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"heal":0.07,"dmg":0.05}}'),
('sealed_with_wax', null, 'Sealed with Wax', 'The foe is polite. It does not open other people''s letters. Ink: 10% more damage; the foe cannot use special moves for 2 turns.', 26, 0, 126, 'subclass', 'love_letterist', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"seal":2}}'),
('with_all_my_heart', null, 'With All My Heart', 'It says so at the bottom. The heart was not asked. Ink: 10% more damage; you drain 30% of the damage as HP.', 33, 0, 133, 'subclass', 'love_letterist', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"drain":0.3}}'),
('no_answer_came', null, 'No Answer Came', 'So you wrote again. This time with the other end. Ink: 35% more damage; you heal 5% of max HP; it leaves Bleeding, whatever the page says.', 40, 0, 140, 'subclass', 'love_letterist', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.35,"opens":"bleeding","heal":0.05}}'),
('a_splash_of_something', null, 'A Splash of Something', 'You did not write that part. It was the best part. Ink: chance decides how much of the damage lands, from 70% to 170%.', 20, 0, 120, 'subclass', 'nonsensist', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"luck":[0.7,1.7]}}'),
('upside_down', null, 'Upside Down', 'The foe turns round to read it. That was the plan. Ink: 20% more damage; it leaves Off balance, whatever the page says.', 26, 0, 126, 'subclass', 'nonsensist', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.2,"opens":"offbalance"}}'),
('retteb_sdrawkcab', null, 'Retteb Sdrawkcab', 'Read it aloud. Better not twice. Ink: 10% more damage; it rhymes with everything; ready 1 turn sooner.', 33, 0, 133, 'subclass', 'nonsensist', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"rhymes":1,"cd":-1}}'),
('and_then_a_spoon', null, 'And Then a Spoon', 'Nobody knows what the spoon means. Everybody is afraid of it. Ink: chance decides how much of the damage lands, from 60% to 240%.', 40, 0, 140, 'subclass', 'nonsensist', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"luck":[0.6,2.4]}}'),
('see_below', null, 'See Below', 'The foe looks down. There is a small number on its foot. Ink: 5% more damage; 1 Word more in your sentence.', 20, 0, 120, 'subclass', 'footnoter', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"word":1,"dmg":0.05}}'),
('very_small_print', null, 'Very Small Print', 'It is all in there. You only had to read it. Ink: 15% more damage; it ignores resistances.', 26, 0, 126, 'subclass', 'footnoter', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.15,"pierce":1}}'),
('ibidem', null, 'Ibidem', 'It means: in the same place. It hurts in the same place. Ink: 15% more damage; your sentence goes on even if there is nothing to read.', 33, 0, 133, 'subclass', 'footnoter', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.15,"thread":1}}'),
('volume_nine_index', null, 'Volume Nine: Index', 'You drop it. It is the way it was meant to be used. Ink: 30% more damage; 1 Correction more on the foe.', 40, 0, 140, 'subclass', 'footnoter', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.3,"stain":1}}'),
('black_bar', null, 'Black Bar', 'It goes over the eyes. It also goes over the mouth. Ink: 10% more damage; the foe cannot use special moves for 3 turns.', 20, 0, 120, 'subclass', 'censor', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"seal":3}}'),
('improper', null, 'Improper', 'You read it six times to be sure. Ink: 5% more damage; the foe hits 20% softer for 3 turns.', 26, 0, 126, 'subclass', 'censor', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.05,"weak":[0.2,3]}}'),
('for_your_own_good', null, 'For Your Own Good', 'You always say so. Once it was even true. Ink: you gain a shield of 15% of max HP.', 33, 0, 133, 'subclass', 'censor', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"shield":0.15}}'),
('the_whole_page', null, 'The Whole Page', 'It is easier than finding the word. Ink: 15% more damage; the foe forgets the move it has announced; ready 2 turns later.', 40, 0, 140, 'subclass', 'censor', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.15,"voids":1,"cd":2}}'),
('from_a_to_c', null, 'From A to C', 'The other volumes are heavier. Ink: 12% more damage; you recover 4% of mana.', 20, 0, 120, 'subclass', 'lexicographer', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.12,"mana":0.04}}'),
('see_also', null, 'See Also', 'It sends the foe from one page to the next. It gets dizzy. Ink: the foe takes 16% more damage for 3 turns.', 26, 0, 126, 'subclass', 'lexicographer', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"mark":[0.16,3]}}'),
('the_exact_meaning', null, 'The Exact Meaning', 'Pain, noun. See: you. Ink: 10% more damage; it is always a critical hit.', 33, 0, 133, 'subclass', 'lexicographer', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"crit":1}}'),
('every_word_there_is', null, 'Every Word There Is', 'In order. It takes the foe a moment to see where this is going. Ink: 10% more damage; 8% more damage for each Word of your sentence.', 40, 0, 140, 'subclass', 'lexicographer', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.1,"held":0.08}}'),
('in_three_copies', null, 'In Three Copies', 'One for the foe, one for the files, one for the wound. Ink: the blow comes in 3 parts and is 15% stronger in all.', 20, 0, 120, 'subclass', 'formfiller', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"hits":[3,0.15]}}'),
('stamp_here', null, 'Stamp Here', 'You stamp it. Then you stamp the paper. Ink: 5% more damage; you gain a shield of 12% of max HP.', 26, 0, 126, 'subclass', 'formfiller', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"shield":0.12,"dmg":0.05}}'),
('closed_until_thursday', null, 'Closed Until Thursday', 'The foe stands there with its axe and does not know what to say. Ink: 5% more damage; the foe misses its next attack; ready 2 turns later.', 33, 0, 133, 'subclass', 'formfiller', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"stun":1,"cd":2,"dmg":0.05}}'),
('a_form_for_forms', null, 'A Form for Forms', 'You need two of them to ask for the third. Ink: you heal 6% of max HP; you gain a shield of 12% of max HP; 1 Correction more on the foe.', 40, 0, 140, 'subclass', 'formfiller', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"shield":0.12,"heal":0.06,"stain":1}}'),
('borrowed_lines', null, 'Borrowed Lines', 'They were lying around in a book. Ink: 5% more damage; you recover 6% of mana.', 20, 0, 120, 'subclass', 'plagiarist', 'support', 0, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.05,"mana":0.06}}'),
('slightly_changed', null, 'Slightly Changed', 'You moved a comma. It is yours now. Ink: the blow comes in 2 parts and is 25% stronger in all.', 26, 0, 126, 'subclass', 'plagiarist', 'support', 0, 2755, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"hits":[2,0.25]}}'),
('that_was_mine', null, 'That Was Mine', 'Whatever the foe does, you did it first. Ink: 5% more damage; until your next turn you answer every blow for 40% of your attack.', 33, 0, 133, 'subclass', 'plagiarist', 'support', 0, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.05,"counter":0.4}}'),
('same_book_new_cover', null, 'Same Book, New Cover', 'The critics liked it better this time. Ink: 20% more damage; 1 Word more in your sentence; ready 1 turn sooner.', 40, 0, 140, 'subclass', 'plagiarist', 'support', 0, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"ink":{"dmg":0.2,"cd":-1,"word":1}}'),
('wr_1', 'unwritten', 'Page 1', 'It is empty. It is waiting for you to begin.', 1, 5, 20, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":1}'),
('wr_2', 'unwritten', 'Page 2', 'It is empty. It is waiting for you to begin.', 1, 5, 21, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":2}'),
('wr_3', 'unwritten', 'Page 3', 'It is empty. It is waiting for you to begin.', 3, 5, 22, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":3}'),
('wr_4', 'unwritten', 'Page 4', 'It is empty. It is waiting for you to begin.', 6, 5, 23, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":4}'),
('wr_5', 'unwritten', 'Page 5', 'It is empty. It is waiting for you to begin.', 10, 5, 24, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":5}'),
('wr_6', 'unwritten', 'Page 6', 'It is empty. It is waiting for you to begin.', 14, 5, 25, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":6}'),
('wr_7', 'unwritten', 'Page 7', 'It is empty. It is waiting for you to begin.', 18, 5, 26, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":7}'),
('wr_8', 'unwritten', 'Page 8', 'It is empty. It is waiting for you to begin.', 23, 5, 27, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":8}'),
('wr_9', 'unwritten', 'Page 9', 'It is empty. It is waiting for you to begin.', 28, 5, 28, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":9}'),
('wr_10', 'unwritten', 'Page 10', 'It is empty. It is waiting for you to begin.', 34, 5, 29, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":10}'),
('wr_11', 'unwritten', 'Page 11', 'It is empty. It is waiting for you to begin.', 40, 5, 30, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":11}'),
('wr_12', 'unwritten', 'Page 12', 'It is empty. It is waiting for you to begin.', 46, 5, 31, 'page', null, 'magic', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0, null, '{"page":12}'),
('refrain', 'unwritten', 'Refrain', 'Everybody knows it by now. Even the foe hums along. The last skill you wrote and used happens once more, at 60%, and it always rhymes. It costs no mana and no turn.', 10, 6, 190, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, 'rhymester', '{"refrain":1}'),
('strike_it_out', 'unwritten', 'Strike It Out', 'One long red line. It goes through the foe, mainly. Only with 3 Corrections or more on the foe. All of them land at once, each for 35% of your attack, and the foe forgets the move it has announced. It costs no turn.', 10, 6, 191, 'kit', null, 'support', 0, 0, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0, 'proofreader', '{"strikes":1}')
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, sort = excluded.sort, scope = excluded.scope, subclass = excluded.subclass, kind = excluded.kind, mana = excluded.mana, unlock_gold = excluded.unlock_gold, tome = excluded.tome, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, skill_points = excluded.skill_points, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, role = excluded.role, fx = excluded.fx;

-- Masteries (24)

insert into public.masteries (id, class, subclass, name, effects, sort) values
('m_reads_while_walking', 'unwritten', null, 'Reads While Walking', '{"atk_pct":0.08,"skill_pct":0.08}', 0),
('m_eats_at_the_desk', 'unwritten', null, 'Eats at the Desk', '{"hp_pct":0.12,"heal_power":0.08}', 1),
('m_writes_in_the_dark', 'unwritten', null, 'Writes in the Dark', '{"skill_pct":0.14,"crit":0.03,"def_pct":-0.06}', 2),
('m_sells_old_paper', 'unwritten', null, 'Sells Old Paper', '{"loot_pct":0.3,"gold_pct":0.15,"xp_pct":0.08}', 3),
('m_knows_everybodys_dates', 'unwritten', 'epitaphist', 'Knows Everybody''s Dates', '{"crit_dmg":0.16,"skill_pct":0.04}', 4),
('m_dust_on_the_sleeves', 'unwritten', 'epitaphist', 'Dust on the Sleeves', '{"skill_pct":0.1,"hp_pct":0.05}', 5),
('m_stocking_feet', 'unwritten', 'lullabist', 'Stocking Feet', '{"weaken":0.08,"dodge":0.02}', 6),
('m_a_voice_like_a_blanket', 'unwritten', 'lullabist', 'A Voice Like a Blanket', '{"hp_pct":0.1,"heal_power":0.06}', 7),
('m_paint_on_the_boots', 'unwritten', 'wallscribbler', 'Paint on the Boots', '{"crit":0.03,"dodge":0.02}', 8),
('m_knows_every_roof', 'unwritten', 'wallscribbler', 'Knows Every Roof', '{"double_strike":0.04,"crit":0.02}', 9),
('m_a_drawer_full_of_ribbons', 'unwritten', 'love_letterist', 'A Drawer Full of Ribbons', '{"heal_power":0.1,"hp_pct":0.05}', 10),
('m_eyes_red_from_writing', 'unwritten', 'love_letterist', 'Eyes Red from Writing', '{"lifesteal":0.03,"skill_pct":0.05}', 11),
('m_seven_hats', 'unwritten', 'nonsensist', 'Seven Hats', '{"crit_dmg":0.18,"crit":0.01}', 12),
('m_agrees_with_the_furniture', 'unwritten', 'nonsensist', 'Agrees with the Furniture', '{"skill_pct":0.1,"res_all":0.02}', 13),
('m_reads_the_back_first', 'unwritten', 'footnoter', 'Reads the Back First', '{"skill_pct":0.1,"res_all":0.02}', 14),
('m_three_pairs_of_glasses', 'unwritten', 'footnoter', 'Three Pairs of Glasses', '{"spen":0.05,"crit":0.02}', 15),
('m_a_desk_with_a_lock', 'unwritten', 'censor', 'A Desk with a Lock', '{"def_pct":0.1,"hp_pct":0.05}', 16),
('m_has_read_the_bad_parts', 'unwritten', 'censor', 'Has Read the Bad Parts', '{"weaken":0.08,"skill_pct":0.04}', 17),
('m_sleeps_on_volume_four', 'unwritten', 'lexicographer', 'Sleeps on Volume Four', '{"res_all":0.05,"hp_pct":0.04}', 18),
('m_always_has_the_word', 'unwritten', 'lexicographer', 'Always Has the Word', '{"spen":0.05,"skill_pct":0.05}', 19),
('m_closed_for_lunch', 'unwritten', 'formfiller', 'Closed for Lunch', '{"hp_pct":0.1,"regen":0.004}', 20),
('m_the_right_window', 'unwritten', 'formfiller', 'The Right Window', '{"def_pct":0.1,"thorns":0.08}', 21),
('m_two_libraries_no_card', 'unwritten', 'plagiarist', 'Two Libraries, No Card', '{"double_strike":0.05,"skill_pct":0.03}', 22),
('m_a_good_memory_for_pages', 'unwritten', 'plagiarist', 'A Good Memory for Pages', '{"lifesteal":0.03,"hp_pct":0.05}', 23)
on conflict (id) do update set class = excluded.class, subclass = excluded.subclass, name = excluded.name, effects = excluded.effects, sort = excluded.sort;

-- The trees (192)

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow) values
('b_rhymester_root', null, 1, 0, 'Rhymester', 'It does not have to be good. It has to rhyme.', 'multi', 0, 1, 'branch', 'Rhymester', 'start', 0, 905, '{}', null, 10, null, 'rhymester', '{}', null, null, null, null, null, null),
('b_rhymester_t1', null, 1, 1, 'Rhymester', null, 'multi', 0, 1, 'branch', 'Rhymester', 'minor', 0, 745, '{b_rhymester_root}', null, 10, null, 'rhymester', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_rhymester_t2', null, 1, 2, 'Reads While Walking', null, 'multi', 0, 1, 'branch', 'Rhymester', 'notable', 0, 625, '{b_rhymester_t1}', null, 10, null, 'rhymester', '{"atk_pct":0.04,"skill_pct":0.04}', 'm_reads_while_walking', null, null, null, null, null),
('b_rhymester_fork_a', null, 1, 3, 'A Rhyme for Everything', 'Even for "month". It took a year.', 'multi', 0, 1, 'branch', 'Rhymester', 'fork', -33, 475, '{b_rhymester_t2}', null, 12, null, 'rhymester', '{"rhyme:dmg":0.1}', null, null, null, null, 'b_rhymester_fork', null),
('b_rhymester_fork_b', null, 1, 4, 'Now All Together', 'The foe comes in too early. They always do.', 'multi', 0, 1, 'branch', 'Rhymester', 'fork', 33, 475, '{b_rhymester_t2}', null, 12, null, 'rhymester', '{"refrain:dmg":0.2}', null, null, null, null, 'b_rhymester_fork', null),
('b_rhymester_fork', null, 1, 5, 'Rhymester', null, 'multi', 0, 1, 'branch', 'Rhymester', 'minor', 0, 335, '{b_rhymester_t2,b_rhymester_fork_a,b_rhymester_fork_b}', null, 10, null, 'rhymester', '{"res_all":0.02,"skill_pct":0.04}', null, null, null, null, null, null),
('b_rhymester_m_eats_at_the_desk', null, 1, 6, 'Eats at the Desk', null, 'multi', 0, 1, 'branch', 'Rhymester', 'notable', -350, 635, '{b_rhymester_t1}', null, 10, null, 'rhymester', '{"hp_pct":0.06,"heal_power":0.04}', 'm_eats_at_the_desk', null, null, null, null, null),
('b_rhymester_m_writes_in_the_dark', null, 1, 7, 'Writes in the Dark', null, 'multi', 0, 1, 'branch', 'Rhymester', 'curse', 355, 530, '{b_rhymester_t2}', null, 15, null, 'rhymester', '{"skill_pct":0.07,"crit":0.015,"def_pct":-0.03}', 'm_writes_in_the_dark', null, null, null, null, null),
('b_rhymester_m_sells_old_paper', null, 1, 8, 'Sells Old Paper', null, 'multi', 0, 1, 'branch', 'Rhymester', 'notable', -355, 390, '{b_rhymester_t2}', null, 25, null, 'rhymester', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_sells_old_paper', null, null, null, null, null),
('b_rhymester_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Rhymester', 'graft', 350, 370, '{b_rhymester_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'rhymester', '{}', null, null, null, null, null, null),
('b_rhymester_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Rhymester', 'minor', 0, 1090, '{b_rhymester_root}', null, 40, null, 'rhymester', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_rhymester_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Rhymester', 'notable', -270, 1190, '{b_rhymester_d1}', null, 44, null, 'rhymester', '{"atk_pct":0.032,"skill_pct":0.032}', null, null, null, null, null, null),
('b_rhymester_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Rhymester', 'minor', -450, 1262, '{b_rhymester_d2}', null, 48, null, 'rhymester', '{"hp_pct":0.04,"skill_pct":0.03}', null, null, null, null, null, null),
('b_rhymester_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Rhymester', 'notable', -640, 1300, '{b_rhymester_d3}', null, 55, null, 'rhymester', '{"atk_pct":0.04,"skill_pct":0.04}', null, null, null, null, null, null),
('b_rhymester_combo', null, 1, 14, 'The Same Again, Louder', 'The critics were against it. You were louder.', 'multi', 0, 1, 'branch', 'Rhymester', 'combo', 270, 1190, '{b_rhymester_d1}', null, 40, null, 'rhymester', '{"combo:dmg":0.05,"rhyme:dmg":0.03}', null, null, null, null, null, null),
('b_rhymester_curse', null, 1, 15, 'Cannot Stop Rhyming', 'Your friends have asked you to. Your friends live elsewhere now.', 'multi', 0, 1, 'branch', 'Rhymester', 'curse', 620, 1290, '{b_rhymester_combo}', null, 50, null, 'rhymester', '{"rhyme:dmg":0.1,"refrain:dmg":0.2,"hp_pct":-0.12}', null, null, null, null, null, null),
('epitaphist_fork_a', 'epitaphist', 1, 16, 'Short and True', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'fork', -511, 320, '{b_rhymester_fork}', 'epitaphist', 20, null, 'rhymester', '{"read:dmg":0.1}', null, null, null, null, 'epitaphist_fork', null),
('epitaphist_fork_b', 'epitaphist', 1, 17, 'Long and Kind', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'fork', -445, 320, '{b_rhymester_fork}', 'epitaphist', 20, null, 'rhymester', '{"words:max":1}', null, null, null, null, 'epitaphist_fork', null),
('epitaphist_n0', 'epitaphist', 1, 18, 'Epitaphist', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -814, 247, '{b_rhymester_fork,epitaphist_fork_a,epitaphist_fork_b}', 'epitaphist', 20, null, 'rhymester', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('epitaphist_k0', 'epitaphist', 1, 19, 'Epitaphist', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'notable', -1010, 110, '{epitaphist_n0}', 'epitaphist', 20, null, 'rhymester', '{"skill_pct":0.15}', null, 'epitaphist_cap', null, null, null, null),
('epitaphist_n1', 'epitaphist', 1, 20, 'Epitaphist', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -1116, 66, '{epitaphist_k0}', 'epitaphist', 22, null, 'rhymester', '{"skill_pct":0.038}', null, 'epitaphist_cap', null, null, null, null),
('epitaphist_m1', 'epitaphist', 1, 21, 'Knows Everybody''s Dates', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'notable', -1160, -40, '{epitaphist_n1}', 'epitaphist', 20, null, 'rhymester', '{"crit_dmg":0.08,"skill_pct":0.02}', 'm_knows_everybodys_dates', 'epitaphist_cap', null, null, null, null),
('epitaphist_x1', 'epitaphist', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -1116, -146, '{epitaphist_m1}', 'epitaphist', 28, null, 'rhymester', '{"skill_pct":0.06}', null, 'epitaphist_cap', null, null, null, null),
('epitaphist_grow', 'epitaphist', 1, 23, 'Stones with Your Words', 'One of them asks you to correct a letter.', 'multi', 0, 1, 'branch', 'Epitaphist', 'grow', -1010, -190, '{epitaphist_x1}', 'epitaphist', 30, null, 'rhymester', '{"skill_pct":0.08}', null, 'epitaphist_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('epitaphist_x2', 'epitaphist', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -904, -146, '{epitaphist_grow}', 'epitaphist', 32, null, 'rhymester', '{"crit_dmg":0.12}', null, 'epitaphist_cap', null, null, null, null),
('epitaphist_m2', 'epitaphist', 1, 25, 'Dust on the Sleeves', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'notable', -860, -40, '{epitaphist_x2}', 'epitaphist', 25, null, 'rhymester', '{"skill_pct":0.05,"hp_pct":0.025}', 'm_dust_on_the_sleeves', 'epitaphist_cap', null, null, null, null),
('epitaphist_n2', 'epitaphist', 1, 26, 'Epitaphist', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -904, 66, '{epitaphist_m2,epitaphist_k0}', 'epitaphist', 25, null, 'rhymester', '{"crit_dmg":0.088}', null, 'epitaphist_cap', null, null, null, null),
('epitaphist_cap', 'epitaphist', 1, 27, 'And Then There Was Nobody', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'keystone', -1010, -40, '{epitaphist_k0,epitaphist_grow}', 'epitaphist', 35, null, 'rhymester', '{"crit_dmg":0.35}', null, null, '{"read:dmg":0.04}', 8, null, null),
('epitaphist_x3', 'epitaphist', 1, 28, 'Your Own Is Ready', 'You have rewritten it eleven times. It is getting better.', 'multi', 0, 1, 'branch', 'Epitaphist', 'notable', -1010, -308, '{epitaphist_grow}', 'epitaphist', 50, null, 'rhymester', '{"skill_pct":0.08,"crit_dmg":0.14}', null, null, null, null, null, null),
('epitaphist_x4', 'epitaphist', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -1076, -392, '{epitaphist_x3}', 'epitaphist', 55, null, 'rhymester', '{"skill_pct":0.06}', null, null, null, null, null, null),
('epitaphist_x5', 'epitaphist', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Epitaphist', 'minor', -944, -392, '{epitaphist_x3}', 'epitaphist', 60, null, 'rhymester', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('epitaphist_x6', 'epitaphist', 1, 31, 'Last Words, First Edition', 'Signed by the author. The author is late.', 'multi', 0, 1, 'branch', 'Epitaphist', 'keystone', -1010, -482, '{epitaphist_x4,epitaphist_x5}', 'epitaphist', 65, null, 'rhymester', '{"crit_dmg":0.262,"great:dmg":0.03,"words:dmg":0.01}', null, null, null, null, null, null),
('lullabist_fork_a', 'lullabist', 1, 32, 'One More Story', null, 'multi', 0, 1, 'branch', 'Lullabist', 'fork', -314, 58, '{b_rhymester_fork}', 'lullabist', 20, null, 'rhymester', '{"words:heal":0.02}', null, null, null, null, 'lullabist_fork', null),
('lullabist_fork_b', 'lullabist', 1, 33, 'Blow Out the Candle', null, 'multi', 0, 1, 'branch', 'Lullabist', 'fork', -248, 58, '{b_rhymester_fork}', 'lullabist', 20, null, 'rhymester', '{"rhyme:dmg":0.12}', null, null, null, null, 'lullabist_fork', null),
('lullabist_n0', 'lullabist', 1, 34, 'Lullabist', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -476, -231, '{b_rhymester_fork,lullabist_fork_a,lullabist_fork_b}', 'lullabist', 20, null, 'rhymester', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lullabist_k0', 'lullabist', 1, 35, 'Lullabist', null, 'multi', 0, 1, 'branch', 'Lullabist', 'notable', -590, -490, '{lullabist_n0}', 'lullabist', 20, null, 'rhymester', '{"weaken":0.12}', null, 'lullabist_cap', null, null, null, null),
('lullabist_n1', 'lullabist', 1, 36, 'Lullabist', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -696, -534, '{lullabist_k0}', 'lullabist', 22, null, 'rhymester', '{"weaken":0.03}', null, 'lullabist_cap', null, null, null, null),
('lullabist_m1', 'lullabist', 1, 37, 'Stocking Feet', null, 'multi', 0, 1, 'branch', 'Lullabist', 'notable', -740, -640, '{lullabist_n1}', 'lullabist', 20, null, 'rhymester', '{"weaken":0.04,"dodge":0.01}', 'm_stocking_feet', 'lullabist_cap', null, null, null, null),
('lullabist_x1', 'lullabist', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -696, -746, '{lullabist_m1}', 'lullabist', 28, null, 'rhymester', '{"weaken":0.048}', null, 'lullabist_cap', null, null, null, null),
('lullabist_grow', 'lullabist', 1, 39, 'Nights Without a Nightmare', 'The nightmares come to you now. They want the second verse.', 'multi', 0, 1, 'branch', 'Lullabist', 'grow', -590, -790, '{lullabist_x1}', 'lullabist', 30, null, 'rhymester', '{"hp_pct":0.09}', null, 'lullabist_cap', null, null, null, '{"deed":"night","goal":60,"steps":10}'),
('lullabist_x2', 'lullabist', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -484, -746, '{lullabist_grow}', 'lullabist', 32, null, 'rhymester', '{"hp_pct":0.06}', null, 'lullabist_cap', null, null, null, null),
('lullabist_m2', 'lullabist', 1, 41, 'A Voice Like a Blanket', null, 'multi', 0, 1, 'branch', 'Lullabist', 'notable', -440, -640, '{lullabist_x2}', 'lullabist', 25, null, 'rhymester', '{"hp_pct":0.05,"heal_power":0.03}', 'm_a_voice_like_a_blanket', 'lullabist_cap', null, null, null, null),
('lullabist_n2', 'lullabist', 1, 42, 'Lullabist', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -484, -534, '{lullabist_m2,lullabist_k0}', 'lullabist', 25, null, 'rhymester', '{"hp_pct":0.05}', null, 'lullabist_cap', null, null, null, null),
('lullabist_cap', 'lullabist', 1, 43, 'Sleep, My Darling, Sleep', null, 'multi', 0, 1, 'branch', 'Lullabist', 'keystone', -590, -640, '{lullabist_k0,lullabist_grow}', 'lullabist', 35, null, 'rhymester', '{"hp_pct":0.2}', null, null, '{"words:heal":0.003}', 8, null, null),
('lullabist_x3', 'lullabist', 1, 44, 'They Asked for It Again', 'In their sleep. You found that touching.', 'multi', 0, 1, 'branch', 'Lullabist', 'notable', -590, -908, '{lullabist_grow}', 'lullabist', 50, null, 'rhymester', '{"weaken":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('lullabist_x4', 'lullabist', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -656, -992, '{lullabist_x3}', 'lullabist', 55, null, 'rhymester', '{"weaken":0.048}', null, null, null, null, null, null),
('lullabist_x5', 'lullabist', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lullabist', 'minor', -524, -992, '{lullabist_x3}', 'lullabist', 60, null, 'rhymester', '{"hp_pct":0.06}', null, null, null, null, null, null),
('lullabist_x6', 'lullabist', 1, 47, 'The Dragon Snores', 'It took four nights. You are very tired yourself.', 'multi', 0, 1, 'branch', 'Lullabist', 'keystone', -590, -1082, '{lullabist_x4,lullabist_x5}', 'lullabist', 65, null, 'rhymester', '{"hp_pct":0.15,"words:heal":0.012,"refrain:dmg":0.15}', null, null, null, null, null, null),
('wallscribbler_fork_a', 'wallscribbler', 1, 48, 'A Bigger Wall', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'fork', -33, -64, '{b_rhymester_fork}', 'wallscribbler', 20, null, 'rhymester', '{"words:max":1}', null, null, null, null, 'wallscribbler_fork', null),
('wallscribbler_fork_b', 'wallscribbler', 1, 49, 'A Blank Wall', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'fork', 33, -64, '{b_rhymester_fork}', 'wallscribbler', 20, null, 'rhymester', '{"blank:dmg":0.2}', null, null, null, null, 'wallscribbler_fork', null),
('wallscribbler_n0', 'wallscribbler', 1, 50, 'Wallscribbler', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', 0, -420, '{b_rhymester_fork,wallscribbler_fork_a,wallscribbler_fork_b}', 'wallscribbler', 20, null, 'rhymester', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('wallscribbler_k0', 'wallscribbler', 1, 51, 'Wallscribbler', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'notable', 0, -700, '{wallscribbler_n0}', 'wallscribbler', 20, null, 'rhymester', '{"crit":0.06}', null, 'wallscribbler_cap', null, null, null, null),
('wallscribbler_n1', 'wallscribbler', 1, 52, 'Wallscribbler', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', -106, -744, '{wallscribbler_k0}', 'wallscribbler', 22, null, 'rhymester', '{"crit":0.015}', null, 'wallscribbler_cap', null, null, null, null),
('wallscribbler_m1', 'wallscribbler', 1, 53, 'Paint on the Boots', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'notable', -150, -850, '{wallscribbler_n1}', 'wallscribbler', 20, null, 'rhymester', '{"crit":0.015,"dodge":0.01}', 'm_paint_on_the_boots', 'wallscribbler_cap', null, null, null, null),
('wallscribbler_x1', 'wallscribbler', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', -106, -956, '{wallscribbler_m1}', 'wallscribbler', 28, null, 'rhymester', '{"crit":0.024}', null, 'wallscribbler_cap', null, null, null, null),
('wallscribbler_grow', 'wallscribbler', 1, 55, 'Walls That Remember', 'One of them has started to answer.', 'multi', 0, 1, 'branch', 'Wallscribbler', 'grow', 0, -1000, '{wallscribbler_x1}', 'wallscribbler', 30, null, 'rhymester', '{"crit":0.05}', null, 'wallscribbler_cap', null, null, null, '{"deed":"crits","goal":500,"steps":10}'),
('wallscribbler_x2', 'wallscribbler', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', 106, -956, '{wallscribbler_grow}', 'wallscribbler', 32, null, 'rhymester', '{"double_strike":0.045}', null, 'wallscribbler_cap', null, null, null, null),
('wallscribbler_m2', 'wallscribbler', 1, 57, 'Knows Every Roof', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'notable', 150, -850, '{wallscribbler_x2}', 'wallscribbler', 25, null, 'rhymester', '{"double_strike":0.02,"crit":0.01}', 'm_knows_every_roof', 'wallscribbler_cap', null, null, null, null),
('wallscribbler_n2', 'wallscribbler', 1, 58, 'Wallscribbler', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', 106, -744, '{wallscribbler_m2,wallscribbler_k0}', 'wallscribbler', 25, null, 'rhymester', '{"double_strike":0.038}', null, 'wallscribbler_cap', null, null, null, null),
('wallscribbler_cap', 'wallscribbler', 1, 59, 'Do Not Write on This Wall', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'keystone', 0, -850, '{wallscribbler_k0,wallscribbler_grow}', 'wallscribbler', 35, null, 'rhymester', '{"double_strike":0.15}', null, null, '{"rhyme:dmg":0.05}', 8, null, null),
('wallscribbler_x3', 'wallscribbler', 1, 60, 'The Mayor''s Horse', 'White, wide and very patient. You had no choice.', 'multi', 0, 1, 'branch', 'Wallscribbler', 'notable', 0, -1118, '{wallscribbler_grow}', 'wallscribbler', 50, null, 'rhymester', '{"crit":0.04,"double_strike":0.08}', null, null, null, null, null, null),
('wallscribbler_x4', 'wallscribbler', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', -66, -1202, '{wallscribbler_x3}', 'wallscribbler', 55, null, 'rhymester', '{"crit":0.024}', null, null, null, null, null, null),
('wallscribbler_x5', 'wallscribbler', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Wallscribbler', 'minor', 66, -1202, '{wallscribbler_x3}', 'wallscribbler', 60, null, 'rhymester', '{"double_strike":0.045}', null, null, null, null, null, null),
('wallscribbler_x6', 'wallscribbler', 1, 63, 'Wet Paint', 'The foe touched it to see. Everybody does.', 'multi', 0, 1, 'branch', 'Wallscribbler', 'keystone', 0, -1292, '{wallscribbler_x4,wallscribbler_x5}', 'wallscribbler', 65, null, 'rhymester', '{"double_strike":0.112,"rewrite:soon":1,"rhyme:dmg":0.06}', null, null, null, null, null, null),
('love_letterist_fork_a', 'love_letterist', 1, 64, 'Every Day a Letter', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'fork', 248, 58, '{b_rhymester_fork}', 'love_letterist', 20, null, 'rhymester', '{"words:heal":0.02}', null, null, null, null, 'love_letterist_fork', null),
('love_letterist_fork_b', 'love_letterist', 1, 65, 'Postscript', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'fork', 314, 58, '{b_rhymester_fork}', 'love_letterist', 20, null, 'rhymester', '{"refrain:dmg":0.25}', null, null, null, null, 'love_letterist_fork', null),
('love_letterist_n0', 'love_letterist', 1, 66, 'Love-Letterist', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 476, -231, '{b_rhymester_fork,love_letterist_fork_a,love_letterist_fork_b}', 'love_letterist', 20, null, 'rhymester', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('love_letterist_k0', 'love_letterist', 1, 67, 'Love-Letterist', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'notable', 590, -490, '{love_letterist_n0}', 'love_letterist', 20, null, 'rhymester', '{"heal_power":0.2}', null, 'love_letterist_cap', null, null, null, null),
('love_letterist_n1', 'love_letterist', 1, 68, 'Love-Letterist', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 484, -534, '{love_letterist_k0}', 'love_letterist', 22, null, 'rhymester', '{"heal_power":0.05}', null, 'love_letterist_cap', null, null, null, null),
('love_letterist_m1', 'love_letterist', 1, 69, 'A Drawer Full of Ribbons', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'notable', 440, -640, '{love_letterist_n1}', 'love_letterist', 20, null, 'rhymester', '{"heal_power":0.05,"hp_pct":0.025}', 'm_a_drawer_full_of_ribbons', 'love_letterist_cap', null, null, null, null),
('love_letterist_x1', 'love_letterist', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 484, -746, '{love_letterist_m1}', 'love_letterist', 28, null, 'rhymester', '{"heal_power":0.08}', null, 'love_letterist_cap', null, null, null, null),
('love_letterist_grow', 'love_letterist', 1, 71, 'Weddings You Are to Blame For', 'You were invited to all of them. You sat at the back and corrected the vows.', 'multi', 0, 1, 'branch', 'Love-Letterist', 'grow', 590, -790, '{love_letterist_x1}', 'love_letterist', 30, null, 'rhymester', '{"heal_power":0.08}', null, 'love_letterist_cap', null, null, null, '{"deed":"party","goal":60,"steps":10}'),
('love_letterist_x2', 'love_letterist', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 696, -746, '{love_letterist_grow}', 'love_letterist', 32, null, 'rhymester', '{"lifesteal":0.02}', null, 'love_letterist_cap', null, null, null, null),
('love_letterist_m2', 'love_letterist', 1, 73, 'Eyes Red from Writing', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'notable', 740, -640, '{love_letterist_x2}', 'love_letterist', 25, null, 'rhymester', '{"lifesteal":0.015,"skill_pct":0.025}', 'm_eyes_red_from_writing', 'love_letterist_cap', null, null, null, null),
('love_letterist_n2', 'love_letterist', 1, 74, 'Love-Letterist', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 696, -534, '{love_letterist_m2,love_letterist_k0}', 'love_letterist', 25, null, 'rhymester', '{"lifesteal":0.023}', null, 'love_letterist_cap', null, null, null, null),
('love_letterist_cap', 'love_letterist', 1, 75, 'Burn After Reading', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'keystone', 590, -640, '{love_letterist_k0,love_letterist_grow}', 'love_letterist', 35, null, 'rhymester', '{"lifesteal":0.09}', null, null, '{"words:heal":0.003}', 8, null, null),
('love_letterist_x3', 'love_letterist', 1, 76, 'She Kept Them All', 'In a box. Under the bed. Under the sword.', 'multi', 0, 1, 'branch', 'Love-Letterist', 'notable', 590, -908, '{love_letterist_grow}', 'love_letterist', 50, null, 'rhymester', '{"heal_power":0.16,"lifesteal":0.04}', null, null, null, null, null, null),
('love_letterist_x4', 'love_letterist', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 524, -992, '{love_letterist_x3}', 'love_letterist', 55, null, 'rhymester', '{"heal_power":0.08}', null, null, null, null, null, null),
('love_letterist_x5', 'love_letterist', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Love-Letterist', 'minor', 656, -992, '{love_letterist_x3}', 'love_letterist', 60, null, 'rhymester', '{"lifesteal":0.02}', null, null, null, null, null, null),
('love_letterist_x6', 'love_letterist', 1, 79, 'Finally, an Answer', 'It is one word. You read it every evening.', 'multi', 0, 1, 'branch', 'Love-Letterist', 'keystone', 590, -1082, '{love_letterist_x4,love_letterist_x5}', 'love_letterist', 65, null, 'rhymester', '{"lifesteal":0.068,"words:heal":0.012,"read:dmg":0.06}', null, null, null, null, null, null),
('nonsensist_fork_a', 'nonsensist', 1, 80, 'It Means Nothing', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'fork', 445, 320, '{b_rhymester_fork}', 'nonsensist', 20, null, 'rhymester', '{"blank:dmg":0.25}', null, null, null, null, 'nonsensist_fork', null),
('nonsensist_fork_b', 'nonsensist', 1, 81, 'It Means Everything', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'fork', 511, 320, '{b_rhymester_fork}', 'nonsensist', 20, null, 'rhymester', '{"great:dmg":0.04}', null, null, null, null, 'nonsensist_fork', null),
('nonsensist_n0', 'nonsensist', 1, 82, 'Nonsensist', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 814, 247, '{b_rhymester_fork,nonsensist_fork_a,nonsensist_fork_b}', 'nonsensist', 20, null, 'rhymester', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('nonsensist_k0', 'nonsensist', 1, 83, 'Nonsensist', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'notable', 1010, 110, '{nonsensist_n0}', 'nonsensist', 20, null, 'rhymester', '{"crit_dmg":0.35}', null, 'nonsensist_cap', null, null, null, null),
('nonsensist_n1', 'nonsensist', 1, 84, 'Nonsensist', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 904, 66, '{nonsensist_k0}', 'nonsensist', 22, null, 'rhymester', '{"crit_dmg":0.088}', null, 'nonsensist_cap', null, null, null, null),
('nonsensist_m1', 'nonsensist', 1, 85, 'Seven Hats', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'notable', 860, -40, '{nonsensist_n1}', 'nonsensist', 20, null, 'rhymester', '{"crit_dmg":0.09,"crit":0.005}', 'm_seven_hats', 'nonsensist_cap', null, null, null, null),
('nonsensist_x1', 'nonsensist', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 904, -146, '{nonsensist_m1}', 'nonsensist', 28, null, 'rhymester', '{"crit_dmg":0.12}', null, 'nonsensist_cap', null, null, null, null),
('nonsensist_grow', 'nonsensist', 1, 87, 'Grown Men Who Wept', 'They could not say why. The spoon knows.', 'multi', 0, 1, 'branch', 'Nonsensist', 'grow', 1010, -190, '{nonsensist_x1}', 'nonsensist', 30, null, 'rhymester', '{"crit_dmg":0.12}', null, 'nonsensist_cap', null, null, null, '{"deed":"crits","goal":400,"steps":8}'),
('nonsensist_x2', 'nonsensist', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 1116, -146, '{nonsensist_grow}', 'nonsensist', 32, null, 'rhymester', '{"skill_pct":0.06}', null, 'nonsensist_cap', null, null, null, null),
('nonsensist_m2', 'nonsensist', 1, 89, 'Agrees with the Furniture', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'notable', 1160, -40, '{nonsensist_x2}', 'nonsensist', 25, null, 'rhymester', '{"skill_pct":0.05,"res_all":0.01}', 'm_agrees_with_the_furniture', 'nonsensist_cap', null, null, null, null),
('nonsensist_n2', 'nonsensist', 1, 90, 'Nonsensist', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 1116, 66, '{nonsensist_m2,nonsensist_k0}', 'nonsensist', 25, null, 'rhymester', '{"skill_pct":0.05}', null, 'nonsensist_cap', null, null, null, null),
('nonsensist_cap', 'nonsensist', 1, 91, 'Twenty-Three Bananas', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'keystone', 1010, -40, '{nonsensist_k0,nonsensist_grow}', 'nonsensist', 35, null, 'rhymester', '{"skill_pct":0.2}', null, null, '{"rhyme:dmg":0.05}', 8, null, null),
('nonsensist_x3', 'nonsensist', 1, 92, 'The Fish Was Right', 'It said so at the time. You wrote it down as a joke.', 'multi', 0, 1, 'branch', 'Nonsensist', 'notable', 1010, -308, '{nonsensist_grow}', 'nonsensist', 50, null, 'rhymester', '{"crit_dmg":0.14,"skill_pct":0.08}', null, null, null, null, null, null),
('nonsensist_x4', 'nonsensist', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 944, -392, '{nonsensist_x3}', 'nonsensist', 55, null, 'rhymester', '{"crit_dmg":0.12}', null, null, null, null, null, null),
('nonsensist_x5', 'nonsensist', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Nonsensist', 'minor', 1076, -392, '{nonsensist_x3}', 'nonsensist', 60, null, 'rhymester', '{"skill_pct":0.06}', null, null, null, null, null, null),
('nonsensist_x6', 'nonsensist', 1, 95, 'The End (Middle)', 'Turn the page. There is no page.', 'multi', 0, 1, 'branch', 'Nonsensist', 'keystone', 1010, -482, '{nonsensist_x4,nonsensist_x5}', 'nonsensist', 65, null, 'rhymester', '{"skill_pct":0.15,"rhyme:dmg":0.08,"words:start":1}', null, null, null, null, null, null),
('b_proofreader_root', null, 1, 0, 'Proofreader', 'There is a mistake on every page. This one has teeth.', 'multi', 0, 1, 'branch', 'Proofreader', 'start', 0, 905, '{}', null, 10, null, 'proofreader', '{}', null, null, null, null, null, null),
('b_proofreader_t1', null, 1, 1, 'Proofreader', null, 'multi', 0, 1, 'branch', 'Proofreader', 'minor', 0, 745, '{b_proofreader_root}', null, 10, null, 'proofreader', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_proofreader_t2', null, 1, 2, 'Reads While Walking', null, 'multi', 0, 1, 'branch', 'Proofreader', 'notable', 0, 625, '{b_proofreader_t1}', null, 10, null, 'proofreader', '{"atk_pct":0.04,"skill_pct":0.04}', 'm_reads_while_walking', null, null, null, null, null),
('b_proofreader_fork_a', null, 1, 3, 'A Sharper Pencil', 'You sharpen it with your eyes closed. It is a kind of prayer.', 'multi', 0, 1, 'branch', 'Proofreader', 'fork', -33, 475, '{b_proofreader_t2}', null, 12, null, 'proofreader', '{"strike:dmg":0.07}', null, null, null, null, 'b_proofreader_fork', null),
('b_proofreader_fork_b', null, 1, 4, 'A Second Reading', 'There were two more. There are always two more.', 'multi', 0, 1, 'branch', 'Proofreader', 'fork', 33, 475, '{b_proofreader_t2}', null, 12, null, 'proofreader', '{"red:max":2}', null, null, null, null, 'b_proofreader_fork', null),
('b_proofreader_fork', null, 1, 5, 'Proofreader', null, 'multi', 0, 1, 'branch', 'Proofreader', 'minor', 0, 335, '{b_proofreader_t2,b_proofreader_fork_a,b_proofreader_fork_b}', null, 10, null, 'proofreader', '{"res_all":0.02,"def_pct":0.04}', null, null, null, null, null, null),
('b_proofreader_m_eats_at_the_desk', null, 1, 6, 'Eats at the Desk', null, 'multi', 0, 1, 'branch', 'Proofreader', 'notable', -350, 635, '{b_proofreader_t1}', null, 10, null, 'proofreader', '{"hp_pct":0.06,"heal_power":0.04}', 'm_eats_at_the_desk', null, null, null, null, null),
('b_proofreader_m_writes_in_the_dark', null, 1, 7, 'Writes in the Dark', null, 'multi', 0, 1, 'branch', 'Proofreader', 'curse', 355, 530, '{b_proofreader_t2}', null, 15, null, 'proofreader', '{"skill_pct":0.07,"crit":0.015,"def_pct":-0.03}', 'm_writes_in_the_dark', null, null, null, null, null),
('b_proofreader_m_sells_old_paper', null, 1, 8, 'Sells Old Paper', null, 'multi', 0, 1, 'branch', 'Proofreader', 'notable', -355, 390, '{b_proofreader_t2}', null, 25, null, 'proofreader', '{"loot_pct":0.15,"gold_pct":0.075,"xp_pct":0.04}', 'm_sells_old_paper', null, null, null, null, null),
('b_proofreader_graft', null, 1, 9, 'Graft', 'A cut, a splint, a little wax. By summer nobody can tell.', 'multi', 0, 1, 'branch', 'Proofreader', 'graft', 350, 370, '{b_proofreader_t2}', null, 45, 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'proofreader', '{}', null, null, null, null, null, null),
('b_proofreader_d1', null, 1, 10, 'Deep Root', null, 'multi', 0, 1, 'branch', 'Proofreader', 'minor', 0, 1090, '{b_proofreader_root}', null, 40, null, 'proofreader', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_proofreader_d2', null, 1, 11, 'Old Lessons', 'The first things you learned are still the truest.', 'multi', 0, 1, 'branch', 'Proofreader', 'notable', -270, 1190, '{b_proofreader_d1}', null, 44, null, 'proofreader', '{"atk_pct":0.032,"skill_pct":0.032}', null, null, null, null, null, null),
('b_proofreader_d3', null, 1, 12, 'Veteran''s Way', null, 'multi', 0, 1, 'branch', 'Proofreader', 'minor', -450, 1262, '{b_proofreader_d2}', null, 48, null, 'proofreader', '{"hp_pct":0.04,"def_pct":0.03}', null, null, null, null, null, null),
('b_proofreader_d4', null, 1, 13, 'Master''s Legacy', 'Your name is said in the halls where you trained.', 'multi', 0, 1, 'branch', 'Proofreader', 'notable', -640, 1300, '{b_proofreader_d3}', null, 55, null, 'proofreader', '{"atk_pct":0.04,"skill_pct":0.04}', null, null, null, null, null, null),
('b_proofreader_combo', null, 1, 14, 'Comma, and Then', 'Everything important comes after it.', 'multi', 0, 1, 'branch', 'Proofreader', 'combo', 270, 1190, '{b_proofreader_d1}', null, 40, null, 'proofreader', '{"combo:dmg":0.05,"red:dmg":0.003}', null, null, null, null, null, null),
('b_proofreader_curse', null, 1, 15, 'All of It Is Wrong', 'The world was not proofread. You lie awake over it.', 'multi', 0, 1, 'branch', 'Proofreader', 'curse', 620, 1290, '{b_proofreader_combo}', null, 50, null, 'proofreader', '{"red:dmg":0.008,"strike:dmg":0.08,"hp_pct":-0.12}', null, null, null, null, null, null),
('footnoter_fork_a', 'footnoter', 1, 16, 'Longer Notes', null, 'multi', 0, 1, 'branch', 'Footnoter', 'fork', -511, 320, '{b_proofreader_fork}', 'footnoter', 20, null, 'proofreader', '{"words:max":1}', null, null, null, null, 'footnoter_fork', null),
('footnoter_fork_b', 'footnoter', 1, 17, 'Notes on the Notes', null, 'multi', 0, 1, 'branch', 'Footnoter', 'fork', -445, 320, '{b_proofreader_fork}', 'footnoter', 20, null, 'proofreader', '{"red:dmg":0.006}', null, null, null, null, 'footnoter_fork', null),
('footnoter_n0', 'footnoter', 1, 18, 'Footnoter', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -814, 247, '{b_proofreader_fork,footnoter_fork_a,footnoter_fork_b}', 'footnoter', 20, null, 'proofreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('footnoter_k0', 'footnoter', 1, 19, 'Footnoter', null, 'multi', 0, 1, 'branch', 'Footnoter', 'notable', -1010, 110, '{footnoter_n0}', 'footnoter', 20, null, 'proofreader', '{"skill_pct":0.15}', null, 'footnoter_cap', null, null, null, null),
('footnoter_n1', 'footnoter', 1, 20, 'Footnoter', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -1116, 66, '{footnoter_k0}', 'footnoter', 22, null, 'proofreader', '{"skill_pct":0.038}', null, 'footnoter_cap', null, null, null, null),
('footnoter_m1', 'footnoter', 1, 21, 'Reads the Back First', null, 'multi', 0, 1, 'branch', 'Footnoter', 'notable', -1160, -40, '{footnoter_n1}', 'footnoter', 20, null, 'proofreader', '{"skill_pct":0.05,"res_all":0.01}', 'm_reads_the_back_first', 'footnoter_cap', null, null, null, null),
('footnoter_x1', 'footnoter', 1, 22, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -1116, -146, '{footnoter_m1}', 'footnoter', 28, null, 'proofreader', '{"skill_pct":0.06}', null, 'footnoter_cap', null, null, null, null),
('footnoter_grow', 'footnoter', 1, 23, 'Pages You Have Finished', 'There is one you never finish. It keeps growing.', 'multi', 0, 1, 'branch', 'Footnoter', 'grow', -1010, -190, '{footnoter_x1}', 'footnoter', 30, null, 'proofreader', '{"skill_pct":0.08}', null, 'footnoter_cap', null, null, null, '{"deed":"combos","goal":300,"steps":10}'),
('footnoter_x2', 'footnoter', 1, 24, 'Tempered', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -904, -146, '{footnoter_grow}', 'footnoter', 32, null, 'proofreader', '{"spen":0.03}', null, 'footnoter_cap', null, null, null, null),
('footnoter_m2', 'footnoter', 1, 25, 'Three Pairs of Glasses', null, 'multi', 0, 1, 'branch', 'Footnoter', 'notable', -860, -40, '{footnoter_x2}', 'footnoter', 25, null, 'proofreader', '{"spen":0.025,"crit":0.01}', 'm_three_pairs_of_glasses', 'footnoter_cap', null, null, null, null),
('footnoter_n2', 'footnoter', 1, 26, 'Footnoter', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -904, 66, '{footnoter_m2,footnoter_k0}', 'footnoter', 25, null, 'proofreader', '{"spen":0.023}', null, 'footnoter_cap', null, null, null, null),
('footnoter_cap', 'footnoter', 1, 27, 'See Page One', null, 'multi', 0, 1, 'branch', 'Footnoter', 'keystone', -1010, -40, '{footnoter_k0,footnoter_grow}', 'footnoter', 35, null, 'proofreader', '{"spen":0.09}', null, null, '{"red:dmg":0.003}', 8, null, null),
('footnoter_x3', 'footnoter', 1, 28, 'A Note in Your Own Hand', 'It says: no. You do not remember writing it.', 'multi', 0, 1, 'branch', 'Footnoter', 'notable', -1010, -308, '{footnoter_grow}', 'footnoter', 50, null, 'proofreader', '{"skill_pct":0.08,"spen":0.05}', null, null, null, null, null, null),
('footnoter_x4', 'footnoter', 1, 29, 'Honed', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -1076, -392, '{footnoter_x3}', 'footnoter', 55, null, 'proofreader', '{"skill_pct":0.06}', null, null, null, null, null, null),
('footnoter_x5', 'footnoter', 1, 30, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Footnoter', 'minor', -944, -392, '{footnoter_x3}', 'footnoter', 60, null, 'proofreader', '{"spen":0.03}', null, null, null, null, null, null),
('footnoter_x6', 'footnoter', 1, 31, 'The Note That Ate the Book', 'It is still hungry. You keep it on the top shelf.', 'multi', 0, 1, 'branch', 'Footnoter', 'keystone', -1010, -482, '{footnoter_x4,footnoter_x5}', 'footnoter', 65, null, 'proofreader', '{"spen":0.068,"words:dmg":0.01,"red:max":1}', null, null, null, null, null, null),
('censor_fork_a', 'censor', 1, 32, 'Not for Children', null, 'multi', 0, 1, 'branch', 'Censor', 'fork', -314, 58, '{b_proofreader_fork}', 'censor', 20, null, 'proofreader', '{"red:soft":0.008}', null, null, null, null, 'censor_fork', null),
('censor_fork_b', 'censor', 1, 33, 'Not for Anybody', null, 'multi', 0, 1, 'branch', 'Censor', 'fork', -248, 58, '{b_proofreader_fork}', 'censor', 20, null, 'proofreader', '{"strike:dmg":0.08}', null, null, null, null, 'censor_fork', null),
('censor_n0', 'censor', 1, 34, 'Censor', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -476, -231, '{b_proofreader_fork,censor_fork_a,censor_fork_b}', 'censor', 20, null, 'proofreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('censor_k0', 'censor', 1, 35, 'Censor', null, 'multi', 0, 1, 'branch', 'Censor', 'notable', -590, -490, '{censor_n0}', 'censor', 20, null, 'proofreader', '{"weaken":0.12}', null, 'censor_cap', null, null, null, null),
('censor_n1', 'censor', 1, 36, 'Censor', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -696, -534, '{censor_k0}', 'censor', 22, null, 'proofreader', '{"weaken":0.03}', null, 'censor_cap', null, null, null, null),
('censor_m1', 'censor', 1, 37, 'A Desk with a Lock', null, 'multi', 0, 1, 'branch', 'Censor', 'notable', -740, -640, '{censor_n1}', 'censor', 20, null, 'proofreader', '{"def_pct":0.05,"hp_pct":0.025}', 'm_a_desk_with_a_lock', 'censor_cap', null, null, null, null),
('censor_x1', 'censor', 1, 38, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -696, -746, '{censor_m1}', 'censor', 28, null, 'proofreader', '{"weaken":0.048}', null, 'censor_cap', null, null, null, null),
('censor_grow', 'censor', 1, 39, 'Things Nobody Will Ever Know', 'You know. It makes you smile in the wrong places.', 'multi', 0, 1, 'branch', 'Censor', 'grow', -590, -790, '{censor_x1}', 'censor', 30, null, 'proofreader', '{"def_pct":0.08}', null, 'censor_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('censor_x2', 'censor', 1, 40, 'Tempered', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -484, -746, '{censor_grow}', 'censor', 32, null, 'proofreader', '{"def_pct":0.05}', null, 'censor_cap', null, null, null, null),
('censor_m2', 'censor', 1, 41, 'Has Read the Bad Parts', null, 'multi', 0, 1, 'branch', 'Censor', 'notable', -440, -640, '{censor_x2}', 'censor', 25, null, 'proofreader', '{"weaken":0.04,"skill_pct":0.02}', 'm_has_read_the_bad_parts', 'censor_cap', null, null, null, null),
('censor_n2', 'censor', 1, 42, 'Censor', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -484, -534, '{censor_m2,censor_k0}', 'censor', 25, null, 'proofreader', '{"def_pct":0.038}', null, 'censor_cap', null, null, null, null),
('censor_cap', 'censor', 1, 43, 'There Was Nothing Here', null, 'multi', 0, 1, 'branch', 'Censor', 'keystone', -590, -640, '{censor_k0,censor_grow}', 'censor', 35, null, 'proofreader', '{"def_pct":0.15}', null, null, '{"red:soft":0.003}', 8, null, null),
('censor_x3', 'censor', 1, 44, 'A Hole in the Newspaper', 'It has your favourite shape by now.', 'multi', 0, 1, 'branch', 'Censor', 'notable', -590, -908, '{censor_grow}', 'censor', 50, null, 'proofreader', '{"weaken":0.08,"def_pct":0.08}', null, null, null, null, null, null),
('censor_x4', 'censor', 1, 45, 'Honed', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -656, -992, '{censor_x3}', 'censor', 55, null, 'proofreader', '{"weaken":0.048}', null, null, null, null, null, null),
('censor_x5', 'censor', 1, 46, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Censor', 'minor', -524, -992, '{censor_x3}', 'censor', 60, null, 'proofreader', '{"def_pct":0.05}', null, null, null, null, null, null),
('censor_x6', 'censor', 1, 47, 'Everything but the Title', 'The title was changed too, just to be safe.', 'multi', 0, 1, 'branch', 'Censor', 'keystone', -590, -1082, '{censor_x4,censor_x5}', 'censor', 65, null, 'proofreader', '{"def_pct":0.112,"red:soft":0.006,"red:max":1}', null, null, null, null, null, null),
('lexicographer_fork_a', 'lexicographer', 1, 48, 'A Rare Word', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'fork', -33, -64, '{b_proofreader_fork}', 'lexicographer', 20, null, 'proofreader', '{"read:dmg":0.1}', null, null, null, null, 'lexicographer_fork', null),
('lexicographer_fork_b', 'lexicographer', 1, 49, 'A Long Word', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'fork', 33, -64, '{b_proofreader_fork}', 'lexicographer', 20, null, 'proofreader', '{"words:dmg":0.012}', null, null, null, null, 'lexicographer_fork', null),
('lexicographer_n0', 'lexicographer', 1, 50, 'Lexicographer', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', 0, -420, '{b_proofreader_fork,lexicographer_fork_a,lexicographer_fork_b}', 'lexicographer', 20, null, 'proofreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('lexicographer_k0', 'lexicographer', 1, 51, 'Lexicographer', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'notable', 0, -700, '{lexicographer_n0}', 'lexicographer', 20, null, 'proofreader', '{"spen":0.08}', null, 'lexicographer_cap', null, null, null, null),
('lexicographer_n1', 'lexicographer', 1, 52, 'Lexicographer', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', -106, -744, '{lexicographer_k0}', 'lexicographer', 22, null, 'proofreader', '{"spen":0.02}', null, 'lexicographer_cap', null, null, null, null),
('lexicographer_m1', 'lexicographer', 1, 53, 'Sleeps on Volume Four', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'notable', -150, -850, '{lexicographer_n1}', 'lexicographer', 20, null, 'proofreader', '{"res_all":0.025,"hp_pct":0.02}', 'm_sleeps_on_volume_four', 'lexicographer_cap', null, null, null, null),
('lexicographer_x1', 'lexicographer', 1, 54, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', -106, -956, '{lexicographer_m1}', 'lexicographer', 28, null, 'proofreader', '{"spen":0.03}', null, 'lexicographer_cap', null, null, null, null),
('lexicographer_grow', 'lexicographer', 1, 55, 'Words Nobody Else Uses', 'You take them out for a walk on Sundays.', 'multi', 0, 1, 'branch', 'Lexicographer', 'grow', 0, -1000, '{lexicographer_x1}', 'lexicographer', 30, null, 'proofreader', '{"spen":0.05}', null, 'lexicographer_cap', null, null, null, '{"deed":"combos","goal":300,"steps":10}'),
('lexicographer_x2', 'lexicographer', 1, 56, 'Tempered', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', 106, -956, '{lexicographer_grow}', 'lexicographer', 32, null, 'proofreader', '{"res_all":0.048}', null, 'lexicographer_cap', null, null, null, null),
('lexicographer_m2', 'lexicographer', 1, 57, 'Always Has the Word', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'notable', 150, -850, '{lexicographer_x2}', 'lexicographer', 25, null, 'proofreader', '{"spen":0.025,"skill_pct":0.025}', 'm_always_has_the_word', 'lexicographer_cap', null, null, null, null),
('lexicographer_n2', 'lexicographer', 1, 58, 'Lexicographer', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', 106, -744, '{lexicographer_m2,lexicographer_k0}', 'lexicographer', 25, null, 'proofreader', '{"res_all":0.03}', null, 'lexicographer_cap', null, null, null, null),
('lexicographer_cap', 'lexicographer', 1, 59, 'The Word for This', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'keystone', 0, -850, '{lexicographer_k0,lexicographer_grow}', 'lexicographer', 35, null, 'proofreader', '{"res_all":0.12}', null, null, '{"read:dmg":0.04}', 8, null, null),
('lexicographer_x3', 'lexicographer', 1, 60, 'Two Meanings', 'The foe picked the wrong one.', 'multi', 0, 1, 'branch', 'Lexicographer', 'notable', 0, -1118, '{lexicographer_grow}', 'lexicographer', 50, null, 'proofreader', '{"spen":0.05,"res_all":0.08}', null, null, null, null, null, null),
('lexicographer_x4', 'lexicographer', 1, 61, 'Honed', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', -66, -1202, '{lexicographer_x3}', 'lexicographer', 55, null, 'proofreader', '{"spen":0.03}', null, null, null, null, null, null),
('lexicographer_x5', 'lexicographer', 1, 62, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Lexicographer', 'minor', 66, -1202, '{lexicographer_x3}', 'lexicographer', 60, null, 'proofreader', '{"res_all":0.048}', null, null, null, null, null, null),
('lexicographer_x6', 'lexicographer', 1, 63, 'The Word After That', 'You always have it. That is what the dictionary is for.', 'multi', 0, 1, 'branch', 'Lexicographer', 'keystone', 0, -1292, '{lexicographer_x4,lexicographer_x5}', 'lexicographer', 65, null, 'proofreader', '{"res_all":0.09,"great:dmg":0.03,"words:max":1}', null, null, null, null, null, null),
('formfiller_fork_a', 'formfiller', 1, 64, 'The Queue', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'fork', 248, 58, '{b_proofreader_fork}', 'formfiller', 20, null, 'proofreader', '{"words:heal":0.02}', null, null, null, null, 'formfiller_fork', null),
('formfiller_fork_b', 'formfiller', 1, 65, 'Out of Order', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'fork', 314, 58, '{b_proofreader_fork}', 'formfiller', 20, null, 'proofreader', '{"red:soft":0.008}', null, null, null, null, 'formfiller_fork', null),
('formfiller_n0', 'formfiller', 1, 66, 'Form-Filler', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 476, -231, '{b_proofreader_fork,formfiller_fork_a,formfiller_fork_b}', 'formfiller', 20, null, 'proofreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('formfiller_k0', 'formfiller', 1, 67, 'Form-Filler', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'notable', 590, -490, '{formfiller_n0}', 'formfiller', 20, null, 'proofreader', '{"def_pct":0.14}', null, 'formfiller_cap', null, null, null, null),
('formfiller_n1', 'formfiller', 1, 68, 'Form-Filler', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 484, -534, '{formfiller_k0}', 'formfiller', 22, null, 'proofreader', '{"def_pct":0.035}', null, 'formfiller_cap', null, null, null, null),
('formfiller_m1', 'formfiller', 1, 69, 'Closed for Lunch', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'notable', 440, -640, '{formfiller_n1}', 'formfiller', 20, null, 'proofreader', '{"hp_pct":0.05,"regen":0.002}', 'm_closed_for_lunch', 'formfiller_cap', null, null, null, null),
('formfiller_x1', 'formfiller', 1, 70, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 484, -746, '{formfiller_m1}', 'formfiller', 28, null, 'proofreader', '{"def_pct":0.05}', null, 'formfiller_cap', null, null, null, null),
('formfiller_grow', 'formfiller', 1, 71, 'Forms in the Cellar', 'Somebody lives down there. They have a permit.', 'multi', 0, 1, 'branch', 'Form-Filler', 'grow', 590, -790, '{formfiller_x1}', 'formfiller', 30, null, 'proofreader', '{"hp_pct":0.09}', null, 'formfiller_cap', null, null, null, '{"deed":"long","goal":120,"steps":10}'),
('formfiller_x2', 'formfiller', 1, 72, 'Tempered', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 696, -746, '{formfiller_grow}', 'formfiller', 32, null, 'proofreader', '{"hp_pct":0.06}', null, 'formfiller_cap', null, null, null, null),
('formfiller_m2', 'formfiller', 1, 73, 'The Right Window', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'notable', 740, -640, '{formfiller_x2}', 'formfiller', 25, null, 'proofreader', '{"def_pct":0.05,"thorns":0.04}', 'm_the_right_window', 'formfiller_cap', null, null, null, null),
('formfiller_n2', 'formfiller', 1, 74, 'Form-Filler', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 696, -534, '{formfiller_m2,formfiller_k0}', 'formfiller', 25, null, 'proofreader', '{"hp_pct":0.05}', null, 'formfiller_cap', null, null, null, null),
('formfiller_cap', 'formfiller', 1, 75, 'Rejected', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'keystone', 590, -640, '{formfiller_k0,formfiller_grow}', 'formfiller', 35, null, 'proofreader', '{"hp_pct":0.2}', null, null, '{"red:soft":0.003}', 8, null, null),
('formfiller_x3', 'formfiller', 1, 76, 'Signature Missing', 'It is always yours.', 'multi', 0, 1, 'branch', 'Form-Filler', 'notable', 590, -908, '{formfiller_grow}', 'formfiller', 50, null, 'proofreader', '{"def_pct":0.08,"hp_pct":0.08}', null, null, null, null, null, null),
('formfiller_x4', 'formfiller', 1, 77, 'Honed', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 524, -992, '{formfiller_x3}', 'formfiller', 55, null, 'proofreader', '{"def_pct":0.05}', null, null, null, null, null, null),
('formfiller_x5', 'formfiller', 1, 78, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Form-Filler', 'minor', 656, -992, '{formfiller_x3}', 'formfiller', 60, null, 'proofreader', '{"hp_pct":0.06}', null, null, null, null, null, null),
('formfiller_x6', 'formfiller', 1, 79, 'Office of Everything', 'Second floor. The stairs are on the third.', 'multi', 0, 1, 'branch', 'Form-Filler', 'keystone', 590, -1082, '{formfiller_x4,formfiller_x5}', 'formfiller', 65, null, 'proofreader', '{"hp_pct":0.15,"words:heal":0.012,"red:max":1}', null, null, null, null, null, null),
('plagiarist_fork_a', 'plagiarist', 1, 80, 'Whole Chapters', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'fork', 445, 320, '{b_proofreader_fork}', 'plagiarist', 20, null, 'proofreader', '{"words:dmg":0.012}', null, null, null, null, 'plagiarist_fork', null),
('plagiarist_fork_b', 'plagiarist', 1, 81, 'Just the Good Parts', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'fork', 511, 320, '{b_proofreader_fork}', 'plagiarist', 20, null, 'proofreader', '{"read:dmg":0.1}', null, null, null, null, 'plagiarist_fork', null),
('plagiarist_n0', 'plagiarist', 1, 82, 'Plagiarist', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 814, 247, '{b_proofreader_fork,plagiarist_fork_a,plagiarist_fork_b}', 'plagiarist', 20, null, 'proofreader', '{"hp_pct":0.03,"res_all":0.01}', null, null, null, null, null, null),
('plagiarist_k0', 'plagiarist', 1, 83, 'Plagiarist', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'notable', 1010, 110, '{plagiarist_n0}', 'plagiarist', 20, null, 'proofreader', '{"double_strike":0.12}', null, 'plagiarist_cap', null, null, null, null),
('plagiarist_n1', 'plagiarist', 1, 84, 'Plagiarist', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 904, 66, '{plagiarist_k0}', 'plagiarist', 22, null, 'proofreader', '{"double_strike":0.03}', null, 'plagiarist_cap', null, null, null, null),
('plagiarist_m1', 'plagiarist', 1, 85, 'Two Libraries, No Card', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'notable', 860, -40, '{plagiarist_n1}', 'plagiarist', 20, null, 'proofreader', '{"double_strike":0.025,"skill_pct":0.015}', 'm_two_libraries_no_card', 'plagiarist_cap', null, null, null, null),
('plagiarist_x1', 'plagiarist', 1, 86, 'Seasoned', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 904, -146, '{plagiarist_m1}', 'plagiarist', 28, null, 'proofreader', '{"double_strike":0.045}', null, 'plagiarist_cap', null, null, null, null),
('plagiarist_grow', 'plagiarist', 1, 87, 'Books with Your Name In', 'It is under somebody else''s name. In pencil.', 'multi', 0, 1, 'branch', 'Plagiarist', 'grow', 1010, -190, '{plagiarist_x1}', 'plagiarist', 30, null, 'proofreader', '{"double_strike":0.05}', null, 'plagiarist_cap', null, null, null, '{"deed":"wins","goal":400,"steps":10}'),
('plagiarist_x2', 'plagiarist', 1, 88, 'Tempered', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 1116, -146, '{plagiarist_grow}', 'plagiarist', 32, null, 'proofreader', '{"lifesteal":0.02}', null, 'plagiarist_cap', null, null, null, null),
('plagiarist_m2', 'plagiarist', 1, 89, 'A Good Memory for Pages', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'notable', 1160, -40, '{plagiarist_x2}', 'plagiarist', 25, null, 'proofreader', '{"lifesteal":0.015,"hp_pct":0.025}', 'm_a_good_memory_for_pages', 'plagiarist_cap', null, null, null, null),
('plagiarist_n2', 'plagiarist', 1, 90, 'Plagiarist', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 1116, 66, '{plagiarist_m2,plagiarist_k0}', 'plagiarist', 25, null, 'proofreader', '{"lifesteal":0.023}', null, 'plagiarist_cap', null, null, null, null),
('plagiarist_cap', 'plagiarist', 1, 91, 'You Read It Here First', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'keystone', 1010, -40, '{plagiarist_k0,plagiarist_grow}', 'plagiarist', 35, null, 'proofreader', '{"lifesteal":0.09}', null, null, '{"words:dmg":0.004}', 8, null, null),
('plagiarist_x3', 'plagiarist', 1, 92, 'The Author Is Pleased', 'He came to say so. He brought a stick.', 'multi', 0, 1, 'branch', 'Plagiarist', 'notable', 1010, -308, '{plagiarist_grow}', 'plagiarist', 50, null, 'proofreader', '{"double_strike":0.08,"lifesteal":0.04}', null, null, null, null, null, null),
('plagiarist_x4', 'plagiarist', 1, 93, 'Honed', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 944, -392, '{plagiarist_x3}', 'plagiarist', 55, null, 'proofreader', '{"double_strike":0.045}', null, null, null, null, null, null),
('plagiarist_x5', 'plagiarist', 1, 94, 'Unyielding', null, 'multi', 0, 1, 'branch', 'Plagiarist', 'minor', 1076, -392, '{plagiarist_x3}', 'plagiarist', 60, null, 'proofreader', '{"lifesteal":0.02}', null, null, null, null, null, null),
('plagiarist_x6', 'plagiarist', 1, 95, 'This Line Is Yours', 'Really. You wrote it. It scared you a little.', 'multi', 0, 1, 'branch', 'Plagiarist', 'keystone', 1010, -482, '{plagiarist_x4,plagiarist_x5}', 'plagiarist', 65, null, 'proofreader', '{"lifesteal":0.068,"rewrite:soon":1,"words:dmg":0.01}', null, null, null, null, null, null)
on conflict (id) do update set subclass_id = excluded.subclass_id, tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, class = excluded.class, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y, links = excluded.links, req_subclass = excluded.req_subclass, req_level = excluded.req_level, rule = excluded.rule, req_role = excluded.req_role, fx = excluded.fx, mastery = excluded.mastery, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, grow = excluded.grow;

-- Answers

insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
('letter_to_the_editor', 'unwritten', 1, 'Letter to the Editor', 'a blow wounds you', 'You strike back for 60% of your attack, and the foe is left Marked.', 'An Unwritten makes a note of it, and the note is sharp.', '{hit}', false, 12, 4, 'arcane', '{"hit":0.6,"opens":"marked"}'),
('paper_armor', 'unwritten', 2, 'Paper Armor', 'an announced blow comes', 'The blow is halved, and a shield worth 8% of your health goes up.', 'It is only paper. There is a great deal of it.', '{heavy}', false, 18, 6, 'physical', '{"brace":true,"shield":0.08}'),
('the_next_chapter', 'unwritten', 3, 'The Next Chapter', 'a blow would kill you', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'The story does not end here. Somebody turns the page.', '{death}', false, 24, 999, 'arcane', '{"save":0.12,"mana":0.1}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what, line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

-- Lessons of the trainer: the general ones are everybody's, two belong to a subclass, four to a mastery

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'bard_', 'unwritten_'), 'unwritten', t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t where t.master = 'bard' and t.role is null and t.mastery is null
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('unwritten_role_rhymester', 'unwritten', 'class', 'A Verse Before Breakfast', 'Rhymester only. Stronger skills.', 'skill_pct', 0.02, 8, 450, 10, 4, 'rhymester', null, 19),
('unwritten_role_proofreader', 'unwritten', 'class', 'Nothing Gets Past You', 'Proofreader only. More armor.', 'def_pct', 0.025, 8, 450, 10, 4, 'proofreader', null, 20),
('study_m_reads_while_walking', 'unwritten', 'class', 'Study: Reads While Walking', 'The bonuses of the Reads While Walking mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_reads_while_walking', 20),
('study_m_eats_at_the_desk', 'unwritten', 'class', 'Study: Eats at the Desk', 'The bonuses of the Eats at the Desk mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_eats_at_the_desk', 21),
('study_m_writes_in_the_dark', 'unwritten', 'class', 'Study: Writes in the Dark', 'The bonuses of the Writes in the Dark mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_writes_in_the_dark', 22),
('study_m_sells_old_paper', 'unwritten', 'class', 'Study: Sells Old Paper', 'The bonuses of the Sells Old Paper mastery grow while you wear it.', 'mastery_one', 0.1, 5, 400, 12, 6, null, 'm_sells_old_paper', 23)
on conflict (id) do update set master = excluded.master, kind = excluded.kind, name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank, max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, mastery = excluded.mastery, sort = excluded.sort;

-- What a companion learns from a hero of this class

insert into public.companion_branches (cls, branch, title) values
('unwritten', 'class', 'Rhymester'),
('unwritten', 'class2', 'Proofreader')
on conflict (cls, branch) do update set title = excluded.title;

insert into public.companion_skills (id, every, kind, mult, n, pct, self_pct, name) values
('unwritten_a', 5, 'mend', null, null, 0.1, null, 'Lies Down on the Wound'),
('unwritten_b', 5, 'blow', 2, 1, null, null, 'Falls on the Page')
on conflict (id) do update set every = excluded.every, kind = excluded.kind, mult = excluded.mult, n = excluded.n, pct = excluded.pct, self_pct = excluded.self_pct, name = excluded.name;

insert into public.companion_nodes (id, branch, cls, depth, name, descr, max_rank, kind, fx) values
('cls_unwritten_a_0', 'class', 'unwritten', 0, 'Dries at the Edges', '+3% to your armor per rank while it fights beside you.', 3, 'minor', '{"h_def_pct":0.03}'),
('cls_unwritten_a_1', 'class', 'unwritten', 1, 'Takes the Shape of a Dog', '+4% attack per rank.', 3, 'minor', '{"atk_pct":0.04}'),
('cls_unwritten_a_2', 'class', 'unwritten', 2, 'Hums the Refrain', '+2% to your attack and spell power per rank while it fights beside you.', 3, 'minor', '{"h_atk_pct":0.02}'),
('cls_unwritten_a_3', 'class', 'unwritten', 3, 'Covers the Sad Part', 'Heals you 0.4% of your max HP every turn, per rank.', 2, 'minor', '{"heal":0.004}'),
('cls_unwritten_a_4', 'class', 'unwritten', 4, 'Takes the Shape of an Axe', 'Every 4th hit deals 60% more.', 1, 'notable', '{"every4":0.6}'),
('cls_unwritten_a_5', 'class', 'unwritten', 5, 'Lies Down on the Wound', 'Skill, every 5 turns: covers your worst wound and heals you for 10%.', 1, 'skill', '{"sk_unwritten_a":1}'),
('cls_unwritten_a_6', 'class', 'unwritten', 6, 'A Whole Inkwell', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}'),
('cls_unwritten_b_0', 'class2', 'unwritten', 0, 'Looks Like a Face', '+3% critical chance per rank.', 3, 'minor', '{"crit":0.03}'),
('cls_unwritten_b_1', 'class2', 'unwritten', 1, 'Soaks Through', 'Ignores 4% of the foe''s resistance per rank.', 2, 'minor', '{"pen":0.04}'),
('cls_unwritten_b_2', 'class2', 'unwritten', 2, 'Comes Through on the Other Side', '+4% chance to strike twice, per rank.', 3, 'minor', '{"dbl":0.04}'),
('cls_unwritten_b_3', 'class2', 'unwritten', 3, 'Points at the Mistake', '+1% to your critical chance per rank while it fights beside you.', 3, 'minor', '{"h_crit":0.01}'),
('cls_unwritten_b_4', 'class2', 'unwritten', 4, 'Cannot Be Washed Out', 'While you are under 35% HP it deals 30% more damage.', 1, 'notable', '{"rally":0.3}'),
('cls_unwritten_b_5', 'class2', 'unwritten', 5, 'Falls on the Page', 'Skill, every 5 turns: lands on the foe from above for 200% damage.', 1, 'skill', '{"sk_unwritten_b":1}'),
('cls_unwritten_b_6', 'class2', 'unwritten', 6, 'The Best Part of the Book', 'Keystone: +25% to all its stats.', 1, 'key', '{"all_pct":0.25}')
on conflict (id) do update set branch = excluded.branch, cls = excluded.cls, depth = excluded.depth, name = excluded.name, descr = excluded.descr, max_rank = excluded.max_rank, kind = excluded.kind, fx = excluded.fx;

insert into public.mercenaries (id, name, icon, role, dmg_type, verb, hp_share, atk_share, def_share, heal_pct, taunt, min_level, base_cost, level_cost, blurb, sort, cls) values
('ink_blot', 'Blot That Got Up', '⚫', 'fighter', 'arcane', 'splashes', 0.5, 0.55, 0.55, 0, false, 13, 2900, 570, 'It fell out of the pen on page three. It has been following you since page four.', 15, 'unwritten')
on conflict (id) do update set name = excluded.name, icon = excluded.icon, role = excluded.role, dmg_type = excluded.dmg_type, verb = excluded.verb, hp_share = excluded.hp_share, atk_share = excluded.atk_share, def_share = excluded.def_share, heal_pct = excluded.heal_pct, taunt = excluded.taunt, min_level = excluded.min_level, base_cost = excluded.base_cost, level_cost = excluded.level_cost, blurb = excluded.blurb, sort = excluded.sort, cls = excluded.cls;

-- The trainer stands in every city, and can be built in a new one

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select regexp_replace(s.id, '_bard$', '_unwritten'), s.city, 'The desk in the rain', s.kind, 'unwritten', s.area, s.x + -18, s.y + -3, null, s.sort + 10, null
  from public.city_spots s where s.npc = 'bard' and s.kind = 'trainer'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, sort = excluded.sort;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort, build_secs, needs)
select 'unwritten', 'The desk in the rain', f.kind, 'unwritten', f.area, 86, 24, 'A writing desk in the open air. It always rains there, and the paper is always dry. Ann O''Nym says that she only borrows the place, and does not say from whom.', f.leader, f.cost, f.res, f.inv_pop, f.inv_stab, 47, f.build_secs, f.needs
  from public.city_facilities f where f.id = 'bard'
on conflict (id) do update set name = excluded.name, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

-- The weapon of the class: what it is, the ten that are sold and forged, and the ones that have a name

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('quill', 'Quill', 'quill', 2, true, false, 0.02, 0, 0, 0, 0, 1, 4, 'Two-handed: a feather as long as a spear, and just as well sharpened. It hits with your Intellect and half of your Spirit. +2% critical chance. Reach 4.', 28, 'int', 0, 0, 0, 0, 0)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

insert into public.proficiencies (id, name, kind, blurb, sort) values
('quills', 'Quills', 'weapon', 'Quills as long as a spear. The Curio shop does not say what they were pulled out of.', 38)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_quill_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, t.flavor, 'quill', t.armor_type, 'quills', t.prof_level,
       0, 0, t.dex, 0, 0, t.spirit, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Goose Quill'), (2, 'Raven Quill'), (3, 'Heron Quill'), (4, 'Owl Quill'), (5, 'Swan Quill'), (6, 'Eagle Quill'), (7, 'Cockatrice Quill'), (8, 'Griffin Quill'), (9, 'Phoenix Quill'), (10, 'Angel Quill')) v(n, name)
  join public.item_templates t on t.id = 'shop_lute_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, value, flavor, wtype, armor_type, prof, prof_level, str, agi, intellect, dex, vit, spirit, resolve, req_str, req_agi, req_int, req_dex, spell_power)
select 'shop_paperhat_' || v.n, v.name, t.slot, t.rarity, t.min_level, t.atk, t.def, t.value, 'You can read it from behind. People do.', t.wtype, t.armor_type, t.prof, t.prof_level,
       0, 0, t.dex, 0, 0, t.spirit, 0, 0, 0, 0, 0, t.spell_power
  from (values (1, 'Folded Paper Hat'), (2, 'Newspaper Paper Hat'), (3, 'Love-Letter Paper Hat'), (4, 'Sheet-Music Paper Hat'), (5, 'Sea-Chart Paper Hat'), (6, 'Parchment Paper Hat'), (7, 'Unpaid-Bill Paper Hat'), (8, 'Testament Paper Hat'), (9, 'Royal-Decree Paper Hat'), (10, 'Blank-Page Paper Hat')) v(n, name)
  join public.item_templates t on t.id = 'shop_featherhat_' || v.n
on conflict (id) do update set name = excluded.name, atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, dex = excluded.dex, vit = excluded.vit, spirit = excluded.spirit, resolve = excluded.resolve;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, intellect, value, flavor, wtype, prof) values
('quill_with_no_goose', 'Quill with No Goose', 'weapon', 'trash', 1, 4, 1, 2, 'It lay in the middle of nowhere, in a puddle of ink. Something had just stopped writing.', 'quill', 'quills') on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, intellect, spirit, value, flavor, wtype, prof, prof_level, req_int) values
('complaint_of_a_crow', 'Complaint of a Crow', 'weapon', 'common', 7, 19, 3, 0, 51, 'It is about the scarecrow. It has nine points.', 'quill', 'quills', 5, 4),
('shipping_forecast', 'Shipping Forecast', 'weapon', 'uncommon', 12, 33, 5, 0, 149, 'It says: worse, then wet.', 'quill', 'quills', 10, 7),
('pen_of_a_witness', 'Pen of a Witness', 'weapon', 'common', 16, 40, 4, 1, 224, 'It saw everything. It was dipped in it.', 'quill', 'quills', 20, 9),
('report_from_the_siege', 'Report from the Siege', 'weapon', 'uncommon', 20, 53, 6, 1, 384, 'Day one: they are still outside. Day ninety: so are we.', 'quill', 'quills', 30, 11),
('shopping_list_of_a_banshee', 'Shopping List of a Banshee', 'weapon', 'common', 26, 64, 5, 1, 559, 'Bread. Milk. Everybody.', 'quill', 'quills', 40, 14),
('vow_of_silence_annotated', 'Vow of Silence, Annotated', 'weapon', 'rare', 31, 87, 11, 1, 1409, 'The notes are quite loud.', 'quill', 'quills', 50, 17),
('weather_diary', 'Weather Diary', 'weapon', 'uncommon', 36, 95, 9, 1, 1180, 'The last entry is a hole with burnt edges.', 'quill', 'quills', 50, 20),
('notice_of_winter', 'Notice of Winter', 'weapon', 'uncommon', 40, 106, 10, 2, 1446, 'It was sent in good time. Nobody opens letters from the north.', 'quill', 'quills', 50, 22),
('minutes_of_the_swamp', 'Minutes of the Swamp', 'weapon', 'rare', 46, 132, 13, 2, 3022, 'Item one: more swamp. Carried.', 'quill', 'quills', 60, 25),
('autobiography_of_a_stone', 'Autobiography of a Stone', 'weapon', 'uncommon', 54, 144, 12, 2, 2593, 'It begins well and then nothing happens for nine hundred pages.', 'quill', 'quills', 70, 30),
('the_dragons_side_of_it', 'The Dragon''s Side of It', 'weapon', 'rare', 60, 173, 16, 2, 5076, 'Nobody had asked before.', 'quill', 'quills', 70, 33),
('page_torn_from_the_end', 'Page Torn from the End', 'weapon', 'rare', 67, 194, 17, 3, 6301, 'You have not looked. You hold it face down.', 'quill', 'quills', 80, 37)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level, atk = excluded.atk, intellect = excluded.intellect, spirit = excluded.spirit, value = excluded.value, flavor = excluded.flavor, wtype = excluded.wtype, prof = excluded.prof, prof_level = excluded.prof_level, req_int = excluded.req_int;

insert into public.zone_loot (zone_id, item_id, chance) values
('hh_crownwatch', 'complaint_of_a_crow', 0.02),
('wreckers_strand', 'shipping_forecast', 0.02),
('witchwood_place', 'pen_of_a_witness', 0.02),
('southwatch_keep_place', 'report_from_the_siege', 0.02),
('kp_crownbarrow', 'shopping_list_of_a_banshee', 0.02),
('ruined_abbey_place', 'vow_of_silence_annotated', 0.02),
('skyreach_place', 'weather_diary', 0.02),
('crown_of_ice', 'notice_of_winter', 0.02),
('cp_crown_sinks', 'minutes_of_the_swamp', 0.02),
('cp_scorchprism', 'autobiography_of_a_stone', 0.02),
('cp_duneforge', 'the_dragons_side_of_it', 0.02),
('cp_first_grey_halls', 'page_torn_from_the_end', 0.02)
on conflict (zone_id, item_id) do update set chance = excluded.chance;

-- Sold, forged and found like every other line of gear

insert into public.shop_stock (npc, item_id, price, sort)
select case when s.item_id like 'shop\_lute%' then 'curios' else s.npc end, replace(replace(s.item_id, 'shop_lute', 'shop_quill'), 'shop_featherhat', 'shop_paperhat'), s.price, s.sort + 10
  from public.shop_stock s where s.item_id like 'shop\_lute\_%' or s.item_id like 'shop\_featherhat\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, jsonb_build_object('plank_' || r.tier, 3, 'essence_' || r.tier, 1), r.gold, r.tier, 680 + r.tier, 'woodworking', r.prof_level, 'arcane'
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_lute', 'shop_quill') where r.id like 'r\_shop\_lute\_%'
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 105, r.prof, r.prof_level, r.station
  from public.recipes r join public.item_templates t on t.id = replace(r.out_id, 'shop_featherhat', 'shop_paperhat') where r.id like 'r\_shop\_featherhat\_%'
on conflict (id) do nothing;

-- A place gives as much loot as before: what is new takes its share from the market-made gear that was there.
with n as (
  select z.zone_id, replace(replace(z.item_id, 'shop_lute', 'shop_quill'), 'shop_featherhat', 'shop_paperhat') item_id, z.chance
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
select m.monster_id, replace(replace(m.item_id, 'shop_lute', 'shop_quill'), 'shop_featherhat', 'shop_paperhat'), m.chance
  from public.monster_loot m where m.item_id like 'shop\_lute\_%' or m.item_id like 'shop\_featherhat\_%'
on conflict do nothing;
-- ---- end of data ----

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The class in the lists the server keeps
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.class_base(text)', 'when ''tidecaller'' then array[3,8,5,5,3,4,2]', 'when ''tidecaller'' then array[3,8,5,5,3,4,2] when ''unwritten'' then array[2,3,9,5,3,6,2]');
select pg_temp.patch('public.class_name(text)', 'when ''tidecaller'' then ''Tidecaller''', 'when ''tidecaller'' then ''Tidecaller'' when ''unwritten'' then ''Unwritten''');
select pg_temp.patch('public.class_weapon(text)', 'when ''tidecaller'' then ''pitchfork_of_the_sea''', 'when ''tidecaller'' then ''pitchfork_of_the_sea'' when ''unwritten'' then ''quill_with_no_goose''');
select pg_temp.patch('public.max_mana(integer, integer, text)', 'when ''tidecaller'' then 15 else 0 end', 'when ''tidecaller'' then 15 when ''unwritten'' then 20 else 0 end');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''tidecaller'' then 15 else 0 end', 'when ''tidecaller'' then 15 when ''unwritten'' then 20 else 0 end');
select pg_temp.patch('public.char_stats_calc(uuid)', 'when ''tidecaller'' then 11 + c.level * 4', 'when ''tidecaller'' then 11 + c.level * 4 when ''unwritten'' then 10 + c.level * 4');
-- The quill writes with the head and a little with the soul.
select pg_temp.patch('public.char_stats_calc(uuid)', 'case scale when ''int'' then e_int when', 'case scale when ''int'' then e_int + case when wt = ''quill'' then e_spi * 0.5 else 0 end /* v0359 */ when');
insert into public.class_balance (class, dmg, hp) values ('unwritten', 1.4, 0.95) on conflict (class) do nothing;
insert into public.combat_tune (key, val, note) values
  ('page_base', 0.86, 'a written skill at level 0: part of the numbers in page_words'),
  ('page_level', 0.0105, 'what every level adds to it'),
  ('page_mana', 10, 'mana of a written skill at level 0'),
  ('page_mana_level', 0.75, 'what every level adds to it'),
  ('page_cd', 5, 'cooldown of a written skill'),
  ('page_great_cd', 8, 'cooldown of a Great Work'),
  ('page_great_mana', 1.6, 'a Great Work: mana'),
  ('word_dmg', 0.05, 'damage that every Word of the sentence adds to a written skill'),
  ('word_cap', 5, 'Words in a sentence'),
  ('word_great', 0.12, 'what every Word adds to a Great Work'),
  ('word_rewrite', 3, 'turns until an Unwritten can rewrite again'),
  ('verse_rhyme', 0.25, 'Rhymester: a skill that rhymes'),
  ('verse_refrain', 0.6, 'the Refrain: part of the skill that happens again'),
  ('red_cap', 6, 'Proofreader: Corrections on the foe'),
  ('red_dmg', 0.03, 'damage the foe takes more for every Correction'),
  ('red_soft', 0.02, 'how much softer the foe hits for every Correction'),
  ('red_blow', 0.35, 'Strike It Out: part of the attack for every Correction'),
  ('red_need', 3, 'Corrections that Strike It Out needs')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The desk: a skill made of two pages
-- ---------------------------------------------------------------------------------------------------------------
/* Four pages that every Unwritten can use, whatever the Combo book of the hero says. */
create or replace function public.page_first() returns text[] language plpgsql immutable as $$
begin
  return array['chilled_fire', 'burning_frost', 'offbalance_physical', 'bleeding_physical'];
end $$;
create or replace function public.great_slots(p_level int) returns int language plpgsql immutable as $$
begin
  return case when p_level >= 45 then 2 when p_level >= 25 then 1 else 0 end;
end $$;
/* The skill that the pages p_a and p_b and an ink make, for a hero of this level. s is the empty page. */
create or replace function public.page_skill(s public.skills, p_a text, p_b text, p_ink jsonb, p_name text, p_level int) returns public.skills language plpgsql stable set search_path = public as $$
declare a public.combos; b public.combos; g public.grand_combos; w public.page_words; r public.skills := s; m jsonb; i jsonb := coalesce(p_ink, '{}'::jsonb); k numeric; hh int;
begin
  select * into a from public.combos where id = p_a;
  select * into b from public.combos where id = p_b;
  if b.id is null then select * into g from public.grand_combos where id = p_b; end if;
  if a.id is null or (b.id is null and g.id is null) then return s; end if;
  select * into w from public.page_words where id = coalesce(g.id, a.by_type);
  m := w.m; k := public.ct('page_base') + public.ct('page_level') * p_level;
  r.description := w.words;
  r.dmg_type := coalesce(g.dtype, b.by_type);
  r.kind := case when r.dmg_type = 'physical' then 'physical' else 'magic' end;
  r.fx := jsonb_build_object('page', s.fx -> 'page', 'reads', a.state, 'opens', coalesce(b.state, '')) || case when g.id is not null then jsonb_build_object('great', g.id) else '{}'::jsonb end;
  r.mult := round((m ->> 'm')::numeric * k, 4); r.hits := coalesce((m ->> 'h')::int, 1);
  r.cooldown := public.ct(case when g.id is null then 'page_cd' else 'page_great_cd' end)::int;
  r.mana := round((public.ct('page_mana') + public.ct('page_mana_level') * p_level) * case when g.id is null then 1 else public.ct('page_great_mana') end)::int;
  r.dot_pct := coalesce((m -> 'dot' ->> 0)::numeric, 0); r.dot_turns := coalesce((m -> 'dot' ->> 1)::int, 0);
  r.weak_pct := coalesce((m -> 'weak' ->> 0)::numeric, 0); r.weak_turns := coalesce((m -> 'weak' ->> 1)::int, 0);
  r.drain_pct := coalesce((m ->> 'drain')::numeric, 0); r.shield_pct := coalesce((m ->> 'shield')::numeric, 0);
  r.heal_pct := coalesce((m ->> 'heal')::numeric, 0); r.mana_pct := coalesce((m ->> 'mana')::numeric, 0);
  r.stun := m ? 'stun'; r.crit := false; r.exec_below := 0; r.exec_mult := 0;
  if m ? 'pierce' then r.fx := r.fx || '{"pierce": 1}'; end if;
  if m ? 'crack' then r.fx := r.fx || jsonb_build_object('crack', m -> 'crack'); end if;
  -- The ink.
  if i ? 'dmg' then r.mult := round(r.mult * (1 + (i ->> 'dmg')::numeric), 4); end if;
  if i ? 'hits' then
    hh := r.hits + (i -> 'hits' ->> 0)::int - 1;
    r.mult := round(r.mult * r.hits * (1 + (i -> 'hits' ->> 1)::numeric) / hh, 4); r.hits := hh;
  end if;
  if m ? 'exec' then r.exec_below := (m -> 'exec' ->> 0)::numeric; r.exec_mult := round(r.mult * (m -> 'exec' ->> 1)::numeric, 4); end if;
  if i ? 'exec' then
    r.exec_mult := round(greatest(r.exec_mult, r.mult) * (i -> 'exec' ->> 1)::numeric, 4); r.exec_below := greatest(r.exec_below, (i -> 'exec' ->> 0)::numeric);
  end if;
  if i ? 'dot' then r.dot_pct := r.dot_pct + (i -> 'dot' ->> 0)::numeric; r.dot_turns := greatest(r.dot_turns, (i -> 'dot' ->> 1)::int); end if;
  if i ? 'weak' then r.weak_pct := r.weak_pct + (i -> 'weak' ->> 0)::numeric; r.weak_turns := greatest(r.weak_turns, (i -> 'weak' ->> 1)::int); end if;
  r.heal_pct := r.heal_pct + coalesce((i ->> 'heal')::numeric, 0);
  r.shield_pct := r.shield_pct + coalesce((i ->> 'shield')::numeric, 0);
  r.mana_pct := r.mana_pct + coalesce((i ->> 'mana')::numeric, 0);
  r.drain_pct := r.drain_pct + coalesce((i ->> 'drain')::numeric, 0);
  if i ? 'crit' then r.crit := true; end if;
  if i ? 'stun' then r.stun := true; end if;
  r.cooldown := greatest(2, r.cooldown + coalesce((i ->> 'cd')::int, 0));
  r.mana := round(r.mana * (1 + coalesce((i ->> 'cost')::numeric, 0)))::int;
  if i ? 'opens' and g.id is null then r.fx := r.fx || jsonb_build_object('opens', i -> 'opens'); end if;
  if i ? 'any' then r.fx := r.fx || '{"reads": "*"}'; end if;
  if i ? 'hp' then r.fx := r.fx || jsonb_build_object('hp_cost', i -> 'hp'); end if;
  r.fx := r.fx || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(i) e where e.key in ('pierce', 'mark', 'seal', 'counter', 'cleanse', 'luck', 'held', 'thread', 'rhymes', 'word', 'stain', 'voids')), '{}'::jsonb);
  r.tags := public.skill_tags(r);
  r.name := p_name;
  return r;
end $$;
/* What the hero has written on this page. An ink of a specialization that is not theirs any more has dried out. Every other skill stays as it is. */
create or replace function public.skill_written(cid uuid, s public.skills, p_level int) returns public.skills language plpgsql stable security definer set search_path = public as $$
declare h public.hero_pages; i jsonb;
begin
  if s.scope <> 'page' then return s; end if;
  select * into h from public.hero_pages x where x.character_id = cid and x.skill_id = s.id;
  if h.skill_id is null then return s; end if;
  if h.ink is not null then
    select k.fx -> 'ink' into i from public.skills k join public.character_skills cs on cs.skill_id = k.id and cs.character_id = cid join public.characters c on c.id = cid
     where k.id = h.ink and public.skill_open(c, k);
  end if;
  return public.page_skill(s, h.a, h.b, i, h.name, p_level);
end $$;
revoke all on function public.skill_written(uuid, public.skills, int) from public, anon, authenticated;
revoke all on function public.page_skill(public.skills, text, text, jsonb, text, int) from public, anon, authenticated;
select pg_temp.patch('public.skill_open(public.characters, public.skills)', 's.scope in (''class'', ''echo'')', 's.scope in (''class'', ''echo'', ''page'')');
select pg_temp.patch('public.battle_skills(public.battles)', 'public.skill_sigiled(s, cs.sigils', 'public.skill_sigiled(public.skill_written(b.character_id, s, coalesce((b.hero ->> ''level'')::int, c.level)) /* v0359 */, cs.sigils');
select pg_temp.patch('public.pvp_skills(uuid)', 'public.skill_sigiled(s, cs.sigils', 'public.skill_sigiled(public.skill_written(cid, s, c.level) /* v0359 */, cs.sigils');
select pg_temp.patch('public.field_cast(text)', 'public.skill_sigiled(sk, cs.sigils', 'public.skill_sigiled(public.skill_written(c.id, sk, c.level) /* v0359 */, cs.sigils');
-- Whoever looks a skill up by its id alone has to read what stands on the page.
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', '    into k_dmg, k_def from public.skills x where x.id = sid;', '    into k_dmg, k_def from public.skills y cross join lateral public.skill_written(b.character_id, y, coalesce((b.hero ->> ''level'')::int, 1)) x where y.id = sid;   /* v0359 */');
select pg_temp.patch('public.set_skill_sigils(text, text[])', '  if s.id is null then raise', '  s := public.skill_written(c.id, s, c.level);   /* v0359 */
  if s.id is null then raise');
select pg_temp.patch('public.equip_skill(text, boolean)', '  if p_equip then', '  s := public.skill_written(c.id, s, c.level);   /* v0359 */
  if p_equip and s.fx ? ''ink'' then raise exception ''An ink goes into a skill that you write, not into a slot'' using detail = public.err_ev(''e_ink_equip'', ''[]''::jsonb); end if;
  if p_equip then');
select pg_temp.patch('public.learn_skill(text)', '  if s.scope = ''echo'' then   /* v0350 */', '  if s.scope = ''page'' then   /* v0359 */
    raise exception ''Nobody can teach you this one. Write it at the desk'' using detail = public.err_ev(''e_page_not_taught'', ''[]''::jsonb);
  end if;
  if s.scope = ''echo'' then   /* v0350 */');
select pg_temp.patch('public.learn_skill(text)', '  values (c.id, s.id, used < public.skill_slots(c.level), s.skill_points);', '  values (c.id, s.id, used < public.skill_slots(c.level) and not s.fx ? ''ink'' /* v0359 */, s.skill_points);
  if s.fx ? ''ink'' then   /* v0359 */
    perform public.write_log(c.id, ''level'', format(''You learned to make %s. Use it in a skill that you write.'', s.name));
    return;
  end if;');

/* Is this page in the hero's Combo book? */
create or replace function public.page_known(cid uuid, p_page text) returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  return p_page = any(public.page_first()) or exists (select 1 from public.hero_combos h where h.character_id = cid and h.combo_id = p_page);
end $$;
revoke all on function public.page_known(uuid, text) from public, anon, authenticated;
/* Everything the desk shows, and the rows as fights see them (without Sigils and trees). */
create or replace function public.pages_of(cid uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  select * into c from public.characters where id = cid;
  if c.class is distinct from 'unwritten' then return null; end if;
  return jsonb_build_object(
    'pages', coalesce((select jsonb_object_agg(h.skill_id, jsonb_build_object('name', h.name, 'a', h.a, 'b', h.b, 'ink', h.ink)) from public.hero_pages h where h.character_id = cid), '{}'::jsonb),
    'rows', coalesce((select jsonb_agg(to_jsonb(public.skill_written(cid, s, c.level)) order by s.sort) from public.skills s join public.hero_pages h on h.skill_id = s.id and h.character_id = cid where s.scope = 'page'), '[]'::jsonb),
    'known', (select coalesce(jsonb_object_agg(x.id, x.name), '{}'::jsonb) from (select a.id, a.name from public.combos a union all select g.id, g.name from public.grand_combos g) x
               where x.id = any(public.page_first()) or exists (select 1 from public.hero_combos h where h.character_id = cid and h.combo_id = x.id)),
    'great', public.great_slots(c.level));
end $$;
revoke all on function public.pages_of(uuid) from public, anon, authenticated;
select pg_temp.patch('public.get_my_state_core()', '''my_skills'',', '''written'', public.pages_of(c.id) /* v0359 */, ''my_skills'',');

/* Why these two pages cannot be joined on this page: null if they can. */
create or replace function public.page_refuse(c public.characters, p_slot text, p_a text, p_b text, p_ink text) returns text language plpgsql stable security definer set search_path = public as $$
declare g boolean;
begin
  if p_a is null or p_b is null or not public.page_known(c.id, p_a) or not public.page_known(c.id, p_b) then return 'unknown'; end if;
  if p_a = p_b then return 'same'; end if;
  if not exists (select 1 from public.combos where id = p_a) then return 'great_first'; end if;
  g := exists (select 1 from public.grand_combos where id = p_b);
  if not g and not exists (select 1 from public.combos where id = p_b) then return 'unknown'; end if;
  if g then
    if public.great_slots(c.level) = 0 then return 'great_level'; end if;
    if (select count(*) from public.hero_pages h join public.grand_combos x on x.id = h.b where h.character_id = c.id and h.skill_id <> p_slot) >= public.great_slots(c.level) then return 'great_full'; end if;
  end if;
  if exists (select 1 from public.hero_pages h where h.character_id = c.id and h.skill_id <> p_slot and h.a = p_a and h.b = p_b) then return 'twice'; end if;
  if p_ink is not null and not exists (select 1 from public.character_skills cs join public.skills k on k.id = cs.skill_id where cs.character_id = c.id and k.id = p_ink and k.fx ? 'ink' and public.skill_open(c, k)) then return 'ink'; end if;
  return null;
end $$;
revoke all on function public.page_refuse(public.characters, text, text, text, text) from public, anon, authenticated;
/* Puts the row in, takes the ink out of the skill it was in, and equips the page if a slot is free. */
create or replace function public.page_put(c public.characters, p_slot text, p_a text, p_b text, p_ink text, p_name text) returns void language plpgsql security definer set search_path = public as $$
declare used int;
begin
  if p_ink is not null then update public.hero_pages set ink = null where character_id = c.id and ink = p_ink and skill_id <> p_slot; end if;
  insert into public.hero_pages (character_id, skill_id, name, a, b, ink) values (c.id, p_slot, p_name, p_a, p_b, p_ink)
  on conflict (character_id, skill_id) do update set name = excluded.name, a = excluded.a, b = excluded.b, ink = excluded.ink, at = now();
  select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id where cs.character_id = c.id and cs.equipped and k.scope <> 'echo' and public.skill_open(c, k);
  insert into public.character_skills (character_id, skill_id, equipped, points_paid) values (c.id, p_slot, used < public.skill_slots(c.level), 0) on conflict do nothing;
end $$;
revoke all on function public.page_put(public.characters, text, text, text, text, text) from public, anon, authenticated;
create or replace function public.page_guard(p_slot text) returns public.characters language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); s public.skills;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.class is distinct from 'unwritten' then raise exception 'Only an Unwritten can write a skill' using detail = public.err_ev('e_page_class', '[]'::jsonb); end if;
  if c.action = 'fight' or exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb); end if;
  if p_slot is not null then
    select * into s from public.skills where id = p_slot and scope = 'page';
    if s.id is null then raise exception 'There is no such page' using detail = public.err_ev('e_page_none', '[]'::jsonb); end if;
    if s.min_level > c.level then raise exception 'This page opens at level %', s.min_level using detail = public.err_ev('e_page_level', jsonb_build_array(s.min_level)); end if;
  end if;
  return c;
end $$;
revoke all on function public.page_guard(text) from public, anon, authenticated;
create or replace function public.write_skill(p_slot text, p_a text, p_b text, p_ink text, p_name text) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.page_guard(coalesce(p_slot, '?')); no text := public.page_refuse(c, p_slot, p_a, p_b, p_ink); nm text := btrim(coalesce(p_name, ''));
begin
  case no
    when 'same' then raise exception 'A page cannot be joined to itself' using detail = public.err_ev('e_page_same', '[]'::jsonb);
    when 'great_first' then raise exception 'A grand combo can only be the second page' using detail = public.err_ev('e_page_great_first', '[]'::jsonb);
    when 'great_level' then raise exception 'You can write a Great Work from level 25' using detail = public.err_ev('e_page_great_level', '[]'::jsonb);
    when 'great_full' then raise exception 'You have no room for one more Great Work. The second one comes at level 45' using detail = public.err_ev('e_page_great_full', '[]'::jsonb);
    when 'twice' then raise exception 'You have written this one already, on another page' using detail = public.err_ev('e_page_twice', '[]'::jsonb);
    when 'ink' then raise exception 'You do not have this ink' using detail = public.err_ev('e_page_ink', '[]'::jsonb);
    when 'unknown' then raise exception 'This page is not in your Combo book yet' using detail = public.err_ev('e_page_unknown', '[]'::jsonb);
    else null;
  end case;
  if nm = '' then nm := (select w.words from public.page_words w where w.id = 'draft_' || substr(p_slot, 4)); end if;
  if char_length(nm) not between 3 and 24 or nm !~ '^[A-Za-z0-9А-Яа-яЁёІіЇїЄєҐґ]([A-Za-z0-9А-Яа-яЁёІіЇїЄєҐґ,!?.''’-]| (?! ))*$' then
    raise exception 'A title has 3 to 24 letters and begins with one' using detail = public.err_ev('e_page_name', '[]'::jsonb);
  end if;
  if exists (select 1 from public.hero_pages h where h.character_id = c.id and h.skill_id <> p_slot and lower(h.name) = lower(nm)) then
    raise exception 'You have a skill with this title already' using detail = public.err_ev('e_page_name_twice', '[]'::jsonb);
  end if;
  perform public.page_put(c, p_slot, p_a, p_b, p_ink, nm);
end $$;
/* The page is empty again. The Sigils go back into the drawer. */
create or replace function public.cross_out(p_slot text) returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.page_guard(null);
begin
  delete from public.hero_pages where character_id = c.id and skill_id = p_slot;
  delete from public.character_skills cs using public.skills s where s.id = cs.skill_id and cs.character_id = c.id and cs.skill_id = p_slot and s.scope = 'page';
end $$;
/* What would come of it, before it is written. */
create or replace function public.desk_preview(p_slot text, p_a text, p_b text, p_ink text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); s public.skills; no text;
begin
  if c.id is null or c.class is distinct from 'unwritten' then return null; end if;
  select * into s from public.skills where id = p_slot and scope = 'page';
  if s.id is null then return null; end if;
  no := public.page_refuse(c, p_slot, p_a, p_b, p_ink);
  if no in ('unknown', 'same', 'great_first', 'ink') then return jsonb_build_object('no', no); end if;
  return jsonb_strip_nulls(jsonb_build_object('no', no, 'row', to_jsonb(public.page_skill(s, p_a, p_b, (select k.fx -> 'ink' from public.skills k where k.id = p_ink), '…', c.level))));
end $$;
/* The empty pages up to p_max are filled with drafts: each one reads what the one before it leaves, and pairs of them rhyme. With p_inks the inks that lie about are used too. */
create or replace function public.page_drafts(cid uuid, p_max int, p_inks boolean) returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; s record; prev text; el text; b text; n int := 0; ink text;
begin
  select * into c from public.characters where id = cid;
  if c.class is distinct from 'unwritten' then return 0; end if;
  select h.b into prev from public.hero_pages h join public.combos x on x.id = h.b join public.skills k on k.id = h.skill_id where h.character_id = cid order by k.sort desc limit 1;
  for s in select k.id, k.sort from public.skills k where k.scope = 'page' and k.min_level <= c.level and not exists (select 1 from public.hero_pages h where h.character_id = cid and h.skill_id = k.id) order by k.sort limit p_max loop
    prev := coalesce(prev, 'offbalance_physical');
    select x.by_type into el from public.combos x where x.id = prev;
    select x.id into b from public.combos x
     where x.id <> prev and public.page_known(cid, x.id) and not exists (select 1 from public.hero_pages h where h.character_id = cid and h.a = prev and h.b = x.id)
     order by (select count(*) from public.hero_pages h where h.character_id = cid and h.b = x.id), (x.by_type = el) = (s.sort % 2 = 1) desc, x.id limit 1;
    exit when b is null;
    ink := case when p_inks then (select k.id from public.character_skills cs join public.skills k on k.id = cs.skill_id where cs.character_id = cid and k.fx ? 'ink' and public.skill_open(c, k)
             and not exists (select 1 from public.hero_pages h where h.character_id = cid and h.ink = k.id) order by k.min_level desc, k.id limit 1) end;
    perform public.page_put(c, s.id, prev, b, ink, (select w.words from public.page_words w where w.id = 'draft_' || substr(s.id, 4)));
    prev := b; n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.page_drafts(uuid, int, boolean) from public, anon, authenticated;
create or replace function public.desk_fill() returns void language plpgsql security definer set search_path = public as $$
declare c public.characters := public.page_guard(null);
begin
  if public.page_drafts(c.id, 12, true) = 0 then raise exception 'There is no empty page' using detail = public.err_ev('e_page_full', '[]'::jsonb); end if;
end $$;
revoke all on function public.write_skill(text, text, text, text, text), public.cross_out(text), public.desk_preview(text, text, text, text), public.desk_fill() from public, anon;
grant execute on function public.write_skill(text, text, text, text, text), public.cross_out(text), public.desk_preview(text, text, text, text), public.desk_fill() to authenticated;
insert into public.play_rules (fn, kind) values ('write_skill', 'act'), ('cross_out', 'act'), ('desk_fill', 'act') on conflict (fn) do nothing;
-- Whoever takes the class finds what they wrote before, or two drafts to begin with.
select pg_temp.patch('public.initiate_class(uuid, text)', '  select cid, s.id, used < public.skill_slots(c.level), 0 from public.skills s', '  select cid, s.id, used < public.skill_slots(c.level) and not s.fx ? ''ink'' /* v0359 */, 0 from public.skills s');
select pg_temp.patch('public.initiate_class(uuid, text)', '  if cls = ''mimic'' then perform', '  if cls = ''unwritten'' then   /* v0359 */
    insert into public.character_skills (character_id, skill_id, equipped, points_paid) select cid, h.skill_id, true, 0 from public.hero_pages h join public.skills s on s.id = h.skill_id
     where h.character_id = cid and s.min_level <= c.level order by s.sort limit greatest(0, public.skill_slots(c.level) - used) on conflict do nothing;
    insert into public.character_skills (character_id, skill_id, equipped, points_paid) select cid, h.skill_id, false, 0 from public.hero_pages h where h.character_id = cid on conflict do nothing;
    if not exists (select 1 from public.hero_pages h where h.character_id = cid) then perform public.page_drafts(cid, 2, true); end if;
  end if;
  if cls = ''mimic'' then perform');
select pg_temp.patch('public.starter_skill()', 'select new.id, s.id, true from public.skills s', 'select new.id, s.id, not s.fx ? ''ink'' /* v0359 */ from public.skills s');
-- A hero of the test lab writes everything there is room for.
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', '    mx := public.skill_slots(c.level);', '    if c.class = ''unwritten'' then perform public.page_drafts(c.id, 12, true); end if;   /* v0359 */
    mx := public.skill_slots(c.level);');
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', 'and not k.equipped and s.scope <> ''echo'' order by', 'and not k.equipped and s.scope <> ''echo'' and not s.fx ? ''ink'' /* v0359 */ order by');
select pg_temp.patch('public.tr_content_rows()', '    union all select ''Skills'', name, ''Combo: '' || id from public.combos', '    union all select ''Skills'', words, ''Written skill: '' || id from public.page_words
    union all select ''Skills'', name, ''Combo: '' || id from public.combos');
select pg_temp.patch('public.attack_boss(text)', '    if sk.id is null then raise exception ''Equip that skill first', '    if sk.id is not null then sk := public.skill_written(c.id, sk, c.level); end if;   /* v0359 */
    if sk.id is null then raise exception ''Equip that skill first');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The sentence, the rhyme and the red pencil: arithmetic, for monsters and for the ring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.cm_kind(text, text)', 'when ''shorewalker'' then ''beach''', 'when ''rhymester'' then ''verse'' when ''proofreader'' then ''proof''   /* v0359 */
    when ''shorewalker'' then ''beach''');
select pg_temp.patch('public.cm_kind(text, text)', 'when cls = ''tidecaller'' then ''tide''', 'when cls = ''tidecaller'' then ''tide'' when cls = ''unwritten'' then ''page''');
select pg_temp.patch('public.cm_new(text, text)', '''wa'', case when cls = ''tidecaller''', '''uw'', case when cls = ''unwritten'' then 1 end /* v0359 */, ''wa'', case when cls = ''tidecaller''');
create or replace function public.word_top(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct('word_cap')::int + public.cm_x(cm, 'words:max')::int;
end $$;
create or replace function public.red_top(cm jsonb) returns int language plpgsql stable set search_path = public as $$
begin
  return public.ct('red_cap')::int + public.cm_x(cm, 'red:max')::int;
end $$;
select pg_temp.patch('public.cm_top(jsonb)', 'when ''tide'' then public.swell_top(cm)', 'when ''page'' then public.word_top(cm) when ''verse'' then public.word_top(cm) when ''proof'' then public.word_top(cm) /* v0359 */ when ''tide'' then public.swell_top(cm)');
select pg_temp.patch('public.cm_label(jsonb)', '    when ''tide'' then jsonb_build_object', '    when ''page'' then jsonb_build_object(''name'', ''Words'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''verse'' then jsonb_build_object(''name'', ''Words'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''proof'' then jsonb_build_object(''name'', ''Words'', ''n'', public.cm_i(cm, ''n''), ''max'', public.cm_top(cm))
    when ''tide'' then jsonb_build_object');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''beach'', ''pocket'', ''moon''])', '''beach'', ''pocket'', ''moon'', ''words'', ''read'', ''blank'', ''rewrite'', ''great'', ''rhyme'', ''refrain'', ''red'', ''strike''])');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '''pocket:dmg'', ''moon:dmg'')', '''pocket:dmg'', ''moon:dmg'', ''words:dmg'', ''read:dmg'', ''blank:dmg'', ''great:dmg'', ''rhyme:dmg'', ''refrain:dmg'', ''red:dmg'', ''strike:dmg'')');
select pg_temp.patch('public.cm_tuned(jsonb, jsonb)', '  if cm ? ''wa'' then   /* v0358 */', '  if cm ? ''uw'' and x ? ''words:start'' then cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), (x ->> ''words:start'')::int)); end if;   /* v0359 */
  if cm ? ''wa'' then   /* v0358 */');
select pg_temp.patch('public.tune_map(uuid)', '''moon:dmg'', ''moon:long'']', '''moon:dmg'', ''moon:long'', ''words:dmg'', ''words:max'', ''words:start'', ''words:heal'', ''read:dmg'', ''blank:dmg'', ''rewrite:soon'', ''great:dmg'', ''rhyme:dmg'', ''refrain:dmg'', ''red:dmg'', ''red:soft'', ''red:max'', ''strike:dmg'']');
select pg_temp.patch('public.act_free(text)', '''skill:sea_steps_back'', ''skill:spring_tide'',', '''skill:sea_steps_back'', ''skill:spring_tide'', ''skill:refrain'', ''skill:strike_it_out'',');
select pg_temp.patch('public.act_free(text)', 'act like ''take:%''', 'act like ''take:%'' or act like ''rewrite:%''');

/* Which state on the foe a skill reads now (null: there is nothing for it), and what the oldest state on it is. */
create or replace function public.combo_live(cs jsonb, p_turn int) returns text language plpgsql immutable as $$
begin
  if cs is null or cs = '{}'::jsonb then return null; end if;
  return (select e.key from jsonb_each(cs) e where (e.value ->> 't')::int >= p_turn order by (e.value ->> 't')::int, e.key limit 1);
end $$;
select pg_temp.patch('public.combo_closes(jsonb, public.skills, integer)', '  op := public.combo_opens(sk);', '  if sk.fx ? ''reads'' then   /* v0359 */
    if sk.fx ->> ''reads'' = ''*'' then return public.combo_live(cs, p_turn); end if;
    return case when coalesce((cs -> (sk.fx ->> ''reads'') ->> ''t'')::int, -1) >= p_turn then sk.fx ->> ''reads'' end;
  end if;
  op := public.combo_opens(sk);');
create or replace function public.verse_rhymes(cm jsonb, sk public.skills) returns boolean language plpgsql immutable set search_path = public as $$
begin
  return cm ->> 'k' = 'verse' and sk.fx ? 'page' and (sk.fx ? 'rhymes' or coalesce(cm ->> 'ut' = sk.dmg_type, false));
end $$;
/* How much harder a written skill hits: the Words before it, a rhyme, and whether it finds what it reads. */
create or replace function public.verse_gain(cm jsonb, sk public.skills, p_reads boolean) returns numeric language plpgsql stable set search_path = public as $$
declare n int := public.cm_i(cm, 'n'); m numeric;
begin
  if cm is null or not cm ? 'uw' or not sk.fx ? 'page' or sk.mult <= 0 then return 1; end if;
  m := 1 + n * case when sk.fx ? 'great' then public.ct('word_great') + public.cm_x(cm, 'great:dmg') else public.ct('word_dmg') + public.cm_x(cm, 'words:dmg') end;
  if sk.fx ? 'held' then m := m * (1 + (sk.fx ->> 'held')::numeric * n); end if;
  if public.verse_rhymes(cm, sk) then m := m * (1 + public.ct('verse_rhyme') + public.cm_x(cm, 'rhyme:dmg')); end if;
  return m * (1 + public.cm_x(cm, case when p_reads then 'read:dmg' else 'blank:dmg' end));
end $$;
/* Why the foe cannot be rewritten now. */
create or replace function public.rewrite_refuse(cm jsonb, cs jsonb, p_to text, p_turn int) returns text language plpgsql stable set search_path = public as $$
begin
  if cm is null or not cm ? 'uw' or not exists (select 1 from public.combo_states where id = p_to) then return 'none'; end if;
  if cm ? 'ur' and public.cm_i(cm, 'ur') + greatest(1, public.ct('word_rewrite') - public.cm_x(cm, 'rewrite:soon')) > p_turn then return 'wet'; end if;
  if public.combo_live(cs, p_turn) is null then return 'empty'; end if;
  if coalesce((cs -> p_to ->> 't')::int, -1) >= p_turn then return 'same'; end if;
  return null;
end $$;

select pg_temp.patch('public.cm_hit(jsonb, jsonb)', '  if cm ? ''wa'' then   /* v0358 */', '  if cm ->> ''k'' = ''proof'' then m := m * (1 + (public.ct(''red_dmg'') + public.cm_x(cm, ''red:dmg'')) * public.cm_i(cm, ''um'')); end if;   /* v0359 */
  if cm ? ''wa'' then   /* v0358 */');
select pg_temp.patch('public.cm_taken(jsonb)', '(case when cm ? ''wa'' then public.tide_calm(cm) /* v0358 */', '(case when cm ? ''um'' then greatest(0.5, 1 - (public.ct(''red_soft'') + public.cm_x(cm, ''red:soft'')) * public.cm_i(cm, ''um'')) /* v0359 */ when cm ? ''wa'' then public.tide_calm(cm) /* v0358 */');
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', '  if cm ? ''wa'' and dmg then   /* v0358 */', '  if cm ? ''uw'' and dmg and sk.fx ? ''page'' then   /* v0359 */
    m := m * public.verse_gain(cm, sk, coalesce((cm ->> ''rd'')::boolean, false));
    if sk.fx ? ''great'' and n > 0 then lg := lg || to_jsonb(format(''The Great Work takes the whole sentence with it: %s Words.'', n)); end if;
    if public.verse_rhymes(cm, sk) then lg := lg || to_jsonb(format(''It rhymes: +%s%%.'', round(100 * (public.ct(''verse_rhyme'') + public.cm_x(cm, ''rhyme:dmg''))))); end if;
    if sk.fx ? ''luck'' then
      song := to_jsonb(round((sk.fx -> ''luck'' ->> 0)::numeric + ((sk.fx -> ''luck'' ->> 1)::numeric - (sk.fx -> ''luck'' ->> 0)::numeric) * public.rnd()::numeric, 2));
      m := m * (song::text)::numeric;
      lg := lg || to_jsonb(format(''The ink runs where it likes: %s%% of the damage.'', round(100 * (song::text)::numeric)));
    end if;
  end if;
  if cm ? ''wa'' and dmg then   /* v0358 */');
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', '  if cm ? ''wa'' then   /* v0358 */', '  if cm ? ''uw'' and kind = ''skill'' and sk.fx ? ''page'' then   /* v0359 */
    if landed > 0 then
      if sk.fx ? ''great'' then cm := (cm - ''ut'') || ''{"n": 0}'';
      else
        z := case when (cm ->> ''rd'')::boolean then public.cm_i(cm, ''n'') + 1 when sk.fx ? ''thread'' then greatest(1, public.cm_i(cm, ''n'')) else 1 end + coalesce((sk.fx ->> ''word'')::int, 0);
        if public.verse_rhymes(cm, sk) then cm := cm - ''ut''; else cm := cm || jsonb_build_object(''ut'', sk.dmg_type); end if;
        cm := cm || jsonb_build_object(''n'', least(public.cm_top(cm), z));
      end if;
      if k = ''proof'' then
        z := public.cm_i(cm, ''um'') + case when (cm ->> ''rd'')::boolean then 1 else 0 end + coalesce((sk.fx ->> ''stain'')::int, 0);
        if z > 0 then cm := cm || jsonb_build_object(''um'', least(public.red_top(cm), z)); end if;
      end if;
      if (cm ->> ''rd'')::boolean and public.cm_x(cm, ''words:heal'') > 0 then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''heal'', ''p'', public.cm_x(cm, ''words:heal''))); end if;
      if sk.fx ? ''voids'' then rid := rid || ''[{"t": "voids"}]''::jsonb; end if;
    end if;
    if not sk.fx ? ''refr'' and not sk.fx ? ''great'' then cm := cm || jsonb_build_object(''us'', sk.id); end if;
    cm := cm - ''rd'';
  end if;
  if cm ? ''wa'' then   /* v0358 */');
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', '    when cm ? ''wa'' and sk.fx ? ''pour''', '    when cm ? ''uw'' and sk.fx ? ''great'' and public.cm_i(cm, ''n'') >= 4 then 72   /* v0359 */
    when cm ? ''uw'' and sk.fx ? ''held'' and public.cm_i(cm, ''n'') >= 4 then 60
    when cm ? ''wa'' and sk.fx ? ''pour''');
-- The paper hat is a robe, like the other hats of those who read.
update public.item_templates t set armor_type = b.armor_type, prof = b.prof, def = b.def
  from generate_series(1, 10) g join public.item_templates b on b.id = 'shop_robe_head_' || g where t.id = 'shop_paperhat_' || g;
update public.recipes r set inputs = b.inputs, prof = b.prof, station = b.station
  from generate_series(1, 10) g join public.recipes b on b.id = 'r_shop_robe_head_' || g where r.id = 'r_shop_paperhat_' || g;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Fights with monsters
-- ---------------------------------------------------------------------------------------------------------------
-- A skill that reads a state also leaves one behind, after it has cashed in the other. The mechanic hears about it before the blow.
select pg_temp.patch('public.battle_use_skill_v0348(public.battles, public.skills)', '  if op is null and cl is null then return public.battle_use_skill_v0344(b, sk); end if;', '  if sk.fx ? ''reads'' and b.h_state -> ''cm'' ? ''uw'' then b.h_state := jsonb_set(b.h_state, ''{cm,rd}'', to_jsonb(cl is not null)); end if;   /* v0359 */
  if op is null and cl is null then return public.battle_use_skill_v0344(b, sk); end if;');
select pg_temp.patch('public.battle_use_skill_v0348(public.battles, public.skills)', '    if web ? ''w'' then   /* v0347 */
      pl := public.when_combo(web, pl);', '    if sk.fx ? ''reads'' then pl := pl - ''leave''; end if;   /* v0359 */
    if web ? ''w'' then   /* v0347 */
      pl := public.when_combo(web, pl);');
select pg_temp.patch('public.battle_use_skill_v0348(public.battles, public.skills)', '    if same then b := public.battle_crack(b, (pl ->> ''crack'')::int); end if;', '    if same and sk.fx ? ''reads'' and op is not null and b.hits > hits0 then   /* v0359 */
      b.m_state := coalesce(b.m_state, ''{}''::jsonb) || jsonb_build_object(''cs'', coalesce(b.m_state -> ''cs'', ''{}''::jsonb) || jsonb_build_object(op, jsonb_build_object(''t'', tn + public.ct(''combo_turns'')::int + public.when_n(web, ''state:turns'')::int, ''by'', me)));
    end if;
    if same then b := public.battle_crack(b, (pl ->> ''crack'')::int); end if;');
/* The foe forgets the move it has announced and does not strike this turn. */
create or replace function public.foe_hushed(b public.battles) returns public.battles language plpgsql stable security definer set search_path = public as $$
begin
  if b.status = 'active' and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    b.m_state := (coalesce(b.m_state, '{}'::jsonb) - array['next', 'counter', 'unleash', 'rally_hp']) || jsonb_build_object('cl', b.turn);
  end if;
  return b;
end $$;
revoke all on function public.foe_hushed(public.battles) from public, anon, authenticated;
select pg_temp.patch('public.cm_apply(public.battles, jsonb)', '    elsif t = ''find'' then   /* v0358 */', '    elsif t = ''voids'' then   /* v0359 */
      if b.status = ''active'' then
        b := public.foe_hushed(b);
        b.log := b.log || public.log_ev(b.turn, ''hero'', ''l_page_voids'', jsonb_build_array(public.mthe(b)), format(''%s stops in the middle of the line and cannot remember how it goes on.'', public.mthe(b)));
      end if;
    elsif t = ''find'' then   /* v0358 */');

/* The state on the foe is crossed out, and another one written over it. */
create or replace function public.page_rewrite(b public.battles, p_to text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); cs jsonb := coalesce(b.m_state -> 'cs', '{}'::jsonb); no text := public.rewrite_refuse(cm, cs, p_to, b.turn); st text; a text; z text;
begin
  if no = 'wet' then raise exception 'The ink on the last one is still wet' using detail = public.err_ev('e_rewrite_wet', '[]'::jsonb); end if;
  if no = 'empty' then raise exception 'There is nothing on the foe to rewrite' using detail = public.err_ev('e_rewrite_empty', '[]'::jsonb); end if;
  if no = 'same' then raise exception 'That is what it says already' using detail = public.err_ev('e_rewrite_same', '[]'::jsonb); end if;
  if no is not null then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  st := public.combo_live(cs, b.turn);
  select s.name into a from public.combo_states s where s.id = st;
  select s.name into z from public.combo_states s where s.id = p_to;
  b.m_state := b.m_state || jsonb_build_object('cs', (cs - st) || jsonb_build_object(p_to, jsonb_build_object('t', b.turn + public.ct('combo_turns')::int, 'by', b.character_id::text)));
  b := public.b_cm_set(b, cm || jsonb_build_object('ur', b.turn));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_page_rewrite', jsonb_build_array(a, z), format('You cross out %s and write %s over it.', a, z));
  return b;
end $$;
/* A skill as the Refrain sings it: a part of it, for no mana. It always rhymes and never breaks the sentence. */
create or replace function public.refrain_of(s public.skills, k public.skills, cm jsonb) returns public.skills language plpgsql stable set search_path = public as $$
declare x numeric := public.ct('verse_refrain') + public.cm_x(cm, 'refrain:dmg');
begin
  s.id := k.id; s.cooldown := k.cooldown; s.mana := 0; s.stun := false;
  s.mult := round(s.mult * x, 4); s.exec_mult := round(s.exec_mult * x, 4); s.dot_pct := round(s.dot_pct * x, 4); s.weak_pct := round(s.weak_pct * x, 4);
  s.heal_pct := round(s.heal_pct * x, 4); s.shield_pct := round(s.shield_pct * x, 4); s.mana_pct := round(s.mana_pct * x, 4);
  s.fx := (s.fx - array['hp_cost', 'voids', 'seal', 'counter', 'word']) || '{"rhymes": 1, "thread": 1, "refr": 1}';
  return s;
end $$;
/* Refrain and Strike It Out: no turn. */
create or replace function public.page_kit(b public.battles, p_id text) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); s public.skills; k public.skills; n int := public.cm_i(cm, 'um');
begin
  select * into k from public.battle_skills(b) x where x.id = p_id;
  if k.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((b.skill_cds ->> k.id)::int, 0) > 0 then
    raise exception '% is ready in % turns', k.name, (b.skill_cds ->> k.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(k.name, (b.skill_cds ->> k.id)::int));
  end if;
  if k.fx ? 'refrain' then
    if cm ? 'us' then select * into s from public.battle_skills(b) x where x.id = cm ->> 'us'; end if;
    if s.id is null then raise exception 'First use a skill that you wrote. Then it can happen again' using detail = public.err_ev('e_refrain_none', '[]'::jsonb); end if;
    if b.group_id is null and not public.skill_in_reach(b, s.kind) then raise exception '% is out of reach. Advance first', s.name using detail = public.err_ev('e_out_reach_advance_first', jsonb_build_array(s.name)); end if;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_page_refrain', jsonb_build_array(s.name), format('And all together now: %s!', s.name));
    b.swings_left := b.swings_left + 1;   -- it takes no turn
    return public.battle_use_skill(b, public.refrain_of(s, k, cm));
  end if;
  if n < public.ct('red_need') then raise exception 'You need 3 Corrections on the foe for that' using detail = public.err_ev('e_strike_few', '[]'::jsonb); end if;
  b.skill_cds := coalesce(b.skill_cds, '{}'::jsonb) || jsonb_build_object(k.id, k.cooldown);
  b := public.b_cm_set(b, cm - 'um');
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_page_strike', jsonb_build_array(public.mthe(b), n), format('You draw one long red line through %s. Corrections: %s. It forgets what it was about to do.', public.mthe(b), n));
  b := public.foe_hushed(b);
  return public.cm_m_dmg(b, public.hn(b, 'atk') * (public.ct('red_blow') + public.cm_x(cm, 'strike:dmg')) * n * coalesce((b.hero ->> 'magic')::numeric, 1), 'arcane', 'The red line hits');
end $$;

/* What an Unwritten on instinct may play now, and how much the sentence adds to it. */
create or replace function public.page_wise(b public.battles, s public.skills) returns boolean language plpgsql stable set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'unwritten' then return true; end if;
  if s.scope = 'kit' then return false; end if;   -- done for free (page_instinct)
  if s.scope = 'page' and s.mult <= 0 then return false; end if;   -- an empty page
  if s.fx ? 'great' then return public.cm_i(public.b_cm(b), 'n') >= 3 or b.monster_hp < public.hn(b, 'atk') * s.mult; end if;
  -- What lies on the foe is there to be read: a skill that anybody could have does not take it away.
  if not s.fx ? 'page' and s.mult > 0 then return b.monster_hp < public.hn(b, 'atk') * s.mult or public.combo_closes(b.m_state -> 'cs', s, b.turn) is null; end if;
  return true;
end $$;
create or replace function public.page_gain(b public.battles, s public.skills) returns numeric language plpgsql stable set search_path = public as $$
declare rd boolean := public.combo_closes(b.m_state -> 'cs', s, b.turn) is not null;
begin
  -- A skill that has nothing to read would break off a sentence that is going well.
  return public.verse_gain(b.h_state -> 'cm', s, rd) * case when not rd and s.fx ? 'page' and not s.fx ?| array['great', 'thread'] and public.cm_i(b.h_state -> 'cm', 'n') >= 2 then 0.6 else 1 end;
end $$;
select pg_temp.patch('public.pick_skill(public.battles)', '     and public.tide_wise(b, s)   /* v0358 */', '     and public.tide_wise(b, s)   /* v0358 */
     and public.page_wise(b, s)   /* v0359 */');
select pg_temp.patch('public.pick_skill(public.battles)', ' * case when b.h_state -> ''cm'' ? ''wa'' then', ' * case when b.h_state -> ''cm'' ? ''uw'' then public.page_gain(b, s) else 1 end /* v0359 */ * case when b.h_state -> ''cm'' ? ''wa'' then');
/* An Unwritten on instinct: rewrites the foe when no ready skill can read it, sings the Refrain when it is there, and strikes it all out when there is enough of it. */
create or replace function public.page_instinct(b public.battles) returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); lvl int := coalesce((b.hero ->> 'level')::int, 1); atk numeric := greatest(1, public.hn(b, 'atk')); live text := public.combo_live(b.m_state -> 'cs', b.turn); x text; n int := public.cm_i(cm, 'um');
begin
  if cm ->> 'k' = 'proof' and lvl >= 10 and n >= public.ct('red_need') and coalesce((b.skill_cds ->> 'strike_it_out')::int, 0) = 0
     and (n >= public.red_top(cm) or (public.m_heavy_now(b) and (b.m_state ->> 'cl')::int is distinct from b.turn) or b.monster_hp < atk * public.ct('red_blow') * n) then
    b := public.page_kit(b, 'strike_it_out'); if b.status <> 'active' then return b; end if;
    cm := public.b_cm(b);
  end if;
  if b.monster_hp > atk * 0.6 and live is not null and public.rewrite_refuse(cm, b.m_state -> 'cs', case live when 'marked' then 'burning' else 'marked' end, b.turn) is distinct from 'wet' then
    select s.fx ->> 'reads' into x from public.battle_skills(b) s
     where s.fx ? 'reads' and s.mult > 0 and coalesce((b.skill_cds ->> s.id)::int, 0) = 0 and s.mana <= b.mana and public.page_wise(b, s)
     order by (public.combo_closes(b.m_state -> 'cs', s, b.turn) is not null) desc, s.mult * s.hits desc, s.id limit 1;
    if x is not null and x <> '*' and public.rewrite_refuse(cm, b.m_state -> 'cs', x, b.turn) is null then b := public.page_rewrite(b, x); cm := public.b_cm(b); end if;
  end if;
  if cm ->> 'k' = 'verse' and lvl >= 10 and cm ? 'us' and coalesce((b.skill_cds ->> 'refrain')::int, 0) = 0 and b.monster_hp > atk * 0.4
     and exists (select 1 from public.battle_skills(b) s where s.id = cm ->> 'us' and (b.group_id is not null or public.skill_in_reach(b, s.kind))) then return public.page_kit(b, 'refrain'); end if;
  return b;
end $$;
do $$ begin
  if to_regprocedure('public.battle_act_v0358(public.battles, text)') is null then alter function public.battle_act(public.battles, text) rename to battle_act_v0358; end if;
end $$;
create or replace function public.battle_act(b public.battles, act text) returns public.battles language plpgsql security definer set search_path = public as $$
begin
  if b.hero ->> 'class' is distinct from 'unwritten' or b.status <> 'active' or public.b_cm(b) is null or act like 'target:%' then return public.battle_act_v0358(b, act); end if;
  if act like 'rewrite:%' then return public.page_rewrite(b, substr(act, 9)); end if;
  if act in ('skill:refrain', 'skill:strike_it_out') then return public.page_kit(b, substr(act, 7)); end if;
  if b.mode = 'auto' and act not like '%@%' and act <> 'flee' then
    b := public.page_instinct(b);
    if b.status <> 'active' then return b; end if;
  end if;
  return public.battle_act_v0358(b, act);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.page_ring_part(p_role text, p_level int, p_what text) returns numeric language plpgsql immutable set search_path = public as $$
begin
  if p_what = 'atk' then return case p_role when 'proofreader' then greatest(0.97, 0.4 + 0.0133 * p_level) else greatest(1, 0.7 + 0.0067 * p_level) end; end if;
  return case p_role when 'proofreader' then greatest(0.5 + 0.017 * p_level, 0.035 * p_level - 0.3) else 0.75 + 0.018 * p_level end;
end $$;
select pg_temp.patch('public.pvp_fighter_live_v0345(uuid, text)', '    if c.class = ''tidecaller'' then   /* v0358 */', '    if c.class = ''unwritten'' then   /* v0359 */
      hm := public.page_ring_part(c.role, public.pvp_fn(f, ''level'')::int, ''hp'');
      f := f || jsonb_build_object(''hp'', round(public.pvp_fn(f, ''hp'') * hm), ''max'', round(public.pvp_fn(f, ''max'') * hm), ''atk'', round(public.pvp_fn(f, ''atk'') * public.page_ring_part(c.role, public.pvp_fn(f, ''level'')::int, ''atk'')));
    end if;
    if c.class = ''tidecaller'' then   /* v0358 */');
select pg_temp.patch('public.pvp_use_skill_v0348(public.pvp_fights, integer, integer, public.skills)', '  if op is null and cl is null then return public.pvp_use_skill_v0344(p, ai, ti, sk); end if;', '  if sk.fx ? ''reads'' and a -> ''cm'' ? ''uw'' then p := public.pvp_put(p, ai, jsonb_build_object(''cm'', (a -> ''cm'') || jsonb_build_object(''rd'', cl is not null))); a := p.state -> ''f'' -> ai; end if;   /* v0359 */
  if op is null and cl is null then return public.pvp_use_skill_v0344(p, ai, ti, sk); end if;');
select pg_temp.patch('public.pvp_use_skill_v0348(public.pvp_fights, integer, integer, public.skills)', '    if web ? ''w'' then   /* v0347 */
      pl := public.when_combo(web, pl);', '    if sk.fx ? ''reads'' then pl := pl - ''leave''; end if;   /* v0359 */
    if web ? ''w'' then   /* v0347 */
      pl := public.when_combo(web, pl);');
select pg_temp.patch('public.pvp_use_skill_v0348(public.pvp_fights, integer, integer, public.skills)', '      p := public.pvp_crack(p, ti, (pl ->> ''crack'')::int);', '      if sk.fx ? ''reads'' and op is not null and public.pvp_fn(p.state -> ''f'' -> ai, ''hits'') > hits0 then   /* v0359 */
        t := p.state -> ''f'' -> ti;
        p := public.pvp_put(p, ti, jsonb_build_object(''cs'', coalesce(t -> ''cs'', ''{}''::jsonb) || jsonb_build_object(op, jsonb_build_object(''t'', rnd + public.ct(''combo_turns'')::int + public.when_n(web, ''state:turns'')::int, ''by'', me))));
      end if;
      p := public.pvp_crack(p, ti, (pl ->> ''crack'')::int);');
/* Between heroes a move that was announced is not forgotten: the blow is softer instead. */
create or replace function public.foe_hushed_p(p public.pvp_fights, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare t jsonb := p.state -> 'f' -> ti;
begin
  if coalesce((case when jsonb_typeof(t -> 'weak') = 'object' then t -> 'weak' ->> 'p' end)::numeric, 0) <= public.ct('void_ring') then p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', public.ct('void_ring'), 't', 1))); end if;
  return p;
end $$;
revoke all on function public.foe_hushed_p(public.pvp_fights, int) from public, anon, authenticated;
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', '    elsif tx = ''find'' then   /* v0358 */', '    elsif tx = ''voids'' then   /* v0359 */
      if ti is not null and p.state -> ''f'' -> ti ->> ''out'' is null then
        p := public.foe_hushed_p(p, ti);
        p := public.pvp_say(p, p.state -> ''f'' -> ai ->> ''side'', format(''%s stops in the middle of the line and cannot remember how it goes on.'', p.state -> ''f'' -> ti ->> ''name''));
      end if;
    elsif tx = ''find'' then   /* v0358 */');
create or replace function public.page_rewrite_p(p public.pvp_fights, i int, ti int, p_to text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; t jsonb := case when ti is not null then p.state -> 'f' -> ti end; cs jsonb; no text; turn int := (p.state ->> 'round')::int; st text; a text; z text;
begin
  cs := coalesce(t -> 'cs', '{}'::jsonb); no := public.rewrite_refuse(f -> 'cm', cs, p_to, turn);
  if no = 'wet' then raise exception 'The ink on the last one is still wet' using detail = public.err_ev('e_rewrite_wet', '[]'::jsonb); end if;
  if no = 'empty' then raise exception 'There is nothing on the foe to rewrite' using detail = public.err_ev('e_rewrite_empty', '[]'::jsonb); end if;
  if no = 'same' then raise exception 'That is what it says already' using detail = public.err_ev('e_rewrite_same', '[]'::jsonb); end if;
  if no is not null then raise exception 'Unknown action' using detail = public.err_ev('e_unknown_action', '[]'::jsonb); end if;
  st := public.combo_live(cs, turn);
  select s.name into a from public.combo_states s where s.id = st;
  select s.name into z from public.combo_states s where s.id = p_to;
  p := public.pvp_put(p, ti, jsonb_build_object('cs', (cs - st) || jsonb_build_object(p_to, jsonb_build_object('t', turn + public.ct('combo_turns')::int, 'by', f ->> 'id'))));
  p := public.pvp_put(p, i, jsonb_build_object('cm', (f -> 'cm') || jsonb_build_object('ur', turn)));
  return public.pvp_say(p, f ->> 'side', format('%s crosses out %s on %s and writes %s over it.', f ->> 'name', a, t ->> 'name', z));
end $$;
create or replace function public.page_kit_p(p public.pvp_fights, i int, ti int, p_id text) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; s public.skills; k public.skills; n int := public.cm_i(f -> 'cm', 'um');
begin
  select * into k from public.pvp_skills((f ->> 'id')::uuid) x where x.id = p_id;
  if k.id is null then raise exception 'That skill is not equipped' using detail = public.err_ev('e_that_skill_not_equipped', '[]'::jsonb); end if;
  if coalesce((f -> 'cds' ->> k.id)::int, 0) > 0 then raise exception '% is ready in % turns', k.name, (f -> 'cds' ->> k.id)::int using detail = public.err_ev('e_ready_in_turns', jsonb_build_array(k.name, (f -> 'cds' ->> k.id)::int)); end if;
  if k.fx ? 'refrain' then
    if cm ? 'us' then select * into s from public.pvp_skills((f ->> 'id')::uuid) x where x.id = cm ->> 'us'; end if;
    if s.id is null then raise exception 'First use a skill that you wrote. Then it can happen again' using detail = public.err_ev('e_refrain_none', '[]'::jsonb); end if;
    p := public.pvp_say(p, f ->> 'side', format('And all together now, with %s: %s!', f ->> 'name', s.name));
    p := public.pvp_put(p, i, jsonb_build_object('swings', public.pvp_fn(p.state -> 'f' -> i, 'swings') + 1));   -- it takes no turn
    return public.pvp_check_end(public.pvp_use_skill(p, i, ti, public.refrain_of(s, k, cm)));
  end if;
  if n < public.ct('red_need') then raise exception 'You need 3 Corrections on the foe for that' using detail = public.err_ev('e_strike_few', '[]'::jsonb); end if;
  p := public.pvp_put(p, i, jsonb_build_object('cds', coalesce(f -> 'cds', '{}'::jsonb) || jsonb_build_object(k.id, k.cooldown), 'cm', cm - 'um'));
  if ti is null or p.state -> 'f' -> ti ->> 'out' is not null then return p; end if;
  p := public.foe_hushed_p(p, ti);
  p := public.pvp_say(p, f ->> 'side', format('%s draws one long red line through %s. Corrections: %s.', f ->> 'name', p.state -> 'f' -> ti ->> 'name', n));
  return public.pvp_check_end(public.pvp_hit(p, i, ti, (public.ct('red_blow') + public.cm_x(cm, 'strike:dmg')) * n * coalesce(nullif(public.pvp_fn(f, 'magic'), 0), 1), false, format('The red line of %s hits', f ->> 'name'), 'arcane', true));
end $$;
/* An Unwritten on instinct in the battle for a land. */
create or replace function public.page_instinct_p(p public.pvp_fights, i int, ti int) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; cm jsonb := f -> 'cm'; t jsonb; lvl int := public.pvp_fn(f, 'level')::int; turn int := (p.state ->> 'round')::int; x text; n int := public.cm_i(f -> 'cm', 'um');
begin
  if ti is null then return p; end if;
  t := p.state -> 'f' -> ti;
  if cm ->> 'k' = 'proof' and lvl >= 10 and n >= least(5, public.red_top(cm)) and coalesce((f -> 'cds' ->> 'strike_it_out')::int, 0) = 0 then
    p := public.page_kit_p(p, i, ti, 'strike_it_out'); if p.status <> 'active' then return p; end if;
    ti := public.pvp_target(p, i, ti); if ti is null then return p; end if;
    f := p.state -> 'f' -> i; cm := f -> 'cm'; t := p.state -> 'f' -> ti;
  end if;
  if public.combo_live(t -> 'cs', turn) is not null then
    select s.fx ->> 'reads' into x from public.pvp_skills((f ->> 'id')::uuid) s
     where s.fx ? 'reads' and s.mult > 0 and coalesce((f -> 'cds' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, 'mana')
     order by (public.combo_closes(t -> 'cs', s, turn) is not null) desc, s.mult * s.hits desc, s.id limit 1;
    if x is not null and x <> '*' and public.rewrite_refuse(cm, t -> 'cs', x, turn) is null then p := public.page_rewrite_p(p, i, ti, x); f := p.state -> 'f' -> i; cm := f -> 'cm'; end if;
  end if;
  if cm ->> 'k' = 'verse' and lvl >= 10 and cm ? 'us' and coalesce((f -> 'cds' ->> 'refrain')::int, 0) = 0 then return public.page_kit_p(p, i, ti, 'refrain'); end if;
  return p;
end $$;
do $$ begin
  if to_regprocedure('public.pvp_do_v0358(public.pvp_fights, integer, text, integer)') is null then alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0358; end if;
end $$;
create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer) returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> ai; ti int;
begin
  if f ->> 'class' is distinct from 'unwritten' or p.status <> 'active' or jsonb_typeof(f -> 'cm') is distinct from 'object' or act = 'yield' then return public.pvp_do_v0358(p, ai, act, p_target); end if;
  ti := public.pvp_target(p, ai, coalesce(p_target, -1));
  if act like 'rewrite:%' then return public.page_rewrite_p(p, ai, ti, substr(act, 9)); end if;
  if act in ('skill:refrain', 'skill:strike_it_out') then return public.page_kit_p(p, ai, ti, substr(act, 7)); end if;
  if coalesce((f ->> 'ai')::boolean, false) then
    p := public.page_instinct_p(p, ai, ti); if p.status <> 'active' then return p; end if;
  end if;
  return public.pvp_do_v0358(p, ai, act, p_target);
end $$;
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', '       + case when f -> ''cm'' ? ''wa'' then', '       + case when f -> ''cm'' ? ''uw'' then case when s.scope = ''kit'' or (s.scope = ''page'' and s.mult <= 0) then -500 when s.fx ? ''great'' and public.cm_i(f -> ''cm'', ''n'') < 3 then -60 else greatest(0, public.cm_priority(f -> ''cm'', s)) + 40 * (public.verse_gain(f -> ''cm'', s, true) - 1) end else 0 end   /* v0359 */
       + case when f -> ''cm'' ? ''wa'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Six grand combos, and the crest in the middle
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.hidden_classes() returns text[] language plpgsql immutable as $$
begin
  return array['deathless', 'tidecaller', 'unwritten'];
end $$;
insert into public.combat_tune (key, val, note) values ('unwritten_grand', 6, 'different grand combos that open the Unwritten') on conflict (key) do nothing;
select pg_temp.patch('public.combo_note(uuid, text, uuid, text)', '  fresh := n > 0;', '  fresh := n > 0;
  if fresh and exists (select 1 from public.grand_combos where id = p_combo)   /* v0359 */
     and (select count(*) from public.hero_combos h join public.grand_combos x on x.id = h.combo_id where h.character_id = cid) >= public.ct(''unwritten_grand'')
     and exists (select 1 from public.characters c where c.id = cid and not ''unwritten'' = any(c.secrets)) then
    perform public.write_log(cid, ''win'', ''You close the Combo book. It opens again, in the middle, where the pages are empty. There is a pen in it. It is still warm.'');
    perform public.secret_find(cid, ''unwritten'');
  end if;');
-- Whoever had landed them before this update finds the pen today.
do $$ declare r record; begin
  for r in select h.character_id cid from public.hero_combos h join public.grand_combos x on x.id = h.combo_id join public.characters c on c.id = h.character_id
            where not 'unwritten' = any(c.secrets) group by 1 having count(*) >= public.ct('unwritten_grand') loop
    perform public.secret_find(r.cid, 'unwritten');
  end loop;
end $$;

insert into public.perks (id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_level, tags, fx, start_class, req_start) values
  ('w_blank_1', 1, 1211, 'A Line Left Out', 'There should be a node here. It says so in the margin.', 'multi', 0, 1, 'web', 'The Middle of It', 'minor', 52, -206, '{w_vigor_3}', 1, '{Arcane}', '{"dmg_arcane": 0.05}', null, null),
  ('w_blank_2', 1, 1212, 'Rubbed Out', 'You can still see what it said if you hold it to the light. It said your name.', 'multi', 0, 1, 'web', 'The Middle of It', 'minor', 88, -140, '{w_blank_1}', 1, '{Mana}', '{"mana_pct": 0.03}', null, null),
  ('w_start_unwritten', 1, 365, 'Unwritten', null, 'multi', 0, 1, 'web', 'Start', 'start', 150, -80, '{w_blank_2}', 1, '{}', '{}', 'unwritten', null),
  ('w_unwritten_1', 1, 1213, 'Skill', null, 'multi', 0, 1, 'web', 'First Line', 'minor', 175, 10, '{w_start_unwritten}', 1, '{Spell}', '{"skill_pct": 0.05}', null, 'unwritten'),
  ('w_unwritten_2', 1, 1214, 'Mana', null, 'multi', 0, 1, 'web', 'First Line', 'minor', 235, -65, '{w_start_unwritten}', 1, '{Mana}', '{"mana_pct": 0.05, "hp_pct": 0.02}', null, 'unwritten'),
  ('w_unwritten_n', 2, 1215, 'First Line', 'It was a dark and stormy night. You cross it out. It was a night. You cross that out too.', 'multi', 0, 1, 'web', 'First Line', 'notable', 250, 25, '{w_unwritten_1,w_unwritten_2}', 1, '{Spell,Arcane}', '{"skill_pct": 0.10, "atk_pct": 0.03, "hp_pct": 0.04}', null, 'unwritten')
on conflict (id) do update set tier = excluded.tier, sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y,
  links = excluded.links, req_level = excluded.req_level, tags = excluded.tags, fx = excluded.fx, start_class = excluded.start_class, req_start = excluded.req_start;
-- ---- Ukrainian (written by scripts/l10n0269/gen.mjs) ----
-- Interface, patch notes and journal lines (243)
with t(k, uk, src) as (values
  ('A combo is only a sentence with two words in it. The good ones have more.', 'Комбо це лише речення з двох слів. У добрих слів більше.', 'A combo is only a sentence with two words in it. The good ones have more.'),
  ('Six is a nice number for the big ones. After six, the book lies differently when you open it.', 'Шість гарне число для великих. Після шостого книжка розгортається інакше.', 'Six is a nice number for the big ones. After six, the book lies differently when you open it.'),
  ('Mine has an empty page in the middle too. No, you cannot see it. Look in yours.', 'У моїй теж посередині порожня сторінка. Ні, вам її не видно. Зазирніть у свою.', 'Mine has an empty page in the middle too. No, you cannot see it. Look in yours.'),
  ('I was somebody once. Then I crossed it out. It read better.', 'Колись я була кимось. Потім викреслила. Стало краще читатися.', 'I was somebody once. Then I crossed it out. It read better.'),
  ('Mind the ink. That puddle used to be a duke.', 'Обережно з чорнилом. Ця калюжа колись була герцогом.', 'Mind the ink. That puddle used to be a duke.'),
  ('It stands in the middle, where you could have seen it all the time. Everybody walks around it.', 'Він стоїть посередині, де його весь час було видно. Усі його обходять.', 'It stands in the middle, where you could have seen it all the time. Everybody walks around it.'),
  ('You will need a quill. The Curio shop has some. Do not ask how big the goose was.', 'Вам знадобиться перо. У Крамниці дивовиж вони є. Не питайте, якою завбільшки була гуска.', 'You will need a quill. The Curio shop has some. Do not ask how big the goose was.'),
  ('The first page is what it reads. The second is what it leaves. I cannot say it shorter, and I have tried.', 'Перша сторінка каже, що вміння читає. Друга, що воно лишає. Коротше я не вмію, хоч і пробувала.', 'The first page is what it reads. The second is what it leaves. I cannot say it shorter, and I have tried.'),
  ('What it reads on the foe, and what it leaves there', 'Що воно читає на ворогові і що там лишає', 'What it reads on the foe, and what it leaves there'),
  ('It cashes this state in, and your sentence grows.', 'Розряджає цей стан, і ваше речення довшає.', 'It cashes this state in, and your sentence grows.'),
  ('reads {0} {1}', 'читає {0} {1}', 'reads {0} {1}'),
  ('reads 🔗 anything', 'читає 🔗 будь-що', 'reads 🔗 anything'),
  ('Leaves the foe {0} for 3 turns.', 'Лишає на ворогові стан «{0}» на 3 ходи.', 'Leaves the foe {0} for 3 turns.'),
  ('leaves {0} {1}', 'лишає {0} {1}', 'leaves {0} {1}'),
  ('leaves nothing', 'не лишає нічого', 'leaves nothing'),
  ('Your desk', 'Ваш письмовий стіл', 'Your desk'),
  ('You have no skills of your own until you write them. Join two pages of your Combo book: the first page says what the skill reads on the foe and how it strikes, the second with which element it strikes and what it leaves on the foe. If one skill leaves what the next one reads, your sentence goes on.', 'Своїх умінь у вас немає, доки ви їх не напишете. З''єднайте дві сторінки своєї Книги комбо: перша каже, що вміння читає на ворогові і як воно б''є, друга, якою стихією воно б''є і що лишає на ворогові. Якщо одне вміння лишає те, що читає наступне, ваше речення триває.', 'You have no skills of your own until you write them. Join two pages of your Combo book: the first page says what the skill reads on the foe and how it strikes, the second with which element it strikes and what it leaves on the foe. If one skill leaves what the next one reads, your sentence goes on.'),
  ('Four pages are there from the beginning. Every combo you land adds another one to choose from. A grand combo can be the second page: that is a Great Work, one from level 25 and two from level 45.', 'Чотири сторінки є від початку. Кожне комбо, яке ви проведете, додає до вибору ще одну. Другою сторінкою може бути велике комбо: це Великий твір, один із 25-го рівня і два із 45-го.', 'Four pages are there from the beginning. Every combo you land adds another one to choose from. A grand combo can be the second page: that is a Great Work, one from level 25 and two from level 45.'),
  ('Skill points buy inks. An ink goes into one skill at a time, and it costs nothing to rewrite a page as often as you like.', 'За очки вмінь купують чорнила. Одне чорнило йде водночас лише в одне вміння, а переписувати сторінку можна скільки завгодно, це нічого не коштує.', 'Skill points buy inks. An ink goes into one skill at a time, and it costs nothing to rewrite a page as often as you like.'),
  ('First Draft', 'Перша чернетка', 'First Draft'),
  ('Second Draft', 'Друга чернетка', 'Second Draft'),
  ('Third Draft', 'Третя чернетка', 'Third Draft'),
  ('Fourth Draft', 'Четверта чернетка', 'Fourth Draft'),
  ('Fifth Draft', 'П''ята чернетка', 'Fifth Draft'),
  ('Sixth Draft', 'Шоста чернетка', 'Sixth Draft'),
  ('Seventh Draft', 'Сьома чернетка', 'Seventh Draft'),
  ('Eighth Draft', 'Восьма чернетка', 'Eighth Draft'),
  ('Ninth Draft', 'Дев''ята чернетка', 'Ninth Draft'),
  ('Tenth Draft', 'Десята чернетка', 'Tenth Draft'),
  ('Eleventh Draft', 'Одинадцята чернетка', 'Eleventh Draft'),
  ('Twelfth Draft', 'Дванадцята чернетка', 'Twelfth Draft'),
  ('Nobody Asked, But', 'Ніхто не питав, але', 'Nobody Asked, But'),
  ('Regards, Fire', 'З повагою, вогонь', 'Regards, Fire'),
  ('Part Two of a Slap', 'Ляпас, частина друга', 'Part Two of a Slap'),
  ('A Cold Reply', 'Холодна відповідь', 'A Cold Reply'),
  ('Ow, by Popular Demand', 'Ой на прохання публіки', 'Ow, by Popular Demand'),
  ('It Was Already Broken', 'Воно вже було зламане', 'It Was Already Broken'),
  ('To Whom It May Concern', 'Усім причетним', 'To Whom It May Concern'),
  ('Please Hold This Comet', 'Потримайте цю комету', 'Please Hold This Comet'),
  ('The Moon Owes Me Money', 'Місяць винен мені гроші', 'The Moon Owes Me Money'),
  ('Kindly Fall Over', 'Падайте, будь ласка', 'Kindly Fall Over'),
  ('A Duck, Probably', 'Мабуть, качка', 'A Duck, Probably'),
  ('Rent Is Due', 'Час платити за житло', 'Rent Is Due'),
  ('Grandmother Knew', 'Бабуся попереджала', 'Grandmother Knew'),
  ('The Soup Fights Back', 'Суп дає відсіч', 'The Soup Fights Back'),
  ('Chapter One, Ouch', 'Розділ перший, ой', 'Chapter One, Ouch'),
  ('Unsolicited Advice', 'Непрохана порада', 'Unsolicited Advice'),
  ('Sorry in Advance', 'Вибачте наперед', 'Sorry in Advance'),
  ('A Very Rude Haiku', 'Дуже грубе хайку', 'A Very Rude Haiku'),
  ('Nine Angry Commas', 'Дев''ять злих ком', 'Nine Angry Commas'),
  ('Somebody Else Did It', 'Це не я', 'Somebody Else Did It'),
  ('Lunch, Interrupted', 'Перерваний обід', 'Lunch, Interrupted'),
  ('Thunder, Slightly Used', 'Грім, трохи вживаний', 'Thunder, Slightly Used'),
  ('Your Name in Lowercase', 'Ваше ім''я з малої', 'Your Name in Lowercase'),
  ('A Goose Did This', 'Це зробила гуска', 'A Goose Did This'),
  ('A page cannot be joined to itself.', 'Сторінку не можна з''єднати із самою собою.', 'A page cannot be joined to itself.'),
  ('A grand combo can only be the second page.', 'Велике комбо може бути лише другою сторінкою.', 'A grand combo can only be the second page.'),
  ('You can write a Great Work from level 25.', 'Великий твір можна написати з 25-го рівня.', 'You can write a Great Work from level 25.'),
  ('You have no room for one more Great Work. The second one comes at level 45.', 'Для ще одного Великого твору немає місця. Другий з''являється на 45-му рівні.', 'You have no room for one more Great Work. The second one comes at level 45.'),
  ('You have written this one already, on another page.', 'Таке ви вже написали, на іншій сторінці.', 'You have written this one already, on another page.'),
  ('You do not have this ink.', 'Цього чорнила у вас немає.', 'You do not have this ink.'),
  ('This page is not in your Combo book yet.', 'Цієї сторінки ще немає у вашій Книзі комбо.', 'This page is not in your Combo book yet.'),
  ('Written: {0} of {1}', 'Написано: {0} з {1}', 'Written: {0} of {1}'),
  ('Great Works: {0} of {1}', 'Великих творів: {0} з {1}', 'Great Works: {0} of {1}'),
  ('An empty page. Write something.', 'Порожня сторінка. Напишіть щось.', 'An empty page. Write something.'),
  ('Empty page', 'Порожня сторінка', 'Empty page'),
  ('In one of your skill slots', 'Стоїть в одній з ваших комірок умінь', 'In one of your skill slots'),
  ('Fills every empty page, so that each skill reads what the one before it leaves. You can change them afterwards.', 'Заповнює всі порожні сторінки так, щоб кожне вміння читало те, що лишає попереднє. Потім їх можна змінити.', 'Fills every empty page, so that each skill reads what the one before it leaves. You can change them afterwards.'),
  ('Write the rest for me', 'Допишіть решту за мене', 'Write the rest for me'),
  ('First page: what it reads, and how it strikes', 'Перша сторінка: що воно читає і як б''є', 'First page: what it reads, and how it strikes'),
  ('Pick a page', 'Виберіть сторінку', 'Pick a page'),
  ('Second page: its element, and what it leaves', 'Друга сторінка: його стихія і що воно лишає', 'Second page: its element, and what it leaves'),
  ('Great Work', 'Великий твір', 'Great Work'),
  ('Pages of your Combo book', 'Сторінки вашої Книги комбо', 'Pages of your Combo book'),
  ('Not in your Combo book yet. Land this combo in a fight.', 'Цього ще немає у вашій Книзі комбо. Проведіть це комбо в бою.', 'Not in your Combo book yet. Land this combo in a fight.'),
  ('Row', 'Рядок', 'Row'),
  ('the state it reads.', 'стан, який воно читає.', 'the state it reads.'),
  ('Column', 'Стовпець', 'Column'),
  ('how it strikes.', 'як воно б''є.', 'how it strikes.'),
  ('one plain blow', 'один простий удар', 'one plain blow'),
  ('burns on', 'горить далі', 'burns on'),
  ('weakens the foe', 'послаблює ворога', 'weakens the foe'),
  ('three hits', 'три влучання', 'three hits'),
  ('a lot of poison', 'багато отрути', 'a lot of poison'),
  ('drains health', 'висмоктує здоров''я', 'drains health'),
  ('raises a shield', 'зводить щит', 'raises a shield'),
  ('the state it leaves on the foe.', 'стан, який воно лишає на ворогові.', 'the state it leaves on the foe.'),
  ('the element it strikes with.', 'стихія, якою воно б''є.', 'the element it strikes with.'),
  ('Great Works:', 'Великі твори:', 'Great Works:'),
  ('land a grand combo, and it becomes a page', 'проведіть велике комбо, і воно стане сторінкою', 'land a grand combo, and it becomes a page'),
  ('from level 25', 'з 25-го рівня', 'from level 25'),
  ('Pages known: {0} of 49. Every combo you land for the first time adds one.', 'Відомо сторінок: {0} із 49. Кожне комбо, проведене вперше, додає ще одну.', 'Pages known: {0} of 49. Every combo you land for the first time adds one.'),
  ('Ink', 'Чорнило', 'Ink'),
  ('plain', 'звичайне', 'plain'),
  ('It is in “{0}” now and would move here.', 'Воно зараз у вмінні «{0}» і перейде сюди.', 'It is in “{0}” now and would move here.'),
  ('You have no inks yet. Learn one below.', 'Чорнил у вас ще немає. Вивчіть якесь нижче.', 'You have no inks yet. Learn one below.'),
  ('Title', 'Назва', 'Title'),
  ('Another title', 'Інша назва', 'Another title'),
  ('Write it anew', 'Написати наново', 'Write it anew'),
  ('Write it', 'Написати', 'Write it'),
  ('Really cross it out?', 'Справді викреслити?', 'Really cross it out?'),
  ('Cross it out', 'Викреслити', 'Cross it out'),
  ('it rhymes', 'римується', 'it rhymes'),
  ('and the sentence is gone', 'і речення скінчиться', 'and the sentence is gone'),
  ('first use a skill you wrote', 'спершу застосуйте вміння, яке ви написали', 'first use a skill you wrote'),
  ('needs 3 Corrections', 'потрібні 3 правки', 'needs 3 Corrections'),
  ('✒️ The desk, the sentence and the Words', '✒️ Письмовий стіл, речення і слова', '✒️ The desk, the sentence and the Words'),
  ('<strong>You have no skills. You write them</strong>, at your desk on the Skills page. Nobody else has them.', '<strong>Умінь у вас немає. Ви їх пишете</strong> за своїм письмовим столом на сторінці «Уміння». Таких більше ні в кого немає.', '<strong>You have no skills. You write them</strong>, at your desk on the Skills page. Nobody else has them.'),
  ('Two pages make a skill.', 'Дві сторінки роблять уміння.', 'Two pages make a skill.'),
  ('Every combo in your Combo book is a page. Four pages are open to every Unwritten, and each combo you land for the first time adds one. You join two:', 'Кожне комбо у вашій Книзі комбо це сторінка. Чотири сторінки відкриті кожному Неписаному, і кожне комбо, проведене вперше, додає ще одну. Ви з''єднуєте дві:', 'Every combo in your Combo book is a page. Four pages are open to every Unwritten, and each combo you land for the first time adds one. You join two:'),
  ('First page', 'Перша сторінка', 'First page'),
  ('its state is what the skill <strong>reads</strong> on the foe and cashes in; its element says how the skill strikes', 'її стан це те, що вміння <strong>читає</strong> на ворогові й розряджає; її стихія каже, як воно б''є', 'its state is what the skill <strong>reads</strong> on the foe and cashes in; its element says how the skill strikes'),
  ('Second page', 'Друга сторінка', 'Second page'),
  ('its element is what the skill strikes with; its state is what the skill <strong>leaves</strong> on the foe for 3 turns', 'її стихія це те, чим уміння б''є; її стан це те, що вміння <strong>лишає</strong> на ворогові на 3 ходи', 'its element is what the skill strikes with; its state is what the skill <strong>leaves</strong> on the foe for 3 turns'),
  ('How it strikes', 'Те, як воно б''є,', 'How it strikes'),
  ('comes from the element of the first page:', 'залежить від стихії першої сторінки:', 'comes from the element of the first page:'),
  ('⚔ Physical', '⚔ Фізична', '⚔ Physical'),
  ('one plain blow, the hardest of them', 'один простий удар, найсильніший з усіх', 'one plain blow, the hardest of them'),
  ('🔥 Fire', '🔥 Вогонь', '🔥 Fire'),
  ('burns on for 3 turns', 'горить ще 3 ходи', 'burns on for 3 turns'),
  ('❄ Frost', '❄ Мороз', '❄ Frost'),
  ('the foe hits softer', 'ворог б''є слабше', 'the foe hits softer'),
  ('⚡ Lightning', '⚡ Блискавка', '⚡ Lightning'),
  ('☣ Poison', '☣ Отрута', '☣ Poison'),
  ('a small blow and a lot of poison', 'малий удар і багато отрути', 'a small blow and a lot of poison'),
  ('☾ Shadow', '☾ Тінь', '☾ Shadow'),
  ('heals you for part of the damage', 'зцілює вас на частину шкоди', 'heals you for part of the damage'),
  ('✦ Arcane', '✦ Таємна', '✦ Arcane'),
  ('<strong>How many.</strong> You start with two pages, and more come at levels 3, 6, 10, 14, 18, 23, 28, 34, 40 and 46. Crossing out and writing anew costs nothing. <strong>Write the rest for me</strong> fills what is empty.', '<strong>Скільки.</strong> Ви починаєте з двома сторінками, а ще додаються на рівнях 3, 6, 10, 14, 18, 23, 28, 34, 40 і 46. Викреслювати й писати наново можна безкоштовно. <strong>Допишіть решту за мене</strong> заповнює порожні.', '<strong>How many.</strong> You start with two pages, and more come at levels 3, 6, 10, 14, 18, 23, 28, 34, 40 and 46. Crossing out and writing anew costs nothing. <strong>Write the rest for me</strong> fills what is empty.'),
  ('<strong>Ink</strong> is what you spend skill points on. Each ink changes a skill in its own way, and it can be in one skill at a time. <strong>The title</strong> is yours, up to 24 letters.', '<strong>Чорнило</strong> це те, на що ви витрачаєте очки вмінь. Кожне чорнило змінює вміння по-своєму і може бути водночас лише в одному вмінні. <strong>Назву</strong> вигадуєте ви, до 24 знаків.', '<strong>Ink</strong> is what you spend skill points on. Each ink changes a skill in its own way, and it can be in one skill at a time. <strong>The title</strong> is yours, up to 24 letters.'),
  ('<strong>The sentence.</strong> Every skill you wrote that finds what it reads adds a <strong>Word</strong>, 5 at most. Each Word adds 5% damage to what you wrote. A skill that finds nothing to read begins a new sentence.', '<strong>Речення.</strong> Кожне написане вами вміння, яке знаходить те, що читає, додає <strong>Слово</strong>, щонайбільше 5. Кожне Слово додає 5% шкоди до написаного вами. Уміння, яке не знаходить, що читати, починає нове речення.', '<strong>The sentence.</strong> Every skill you wrote that finds what it reads adds a <strong>Word</strong>, 5 at most. Each Word adds 5% damage to what you wrote. A skill that finds nothing to read begins a new sentence.'),
  ('<strong>Great Works.</strong> From level 25 the second page of one skill may be a grand combo, from level 45 of two. A Great Work leaves nothing on the foe. It takes the whole sentence with it and hits 12% harder for each Word. Ready again 7 turns later.', '<strong>Великі твори.</strong> З 25-го рівня другою сторінкою одного вміння може бути велике комбо, з 45-го рівня двох. Великий твір не лишає на ворогові нічого. Він забирає із собою все речення і б''є на 12% сильніше за кожне Слово. Знову готовий через 7 ходів.', '<strong>Great Works.</strong> From level 25 the second page of one skill may be a grand combo, from level 45 of two. A Great Work leaves nothing on the foe. It takes the whole sentence with it and hits 12% harder for each Word. Ready again 7 turns later.'),
  ('<strong>Rewriting</strong> (key C): you cross out the state on the foe and write another one over it, one that a skill of yours reads. It takes no turn, and you can do it every 3 turns.', '<strong>Переписування</strong> (клавіша C): ви викреслюєте стан на ворогові й пишете зверху інший, такий, який читає якесь ваше вміння. Це не забирає ходу, і робити так можна кожні 3 ходи.', '<strong>Rewriting</strong> (key C): you cross out the state on the foe and write another one over it, one that a skill of yours reads. It takes no turn, and you can do it every 3 turns.'),
  ('<strong>Rhymester: rhymes.</strong> A skill with the same element as the one before it rhymes: +25% damage. Then the pair is closed, and the next skill opens a new one. The <strong>Refrain</strong> (key V, level 10) lets your last skill happen once more, at 60%. It always rhymes, and it takes no turn and no mana.', '<strong>Віршомаз: рими.</strong> Уміння з тією самою стихією, що й попереднє, римується: +25% шкоди. Тоді пара закрита, і наступне вміння відкриває нову. <strong>Приспів</strong> (клавіша V, рівень 10) повторює ваше останнє вміння ще раз, на 60%. Він завжди римується і не забирає ні ходу, ні мани.', '<strong>Rhymester: rhymes.</strong> A skill with the same element as the one before it rhymes: +25% damage. Then the pair is closed, and the next skill opens a new one. The <strong>Refrain</strong> (key V, level 10) lets your last skill happen once more, at 60%. It always rhymes, and it takes no turn and no mana.'),
  ('<strong>Proofreader: Corrections.</strong> Every skill that finds what it reads leaves 1 Correction on the foe, 6 at most. For each the foe takes 3% more damage from you and hits you 2% softer. <strong>Strike It Out</strong> (key V, level 10) needs 3: it hits for 35% of your attack for each, and the foe forgets the move it has announced. It takes no turn.', '<strong>Коректор: правки.</strong> Кожне вміння, яке знаходить те, що читає, лишає на ворогові 1 правку, щонайбільше 6. За кожну ворог зазнає від вас на 3% більше шкоди і б''є вас на 2% слабше. <strong>Викреслити</strong> (клавіша V, рівень 10) потребує 3: б''є на 35% вашої атаки за кожну, і ворог забуває прийом, який оголосив. Ходу це не забирає.', '<strong>Proofreader: Corrections.</strong> Every skill that finds what it reads leaves 1 Correction on the foe, 6 at most. For each the foe takes 3% more damage from you and hits you 2% softer. <strong>Strike It Out</strong> (key V, level 10) needs 3: it hits for 35% of your attack for each, and the foe forgets the move it has announced. It takes no turn.'),
  ('<strong>In the ring</strong> all of this works as well. Strike It Out does not make a rival forget; they hit softer instead. Everybody can read your sentence.', '<strong>На арені</strong> усе це теж діє. «Викреслити» не змушує суперника забути прийом, натомість він б''є слабше. Ваше речення можуть прочитати всі.', '<strong>In the ring</strong> all of this works as well. Strike It Out does not make a rival forget; they hit softer instead. Everybody can read your sentence.'),
  ('<strong>Auto-Battle</strong> keeps the sentence going, rewrites when there is nothing to read, and saves a Great Work for a long sentence.', '<strong>Автобій</strong> продовжує речення, переписує, коли читати нічого, і береже Великий твір для довгого речення.', '<strong>Auto-Battle</strong> keeps the sentence going, rewrites when there is nothing to read, and saves a Great Work for a long sentence.'),
  ('<strong>Quill and paper hat.</strong> The quill is two-handed: a feather as long as a spear, sharpened at the end. It hits with Intellect, and with half of your Spirit on top. Reach 4 (so it stands in the back row of a party), +2% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The paper hat belongs to the robes and carries Intellect and Spirit, in all ten tiers, at the Armorer.', '<strong>Перо й паперовий капелюх.</strong> Перо дворучне: пір''їна завдовжки зі спис, загострена на кінці. Б''є від Інтелекту, а зверху додає половину вашого Духу. Дальність 4 (тож у загоні ви стоїте в задньому ряду), +2% до шансу критичного удару. Його продає Крамниця дивовиж, а виготовляють його Деревообробкою в Чародійській майстерні. Паперовий капелюх належить до мантій і дає Інтелект та Дух, у всіх десяти тирах, у Бронника.', '<strong>Quill and paper hat.</strong> The quill is two-handed: a feather as long as a spear, sharpened at the end. It hits with Intellect, and with half of your Spirit on top. Reach 4 (so it stands in the back row of a party), +2% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The paper hat belongs to the robes and carries Intellect and Spirit, in all ten tiers, at the Armorer.'),
  ('<strong>Unwritten:</strong> Intellect for everything, then Vitality, and Spirit where your quill and your robes ask for it. Write your skills in a circle: what one leaves, the next one reads, and the last leaves what the first reads. Land combos of every kind, because each new one is a new page. A Rhymester puts two skills of the same element side by side. A Proofreader keeps Strike It Out for the blow that has been announced.', '<strong>Неписаний:</strong> Інтелект на все, потім Живучість, а Дух там, де його просять перо й мантії. Пишіть уміння по колу: що лишає одне, те читає наступне, а останнє лишає те, що читає перше. Проводьте всілякі комбо, бо кожне нове це нова сторінка. Віршомаз ставить поруч два вміння однієї стихії. Коректор береже «Викреслити» для оголошеного удару.', '<strong>Unwritten:</strong> Intellect for everything, then Vitality, and Spirit where your quill and your robes ask for it. Write your skills in a circle: what one leaves, the next one reads, and the last leaves what the first reads. Land combos of every kind, because each new one is a new page. A Rhymester puts two skills of the same element side by side. A Proofreader keeps Strike It Out for the blow that has been announced.'),
  ('Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,197 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.', 'Усі класи мають <strong>одне велике пасивне дерево, Тернову Мережу</strong>: 1197 вузлів, на сторінці «Уміння» у вкладці «Дерево навичок». Кожен клас має на кільці <strong>власний герб</strong>. Ви починаєте звідти й можете брати лише вузли, що торкаються вже ваших, тож ростете куди забажаєте, навіть углиб земель іншого класу.', 'Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,197 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. Out past the Turning Glass there are wet footprints. And close to the very middle a line has been left out. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Далеко за Могильним легіоном два малі вузли ведуть у нікуди. Хтось же їх там поставив. Далеко за «Перевернутим склом» видно мокрі сліди. А майже посередині пропущено рядок. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. Out past the Turning Glass there are wet footprints. And close to the very middle a line has been left out. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('Lutes, crossbows, quills and decks of cards', 'Лютні, арбалети, пера й колоди карт', 'Lutes, crossbows, quills and decks of cards'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3), quills (two-handed, Intellect, reach 4) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли з сагайдака, одна на влучання; без стріл лук б''є на 60% і на 1 крок), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, болти мають свої), мечі клятви (дворучні, Рішучість, дальність 2), двоклинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2), годинникові стрілки (дворучні, Інтелект, дальність 2), заступи (дворучні, Живучість, дальність 2), тризуби (дворучні, Спритність, дальність 3), пера (дворучні, Інтелект, дальність 4) і колоди карт (дворучні, Дух, дальність 4). Дворучна зброя б''є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows from your quiver: one per hit; without arrows a bow hits for 60% and reaches 1), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, with bolts of their own), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3), quills (two-handed, Intellect, reach 4) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> у Гартмурі має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні, пера й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district in Hearthmoor has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, quills, decks of cards, robes (bone circlets too), and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.', '<strong>Чародійська майстерня</strong> (Оррін Ваел): посохи, жезли, гримуари, коси, тотеми, пера, колоди карт, мантії (також кістяні обручі), а ще злиття й розділення есенції. Рогаті корони належать до середньої броні, їх роблять у Майстерні ближнього бою.', '<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, quills, decks of cards, robes (bone circlets too), and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.'),
  ('Spell attack: magic skills, staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper is faster with it.', 'Атака чарами: магічні вміння, палиці, жезли, гримуари, коси, тотеми, годинникові стрілки й пера. Хранителя часу ще й пришвидшує.', 'Spell attack: magic skills, staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper is faster with it.'),
  ('In the middle of your Combo book, where the pages are empty, there was a pen. And in the middle of your skill tree, where there was never anything, a crest stands. The ink on it is not dry yet.', 'Посередині вашої Книги комбо, де сторінки порожні, лежало перо. А посередині вашого дерева навичок, де ніколи нічого не було, стоїть герб. Чорнило на ньому ще не висохло.', 'In the middle of your Combo book, where the pages are empty, there was a pen. And in the middle of your skill tree, where there was never anything, a crest stands. The ink on it is not dry yet.'),
  ('ink · lv {0}', 'чорнило · рів. {0}', 'ink · lv {0}'),
  ('not in any skill yet', 'ще не в жодному вмінні', 'not in any skill yet'),
  ('Inks of the Unwritten', 'Чорнила Неписаного', 'Inks of the Unwritten'),
  ('An ink is not a skill and needs no slot. Learn it once, then use it at the desk: it changes one skill that you write.', 'Чорнило не вміння, і комірка йому не потрібна. Вивчіть його раз, а тоді беріть за письмовим столом: воно змінює одне вміння, яке ви пишете.', 'An ink is not a skill and needs no slot. Learn it once, then use it at the desk: it changes one skill that you write.'),
  ('{0} inks (your subclass)', 'Чорнила вашого підкласу: {0}', '{0} inks (your subclass)'),
  ('{0} inks (your specialization)', 'Чорнила вашої спеціалізації: {0}', '{0} inks (your specialization)'),
  ('Specialist inks', 'Чорнила спеціалізацій', 'Specialist inks'),
  ('in “{0}”', 'у «{0}»', 'in “{0}”'),
  ('Your sentence', 'Ваше речення', 'Your sentence'),
  ('A skill you wrote reads one state on the foe, cashes it in and leaves another one. When it finds what it reads, your sentence grows by a Word. Each Word adds {0}% to the damage of the next skill you wrote, and {1}% to a Great Work, which takes the whole sentence. A skill that finds nothing begins a new sentence.', 'Написане вами вміння читає один стан на ворогові, розряджає його й лишає інший. Коли воно знаходить те, що читає, ваше речення довшає на одне Слово. Кожне Слово додає {0}% до шкоди наступного написаного вміння і {1}% до Великого твору, який забирає все речення. Уміння, яке не знаходить нічого, починає нове речення.', 'A skill you wrote reads one state on the foe, cashes it in and leaves another one. When it finds what it reads, your sentence grows by a Word. Each Word adds {0}% to the damage of the next skill you wrote, and {1}% to a Great Work, which takes the whole sentence. A skill that finds nothing begins a new sentence.'),
  ('Every few turns you can Rewrite (key C): the state on the foe becomes one that you can read. It takes no turn.', 'Кожні кілька ходів ви можете переписувати (клавіша C): стан на ворогові стає таким, який ви можете прочитати. Ходу це не забирає.', 'Every few turns you can Rewrite (key C): the state on the foe becomes one that you can read. It takes no turn.'),
  ('Nobody misses the foe much, to be honest.', 'За ворогом ніхто не сумує, якщо вже чесно.', 'Nobody misses the foe much, to be honest.'),
  ('Here the foe stood briefly, in the rain.', 'Тут стояв ворог, зовсім недовго, під теплим дощем.', 'Here the foe stood briefly, in the rain.'),
  ('The foe had one job, and was late.', 'Ворог мав одну-єдину справу сьогодні, і ту проспав.', 'The foe had one job, and was late.'),
  ('All dragons have a mother somewhere, even you.', 'Кожен дракон має десь маму, навіть оцей ось.', 'All dragons have a mother somewhere, even you.'),
  ('Words: {0} of {1}', 'Слів: {0} з {1}', 'Words: {0} of {1}'),
  ('The page is empty.', 'Сторінка порожня.', 'The page is empty.'),
  ('On the foe:', 'На ворогові:', 'On the foe:'),
  ('read by {0}', 'це читає {0}', 'read by {0}'),
  ('none of your skills reads it', 'жодне ваше вміння цього не читає', 'none of your skills reads it'),
  ('Nothing lies on the foe yet. The first skill you write there begins the sentence.', 'На ворогові ще нічого немає. Перше написане вами вміння почне речення.', 'Nothing lies on the foe yet. The first skill you write there begins the sentence.'),
  ('A rhyme is open: {0} again hits {1}% harder.', 'Рима відкрита: {0} ще раз б''є на {1}% сильніше.', 'A rhyme is open: {0} again hits {1}% harder.'),
  ('The next skill you wrote opens a rhyme.', 'Наступне написане вами вміння відкриє риму.', 'The next skill you wrote opens a rhyme.'),
  ('Corrections: {0} of {1}', 'Правок: {0} з {1}', 'Corrections: {0} of {1}'),
  ('it takes {0}% more and hits {1}% softer', 'ворог зазнає на {0}% більше шкоди і б''є на {1}% слабше', 'it takes {0}% more and hits {1}% softer'),
  ('Rewrite', 'Переписати', 'Rewrite'),
  ('write over it, for no turn:', 'написати зверху, без витрати ходу:', 'write over it, for no turn:'),
  ('{0}: “{1}” reads it.', '{0}: це читає «{1}».', '{0}: “{1}” reads it.'),
  ('“{0}” again, at {1}%', '«{0}» ще раз, на {1}%', '“{0}” again, at {1}%'),
  ('{0}% of attack, and it forgets its move', '{0}% атаки, і ворог забуває свій прийом', '{0}% of attack, and it forgets its move'),
  ('Staves, wands, grimoires, scythes, totems, quills and decks of cards, with a rolled quality and rarity.', 'Посохи, жезли, гримуари, коси, тотеми, пера й колоди карт, із випадковою якістю та рідкісністю.', 'Staves, wands, grimoires, scythes, totems, quills and decks of cards, with a rolled quality and rarity.'),
  ('Ann O''Nym', 'Анна Німна', 'Ann O''Nym'),
  ('She writes at a desk in the open air, in the rain, and the paper stays dry. She says that she only borrows the place. She does not say from whom.', 'Пише за столом просто неба, під дощем, а папір сухий. Каже, що це місце лише позичає. У кого, не каже.', 'She writes at a desk in the open air, in the rain, and the paper stays dry. She says that she only borrows the place. She does not say from whom.'),
  ('Quills; robes, the paper hat', 'Пера; мантії, паперовий капелюх', 'Quills; robes, the paper hat'),
  ('+10, +4 a level', '+10, +4 за рівень', '+10, +4 a level'),
  ('Rhymes', 'Рими', 'Rhymes'),
  ('Strike with the same element twice in a row, and the second one rhymes.', 'Ударте двічі поспіль тією самою стихією, і другий удар римуватиметься.', 'Strike with the same element twice in a row, and the second one rhymes.'),
  ('A skill you wrote rhymes when it strikes with the same element as the skill you wrote and used before it: +25% damage. Then the pair is closed, and the next skill opens a new one. From level 10 you have the Refrain, for no turn and no mana: the last skill you used that you wrote happens again at 60%. It always rhymes, and it never breaks off a sentence. It does not sing Great Works.', 'Написане вами вміння римується, коли б''є тією самою стихією, що й написане вміння, яке ви застосували перед ним: +25% шкоди. Тоді пара закрита, і наступне вміння відкриває нову. З 10-го рівня у вас є Приспів, без витрати ходу й мани: останнє застосоване написане вміння стається ще раз на 60%. Він завжди римується і ніколи не обриває речення. Великих творів він не співає.', 'A skill you wrote rhymes when it strikes with the same element as the skill you wrote and used before it: +25% damage. Then the pair is closed, and the next skill opens a new one. From level 10 you have the Refrain, for no turn and no mana: the last skill you used that you wrote happens again at 60%. It always rhymes, and it never breaks off a sentence. It does not sing Great Works.'),
  ('Corrections', 'Правки', 'Corrections'),
  ('Every skill that finds what it reads leaves a Correction on the foe. The foe is mostly mistakes by then.', 'Кожне вміння, яке знаходить те, що читає, лишає на ворогові правку. Невдовзі ворог складається переважно з помилок.', 'Every skill that finds what it reads leaves a Correction on the foe. The foe is mostly mistakes by then.'),
  ('Whenever a skill you wrote finds on the foe what it reads, it leaves 1 Correction there, up to 6. For each of them the foe takes 3% more damage from you and hits you 2% softer. From level 10 you have Strike It Out, for no turn, with 3 Corrections or more: 35% of your attack for each of them, and the foe forgets the move it has announced and does not strike this turn. If the foe falls, the Corrections go on to the next one. It has made the same mistakes.', 'Щоразу, коли написане вами вміння знаходить на ворогові те, що читає, воно лишає там 1 правку, щонайбільше 6. За кожну з них ворог зазнає від вас на 3% більше шкоди і б''є вас на 2% слабше. З 10-го рівня у вас є «Викреслити», без витрати ходу, за 3 правок або більше: 35% вашої атаки за кожну з них, а ворог забуває оголошений прийом і цього ходу не б''є. Якщо ворог падає, правки переходять на наступного. Він робив ті самі помилки.', 'Whenever a skill you wrote finds on the foe what it reads, it leaves 1 Correction there, up to 6. For each of them the foe takes 3% more damage from you and hits you 2% softer. From level 10 you have Strike It Out, for no turn, with 3 Corrections or more: 35% of your attack for each of them, and the foe forgets the move it has announced and does not strike this turn. If the foe falls, the Corrections go on to the next one. It has made the same mistakes.'),
  ('Words {0}/{1}', 'Слова {0}/{1}', 'Words {0}/{1}'),
  ('a rhyme is open', 'рима відкрита', 'a rhyme is open'),
  ('Corrections {0}/{1}', 'Правки {0}/{1}', 'Corrections {0}/{1}'),
  ('The sentence', 'Речення', 'The sentence'),
  ('You have no skills. You join two pages of your Combo book into one, give it a title, and then it is a skill.', 'Умінь у вас немає. Ви з''єднуєте дві сторінки своєї Книги комбо в одну, даєте їй назву, і тоді це вміння.', 'You have no skills. You join two pages of your Combo book into one, give it a title, and then it is a skill.'),
  ('At the desk on the Skills page you join two pages of your Combo book. The first page says which state on the foe the skill reads and cashes in, and how it strikes. The second page says with which element it strikes and what it leaves on the foe. So one skill can leave what the next one reads. Each time a skill finds what it reads, your sentence grows by a Word, up to 5, and each Word adds 5% to the damage of the next skill you wrote. A skill that finds nothing begins a new sentence. A grand combo as the second page makes a Great Work (one from level 25, two from level 45): it leaves nothing, takes the whole sentence, and hits 12% harder for each Word. Every 3 turns, and for no turn, you can Rewrite: the state on the foe becomes another one. Skill points buy inks, and an ink changes the skill you write with it.', 'За письмовим столом на сторінці «Уміння» ви з''єднуєте дві сторінки своєї Книги комбо. Перша каже, який стан на ворогові вміння читає й розряджає і як воно б''є. Друга каже, якою стихією воно б''є і що лишає на ворогові. Тож одне вміння може лишати те, що читає наступне. Щоразу, коли вміння знаходить те, що читає, ваше речення довшає на Слово, до 5, і кожне Слово додає 5% до шкоди наступного написаного вміння. Уміння, яке не знаходить нічого, починає нове речення. Велике комбо другою сторінкою це Великий твір (один із 25-го рівня, два із 45-го): він не лишає нічого, забирає все речення і б''є на 12% сильніше за кожне Слово. Кожні 3 ходи ви можете без витрати ходу переписувати: стан на ворогові стає іншим. За очки вмінь купують чорнила, і чорнило змінює вміння, яке ви ним пишете.', 'At the desk on the Skills page you join two pages of your Combo book. The first page says which state on the foe the skill reads and cashes in, and how it strikes. The second page says with which element it strikes and what it leaves on the foe. So one skill can leave what the next one reads. Each time a skill finds what it reads, your sentence grows by a Word, up to 5, and each Word adds 5% to the damage of the next skill you wrote. A skill that finds nothing begins a new sentence. A grand combo as the second page makes a Great Work (one from level 25, two from level 45): it leaves nothing, takes the whole sentence, and hits 12% harder for each Word. Every 3 turns, and for no turn, you can Rewrite: the state on the foe becomes another one. Skill points buy inks, and an ink changes the skill you write with it.'),
  ('An Empty Page', 'Порожня сторінка', 'An Empty Page'),
  ('There is a third class in Thornvale that is on no list. It is the last of them for now, and we know the least about it. It has nothing to do with the first two, and a hero of any class can find it.', 'У Торнвейлі є третій клас, якого немає в жодному списку. Поки що він останній, і знаємо ми про нього найменше. З першими двома він ніяк не пов''язаний, і знайти його може герой будь-якого класу.', 'There is a third class in Thornvale that is on no list. It is the last of them for now, and we know the least about it. It has nothing to do with the first two, and a hero of any class can find it.'),
  ('What we can say: close to the very middle of the Thornweb, a line has been left out. The next one has been rubbed out. Hold it up to the light.', 'Що ми можемо сказати: майже посередині Тернової Мережі пропущено рядок. Наступний витерто. Подивіться на нього проти світла.', 'What we can say: close to the very middle of the Thornweb, a line has been left out. The next one has been rubbed out. Hold it up to the light.'),
  ('A writing desk stands in the open air at the edge of the Class Masters district. It always rains there. Ann O''Nym sits at it, and she says that a combo is only a sentence with two words in it.', 'Скраю кварталу майстрів класів просто неба стоїть письмовий стіл. Там завжди дощ. За столом сидить Анна Німна і каже, що комбо це лише речення з двох слів.', 'A writing desk stands in the open air at the edge of the Class Masters district. It always rains there. Ann O''Nym sits at it, and she says that a combo is only a sentence with two words in it.'),
  ('If you have already done what it takes, you do not have to do it again. The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.', 'Якщо ви вже зробили все потрібне, вдруге робити не доведеться. Першого героя Торнвейлу, який знайде цей клас, назвуть перед усіма. Узяти його не коштує золота: витрачені очки повертаються, а рівень і спорядження лишаються.', 'If you have already done what it takes, you do not have to do it again. The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.'),
  ('The Curio shop sells quills in all ten tiers: feathers as long as a spear. They hit with Intellect and with half of your Spirit, reach 4. The Armorer has paper hats for people in robes. Twelve quills with a name of their own lie about in the wild. One of them was torn out of the end of something.', 'Крамниця дивовиж продає пера в усіх десяти тирах: пір''їни завдовжки зі спис. Вони б''ють від Інтелекту й половини вашого Духу, дальність 4. У Бронника є паперові капелюхи для тих, хто носить мантії. Дванадцять пер із власними іменами лежать десь у глушині. Одне з них вирвали з кінця чогось.', 'The Curio shop sells quills in all ten tiers: feathers as long as a spear. They hit with Intellect and with half of your Spirit, reach 4. The Armorer has paper hats for people in robes. Twelve quills with a name of their own lie about in the wild. One of them was torn out of the end of something.'),
  ('A blot has come off its page and moved into the tavern. It is for hire. Hold it by the edges.', 'Одна ляпка злізла зі своєї сторінки й оселилася в таверні. Її можна найняти. Тримайте за краї.', 'A blot has come off its page and moved into the tavern. It is for hire. Hold it by the edges.'),
  ('The figure on your Hero page now holds the weapon you really carry. Until today it held a sword for every chain blade, lute, trident and deck of cards.', 'Фігура на сторінці героя тепер тримає ту зброю, яку ви справді носите. Досі замість кожного ланцюгового леза, лютні, тризуба й колоди карт вона тримала меч.', 'The figure on your Hero page now holds the weapon you really carry. Until today it held a sword for every chain blade, lute, trident and deck of cards.'),
  ('The guide counts the classes that are on no list: there are three of them now.', 'Посібник рахує класи поза списком: тепер їх три.', 'The guide counts the classes that are on no list: there are three of them now.'),
  ('Words', 'Слова', 'Words'),
  ('each one adds {0} more damage', 'кожне додає ще {0} шкоди', 'each one adds {0} more damage'),
  ('takes the whole sentence: 12% more damage for each Word', 'забирає все речення: на 12% більше шкоди за кожне Слово', 'takes the whole sentence: 12% more damage for each Word'),
  ('Luck', 'Випадок', 'Luck'),
  ('+{0} in your sentence', '+{0} у вашому реченні', '+{0} in your sentence'),
  ('your sentence goes on even if there is nothing to read', 'ваше речення триває, навіть коли читати нічого', 'your sentence goes on even if there is nothing to read'),
  ('Rhyme', 'Рима', 'Rhyme'),
  ('the last skill you used that you wrote, at {0}', 'останнє застосоване написане вами вміння, на {0}', 'the last skill you used that you wrote, at {0}'),
  ('{0} of attack for each Correction, 3 at least', '{0} атаки за кожну правку, щонайменше 3', '{0} of attack for each Correction, 3 at least'),
  ('attack +{0}', 'атака +{0}', 'attack +{0}'),
  ('damage of companions and machines +{0}', 'шкода супутників і машин +{0}', 'damage of companions and machines +{0}'),
  ('Quills', 'Пера', 'Quills'),
  ('Unwritten', 'Неписаний', 'Unwritten'),
  ('Found a pen in the middle of the Combo book, where the pages were empty. Intellect and a very long quill; you have no skills at all until you write them yourself, and then nobody else has them.', 'Хтось, хто знайшов перо посередині Книги комбо, де сторінки порожні. Інтелект і дуже довге перо; умінь у вас немає зовсім, доки ви не напишете їх самі, і тоді їх немає більше ні в кого.', 'Found a pen in the middle of the Combo book, where the pages were empty. Intellect and a very long quill; you have no skills at all until you write them yourself, and then nobody else has them.'),
  ('Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper also gets +0.3% attack speed for each point.', 'Кожне очко: +1,5 до атаки чарами. Нею б''ють магічні вміння, а також посохи, жезли, гримуари, коси, тотеми, годинникові стрілки й пера. Хранитель часу ще й отримує +0,3% швидкості атаки за кожне очко.', 'Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper also gets +0.3% attack speed for each point.'),
  ('Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point, with a quill half of that.', 'Кожне очко: +4 мани, +0,05% вашої мани назад щоходу в бою, а ваші власні лікування й щити сильніші на 0,4%. З двоклинком або колодою карт у руках це ще й ваша атака: +1,5 за очко, а з пером половина цього.', 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point, with a quill half of that.'),
  ('each Word of your sentence adds {0} more damage', 'кожне Слово вашого речення додає ще {0} шкоди', 'each Word of your sentence adds {0} more damage'),
  ('your sentence can be {0} Word longer', 'ваше речення може бути довшим на {0} Слово', 'your sentence can be {0} Word longer'),
  ('you start a fight with {0} Word', 'ви починаєте бій із {0} Словом', 'you start a fight with {0} Word'),
  ('a skill that finds what it reads heals {0} of your max HP', 'уміння, яке знаходить те, що читає, відновлює {0} ваших макс. ОЗ', 'a skill that finds what it reads heals {0} of your max HP'),
  ('skills you wrote hit {0} harder when they find what they read', 'написані вами вміння б''ють на {0} сильніше, коли знаходять те, що читають', 'skills you wrote hit {0} harder when they find what they read'),
  ('skills you wrote hit {0} harder when there is nothing to read', 'написані вами вміння б''ють на {0} сильніше, коли читати нічого', 'skills you wrote hit {0} harder when there is nothing to read'),
  ('you can Rewrite {0} turn sooner', 'ви можете переписувати на {0} хід раніше', 'you can Rewrite {0} turn sooner'),
  ('each Word adds {0} more damage to a Great Work', 'кожне Слово додає ще {0} шкоди до Великого твору', 'each Word adds {0} more damage to a Great Work'),
  ('a rhyme hits {0} harder still', 'рима б''є ще на {0} сильніше', 'a rhyme hits {0} harder still'),
  ('the Refrain is {0} stronger', 'Приспів сильніший на {0}', 'the Refrain is {0} stronger'),
  ('each Correction adds {0} more damage', 'кожна правка додає ще {0} шкоди', 'each Correction adds {0} more damage'),
  ('each Correction makes the foe hit you {0} softer still', 'кожна правка змушує ворога бити вас ще на {0} слабше', 'each Correction makes the foe hit you {0} softer still'),
  ('{0} Correction more fits on the foe', 'на ворогові вміщається ще {0} правка', '{0} Correction more fits on the foe'),
  ('Strike It Out hits for {0} of your attack more for each Correction', '«Викреслити» б''є ще на {0} вашої атаки за кожну правку', 'Strike It Out hits for {0} of your attack more for each Correction'),
  ('{0} crosses out {1} on {2} and writes {3} over it.', '{0} викреслює «{1}» ({2}) і пише зверху «{3}».', '{0} crosses out {1} on {2} and writes {3} over it.'),
  ('{0} draws one long red line through {1}. Corrections: {2}.', '{0} проводить одну довгу червону лінію: {1}. Правок: {2}.', '{0} draws one long red line through {1}. Corrections: {2}.'),
  ('And all together now, with {0}: {1}!', 'А тепер усі разом, веде {0}: {1}!', 'And all together now, with {0}: {1}!'),
  ('It rhymes: +{0}%.', 'Римується: +{0}%.', 'It rhymes: +{0}%.'),
  ('The Great Work takes the whole sentence with it: {0} Words.', 'Великий твір забирає із собою все речення. Слів: {0}.', 'The Great Work takes the whole sentence with it: {0} Words.'),
  ('The ink runs where it likes: {0}% of the damage.', 'Чорнило тече, куди схоче: {0}% шкоди.', 'The ink runs where it likes: {0}% of the damage.'),
  ('The red line hits', 'Червона лінія б''є', 'The red line hits'),
  ('The red line of {0} hits', 'Червона лінія героя {0} б''є', 'The red line of {0} hits'),
  ('You close the Combo book. It opens again, in the middle, where the pages are empty. There is a pen in it. It is still warm.', 'Ви закриваєте Книгу комбо. Вона розгортається знову, посередині, де сторінки порожні. Там лежить перо. Воно ще тепле.', 'You close the Combo book. It opens again, in the middle, where the pages are empty. There is a pen in it. It is still warm.'),
  ('You learned to make {0}. Use it in a skill that you write.', 'Ви навчилися робити: {0}. Візьміть це чорнило для вміння, яке пишете.', 'You learned to make {0}. Use it in a skill that you write.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.35.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (24)
with t(k, uk, src) as (values
  ('e_ink_equip', 'Чорнило йде у вміння, яке ви пишете, а не в комірку', 'An ink goes into a skill that you write, not into a slot'),
  ('e_page_class', 'Написати вміння може лише Неписаний', 'Only an Unwritten can write a skill'),
  ('e_page_full', 'Порожніх сторінок немає', 'There is no empty page'),
  ('e_page_great_first', 'Велике комбо може бути лише другою сторінкою', 'A grand combo can only be the second page'),
  ('e_page_great_full', 'Для ще одного Великого твору немає місця. Другий з''являється на 45-му рівні', 'You have no room for one more Great Work. The second one comes at level 45'),
  ('e_page_great_level', 'Великий твір можна написати з 25-го рівня', 'You can write a Great Work from level 25'),
  ('e_page_ink', 'Цього чорнила у вас немає', 'You do not have this ink'),
  ('e_page_level', 'Ця сторінка відкриється на рівні {0}', 'This page opens at level {0}'),
  ('e_page_name', 'Назва має від 3 до 24 знаків і починається з літери', 'A title has 3 to 24 letters and begins with one'),
  ('e_page_name_twice', 'Уміння з такою назвою у вас уже є', 'You have a skill with this title already'),
  ('e_page_none', 'Такої сторінки немає', 'There is no such page'),
  ('e_page_not_taught', 'Цього вас ніхто не навчить. Напишіть його за письмовим столом', 'Nobody can teach you this one. Write it at the desk'),
  ('e_page_same', 'Сторінку не можна з''єднати із самою собою', 'A page cannot be joined to itself'),
  ('e_page_twice', 'Таке ви вже написали, на іншій сторінці', 'You have written this one already, on another page'),
  ('e_page_unknown', 'Цієї сторінки ще немає у вашій Книзі комбо', 'This page is not in your Combo book yet'),
  ('e_refrain_none', 'Спершу застосуйте написане вами вміння. Тоді воно зможе повторитися', 'First use a skill that you wrote. Then it can happen again'),
  ('e_rewrite_empty', 'На ворогові немає чого переписувати', 'There is nothing on the foe to rewrite'),
  ('e_rewrite_same', 'Там уже так і написано', 'That is what it says already'),
  ('e_rewrite_wet', 'Чорнило на попередньому ще не висохло', 'The ink on the last one is still wet'),
  ('e_strike_few', 'Для цього на ворогові має бути 3 правки', 'You need 3 Corrections on the foe for that'),
  ('l_page_refrain', 'А тепер усі разом: {0}!', 'And all together now: {0}!'),
  ('l_page_rewrite', 'Ви викреслюєте «{0}» і пишете зверху «{1}».', 'You cross out {0} and write {1} over it.'),
  ('l_page_strike', 'Ви проводите одну довгу червону лінію: {0}. Правок: {1}. Ворог забуває, що саме збирався зробити.', 'You draw one long red line through {0}. Corrections: {1}. It forgets what it was about to do.'),
  ('l_page_voids', '{0} замовкає посеред рядка й не може згадати, як там далі.', '{0} stops in the middle of the line and cannot remember how it goes on.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.35.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (419)
with t(k, uk, src) as (values
  ('Black Ink', 'Чорне чорнило', 'Black Ink'),
  ('It is black. That is all it promises. Ink: 15% more damage.', 'Воно чорне. Більше нічого не обіцяє. Чорнило: на 15% більше шкоди.', 'It is black. That is all it promises. Ink: 15% more damage.'),
  ('Red Ink', 'Червоне чорнило', 'Red Ink'),
  ('Somebody gave it up of their own free will. Mostly. Ink: 20% of your attack more every turn for 3 turns.', 'Хтось віддав його добровільно. Майже. Чорнило: ще 20% вашої атаки щоходу протягом 3 ходів.', 'Somebody gave it up of their own free will. Mostly. Ink: 20% of your attack more every turn for 3 turns.'),
  ('Watered-Down Ink', 'Розведене чорнило', 'Watered-Down Ink'),
  ('You made it last longer. Now it drips. Ink: you heal 8% of max HP.', 'Ви хотіли, щоб вистачило надовше. Тепер капає. Чорнило: ви відновлюєте 8% макс. ОЗ.', 'You made it last longer. Now it drips. Ink: you heal 8% of max HP.'),
  ('Ink That Bites', 'Чорнило, що кусається', 'Ink That Bites'),
  ('Keep the lid on. It knows how to open it. Ink: 10% more damage; the foe hits 12% softer for 2 turns.', 'Тримайте кришку закритою. Воно вміє її відкривати. Чорнило: на 10% більше шкоди; ворог б''є на 12% слабше протягом 2 ходів.', 'Keep the lid on. It knows how to open it. Ink: 10% more damage; the foe hits 12% softer for 2 turns.'),
  ('Invisible Ink', 'Невидиме чорнило', 'Invisible Ink'),
  ('The foe reads the letter twice and finds nothing. Then it finds it. Ink: 10% more damage; it ignores resistances.', 'Ворог двічі читає листа й нічого не знаходить. А потім знаходить. Чорнило: на 10% більше шкоди; вміння ігнорує опори.', 'The foe reads the letter twice and finds nothing. Then it finds it. Ink: 10% more damage; it ignores resistances.'),
  ('Ink of Nine Squid', 'Чорнило дев''яти кальмарів', 'Ink of Nine Squid'),
  ('The tenth was the one who talked them into it. Ink: 10% more damage; you gain a shield of 12% of max HP.', 'Десятий їх на це вмовив. Чорнило: на 10% більше шкоди; ви отримуєте щит у 12% макс. ОЗ.', 'The tenth was the one who talked them into it. Ink: 10% more damage; you gain a shield of 12% of max HP.'),
  ('Quick-Drying Ink', 'Швидкосохне чорнило', 'Quick-Drying Ink'),
  ('It is dry before you have finished thinking. Ink: 10% more damage; ready 1 turn sooner.', 'Висихає, перш ніж ви додумаєте. Чорнило: на 10% більше шкоди; готове на 1 хід раніше.', 'It is dry before you have finished thinking. Ink: 10% more damage; ready 1 turn sooner.'),
  ('Gold Ink', 'Золоте чорнило', 'Gold Ink'),
  ('It says the same thing. It says it to richer people. Ink: 45% more damage; 50% more mana.', 'Каже те саме. Тільки багатшим людям. Чорнило: на 45% більше шкоди; на 50% більше мани.', 'It says the same thing. It says it to richer people. Ink: 45% more damage; 50% more mana.'),
  ('Between the Lines', 'Між рядками', 'Between the Lines'),
  ('There is always something there. Sometimes it is a hair. Ink: the skill reads whatever state is on the foe.', 'Там завжди щось є. Іноді волосина. Чорнило: вміння читає будь-який стан, що є на ворогові.', 'There is always something there. Sometimes it is a hair. Ink: the skill reads whatever state is on the foe.'),
  ('The Author''s Own', 'Авторське', 'The Author''s Own'),
  ('You know whose blood it is. You were there. Ink: 65% more damage; it costs you 5% of your max HP.', 'Ви знаєте, чия це кров. Ви там були. Чорнило: на 65% більше шкоди; це коштує вам 5% макс. ОЗ.', 'You know whose blood it is. You were there. Ink: 65% more damage; it costs you 5% of your max HP.'),
  ('Ink with Honey', 'Чорнило з медом', 'Ink with Honey'),
  ('It sticks to everything. People lick the page. Ink: 5% more damage; you drain 20% of the damage as HP.', 'Липне до всього. Люди лижуть сторінку. Чорнило: на 5% більше шкоди; ви поглинаєте 20% шкоди як ОЗ.', 'It sticks to everything. People lick the page. Ink: 5% more damage; you drain 20% of the damage as HP.'),
  ('A Pun Nobody Asked For', 'Каламбур, якого ніхто не просив', 'A Pun Nobody Asked For'),
  ('There is a silence. Then something falls over. Ink: 10% more damage; it rhymes with everything.', 'Западає тиша. А потім щось падає. Чорнило: на 10% більше шкоди; вміння римується з усім.', 'There is a silence. Then something falls over. Ink: 10% more damage; it rhymes with everything.'),
  ('Loud Ink', 'Гучне чорнило', 'Loud Ink'),
  ('You can hear it through the envelope. Ink: the blow comes in 2 parts and is 25% stronger in all.', 'Його чути крізь конверт. Чорнило: удар розпадається на 2 і загалом на 25% сильніший.', 'You can hear it through the envelope. Ink: the blow comes in 2 parts and is 25% stronger in all.'),
  ('One Word More', 'Ще одне слово', 'One Word More'),
  ('It was finished. You could not leave it alone. Ink: 1 Word more in your sentence.', 'Усе було готово. Ви не втрималися. Чорнило: у вашому реченні на 1 слово більше.', 'It was finished. You could not leave it alone. Ink: 1 Word more in your sentence.'),
  ('Red Pencil', 'Червоний олівець', 'Red Pencil'),
  ('It is the third one today. It is still morning. Ink: 1 Correction more on the foe.', 'Сьогодні це вже третій. А ще тільки ранок. Чорнило: на ворогові на 1 правку більше.', 'It is the third one today. It is still morning. Ink: 1 Correction more on the foe.'),
  ('Blotting Paper', 'Промокашка', 'Blotting Paper'),
  ('It soaks up ink, tears and most of the blood. Ink: you gain a shield of 8% of max HP; you shed your bleeding, burning and poison.', 'Вбирає чорнило, сльози й більшу частину крові. Чорнило: ви отримуєте щит у 8% макс. ОЗ; з вас спадають кровотеча, горіння й отрута.', 'It soaks up ink, tears and most of the blood. Ink: you gain a shield of 8% of max HP; you shed your bleeding, burning and poison.'),
  ('In the Margin', 'На берегах', 'In the Margin'),
  ('A small sign. It means: here. It means: why? Ink: the foe takes 12% more damage for 3 turns.', 'Маленький знак. Він означає: ось тут. Він означає: нащо? Чорнило: ворог зазнає на 12% більше шкоди протягом 3 ходів.', 'A small sign. It means: here. It means: why? Ink: the foe takes 12% more damage for 3 turns.'),
  ('Underlined Twice', 'Підкреслено двічі', 'Underlined Twice'),
  ('Once is an opinion. Twice is a wound. Ink: 5% more damage; it is always a critical hit.', 'Один раз: зауваження. Двічі: рана. Чорнило: на 5% більше шкоди; це завжди критичний удар.', 'Once is an opinion. Twice is a wound. Ink: 5% more damage; it is always a critical hit.'),
  ('Here Lies', 'Тут спочиває', 'Here Lies'),
  ('You leave room for the name. Not much room. Ink: 5% more damage; 1.6 times the damage on a foe under 30% HP.', 'Для імені ви лишаєте місце. Небагато. Чорнило: на 5% більше шкоди; у 1,6 раза більше шкоди ворогові, у якого менш ніж 30% ОЗ.', 'You leave room for the name. Not much room. Ink: 5% more damage; 1.6 times the damage on a foe under 30% HP.'),
  ('Carved, Not Written', 'Не написано, а вирізьблено', 'Carved, Not Written'),
  ('It takes longer. So does getting over it. Ink: 25% more damage; it leaves Bleeding, whatever the page says.', 'Так довше. Оговтуватися теж довше. Чорнило: на 25% більше шкоди; вміння лишає стан «Кровотеча», що б не казала сторінка.', 'It takes longer. So does getting over it. Ink: 25% more damage; it leaves Bleeding, whatever the page says.'),
  ('Only Good Things', 'Або добре, або нічого', 'Only Good Things'),
  ('You are thinking. It takes a while. Ink: 10% more damage; the foe hits 15% softer for 3 turns; it leaves Cursed, whatever the page says.', 'Ви думаєте. Це триває. Чорнило: на 10% більше шкоди; ворог б''є на 15% слабше протягом 3 ходів; вміння лишає стан «Прокляття», що б не казала сторінка.', 'You are thinking. It takes a while. Ink: 10% more damage; the foe hits 15% softer for 3 turns; it leaves Cursed, whatever the page says.'),
  ('A Large Stone', 'Великий камінь', 'A Large Stone'),
  ('There is room for one more. It was cheaper that way. Ink: 25% more damage; 1.7 times the damage on a foe under 35% HP.', 'Є місце ще на одного. Так вийшло дешевше. Чорнило: на 25% більше шкоди; у 1,7 раза більше шкоди ворогові, у якого менш ніж 35% ОЗ.', 'There is room for one more. It was cheaper that way. Ink: 25% more damage; 1.7 times the damage on a foe under 35% HP.'),
  ('Hush Now', 'Тихо-тихо', 'Hush Now'),
  ('It works on bears. You have a bear to thank for the scar. Ink: the foe hits 18% softer for 3 turns; you heal 3% of max HP.', 'На ведмедів діє. Шрам у вас теж від ведмедя. Чорнило: ворог б''є на 18% слабше протягом 3 ходів; ви відновлюєте 3% макс. ОЗ.', 'It works on bears. You have a bear to thank for the scar. Ink: the foe hits 18% softer for 3 turns; you heal 3% of max HP.'),
  ('Warm Milk', 'Тепле молоко', 'Warm Milk'),
  ('You stir the ink with it. Do not drink from the wrong cup. Ink: you heal 12% of max HP.', 'Ви розводите ним чорнило. Не переплутайте чашки. Чорнило: ви відновлюєте 12% макс. ОЗ.', 'You stir the ink with it. Do not drink from the wrong cup. Ink: you heal 12% of max HP.'),
  ('The Ninth Sheep', 'Дев''ята овечка', 'The Ninth Sheep'),
  ('It looks back. The foe loses count. Ink: the foe misses its next attack; ready 2 turns later.', 'Вона озирається. Ворог збивається з ліку. Чорнило: ворог пропускає наступну атаку; готове на 2 ходи пізніше.', 'It looks back. The foe loses count. Ink: the foe misses its next attack; ready 2 turns later.'),
  ('The Hundredth Verse', 'Сотий куплет', 'The Hundredth Verse'),
  ('Nobody has ever heard the end of it awake. Ink: 10% more damage; 30% of your attack more every turn for 4 turns; you heal 6% of max HP.', 'Кінця ще ніхто не дочув, не заснувши. Чорнило: на 10% більше шкоди; ще 30% вашої атаки щоходу протягом 4 ходів; ви відновлюєте 6% макс. ОЗ.', 'Nobody has ever heard the end of it awake. Ink: 10% more damage; 30% of your attack more every turn for 4 turns; you heal 6% of max HP.'),
  ('Chalk', 'Крейда', 'Chalk'),
  ('It washes off. By then everybody has read it. Ink: 10% more damage; ready 1 turn sooner.', 'Змивається. Але прочитати вже встигли всі. Чорнило: на 10% більше шкоди; готове на 1 хід раніше.', 'It washes off. By then everybody has read it. Ink: 10% more damage; ready 1 turn sooner.'),
  ('Somebody Is Coming', 'Хтось іде', 'Somebody Is Coming'),
  ('You write faster. The letters get their coats on. Ink: the blow comes in 3 parts and is 25% stronger in all.', 'Ви пишете швидше. Літери хапають пальта. Чорнило: удар розпадається на 3 і загалом на 25% сильніший.', 'You write faster. The letters get their coats on. Ink: the blow comes in 3 parts and is 25% stronger in all.'),
  ('Somebody Was Here', 'Тут хтось був', 'Somebody Was Here'),
  ('It is not signed. It is under the foe''s own window. Ink: 5% more damage; the foe takes 12% more damage for 3 turns; it leaves Marked, whatever the page says.', 'Без підпису. Просто під вікном ворога. Чорнило: на 5% більше шкоди; ворог зазнає на 12% більше шкоди протягом 3 ходів; вміння лишає стан «Мітка», що б не казала сторінка.', 'It is not signed. It is under the foe''s own window. Ink: 5% more damage; the foe takes 12% more damage for 3 turns; it leaves Marked, whatever the page says.'),
  ('Three Storeys High', 'Заввишки три поверхи', 'Three Storeys High'),
  ('You can read it from the next town. They have complained. Ink: 20% more damage; it is always a critical hit.', 'Видно із сусіднього міста. Вони вже скаржилися. Чорнило: на 20% більше шкоди; це завжди критичний удар.', 'You can read it from the next town. They have complained. Ink: 20% more damage; it is always a critical hit.'),
  ('Scented Ink', 'Напахчене чорнило', 'Scented Ink'),
  ('Violets. Under the violets: something else. Ink: 5% more damage; you heal 7% of max HP.', 'Фіалки. А під фіалками ще щось. Чорнило: на 5% більше шкоди; ви відновлюєте 7% макс. ОЗ.', 'Violets. Under the violets: something else. Ink: 5% more damage; you heal 7% of max HP.'),
  ('Sealed with Wax', 'Під сургучем', 'Sealed with Wax'),
  ('The foe is polite. It does not open other people''s letters. Ink: 10% more damage; the foe cannot use special moves for 2 turns.', 'Ворог вихований. Чужих листів не відкриває. Чорнило: на 10% більше шкоди; ворог не може вдаватися до особливих прийомів протягом 2 ходів.', 'The foe is polite. It does not open other people''s letters. Ink: 10% more damage; the foe cannot use special moves for 2 turns.'),
  ('With All My Heart', 'Від щирого серця', 'With All My Heart'),
  ('It says so at the bottom. The heart was not asked. Ink: 10% more damage; you drain 30% of the damage as HP.', 'Так написано внизу. Серце не питали. Чорнило: на 10% більше шкоди; ви поглинаєте 30% шкоди як ОЗ.', 'It says so at the bottom. The heart was not asked. Ink: 10% more damage; you drain 30% of the damage as HP.'),
  ('No Answer Came', 'Відповіді не було', 'No Answer Came'),
  ('So you wrote again. This time with the other end. Ink: 35% more damage; you heal 5% of max HP; it leaves Bleeding, whatever the page says.', 'Тож ви написали ще раз. Цього разу іншим кінцем. Чорнило: на 35% більше шкоди; ви відновлюєте 5% макс. ОЗ; вміння лишає стан «Кровотеча», що б не казала сторінка.', 'So you wrote again. This time with the other end. Ink: 35% more damage; you heal 5% of max HP; it leaves Bleeding, whatever the page says.'),
  ('A Splash of Something', 'Бризки чогось', 'A Splash of Something'),
  ('You did not write that part. It was the best part. Ink: chance decides how much of the damage lands, from 70% to 170%.', 'Цього місця ви не писали. Воно й вийшло найкраще. Чорнило: скільки шкоди влучить, вирішує випадок: від 70% до 170%.', 'You did not write that part. It was the best part. Ink: chance decides how much of the damage lands, from 70% to 170%.'),
  ('Upside Down', 'Догори дриґом', 'Upside Down'),
  ('The foe turns round to read it. That was the plan. Ink: 20% more damage; it leaves Off balance, whatever the page says.', 'Ворог перевертається, щоб прочитати. На те й розрахунок. Чорнило: на 20% більше шкоди; вміння лишає стан «Втрата рівноваги», що б не казала сторінка.', 'The foe turns round to read it. That was the plan. Ink: 20% more damage; it leaves Off balance, whatever the page says.'),
  ('Retteb Sdrawkcab', 'Дерепан модаз', 'Retteb Sdrawkcab'),
  ('Read it aloud. Better not twice. Ink: 10% more damage; it rhymes with everything; ready 1 turn sooner.', 'Прочитайте вголос. Двічі краще не треба. Чорнило: на 10% більше шкоди; вміння римується з усім; готове на 1 хід раніше.', 'Read it aloud. Better not twice. Ink: 10% more damage; it rhymes with everything; ready 1 turn sooner.'),
  ('And Then a Spoon', 'А потім ложка', 'And Then a Spoon'),
  ('Nobody knows what the spoon means. Everybody is afraid of it. Ink: chance decides how much of the damage lands, from 60% to 240%.', 'Ніхто не знає, що означає ложка. Усі її бояться. Чорнило: скільки шкоди влучить, вирішує випадок: від 60% до 240%.', 'Nobody knows what the spoon means. Everybody is afraid of it. Ink: chance decides how much of the damage lands, from 60% to 240%.'),
  ('See Below', 'Див. нижче', 'See Below'),
  ('The foe looks down. There is a small number on its foot. Ink: 5% more damage; 1 Word more in your sentence.', 'Ворог дивиться вниз. На нозі в нього маленька цифра. Чорнило: на 5% більше шкоди; у вашому реченні на 1 слово більше.', 'The foe looks down. There is a small number on its foot. Ink: 5% more damage; 1 Word more in your sentence.'),
  ('Very Small Print', 'Дуже дрібний шрифт', 'Very Small Print'),
  ('It is all in there. You only had to read it. Ink: 15% more damage; it ignores resistances.', 'Там усе написано. Треба було тільки прочитати. Чорнило: на 15% більше шкоди; вміння ігнорує опори.', 'It is all in there. You only had to read it. Ink: 15% more damage; it ignores resistances.'),
  ('Ibidem', 'Там само', 'Ibidem'),
  ('It means: in the same place. It hurts in the same place. Ink: 15% more damage; your sentence goes on even if there is nothing to read.', 'Тобто в тому самому місці. Болить теж у тому самому місці. Чорнило: на 15% більше шкоди; ваше речення триває, навіть коли читати нічого.', 'It means: in the same place. It hurts in the same place. Ink: 15% more damage; your sentence goes on even if there is nothing to read.'),
  ('Volume Nine: Index', 'Том дев''ятий: покажчик', 'Volume Nine: Index'),
  ('You drop it. It is the way it was meant to be used. Ink: 30% more damage; 1 Correction more on the foe.', 'Ви його кидаєте. Для цього він і призначений. Чорнило: на 30% більше шкоди; на ворогові на 1 правку більше.', 'You drop it. It is the way it was meant to be used. Ink: 30% more damage; 1 Correction more on the foe.'),
  ('Black Bar', 'Чорна смуга', 'Black Bar'),
  ('It goes over the eyes. It also goes over the mouth. Ink: 10% more damage; the foe cannot use special moves for 3 turns.', 'Закриває очі. Рот теж закриває. Чорнило: на 10% більше шкоди; ворог не може вдаватися до особливих прийомів протягом 3 ходів.', 'It goes over the eyes. It also goes over the mouth. Ink: 10% more damage; the foe cannot use special moves for 3 turns.'),
  ('Improper', 'Непристойно', 'Improper'),
  ('You read it six times to be sure. Ink: 5% more damage; the foe hits 20% softer for 3 turns.', 'Щоб переконатися, ви прочитали це шість разів. Чорнило: на 5% більше шкоди; ворог б''є на 20% слабше протягом 3 ходів.', 'You read it six times to be sure. Ink: 5% more damage; the foe hits 20% softer for 3 turns.'),
  ('For Your Own Good', 'Для вашого ж добра', 'For Your Own Good'),
  ('You always say so. Once it was even true. Ink: you gain a shield of 15% of max HP.', 'Ви завжди так кажете. Одного разу це була правда. Чорнило: ви отримуєте щит у 15% макс. ОЗ.', 'You always say so. Once it was even true. Ink: you gain a shield of 15% of max HP.'),
  ('The Whole Page', 'Уся сторінка', 'The Whole Page'),
  ('It is easier than finding the word. Ink: 15% more damage; the foe forgets the move it has announced; ready 2 turns later.', 'Так простіше, ніж шукати слово. Чорнило: на 15% більше шкоди; ворог забуває прийом, який оголосив; готове на 2 ходи пізніше.', 'It is easier than finding the word. Ink: 15% more damage; the foe forgets the move it has announced; ready 2 turns later.'),
  ('From A to C', 'Від А до В', 'From A to C'),
  ('The other volumes are heavier. Ink: 12% more damage; you recover 4% of mana.', 'Решта томів важчі. Чорнило: на 12% більше шкоди; ви відновлюєте 4% мани.', 'The other volumes are heavier. Ink: 12% more damage; you recover 4% of mana.'),
  ('See Also', 'Див. також', 'See Also'),
  ('It sends the foe from one page to the next. It gets dizzy. Ink: the foe takes 16% more damage for 3 turns.', 'Ворога посилають зі сторінки на сторінку. Йому паморочиться. Чорнило: ворог зазнає на 16% більше шкоди протягом 3 ходів.', 'It sends the foe from one page to the next. It gets dizzy. Ink: the foe takes 16% more damage for 3 turns.'),
  ('The Exact Meaning', 'Точне значення', 'The Exact Meaning'),
  ('Pain, noun. See: you. Ink: 10% more damage; it is always a critical hit.', 'Біль, іменник. Див.: ви. Чорнило: на 10% більше шкоди; це завжди критичний удар.', 'Pain, noun. See: you. Ink: 10% more damage; it is always a critical hit.'),
  ('Every Word There Is', 'Усі слова, які є', 'Every Word There Is'),
  ('In order. It takes the foe a moment to see where this is going. Ink: 10% more damage; 8% more damage for each Word of your sentence.', 'За абеткою. Ворог не одразу розуміє, до чого йдеться. Чорнило: на 10% більше шкоди; на 8% більше шкоди за кожне слово вашого речення.', 'In order. It takes the foe a moment to see where this is going. Ink: 10% more damage; 8% more damage for each Word of your sentence.'),
  ('In Three Copies', 'У трьох примірниках', 'In Three Copies'),
  ('One for the foe, one for the files, one for the wound. Ink: the blow comes in 3 parts and is 15% stronger in all.', 'Один ворогові, один в архів, один у рану. Чорнило: удар розпадається на 3 і загалом на 15% сильніший.', 'One for the foe, one for the files, one for the wound. Ink: the blow comes in 3 parts and is 15% stronger in all.'),
  ('Stamp Here', 'Місце для печатки', 'Stamp Here'),
  ('You stamp it. Then you stamp the paper. Ink: 5% more damage; you gain a shield of 12% of max HP.', 'Ви ставите печатку. А потім ще одну, на папері. Чорнило: на 5% більше шкоди; ви отримуєте щит у 12% макс. ОЗ.', 'You stamp it. Then you stamp the paper. Ink: 5% more damage; you gain a shield of 12% of max HP.'),
  ('Closed Until Thursday', 'Зачинено до четверга', 'Closed Until Thursday'),
  ('The foe stands there with its axe and does not know what to say. Ink: 5% more damage; the foe misses its next attack; ready 2 turns later.', 'Ворог стоїть із сокирою й не знає, що сказати. Чорнило: на 5% більше шкоди; ворог пропускає наступну атаку; готове на 2 ходи пізніше.', 'The foe stands there with its axe and does not know what to say. Ink: 5% more damage; the foe misses its next attack; ready 2 turns later.'),
  ('A Form for Forms', 'Бланк на бланки', 'A Form for Forms'),
  ('You need two of them to ask for the third. Ink: you heal 6% of max HP; you gain a shield of 12% of max HP; 1 Correction more on the foe.', 'Щоб попросити третій, треба два. Чорнило: ви відновлюєте 6% макс. ОЗ; ви отримуєте щит у 12% макс. ОЗ; на ворогові на 1 правку більше.', 'You need two of them to ask for the third. Ink: you heal 6% of max HP; you gain a shield of 12% of max HP; 1 Correction more on the foe.'),
  ('Borrowed Lines', 'Позичені рядки', 'Borrowed Lines'),
  ('They were lying around in a book. Ink: 5% more damage; you recover 6% of mana.', 'Валялися в одній книжці. Чорнило: на 5% більше шкоди; ви відновлюєте 6% мани.', 'They were lying around in a book. Ink: 5% more damage; you recover 6% of mana.'),
  ('Slightly Changed', 'Трохи змінено', 'Slightly Changed'),
  ('You moved a comma. It is yours now. Ink: the blow comes in 2 parts and is 25% stronger in all.', 'Ви переставили кому. Тепер це ваше. Чорнило: удар розпадається на 2 і загалом на 25% сильніший.', 'You moved a comma. It is yours now. Ink: the blow comes in 2 parts and is 25% stronger in all.'),
  ('That Was Mine', 'Це моє', 'That Was Mine'),
  ('Whatever the foe does, you did it first. Ink: 5% more damage; until your next turn you answer every blow for 40% of your attack.', 'Що б не зробив ворог, ви це зробили раніше. Чорнило: на 5% більше шкоди; до вашого наступного ходу ви відповідаєте на кожен удар на 40% вашої атаки.', 'Whatever the foe does, you did it first. Ink: 5% more damage; until your next turn you answer every blow for 40% of your attack.'),
  ('Same Book, New Cover', 'Та сама книжка, нова обкладинка', 'Same Book, New Cover'),
  ('The critics liked it better this time. Ink: 20% more damage; 1 Word more in your sentence; ready 1 turn sooner.', 'Критикам цього разу сподобалося більше. Чорнило: на 20% більше шкоди; у вашому реченні на 1 слово більше; готове на 1 хід раніше.', 'The critics liked it better this time. Ink: 20% more damage; 1 Word more in your sentence; ready 1 turn sooner.'),
  ('Page 1', 'Сторінка 1', 'Page 1'),
  ('It is empty. It is waiting for you to begin.', 'Вона порожня. Вона чекає, коли ви почнете.', 'It is empty. It is waiting for you to begin.'),
  ('Page 2', 'Сторінка 2', 'Page 2'),
  ('Page 3', 'Сторінка 3', 'Page 3'),
  ('Page 4', 'Сторінка 4', 'Page 4'),
  ('Page 5', 'Сторінка 5', 'Page 5'),
  ('Page 6', 'Сторінка 6', 'Page 6'),
  ('Page 7', 'Сторінка 7', 'Page 7'),
  ('Page 8', 'Сторінка 8', 'Page 8'),
  ('Page 9', 'Сторінка 9', 'Page 9'),
  ('Page 10', 'Сторінка 10', 'Page 10'),
  ('Page 11', 'Сторінка 11', 'Page 11'),
  ('Page 12', 'Сторінка 12', 'Page 12'),
  ('Refrain', 'Приспів', 'Refrain'),
  ('Everybody knows it by now. Even the foe hums along. The last skill you wrote and used happens once more, at 60%, and it always rhymes. It costs no mana and no turn.', 'Його вже знають усі. Навіть ворог підспівує. Останнє застосоване вміння, яке ви написали, повторюється на 60% і завжди римується. Не коштує мани й не забирає ходу.', 'Everybody knows it by now. Even the foe hums along. The last skill you wrote and used happens once more, at 60%, and it always rhymes. It costs no mana and no turn.'),
  ('Strike It Out', 'Викреслити', 'Strike It Out'),
  ('One long red line. It goes through the foe, mainly. Only with 3 Corrections or more on the foe. All of them land at once, each for 35% of your attack, and the foe forgets the move it has announced. It costs no turn.', 'Одна довга червона лінія. Проходить здебільшого крізь ворога. Лише коли на ворогові щонайменше 3 правки. Усі вони б''ють разом, кожна на 35% вашої атаки, і ворог забуває прийом, який оголосив. Не забирає ходу.', 'One long red line. It goes through the foe, mainly. Only with 3 Corrections or more on the foe. All of them land at once, each for 35% of your attack, and the foe forgets the move it has announced. It costs no turn.'),
  ('Said plainly, and meant.', 'Сказано прямо, і це не жарт.', 'Said plainly, and meant.'),
  ('It goes on burning after the full stop.', 'Після крапки воно ще горить.', 'It goes on burning after the full stop.'),
  ('It is said coldly, and the foe loses heart.', 'Сказано холодно, і у ворога опускаються руки.', 'It is said coldly, and the foe loses heart.'),
  ('Three short words, one after another.', 'Три короткі слова, одне за одним.', 'Three short words, one after another.'),
  ('It sounds harmless. It is not.', 'Звучить безневинно. Але ні.', 'It sounds harmless. It is not.'),
  ('It takes back more than it says.', 'Забирає більше, ніж каже.', 'It takes back more than it says.'),
  ('You read it aloud, and the words stand in front of you.', 'Ви читаєте вголос, і слова стають перед вами.', 'You read it aloud, and the words stand in front of you.'),
  ('The whole book is on fire. It reads better this way.', 'Горить уся книжка. Так вона читається краще.', 'The whole book is on fire. It reads better this way.'),
  ('A poem about the sun. The sun has heard it and left.', 'Вірш про сонце. Сонце послухало й пішло.', 'A poem about the sun. The sun has heard it and left.'),
  ('It rings once for every word you used.', 'Дзвонить раз за кожне ваше слово.', 'It rings once for every word you used.'),
  ('Please do not breathe in while reading.', 'Під час читання просимо не вдихати.', 'Please do not breathe in while reading.'),
  ('A cookbook. You are nearly sure.', 'Кулінарна книга. Ви майже певні.', 'A cookbook. You are nearly sure.'),
  ('Volume one weighs eleven tons.', 'Перший том важить одинадцять тонн.', 'Volume one weighs eleven tons.'),
  ('Everybody is in it. The foe is on page two.', 'Тут написано про всіх. Ворог на другій сторінці.', 'Everybody is in it. The foe is on page two.'),
  ('There is applause. It is the stars.', 'Лунають оплески. Це зорі.', 'There is applause. It is the stars.'),
  ('It has four chapters, and all of them are running.', 'У ній чотири розділи, і всі кудись мчать.', 'It has four chapters, and all of them are running.'),
  ('You wrote the last page first. It is about the foe.', 'Останню сторінку ви написали першою. Вона про ворога.', 'You wrote the last page first. It is about the foe.'),
  ('Every word in it is crossed out. It still says something.', 'Кожне слово викреслене. І все одно щось каже.', 'Every word in it is crossed out. It still says something.'),
  ('It snows from the first line to the last.', 'Від першого рядка до останнього йде сніг.', 'It snows from the first line to the last.'),
  ('First Draft', 'Перша чернетка', 'First Draft'),
  ('Second Draft', 'Друга чернетка', 'Second Draft'),
  ('Third Draft', 'Третя чернетка', 'Third Draft'),
  ('Fourth Draft', 'Четверта чернетка', 'Fourth Draft'),
  ('Fifth Draft', 'П''ята чернетка', 'Fifth Draft'),
  ('Sixth Draft', 'Шоста чернетка', 'Sixth Draft'),
  ('Seventh Draft', 'Сьома чернетка', 'Seventh Draft'),
  ('Eighth Draft', 'Восьма чернетка', 'Eighth Draft'),
  ('Ninth Draft', 'Дев''ята чернетка', 'Ninth Draft'),
  ('Tenth Draft', 'Десята чернетка', 'Tenth Draft'),
  ('Eleventh Draft', 'Одинадцята чернетка', 'Eleventh Draft'),
  ('Twelfth Draft', 'Дванадцята чернетка', 'Twelfth Draft'),
  ('Rhymester', 'Віршомаз', 'Rhymester'),
  ('Says everything twice', 'Каже все двічі', 'Says everything twice'),
  ('It does not have to be good. It has to rhyme.', 'Воно не мусить бути добрим. Воно мусить римуватися.', 'It does not have to be good. It has to rhyme.'),
  ('Proofreader', 'Коректор', 'Proofreader'),
  ('Finds what is wrong with the foe', 'Знаходить помилки у ворогові', 'Finds what is wrong with the foe'),
  ('There is a mistake on every page. This one has teeth.', 'На кожній сторінці є помилка. Ця з зубами.', 'There is a mistake on every page. This one has teeth.'),
  ('Epitaphist', 'Епітафник', 'Epitaphist'),
  ('You write the last line first. The rest is a formality.', 'Останній рядок ви пишете першим. Решта: формальність.', 'You write the last line first. The rest is a formality.'),
  ('Lullabist', 'Колисанник', 'Lullabist'),
  ('You sing them to sleep. Some of them wake up again.', 'Ви співаєте їм на ніч. Дехто потім прокидається.', 'You sing them to sleep. Some of them wake up again.'),
  ('Wallscribbler', 'Стінописець', 'Wallscribbler'),
  ('Paper costs money. Walls are everywhere.', 'Папір коштує грошей. А стіни всюди.', 'Paper costs money. Walls are everywhere.'),
  ('Love-Letterist', 'Любописець', 'Love-Letterist'),
  ('You write them for other people. The answers come to you.', 'Ви пишете їх для інших. А відповіді приходять вам.', 'You write them for other people. The answers come to you.'),
  ('Nonsensist', 'Нісенітник', 'Nonsensist'),
  ('The moon wears a hat of soup. The foe thinks about it a moment too long.', 'Місяць носить капелюх із борщу. Ворог думає про це на мить задовго.', 'The moon wears a hat of soup. The foe thinks about it a moment too long.'),
  ('Footnoter', 'Приміткар', 'Footnoter'),
  ('The book is four pages long. The notes are nine hundred.', 'У книжці чотири сторінки. Приміток дев''ятсот.', 'The book is four pages long. The notes are nine hundred.'),
  ('Censor', 'Цензор', 'Censor'),
  ('You take out what is not fit to be read. Today that is the foe.', 'Ви прибираєте те, чого не слід читати. Сьогодні це ворог.', 'You take out what is not fit to be read. Today that is the foe.'),
  ('Lexicographer', 'Словникар', 'Lexicographer'),
  ('You know every word there is. You are waiting for a chance to use the last one.', 'Ви знаєте всі слова на світі. Тільки чекаєте нагоди вжити останнє.', 'You know every word there is. You are waiting for a chance to use the last one.'),
  ('Form-Filler', 'Бланкар', 'Form-Filler'),
  ('You cannot be killed today. You have no appointment.', 'Сьогодні вас убити не можна. Ви не записані.', 'You cannot be killed today. You have no appointment.'),
  ('Plagiarist', 'Плагіатор', 'Plagiarist'),
  ('Everything has been written already. You are only sorting it.', 'Усе вже написано до вас. Ви лише розкладаєте.', 'Everything has been written already. You are only sorting it.'),
  ('Reads While Walking', 'Читає на ходу', 'Reads While Walking'),
  ('Eats at the Desk', 'Їсть за письмовим столом', 'Eats at the Desk'),
  ('Writes in the Dark', 'Пише в темряві', 'Writes in the Dark'),
  ('Sells Old Paper', 'Здає макулатуру', 'Sells Old Paper'),
  ('Knows Everybody''s Dates', 'Знає всі дати', 'Knows Everybody''s Dates'),
  ('Dust on the Sleeves', 'Пил на рукавах', 'Dust on the Sleeves'),
  ('Stocking Feet', 'У самих шкарпетках', 'Stocking Feet'),
  ('A Voice Like a Blanket', 'Голос, як ковдра', 'A Voice Like a Blanket'),
  ('Paint on the Boots', 'Фарба на чоботях', 'Paint on the Boots'),
  ('Knows Every Roof', 'Знає всі дахи', 'Knows Every Roof'),
  ('A Drawer Full of Ribbons', 'Повна шухляда стрічок', 'A Drawer Full of Ribbons'),
  ('Eyes Red from Writing', 'Очі, червоні від писання', 'Eyes Red from Writing'),
  ('Seven Hats', 'Сім капелюхів', 'Seven Hats'),
  ('Agrees with the Furniture', 'Згода з меблями', 'Agrees with the Furniture'),
  ('Reads the Back First', 'Починає з кінця', 'Reads the Back First'),
  ('Three Pairs of Glasses', 'Три пари окулярів', 'Three Pairs of Glasses'),
  ('A Desk with a Lock', 'Стіл із замком', 'A Desk with a Lock'),
  ('Has Read the Bad Parts', 'Читає найгірші місця', 'Has Read the Bad Parts'),
  ('Sleeps on Volume Four', 'Спить на четвертому томі', 'Sleeps on Volume Four'),
  ('Always Has the Word', 'Завжди знає слово', 'Always Has the Word'),
  ('Closed for Lunch', 'Обідня перерва', 'Closed for Lunch'),
  ('The Right Window', 'Потрібне віконце', 'The Right Window'),
  ('Two Libraries, No Card', 'Дві бібліотеки, жодного квитка', 'Two Libraries, No Card'),
  ('A Good Memory for Pages', 'Добра пам''ять на сторінки', 'A Good Memory for Pages'),
  ('A Rhyme for Everything', 'Рима на все', 'A Rhyme for Everything'),
  ('Even for "month". It took a year.', 'Навіть на слово «місяць». Пішов рік.', 'Even for "month". It took a year.'),
  ('Now All Together', 'А тепер усі разом', 'Now All Together'),
  ('The foe comes in too early. They always do.', 'Ворог вступає зарано. Завжди так.', 'The foe comes in too early. They always do.'),
  ('The Same Again, Louder', 'Те саме, тільки гучніше', 'The Same Again, Louder'),
  ('The critics were against it. You were louder.', 'Критики були проти. Ви були гучніші.', 'The critics were against it. You were louder.'),
  ('Cannot Stop Rhyming', 'Римується саме', 'Cannot Stop Rhyming'),
  ('Your friends have asked you to. Your friends live elsewhere now.', 'Друзі просили перестати. Друзі тепер живуть деінде.', 'Your friends have asked you to. Your friends live elsewhere now.'),
  ('Short and True', 'Коротко й правдиво', 'Short and True'),
  ('Long and Kind', 'Довго й ласкаво', 'Long and Kind'),
  ('Stones with Your Words', 'Камені з вашими словами', 'Stones with Your Words'),
  ('One of them asks you to correct a letter.', 'Один із них просить виправити літеру.', 'One of them asks you to correct a letter.'),
  ('And Then There Was Nobody', 'І не стало нікого', 'And Then There Was Nobody'),
  ('Your Own Is Ready', 'Ваша вже готова', 'Your Own Is Ready'),
  ('You have rewritten it eleven times. It is getting better.', 'Ви переписували її одинадцять разів. Стає дедалі краще.', 'You have rewritten it eleven times. It is getting better.'),
  ('Last Words, First Edition', 'Останні слова, перше видання', 'Last Words, First Edition'),
  ('Signed by the author. The author is late.', 'З підписом автора. Автора вже немає.', 'Signed by the author. The author is late.'),
  ('One More Story', 'Ще одну казку', 'One More Story'),
  ('Blow Out the Candle', 'Задути свічку', 'Blow Out the Candle'),
  ('Nights Without a Nightmare', 'Ночі без жахіть', 'Nights Without a Nightmare'),
  ('The nightmares come to you now. They want the second verse.', 'Жахіття тепер ходять до вас. Просять другий куплет.', 'The nightmares come to you now. They want the second verse.'),
  ('Sleep, My Darling, Sleep', 'Ой ходить сон', 'Sleep, My Darling, Sleep'),
  ('They Asked for It Again', 'Просили ще раз', 'They Asked for It Again'),
  ('In their sleep. You found that touching.', 'Уві сні. Вас це зворушило.', 'In their sleep. You found that touching.'),
  ('The Dragon Snores', 'Дракон хропе', 'The Dragon Snores'),
  ('It took four nights. You are very tired yourself.', 'Пішло чотири ночі. Ви й самі дуже втомилися.', 'It took four nights. You are very tired yourself.'),
  ('A Bigger Wall', 'Більша стіна', 'A Bigger Wall'),
  ('A Blank Wall', 'Чиста стіна', 'A Blank Wall'),
  ('Walls That Remember', 'Стіни, що пам''ятають', 'Walls That Remember'),
  ('One of them has started to answer.', 'Одна з них уже відповідає.', 'One of them has started to answer.'),
  ('Do Not Write on This Wall', 'На стіні не писати', 'Do Not Write on This Wall'),
  ('The Mayor''s Horse', 'Кінь бурмистра', 'The Mayor''s Horse'),
  ('White, wide and very patient. You had no choice.', 'Білий, широкий і дуже терплячий. Вибору не було.', 'White, wide and very patient. You had no choice.'),
  ('Wet Paint', 'Обережно, пофарбовано', 'Wet Paint'),
  ('The foe touched it to see. Everybody does.', 'Ворог торкнувся, щоб перевірити. Усі так роблять.', 'The foe touched it to see. Everybody does.'),
  ('Every Day a Letter', 'Щодня лист', 'Every Day a Letter'),
  ('Postscript', 'Постскриптум', 'Postscript'),
  ('Weddings You Are to Blame For', 'Весілля через вас', 'Weddings You Are to Blame For'),
  ('You were invited to all of them. You sat at the back and corrected the vows.', 'Вас запрошували на всі. Ви сиділи ззаду й правили обітниці.', 'You were invited to all of them. You sat at the back and corrected the vows.'),
  ('Burn After Reading', 'Спалити після прочитання', 'Burn After Reading'),
  ('She Kept Them All', 'Збереглися всі', 'She Kept Them All'),
  ('In a box. Under the bed. Under the sword.', 'У скриньці. Під ліжком. Під мечем.', 'In a box. Under the bed. Under the sword.'),
  ('Finally, an Answer', 'Нарешті відповідь', 'Finally, an Answer'),
  ('It is one word. You read it every evening.', 'Одне слово. Ви перечитуєте його щовечора.', 'It is one word. You read it every evening.'),
  ('It Means Nothing', 'Нічого не означає', 'It Means Nothing'),
  ('It Means Everything', 'Означає все', 'It Means Everything'),
  ('Grown Men Who Wept', 'Ридали навіть ковалі', 'Grown Men Who Wept'),
  ('They could not say why. The spoon knows.', 'Чому саме, сказати не могли. Ложка знає.', 'They could not say why. The spoon knows.'),
  ('Twenty-Three Bananas', 'Двадцять три гарбузи', 'Twenty-Three Bananas'),
  ('The Fish Was Right', 'Риба мала рацію', 'The Fish Was Right'),
  ('It said so at the time. You wrote it down as a joke.', 'Вона одразу казала. Ви записали це як жарт.', 'It said so at the time. You wrote it down as a joke.'),
  ('The End (Middle)', 'Кінець (середина)', 'The End (Middle)'),
  ('Turn the page. There is no page.', 'Перегорніть сторінку. Сторінки немає.', 'Turn the page. There is no page.'),
  ('A Sharper Pencil', 'Гостріший олівець', 'A Sharper Pencil'),
  ('You sharpen it with your eyes closed. It is a kind of prayer.', 'Ви стружете його із заплющеними очима. Це майже молитва.', 'You sharpen it with your eyes closed. It is a kind of prayer.'),
  ('A Second Reading', 'Друга вичитка', 'A Second Reading'),
  ('There were two more. There are always two more.', 'Знайшлося ще дві. Завжди знаходиться ще дві.', 'There were two more. There are always two more.'),
  ('Comma, and Then', 'Кома, а далі', 'Comma, and Then'),
  ('Everything important comes after it.', 'Усе важливе стоїть після неї.', 'Everything important comes after it.'),
  ('All of It Is Wrong', 'Усе не так', 'All of It Is Wrong'),
  ('The world was not proofread. You lie awake over it.', 'Світ ніхто не вичитував. Ви через це не спите.', 'The world was not proofread. You lie awake over it.'),
  ('Longer Notes', 'Довші примітки', 'Longer Notes'),
  ('Notes on the Notes', 'Примітки до приміток', 'Notes on the Notes'),
  ('Pages You Have Finished', 'Дочитані сторінки', 'Pages You Have Finished'),
  ('There is one you never finish. It keeps growing.', 'Одну ви не дочитаєте ніколи. Вона росте.', 'There is one you never finish. It keeps growing.'),
  ('See Page One', 'Див. сторінку першу', 'See Page One'),
  ('A Note in Your Own Hand', 'Примітка вашою рукою', 'A Note in Your Own Hand'),
  ('It says: no. You do not remember writing it.', 'Там написано: ні. Ви не пригадуєте, щоб це писали.', 'It says: no. You do not remember writing it.'),
  ('The Note That Ate the Book', 'Примітка, що з''їла книжку', 'The Note That Ate the Book'),
  ('It is still hungry. You keep it on the top shelf.', 'Вона досі голодна. Стоїть на верхній полиці.', 'It is still hungry. You keep it on the top shelf.'),
  ('Not for Children', 'Дітям не можна', 'Not for Children'),
  ('Not for Anybody', 'Нікому не можна', 'Not for Anybody'),
  ('Things Nobody Will Ever Know', 'Те, чого ніхто не дізнається', 'Things Nobody Will Ever Know'),
  ('You know. It makes you smile in the wrong places.', 'Ви знаєте. І всміхаєтеся там, де не слід.', 'You know. It makes you smile in the wrong places.'),
  ('There Was Nothing Here', 'Тут нічого не було', 'There Was Nothing Here'),
  ('A Hole in the Newspaper', 'Дірка в газеті', 'A Hole in the Newspaper'),
  ('It has your favourite shape by now.', 'Вона вже вашої улюбленої форми.', 'It has your favourite shape by now.'),
  ('Everything but the Title', 'Усе, крім назви', 'Everything but the Title'),
  ('The title was changed too, just to be safe.', 'Назву теж змінили, про всяк випадок.', 'The title was changed too, just to be safe.'),
  ('A Rare Word', 'Рідкісне слово', 'A Rare Word'),
  ('A Long Word', 'Довге слово', 'A Long Word'),
  ('Words Nobody Else Uses', 'Слова, яких ніхто не вживає', 'Words Nobody Else Uses'),
  ('You take them out for a walk on Sundays.', 'По неділях ви виводите їх на прогулянку.', 'You take them out for a walk on Sundays.'),
  ('The Word for This', 'Слово для цього', 'The Word for This'),
  ('Two Meanings', 'Два значення', 'Two Meanings'),
  ('The foe picked the wrong one.', 'Ворог обрав не те.', 'The foe picked the wrong one.'),
  ('The Word After That', 'Слово після останнього', 'The Word After That'),
  ('You always have it. That is what the dictionary is for.', 'Воно завжди за вами. Для того й словник.', 'You always have it. That is what the dictionary is for.'),
  ('The Queue', 'Черга', 'The Queue'),
  ('Out of Order', 'Не працює', 'Out of Order'),
  ('Forms in the Cellar', 'Бланки в підвалі', 'Forms in the Cellar'),
  ('Somebody lives down there. They have a permit.', 'Там хтось живе. З дозволом.', 'Somebody lives down there. They have a permit.'),
  ('Rejected', 'Відмовлено', 'Rejected'),
  ('Signature Missing', 'Бракує підпису', 'Signature Missing'),
  ('It is always yours.', 'Щоразу вашого.', 'It is always yours.'),
  ('Office of Everything', 'Канцелярія всього', 'Office of Everything'),
  ('Second floor. The stairs are on the third.', 'Другий поверх. Сходи на третьому.', 'Second floor. The stairs are on the third.'),
  ('Whole Chapters', 'Цілі розділи', 'Whole Chapters'),
  ('Just the Good Parts', 'Тільки найкраще', 'Just the Good Parts'),
  ('Books with Your Name In', 'Книжки з вашим іменем', 'Books with Your Name In'),
  ('It is under somebody else''s name. In pencil.', 'Воно під чужим. Олівцем.', 'It is under somebody else''s name. In pencil.'),
  ('You Read It Here First', 'Уперше саме тут', 'You Read It Here First'),
  ('The Author Is Pleased', 'Автор задоволений', 'The Author Is Pleased'),
  ('He came to say so. He brought a stick.', 'Прийшов сказати особисто. З палицею.', 'He came to say so. He brought a stick.'),
  ('This Line Is Yours', 'Цей рядок ваш', 'This Line Is Yours'),
  ('Really. You wrote it. It scared you a little.', 'Справді. Ви самі його написали. Аж моторошно.', 'Really. You wrote it. It scared you a little.'),
  ('Letter to the Editor', 'Лист до редакції', 'Letter to the Editor'),
  ('You strike back for 60% of your attack, and the foe is left Marked.', 'Ви б''єте у відповідь на 60% вашої атаки, і на ворогові лишається Мітка.', 'You strike back for 60% of your attack, and the foe is left Marked.'),
  ('An Unwritten makes a note of it, and the note is sharp.', 'Неписаний робить помітку, і ця помітка гостра.', 'An Unwritten makes a note of it, and the note is sharp.'),
  ('Paper Armor', 'Паперові обладунки', 'Paper Armor'),
  ('The blow is halved, and a shield worth 8% of your health goes up.', 'Удар удвічі слабший, і здіймається щит у 8% здоров''я.', 'The blow is halved, and a shield worth 8% of your health goes up.'),
  ('It is only paper. There is a great deal of it.', 'Це лише папір. Зате його дуже багато.', 'It is only paper. There is a great deal of it.'),
  ('The Next Chapter', 'Наступний розділ', 'The Next Chapter'),
  ('Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров''я й відновлюєте 10% мани.', 'Once a fight: you stay alive with 12% of your health and recover 10% of your mana.'),
  ('The story does not end here. Somebody turns the page.', 'Історія тут не закінчується. Хтось перегортає сторінку.', 'The story does not end here. Somebody turns the page.'),
  ('A Verse Before Breakfast', 'Вірш перед сніданком', 'A Verse Before Breakfast'),
  ('Rhymester only. Stronger skills.', 'Лише для Віршомаза. Сильніші вміння.', 'Rhymester only. Stronger skills.'),
  ('Nothing Gets Past You', 'Повз вас ніщо не пройде', 'Nothing Gets Past You'),
  ('Proofreader only. More armor.', 'Лише для Коректора. Більше броні.', 'Proofreader only. More armor.'),
  ('Study: Reads While Walking', 'Вивчення: Читає на ходу', 'Study: Reads While Walking'),
  ('The bonuses of the Reads While Walking mastery grow while you wear it.', 'Бонуси майстерності «Читає на ходу» зростають, поки ви її носите.', 'The bonuses of the Reads While Walking mastery grow while you wear it.'),
  ('Study: Eats at the Desk', 'Вивчення: Їсть за письмовим столом', 'Study: Eats at the Desk'),
  ('The bonuses of the Eats at the Desk mastery grow while you wear it.', 'Бонуси майстерності «Їсть за письмовим столом» зростають, поки ви її носите.', 'The bonuses of the Eats at the Desk mastery grow while you wear it.'),
  ('Study: Writes in the Dark', 'Вивчення: Пише в темряві', 'Study: Writes in the Dark'),
  ('The bonuses of the Writes in the Dark mastery grow while you wear it.', 'Бонуси майстерності «Пише в темряві» зростають, поки ви її носите.', 'The bonuses of the Writes in the Dark mastery grow while you wear it.'),
  ('Study: Sells Old Paper', 'Вивчення: Здає макулатуру', 'Study: Sells Old Paper'),
  ('The bonuses of the Sells Old Paper mastery grow while you wear it.', 'Бонуси майстерності «Здає макулатуру» зростають, поки ви її носите.', 'The bonuses of the Sells Old Paper mastery grow while you wear it.'),
  ('Dries at the Edges', 'Підсихає по краях', 'Dries at the Edges'),
  ('Takes the Shape of a Dog', 'Стає схожим на пса', 'Takes the Shape of a Dog'),
  ('Hums the Refrain', 'Мугикає приспів', 'Hums the Refrain'),
  ('Covers the Sad Part', 'Затуляє сумне місце', 'Covers the Sad Part'),
  ('Takes the Shape of an Axe', 'Стає схожим на сокиру', 'Takes the Shape of an Axe'),
  ('Lies Down on the Wound', 'Лягає на рану', 'Lies Down on the Wound'),
  ('Skill, every 5 turns: covers your worst wound and heals you for 10%.', 'Уміння, кожні 5 ходів: затуляє вашу найгіршу рану і зцілює вас на 10%.', 'Skill, every 5 turns: covers your worst wound and heals you for 10%.'),
  ('A Whole Inkwell', 'Ціла чорнильниця', 'A Whole Inkwell'),
  ('Looks Like a Face', 'Схожий на обличчя', 'Looks Like a Face'),
  ('Soaks Through', 'Просочується', 'Soaks Through'),
  ('Comes Through on the Other Side', 'Проступає з іншого боку', 'Comes Through on the Other Side'),
  ('Points at the Mistake', 'Показує на помилку', 'Points at the Mistake'),
  ('Cannot Be Washed Out', 'Не відпирається', 'Cannot Be Washed Out'),
  ('Falls on the Page', 'Падає на сторінку', 'Falls on the Page'),
  ('Skill, every 5 turns: lands on the foe from above for 200% damage.', 'Уміння, кожні 5 ходів: падає на ворога згори на 200% шкоди.', 'Skill, every 5 turns: lands on the foe from above for 200% damage.'),
  ('The Best Part of the Book', 'Найкраще місце в книжці', 'The Best Part of the Book'),
  ('Blot That Got Up', 'Ляпка, що встала', 'Blot That Got Up'),
  ('It fell out of the pen on page three. It has been following you since page four.', 'Випала з пера на третій сторінці. З четвертої ходить за вами.', 'It fell out of the pen on page three. It has been following you since page four.'),
  ('The desk in the rain', 'Стіл під дощем', 'The desk in the rain'),
  ('A writing desk in the open air. It always rains there, and the paper is always dry. Ann O''Nym says that she only borrows the place, and does not say from whom.', 'Письмовий стіл просто неба. Там завжди дощ, а папір завжди сухий. Анна Німна каже, що це місце лише позичила, і не каже, в кого.', 'A writing desk in the open air. It always rains there, and the paper is always dry. Ann O''Nym says that she only borrows the place, and does not say from whom.'),
  ('Quill', 'Перо', 'Quill'),
  ('Two-handed: a feather as long as a spear, and just as well sharpened. It hits with your Intellect and half of your Spirit. +2% critical chance. Reach 4.', 'Дворучне: перо завдовжки зі спис, і нагострене не гірше. Б''є вашим Інтелектом і половиною Духу. +2% до шансу критичного удару. Досяжність 4.', 'Two-handed: a feather as long as a spear, and just as well sharpened. It hits with your Intellect and half of your Spirit. +2% critical chance. Reach 4.'),
  ('Quills', 'Пера', 'Quills'),
  ('Quills as long as a spear. The Curio shop does not say what they were pulled out of.', 'Пера завдовжки зі спис. З кого їх висмикнули, у Крамниці дивовиж не кажуть.', 'Quills as long as a spear. The Curio shop does not say what they were pulled out of.'),
  ('Goose Quill', 'Гусяче перо', 'Goose Quill'),
  ('Raven Quill', 'Воронове перо', 'Raven Quill'),
  ('Heron Quill', 'Чаплине перо', 'Heron Quill'),
  ('Owl Quill', 'Совине перо', 'Owl Quill'),
  ('Swan Quill', 'Лебедине перо', 'Swan Quill'),
  ('Eagle Quill', 'Орлине перо', 'Eagle Quill'),
  ('Cockatrice Quill', 'Василіскове перо', 'Cockatrice Quill'),
  ('Griffin Quill', 'Грифонове перо', 'Griffin Quill'),
  ('Phoenix Quill', 'Феніксове перо', 'Phoenix Quill'),
  ('Angel Quill', 'Янгольське перо', 'Angel Quill'),
  ('You can read it from behind. People do.', 'Ззаду його можна читати. Люди так і роблять.', 'You can read it from behind. People do.'),
  ('Folded Paper Hat', 'Складаний паперовий капелюх', 'Folded Paper Hat'),
  ('Newspaper Paper Hat', 'Газетний паперовий капелюх', 'Newspaper Paper Hat'),
  ('Love-Letter Paper Hat', 'Листовий паперовий капелюх', 'Love-Letter Paper Hat'),
  ('Sheet-Music Paper Hat', 'Нотний паперовий капелюх', 'Sheet-Music Paper Hat'),
  ('Sea-Chart Paper Hat', 'Мапний паперовий капелюх', 'Sea-Chart Paper Hat'),
  ('Parchment Paper Hat', 'Пергаментний паперовий капелюх', 'Parchment Paper Hat'),
  ('Unpaid-Bill Paper Hat', 'Рахунковий паперовий капелюх', 'Unpaid-Bill Paper Hat'),
  ('Testament Paper Hat', 'Заповітний паперовий капелюх', 'Testament Paper Hat'),
  ('Royal-Decree Paper Hat', 'Указний паперовий капелюх', 'Royal-Decree Paper Hat'),
  ('Blank-Page Paper Hat', 'Чистий паперовий капелюх', 'Blank-Page Paper Hat'),
  ('Quill with No Goose', 'Перо без гуски', 'Quill with No Goose'),
  ('It lay in the middle of nowhere, in a puddle of ink. Something had just stopped writing.', 'Лежало посеред нічого, у калюжі чорнила. Хтось щойно перестав писати.', 'It lay in the middle of nowhere, in a puddle of ink. Something had just stopped writing.'),
  ('Complaint of a Crow', 'Воронова скарга', 'Complaint of a Crow'),
  ('It is about the scarecrow. It has nine points.', 'На опудало. Із дев''яти пунктів.', 'It is about the scarecrow. It has nine points.'),
  ('Shipping Forecast', 'Прогноз для моряків', 'Shipping Forecast'),
  ('It says: worse, then wet.', 'Там написано: гірше, місцями мокро.', 'It says: worse, then wet.'),
  ('Pen of a Witness', 'Перо свідка', 'Pen of a Witness'),
  ('It saw everything. It was dipped in it.', 'Бачило все. У те й умочене.', 'It saw everything. It was dipped in it.'),
  ('Report from the Siege', 'Звіт про облогу', 'Report from the Siege'),
  ('Day one: they are still outside. Day ninety: so are we.', 'День перший: вони досі зовні. День дев''яностий: ми теж.', 'Day one: they are still outside. Day ninety: so are we.'),
  ('Shopping List of a Banshee', 'Список покупок банші', 'Shopping List of a Banshee'),
  ('Bread. Milk. Everybody.', 'Хліб. Молоко. Усі.', 'Bread. Milk. Everybody.'),
  ('Vow of Silence, Annotated', 'Обітниця мовчання з примітками', 'Vow of Silence, Annotated'),
  ('The notes are quite loud.', 'Примітки досить гучні.', 'The notes are quite loud.'),
  ('Weather Diary', 'Щоденник погоди', 'Weather Diary'),
  ('The last entry is a hole with burnt edges.', 'Останній запис: дірка з обгорілими краями.', 'The last entry is a hole with burnt edges.'),
  ('Notice of Winter', 'Повідомлення про зиму', 'Notice of Winter'),
  ('It was sent in good time. Nobody opens letters from the north.', 'Надіслане вчасно. Листів із півночі ніхто не відкриває.', 'It was sent in good time. Nobody opens letters from the north.'),
  ('Minutes of the Swamp', 'Протокол болота', 'Minutes of the Swamp'),
  ('Item one: more swamp. Carried.', 'Пункт перший: більше болота. Ухвалено.', 'Item one: more swamp. Carried.'),
  ('Autobiography of a Stone', 'Автобіографія каменя', 'Autobiography of a Stone'),
  ('It begins well and then nothing happens for nine hundred pages.', 'Початок цікавий, а далі дев''ятсот сторінок нічого.', 'It begins well and then nothing happens for nine hundred pages.'),
  ('The Dragon''s Side of It', 'А ось що каже дракон', 'The Dragon''s Side of It'),
  ('Nobody had asked before.', 'Досі ніхто не питав.', 'Nobody had asked before.'),
  ('Page Torn from the End', 'Сторінка, вирвана з кінця', 'Page Torn from the End'),
  ('You have not looked. You hold it face down.', 'Ви не дивилися. Тримаєте текстом донизу.', 'You have not looked. You hold it face down.'),
  ('A Line Left Out', 'Пропущений рядок', 'A Line Left Out'),
  ('There should be a node here. It says so in the margin.', 'Тут мав бути вузол. Так написано на полях.', 'There should be a node here. It says so in the margin.'),
  ('Rubbed Out', 'Витерте', 'Rubbed Out'),
  ('You can still see what it said if you hold it to the light. It said your name.', 'Якщо глянути проти світла, ще видно, що там було. Там було ваше ім''я.', 'You can still see what it said if you hold it to the light. It said your name.'),
  ('The Middle of It', 'Сама середина', 'The Middle of It'),
  ('First Line', 'Перший рядок', 'First Line'),
  ('It was a dark and stormy night. You cross it out. It was a night. You cross that out too.', 'Була темна буремна ніч. Ви викреслюєте. Була ніч. Це ви викреслюєте теж.', 'It was a dark and stormy night. You cross it out. It was a night. You cross that out too.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.35.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- ---------------------------------------------------------------------------------------------------------------
-- 9. The inner workings of a fight are for the server only
-- ---------------------------------------------------------------------------------------------------------------
/* A new function is open to every signed-in player until somebody closes it, and the wrappers around battle_act and pvp_do are new functions in every class since the Oathsworn.
   This class made new ones once more, so the lock of 0268 is put on again. tests/db/locked.test.mjs keeps watch. */
do $$ declare f regprocedure; begin
  for f in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prosecdef
      and p.proargtypes::oid[] && array['public.battles'::regtype::oid, 'public.pvp_fights'::regtype::oid, 'public.party_fights'::regtype::oid] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

notify pgrst, 'reload schema';
