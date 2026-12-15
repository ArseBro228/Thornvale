-- v0.22.22: fixes from the full test pass of December 15.
--
-- 1. Admin panel: "Set side" always failed. admin_set_side() (0137) called public.admin_require(), which was
--    never written; it now checks the admin like every other admin_* function (admin_check()).
-- 2. Picking a race kept the hero's hit points but not their share of the new maximum, so a fresh castaway
--    whose race adds Vitality began the story hurt (193 of 235 HP for a Stonekin). The share is kept now,
--    as the comment in choose_race() always said: a hero at full health stays at full health.
-- 3. New players' first fights: Uncommon and Large monsters roll from level 3 (was 1), so the isle's level 1-2
--    monsters are only small or normal and common (Arsen's call). Huge and Rare already wait for level 4.
-- 4. Ukrainian for the v0.22.21 patch note, the new texts and this patch's notes.
--
-- Needs 0173. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. admin_set_side
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.admin_set_side(uuid,text)'::regprocedure,
  $$declare who uuid := public.admin_require(); c public.characters;$$,
  $$declare who text := public.admin_check(); c public.characters;   /* v02222: admin_require() never existed */$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. choose_race keeps the share of health
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.choose_race(text)'::regprocedure,
  $$declare c public.characters; r public.races; pts int;$$,
  $$declare c public.characters; r public.races; pts int; old_max int; old_hp int;   /* v02222 */$$);
select pg_temp.patch('public.choose_race(text)'::regprocedure,
  $$perform public.set_hp(c.id, public.current_hp(c.id));$$,
  $$perform public.set_hp(c.id, public.current_hp(c.id));
  old_hp := public.current_hp(c.id);
  old_max := greatest(1, (select max_hp from public.char_stats(c.id)));   /* v02222: the share is kept below */$$);
select pg_temp.patch('public.choose_race(text)'::regprocedure,
  $$update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;$$,
  $$update public.characters
     set hp = least((select max_hp from public.char_stats(c.id)),
                    greatest(case when old_hp > 0 then 1 else 0 end,
                             round(old_hp::numeric * (select max_hp from public.char_stats(c.id)) / old_max)))::int,
         hp_updated_at = now()
   where id = c.id;   /* v02222: same share of the new maximum */$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Gentler first fights
-- ---------------------------------------------------------------------------------------------------------------
update public.monster_variants set min_level = 3 where id in ('uncommon', 'large') and min_level < 3;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Ukrainian
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('Thornvale v{0}', 'Thornvale v{0}', 'Thornvale v{0}'),
  ('One button to close What''s new', 'Одна кнопка, щоб закрити «Що нового»', 'One button to close What''s new'),
  ('The What''s new window has no ✕ any more. Close it with Skip all (or Close when there is only one note) at the top, Onward at the bottom, or a tap outside the window.',
   'У вікні «Що нового» більше немає ✕. Закрий його кнопкою «Пропустити все» (або «Закрити», коли запис лише один) угорі, «Далі» внизу чи дотиком поза вікном.',
   'The What''s new window has no ✕ any more. Close it with Skip all (or Close when there is only one note) at the top, Onward at the bottom, or a tap outside the window.'),
  ('No items, only gold.', 'Речей немає, лише золото.', 'No items, only gold.'),
  ('Fixes from a full test pass', 'Виправлення після повної перевірки гри', 'Fixes from a full test pass'),
  ('On phones, walking up to a building in a city now opens its panel at full height, so the counter is not hidden under the map. Tap ▾ to see the map again.',
   'На телефоні, коли ти підходиш до будівлі в місті, її панель тепер відкривається на весь екран, і прилавок не ховається під мапою. Торкнися ▾, щоб знову побачити мапу.',
   'On phones, walking up to a building in a city now opens its panel at full height, so the counter is not hidden under the map. Tap ▾ to see the map again.'),
  ('A new hero whose race adds health now starts the story at full health instead of a little hurt.',
   'Новий герой, чия раса додає здоров''я, тепер починає історію з повним здоров''ям, а не трохи пораненим.',
   'A new hero whose race adds health now starts the story at full health instead of a little hurt.'),
  ('In a trade, the other side''s list says "No items, only gold." when they offer gold alone.',
   'Під час обміну список іншої сторони каже «Речей немає, лише золото.», коли вона пропонує тільки золото.',
   'In a trade, the other side''s list says "No items, only gold." when they offer gold alone.'),
  ('Uncommon and Large monsters now appear from level 3, so the first fights on Hearthmoor Isle are against plain monsters.', 'Незвичайні й великі монстри тепер з''являються з 3-го рівня, тож перші бої на острові Гартмур ідуть проти звичайних монстрів.', 'Uncommon and Large monsters now appear from level 3, so the first fights on Hearthmoor Isle are against plain monsters.'),
  ('Admin panel: setting a hero''s side works again.', 'Панель адміна: зміна сторони героя знову працює.', 'Admin panel: setting a hero''s side works again.'),
  ('The new texts are in Ukrainian too, as are the notes of v0.22.21.', 'Нові тексти теж українською, як і нотатки v0.22.21.', 'The new texts are in Ukrainian too, as are the notes of v0.22.21.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.22 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
