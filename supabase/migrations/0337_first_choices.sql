-- The first choices of a new hero.
--
--   1. sides_people(): how many heroes of each side were here in the last two weeks, how many guilds they keep going, and how many of
--      those take newcomers at once. Numbers only: it names no hero and no guild. The choice of a side asks for it once, when it opens.
--
-- It runs in one transaction and may be run again.

create or replace function public.sides_people() returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  return (with seen as materialized (   -- heroes of players, not those of the Test lab
      select c.id, c.side from public.hero_visits v join public.characters c on c.id = v.character_id
       where v.last_at > now() - interval '14 days' and c.side is not null
         and not exists (select 1 from public.lab_bots b where b.character_id = c.id)),
    halls as (   -- guilds of a side with somebody of them in it; `takes` as guild_join_now() decides it
      select g.id, g.side, g.open and (select count(*) from public.guild_members a where a.guild_id = g.id) < public.guild_max_members() as takes
        from public.guilds g
       where g.side is not null and exists (select 1 from public.guild_members m join seen s on s.id = m.character_id where m.guild_id = g.id))
    select coalesce(jsonb_object_agg(side, jsonb_build_object('heroes', coalesce(x.heroes, 0), 'guilds', coalesce(y.guilds, 0), 'open', coalesce(y.open, 0)) order by side), '{}'::jsonb)
      from (select side, count(*) as heroes from seen group by side) x
      full join (select side, count(*) as guilds, count(*) filter (where takes) as open from halls group by side) y using (side));
end $function$;
revoke all on function public.sides_people() from public, anon, authenticated;
grant execute on function public.sides_people() to authenticated, service_role;

insert into public.play_rules (fn, kind) values ('sides_people', 'read') on conflict (fn) do nothing;
-- ---- Ukrainian (written by npm run l10n -- 0337) ----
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

