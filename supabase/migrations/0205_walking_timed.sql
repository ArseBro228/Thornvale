-- v0.27.3: Walking, timed (full test pass of v0.27.1, Dec 16). Re-runnable. Needs 0204.
--
-- * The game reads the turn clock (turn_min, turn_max, auto_turn) from combat_tune, but players had no SELECT on
--   the table (the policy "content is public" was there, the grant was not), so every login logged
--   "permission denied for table combat_tune" (137 in 24 h) and the client fell back to its built-in numbers.
-- * Ukrainian for the new interface lines and the patch notes.

grant select on public.combat_tune to anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0205/gen.mjs) ----
-- Interface, patch notes and journal lines (10)
with t(k, uk, src) as (values
  ('Your walk, stop by stop · {0} in all', 'Твій маршрут, зупинка за зупинкою · усього {0}', 'Your walk, stop by stop · {0} in all'),
  ('Walking to {0}', 'Йдеш до: {0}', 'Walking to {0}'),
  ('next stop {0} in {1} · {2} {3} left', 'наступна зупинка {0} через {1} · лишилось {2} {3}', 'next stop {0} in {1} · {2} {3} left'),
  ('A part of the screen', 'Частина екрана', 'A part of the screen'),
  ('Walking, timed', 'Час у дорозі пішки', 'Walking, timed'),
  ('Walking inside a land over several stops: the status line now shows the time to your last stop ("6m 24s in all") with one progress fill for the whole walk, and the next stop with its own time under it. The walk window lists every stop with its time.', 'Прогулянка землею через кілька зупинок: рядок стану тепер показує час до останньої зупинки («усього 6 хв 24 с») з однією смугою поступу на весь шлях, а під нею наступну зупинку з її власним часом. Вікно маршруту показує кожну зупинку з її часом.', 'Walking inside a land over several stops: the status line now shows the time to your last stop ("6m 24s in all") with one progress fill for the whole walk, and the next stop with its own time under it. The walk window lists every stop with its time.'),
  ('Fixed English words left in Ukrainian lines, such as "Walking" on the status line, "Auto-gathering", "Someone calls for help" and "The defenders hold".', 'Виправлено англійські слова, що лишалися в українських рядках, як-от «Walking» у рядку стану, «Auto-gathering», «Someone calls for help» і «The defenders hold».', 'Fixed English words left in Ukrainian lines, such as "Walking" on the status line, "Auto-gathering", "Someone calls for help" and "The defenders hold".'),
  ('The trade post says how many goods you bought or sold ("You buy 10 × Pottery Crates for 90 gold").', 'Торговий пост каже, скільки товару ти купуєш чи продаєш («Ти купуєш 10 × Ящики з глиняним посудом за 90 золота»).', 'The trade post says how many goods you bought or sold ("You buy 10 × Pottery Crates for 90 gold").'),
  ('The turn clock settings could not be read by the game and fell back to built-in numbers on every login (the numbers were the same, so fights were not affected). Fixed.', 'Гра не могла прочитати налаштування годинника ходів і щоразу під час входу брала вбудовані числа (вони були такі самі, тож на бої це не впливало). Виправлено.', 'The turn clock settings could not be read by the game and fell back to built-in numbers on every login (the numbers were the same, so fights were not affected). Fixed.'),
  ('The Adventure tab redraws its timers once a second instead of four times, which is lighter on phones.', 'Вкладка «Пригода» оновлює свої таймери раз на секунду замість чотирьох, і телефонам так легше.', 'The Adventure tab redraws its timers once a second instead of four times, which is lighter on phones.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
