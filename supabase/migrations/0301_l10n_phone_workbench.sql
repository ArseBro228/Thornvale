-- v0.39.3: the workbenches on phones (client only). This file holds nothing but the Ukrainian texts of that update.
-- Safe to run again.

-- ---- Ukrainian (written by scripts/l10n0301/gen.mjs) ----
-- Interface, patch notes and journal lines (23)
with t(k, uk, src) as (values
  ('not enough', 'бракує', 'not enough'),
  ('Still missing: {0}', 'Ще бракує: {0}', 'Still missing: {0}'),
  ('All details ›', 'Усі подробиці ›', 'All details ›'),
  ('The higher you aim, the more pieces fail and the more each one takes. A piece that comes out can still be rarer than the aim.', 'Що вище ви цілитеся, то більше речей не вдається і то більше матеріалів іде на кожну. Річ, яка вдалася, може вийти й рідкіснішою за ціль.', 'The higher you aim, the more pieces fail and the more each one takes. A piece that comes out can still be rarer than the aim.'),
  ('As it comes', 'Як вийде', 'As it comes'),
  ('{0} comes out', 'вдається {0}', '{0} comes out'),
  ('Piece', 'Річ', 'Piece'),
  ('{0} in the bag', 'у сумці {0}', '{0} in the bag'),
  ('What do you reforge?', 'Що перековуєте?', 'What do you reforge?'),
  ('Not enough material or skill yet', 'Поки бракує матеріалу або вміння', 'Not enough material or skill yet'),
  ('new', 'нове', 'new'),
  ('Open the line above and pick what goes in.', 'Відкрийте рядок вище й оберіть, що вставити.', 'Open the line above and pick what goes in.'),
  ('Open a line above and pick what goes in.', 'Відкрийте рядок вище й оберіть, що вставити.', 'Open a line above and pick what goes in.'),
  ('Workbench', 'Верстат', 'Workbench'),
  ('<strong>Phones:</strong> everything works on a phone. Area panels are sheets you drag up and down, the skill tree has a bar under it for the node you picked, and the fight window fills the screen. A workbench fills it too: one line for every choice, and the button to make the piece stays at the bottom.', '<strong>Телефони:</strong> на телефоні працює все. Панелі місцевостей можна тягнути вгору й униз, під деревом навичок є смуга для вибраного вузла, а вікно бою займає весь екран. Верстат теж займає весь екран: по рядку на кожен вибір, а кнопка, що виготовляє річ, завжди внизу.', '<strong>Phones:</strong> everything works on a phone. Area panels are sheets you drag up and down, the skill tree has a bar under it for the node you picked, and the fight window fills the screen. A workbench fills it too: one line for every choice, and the button to make the piece stays at the bottom.'),
  ('Room at the Bench', 'Місце за верстатом', 'Room at the Bench'),
  ('The workshops are made anew for phones. A bench has the whole screen, and a piece fits on it: the drawing on top, one line for every choice, and the Craft button always under your thumb. Until today making one sword took twelve screens of scrolling.', 'Майстерні на телефоні зроблено наново. Верстат займає весь екран, і річ на ньому вміщується: угорі малюнок, далі по рядку на кожен вибір, а кнопка виготовлення завжди під великим пальцем. Досі, щоб зробити один меч, доводилося гортати дванадцять екранів.', 'The workshops are made anew for phones. A bench has the whole screen, and a piece fits on it: the drawing on top, one line for every choice, and the Craft button always under your thumb. Until today making one sword took twelve screens of scrolling.'),
  ('Tap a line (what you make, shape, body, temper, heart, rarity) and only its list opens. The piece and its numbers stay in sight and change with every tap. What you can use now comes first, the rest stands below it.', 'Торкніться рядка (що робите, форма, тіло, гарт, серце, рідкість), і відкриється лише його список. Річ та її числа лишаються перед очима й змінюються від кожного дотику. Спершу йде те, що можна взяти зараз, решта стоїть нижче.', 'Tap a line (what you make, shape, body, temper, heart, rarity) and only its list opens. The piece and its numbers stay in sight and change with every tap. What you can use now comes first, the rest stands below it.'),
  ('If something is missing, the bench says what and how much, right above the button.', 'Якщо чогось бракує, верстат каже, чого саме і скільки, просто над кнопкою.', 'If something is missing, the bench says what and how much, right above the button.'),
  ('The alchemy bench, tempering, reforging, enchanting and runes work the same way on a phone.', 'Алхімічний стіл, гартування, перековування, зачарування й руни на телефоні працюють так само.', 'The alchemy bench, tempering, reforging, enchanting and runes work the same way on a phone.'),
  ('Materials are a tidy list: pick a type, show only what you can make, and tap a line to make it.', 'Матеріали тепер охайний список: оберіть вид, лишіть тільки те, що можете зробити, і торкніться рядка, щоб виготовити.', 'Materials are a tidy list: pick a type, show only what you can make, and tap a line to make it.'),
  ('The orders of the town wait folded under the bench, so the bench comes first. The Back button closes one window at a time.', 'Замовлення міста чекають згорнутими під верстатом, тож верстат тепер перший. Кнопка «Назад» закриває вікна по одному.', 'The orders of the town wait folded under the bench, so the bench comes first. The Back button closes one window at a time.'),
  ('On a computer the workshops stay as they were.', 'На комп''ютері майстерні лишилися такими, як були.', 'On a computer the workshops stay as they were.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