-- Interface, patch notes and journal lines (223)
with t(k, uk, src) as (values
  ('Who are you? Any race can take any class.', 'Хто ти? Кожна раса може взяти будь-який клас.', 'Who are you? Any race can take any class.'),
  ('The world of Thornvale is growing: its peoples now differ. Choose the race of {0}.', 'Світ Торнвейлу росте: його народи тепер різняться. Обери расу героя: {0}.', 'The world of Thornvale is growing: its peoples now differ. Choose the race of {0}.'),
  ('Each race has a few strengths and a few weaknesses. Click one to see what it gives, what it costs and which classes it fits best.', 'Кожна раса має кілька переваг і кілька вад. Натисни на неї, щоб побачити, що вона дає, чого коштує і яким класам пасує найкраще.', 'Each race has a few strengths and a few weaknesses. Click one to see what it gives, what it costs and which classes it fits best.'),
  ('What do the stats mean?', 'Що означають характеристики?', 'What do the stats mean?'),
  ('Gives', 'Дає', 'Gives'),
  ('Costs', 'Забирає', 'Costs'),
  ('Fits every class, for example:', 'Пасує кожному класу, наприклад:', 'Fits every class, for example:'),
  ('Fits these classes best:', 'Найкраще пасує цим класам:', 'Fits these classes best:'),
  ('Any class. Levels up a little faster.', 'Будь-який клас. Рівні ростуть трохи швидше.', 'Any class. Levels up a little faster.'),
  ('Archers, monks and bards.', 'Лучники, монахи й барди.', 'Archers, monks and bards.'),
  ('Heavy fighters who take the blows.', 'Важкі бійці, що тримають удар.', 'Heavy fighters who take the blows.'),
  ('Heavy fighters who strike hard.', 'Важкі бійці, що б’ють сильно.', 'Heavy fighters who strike hard.'),
  ('Quick fighters who dodge the blows.', 'Швидкі бійці, що ухиляються від ударів.', 'Quick fighters who dodge the blows.'),
  ('Mages and necromancers.', 'Маги й некроманти.', 'Mages and necromancers.'),
  ('Choose a race', 'Обери расу', 'Choose a race'),
  ('You choose once: your race cannot be changed later.', 'Раса обирається один раз: згодом її не змінити.', 'You choose once: your race cannot be changed later.'),
  ('Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown. Swear to a kingdom for its protection and its perks, or stay free in Ashcross.', 'Шість королівств б’ються за руїни Імперії Ваель, а між ними стоїть Вільне місто Попелохрестя, не підвладне жодній короні. Присягни королівству заради його захисту й переваг або лишися вільним у Попелохресті.', 'Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown. Swear to a kingdom for its protection and its perks, or stay free in Ashcross.'),
  ('Your home, your guild and your enemies follow from this choice.', 'Від цього вибору залежать твій дім, твоя гільдія і твої вороги.', 'Your home, your guild and your enemies follow from this choice.'),
  ('You belong to {0}. A guild of another side is left behind.', 'Твоя сторона: {0}. З гільдії іншої сторони доведеться вийти.', 'You belong to {0}. A guild of another side is left behind.'),
  ('You can change sides later: at your level for {0} gold, once in 7 days.', 'Сторону можна змінити згодом: на твоєму рівні за {0} золота, раз на 7 днів.', 'You can change sides later: at your level for {0} gold, once in 7 days.'),
  ('Your kingdom has fallen, so this change is free. It works only in a city, and the next one waits 7 days.', 'Твоє королівство впало, тож ця зміна безкоштовна. Вона можлива лише в місті, а наступна буде через 7 днів.', 'Your kingdom has fallen, so this change is free. It works only in a city, and the next one waits 7 days.'),
  ('Changing sides costs {0} gold (500 per level). It works only in a city, and the next one waits 7 days.', 'Зміна сторони коштує {0} золота (500 за рівень). Вона можлива лише в місті, а наступна буде через 7 днів.', 'Changing sides costs {0} gold (500 per level). It works only in a city, and the next one waits 7 days.'),
  ('Choose a side', 'Обери сторону', 'Choose a side'),
  ('Sail to {0}', 'Плисти сюди: {0}', 'Sail to {0}'),
  ('Stay free in {0}', 'Лишитися вільним: {0}', 'Stay free in {0}'),
  ('Swear to {0}', 'Присягнути: {0}', 'Swear to {0}'),
  ('Swear to {0} and sail', 'Присягнути й відплисти: {0}', 'Swear to {0} and sail'),
  ('Full: it takes more heroes when it holds more lands.', 'Місць немає: більше героїв воно прийме, коли матиме більше земель.', 'Full: it takes more heroes when it holds more lands.'),
  ('A kingdom of players', 'Королівство гравців', 'A kingdom of players'),
  ('your side', 'твоя сторона', 'your side'),
  ('Ruled by', 'Правителі', 'Ruled by'),
  ('{0} [{1}] · heroes {2}/{3}', '{0} [{1}] · героїв {2}/{3}', '{0} [{1}] · heroes {2}/{3}'),
  ('Good for', 'Кому пасує', 'Good for'),
  ('The way of the story', 'Дорога сюжету', 'The way of the story'),
  ('About {0} of road for all of the steward''s tasks together. Up to level {1} the crown''s post carries you for free.', 'Близько {0} дороги на всі завдання управителя разом. До рівня {1} тебе безкоштовно возить коронна пошта.', 'About {0} of road for all of the steward''s tasks together. Up to level {1} the crown''s post carries you for free.'),
  ('Lands of other crowns', 'Землі інших корон', 'Lands of other crowns'),
  ('A border writ of {0} gold at your level opens them for 24 hours.', 'Їх на 24 години відчиняє прикордонна грамота: на твоєму рівні {0} золота.', 'A border writ of {0} gold at your level opens them for 24 hours.'),
  ('hero was here in the last two weeks|heroes were here in the last two weeks', 'герой був тут за останні два тижні|герої були тут за останні два тижні|героїв були тут за останні два тижні', 'hero was here in the last two weeks|heroes were here in the last two weeks'),
  ('Nobody was here in the last two weeks', 'За останні два тижні тут не було нікого', 'Nobody was here in the last two weeks'),
  ('guild takes newcomers|guilds take newcomers', 'гільдія приймає новачків|гільдії приймають новачків|гільдій приймають новачків', 'guild takes newcomers|guilds take newcomers'),
  ('guild you can ask to join|guilds you can ask to join', 'гільдія, куди можна попроситися|гільдії, куди можна попроситися|гільдій, куди можна попроситися', 'guild you can ask to join|guilds you can ask to join'),
  ('no guild yet', 'гільдій ще немає', 'no guild yet'),
  ('Choose your class', 'Обери свій клас', 'Choose your class'),
  ('How do you want to fight? Compare them here; the trainer in the town takes you in.', 'Як ти хочеш битися? Порівняй класи тут, а прийме тебе наставник у місті.', 'How do you want to fight? Compare them here; the trainer in the town takes you in.'),
  ('Choose a class', 'Обери клас', 'Choose a class'),
  ('Go to {0}', 'Іти сюди: {0}', 'Go to {0}'),
  ('First finish what you are doing.', 'Спершу заверши те, що робиш.', 'First finish what you are doing.'),
  ('You can change your class later, but that costs a lot of gold.', 'Клас можна змінити згодом, але це коштує багато золота.', 'You can change your class later, but that costs a lot of gold.'),
  ('First skill', 'Перше уміння', 'First skill'),
  ('At level 10', 'На 10 рівні', 'At level 10'),
  ('You choose a path: {0}.', 'Ти обереш шлях: {0}.', 'You choose a path: {0}.'),
  ('To join', 'Щоб вступити', 'To join'),
  ('{0}: {1} easy fights in Mossy Hollow.', '{0}: легких боїв у Моховій Улоговині {1}.', '{0}: {1} easy fights in Mossy Hollow.'),
  ('What is your hero called?', 'Як звати твого героя?', 'What is your hero called?'),
  ('3 to 16 letters from A to Z. You also log in with this name.', 'Від 3 до 16 латинських літер, A–Z. З цим іменем ти й входиш у гру.', '3 to 16 letters from A to Z. You also log in with this name.'),
  ('Only the letters A to Z, digits and _ can stand in a name.', 'В імені можуть бути лише латинські літери A–Z, цифри й _.', 'Only the letters A to Z, digits and _ can stand in a name.'),
  ('A name begins with a letter.', 'Ім’я починається з літери.', 'A name begins with a letter.'),
  ('A name has at least 3 letters.', 'В імені щонайменше 3 літери.', 'A name has at least 3 letters.'),
  ('Next you choose your race. Then you wake up as a castaway on Hearthmoor Isle: its story teaches you the game step by step, and you choose your class in its town. At level 6 a ship takes you to the kingdom you choose.', 'Далі ти обереш расу. Потім море викине тебе на острів Гартмур: його історія крок за кроком навчить тебе грати, а клас ти обереш у його місті. На 6 рівні корабель відвезе тебе до королівства, яке ти обереш.', 'Next you choose your race. Then you wake up as a castaway on Hearthmoor Isle: its story teaches you the game step by step, and you choose your class in its town. At level 6 a ship takes you to the kingdom you choose.'),
  ('The Empire of Vael is forty years dead, and the thorns that killed it are growing again. Six crowns and a free city fight over its ruins. You wash up alone on Hearthmoor Isle, and every hero who answers the call fights in the same world.', 'Імперія Ваель мертва вже сорок років, і терни, що вбили її, знову ростуть. Шість корон і вільне місто б’ються за її руїни. Море викидає тебе на берег острова Гартмур, нікого поруч, а кожен герой, що відгукнувся на поклик, б’ється в тому самому світі.', 'The Empire of Vael is forty years dead, and the thorns that killed it are growing again. Six crowns and a free city fight over its ruins. You wash up alone on Hearthmoor Isle, and every hero who answers the call fights in the same world.'),
  ('Forty years ago the Empire of Vael ruled the world from the Heartstone, a crystal the size of a hill at its heart. Then the stone cracked, and thorns poured out of it like blood from a wound. They call it the Thornfall. Six great houses fled outward and each crowned itself: Kaldmark in the frozen north, Duskmere on the drowned coast, the Sunreach Dominion, Varnholt under the mountains, the Sylvarran Covenant of the groves and Valdremar of the oath-knights. The Accord of Ashes gave the crater to no one, and the Free City of Ashcross rose on its rim. The crowns have fought over the corpse of the empire ever since. Now the thorns are waking again, and in the southern wild something that calls itself the Briar King stirs. You were aboard the Gull, a refugee ship running for Hearthmoor Isle, the one harbour in the south the wars had not reached, when a thorn storm broke her apart. The sea gave back only you. You wake on wet shingle with salt in your mouth, among the ribs of the Gull, and someone is hauling you up by the collar.', 'Сорок років тому Імперія Ваель правила світом із Серцекаменю, кристала завбільшки з пагорб у самому її серці. Потім камінь тріснув, і з нього полилися терни, наче кров із рани. Це назвали Тернопадом. Шість великих домів розбіглися на всі боки, і кожен коронував себе: Кальдмарк на крижаній півночі, Даскмір на затопленому узбережжі, Домініон Санріч, Варнгольт під горами, Сильварранський Ковенант у гаях і Вальдремар лицарів-присяжників. Попелова Угода не віддала кратер нікому, і на його краю постало Вільне місто Попелохрестя. Відтоді корони б’ються над трупом імперії. Тепер терни знову прокидаються, а в південній глушині ворушиться щось, що зве себе Терновим королем. Ти на борту «Чайки», корабля біженців, що прямує до острова Гартмур, єдиної гавані на півдні, куди ще не дійшли війни. Терновий шторм розбиває її. Море повертає лише тебе. Ти прокидаєшся на мокрій гальці з сіллю в роті, серед ребер «Чайки», і хтось підіймає тебе за комір.', 'Forty years ago the Empire of Vael ruled the world from the Heartstone, a crystal the size of a hill at its heart. Then the stone cracked, and thorns poured out of it like blood from a wound. They call it the Thornfall. Six great houses fled outward and each crowned itself: Kaldmark in the frozen north, Duskmere on the drowned coast, the Sunreach Dominion, Varnholt under the mountains, the Sylvarran Covenant of the groves and Valdremar of the oath-knights. The Accord of Ashes gave the crater to no one, and the Free City of Ashcross rose on its rim. The crowns have fought over the corpse of the empire ever since. Now the thorns are waking again, and in the southern wild something that calls itself the Briar King stirs. You were aboard the Gull, a refugee ship running for Hearthmoor Isle, the one harbour in the south the wars had not reached, when a thorn storm broke her apart. The sea gave back only you. You wake on wet shingle with salt in your mouth, among the ribs of the Gull, and someone is hauling you up by the collar.'),
  ('Your Account and Data', 'Твій обліковий запис і дані', 'Your Account and Data'),
  ('. Press the', '. Натисни в ньому кнопку', '. Press the'),
  ('No email arriving? Ask an admin in chat or on', 'Лист не приходить? Звернися до адміністратора в чаті або в', 'No email arriving? Ask an admin in chat or on'),
  ('New here? Play now without an account', 'Уперше тут? Грай одразу, без облікового запису', 'New here? Play now without an account'),
  ('News channels: System, your guild''s news', 'Канали новин: Система, новини твоєї гільдії', 'News channels: System, your guild''s news'),
  ('Every level gives you 5 attribute points to spend on the Hero tab. A race adds a few points and a perk on top, so pick the one whose bonus helps the way you want to fight. Any race can take any class.', 'Кожен рівень дає 5 очок атрибутів, які ти розподіляєш на вкладці «Герой». Раса додає зверху кілька очок і перевагу, тож обирай ту, чий бонус допомагає битися так, як тобі до вподоби. Будь-яка раса може взяти будь-який клас.', 'Every level gives you 5 attribute points to spend on the Hero tab. A race adds a few points and a perk on top, so pick the one whose bonus helps the way you want to fight. Any race can take any class.'),
  ('Resistances (fire, frost, lightning, poison, shadow) cut damage of that type. Max HP, armor and dodge keep you alive; XP and gold bonuses speed up your growth. The guide''s Hero & build tab has the full numbers.', 'Опори (вогонь, мороз, блискавка, отрута, тінь) зменшують шкоду свого типу. Максимальне здоров’я, броня й ухилення допомагають вижити; бонуси до досвіду й золота пришвидшують зростання. Повні числа є в посібнику, на вкладці «Герой і білд».', 'Resistances (fire, frost, lightning, poison, shadow) cut damage of that type. Max HP, armor and dodge keep you alive; XP and gold bonuses speed up your growth. The guide''s Hero & build tab has the full numbers.'),
  ('Set your password', 'Задай пароль', 'Set your password'),
  ('Save your hero', 'Збережи свого героя', 'Save your hero'),
  ('Without a password you cannot log in on another device.', 'Без пароля не вийде увійти з іншого пристрою.', 'Without a password you cannot log in on another device.'),
  ('You play as a guest, and Safari forgets a guest who stays away for a week: {0} would be gone. An email and a password keep your hero.', 'Ти граєш гостем, а Safari забуває гостя, якого не було тиждень: {0} зникне. Пошта й пароль збережуть твого героя.', 'You play as a guest, and Safari forgets a guest who stays away for a week: {0} would be gone. An email and a password keep your hero.'),
  ('You play as a guest: if this browser is cleared or the device is lost, {0} is gone. An email and a password keep your hero.', 'Ти граєш гостем: якщо очистити цей браузер або втратити пристрій, {0} зникне. Пошта й пароль збережуть твого героя.', 'You play as a guest: if this browser is cleared or the device is lost, {0} is gone. An email and a password keep your hero.'),
  ('From level {0} you can follow a second family of skills next to your first. Its skills and its crown on the branch open too. Your class trainer can switch either one later ({1} gold), and you keep every skill you learned.', 'З рівня {0} можна розвивати другу родину вмінь поруч із першою. Відкриваються її вміння та її крона на гілці. Наставник класу згодом може змінити будь-яку з них ({1} золота), а всі вивчені вміння лишаються з тобою.', 'From level {0} you can follow a second family of skills next to your first. Its skills and its crown on the branch open too. Your class trainer can switch either one later ({1} gold), and you keep every skill you learned.'),
  ('Pick the one you want to learn: it opens its 8 skills on the Skills tab (you still buy and equip each one), and its own crown on your subclass branch, with its masteries and two keystones. The Thornweb stays open to everyone.', 'Обери ту, яку хочеш вивчати. Вона відкриває свої 8 умінь на вкладці «Уміння» (кожне все одно треба купити й спорядити) та власну крону на гілці підкласу, з майстерностями й двома ключовими каменями. Тернова Мережа лишається відкритою для всіх.', 'Pick the one you want to learn: it opens its 8 skills on the Skills tab (you still buy and equip each one), and its own crown on your subclass branch, with its masteries and two keystones. The Thornweb stays open to everyone.'),
  ('You finish this leg and stop there', 'Ти дійдеш цей відтинок і зупинишся', 'You finish this leg and stop there'),
  ('You are hurt ({0}% HP), and the dark lets no wound close here.', 'Тебе поранено ({0}% здоров’я), а в темряві тут рани не гояться.', 'You are hurt ({0}% HP), and the dark lets no wound close here.'),
  ('Use a bandage or go back to town.', 'Наклади бинт або повернися до міста.', 'Use a bandage or go back to town.'),
  ('Go back to town.', 'Повернися до міста.', 'Go back to town.'),
  ('You are hurt ({0}% HP). Rest here, about {1}: wounds close by themselves.', 'Тебе поранено ({0}% здоров’я). Перепочинь тут, приблизно {1}: рани гояться самі.', 'You are hurt ({0}% HP). Rest here, about {1}: wounds close by themselves.'),
  ('You are on the move.', 'Ти в дорозі.', 'You are on the move.'),
  ('Stop Auto-Battle first', 'Спершу зупини автобій', 'Stop Auto-Battle first'),
  ('Put on what lies in your bag.', 'Вдягни те, що лежить у сумці.', 'Put on what lies in your bag.'),
  ('Use {0}: in a fight your skills have buttons of their own.', 'Користуйся вмінням «{0}»: у бою вміння мають власні кнопки.', 'Use {0}: in a fight your skills have buttons of their own.'),
  ('Buy bandages: they heal you in the middle of a fight.', 'Купи бинти: вони лікують просто посеред бою.', 'Buy bandages: they heal you in the middle of a fight.'),
  ('{0} beat you last time. Before you try again:', 'Минулого разу тебе здолав ворог: {0}. Перш ніж пробувати знову:', '{0} beat you last time. Before you try again:'),
  ('You have a sickle in your bag. With it you find herbs five times as often as with bare hands.', 'У твоїй сумці є серп. З ним трави трапляються вп’ятеро частіше, ніж голіруч.', 'You have a sickle in your bag. With it you find herbs five times as often as with bare hands.'),
  ('Two herbs make five bandages. Gather in the herb glade until you have them.', 'З двох трав виходить п’ять бинтів. Збирай на трав’яній галявині, доки не назбираєш.', 'Two herbs make five bandages. Gather in the herb glade until you have them.'),
  ('You have what it takes to make this: {0}. The bench does the work; you may walk away once it is done.', 'У тебе є все потрібне, щоб виготовити: {0}. Роботу зробить верстат; коли закінчить, можна йти.', 'You have what it takes to make this: {0}. The bench does the work; you may walk away once it is done.'),
  ('Your hero fights on alone, also while you are away. Stop it whenever you like.', 'Твій герой б’ється далі сам, навіть коли тебе немає. Зупинити можна будь-коли.', 'Your hero fights on alone, also while you are away. Stop it whenever you like.'),
  ('{0} of {1} wins against {2}: then Auto-Battle fights it for you.', 'Перемоги: {0} з {1}, ворог: {2}. Далі з ним за тебе битиметься автобій.', '{0} of {1} wins against {2}: then Auto-Battle fights it for you.'),
  ('A trial of the class hall: every monster near your level counts.', 'Випробування зали класів: зараховується кожен монстр, близький до твого рівня.', 'A trial of the class hall: every monster near your level counts.'),
  ('It waits on floor {0}. The stair is barred by the guardian of floor {1}: {2}. Beat each guardian once and the way stays open.', 'Ціль чекає на поверсі {0}. Сходи тримає вартовий поверху {1}: {2}. Здолай кожного вартового один раз, і шлях лишиться відкритим.', 'It waits on floor {0}. The stair is barred by the guardian of floor {1}: {2}. Beat each guardian once and the way stays open.'),
  ('It is level {0} and you are level {1}: put on your best gear, take bandages, and call for help in the fight if it goes badly.', 'Його рівень {0}, а твій {1}: вдягни найкраще, візьми бинти й поклич на допомогу, якщо в бою стане скрутно.', 'It is level {0} and you are level {1}: put on your best gear, take bandages, and call for help in the fight if it goes badly.'),
  ('Attack each turn. When the monster gathers itself for a heavy blow, press Defend.', 'Атакуй щоходу. Коли монстр готує важкий удар, натисни «Захист».', 'Attack each turn. When the monster gathers itself for a heavy blow, press Defend.'),
  ('You wear it already: put it on once more, and the quest is done.', 'Це вже на тобі: вдягни ще раз, і завдання виконано.', 'You wear it already: put it on once more, and the quest is done.'),
  ('On the Hero page, tap the empty Chest slot (or a piece in your bag, below) and press Equip.', 'На сторінці героя торкнися порожньої комірки для тулуба (або речі в сумці нижче) і натисни «Спорядити».', 'On the Hero page, tap the empty Chest slot (or a piece in your bag, below) and press Equip.'),
  ('Open the People tab of any place in town.', 'Відкрий вкладку «Люди» в будь-якому місці міста.', 'Open the People tab of any place in town.'),
  ('Something you no longer need: your old weapon, for example. Press its price in the list below.', 'Щось уже непотрібне, наприклад стару зброю. Натисни її ціну в списку нижче.', 'Something you no longer need: your old weapon, for example. Press its price in the list below.'),
  ('Bandages heal you in a fight, so they are a good first buy: press Buy in the list below. Any other shop counts too.', 'Бинти лікують у бою, тож це добра перша покупка: натисни «Купити» в списку нижче. Будь-яка інша крамниця теж підійде.', 'Bandages heal you in a fight, so they are a good first buy: press Buy in the list below. Any other shop counts too.'),
  ('Every win gives experience. So does every quest: people with a ❗ have work for you.', 'Кожна перемога дає досвід. Кожне завдання теж: у людей зі знаком ❗ є для тебе робота.', 'Every win gives experience. So does every quest: people with a ❗ have work for you.'),
  ('Join your class: {0}', 'Вступи до класу: {0}', 'Join your class: {0}'),
  ('You have proved yourself. Your trainer hands you the weapon and the first skill of the class.', 'Випробування позаду. Наставник дасть тобі зброю і перше вміння класу.', 'You have proved yourself. Your trainer hands you the weapon and the first skill of the class.'),
  ('Take this initiation (a few easy fights in Mossy Hollow) and you join the class. Or look at the others first.', 'Візьми цю посвяту (кілька легких боїв у Моховій Улоговині), і клас твій. Або спершу глянь на інші.', 'Take this initiation (a few easy fights in Mossy Hollow) and you join the class. Or look at the others first.'),
  ('This decides how you fight. Look at all of them, pick one, and its trainer gives you a few easy fights to prove yourself.', 'Від цього залежить, як ти б’єшся. Подивися на всі, обери один, і його наставник дасть тобі кілька легких боїв на пробу.', 'This decides how you fight. Look at all of them, pick one, and its trainer gives you a few easy fights to prove yourself.'),
  ('Any two of four: upgrade an item here, send a letter, hire a companion at the tavern, or fight a friendly duel.', 'Будь-які два з чотирьох: поліпш тут річ, надішли листа, найми супутника в таверні або зійдися в дружній дуелі.', 'Any two of four: upgrade an item here, send a letter, hire a companion at the tavern, or fight a friendly duel.'),
  ('Two paths lead on from your class. Read both: the skills you get from now on follow the one you take.', 'Від твого класу ведуть два шляхи. Прочитай про обидва: від вибору залежать усі вміння, які ти отримаєш далі.', 'Two paths lead on from your class. Read both: the skills you get from now on follow the one you take.'),
  ('Five specializations grow from your subclass. Each brings its own skills and its own branch of the tree.', 'Твій підклас має п’ять спеціалізацій. Кожна дає власні вміння й власну гілку дерева.', 'Five specializations grow from your subclass. Each brings its own skills and its own branch of the tree.'),
  ('Compare the six kingdoms and the free city, then board. The ship sails at once and there is no way back.', 'Порівняй шість королівств і вільне місто, тоді сідай на корабель. Він відпливає одразу, і вороття немає.', 'Compare the six kingdoms and the free city, then board. The ship sails at once and there is no way back.'),
  ('{0} is waiting for you at {1}.', 'На тебе чекає {0}. Місце: {1}.', '{0} is waiting for you at {1}.'),
  ('They make you far stronger, and every level brings five more. {0} is what your class strikes with; Vitality is your health. Half and half is a good start.', 'Вони додають чимало сили, і кожен рівень дає ще п’ять. {0} визначає силу ударів твого класу, а витривалість дає здоров’я. Порівну для початку добре.', 'They make you far stronger, and every level brings five more. {0} is what your class strikes with; Vitality is your health. Half and half is a good start.'),
  ('Each point takes one more node of the tree: health, damage, or a new trick for your class. The ones you can reach glow.', 'Кожне очко бере ще один вузол дерева: здоров’я, шкоду чи новий прийом твого класу. Доступні вузли світяться.', 'Each point takes one more node of the tree: health, damage, or a new trick for your class. The ones you can reach glow.'),
  ('Put on what you found', 'Вдягни знайдене', 'Put on what you found'),
  ('In your bag, for places where you wear nothing yet: {0}.', 'У твоїй сумці є речі для порожніх комірок: {0}.', 'In your bag, for places where you wear nothing yet: {0}.'),
  ('Grow stronger', 'Набирайся сили', 'Grow stronger'),
  ('The story goes on at level {0}. Every win brings you closer, and a bounty pays for the same wins a second time.', 'Історія продовжиться на {0} рівні. Кожна перемога наближає тебе, а замовлення з дошки платить за ті самі перемоги вдруге.', 'The story goes on at level {0}. Every win brings you closer, and a bounty pays for the same wins a second time.'),
  ('Every win brings you closer to the next level, and a bounty pays for the same wins a second time.', 'Кожна перемога наближає тебе до наступного рівня, а замовлення з дошки платить за ті самі перемоги вдруге.', 'Every win brings you closer to the next level, and a bounty pays for the same wins a second time.'),
  ('Take a bounty', 'Візьми замовлення з дошки', 'Take a bounty'),
  ('Clear a dungeon: {0}', 'Пройди підземелля: {0}', 'Clear a dungeon: {0}'),
  ('Level {0}, {1} floors. You have not beaten its last guardian yet. Take medicine, and company if you can.', 'Рівень {0}, поверхів: {1}. Його останній вартовий досі стоїть. Візьми ліки, а як можеш, то й товариство.', 'Level {0}, {1} floors. You have not beaten its last guardian yet. Take medicine, and company if you can.'),
  ('Take a task at the court', 'Візьми завдання при дворі', 'Take a task at the court'),
  ('The lands further out begin around level {0}. Hunt close to home until then: the steward has more work for you as you grow.', 'Дальші краї починаються приблизно з {0} рівня. Доти полюй поблизу дому: що вищий твій рівень, то більше роботи матиме для тебе управитель.', 'The lands further out begin around level {0}. Hunt close to home until then: the steward has more work for you as you grow.'),
  ('Hand in or abandon a quest to go on with the story.', 'Здай або облиш якесь завдання, щоб продовжити історію.', 'Hand in or abandon a quest to go on with the story.'),
  ('The story goes on at level {0}. Win fights, or help somebody with an errand.', 'Історія продовжиться на {0} рівні. Перемагай у боях або допоможи комусь із дорученням.', 'The story goes on at level {0}. Win fights, or help somebody with an errand.'),
  ('🚶 Take me there{0}', '🚶 Відведи мене туди{0}', '🚶 Take me there{0}'),
  ('🚶 Take me there · {0}{1}', '🚶 Відведи мене туди · {0}{1}', '🚶 Take me there · {0}{1}'),
  ('Spend your points: {0} are left.', 'Витрать свої очки, лишилося: {0}.', 'Spend your points: {0} are left.'),
  ('Spend your {0} skill tree points', 'Витрать очки дерева умінь: {0}', 'Spend your {0} skill tree points'),
  ('Spend your {0} attribute points', 'Витрать очки атрибутів: {0}', 'Spend your {0} attribute points'),
  ('Confirm your email', 'Підтвердь пошту', 'Confirm your email'),
  ('Bring materials for the voyage', 'Принось матеріали для плавання', 'Bring materials for the voyage'),
  ('Choose a subclass', 'Обери підклас', 'Choose a subclass'),
  ('Choose a specialization', 'Обери спеціалізацію', 'Choose a specialization'),
  ('Compare and choose', 'Порівняти й обрати', 'Compare and choose'),
  ('Compare them', 'Порівняти', 'Compare them'),
  ('From level {0}', 'З рівня {0}', 'From level {0}'),
  ('The skills it opens', 'Які вміння відкриваються', 'The skills it opens'),
  ('Two ways to play your class. Each changes your numbers and opens skills of its own.', 'Два способи грати своїм класом. Кожен змінює твої числа й відкриває власні вміння.', 'Two ways to play your class. Each changes your numbers and opens skills of its own.'),
  ('Each opens 8 skills and a crown of its own on your branch of the tree.', 'Кожна відкриває 8 умінь і власну крону на твоїй гілці дерева.', 'Each opens 8 skills and a crown of its own on your branch of the tree.'),
  ('Your class trainer can change it later ({0} gold).', 'Змінити його згодом може твій наставник класу ({0} золота).', 'Your class trainer can change it later ({0} gold).'),
  ('Join fight', 'Приєднатися до бою', 'Join fight'),
  ('Take me there · {0}', 'Відведи мене туди · {0}', 'Take me there · {0}'),
  ('Build there', 'Будувати там', 'Build there'),
  ('{0} invites you to join {1} [{2}]', '{0} запрошує тебе до гільдії {1} [{2}]', '{0} invites you to join {1} [{2}]'),
  ('{0} belongs to your guild now', '{0}: тепер це земля твоєї гільдії', '{0} belongs to your guild now'),
  ('Give gold to the treasury, then build there: buildings bring gold and goods, and soldiers guard the land.', 'Внеси золото до скарбниці, а тоді будуй там: будівлі дають золото й товари, а солдати стережуть землю.', 'Give gold to the treasury, then build there: buildings bring gold and goods, and soldiers guard the land.'),
  ('Your answer', 'Твоя відповідь', 'Your answer'),
  ('Skill tree: drag to move, wheel or pinch to zoom, + and − keys', 'Дерево умінь: тягни, щоб рухати; коліщатко, щипок або клавіші + та − змінюють масштаб', 'Skill tree: drag to move, wheel or pinch to zoom, + and − keys'),
  ('{0} ({1}, at your trainer)', '{0} ({1}, у твого наставника)', '{0} ({1}, at your trainer)'),
  ('It finds you, you can''t hunt it', 'Воно знаходить тебе саме, полювати на нього не можна', 'It finds you, you can''t hunt it'),
  ('Pick a building below to walk over.', 'Вибери будівлю нижче, щоб піти туди.', 'Pick a building below to walk over.'),
  ('To leave, pick a place on the map, or open the world map for the long roads.', 'Щоб піти, вибери місце на мапі або відкрий мапу світу з далекими дорогами.', 'To leave, pick a place on the map, or open the world map for the long roads.'),
  ('{0} trade post: anyone may trade here. Walk here to see its prices and trade.', 'Торговий пост {0}: тут може торгувати будь-хто. Прийди сюди, щоб побачити ціни й торгувати.', '{0} trade post: anyone may trade here. Walk here to see its prices and trade.'),
  ('Only the leader of your party starts the fight', 'Бій починає лише ватажок твого загону', 'Only the leader of your party starts the fight'),
  ('It fights as if three heroes had come. You are alone.', 'Він б’ється так, наче прийшло троє героїв. А з тобою нікого немає.', 'It fights as if three heroes had come. You are alone.'),
  ('Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.', 'До тебе можуть приєднатися герої, що стоять у цій місцевості. З кожним героєм монстр міцнішає; кожен отримує повний досвід і 75% золота, а коли героїв більше чотирьох, трохи менше.', 'Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.'),
  ('{0} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.', 'Уперед щойно вийшов новий ворог: {0}. До кінця цього ходу вороги б’ють лише з флангу й не можуть збити тебе з ніг.', '{0} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.'),
  ('Every combo cracks its Poise. When it breaks, the foe drops its next move, cannot strike that turn and takes 30% more damage until the end of your next turn.', 'Кожне комбо надколює його стійку. Коли вона ламається, ворог кидає свій наступний прийом, не може вдарити цього ходу й отримує на 30% більше шкоди до кінця твого наступного ходу.', 'Every combo cracks its Poise. When it breaks, the foe drops its next move, cannot strike that turn and takes 30% more damage until the end of your next turn.'),
  ('Your answer, on the enemy''s turn. {0}: {1}', 'Твоя відповідь, у хід ворога. {0}: {1}', 'Your answer, on the enemy''s turn. {0}: {1}'),
  ('You have no hands out here', 'Поза тілом у тебе немає рук', 'You have no hands out here'),
  ('Your skills', 'Твої вміння', 'Your skills'),
  ('What each of your skills does (key S). Opening the list does not use your turn.', 'Що робить кожне з твоїх умінь (клавіша S). Відкрити список можна, не витрачаючи ходу.', 'What each of your skills does (key S). Opening the list does not use your turn.'),
  ('✗ Breaks your oath', '✗ Порушить твою клятву', '✗ Breaks your oath'),
  ('You lost no gold, but you need to rest.', 'Золото лишилося при тобі, але треба перепочити.', 'You lost no gold, but you need to rest.'),
  ('You got away.', 'Втеча вдалася.', 'You got away.'),
  ('Nothing: your Echo met its move', 'Нічого: твоє Відлуння зустріло його прийом', 'Nothing: your Echo met its move'),
  ('you can strike', 'ти дістаєш', 'you can strike'),
  ('it cannot reach you', 'воно тебе не дістає', 'it cannot reach you'),
  ('it can hit you', 'воно тебе дістає', 'it can hit you'),
  ('the giant holds you', 'велетень тримає тебе', 'the giant holds you'),
  ('you are dazed', 'тебе приголомшено', 'you are dazed'),
  ('⚖ breaks your oath on purpose: +{0}% of attack', '⚖ навмисно порушує твою клятву: +{0}% атаки', '⚖ breaks your oath on purpose: +{0}% of attack'),
  ('⚖ your Weight adds {0}% of attack', '⚖ твоя Вага додає {0}% атаки', '⚖ your Weight adds {0}% of attack'),
  ('⚖ swears your next oath with {0} Weight on it', '⚖ складає твою наступну клятву одразу з {0} Ваги', '⚖ swears your next oath with {0} Weight on it'),
  ('Everybody with you', 'Усі твої', 'Everybody with you'),
  ('+{0}% of attack from the Command you hold', '+{0}% атаки від Авторитету, який ти маєш', '+{0}% of attack from the Command you hold'),
  ('+{0}% of attack from your Certainty', '+{0}% атаки за твою Певність', '+{0}% of attack from your Certainty'),
  ('first use a skill you wrote', 'спершу застосуй власноруч написане вміння', 'first use a skill you wrote'),
  ('The giant holds you: Defend, wait or use your belt', 'Велетень тримає тебе: захищайся, чекай або бери щось із пояса', 'The giant holds you: Defend, wait or use your belt'),
  ('Your help goes to {0}. Tap to help yourself again.', 'Твоя допомога йде до {0}. Торкнися, щоб знову допомагати собі.', 'Your help goes to {0}. Tap to help yourself again.'),
  ('Your help goes to yourself', 'Твоя допомога йде тобі', 'Your help goes to yourself'),
  ('Heals, shields, mana and blessings for one go to the hero you tap. Companions and summons only take healing. Party skills always reach everyone.', 'Лікування, щити, мана й благословення для одного йдуть герою, якого ти торкнешся. Супутники й прикликані істоти приймають лише лікування. Уміння загону завжди діють на всіх.', 'Heals, shields, mana and blessings for one go to the hero you tap. Companions and summons only take healing. Party skills always reach everyone.'),
  ('You lie where you fell until the fight is over, then you wake in {0}.', 'Ти лежиш там, де тебе збили з ніг, доки бій не скінчиться, а тоді прокинешся тут: {0}.', 'You lie where you fell until the fight is over, then you wake in {0}.'),
  ('You wake in {0}.', 'Ти прокидаєшся тут: {0}.', 'You wake in {0}.'),
  ('Your party fights on: {0} has {1}% of its health left, {2} of {3} heroes stand.', 'Твій загін б’ється далі: {0} має ще {1}% здоров’я, на ногах героїв: {2} з {3}.', 'Your party fights on: {0} has {1}% of its health left, {2} of {3} heroes stand.'),
  ('Your party won without you.', 'Твій загін переміг без тебе.', 'Your party won without you.'),
  ('The fight of your party is over too, and nobody won it.', 'Бій твого загону теж скінчився, і перемоги немає.', 'The fight of your party is over too, and nobody won it.'),
  ('shrieks at', 'верещить на', 'shrieks at'),
  ('unleashes its blow on', 'обрушує удар на', 'unleashes its blow on'),
  ('Consumables in your pouch: {0}', 'Припаси у твоїй торбинці: {0}', 'Consumables in your pouch: {0}'),
  ('Pick what to sell', 'Вибери, що продати', 'Pick what to sell'),
  ('None of your ships lies in this harbour.', 'У цій гавані немає твоїх кораблів.', 'None of your ships lies in this harbour.'),
  ('You have no ship yet. The shipyard next door builds one from any materials you like, once you have the licence.', 'У тебе ще немає корабля. Корабельня поруч збудує його з будь-яких матеріалів, щойно матимеш ліцензію.', 'You have no ship yet. The shipyard next door builds one from any materials you like, once you have the licence.'),
  ('Ships that would take you along', 'Кораблі, які взяли б тебе із собою', 'Ships that would take you along'),
  ('You are aboard and wait for {0} to set sail.', 'Ти на борту й чекаєш, поки {0} відпливе.', 'You are aboard and wait for {0} to set sail.'),
  ('No road leads away from here. A pilot takes heroes without a ship to {0}, the nearest port at home: {1}, {2} gold. If you have less, he takes what there is.', 'Жодна дорога звідси не веде. Лоцман відвезе героя без корабля до найближчого порту вдома, це {0}: {1}, {2} золота. Якщо в тебе менше, він візьме те, що є.', 'No road leads away from here. A pilot takes heroes without a ship to {0}, the nearest port at home: {1}, {2} gold. If you have less, he takes what there is.'),
  ('Your ships elsewhere', 'Твої кораблі в інших місцях', 'Your ships elsewhere'),
  ('The galleon of your guild', 'Галеон твоєї гільдії', 'The galleon of your guild'),
  ('Your loan at the bank is overdue: the bank keeps half of all gold you get until it is paid.', 'Твоя позика в банку прострочена: банк лишає собі половину всього золота, яке ти отримуєш, доки її не сплачено.', 'Your loan at the bank is overdue: the bank keeps half of all gold you get until it is paid.'),
  ('Your loan at the bank is due within a day. On that day the bank takes the gold from your account.', 'Твою позику в банку треба сплатити впродовж доби. Того дня банк забере золото з твого рахунку.', 'Your loan at the bank is due within a day. On that day the bank takes the gold from your account.'),
  ('your camp holds it back', 'твій табір стримує його', 'your camp holds it back'),
  ('your fire holds it back', 'твій вогонь стримує її', 'your fire holds it back'),
  ('Night: the monsters here hunt you', 'Ніч: тутешні монстри полюють на тебе', 'Night: the monsters here hunt you'),
  ('do not stand idle', 'не стій без діла', 'do not stand idle'),
  ('You are {0} now. Nobody has seen it.', 'Тепер твій клас: {0}. Ніхто цього не бачив.', 'You are {0} now. Nobody has seen it.'),
  ('This link belongs to another account. On this device you play a guest hero that is not saved: after switching you cannot get back to it. Switch anyway?', 'Це посилання належить іншому обліковому запису. На цьому пристрої ти граєш гостьовим героєм, якого не збережено: після переходу повернутися до нього не можна. Усе одно перейти?', 'This link belongs to another account. On this device you play a guest hero that is not saved: after switching you cannot get back to it. Switch anyway?'),
  ('This link belongs to another account than the one you play on this device. Switch to it?', 'Це посилання належить не тому обліковому запису, яким ти граєш на цьому пристрої. Перейти на нього?', 'This link belongs to another account than the one you play on this device. Switch to it?'),
  ('That email link has expired or was already used. Ask for a new one.', 'Це посилання з листа застаріло або вже використане. Попроси нове.', 'That email link has expired or was already used. Ask for a new one.'),
  ('One letter is done. Now open the link in the other one, in your other mailbox.', 'Один лист підтверджено. Тепер відкрий посилання в другому, в іншій своїй скриньці.', 'One letter is done. Now open the link in the other one, in your other mailbox.'),
  ('We sent you a letter. Open the link in it, then set your password.', 'Лист уже в дорозі. Відкрий посилання в ньому, а тоді задай пароль.', 'We sent you a letter. Open the link in it, then set your password.'),
  ('Learns by being hit. Agility and a chain blade; every special move you live through becomes an Echo you can use yourself, and an Echo thrown against the same move cancels it.', 'Вчиться, отримуючи удари. Спритність і ланцюгове лезо; кожен особливий прийом, який ти переживеш, стає Відлунням, яким можна бити у відповідь, а Відлуння, кинуте проти того самого прийому, скасовує його.', 'Learns by being hit. Agility and a chain blade; every special move you live through becomes an Echo you can use yourself, and an Echo thrown against the same move cancels it.'),
  ('Swears an oath before the first blow and grows heavier with every turn it is kept. Resolve and a vowblade; keep your word until nothing moves you, or break it over somebody.', 'Складає клятву ще до першого удару й важчає з кожним ходом, коли її дотримано. Рішучість і меч клятви; тримай слово, доки тебе ніщо не зрушить, або зламай його об когось.', 'Swears an oath before the first blow and grows heavier with every turn it is kept. Resolve and a vowblade; keep your word until nothing moves you, or break it over somebody.'),
  ('Two people in one body, the Day and the Night, each with a health bar of its own. Spirit and a twinblade; let whoever is needed step out, and fall only when both have fallen.', 'Двоє в одному тілі, День і Ніч, у кожної душі своя смуга здоров’я. Дух і двоклинок; випускай ту, яка зараз потрібна, і падай лише тоді, коли впали обидві.', 'Two people in one body, the Day and the Night, each with a health bar of its own. Spirit and a twinblade; let whoever is needed step out, and fall only when both have fallen.'),
  ('Tells everybody else when. Strength and a banner spear; shout an order between two blows, stand by your banner while it grows, or write down three turns and make them come true.', 'Каже всім іншим, коли бити. Сила і спис зі стягом; викрикуй накази між ударами, тримайся свого стяга, поки він міцнішає, або запиши три ходи наперед і зроби так, щоб вони справдилися.', 'Tells everybody else when. Strength and a banner spear; shout an order between two blows, stand by your banner while it grows, or write down three turns and make them come true.'),
  ('Knows what is coming and has bet on it. Spirit and a deck of cards; play from a hand of three, lay a card face down and say what the foe will do next. If you are right, it hurts.', 'Знає, що буде, і вже на це поставив. Дух і колода карт; грай із руки в три карти, клади карту сорочкою догори й кажи, що ворог зробить далі. Якщо вгадаєш, буде боляче.', 'Knows what is coming and has bet on it. Spirit and a deck of cards; play from a hand of three, lay a card face down and say what the foe will do next. If you are right, it hurts.'),
  ('Has been dead and did not think much of it. Vitality and a grave spade; step out of your body and fight as a ghost for as long as your candles burn, and let the blows go right through you.', 'Має за плечима смерть і не бачить у ній нічого особливого. Витривалість і заступ; виходь із тіла й бийся привидом, поки горять твої свічки, а удари хай проходять крізь тебе.', 'Has been dead and did not think much of it. Vitality and a grave spade; step out of your body and fight as a ghost for as long as your candles burn, and let the blows go right through you.'),
  ('Found a pen in the middle of the Combo book, where the pages were empty. Intellect and a very long quill; you have no skills at all until you write them yourself, and then nobody else has them.', 'Хтось, хто знайшов перо посередині Книги комбо, де сторінки порожні. Інтелект і дуже довге перо; умінь у тебе немає зовсім, доки ти їх не напишеш, і тоді їх немає більше ні в кого.', 'Found a pen in the middle of the Combo book, where the pages were empty. Intellect and a very long quill; you have no skills at all until you write them yourself, and then nobody else has them.'),
  ('Has time, and spends it. Intellect and the hand of a tower clock; take back the turns that went badly, stop everything for a moment, or borrow a turn from later and hope that later never comes.', 'Має час і витрачає його. Інтелект і стрілка баштового годинника; відмотуй невдалі ходи, спиняй усе на мить або позичай хід у майбутнього й сподівайся, що воно не настане.', 'Has time, and spends it. Intellect and the hand of a tower clock; take back the turns that went badly, stop everything for a moment, or borrow a turn from later and hope that later never comes.'),
  ('Builds things that hit for you. Dexterity and a crossbow; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.', 'Будує речі, що б’ють замість тебе. Вправність і арбалет; машини, що ростуть деталь за деталлю, або склянки з усім, що лишилося, і котел, якому до «забагато» завжди бракує одного вміння.', 'Builds things that hit for you. Dexterity and a crossbow; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.'),
  ('Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade or a trident in hand it is your attack too: +1.5 a point, with a twinblade half of that.', 'Кожне очко: +0,3% ухилення, +0,6% швидкості атаки та +0,25% шансу вдарити двічі. З ланцюговим лезом або тризубом у руках це ще й твоя атака: +1,5 за очко, з двоклинком удвічі менше.', 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade or a trident in hand it is your attack too: +1.5 a point, with a twinblade half of that.'),
  ('Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point, with a quill half of that.', 'Кожне очко: +4 мани, +0,05% твоєї мани назад щоходу в бою, а твої власні лікування й щити сильніші на 0,4%. З двоклинком або колодою карт у руках це ще й твоя атака: +1,5 за очко, а з пером половина цього.', 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point, with a quill half of that.'),
  ('Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance. With a grave spade in hand it is your attack too: +1.5 a point.', 'Кожне очко: +10 здоров’я й трохи більше відновлення здоров’я щоходу в бою. Кожні 2 очки: +1 броні. Також підвищує опір отруті. З заступом у руках це ще й твоя атака: +1,5 за очко.', 'Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance. With a grave spade in hand it is your attack too: +1.5 a point.'),
  ('Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often. With a vowblade in hand it is your attack too: +1.5 a point.', 'Підвищує твій опір шкоді від вогню, холоду, блискавки, темряви й таємної магії, а також стійкість: кровотечі, опіки, отрута й реви діють на тебе слабше, а печаті й запаморочення ти скидаєш частіше. З мечем клятви в руках це ще й твоя атака: +1,5 за очко.', 'Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often. With a vowblade in hand it is your attack too: +1.5 a point.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0337 migration'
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

-- Error codes (158)
with t(k, uk, src) as (values
  ('l_advance_go', 'Ти просуваєшся ({0} {1} до кінця).', 'You advance ({0} {1} to go).'),
  ('l_ambush_lv_leaps_at', 'Засідка! {0}{1} (рів. {2}) кидається на тебе.', 'Ambush! {0}{1} (lv {2}) leaps at you.'),
  ('l_answer', 'Ти відповідаєш: {0}! {1}', 'You answer: {0}! {1}'),
  ('l_answer_ally', '{0} відповідає за тебе: {1}! {2}', '{0} answers for you: {1}! {2}'),
  ('l_answer_back', 'Ти опиняєшся осторонь. Кроків між вами: {0}.', 'You land out of the way. Steps between you: {0}.'),
  ('l_answer_heal', 'Ти відновлюєш {0} ОЗ.', 'You recover {0} HP.'),
  ('l_answer_mana', 'Ти відновлюєш {0} мани.', 'You recover {0} mana.'),
  ('l_answers_blow_for', '{0} відповідає на твій удар: {1}{2}.', '{0} answers your blow for {1}{2}.'),
  ('l_answer_shield', 'Навколо тебе стоїть щит на {0}.', 'A shield of {0} stands around you.'),
  ('l_are_bleeding_turn_for', 'Ти стікаєш кров’ю: {0} за хід протягом 3 ходів.', 'You are bleeding: {0} a turn for 3 turns.'),
  ('l_are_dazed_no_attack', 'Тебе приголомшено: наступного ходу не вийде ні атакувати, ні вжити вміння.', 'You are dazed: no attack or skill on your next turn.'),
  ('l_are_hexed_take_20', 'На тебе накладено прокляття: ти отримуєш на 20% більше шкоди протягом 3 ходів.', 'You are hexed: you take 20% more damage for 3 turns.'),
  ('l_are_poisoned_turn_for', 'Тебе отруєно{0}: {1} за хід протягом 4 ходів.', 'You are poisoned{0}: {1} a turn for 4 turns.'),
  ('l_are_set_alight_turn', 'Тебе охопило полум’я: {0} за хід протягом 3 ходів.', 'You are set alight: {0} a turn for 3 turns.'),
  ('l_armor_holds_again', 'Твої обладунки знову витримують удар.', 'Your armor holds again.'),
  ('l_armor_torn_open_30', 'Твої обладунки пробито: фізичний опір зменшено на 30% на 3 ходи.', 'Your armor is torn open: 30% less physical resistance for 3 turns.'),
  ('l_attacks_dodge', '{0} атакує. Ти ухиляєшся.', '{0} attacks. You dodge.'),
  ('l_behind_guard_purse_stays', 'Під захистом твій гаманець лишається закритим.', 'Behind your guard, your purse stays shut.'),
  ('l_behind_shield_read_from', 'Прикрившись щитом, ти читаєш фоліант (+{0} мани).', 'Behind your shield you read from your tome (+{0} mana).'),
  ('l_behind_shields_catch_breath', 'За щитами ти переводиш подих (+{0} мани).', 'Behind your shields you catch your breath (+{0} mana).'),
  ('l_bind_wounds_hp', 'Ти перев’язуєш рани (+{0} ОЗ).', 'You bind your wounds (+{0} HP).'),
  ('l_bleed_for', 'Ти втрачаєш {0} здоров’я через кровотечу.', 'You bleed for {0}.'),
  ('l_blow_stuns', 'Твій удар приголомшує ворога: {0}.', 'Your blow stuns {0}.'),
  ('l_boiler_bursts', 'Котел вибухає! Це коштує тобі {0} ОЗ.', 'The boiler bursts! It costs you {0} HP.'),
  ('l_braced_behind_guard_keep', 'Під захистом ти зберігаєш ясність розуму.', 'Braced behind your guard, you keep your wits.'),
  ('l_burn_for', 'Ти палаєш: {0}.', 'You burn for {0}.'),
  ('l_burns_away_mana', 'Полум’я випалює {0} твоєї мани.', 'It burns away {0} of your mana.'),
  ('l_bursts_apart_in_spray', 'Твоя істота ({0}) розлітається на друзки, розсипаючи кістки.', 'Your {0} bursts apart in a spray of bone.'),
  ('l_bursts_as_dies_tears', '{0} вибухає під час смерті й відбирає в тебе {1} ОЗ.', '{0} bursts as it dies and tears {1} HP from you.'),
  ('l_channel_through_grimoires_mana', 'Ти спрямовуєш силу через свої гримуари (+{0} мани).', 'You channel through your grimoires (+{0} mana).'),
  ('l_charge_in_on', 'Ти кидаєшся на ворога: {0}.', 'You charge in on {0}.'),
  ('l_close_in_on', 'Ти підходиш ближче до ворога: {0}.', 'You close in on {0}.'),
  ('l_closes_in_can_reach', '{0} наближається. Тепер воно може дістати тебе.', '{0} closes in. It can reach you now.'),
  ('l_coin_burn', 'Остання свічка блимає. Ти платиш їй Монетою (лишилося {0}).', 'The last candle flickers. You pay it with a Coin ({0} left).'),
  ('l_coin_take', 'Ти забираєш своє: Монети {0} і +{1} ОЗ.', 'You collect what you are owed: Coins {0}, and +{1} HP.'),
  ('l_combo_first', 'До тебе ніхто в Торнвейлі не проводив комбо «{0}». Твоє ім’я вписано в книгу.', 'Nobody in Thornvale has landed {0} before you. Your name goes into the book.'),
  ('l_combo_new', 'Нова сторінка у твоїй Книзі комбо: {0} (знайдено: {1}).', 'A new page in your Combo book: {0} ({1} found).'),
  ('l_combo_swing', 'Розряд несе тебе далі: ще одна атака цього ходу.', 'The jolt carries you on: one more attack this turn.'),
  ('l_defend', 'Ти захищаєшся.', 'You defend.'),
  ('l_devours_hp_from_wound', '{0} поглинає {1} ОЗ із твоєї рани.', '{0} devours {1} HP from your wound.'),
  ('l_echo_borrow', '{0}: ти робиш те саме, що й воно. {1}.', '{0}: you do what it does. {1}.'),
  ('l_fall', 'Ти падаєш.', 'You fall.'),
  ('l_fall_back_apart', 'Ти відступаєш ({0} {1} між вами).', 'You fall back ({0} {1} apart).'),
  ('l_feed_soul_power_turn', 'Ти живиш його {0} душами{1}: +{2}% сили, +{3} ходи{4}.', 'You feed it {0} soul{1}: +{2}% power, +{3} turn{4}.'),
  ('l_flanks_for', '{0} атакує тебе з флангу: {1}{2}{3}{4}.', '{0} flanks you for {1}{2}{3}{4}.'),
  ('l_for', '{0} {1} тебе: {2}{3}{4}{5}{6}{7}.', '{0} {1} you for {2}{3}{4}{5}{6}{7}.'),
  ('l_ghost_breath', 'Подиху стане ще на одне життя. Твоє тіло встає з {0} ОЗ і новим шрамом.', 'Enough Breath for one more life. Your body gets up with {0} HP and a new scar.'),
  ('l_ghost_cross', 'Гасне свічка. На мить {0} опиняється з тобою на тому боці й не знає, куди подіти руки.', 'A candle goes out. For a moment {0} is over there with you, and does not know what to do with its hands.'),
  ('l_ghost_dark', 'Гасне остання свічка. Ти знову в тілі.', 'The last candle goes out. You are back in your body.'),
  ('l_ghost_fell', 'Твоє тіло падає. Ти ні.', 'Your body falls. You do not.'),
  ('l_ghost_held', 'Гасне остання свічка. Хтось ставить тебе на ноги: ти знову в тілі, з 1 ОЗ.', 'The last candle goes out. Somebody pulls you to your feet: you are back in your body, with 1 HP.'),
  ('l_ghost_in', 'Ти повертаєшся в тіло. Воно тим часом вистигло.', 'You step back into your body. It has gone cold in the meantime.'),
  ('l_ghost_kill', 'Хтось іде, і ти займаєш його місце в черзі: твоє тіло встає з {0} ОЗ.', 'Something leaves, and you take its place in the queue: your body gets up with {0} HP.'),
  ('l_ghost_mend', 'Твоє тіло глибоко зітхає без тебе (+{0} ОЗ).', 'Your body takes a deep breath without you (+{0} HP).'),
  ('l_ghost_out', 'Ти виходиш із тіла. Воно лишається стояти й має здивований вигляд.', 'You step out of your body. It stays where it is and looks surprised.'),
  ('l_ghost_through', '{0} б’є, і удар проходить крізь тебе.', '{0} strikes, and the blow goes right through you.'),
  ('l_gi_dark', '{0} ковтає світло. Два ходи ти б’єш по тінях: на {1}% менше шкоди.', '{0} swallows the light. For two turns you strike at shadows: {1}% less damage.'),
  ('l_heart', '{0} у твоїй зброї спалахує, шкода: {1}{2}{3}.', '{0} in your weapon flares up: {1}{2}{3}.'),
  ('l_heart_opens', '{0} у твоїй зброї спалахує, шкода: {1}{2}{3}. {4}: стан «{5}».', '{0} in your weapon flares up: {1}{2}{3}. {4} is left {5}.'),
  ('l_its_thorned_hide_tears', 'Його шипаста шкура завдає тобі {0} шкоди.', 'Its thorned hide tears you for {0}.'),
  ('l_lets_out_chilling_roar', '{0} видає моторошний рев: ти завдаватимеш на {1}% менше шкоди протягом 2 ходів.', '{0} lets out a chilling roar: you deal {1}% less damage for 2 turns.'),
  ('l_loses_its_nerve_bolts', '{0} втрачає самовладання й тікає. Воно забирає твою нагороду із собою.', '{0} loses its nerve and bolts. It takes your reward with it.'),
  ('l_lunges_from_flank_dodge', '{0} кидається на тебе з флангу. Ти ухиляєшся.', '{0} lunges from the flank. You dodge.'),
  ('l_lv_answers_call_circles', '{0} (рівень {1}) відгукується на поклик і заходить тобі у фланг.', '{0} (lv {1}) answers the call and circles to the flank.'),
  ('l_lv_blocks_path', '{0}{1} (рівень {2}) перегороджує тобі шлях.', '{0}{1} (lv {2}) blocks your path.'),
  ('l_lv_rises_before', '{0} (рівень {1}) постає перед тобою.', '{0} (lv {1}) rises before you.'),
  ('l_machine_fit', 'Твої машини отримують по деталі, і всі вм’ятини вирівняно.', 'Your machines get a part each, and all their dents are out.'),
  ('l_magic_save', 'Тут мала б бути смерть. Щось на тобі каже «ні»: ти стоїш, маючи {0} здоров’я.', 'You should be dead. Something you wear says no: you stand at {0} HP.'),
  ('l_mends_hp', '{0} зцілює тебе (+{1} ОЗ).', '{0} mends you (+{1} HP).'),
  ('l_moon_full', 'Місяць повний. Він дивиться на тебе й чекає.', 'The Moon is full. It looks at you and waits.'),
  ('l_oath_broken', '{0} Твою клятву порушено: {1}. Це коштує тобі {2} ОЗ.', '{0} Your oath is broken: {1}. It costs you {2} HP.'),
  ('l_oath_mends', 'Твоє слово тримає тебе на ногах (+{0} ОЗ).', 'Your word holds you up (+{0} HP).'),
  ('l_oath_sworn', 'Ти складаєш клятву, {0}: «{1}»', 'You swear an oath, {0}: "{1}"'),
  ('l_oath_word', 'Слово честі: цього й наступного ходу Вага важить удвічі, і ніщо не порушить твоєї клятви.', 'By your word: every Weight counts double, and nothing can break your oath this turn and the next.'),
  ('l_order_strike_me', 'Бий! Ніхто не чекає, доки ти договориш.', 'Strike! Nobody waits for the end of the word.'),
  ('l_order_strike_pet', 'Бий! Одразу б’ють усі, хто йде за тобою.', 'Strike! Everybody who follows you goes at once.'),
  ('l_page_rewrite', 'Ти викреслюєш «{0}» і пишеш зверху «{1}».', 'You cross out {0} and write {1} over it.'),
  ('l_page_strike', 'Ти проводиш одну довгу червону лінію: {0}. Правок: {1}. Ворог забуває, що саме збирався зробити.', 'You draw one long red line through {0}. Corrections: {1}. It forgets what it was about to do.'),
  ('l_party_away', '{0} не з вами. На цього героя більше ніхто не чекає: діє інстинкт, доки герой не повернеться.', '{0} is away. Nobody waits for them any more: instinct plays until they are back.'),
  ('l_party_faces_lv', 'Твій загін з {0} учасників протистоїть {1}{2} (рівень {3}){4}.', 'Your party of {0} faces {1}{2} (lv {3}){4}.'),
  ('l_pay_hp_in_blood', 'Ти платиш {0} ОЗ кров’ю.', 'You pay {0} HP in blood.'),
  ('l_poison_eats_at_for', 'Отрута завдає тобі {0} шкоди.', 'Poison eats at you for {0}.'),
  ('l_reaches_party', '{0} дістає {1} {2} твого загону.', '{0} reaches {1} {2} of your party.'),
  ('l_recover_hp', 'Ти відновлюєш {0} ОЗ.', 'You recover {0} HP.'),
  ('l_regrowth_mends_hp', 'Відновлення зцілює тебе (+{0} ОЗ).', 'Regrowth mends you (+{0} HP).'),
  ('l_resolve_holds_shake_off', 'Твоя сила волі перемагає: цей ефект більше не діє.', 'Your resolve holds: you shake it off.'),
  ('l_retribution_own_blow_thrown', 'Відплата: {0} твого власного удару повертається проти тебе.', 'Retribution: {0} of your own blow is thrown back at you.'),
  ('l_roots_drink_deep_hp', 'Твоє коріння глибоко пускає соки (+{0} ОЗ).', 'Your roots drink deep (+{0} HP).'),
  ('l_sea_away', 'Ти відходиш далі.', 'You pull away.'),
  ('l_sea_close', 'Ти підходиш ближче.', 'You close in.'),
  ('l_sea_d_apart', 'Ти і {0} губите одне одного з очей.', 'You and {0} lose sight of each other.'),
  ('l_sea_d_cling', 'Вони хочуть піти, а ти не відстаєш.', 'They try to leave, and you stay beside them.'),
  ('l_sea_d_clung', 'Ти хочеш піти, а вони не відстають.', 'You try to leave, and they stay beside you.'),
  ('l_sea_d_cut', 'Летять гаки, і твої абордажники перерізають усі канати.', 'Hooks fly, and your boarders cut every rope.'),
  ('l_sea_d_free', 'Твої абордажники перерізають канати: корабель вільний.', 'Your boarders cut the ropes: the ship is free.'),
  ('l_sea_d_hook_cut', 'Твої гаки летять, і їхні абордажники перерізають усі канати.', 'Your hooks fly, and their boarders cut every rope.'),
  ('l_sea_d_hooked', 'Гаки вгризаються у твій борт: вони тримають корабель.', 'Hooks bite into your rail: they hold the ship.'),
  ('l_sea_d_side', 'Вони стають до тебе бортом.', 'They turn the side to you.'),
  ('l_sea_d_slip', 'Вони вислизають, перш ніж твої абордажники встигають стрибнути.', 'They slip away before your boarders can jump.'),
  ('l_sea_d_struck', '{0} спускає прапор. Що зможеш забрати, те твоє.', '{0} strikes her flag. What you can carry is yours.'),
  ('l_sea_d_sunk', '{0} лягає на бік. Частина того, що падає за борт, твоя.', '{0} lies on her side. Part of what falls overboard is yours.'),
  ('l_sea_d_taken', 'Твої люди тримають палубу корабля {0}. Що зможеш забрати, те твоє.', 'Your people hold the deck of {0}. What you can carry is yours.'),
  ('l_sea_d_threw', 'Ти скидаєш їх назад за борт. Канати перерізано, і кораблі розходяться.', 'You throw them back over the rail. The ropes are cut, and the ships drift apart.'),
  ('l_sea_d_wall', 'На тебе там чекали: ти втрачаєш матросів, {0}.', 'They were waiting for you: {0} of your people do not come back over the rail.'),
  ('l_sea_f_board', 'Вони перестрибують на твою палубу!', 'They swing over to your deck!'),
  ('l_sea_f_breach', 'Воно вистрибує з води й падає поруч із тобою.', 'It leaps out of the water and comes down beside you.'),
  ('l_sea_f_chain', 'Ланцюги виють крізь твої вітрила.', 'Chain shot howls through your sails.'),
  ('l_sea_f_dive', 'Воно пірнає. Твій наступний залп влучить здебільшого у воду.', 'It dives. Your next volley will hit mostly water.'),
  ('l_sea_f_grape', 'Картеч змітає твою палубу.', 'Grapeshot sweeps your deck.'),
  ('l_sea_f_ink', 'Усюди чорнило. Твій наступний залп піде повз.', 'Ink everywhere. Your next volley will go wide.'),
  ('l_sea_fled', 'Ти зникаєш за обрієм. Без здобичі, зате й без лиха.', 'You slip over the horizon. No loot, and nothing worse either.'),
  ('l_sea_f_maw', 'Він роззявляє пащу, і море заливається туди, і ти разом з ним. Якось ти таки вибираєшся, між двома зубами.', 'It opens its mouth, and the sea runs in, and you with it. You come out again, somehow, between two teeth.'),
  ('l_sea_f_round', 'Увесь їхній борт гримить у твій корпус.', 'Their whole side goes off at your hull.'),
  ('l_sea_f_shell', 'Воно ховає все в панцир. Твій наступний залп буде здебільшого гучним.', 'It pulls everything into its shell. Your next volley will mostly make noise.'),
  ('l_sea_f_sing', 'Воно співає. Половина твоїх матросів стоїть біля борту й слухає.', 'It sings. Half of your sailors stand at the rail and listen.'),
  ('l_sea_f_stuck', 'Вони хочуть тікати, але твої канати тримають.', 'They want to run, but your ropes hold.'),
  ('l_sea_keep_up', 'У них більше вітрил, ніж у тебе, і вони не відстають.', 'They have more sail than you, and they keep up.'),
  ('l_sea_lost_crew', 'Твоя команда −{0}.', 'You lose {0} crew.'),
  ('l_sea_lost_hull', 'Твій корпус −{0}.', 'You lose {0} hull.'),
  ('l_sea_lost_sails', 'Твої вітрила −{0}.', 'You lose {0} sails.'),
  ('l_sea_rags', 'Твої вітрила подерті. Корабель не слухається стерна.', 'Your sails are in rags. The ship does not answer the helm.'),
  ('l_sea_repel', 'Вони перестрибують, а твої абордажники вже чекають: вони втрачають матросів, {0}.', 'They swing over, and your boarders are waiting: they lose {0} sailors.'),
  ('l_sea_side', 'Ти стаєш до них бортом.', 'You turn the side to them.'),
  ('l_sea_storm', 'Ти перестрибуєш на корабель: {0}. {1} (рів. {2}) вже чекає на тебе.', 'You swing over to {0}. {1} (lv {2}) is waiting for you.'),
  ('l_sea_struck', '{0} спускає прапор. Увесь вантаж твій, і корабель теж.', '{0} strikes her flag. The whole cargo is yours, and the ship too.'),
  ('l_sea_sunk', '{0} іде на дно. Ти виловлюєш половину вантажу.', '{0} goes down. You fish half of her cargo out of the water.'),
  ('l_sea_taken', 'Твої абордажники беруть палубу, а з нею корабель і весь вантаж.', 'Your boarders take the deck, and with it the ship and the whole cargo.'),
  ('l_sea_tied', 'Ти тягнеш, але канати тримають.', 'You pull, but the ropes hold.'),
  ('l_sea_weave', 'Ти петляєш між хвилями.', 'You weave through the waves.'),
  ('l_skills_are_sealed_for', 'Твої вміння заблоковано до наступного ходу.', 'Your skills are sealed for your next turn.'),
  ('l_slip_away_into_thorns', 'Ти зникаєш серед колючих заростей.', 'You slip away into the thorns.'),
  ('l_snatches_gold_from_purse', 'Воно викрадає {0} золота з твого гаманця. Переможи в бою, щоб повернути його.', 'It snatches {0} gold from your purse. Win the fight to get it back.'),
  ('l_strength_returns', 'До тебе повертається сила.', 'Your strength returns.'),
  ('l_suffers_from_lingering_spell', 'Воно отримує {0}{1} шкоди від твого тривалого закляття{2}.', 'It suffers {0}{1} from your lingering spell{2}.'),
  ('l_take_anchor', 'Ти береш якір. А тоді відпускаєш, високою дугою.', 'You pick up an anchor. Then you let go of it, in a high arc.'),
  ('l_take_barrel', 'Ти відкорковуєш барильце. Там ром. Був ром.', 'You open the barrel. It is rum. It was rum.'),
  ('l_take_bell', 'Ти б’єш у судновий дзвін. {0} забуває про свій намір і шукає очима корабель.', 'You ring the ship''s bell. {0} forgets what it was about to do and looks for the ship.'),
  ('l_take_boot', 'Один чобіт. Ти його кидаєш. Море сміється і трохи прибуває.', 'One boot. You throw it. The sea laughs and swells a little.'),
  ('l_take_bottle', 'У пляшці лист. Там написано: поквапся. Твої вміння готові на 2 ходи раніше.', 'There is a message in the bottle. It says: hurry up. Your skills are ready 2 turns sooner.'),
  ('l_take_chest', 'Скриня замкнена. Ти однаково її відчиняєш. Там повно чогось синього, і тобі одразу легшає.', 'The chest is locked. You open it anyway. It is full of something blue, and you feel much better.'),
  ('l_take_net', 'Ти кидаєш стару сіть. {0} б’є слабше протягом 2 ходів.', 'You throw the old net. {0} hits softer for 2 turns.'),
  ('l_thorns_tear_for', 'Твої шипи завдають йому {0} шкоди.', 'Your thorns tear it for {0}.'),
  ('l_tide_call_in', 'Ти кличеш, і вода приходить. Приплив.', 'You call, and the water comes. It is high tide.'),
  ('l_tide_call_out', 'Ти махаєш їй, щоб ішла, і вода йде. Відплив.', 'You wave it away, and the water goes. It is low tide.'),
  ('l_tide_heal', 'Вона забирає твої рани (+{0} ОЗ).', 'It takes your wounds along (+{0} HP).'),
  ('l_tide_spring', 'Ти відчиняєш шлюз, і Місяць тягне. Вода стоїть вище, ніж їй дозволено.', 'You open the gate, and the Moon pulls. The water stands higher than it is allowed to.'),
  ('l_try_run_but_cuts', 'Ти намагаєшся втекти, але воно перерізає тобі шлях.', 'You try to run, but it cuts you off.'),
  ('l_undying_refuse_fall_souls', 'Невмирущість: ти відмовляєшся падати. {0} душ палають, утримуючи тебе в цьому світі (+{1} ОЗ).', 'Undying: you refuse to fall. {0} souls burn to hold you here (+{1} HP).'),
  ('l_use_hp', 'Ти використовуєш {0} (+{1} ОЗ{2}).', 'You use a {0} (+{1} HP{2}).'),
  ('l_wait', 'Ти чекаєш.', 'You wait.'),
  ('l_wears_off', 'Дія твого ефекту «{0}» завершується.', 'Your {0} wears off.'),
  ('l_web_cds', 'Ти переводиш подих: твої вміння будуть готові раніше.', 'You catch your breath: your skills are ready sooner.'),
  ('l_web_gift_both', 'Сила повертається до тебе: +{0} здоров’я, +{1} мани.', 'Strength comes back to you: +{0} HP, +{1} mana.'),
  ('l_web_gift_hp', 'Сила повертається до тебе: +{0} здоров’я.', 'Strength comes back to you: +{0} HP.'),
  ('l_web_gift_mana', 'Сила повертається до тебе: +{0} мани.', 'Strength comes back to you: +{0} mana.'),
  ('l_web_shield', 'Тебе вкриває щит на {0}.', 'A shield of {0} closes around you.'),
  ('l_web_start_mark', 'Мить обрано вдало: {0} починає зі станом «Втрата рівноваги».', 'You chose your moment: {0} starts Off balance.'),
  ('l_web_start_shield', 'Ти входиш у бій за щитом на {0}.', 'You walk in behind a shield of {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0337 migration'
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

-- Game content (27)
with t(k, uk, src) as (values
  ('"Breathing? Good. Up you get." The scarred man who dragged you out of the surf wears the grey cloak of the Hearthmoor Watch. "Captain Brannoc. You came off the Gull, then. Nobody else did." Rats are already picking through what the sea left, and gulls are fighting them for it. "Show me you can hold a blade, and I will show you a fire." Win two fights here at the wreck: attack, defend when a monster gathers itself for a heavy blow, and take what they drop. Then climb the cliff path to the town and find the captain at the Watch house.', '«Дихаєш? Добре. Вставай». Чоловік зі шрамами, що витяг тебе з прибою, носить сірий плащ Гартмурської Варти. «Капітан Браннок. Отже, ти з «Чайки». Більше ніхто не вцілів». Щури вже нишпорять у тому, що лишило море, а чайки б’ються з ними за здобич. «Покажи, що вмієш тримати клинок, і я покажу тобі вогонь». Виграй два бої тут, біля уламків: атакуй, захищайся, коли монстр готує важкий удар, і забирай здобич. Потім піднімися стежкою на скелю до міста й знайди капітана у Вартівні.', '"Breathing? Good. Up you get." The scarred man who dragged you out of the surf wears the grey cloak of the Hearthmoor Watch. "Captain Brannoc. You came off the Gull, then. Nobody else did." Rats are already picking through what the sea left, and gulls are fighting them for it. "Show me you can hold a blade, and I will show you a fire." Win two fights here at the wreck: attack, defend when a monster gathers itself for a heavy blow, and take what they drop. Then climb the cliff path to the town and find the captain at the Watch house.'),
  ('"You cannot face the Thorn in a wet shirt." A jerkin from the Gull''s cargo washed up with you. Open your bag on the Hero page and put it on, and keep your bandages on your belt: the belt is what you reach for in a fight.', '«З Терном не воюють у мокрій сорочці». Разом із тобою на берег винесло куртку з вантажу «Чайки». Відкрий сумку на сторінці «Герой» і вдягни її, а бинти тримай на поясі: саме до пояса тягнеться рука в бою.', '"You cannot face the Thorn in a wet shirt." A jerkin from the Gull''s cargo washed up with you. Open your bag on the Hero page and put it on, and keep your bandages on your belt: the belt is what you reach for in a fight.'),
  ('"The Watch needs more than another sword arm." In the Class Masters district, every trainer takes one kind of hero, and any of them will take you today. If you have not joined one yet, take a trainer''s initiation and become one of them.', '«Варті потрібна не лише ще одна рука з мечем». У кварталі «Майстри класів» кожен наставник бере свій тип героя, і будь-хто з них візьме тебе вже сьогодні. Якщо класу ще немає, пройди посвяту в наставника і стань одним із них.', '"The Watch needs more than another sword arm." In the Class Masters district, every trainer takes one kind of hero, and any of them will take you today. If you have not joined one yet, take a trainer''s initiation and become one of them.'),
  ('"Hearthmoor feeds whoever stands a watch." The captain sends you to the market. The Junk Dealer buys anything, even salt-soaked trinkets. Sell something to the Junk Dealer or at a shop.', '«Гартмур годує кожного, хто стоїть на варті». Капітан посилає тебе на ринок. Лахмітник купує будь-що, навіть просолені дрібнички. Продай щось Лахмітникові або в крамниці.', '"Hearthmoor feeds whoever stands a watch." The captain sends you to the market. The Junk Dealer buys anything, even salt-soaked trinkets. Sell something to the Junk Dealer or at a shop.'),
  ('Sister Wren keeps the Watch''s old books. "You came from the mainland and you do not know why it burns? Sit." She tells it: Vael, the empire built around the Heartstone; the Thornfall forty years ago, when the stone cracked and the thorns came, the night the valley folk across the Sound still call the Waking; the Sundering, when six great houses fled outward and each crowned itself; and the Accord of Ashes, which gave the crater to no one and built Ashcross on its rim. "And Lord Aldric Vane, who rode into the briars to bargain with them and came out as the Briar King. Now he is waking, and the crowns are still fighting over the corpse." Grow strong enough to matter: reach level 3.', 'Сестра Рен береже старі книги Варти. «Ти з материка й не знаєш, чому він горить? Сідай». Вона розповідає: Ваель, імперія, збудована довкола Серцекаменю; Тернопад сорок років тому, коли камінь тріснув і прийшли терни, ніч, яку люди долини за протокою досі звуть Пробудженням; Розкол, коли шість великих домів розбіглися на всі боки й кожен коронував себе; і Попелова Угода, що не віддала кратер нікому й звела на його краю Попелохрестя. «І лорд Олдрік Вейн, що поїхав у терни торгуватися з ними й вийшов звідти Терновим королем. Тепер він прокидається, а корони досі б’ються над трупом імперії». Наберися сили, щоб щось важити: досягни 3 рівня.', 'Sister Wren keeps the Watch''s old books. "You came from the mainland and you do not know why it burns? Sit." She tells it: Vael, the empire built around the Heartstone; the Thornfall forty years ago, when the stone cracked and the thorns came, the night the valley folk across the Sound still call the Waking; the Sundering, when six great houses fled outward and each crowned itself; and the Accord of Ashes, which gave the crater to no one and built Ashcross on its rim. "And Lord Aldric Vane, who rode into the briars to bargain with them and came out as the Briar King. Now he is waking, and the crowns are still fighting over the corpse." Grow strong enough to matter: reach level 3.'),
  ('Seven ships dock in one morning: Kaldmark longships, a black-sailed Duskmere hulk, a Sunreach galley, a Varnholt ore barge, a living Covenant boat, a Valdremar warship and an Ashcross cutter. The Hearth Moot, the first meeting of all the powers in forty years, is called to forge a truce against the Thorn. Each envoy wants to see what you are made of: fight a friendly duel, send a letter or a parcel by mail, upgrade a weapon at the Smith, or hire a companion at the tavern. Do any two.', 'Одного ранку причалює сім кораблів: довгі кораблі Кальдмарка, чорновітрильний корабель Даскміра, галера Санріча, рудна баржа Варнгольта, живий човен Ковенанту, бойовий корабель Вальдремара й катер Попелохрестя. Вогнищеве Віче, перша за сорок років зустріч усіх сил, скликане, щоб скувати перемир’я проти Терну. Кожен посланець хоче побачити, яка в тобі сила: проведи дружню дуель, надішли лист чи посилку поштою, покращ зброю в Коваля або найми супутника в таверні. Зроби будь-які дві речі.', 'Seven ships dock in one morning: Kaldmark longships, a black-sailed Duskmere hulk, a Sunreach galley, a Varnholt ore barge, a living Covenant boat, a Valdremar warship and an Ashcross cutter. The Hearth Moot, the first meeting of all the powers in forty years, is called to forge a truce against the Thorn. Each envoy wants to see what you are made of: fight a friendly duel, send a letter or a parcel by mail, upgrade a weapon at the Smith, or hire a companion at the tavern. Do any two.'),
  ('The Moot opens in the Watch hall, and the thorns open with it: briars burst through the floor and a Briarsworn assassin strikes at the envoys, then flees into Mossy Hollow. Hunt it down. If it is too strong for you alone, press Call for help in the fight, or join another hero''s fight from the area. On the body lie tokens that each envoy reads as proof against a rival, and the truce dies before it is signed. "The Watch cannot keep you," Brannoc says. "When you are ready, go down to the harbour."', 'Віче відкривається в залі Вартівні, і разом із ним розкриваються терни: колючі пагони проламують підлогу, а терноприсяжний убивця нападає на посланців і тікає до Мохової Улоговини. Вистеж його. Якщо самотужки його не здолати, натисни в бою «Поклич на допомогу» або приєднайся до бою іншого героя з цієї місцини. На тілі лежать знаки, які кожен посланець читає як доказ проти суперника, і перемир’я помирає, так і не підписане. Браннок каже: «Варта не може тебе тримати. Як прийде твій час, спускайся до гавані».', 'The Moot opens in the Watch hall, and the thorns open with it: briars burst through the floor and a Briarsworn assassin strikes at the envoys, then flees into Mossy Hollow. Hunt it down. If it is too strong for you alone, press Call for help in the fight, or join another hero''s fight from the area. On the body lie tokens that each envoy reads as proof against a rival, and the truce dies before it is signed. "The Watch cannot keep you," Brannoc says. "When you are ready, go down to the harbour."'),
  ('Old Osric Harrow has run the harbour of Hearthmoor for thirty years. "Every envoy''s ship leaves on the evening tide, and there is a berth on each for a hero who has stood in the Moot. Choose the side you will serve: one of the six crowns, or the free city of Ashcross. You sail at once and land at the docks of its capital. Mark me: no ship comes back for you, and the lands of the other crowns charge strangers dearly at the border." Take the passage, then choose your banner here at the harbour.', 'Старий Осрік Гарроу тридцять років керує гаванню Гартмура. «Кожен корабель посланців відпливає з вечірнім припливом, і на кожному є місце для героя, що стояв на Вічі. Обери, кому служитимеш: одній із шести корон чи вільному місту Попелохрестя. Відпливеш одразу й зійдеш на пристані його столиці. Затям: жоден корабель по тебе не повернеться, а землі інших корон дорого беруть із чужинців на кордоні». Візьми переправу, а тоді обери свій стяг тут, у гавані.', 'Old Osric Harrow has run the harbour of Hearthmoor for thirty years. "Every envoy''s ship leaves on the evening tide, and there is a berth on each for a hero who has stood in the Moot. Choose the side you will serve: one of the six crowns, or the free city of Ashcross. You sail at once and land at the docks of its capital. Mark me: no ship comes back for you, and the lands of the other crowns charge strangers dearly at the border." Take the passage, then choose your banner here at the harbour.'),
  ('The thorns carry an old fire in their sap, and so does everything that feeds on them. Win three fights in Mossy Hollow and let me see if the ember takes to you.', 'У соку терня живе давній вогонь, і в усьому, що ним живиться, теж. Виграй три бої в Моховій Улоговині, і я побачу, чи прийме тебе жарина.', 'The thorns carry an old fire in their sap, and so does everything that feeds on them. Win three fights in Mossy Hollow and let me see if the ember takes to you.'),
  ('There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.', 'Усередині мохового жука є пружина. Ніхто не знає навіщо, а я вже й не питаю. Мені потрібні три. Іди по них і придивися, як жук розбирається. Хто бачить, як річ розбирається, той бачить, як вона складається. Решта то гвинти.', 'There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.'),
  ('Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.', 'Сідай, я знала, що ти прийдеш. Я кажу це всім, і всі приходять. Я Мадам Мабуть. Ти хочеш знати, що буде. Я теж. Щури з’їли мою найкращу карту, Сонце, і від вівторка всі мої ворожіння хмарні. Знайди чотирьох. За карту не хвилюйся, я намалюю іншу. Але дивися на щурів: перш ніж котрийсь стрибне, скажи собі, що він зробить. Вгадаєш, то приходь, і я дам тобі колоду. Не вгадаєш, теж приходь. З цього здебільшого й складається ремесло.', 'Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.'),
  ('Nobody sings about beetles. That is why you will. Crack three Moss Beetles in Mossy Hollow and bring me back something worth rhyming.', 'Про жуків ніхто не співає. Саме тому заспіваєш ти. Розколи трьох мохових жуків у Моховій Улоговині й принеси мені щось варте рими.', 'Nobody sings about beetles. That is why you will. Crack three Moss Beetles in Mossy Hollow and bring me back something worth rhyming.'),
  ('The Hollow is sick and the wood is angry. Win three fights in Mossy Hollow, and keep your ears open: something out there will teach you its shape.', 'Улоговина хвора, а ліс гнівається. Виграй три бої в Моховій Улоговині й добре слухай: щось там навчить тебе своєї подоби.', 'The Hollow is sick and the wood is angry. Win three fights in Mossy Hollow, and keep your ears open: something out there will teach you its shape.'),
  ('You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.', 'Ти зарано. Або я запізно. Я Оттилія Пізня, тож зазвичай друге. Сідай. Не туди, там четвер. Я тут наглядаю за годинами. Люди їх розкидають де попало, а хтось мусить підмітати. У великий годинник залізли жуки, і тепер у кожному дні два обіди. Я не проти, а от пекар проти. Прибери чотирьох. І поки працюєш, слухай. Якщо почуєш ту саму мить удруге й захочеш цього разу зробити краще, повертайся. А якщо хочеш, щоб усе швидше скінчилося, то Слідопити йдуть додому о п’ятій.', 'You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.'),
  ('Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.', 'Рівніше. Уже рівно? Тоді вище. Я Агата Гучна, а це моє військо. Дев’ять гусей. Ще жодної поразки, бо ніхто не наважувався. До їхньої кукурудзи внадилися щури. Прибери з поля п’ятьох, і кричи при цьому. Я хочу чути тебе аж звідси. Якщо горло дере, а ти всміхаєшся, повертайся, дам прапор. А якщо тобі ніяково, то Вартові далі по вулиці, і вони дуже тихі люди.', 'Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.'),
  ('Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.', 'Перемогти в бою може будь-хто. Мені треба, щоб на один із них хтось уважно подивився. Іди до Мохової Улоговини, переможи тричі й придивися, як вони це роблять: куди йде вага, що роблять ноги перед зубами. А тоді вертайся й зроби це зі мною.', 'Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.'),
  ('Before I teach you anything, show me you can stand in a fight and keep your breath. Win three fights in Mossy Hollow. Do not hurry. Hurry is how you lose.', 'Перш ніж я чогось тебе навчу, покажи, що вмієш вистояти в бою й не збити дихання. Виграй три бої в Моховій Улоговині. Не поспішай. Поспіх веде до поразки.', 'Before I teach you anything, show me you can stand in a fight and keep your breath. Win three fights in Mossy Hollow. Do not hurry. Hurry is how you lose.'),
  ('The dead are patient, and so must you be. Go to Mossy Hollow and put three Thornrats in the ground. Then come back and we will see if any of them get up again.', 'Мертві терплячі, тож май терпіння й ти. Іди до Мохової Улоговини й поклади в землю трьох тернощурів. Тоді повертайся, і побачимо, чи хтось із них устане.', 'The dead are patient, and so must you be. Go to Mossy Hollow and put three Thornrats in the ground. Then come back and we will see if any of them get up again.'),
  ('People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.', 'Люди стають там, де ти стоїш, і обіцяють мені місяць із неба. Місяць мені ні до чого. Мені треба, щоб на стежці поменшало на трьох тернощурів. Тож спершу скажи вголос: три. Тоді йди і зроби. Не два, бо втома. Не чотири, бо гордощі. Повертайся, коли сказане й зроблене зійдуться. Оце й уся наука. Решта така сама, тільки довша.', 'People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.'),
  ('The wisps in Mossy Hollow are the dead who lost their way. Go and win three fights there, give any wisp you meet its rest, and listen to what the quiet sounds like afterwards. Then come back and kneel.', 'Вогники в Моховій Улоговині це мертві, що збилися з дороги. Іди й виграй там три бої, даруй спокій кожному вогнику, якого зустрінеш, і послухай, як потім звучить тиша. Тоді повернися і стань на коліна.', 'The wisps in Mossy Hollow are the dead who lost their way. Go and win three fights there, give any wisp you meet its rest, and listen to what the quiet sounds like afterwards. Then come back and kneel.'),
  ('There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.', 'Стілець тут один, і сидимо ми на ньому по черзі. До вечора його займає Отто й лишає крихти. А я Ільза. Ні, це не фокус, і ні, поговорити з обома не вийде. Під підлогою завелися мохові жуки. З двома впорайся так, як завжди. А ще з двома так, як тобі й на думку б не спало. А тоді зверни увагу, хто це зробив. Якщо обидва рази та сама душа, приходь, я відправлю тебе до Вартових. Їм завжди бракує людей.', 'There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.'),
  ('A Warden stands where others run. Go to Mossy Hollow and break three Moss Beetles. They are slow and hard, like the work. Come back with your arms aching.', 'Вартовий стоїть там, де інші тікають. Іди до Мохової Улоговини й розбий трьох мохових жуків. Вони повільні й тверді, як і ця робота. Повертайся, коли болітимуть руки.', 'A Warden stands where others run. Go to Mossy Hollow and break three Moss Beetles. They are slow and hard, like the work. Come back with your arms aching.'),
  ('Farmer Thorne holds Eastmarch Farms. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', 'Ворог: Фермер Торн, край «Хутори Східного Пограниччя». Варта призначила ціну за цю голову. Шукай лігво, і краще не йди туди наодинці.', 'Farmer Thorne holds Eastmarch Farms. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.'),
  ('Old Hob Hollin holds Hollin Farm. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', 'Ворог: Старий Гоб Голлін, край «Голлінський Хутір». Варта призначила ціну за цю голову. Шукай лігво, і краще не йди туди наодинці.', 'Old Hob Hollin holds Hollin Farm. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.'),
  ('Quarry Boss Gresh holds The Old Quarry Road. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', 'Ворог: Бригадир кар''єру Греш, край «Шлях Старого Кар''єру». Варта призначила ціну за цю голову. Шукай лігво, і краще не йди туди наодинці.', 'Quarry Boss Gresh holds The Old Quarry Road. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.'),
  ('The Mill Wight holds Millbrook. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', 'Ворог: Млиновий Упир, край «Млиновий Струмок». Варта призначила ціну за цю голову. Шукай лігво, і краще не йди туди наодинці.', 'The Mill Wight holds Millbrook. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.'),
  ('Nine Geese and You', 'Дев’ять гусей і ти', 'Nine Geese and You')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0337 migration'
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
