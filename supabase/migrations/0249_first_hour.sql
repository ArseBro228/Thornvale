-- v0.34.2: a smoother first hour (found by playing the isle as a new hero).
-- 1. The roads between the five lands of Hearthmoor Isle took 31 to 35 minutes, and the beginner's story walks them
--    several times: about two hours of waiting before level 6. They take 2.5 to 3 minutes now. The long roads of the
--    big world keep their length, and nobody trades by caravan on the isle (one trade post, in Hearthmoor).
-- 2. "Choose your calling" comes right after the townsfolk (level 1) instead of after crafting (level 4), so most of
--    the isle is played with a class. Its reward moves with it: smaller there, the rest with the Gnawed Deep.
--    Heroes in the middle of the story lose nothing: a quest already taken or done stays, and an open one is offered.
-- 3. The two shelled level 1 monsters (Shingle Crab on the beach, Moss Beetle in the hollow) took about 19 turns for a
--    new hero, against 8 for a rat, and left them half dead: their shell takes 60% of the first blow of every turn, and
--    a new hero has one blow. Their HP is lower; the shell stays. Now about 12 turns.
--    The two bosses the main story asks for (the Mouth Guard at level 4, the Briarsworn Assassin at level 5) are smaller
--    too: with every point spent, arcanists, priests, monks and necromancers still lost 10 of 10 to the Mouth Guard at
--    level 4. All eight classes win most fights now, in 15 to 32 turns, with a third to half of their health left.
--    A hero who spends no points still loses; the next step card says so and does it.
-- 4. A class initiation asks for three wins instead of four to six: they are the same fight over again, still without a
--    class. Whoever has three already can hand it in.
-- 5. On the isle nothing ambushes a hero that is more than one level above them. The story sends level 3 and 4 heroes to
--    the Whisperwood, where a level 6 lynx jumped them (more often, the further below it they were) and won in 3 turns.
-- 6. "Gather 3 times" never counted a single press of Gather: the count was tied to a run that was still going, so only
--    x10, x50 and Auto-Gather moved it, once per look at the clock. Every finished try counts now, found or not (story,
--    errands and Royal Court tasks alike).
-- 7. The craft quest never counted an ordinary craft either, only one with an aimed rarity. Every finished piece counts
--    now, when the bench is done with it (story and Royal Court tasks alike).
-- 8. The thorn-wax seal gives a Copper Sickle: the next quest is gathering herbs, and bare hands find one in ten tries.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.ambush_pick_at(uuid, text, numeric, timestamptz)',
  '  if m.id is null then return null; end if;
',
  '  if m.id is null then return null; end if;
  if m.level > c.level + 1 and public.on_isle((select region from public.zones where id = z)) then return null; end if;   -- v0342: the beginners'' isle
');
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', 'then mon := public.road_ambusher(cur, r.id); end if;', 'then mon := public.road_ambusher(cur, r.id); end if;
  if mon is not null and public.on_isle(cur) and (c.level < 3 or (select mo.level from public.monsters mo where mo.id = mon) > c.level + 1) then mon := null; end if;   -- v0342
');
select pg_temp.patch('public.night_watch(uuid)', 'and mo.level <= c.level + 4',
  'and mo.level <= c.level + case when public.on_isle(z.region) then 1 else 4 end /* v0342 */');

