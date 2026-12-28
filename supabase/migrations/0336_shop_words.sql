-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0336) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (110)
with t(k, uk, src) as (values
  ('Swap the first ring', 'Замінити перший перстень', 'Swap the first ring'),
  ('Swap the second ring', 'Замінити другий перстень', 'Swap the second ring'),
  ('Put on the free finger', 'Вдягнути на вільний палець', 'Put on the free finger'),
  ('Takes off {0} too.', 'Знімає також {0}.', 'Takes off {0} too.'),
  ('You cannot wear this yet. It needs {0}.', 'Поки не можна вдягнути. Потрібно: {0}.', 'You cannot wear this yet. It needs {0}.'),
  ('level {0}', '{0} рівень', 'level {0}'),
  ('everything it gives is a gain.', 'усе, що вона дає, це виграш.', 'everything it gives is a gain.'),
  ('Instead of {0}', 'Замість: {0}', 'Instead of {0}'),
  ('It takes both hands: instead of {0} and {1}, added together.', 'Займає обидві руки: замість «{0}» і «{1}» разом.', 'It takes both hands: instead of {0} and {1}, added together.'),
  ('Put it on the free place instead', 'Краще вдягнути на вільне місце', 'Put it on the free place instead'),
  ('Your second ring finger is free', 'Другий палець для персня вільний', 'Your second ring finger is free'),
  ('Your ring fingers are free', 'Пальці для перснів вільні', 'Your ring fingers are free'),
  ('Your main hand is free', 'Основна рука вільна', 'Your main hand is free'),
  ('Your off hand is free', 'Друга рука вільна', 'Your off hand is free'),
  ('You wear nothing there', 'Там нічого не вдягнуто', 'You wear nothing there'),
  ('Bought {0} × {1}.', 'Куплено {0} × {1}.', 'Bought {0} × {1}.'),
  ('Against your {0} and {1} together', 'Проти твоїх «{0}» і «{1}» разом', 'Against your {0} and {1} together'),
  ('Against your {0}', 'Проти твого «{0}»', 'Against your {0}'),
  ('The same numbers as yours', 'Ті самі числа, що й у твоєї речі', 'The same numbers as yours'),
  ('Better than what you wear', 'Краще за те, що на тобі', 'Better than what you wear'),
  ('Green and red numbers say what changes when you put a piece on instead of what you wear now. A two-handed weapon counts against both hands, and a free finger or hand is always a gain.', 'Зелені й червоні числа показують, що зміниться, якщо вдягнути річ замість того, що на тобі зараз. Дворучна зброя рахується проти обох рук, а вільний палець чи рука це завжди виграш.', 'Green and red numbers say what changes when you put a piece on instead of what you wear now. A two-handed weapon counts against both hands, and a free finger or hand is always a gain.'),
  ('{0} has nothing here between level {1} and {2}.', '{0}: тут нічого немає між {1} і {2} рівнем.', '{0} has nothing here between level {1} and {2}.'),
  ('{0} has nothing of this kind.', '{0}: нічого такого немає.', '{0} has nothing of this kind.'),
  ('Your bag is full: sell or put something away first.', 'Сумка повна: спершу щось продай або відклади.', 'Your bag is full: sell or put something away first.'),
  ('Buy 5 for {0} gold', 'Купити 5 за {0} золота', 'Buy 5 for {0} gold'),
  ('Not enough gold for {0}.', 'Золота не вистачає на {0}.', 'Not enough gold for {0}.'),
  ('Your Resource Bag is full: sell or store some materials first.', 'Сумка ресурсів повна: спершу продай або склади частину матеріалів.', 'Your Resource Bag is full: sell or store some materials first.'),
  ('He buys items, materials and spare consumables.', 'Він скуповує речі, матеріали й зайві витратні матеріали.', 'He buys items, materials and spare consumables.'),
  ('Tick what you want to sell and press the button at the bottom once: it always asks first. Tap a name to see everything about the thing.', 'Познач, що хочеш продати, і натисни кнопку внизу: вона завжди спершу перепитує. Торкнися назви, щоб побачити все про річ.', 'Tick what you want to sell and press the button at the bottom once: it always asks first. Tap a name to see everything about the thing.'),
  ('Locked items are never sold: lock what you want to keep in your bag. Other heroes often pay more at the auction house.', 'Заблоковані речі ніколи не продаються: заблокуй у сумці те, що хочеш лишити. Інші герої на аукціоні часто платять більше.', 'Locked items are never sold: lock what you want to keep in your bag. Other heroes often pay more at the auction house.'),
  ('Pick many at once', 'Позначити багато одразу', 'Pick many at once'),
  ('Tick all:', 'Позначити:', 'Tick all:'),
  ('Up to uncommon, and 5 levels or more below yours', 'До незвичайних, і на 5 рівнів або більше нижче за твій', 'Up to uncommon, and 5 levels or more below yours'),
  ('Nothing in your bag matches.', 'У сумці немає нічого такого.', 'Nothing in your bag matches.'),
  ('Thing', 'Річ', 'Thing'),
  ('He pays', 'Він платить', 'He pays'),
  ('The dearest first', 'Спершу найдорожче', 'The dearest first'),
  ('The cheapest first', 'Спершу найдешевше', 'The cheapest first'),
  ('He pays: the dearest first. Turn around', 'Він платить: спершу найдорожче. Перевернути', 'He pays: the dearest first. Turn around'),
  ('He pays: the cheapest first. Turn around', 'Він платить: спершу найдешевше. Перевернути', 'He pays: the cheapest first. Turn around'),
  ('{0} is locked', '{0}: заблоковано', '{0} is locked'),
  ('Locked: it is never sold', 'Заблоковано: ніколи не продається', 'Locked: it is never sold'),
  ('Sell {0}', 'Продати: {0}', 'Sell {0}'),
  ('{0}, worth {1} gold', '{0}, на {1} золота', '{0}, worth {1} gold'),
  ('No material matches.', 'Такого матеріалу немає.', 'No material matches.'),
  ('All shown: {0} gold', 'Усе показане: {0} золота', 'All shown: {0} gold'),
  ('Consumables from your pouch', 'Витратні матеріали з торбинки', 'Consumables from your pouch'),
  ('{0}, he pays a quarter of the Apothecary price', '{0}, він дає чверть ціни Аптекаря', '{0}, he pays a quarter of the Apothecary price'),
  ('{0} picked', 'Позначено: {0}', '{0} picked'),
  ('Tick what you want to sell. Locked items are never sold.', 'Познач, що хочеш продати. Заблоковані речі ніколи не продаються.', 'Tick what you want to sell. Locked items are never sold.'),
  ('Medicine, potions and other consumables you carry. They take no bag space.', 'Ліки, зілля та інші витратні матеріали, які ти носиш. Вони не займають місця в сумці.', 'Medicine, potions and other consumables you carry. They take no bag space.'),
  ('Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds. In a fight, the Items panel (key I) uses anything here; B and M use the two belt places, and auto-combat uses them too.', 'Поза боєм «Використати» бере ліки, цілющі зілля й зілля мани просто звідси, одне на 20 секунд. У бою панель предметів (клавіша I) використовує будь-що звідси, а B і M беруть з двох місць на поясі; автобій теж ними користується.', 'Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds. In a fight, the Items panel (key I) uses anything here; B and M use the two belt places, and auto-combat uses them too.'),
  ('Your belt decides how many of each you can take into a fight. What is over that stays with you, but you cannot get more of that kind until you are under.', 'Пояс вирішує, скільки кожного виду можна взяти в бій. Зайве лишається в тебе, але нового такого не візьмеш, доки не стане менше.', 'Your belt decides how many of each you can take into a fight. What is over that stays with you, but you cannot get more of that kind until you are under.'),
  ('/ {0} HP', '/ {0} ОЗ', '/ {0} HP'),
  ('/ {0} mana', '/ {0} мани', '/ {0} mana'),
  ('Medicine on the belt', 'Ліки на поясі', 'Medicine on the belt'),
  ('Mana on the belt', 'Мана на поясі', 'Mana on the belt'),
  ('Belt: {0}', 'Пояс: {0}', 'Belt: {0}'),
  ('{0} per fight of each kind, {1} of each carried', '{0} кожного виду на бій, можна носити {1} кожного', '{0} per fight of each kind, {1} of each carried'),
  ('You carry only {0} of them into a fight.', 'У бій можна взяти лише {0}.', 'You carry only {0} of them into a fight.'),
  ('In a fight: Items (I)', 'У бою: Предмети (I)', 'In a fight: Items (I)'),
  ('Take it off the belt', 'Зняти з пояса', 'Take it off the belt'),
  ('Put it on the belt', 'Покласти на пояс', 'Put it on the belt'),
  ('Take {0} off the belt', 'Зняти з пояса: {0}', 'Take {0} off the belt'),
  ('Put {0} on the belt', 'Покласти на пояс: {0}', 'Put {0} on the belt'),
  ('✓ Belt', '✓ Пояс', '✓ Belt'),
  ('Skills that work here too', 'Уміння, що працюють і тут', 'Skills that work here too'),
  ('ready in {0} s', 'готове за {0} с', 'ready in {0} s'),
  ('needs {0} mana', 'потрібно {0} мани', 'needs {0} mana'),
  ('Cook and eat', 'Готувати й їсти', 'Cook and eat'),
  ('{0} things in all', 'Усього речей: {0}', '{0} things in all'),
  ('Trade with {0}', 'Обмін: {0}', 'Trade with {0}'),
  ('Put in items, materials, dishes and gold, then press Accept. You trade when both of you have accepted the same offer: any change takes both acceptances back.', 'Клади речі, матеріали, страви й золото, а тоді натисни «Прийняти». Обмін відбувається, коли обоє прийняли ту саму пропозицію: будь-яка зміна знімає обидві згоди.', 'Put in items, materials, dishes and gold, then press Accept. You trade when both of you have accepted the same offer: any change takes both acceptances back.'),
  ('When their offer changes, Accept rests for two seconds, so that you can look first. ✕ only hides the window: the trade stays open until one of you cancels it or nothing changes for a while.', 'Коли їхня пропозиція змінюється, «Прийняти» чекає дві секунди, щоб ти встиг глянути. ✕ лише ховає вікно: обмін лишається відкритим, доки хтось його не скасує або доки довго нічого не змінюється.', 'When their offer changes, Accept rests for two seconds, so that you can look first. ✕ only hides the window: the trade stays open until one of you cancels it or nothing changes for a while.'),
  ('Waiting for {0} to say yes.', 'Чекаємо, доки {0} погодиться.', 'Waiting for {0} to say yes.'),
  ('They see your request as a card on their screen, and under "Here now".', 'Твій запит видно карткою на їхньому екрані та в «Зараз тут».', 'They see your request as a card on their screen, and under "Here now".'),
  ('put in {0}', 'додано {0}', 'put in {0}'),
  ('took back {0}', 'забрано {0}', 'took back {0}'),
  ('gold up from {0} to {1}', 'золота більше: було {0}, тепер {1}', 'gold up from {0} to {1}'),
  ('gold down from {0} to {1}', 'золота менше: було {0}, тепер {1}', 'gold down from {0} to {1}'),
  ('{0}: {1} instead of {2}', '{0}: {1} замість {2}', '{0}: {1} instead of {2}'),
  ('put in {0} × {1}', 'додано {0} × {1}', 'put in {0} × {1}'),
  ('took back {0} × {1}', 'забрано {0} × {1}', 'took back {0} × {1}'),
  ('{0} changed the offer after you accepted.', '{0} змінює пропозицію вже після твоєї згоди.', '{0} changed the offer after you accepted.'),
  ('{0} changed the offer after you accepted:', '{0} змінює пропозицію вже після твоєї згоди:', '{0} changed the offer after you accepted:'),
  ('{0} changed the offer:', '{0} змінює пропозицію:', '{0} changed the offer:'),
  ('You changed your side: send it first.', 'Твій бік змінено: спершу надішли його.', 'You changed your side: send it first.'),
  ('You have accepted. Now {0} has to accept.', 'Ти погоджуєшся. Тепер має погодитися {0}.', 'You have accepted. Now {0} has to accept.'),
  ('{0} has accepted. When you accept too, you trade.', '{0} погоджується. Коли погодишся й ти, обмін відбудеться.', '{0} has accepted. When you accept too, you trade.'),
  ('{0} changed the offer: see above.', '{0} змінює пропозицію: глянь угорі.', '{0} changed the offer: see above.'),
  ('Nothing is in the trade yet.', 'В обміні ще нічого немає.', 'Nothing is in the trade yet.'),
  ('Their offer has just changed: look at it first.', 'Їхня пропозиція щойно змінилася: спершу глянь.', 'Their offer has just changed: look at it first.'),
  ('Nobody has accepted yet.', 'Ще ніхто не погодився.', 'Nobody has accepted yet.'),
  ('Add from your bag', 'Додати із сумки', 'Add from your bag'),
  ('{0} of 12', '{0} з 12', '{0} of 12'),
  ('Add materials and dishes', 'Додати матеріали та страви', 'Add materials and dishes'),
  ('{0} of 12 kinds', '{0} з 12 видів', '{0} of 12 kinds'),
  ('Nothing in your bag can be traded.', 'У сумці немає нічого для обміну.', 'Nothing in your bag can be traded.'),
  ('{0} accepted', '{0}: згода', '{0} accepted'),
  ('not accepted yet', 'ще без згоди', 'not accepted yet'),
  ('Take {0} back', 'Забрати: {0}', 'Take {0} back'),
  ('Nothing yet. Pick below what you give.', 'Поки нічого. Обери нижче, що віддаєш.', 'Nothing yet. Pick below what you give.'),
  ('You get', 'Ти отримуєш', 'You get'),
  ('Compare', 'Порівняти', 'Compare'),
  ('{0} has put nothing in yet.', '{0} поки нічого не кладе.', '{0} has put nothing in yet.'),
  ('The Junk Dealer would pay {0} gold for your items and {1} for theirs.', 'Лахмітник дав би {0} золота за твої речі й {1} за їхні.', 'The Junk Dealer would pay {0} gold for your items and {1} for theirs.'),
  ('Accepted', 'Прийнято', 'Accepted'),
  ('Closes in {0}:{1} if nothing changes.', 'Закриється за {0}:{1}, якщо нічого не зміниться.', 'Closes in {0}:{1} if nothing changes.'),
  ('Cancel the trade', 'Скасувати обмін', 'Cancel the trade'),
  ('Take the request back', 'Відкликати запит', 'Take the request back')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0336 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
