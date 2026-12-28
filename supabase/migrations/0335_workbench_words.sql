-- v0.43.0: the Ukrainian of the workbenches, the recipes and the kitchen. Texts only, safe to run again.

-- ---- Ukrainian (written by npm run l10n -- 0335) ----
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

-- Interface, patch notes and journal lines (94)
with t(k, uk, src) as (values
  ('One job at a time: wait for this one, or stop it.', 'Одна робота за раз: дочекайся цієї або зупини її.', 'One job at a time: wait for this one, or stop it.'),
  ('{0} a piece', '{0} на штуку', '{0} a piece'),
  ('Making {0}', 'Робота: {0}', 'Making {0}'),
  ('Something is missing: it stands in red.', 'Чогось бракує: це написано червоним.', 'Something is missing: it stands in red.'),
  ('Pick what goes in: its price and the button will stand here.', 'Вибери, що вставити: тут з’являться ціна й кнопка.', 'Pick what goes in: its price and the button will stand here.'),
  ('Pick a temper or a heart: the price and the button will stand here.', 'Вибери гарт або серце: тут з’являться ціна й кнопка.', 'Pick a temper or a heart: the price and the button will stand here.'),
  ('· {0} / {1} XP', '· {0} / {1} досвіду', '· {0} / {1} XP'),
  ('You can make now', 'Можна зробити зараз', 'You can make now'),
  ('Something is missing', 'Чогось бракує', 'Something is missing'),
  ('Way to cook', 'Спосіб приготування', 'Way to cook'),
  ('Water here', 'Вода тут', 'Water here'),
  ('The Master Cook''s tips', 'Поради Майстра-кухаря', 'The Master Cook''s tips'),
  ('Larder', 'Комора страв', 'Larder'),
  ('Thirst', 'Спрага', 'Thirst'),
  ('Drink {0}', 'Випити: {0}', 'Drink {0}'),
  ('Five of one kind are the most a pot takes.', 'Більше п’яти однакових у казан не йде.', 'Five of one kind are the most a pot takes.'),
  ('The pot holds six different ingredients. Take one out first.', 'У казані вже шість різних інгредієнтів. Спершу вийми один.', 'The pot holds six different ingredients. Take one out first.'),
  ('A pot is on the fire. The next one can begin when it is done.', 'Казан на вогні. Наступний можна почати, коли цей буде готовий.', 'A pot is on the fire. The next one can begin when it is done.'),
  ('The pot is empty: it takes two different ingredients or more.', 'Казан порожній: потрібно щонайменше два різні інгредієнти.', 'The pot is empty: it takes two different ingredients or more.'),
  ('One more: a pot takes at least two different ingredients.', 'Ще один: у казан іде щонайменше два різні інгредієнти.', 'One more: a pot takes at least two different ingredients.'),
  ('You still lack: {0}', 'Тобі ще бракує: {0}', 'You still lack: {0}'),
  ('It takes three times as much. You still lack: {0}', 'Потрібно втричі більше. Тобі ще бракує: {0}', 'It takes three times as much. You still lack: {0}'),
  ('Three times the ingredients, served at once to everyone at your fire, or to your party in a Kitchen.', 'Утричі більше інгредієнтів, зате одразу для всіх біля твого вогню або для твого загону на Кухні.', 'Three times the ingredients, served at once to everyone at your fire, or to your party in a Kitchen.'),
  ('Put in {0}', 'Додати: {0}', 'Put in {0}'),
  ('What do you make?', 'Що робиш?', 'What do you make?'),
  ('What do you brew?', 'Що вариш?', 'What do you brew?'),
  ('What do you reforge?', 'Що перековуєш?', 'What do you reforge?'),
  ('Your workshop is not good enough for this pattern yet', 'Твоя майстерня ще не годиться для цього креслення', 'Your workshop is not good enough for this pattern yet'),
  ('To make a {0} you need {1} {2} (you have {3})', 'Щоб зробити «{0}», треба {1} {2} (у тебе {3})', 'To make a {0} you need {1} {2} (you have {3})'),
  ('To brew with {0} you need {1} {2} (you have {3})', 'Для варива з травою «{0}» треба {1} {2} (у тебе {3})', 'To brew with {0} you need {1} {2} (you have {3})'),
  ('To set {0} you need {1} {2} (you have {3})', 'Щоб вставити «{0}», треба {1} {2} (у тебе {3})', 'To set {0} you need {1} {2} (you have {3})'),
  ('To temper with {0} you need {1} {2} (you have {3})', 'Щоб загартувати річ матеріалом «{0}», треба {1} {2} (у тебе {3})', 'To temper with {0} you need {1} {2} (you have {3})'),
  ('{0} {1} for a sure hand, you have {2}. Below it most pieces fail.', '{0} {1} для певної руки, у тебе {2}. Нижче більшість речей не вдається.', '{0} {1} for a sure hand, you have {2}. Below it most pieces fail.'),
  ('you have {0}', 'у тебе {0}', 'you have {0}'),
  ('Your own workshop: +{0}. ', 'Твоя власна майстерня: +{0}. ', 'Your own workshop: +{0}. '),
  ('The higher you aim, the more pieces fail and the more each one takes. A piece that comes out can still be rarer than the aim.', 'Що вище ти цілишся, то більше речей не вдається і то більше матеріалів іде на кожну. Річ, яка вдалася, може вийти й рідкіснішою за ціль.', 'The higher you aim, the more pieces fail and the more each one takes. A piece that comes out can still be rarer than the aim.'),
  ('A finished piece can get a second stone later, or another one: open "Stone and heart" above.', 'Готовій речі можна дати другий камінь і пізніше або замінити його: відкрий «Камінь і серце» вгорі.', 'A finished piece can get a second stone later, or another one: open "Stone and heart" above.'),
  ('A finished tool can get another handle later: open "Handle and lining" above.', 'Готовому інструменту можна змінити руків’я й пізніше: відкрий «Руків’я й підкладка» вгорі.', 'A finished tool can get another handle later: open "Handle and lining" above.'),
  ('A finished piece can get a lining later, or another one: open "Handle and lining" above.', 'Готовій речі можна дати підкладку й пізніше або замінити її: відкрий «Руків’я й підкладка» вгорі.', 'A finished piece can get a lining later, or another one: open "Handle and lining" above.'),
  ('A finished piece can get a temper later, or another one: open "Temper" above.', 'Готовій речі можна дати гарт і пізніше або замінити його: відкрий «Гарт» угорі.', 'A finished piece can get a temper later, or another one: open "Temper" above.'),
  ('Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.', 'Серця: це рідкісні знахідки без рангу, і будь-яке можна вставити в будь-яку зброю, щит, частину броні чи прикрасу. Зброя із серцем інколи б’є ще раз своєю стихією й залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює твої власні удари нею. Каблучка лише посилює удари, намисто лише захищає, артефакт робить потроху те й інше.', 'Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.'),
  ('One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.', 'В одну річ іде одне серце. Готовій речі можна дати серце й пізніше або замінити його: відкрий «Камінь і серце» вгорі.', 'One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.'),
  ('One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.', 'В одну річ іде одне серце. Готовій речі можна дати серце й пізніше або замінити його: відкрий «Гарт і серце» вгорі.', 'One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.'),
  ('You can''t wear it yet: it asks for {0}.', 'Ти ще не зможеш це носити: потрібно {0}.', 'You can''t wear it yet: it asks for {0}.'),
  ('Everything that could be reforged here is worn. Take a piece off first.', 'Усе, що тут можна перекувати, зараз на тобі. Спершу зніми річ.', 'Everything that could be reforged here is worn. Take a piece off first.'),
  ('There is nothing in your bag that could be reforged here.', 'У твоїй сумці немає нічого, що можна було б тут перекувати.', 'There is nothing in your bag that could be reforged here.'),
  ('What you wear is not listed. Take a piece off to reforge it.', 'Того, що на тобі, у списку немає. Зніми річ, щоб перекувати її.', 'What you wear is not listed. Take a piece off to reforge it.'),
  ('You have no ring, necklace or artifact to set a stone or a heart into.', 'У тебе немає каблучки, намиста чи артефакту, куди можна вставити камінь або серце.', 'You have no ring, necklace or artifact to set a stone or a heart into.'),
  ('You have no tool, belt or backpack to fit out.', 'У тебе немає інструмента, пояса чи наплічника, який можна поліпшити.', 'You have no tool, belt or backpack to fit out.'),
  ('You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, and tools get a handle at the General Workshop.', 'У тебе немає нічого, що можна загартувати чи наділити серцем. Для цього годяться зброя, щити й броня. Прикраси мають власну майстерню, а інструменти отримують руків’я в Загальній майстерні.', 'You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, and tools get a handle at the General Workshop.'),
  ('Open the line above and pick what goes in.', 'Відкрий рядок вище й вибери, що вставити.', 'Open the line above and pick what goes in.'),
  ('Open a line above and pick what goes in.', 'Відкрий рядок вище й вибери, що вставити.', 'Open a line above and pick what goes in.'),
  ('{0} Tap a recipe''s name to see everything about what it makes.', '{0} Торкнися назви рецепта, щоб побачити все про те, що він дає.', '{0} Tap a recipe''s name to see everything about what it makes.'),
  ('Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.', 'Тки тканину з ганчір’я. Зливай три есенції в одну наступного рангу або розділяй одну на дві нижчого.', 'Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.'),
  ('The craftsmen of every city ask you for pieces you know how to make, and pay well above what the Junk Dealer gives. An order waits until the end of the next day. A filled one is replaced the day after.', 'Майстри кожного міста просять у тебе речі, які ти вмієш робити, і платять значно більше, ніж дає Лахмітник. Замовлення чекає до кінця наступного дня. Замість виконаного нове з’являється наступного дня.', 'The craftsmen of every city ask you for pieces you know how to make, and pay well above what the Junk Dealer gives. An order waits until the end of the next day. A filled one is replaced the day after.'),
  ('The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.', 'Речі мають бути зроблені вручну тобою або іншим гравцем. Ремесла навчає лише власна робота. Вдягнені, замкнені, покращені, зачаровані, зіпсовані речі й речі з рунами ніколи не беруть, а першою йде найпростіша.', 'The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.'),
  ('You can fill {0} orders a day in all cities together. The better they know you, the more they pay (10% with every rank) and the more they take in a day (one more with every rank). From the rank "Known" on they also ask for special work.', 'За день у всіх містах разом можна виконати стільки замовлень: {0}. Що краще тебе знають, то більше платять (на 10% з кожним званням) і то більше беруть за день (на одне з кожним званням). Від звання «Знайоме обличчя» просять і про особливу роботу.', 'You can fill {0} orders a day in all cities together. The better they know you, the more they pay (10% with every rank) and the more they take in a day (one more with every rank). From the rank "Known" on they also ask for special work.'),
  ('Fill {0} orders in any city, and they will ask you for special work too.', 'Виконай стільки замовлень у будь-яких містах: {0}, і тебе проситимуть і про особливу роботу.', 'Fill {0} orders in any city, and they will ask you for special work too.'),
  ('You pay:', 'Ти платиш:', 'You pay:'),
  ('The price is fixed when you start the work. The gold goes to {0}.', 'Ціна не змінюється, щойно робота почалася. Золото отримує {0}.', 'The price is fixed when you start the work. The gold goes to {0}.'),
  ('Here you work at another hero''s bench, with the bonuses of its grade. You bring your own materials and skill, and pay the owner''s price in place of the city''s fee.', 'Тут ти працюєш за верстатом іншого героя, з бонусами його класу. Ти приносиш власні матеріали та вміння й платиш ціну господаря замість міської плати.', 'Here you work at another hero''s bench, with the bonuses of its grade. You bring your own materials and skill, and pay the owner''s price in place of the city''s fee.'),
  ('You leave by walking away, or with the Leave button.', 'Щоб піти, просто відійди або натисни «Вийти».', 'You leave by walking away, or with the Leave button.'),
  ('No workshop in this city is open to you.', 'Жодна майстерня в цьому місті для тебе не відчинена.', 'No workshop in this city is open to you.'),
  ('Bring planks and materials and the builders put a workshop up. It costs no gold, it stays yours, and nobody asks a fee for the work in it, however much you make. The city''s own workshops stay as they are.', 'Принеси дошки й матеріали, і будівельники зведуть майстерню. Вона не коштує золота, лишається твоєю, і за роботу в ній ніхто не просить плати, хоч би скільки її було. Міські майстерні лишаються, як були.', 'Bring planks and materials and the builders put a workshop up. It costs no gold, it stays yours, and nobody asks a fee for the work in it, however much you make. The city''s own workshops stay as they are.'),
  ('Materials are taken from your Resource Bag first, then from the chest of your house in this city.', 'Матеріали беруться спершу з твоєї Сумки ресурсів, потім зі скрині твого дому в цьому місті.', 'Materials are taken from your Resource Bag first, then from the chest of your house in this city.'),
  ('“Bring me boards and I give you walls. The plot costs nothing, the city has plenty.”', '«Принеси мені дошки, а я дам тобі стіни. Ділянка задарма, у міста їх вистачає».', '“Bring me boards and I give you walls. The plot costs nothing, the city has plenty.”'),
  ('Guests bring their own materials and work with the bonuses of your workshop. Their gold goes into your till here, and you can work at the same time.', 'Гості приносять власні матеріали й працюють із бонусами твоєї майстерні. Їхнє золото йде до твоєї каси тут, і ти можеш працювати в той самий час.', 'Guests bring their own materials and work with the bonuses of your workshop. Their gold goes into your till here, and you can work at the same time.'),
  ('Your workshops in other cities', 'Твої майстерні в інших містах', 'Your workshops in other cities'),
  ('Your workshops', 'Твої майстерні', 'Your workshops'),
  ('Your ingredients', 'Твої інгредієнти', 'Your ingredients'),
  ('No ingredients in your Resource Bag. Fish, hunt beasts, gather, or visit the Grocer.', 'У Сумці ресурсів немає інгредієнтів. Рибаль, полюй на звірів, збирай або завітай до Бакалійника.', 'No ingredients in your Resource Bag. Fish, hunt beasts, gather, or visit the Grocer.'),
  ('A campfire cooks anything a Kitchen does, wherever you are.', 'Багаття готує все те саме, що й Кухня, у будь-якому місці.', 'A campfire cooks anything a Kitchen does, wherever you are.'),
  ('Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}. Meals help in fights; drinks help gathering, crafting and travel. Your skill, a Chef''s pot and a city Kitchen make better dishes: Good, Fine, even Masterwork (up to ×1.5 strength).', 'Поклади в казан від 2 до 6 різних інгредієнтів (до 5 кожного), вибери спосіб і подивися, що вийде, ще до готування. Списку рецептів немає: той самий казан завжди дає ту саму страву, а перший, хто його зварить, відкриває її. Кулінарія {0}. Страви допомагають у бою, напої у збиранні, ремеслі й мандрах. Твоє вміння, кухарський казан і міська Кухня дають кращі страви: Добрі, Чудові, навіть Шедеври (до ×1,5 сили).', 'Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}. Meals help in fights; drinks help gathering, crafting and travel. Your skill, a Chef''s pot and a city Kitchen make better dishes: Good, Fine, even Masterwork (up to ×1.5 strength).'),
  ('Empty. Tap the ingredients to add them.', 'Порожньо. Торкнися інгредієнтів, щоб додати їх.', 'Empty. Tap the ingredients to add them.'),
  ('Nobody has cooked this pot yet. Cook it to learn the rest, name it after yourself and learn five times as much from the first pot.', 'Цей казан ще ніхто не варив. Звари його, щоб дізнатися решту, назвати страву своїм іменем і навчитися з першого казана вп’ятеро більше.', 'Nobody has cooked this pot yet. Cook it to learn the rest, name it after yourself and learn five times as much from the first pot.'),
  ('in your Larder', 'у твоїй Коморі страв', 'in your Larder'),
  ('· bonus of your own Kitchen', '· бонус твоєї власної Кухні', '· bonus of your own Kitchen'),
  ('Your cookbook', 'Твоя кулінарна книга', 'Your cookbook'),
  ('a full stomach heals you 25% faster outside fights', 'ситий шлунок гоїть тебе на 25% швидше поза боєм', 'a full stomach heals you 25% faster outside fights'),
  ('You have eaten nothing. One meal and one drink can work at a time, in every fight (Auto-Battle too).', 'Жодна страва зараз не діє. Одночасно працюють одна страва й один напій, у кожному бою (і в автобою теж).', 'You have eaten nothing. One meal and one drink can work at a time, in every fight (Auto-Battle too).'),
  (' · your discovery', ' · твоє відкриття', ' · your discovery'),
  ('You draw {0} × {1}.', 'Ти набираєш {0} × {1}.', 'You draw {0} × {1}.'),
  ('You are busy with something else. Cooking can start when it is done.', 'Ти зараз робиш щось інше. Готувати можна буде, коли закінчиш.', 'You are busy with something else. Cooking can start when it is done.'),
  ('A new dish: you discovered it.', 'Нова страва: це твоє відкриття.', 'A new dish: you discovered it.'),
  ('When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.', 'Коли бій починається без діючої страви, з’їсти найсильнішу страву з Комори; коли збирання починається без діючого напою, випити найсильніший напій. Автобій теж їсть.', 'When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.'),
  ('Always with you', 'Завжди з тобою', 'Always with you'),
  ('These take no slot and nobody has to teach them to you.', 'Це не займає слотів, і вчити тебе цьому нікому не треба.', 'These take no slot and nobody has to teach them to you.'),
  ('Two reagents make a mixture. In a fight, tap both and throw. A mixture gets its page here once you have won a fight in which you threw it.', 'Два реагенти дають суміш. У бою торкнися обох і кидай. Суміш отримає тут свою сторінку після першого виграного бою, у якому її кинуто.', 'Two reagents make a mixture. In a fight, tap both and throw. A mixture gets its page here once you have won a fight in which you threw it.'),
  ('Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {0}; rank N needs Runecrafting (N − 1) × 8). Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better. Three runes in the right order spell a rune word.', 'З’єднай 3 однакові вільні руни в руну наступного рангу (кожен ранг приблизно в 2,2 раза сильніший, до {0}; ранг N потребує рунотворення (N − 1) × 8). Вдосконалюй без обмежень, по +10%. Вставляй руни в спорядження тут, у Центрі посилення: на мотлоху немає гнізд, на звичайному й незвичайному є 1, на рідкісному 2, на епічному й кращому 3. Три руни в правильному порядку складають рунне слово.', 'Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {0}; rank N needs Runecrafting (N − 1) × 8). Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better. Three runes in the right order spell a rune word.'),
  ('Every rune is a letter. Three of them in one item, in the right order from the first socket to the third, can spell an old name, and the item gains its power on top of what the runes give. The weakest rune decides how strong the word is: half at rank I, 80% at rank II, 110% at rank III, and 30% more with every rank after that. Some powers only wake at rank III. The same word on two items works once. Eight words are written here, eight more are secrets with a riddle: spell one and you will know it.', 'Кожна руна є літерою. Три руни в одному предметі, у правильному порядку від першого гнізда до третього, можуть скласти давнє ім’я, і предмет дістане його силу понад те, що дають руни. Наскільки слово сильне, вирішує найслабша руна: половина на ранзі I, 80% на ранзі II, 110% на ранзі III і ще 30% з кожним наступним рангом. Деякі сили прокидаються лише з рангу III. Те саме слово на двох предметах діє один раз. Вісім слів записано тут, ще вісім є таємницями із загадкою: склади слово, і ти його знатимеш.', 'Every rune is a letter. Three of them in one item, in the right order from the first socket to the third, can spell an old name, and the item gains its power on top of what the runes give. The weakest rune decides how strong the word is: half at rank I, 80% at rank II, 110% at rank III, and 30% more with every rank after that. Some powers only wake at rank III. The same word on two items works once. Eight words are written here, eight more are secrets with a riddle: spell one and you will know it.'),
  ('Two loose runes of rank {0} or better lock into a Sigil that no node of the Thornweb holds. You keep it for good and put it into the sockets of your skills on the Skills page, like any other Sigil. The two runes are used up.', 'Дві вільні руни рангу {0} або кращі сплітаються в Печатку, якої немає в жодному вузлі Тернової Мережі. Вона лишається в тебе назавжди, і ти вставляєш її в гнізда вмінь на сторінці «Уміння», як і будь-яку іншу. Обидві руни витрачаються.', 'Two loose runes of rank {0} or better lock into a Sigil that no node of the Thornweb holds. You keep it for good and put it into the sockets of your skills on the Skills page, like any other Sigil. The two runes are used up.'),
  ('✓ You know it', '✓ Ти її знаєш', '✓ You know it'),
  ('You know the {0} now. Put it into a skill on the Skills page.', 'Тепер ти знаєш: «{0}». Встав її в уміння на сторінці «Уміння».', 'You know the {0} now. Put it into a skill on the Skills page.'),
  ('Your runes spell a word: {0}!', 'Твої руни складають слово: «{0}»!', 'Your runes spell a word: {0}!')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0335 migration'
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
