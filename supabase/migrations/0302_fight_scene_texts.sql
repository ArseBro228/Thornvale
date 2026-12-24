-- v0.39.4: the scene of a fight, the row of skills, the sorted ingredients. All of it lives in the client:
-- this migration only brings the Ukrainian texts. Safe to run again.

-- ---- Ukrainian (written by scripts/l10n0302/gen.mjs) ----
-- Interface, patch notes and journal lines (33)
with t(k, uk, src) as (values
  ('{0} against {1}', '{0} проти {1}', '{0} against {1}'),
  ('{0} against {1}, {2} apart', '{0} проти {1}, відстань у кроках: {2}', '{0} against {1}, {2} apart'),
  ('What it could do', 'Що воно вміло', 'What it could do'),
  ('What each of your skills does (key S). Opening the list does not use your turn.', 'Що робить кожне з ваших умінь (клавіша S). Відкрити список можна, не витрачаючи ходу.', 'What each of your skills does (key S). Opening the list does not use your turn.'),
  ('{0}: turn on it', '{0}: узяти за ціль', '{0}: turn on it'),
  ('Attack closes {0}', '«Атака» наблизить на {0}', 'Attack closes {0}'),
  ('it cannot reach you', 'воно вас не дістає', 'it cannot reach you'),
  ('it takes the other soul', 'це може лише інша душа', 'it takes the other soul'),
  ('Bar {0} of {1}', 'Смуга {0} з {1}', 'Bar {0} of {1}'),
  ('Attacks this turn: {0} of {1} left. Attack speed {2}', 'Атак у цьому ході лишилося: {0} з {1}. Швидкість атаки {2}', 'Attacks this turn: {0} of {1} left. Attack speed {2}'),
  ('Attacks', 'Атаки', 'Attacks'),
  ('Meat', 'М''ясо', 'Meat'),
  ('Fish', 'Риба', 'Fish'),
  ('Vegetables', 'Овочі', 'Vegetables'),
  ('Fruit and nuts', 'Фрукти й горіхи', 'Fruit and nuts'),
  ('Grain, milk, eggs', 'Зерно, молоко, яйця', 'Grain, milk, eggs'),
  ('Salt and spice', 'Сіль і прянощі', 'Salt and spice'),
  ('Kinds of ingredients', 'Види інгредієнтів', 'Kinds of ingredients'),
  ('{0} apart · reach {1} and {2}', 'Відстань: {0} · досяжність {1} і {2}', '{0} apart · reach {1} and {2}'),
  ('out of your reach', 'вам не дістати', 'out of your reach'),
  ('Your skills', 'Ваші вміння', 'Your skills'),
  ('Your skills stand as one row of pictures above Attack: tap one to use it (keys 1 to 0). The small number is its mana, a big one the turns until it is ready, and a glow with 🔗 or 💥 means it would close a combo or meet the monster''s move now. On a phone the row slides sideways.', 'Ваші вміння стоять рядком картинок над «Атакою»: торкніться, щоб застосувати (клавіші від 1 до 0). Мале число — це мана, велике — скільки ходів до готовності, а сяйво з 🔗 чи 💥 означає, що вміння зараз завершить комбо або перехопить прийом монстра. На телефоні рядок гортається вбік.', 'Your skills stand as one row of pictures above Attack: tap one to use it (keys 1 to 0). The small number is its mana, a big one the turns until it is ready, and a glow with 🔗 or 💥 means it would close a combo or meet the monster''s move now. On a phone the row slides sideways.'),
  ('Buttons with a dashed outline and a <strong>▾</strong> (Skills, Items) only open a list: they never use your turn. <strong>Skills ▾</strong> tells what each of them does. The list <strong>stays open</strong> between turns, and between fights, until you close it (key S).', 'Кнопки з пунктирною рамкою і <strong>▾</strong> (Уміння, Предмети) лише відкривають список і ніколи не витрачають ходу. <strong>Уміння ▾</strong> розповідає, що робить кожне з них. Список <strong>лишається відкритим</strong> між ходами й між боями, доки ви його не закриєте (клавіша S).', 'Buttons with a dashed outline and a <strong>▾</strong> (Skills, Items) only open a list: they never use your turn. <strong>Skills ▾</strong> tells what each of them does. The list <strong>stays open</strong> between turns, and between fights, until you close it (key S).'),
  ('<strong>Intent.</strong> The words above a monster''s head say what it will do this turn: <em>Attack</em>, or the name of its special move. Most monsters use a move every 2nd turn.', '<strong>Намір.</strong> Слова над головою монстра кажуть, що він зробить цього ходу: <em>Атака</em> або назва особливого прийому. Більшість монстрів застосовує прийом кожного 2-го ходу.', '<strong>Intent.</strong> The words above a monster''s head say what it will do this turn: <em>Attack</em>, or the name of its special move. Most monsters use a move every 2nd turn.'),
  ('<strong>The scene.</strong> You and the monster stand as far apart as the steps between you. Golden marks on the ground are within your reach, red ones within its reach. The monsters at your flank stand behind it: tap one to turn on it.', '<strong>Сцена.</strong> Ви й монстр стоїте так далеко одне від одного, скільки кроків між вами. До золотих позначок на землі дістаєте ви, до червоних дістає він. Монстри з флангу стоять позаду нього: торкніться когось із них, щоб узяти за ціль.', '<strong>The scene.</strong> You and the monster stand as far apart as the steps between you. Golden marks on the ground are within your reach, red ones within its reach. The monsters at your flank stand behind it: tap one to turn on it.'),
  ('Face to Face', 'Віч-на-віч', 'Face to Face'),
  ('A fight is a scene now. Behind you is the painting of the land, on the left stands your hero in the gear you really wear, on the right the monster, as near or as far as the steps between you. Blows shake whoever takes them, numbers fly up, critical hits are golden, and the words above the monster say what it is about to do.', 'Бій тепер — це сцена. Позаду картина краю, ліворуч ваш герой у спорядженні, яке на ньому справді є, праворуч монстр: так близько чи далеко, скільки кроків між вами. Від ударів здригається той, хто їх дістав, злітають числа, критичні удари золоті, а слова над монстром кажуть, що він зараз зробить.', 'A fight is a scene now. Behind you is the painting of the land, on the left stands your hero in the gear you really wear, on the right the monster, as near or as far as the steps between you. Blows shake whoever takes them, numbers fly up, critical hits are golden, and the words above the monster say what it is about to do.'),
  ('The monsters at your flank stand in the scene too, each with its health: tap one to turn on it. In a party your friends stand beside you in their own gear.', 'Монстри з флангу теж стоять на сцені, кожен зі своїм здоров''ям: торкніться, щоб узяти за ціль. У загоні поруч із вами стоять друзі у власному спорядженні.', 'The monsters at your flank stand in the scene too, each with its health: tap one to turn on it. In a party your friends stand beside you in their own gear.'),
  ('Your skills are one tap away: a row of pictures above Attack, with their mana, the turns until they are ready, and a glow when one would close a combo or meet the monster''s move. Skills ▾ still tells what each of them does.', 'До вмінь тепер один дотик: рядок картинок над «Атакою» показує ману, ходи до готовності й сяє, коли вміння завершить комбо або перехопить прийом монстра. «Уміння ▾» так само розповідає, що робить кожне з них.', 'Your skills are one tap away: a row of pictures above Attack, with their mana, the turns until they are ready, and a glow when one would close a combo or meet the monster''s move. Skills ▾ still tells what each of them does.'),
  ('On a phone the skills, Attack and Defend are always in sight, whatever stands above them.', 'На телефоні вміння, «Атака» і «Захист» завжди на видноті, хоч би що стояло вище.', 'On a phone the skills, Attack and Defend are always in sight, whatever stands above them.'),
  ('Duels have the same scene: both heroes stand in the ring in their full gear.', 'У дуелях та сама сцена: обидва герої стоять на арені в повному спорядженні.', 'Duels have the same scene: both heroes stand in the ring in their full gear.'),
  ('Cooking: your ingredients have pictures and are sorted by kind, and the pot stays close to them.', 'Кулінарія: інгредієнти мають картинки й розкладені за видами, а казан завжди поруч.', 'Cooking: your ingredients have pictures and are sorted by kind, and the pot stays close to them.'),
  ('Smaller things: tidy checkboxes in Settings, no empty groups in the pouch, no doubled quotation marks in quests, and “An Ash Rider” instead of “A Ash Rider”.', 'Дрібниці: рівні прапорці в налаштуваннях, жодних порожніх груп у сумці з припасами, жодних подвійних лапок у завданнях і правильний артикль перед назвами монстрів в англійській.', 'Smaller things: tidy checkboxes in Settings, no empty groups in the pouch, no doubled quotation marks in quests, and “An Ash Rider” instead of “A Ash Rider”.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
