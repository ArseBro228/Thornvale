-- v0.26.4: a faster map (client only). This migration only adds the Ukrainian patch notes. Re-runnable.

with t(k, uk) as (values
  ('A faster map', 'Швидша мапа'),
  ('Coming back to the Adventure tab is instant: the map is now built once and kept while you look at other tabs (it was rebuilt every time, up to 2-3 seconds on a phone). It also stays where you left it, with the region and place you had open.', 'Повернення на вкладку «Пригоди» тепер миттєве: мапа будується один раз і зберігається, поки ви дивитеся інші вкладки (раніше вона щоразу будувалася наново, на телефоні до 2–3 секунд). Вона також лишається там, де ви її залишили, разом із відкритим регіоном і місцем.'),
  ('Zooming is much smoother: the terrain (trees, hills, peaks, landmarks) is drawn as ready-made pictures in the background, and only the lands near the screen are kept on the page instead of the whole world.', 'Масштабування стало значно плавнішим: місцевість (дерева, пагорби, вершини, орієнтири) малюється готовими зображеннями у фоні, а на сторінці тримаються лише землі поблизу екрана, а не весь світ.'),
  ('Scrolling to parts of the map you have not seen yet no longer stutters while the new terrain appears.', 'Прокручування до частин мапи, яких ви ще не бачили, більше не підвисає, поки з''являється нова місцевість.'),
  ('The map opens sooner after you log in: the shapes of the lands and the places of the terrain are kept on your device, and each land is only split into its areas when you come near it.', 'Після входу мапа відкривається швидше: обриси земель і розташування місцевості зберігаються на вашому пристрої, а кожна земля ділиться на ділянки лише тоді, коли ви наближаєтеся до неї.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.26.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