-- Tries of the run before and after: the difference is what was done since.
select pg_temp.patch('public.gather_finish(uuid)', 'declare ok boolean; first boolean;', 'declare ok boolean; first boolean; tries0 int; /* v0342 */');
select pg_temp.patch('public.gather_finish(uuid)', '
begin
  for i in 1 .. 400 loop', '
begin
  select coalesce((ch.gather_run ->> ''tries'')::int, 0) into tries0 from public.characters ch where ch.id = cid and ch.action = ''gather'';   -- v0342
  for i in 1 .. 400 loop');
select pg_temp.patch('public.gather_finish(uuid)', '  if first then perform public.quest_do(cid, ''gather''); end if;',
  '  if tries0 is not null then   -- v0342: every finished try counts
    select coalesce((ch.gather_run ->> ''tries'')::int, 0) - tries0 into tries0 from public.characters ch where ch.id = cid;
    if tries0 > 0 then perform public.quest_do(cid, ''gather'', tries0); end if;
  end if;');

select pg_temp.patch('public.craft_finish(uuid, boolean)', '      perform set_config(''tv.craft_aim'', '''', true);
    exception', '      perform set_config(''tv.craft_aim'', '''', true);
      perform public.quest_do(cid, ''craft'', done);   -- v0342: what is made counts, aimed or not
    exception');
select pg_temp.patch('public.craft_start(text, integer, text)', '        perform public.quest_do(cid, ''craft'');
', '        -- v0342: craft_finish counts the work, when it is done
');

update public.region_roads
   set seconds = case when 'hearthmoor_vale' in (a, b) then 150 else 180 end
 where kind = 'road'
   and a in ('hearthmoor_vale', 'millbrook', 'eastmarch', 'hollin_farm', 'quarry_road')
   and b in ('hearthmoor_vale', 'millbrook', 'eastmarch', 'hollin_farm', 'quarry_road');

-- The order of the list: calling between the townsfolk (-138) and the market (-137); two quests cannot share a number.
update public.quests set sort = -141 where id = 'story_wreck';
update public.quests set sort = -140 where id = 'story_clothes';
update public.quests set sort = -139 where id = 'story_people';
update public.quests set requires = 'story_people', min_level = 1, sort = -138, reward_gold = 30, reward_xp = 100 where id = 'story_calling';
update public.quests set requires = 'story_calling' where id = 'story_market';
update public.quests set requires = 'story_craft', reward_gold = 90, reward_xp = 500 where id = 'story_deep';

update public.monsters set hp = 72 where id in ('shingle_crab', 'moss_beetle') and hp > 72;
update public.monsters set hp = 460, atk = 22, phase2 = phase2 || '{"hp": 0.85}' where id = 'dg_gnawed_deep_1_g';
update public.monsters set hp = 520, atk = 24, phase2 = phase2 || '{"hp": 0.85}' where id = 'briarsworn_assassin';

update public.quests set reward_item = 'tool_sickle_1' where id = 'story_seal' and reward_item is null;

update public.quests
   set need = 3,
       intro = regexp_replace(replace(intro, 'win four fights', 'win three fights'),
                              '\m(five|six) (Moss Beetles|Thornrats|fights)', 'three \2')
 where reward_class is not null and id like 'init\_%' and need > 3;
update public.character_quests cq set status = 'ready', progress = 3
  from public.quests q
 where q.id = cq.quest_id and q.reward_class is not null and q.id like 'init\_%' and cq.status = 'active' and cq.progress >= 3;

notify pgrst, 'reload schema';

drop function if exists pg_temp.patch(regprocedure, text, text);

-- @@ Ukrainian (written by scripts/l10n0249/gen.mjs)
with t(section, k, uk) as (values
  ('ui', 'Choose your class', 'Виберіть клас'),
  ('ui', 'The other portrait', 'Інший портрет'),
  ('ui', '🔄 Portrait', '🔄 Портрет'),
  ('ui', 'At level 10 you choose a path: {0}.{1}', 'На 10 рівні ви оберете шлях: {0}.{1}'),
  ('ui', 'First comes the initiation, {0}: {1} easy fights in Mossy Hollow.', 'Спершу посвята, {0}: легких боїв у Моховій Улоговині {1}.'),
  ('ui', 'Tap a class. You can change it later, but that costs a lot of gold.', 'Торкніться класу. Змінити його можна й згодом, але це коштує багато золота.'),
  ('ui', 'Pick a class', 'Оберіть клас'),
  ('ui', '🚶 Go to {0}{1}', '🚶 Іти сюди: {0}{1}'),
  ('ui', 'on Hearthmoor Isle. Its story teaches you the game step by step, up to level 6; then a ship takes you to the banner you choose, one way. Next you choose your race. Your class comes in the town, from one of its eight trainers.', 'на острові Гартмур. Його історія крок за кроком навчить вас грати, до 6 рівня; тоді корабель відвезе вас під стяг, який ви оберете, в один бік. Далі ви оберете расу. Клас дасть один із восьми тренерів у місті.'),
  ('ui', 'The eight classes', 'Вісім класів'),
  ('ui', '🚶 Walk there{0}', '🚶 Іти туди{0}'),
  ('ui', '🚶 Take me there{0}', '🚶 Відведіть мене туди{0}'),
  ('ui', '🚶 Take me there · {0}{1}', '🚶 Відведіть мене туди · {0}{1}'),
  ('ui', '▶ Play now', '▶ Грати зараз'),
  ('ui', 'Free, and no account needed. Save your hero with an email and password at any time, in Settings: without that, a hero cannot be reached again after logging out or from another device.', 'Безкоштовно й без облікового запису. Зберегти героя, додавши пошту й пароль, можна будь-коли в налаштуваннях: без цього до нього не повернутися після виходу чи з іншого пристрою.'),
  ('ui', 'I have a hero: log in', 'У мене є герой: увійти'),
  ('ui', 'New here? Play now without an account', 'Уперше тут? Грайте одразу, без облікового запису'),
  ('ui', 'Next step:', 'Наступний крок:'),
  ('ui', 'Next step', 'Наступний крок'),
  ('ui', 'Fold the next step', 'Згорнути наступний крок'),
  ('ui', '🚶 Go on to {0}', '🚶 Далі до місця: {0}'),
  ('ui', '🚶 On the way to {0}…', '🚶 Дорогою до місця: {0}…'),
  ('ui', 'You finish this leg and stop there', 'Ви дійдете цей відтинок і зупинитеся'),
  ('ui', 'You are on the move.', 'Ви в дорозі.'),
  ('ui', '🩹 Tend wounds', '🩹 Перев''язати рани'),
  ('ui', 'You are hurt ({0}% HP). Rest a minute first: wounds close by themselves.', 'Ви поранені ({0}% здоров''я). Спершу перепочиньте хвилину: рани гояться самі.'),
  ('ui', 'To spend:', 'Можна витратити:'),
  ('ui', 'Craft something at a bench or a workshop', 'Виготовте щось на верстаті чи в майстерні'),
  ('ui', 'Hear the steward out', 'Вислухайте намісника'),
  ('ui', 'Stop Auto-Battle first', 'Спершу зупиніть автобій'),
  ('ui', '⚔ Challenge {0}', '⚔ Викликати на бій: {0}'),
  ('ui', '⚔ Fight: {0}', '⚔ До бою: {0}'),
  ('ui', '🌿 Gather', '🌿 Збирати'),
  ('ui', 'You have a sickle in your bag. With it you find herbs five times as often as with bare hands.', 'У вашій сумці є серп. З ним трави трапляються вп''ятеро частіше, ніж голіруч.'),
  ('ui', '🛠 Equip: {0}', '🛠 Спорядити: {0}'),
  ('ui', 'The herb glade is safe ground. Each try takes about half a minute; found or not, it counts.', 'Трав''яна галявина безпечна. Кожна спроба триває близько пів хвилини й зараховується, навіть якщо нічого не знайдено.'),
  ('ui', 'The herb glade is safe ground. Each try takes about half a minute; found or not, it counts. With a Copper Sickle from the Toolmaker you find far more.', 'Трав''яна галявина безпечна. Кожна спроба триває близько пів хвилини й зараховується, навіть якщо нічого не знайдено. З мідним серпом від майстра інструментів знахідок буде значно більше.'),
  ('ui', 'Two herbs make five bandages. Gather in the herb glade until you have them.', 'З двох трав виходить п''ять бинтів. Збирайте на трав''яній галявині, доки не назбираєте.'),
  ('ui', 'You have what it takes to make this: {0}. The bench does the work; you may walk away once it is done.', 'У вас є все потрібне, щоб виготовити: {0}. Роботу зробить верстат; коли закінчить, можна йти.'),
  ('ui', '🔨 Make: {0}', '🔨 Виготовити: {0}'),
  ('ui', 'It is level {0} and you are level {1}: put on your best gear, take bandages, and call for help in the fight if it goes badly.', 'Його рівень {0}, а ваш {1}: вдягніть найкраще, візьміть бинти й кличте на допомогу, якщо в бою стане скрутно.'),
  ('ui', 'Attack each turn. When the monster gathers itself for a heavy blow, press Defend.', 'Атакуйте щоходу. Коли монстр готує важкий удар, натисніть «Захист».'),
  ('ui', 'On the Hero page, tap the empty Chest slot (or a piece in your bag, below) and press Equip.', 'На сторінці героя торкніться порожньої комірки для тулуба (або речі в сумці нижче) і натисніть «Спорядити».'),
  ('ui', 'Open the Hero page', 'Відкрити сторінку героя'),
  ('ui', 'Open the People tab of any place in town.', 'Відкрийте вкладку «Люди» в будь-якому місці міста.'),
  ('ui', '{0} is one of them. The People tab of every place lists who stands there.', 'Одна з таких людей: {0}. Вкладка «Люди» кожного місця показує, хто там стоїть.'),
  ('ui', 'Something you no longer need: your old weapon, for example. Press its price in the list below.', 'Щось уже непотрібне, наприклад стару зброю. Натисніть її ціну в списку нижче.'),
  ('ui', 'Bandages heal you in a fight, so they are a good first buy: press Buy in the list below. Any other shop counts too.', 'Бинти лікують у бою, тож це добра перша покупка: натисніть «Купити» в списку нижче. Будь-яка інша крамниця теж підійде.'),
  ('ui', 'Every win gives experience. So does every quest: people with a ❗ have work for you.', 'Кожна перемога дає досвід. Кожне завдання теж: у людей зі знаком ❗ є для вас робота.'),
  ('ui', 'Join your class: {0}', 'Приєднайтеся до класу: {0}'),
  ('ui', 'You have proved yourself. Your trainer hands you the weapon and the first skill of the class.', 'Ви показали себе. Тренер дасть вам зброю і першу навичку класу.'),
  ('ui', '🏛 Join: {0}', '🏛 Приєднатися: {0}'),
  ('ui', '🎭 Compare the eight classes', '🎭 Порівняти вісім класів'),
  ('ui', 'Take this initiation (a few easy fights in Mossy Hollow) and you join the class. Or look at the others first.', 'Візьміть цю посвяту (кілька легких боїв у Моховій Улоговині), і клас ваш. Або спершу гляньте на інші.'),
  ('ui', '🏛 Take: {0}', '🏛 Узяти: {0}'),
  ('ui', 'This decides how you fight. Look at all eight, pick one, and its trainer gives you a few easy fights to prove yourself.', 'Від цього залежить, як ви битиметеся. Огляньте всі вісім, оберіть один, і його тренер дасть вам кілька легких боїв, щоб показати себе.'),
  ('ui', 'The Smith makes a piece stronger for gold, and each time counts as an errand. A letter, a companion from the tavern or a friendly duel count too.', 'Коваль за золото робить річ міцнішою, і кожен раз рахується як доручення. Лист, супутник із таверни чи дружня дуель теж рахуються.'),
  ('ui', 'Any two of four: upgrade an item here, send a letter, hire a companion at the tavern, or fight a friendly duel.', 'Будь-які два з чотирьох: поліпшіть тут річ, надішліть листа, найміть супутника в таверні або зійдіться в дружній дуелі.'),
  ('ui', '⬆ Upgrade: {0} ({1} gold)', '⬆ Поліпшити: {0} ({1} золота)'),
  ('ui', '✉ Write a letter', '✉ Написати листа'),
  ('ui', '🍺 To the tavern', '🍺 До таверни'),
  ('ui', 'A letter to any hero counts, also one to a friend from the isle.', 'Рахується лист будь-якому герою, зокрема й другові з острова.'),
  ('ui', 'Compare the six kingdoms and the free city, then board. The ship sails at once and there is no way back.', 'Порівняйте шість королівств і вільне місто, тоді сідайте на корабель. Він відпливає одразу, і вороття немає.'),
  ('ui', '⚓ Choose a banner', '⚓ Обрати стяг'),
  ('ui', 'Open the quest log', 'Відкрити журнал завдань'),
  ('ui', 'Hand in: {0}', 'Здати: {0}'),
  ('ui', '{0} is waiting for you at {1}.', 'На вас чекає {0}. Місце: {1}.'),
  ('ui', '✔ Hand in', '✔ Здати'),
  ('ui', '❗ Accept', '❗ Прийняти'),
  ('ui', 'New quest: {0}', 'Нове завдання: {0}'),
  ('ui', '{0} has the next part of the story, at {1}.', 'Продовження історії має {0}. Місце: {1}.'),
  ('ui', 'Later: {0}', 'Пізніше: {0}'),
  ('ui', 'Spend your {0} attribute points', 'Витратьте очки характеристик: {0}'),
  ('ui', 'They make you far stronger, and every level brings five more. {0} is what your class strikes with; Vitality is your health. Half and half is a good start.', 'Вони роблять вас набагато сильнішими, і кожен рівень дає ще п''ять. {0} визначає силу ударів вашого класу, а живучість ваше здоров''я. Порівну для початку добре.'),
  ('ui', '⬆ +{0} {1}, +{2} Vitality', '⬆ +{0} {1}, +{2} Живучість'),
  ('ui', 'Choose myself', 'Оберу сам(а)'),
  ('ui', 'Put on what you found', 'Вдягніть знайдене'),
  ('ui', 'In your bag, for places where you wear nothing yet: {0}.', 'У вашій сумці є речі для порожніх комірок: {0}.'),
  ('ui', '🎽 Put it on', '🎽 Вдягнути'),
  ('ui', '🎽 Put all {0} on', '🎽 Вдягнути все ({0})'),
  ('ui', 'Show my bag', 'Показати сумку'),
  ('ui', 'The lands further out begin around level {0}. Hunt close to home until then: the steward has more work for you as you grow.', 'Дальші краї починаються приблизно з {0} рівня. Доти полюйте поблизу дому: намісник матиме для вас більше роботи, коли ви зміцнієте.'),
  ('ui', 'Hand in or abandon a quest to go on with the story.', 'Здайте або облиште якесь завдання, щоб продовжити історію.'),
  ('ui', 'The story goes on at level {0}. Win fights, or help somebody with an errand.', 'Історія продовжиться на {0} рівні. Перемагайте в боях або допоможіть комусь із дорученням.'),
  ('ui', '📜 Errand: {0}', '📜 Доручення: {0}'),
  ('ui', '❗ Errand: {0}', '❗ Доручення: {0}'),
  ('ui', '⬆ Attribute points: {0}', '⬆ Очки характеристик: {0}'),
  ('ui', '✦ Skill tree points: {0}', '✦ Очки дерева навичок: {0}'),
  ('ui', '<strong>Follow the story.</strong> Captain Brannoc finds you on the shore and gives you the first story quest at once: win two fights at the wreck, then walk up to the town and hand it in at the Watch house. His story quests (most of them also give a <strong>keepsake</strong>, used once on the Hero tab for permanent points) (and the bounty board) pay gold and XP for fights you were going to have anyway. The Quests tab lists what you carry (6 at most). The <strong>next step</strong> card on the map always shows what comes next in the story; its button takes you there (road, path and street, one after another) or does it. In your kingdom''s capital the steward goes on with the story: outside every capital there is a hunting ground for levels 6 to 10.', '<strong>Ідіть за історією.</strong> Капітан Браннок знаходить вас на березі й одразу дає перше завдання: виграйте два бої біля уламків, тоді підніміться до міста й здайте його у Вартівні. Його завдання (більшість із них дає ще й <strong>пам''ятку</strong>, яку один раз використовують на вкладці «Герой» заради постійних очок) і дошка винагород платять золотом і досвідом за бої, які ви й так провели б. Вкладка «Завдання» показує, що ви взяли (щонайбільше 6). Картка <strong>«Наступний крок»</strong> на мапі завжди показує, що далі в історії; її кнопка веде вас туди (дорогою, стежкою й вулицею, одне за одним) або робить потрібне. У столиці вашого королівства історію продовжує намісник: за брамою кожної столиці є мисливське угіддя для рівнів від 6 до 10.'),
  ('ui', '<strong>Choose a class</strong> early: the story sends you there right after you meet the townsfolk. Walk to the Class Masters district, take an initiation quest (it is done in Mossy Hollow) and hand it in. You get the class weapon, its first skill and the class''s skill tree. The auction house opens at level 5.', '<strong>Оберіть клас</strong> якнайраніше: історія веде вас туди одразу після знайомства з містянами. Ідіть до кварталу майстрів класів, візьміть завдання-посвяту (виконується в Моховій Улоговині) і здайте його. Ви отримаєте зброю класу, його першу навичку й дерево навичок. Аукціон відкривається на 5 рівні.'),
  ('ui', '<strong>Ambush</strong> chance (level 3 and up): 4%, raised by how far below the ambusher''s level you are and how wounded you are, never above 35%. Its first strike never knocks you out. On Hearthmoor Isle nothing more than one level above you ambushes you.', 'Шанс <strong>засідки</strong> (з 3 рівня): 4%, більший, що нижчий ваш рівень за рівень нападника й що тяжчі ваші рани, але не понад 35%. Її перший удар ніколи не збиває вас з ніг. На острові Гартмур на вас не нападе із засідки ніхто, хто вищий за вас більш ніж на один рівень.'),
  ('ui', '<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). A long road takes <strong>30 to 60 minutes on foot</strong>, and only a few minutes on a good horse (see Horses). On Hearthmoor Isle the roads are short: about 3 minutes. It arrives at the land''s first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.', '<strong>Між краями</strong> ведуть довгі дороги з <strong>мапи світу</strong> (торкніться краю й натисніть «Вирушити»). Довга дорога забирає <strong>від 30 до 60 хвилин пішки</strong> і лише кілька хвилин на доброму коні (див. «Коні»). На острові Гартмур дороги короткі: близько 3 хвилин. Дорога приводить до першого місця краю, де на вас може хтось чекати. Оберіть будь-який відомий край, і ви підете найкоротшим відомим шляхом, однією довгою дорогою за іншою, або складіть маршрут із власними зупинками. Обмежень за рівнем немає: іти можна куди завгодно на власний ризик (⚠ позначає краї, набагато сильніші за вас). Повернути назад чи зупинитися в наступному краї можна будь-коли.'),
  ('ui', 'A better first hour', 'Краща перша година'),
  ('ui', 'New heroes get a Next step card on the map: what the story asks for now, and one button that walks you there (road, path and street, one after another) or does it. It is also a line on the other pages and on the result of a fight.', 'Нові герої мають на мапі картку «Наступний крок»: чого зараз просить історія й одна кнопка, яка веде вас туди (дорогою, стежкою й вулицею, одне за одним) або робить потрібне. Вона є також рядком на інших сторінках і в підсумку бою.'),
  ('ui', 'The card looks after a young hero (up to level 10): it spends attribute points for you if you like, puts found gear on empty slots with one press, and tells you to rest before a fight when you are badly hurt.', 'Картка дбає про молодого героя (до 10 рівня): за бажання витрачає за вас очки характеристик, одним натисканням вдягає знайдене в порожні комірки й радить перепочити перед боєм, якщо ви тяжко поранені.'),
  ('ui', 'The first page has one big button, Play now. Making a hero asks for a name and starts; you choose your class on the isle, much earlier than before, in a window that compares all eight classes with your own portrait in each.', 'На першій сторінці одна велика кнопка «Грати зараз». Щоб створити героя, досить імені; клас ви обираєте на острові, набагато раніше, ніж досі, у вікні, де порівняно всі вісім класів, кожен із вашим портретом.'),
  ('ui', 'Every capital has a hunting ground outside its gate for levels 6 to 10: seven new places, 28 monsters and 42 pieces of gear. Until now the nearest monsters were 30 to 50 minutes away and often far too strong. The steward''s first quests lead there, and then to the land next door.', 'За брамою кожної столиці тепер є мисливське угіддя для рівнів від 6 до 10: сім нових місць, 28 монстрів і 42 речі. Досі найближчі монстри були за 30–50 хвилин дороги й часто надто сильні. Перші завдання намісника ведуть туди, а потім до сусіднього краю.'),
  ('ui', 'Roads on Hearthmoor Isle take about 3 minutes instead of about 30. The long roads of the big world stay as they are.', 'Дороги на острові Гартмур забирають близько 3 хвилин замість приблизно 30. Довгі дороги великого світу лишилися як були.'),
  ('ui', 'Fairer first fights: the Shingle Crab, the Moss Beetle, the Mouth Guard and the Briarsworn Assassin have less health, and nothing on the isle ambushes you if it is more than one level above you. A class initiation asks for three wins.', 'Чесніші перші бої: Гальковий краб, Моховий жук, Сторож Пащі й Тернозаприсяжений убивця мають менше здоров''я, а на острові на вас не нападе із засідки ніхто, хто вищий більш ніж на один рівень. Посвята класу вимагає трьох перемог.'),
  ('ui', 'Fixed: single presses of Gather and ordinary crafts did not count for quests (the story, errands and the Royal Court). They do now.', 'Виправлено: поодинокі натискання «Збирати» і звичайне виготовлення не зараховувалися до завдань (історії, доручень і Королівського двору). Тепер зараховуються.'),
  ('ui', 'Talking to people is quicker: the window opens at the quest, the answer buttons stay in view, and Take me there leads you to the place the quest is about. On the choice of a kingdom, the button to swear stays in view.', 'Розмовляти з людьми швидше: вікно відкривається на завданні, кнопки відповідей завжди на видноті, а «Відведіть мене туди» веде до місця, про яке йдеться. Під час вибору королівства кнопка присяги теж завжди на видноті.'),
  ('content', 'The thorns carry an old fire in their sap, and so does everything that feeds on them. Win three fights in Mossy Hollow and let me see if the ember takes to you.', 'У соку терня живе давній вогонь, і в усьому, що ним живиться, теж. Виграйте три бої в Моховій Улоговині, і я побачу, чи прийме вас жарина.'),
  ('content', 'Nobody sings about beetles. That is why you will. Crack three Moss Beetles in Mossy Hollow and bring me back something worth rhyming.', 'Про жуків ніхто не співає. Саме тому заспіваєте ви. Розколіть трьох мохових жуків у Моховій Улоговині й принесіть мені щось варте рими.'),
  ('content', 'The Hollow is sick and the wood is angry. Win three fights in Mossy Hollow, and keep your ears open: something out there will teach you its shape.', 'Улоговина хвора, а ліс гнівається. Виграйте три бої в Моховій Улоговині й добре слухайте: щось там навчить вас своєї подоби.'),
  ('content', 'Before I teach you anything, show me you can stand in a fight and keep your breath. Win three fights in Mossy Hollow. Do not hurry. Hurry is how you lose.', 'Перш ніж я чогось вас навчу, покажіть, що вмієте вистояти в бою й не збити дихання. Виграйте три бої в Моховій Улоговині. Не поспішайте. Поспіх веде до поразки.'),
  ('content', 'The dead are patient, and so must you be. Go to Mossy Hollow and put three Thornrats in the ground. Then come back and we will see if any of them get up again.', 'Мертві терплячі, тож будьте терплячі й ви. Ідіть до Мохової Улоговини й покладіть у землю трьох тернощурів. Тоді повертайтеся, і побачимо, чи хтось із них устане.'),
  ('content', 'The wisps in Mossy Hollow are the dead who lost their way. Go and win three fights there, give any wisp you meet its rest, and listen to what the quiet sounds like afterwards. Then come back and kneel.', 'Вогники в Моховій Улоговині — це мертві, що збилися з дороги. Ідіть і виграйте там три бої, даруйте спокій кожному вогнику, якого зустрінете, і послухайте, як потім звучить тиша. Тоді поверніться і станьте на коліна.'),
  ('content', 'Every Ranger starts with rats. Track down three Thornrats in Mossy Hollow, clean kills only, and we will talk about the bow.', 'Кожен слідопит починає зі щурів. Вистежте трьох тернощурів у Моховій Улоговині, тільки чисті влучання, і тоді поговоримо про лук.'),
  ('content', 'A Warden stands where others run. Go to Mossy Hollow and break three Moss Beetles. They are slow and hard, like the work. Come back with your arms aching.', 'Страж стоїть там, де інші тікають. Ідіть до Мохової Улоговини й розбийте трьох мохових жуків. Вони повільні й тверді, як і ця робота. Повертайтеся, коли болітимуть руки.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.section, t.k, t.uk, t.k, 'v0.34.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
