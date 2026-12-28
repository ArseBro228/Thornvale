-- Plain words: texts in other languages, and nothing else. No function and no rule of the game changes.
--
--   1. Some texts got a shorter key: a space at the edge of a sentence is no longer a part of it (scripts/i18n-preprocess.js), so "{0}at {1}" is
--      now "at {0}". Their translations come along, in every language and also where an admin wrote them. The old rows stay for pages that are still open.
--   2. One Ukrainian name for the skill tree.
--   3. New and corrected Ukrainian texts (scripts/l10n0328/gen.mjs). What an admin wrote stays as it is.
--
-- It runs in one transaction and may be run again.

-- ------------------------------------------------------------------------------------------------
-- 1. Shorter keys
-- ------------------------------------------------------------------------------------------------

/* The text without the slot {gone}; the slots behind it move down by one. */
drop function if exists pg_temp.without(text, int);
create function pg_temp.without(t text, gone int) returns text language plpgsql as $$
begin
  t := replace(t, '{' || gone || '}', '');
  for i in gone + 1 .. 9 loop t := replace(t, '{' || i || '}', '{' || (i - 1) || '}'); end loop;
  return btrim(t);
end $$;

with moved(old, new, gone) as (values
  ('At level 10 you choose a path: {0}.{1}', 'At level 10 you choose a path: {0}.', 1),
  ('Days of upkeep in the treasury: {0}.{1}', 'Days of upkeep in the treasury: {0}.', 1),
  ('{0}in {1}{2}', 'in {0}{1}', 0),
  ('⚖ Declare independence{0}', '⚖ Declare independence', 0),
  ('Level {0}{1}', 'Level {0}', 1),
  ('{0}(25% stronger than usual)', '(25% stronger than usual)', 0),
  ('{0}(50% stronger than usual)', '(50% stronger than usual)', 0),
  ('{0}It can still come out rarer.', 'It can still come out rarer.', 0),
  ('The Junk Dealer pays {0} gold.{1}', 'The Junk Dealer pays {0} gold.', 1),
  ('The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.{2}', 'The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.', 2),
  ('The Junk Dealer pays {0} gold for a plain one.{1}', 'The Junk Dealer pays {0} gold for a plain one.', 1),
  ('{0}for {1} more, then goes back to {2}', 'for {0} more, then goes back to {1}', 0),
  ('{0}+ {1} gold inside', '+ {0} gold inside', 0),
  ('{0}at {1}', 'at {0}', 0),
  ('{0}· you are here', '· you are here', 0),
  ('{0}{1} did not fit and went back to the sea.', '{0} did not fit and went back to the sea.', 0),
  ('{0} will not come back.{1}', '{0} will not come back.', 1),
  ('{0}Your guns:', 'Your guns:', 0),
  ('{0}Nobody over there is awake.', 'Nobody over there is awake.', 0),
  ('{0}They have given their orders and wait for you.', 'They have given their orders and wait for you.', 0),
  ('{0}({1} rations)', '({0} rations)', 0),
  ('· full{0}', '· full', 0),
  ('{0}Tonight: dusk {1}, dawn {2}.', 'Tonight: dusk {0}, dawn {1}.', 0),
  ('{0}· may turn in {1}', '· may turn in {0}', 0),
  ('{0}· to your Larder', '· to your Larder', 0)
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select t.lang, 'ui', m.new, pg_temp.without(t.text, m.gone), m.new, t.updated_by
    from moved m join public.translations t on t.section = 'ui' and t.key = m.old
   where t.text <> ''
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- ------------------------------------------------------------------------------------------------
-- 2. One name for the skill tree
-- ------------------------------------------------------------------------------------------------

-- The tab says "Дерево умінь", its points and some sentences said "дерево навичок" or "дерево вмінь". What an admin wrote stays as it is.
with said as (
  update public.translations
     set text = regexp_replace(text, '([Дд]ерев(?:о|а|у|і|ом|ах|ами|ам)) (?:навичок|вмінь)', '\1 умінь', 'g'), updated_by = 'v0.42.0 migration', updated_at = now()
   where lang in (select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%')
     and updated_by like '%migration' and text ~ '[Дд]ерев(о|а|у|і|ом|ах|ами|ам) (навичок|вмінь)'
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from said);

-- ------------------------------------------------------------------------------------------------
-- 3. Ukrainian texts
-- ------------------------------------------------------------------------------------------------

-- ---- Ukrainian (written by scripts/l10n0328/gen.mjs) ----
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

-- Interface, patch notes and journal lines (144)
with t(k, uk, src) as (values
  ('more', 'далі', 'more'),
  ('less', 'згорнути', 'less'),
  (', more than you have', ', більше, ніж у тебе є', ', more than you have'),
  ('(level {0}) wants to trade with you.', '(рівень {0}) пропонує тобі обмін.', '(level {0}) wants to trade with you.'),
  ('{0} asked you to trade. To answer, find them under Here now and choose Trade.', 'Тобі пропонували обмін: {0}. Щоб відповісти, знайди цього героя в списку «Зараз тут» і вибери «Обмін».', '{0} asked you to trade. To answer, find them under Here now and choose Trade.'),
  ('Rings', 'Персні', 'Rings'),
  ('Necklaces', 'Намиста', 'Necklaces'),
  ('Belts', 'Пояси', 'Belts'),
  ('Backpacks', 'Наплічники', 'Backpacks'),
  ('Mounts', 'Скакуни', 'Mounts'),
  ('Grimoire', 'Гримуар', 'Grimoire'),
  ('mining', 'видобуток руди', 'mining'),
  ('fishing', 'ловля риби', 'fishing'),
  ('cooking', 'готування страв', 'cooking'),
  ('Style', 'Стиль', 'Style'),
  ('Element', 'Стихія', 'Element'),
  ('Utility', 'Допоміжне', 'Utility'),
  ('Spam', 'Спам', 'Spam'),
  ('Insults', 'Образи', 'Insults'),
  ('Undone', 'Скасовано', 'Undone'),
  ('never', 'ніколи', 'never'),
  ('everyone', 'усіх', 'everyone'),
  ('at sea', 'у морі', 'at sea'),
  ('here', 'тут', 'here'),
  ('travelling', 'у дорозі', 'travelling'),
  ('fighting', 'у бою', 'fighting'),
  ('gathering', 'збирає ресурси', 'gathering'),
  ('sailing', 'у плаванні', 'sailing'),
  ('hunting', 'на полюванні', 'hunting'),
  ('walking', 'у дорозі', 'walking'),
  ('out', 'більше не в групі', 'out'),
  ('down', 'поза боєм', 'down'),
  ('alone', 'на самоті', 'alone'),
  ('ending', 'завершується', 'ending'),
  ('ended', 'завершено', 'ended'),
  ('sold', 'продано', 'sold'),
  ('owned', 'є в тебе', 'owned'),
  ('locked', 'заблоковано', 'locked'),
  ('enchanted', 'зачаровано', 'enchanted'),
  ('tempered', 'має гарт', 'tempered'),
  ('mastered', 'опановано', 'mastered'),
  ('max', 'макс.', 'max'),
  ('cap', 'межа', 'cap'),
  ('sealed', 'запечатано', 'sealed'),
  ('little', 'майже нічого', 'little'),
  ('works', 'промисел', 'works'),
  ('well', 'добре', 'well'),
  ('so-so', 'так собі', 'so-so'),
  ('badly', 'погано', 'badly'),
  ('someone', 'хтось', 'someone'),
  ('· {0} · by {1}', '· {0} · перший кухар: {1}', '· {0} · by {1}'),
  ('dropped by someone', 'хтось викинув', 'dropped by someone'),
  ('someone''s bag was full', 'у когось була повна сумка', 'someone''s bag was full'),
  ('Places', 'Місця', 'Places'),
  ('· at {0}', '· {0}', '· at {0}'),
  ('· in {0}', '· {0}', '· in {0}'),
  ('Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.', 'Вози, ящики й дошка з цінами, написаними крейдою. Ринковий фактор купує й продає товари возами, за цінами цього міста.', 'Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.'),
  ('from the Items panel', 'з панелі предметів', 'from the Items panel'),
  ('every', 'кожен', 'every'),
  ('· one {0} turn, in this order: {1}', '· {0} хід, у такому порядку: {1}', '· one {0} turn, in this order: {1}'),
  ('left the group', 'більше не в групі', 'left the group'),
  ('a {0}', '{0}', 'a {0}'),
  ('an {0}', '{0}', 'an {0}'),
  ('{0} or {1}', '{0} або {1}', '{0} or {1}'),
  ('{0} and {1}', '{0} і {1}', '{0} and {1}'),
  ('Dismantle: {0}.', 'Розбирати: {0}.', 'Dismantle: {0}.'),
  ('Quality: {0}', 'якість: {0}', 'Quality: {0}'),
  ('Armor type: {0}', 'тип броні: {0}', 'Armor type: {0}'),
  ('ingots', 'злитки', 'ingots'),
  ('planks', 'дошки', 'planks'),
  ('ore', 'руда', 'ore'),
  ('essence', 'есенція', 'essence'),
  ('pickaxes', 'кайла', 'pickaxes'),
  ('woodaxes', 'сокири лісоруба', 'woodaxes'),
  ('sickles', 'серпи', 'sickles'),
  ('bows', 'луки', 'bows'),
  ('quarterstaves', 'бойові посохи', 'quarterstaves'),
  ('wands', 'жезли', 'wands'),
  ('grimoires', 'гримуари', 'grimoires'),
  ('scythes', 'коси', 'scythes'),
  ('totems', 'тотеми', 'totems'),
  ('lutes', 'лютні', 'lutes'),
  ('crossbows', 'арбалети', 'crossbows'),
  ('vowblades', 'мечі клятви', 'vowblades'),
  ('twinblades', 'двоклинки', 'twinblades'),
  ('tridents', 'тризуби', 'tridents'),
  ('quills', 'пера', 'quills'),
  ('robes', 'мантії', 'robes'),
  ('bare hands, ', 'голі руки, ', 'bare hands, '),
  (' and shields', ' і щити', ' and shields'),
  ('+{0} chance of success when {1}', '+{0} до шансу успіху: {1}', '+{0} chance of success when {1}'),
  ('+{0} armor from your {1}{2} (counted by how much of your armor they give)', '+{0} до броні, яку дає твоє спорядження: {1}{2} (залежно від того, яку частку твоєї броні воно становить)', '+{0} armor from your {1}{2} (counted by how much of your armor they give)'),
  ('slot|slots', 'місце|місця|місць', 'slot|slots'),
  ('free bag {0}.', '{0} у сумці вільно.', 'free bag {0}.'),
  ('hero waits|heroes wait', 'герой чекає|герої чекають|героїв чекають', 'hero waits|heroes wait'),
  ('place lies|places lie', 'місце|місця|місць', 'place lies|places lie'),
  ('Crude make', 'груба якість', 'Crude make'),
  ('Fine make', 'добротна якість', 'Fine make'),
  ('Superior make', 'вища якість', 'Superior make'),
  ('Masterwork make', 'шедевр', 'Masterwork make'),
  ('Thornblessed make', 'благословення тернів', 'Thornblessed make'),
  ('Crude', 'Груба', 'Crude'),
  ('{0} make', 'якість: {0}', '{0} make'),
  ('Keep as a friend', 'Залишити в друзях', 'Keep as a friend'),
  ('Part ways', 'Відпустити', 'Part ways'),
  ('Part ways with {0}? Hiring them again costs the full price.', 'Відпустити супутника ({0})? Найняти знову коштуватиме повну ціну.', 'Part ways with {0}? Hiring them again costs the full price.'),
  ('Your roster is full. Part ways with someone to hire another.', 'Твій загін повний. Відпусти когось, щоб найняти іншого.', 'Your roster is full. Part ways with someone to hire another.'),
  ('of {0}', 'із {0}', 'of {0}'),
  ('Take back', 'Забрати назад', 'Take back'),
  ('Swear to {0}{1}', 'Присягнути{1}: {0}', 'Swear to {0}{1}'),
  ('Join {0} for {1} gold', 'Перейти за {1} золота: {0}', 'Join {0} for {1} gold'),
  ('Sail to', 'Відплисти:', 'Sail to'),
  ('Stay free in', 'Лишитися вільним:', 'Stay free in'),
  ('Names must be written in English (Latin letters A-Z).', 'Ім''я пиши латинкою (літери A-Z).', 'Names must be written in English (Latin letters A-Z).'),
  ('Kill the {0} {1} times to unlock auto-combat for it ({2} so far; helpers and packmates of its kind count too). You can set up the style now.', 'Автобій проти цього монстра ({0}) відкриється, коли переможеш його разів: {1} (уже {2}; помічники й члени зграї того ж виду теж рахуються). Стиль можна налаштувати вже зараз.', 'Kill the {0} {1} times to unlock auto-combat for it ({2} so far; helpers and packmates of its kind count too). You can set up the style now.'),
  ('{0} the {1}', '{0}, {1}', '{0} the {1}'),
  ('it takes {0}{1} every turn for {2} turns', 'воно отримує {0}{1} щоходу, ходів: {2}', 'it takes {0}{1} every turn for {2} turns'),
  ('{0} skills (your subclass)', 'Уміння: {0} (твій підклас)', '{0} skills (your subclass)'),
  ('{0} inks (your subclass)', 'Чорнила: {0} (твій підклас)', '{0} inks (your subclass)'),
  ('Subclass', 'Підклас', 'Subclass'),
  ('Subclass branch', 'Гілка підкласу', 'Subclass branch'),
  ('Your subclass branch', 'Гілка твого підкласу', 'Your subclass branch'),
  ('Take a subclass first', 'Спершу обери підклас', 'Take a subclass first'),
  ('No subclass points left', 'Очок підкласу не лишилося', 'No subclass points left'),
  ('From your subclass ({0})', 'Від твого підкласу ({0})', 'From your subclass ({0})'),
  ('Subclasses open at level {0}', 'Підкласи відкриваються на рівні {0}', 'Subclasses open at level {0}'),
  (' (and of the subclass a lesson names)', ' (і підкласу, названого в уроці)', ' (and of the subclass a lesson names)'),
  ('Learn {0} on your subclass branch{1} for the study to count.', 'Вивчи {0} на гілці підкласу{1}, щоб навчання зараховувалося.', 'Learn {0} on your subclass branch{1} for the study to count.'),
  ('Your subclass branch opens at level {0}, when you choose a subclass at your class trainer.', 'Гілка твого підкласу відкривається на рівні {0}, коли ти обираєш підклас у наставника класу.', 'Your subclass branch opens at level {0}, when you choose a subclass at your class trainer.'),
  ('You give: {0}', 'Ти віддаєш: {0}', 'You give: {0}'),
  ('you get: {0}', 'ти отримуєш: {0}', 'you get: {0}'),
  ('You would get {0} units of materials but have room for {1}.', 'Ти отримаєш матеріалів: {0}, а місця маєш на {1}.', 'You would get {0} units of materials but have room for {1}.'),
  ('Your Resource Bag and Larder are empty.', 'Твоя Торба ресурсів і Комора страв порожні.', 'Your Resource Bag and Larder are empty.'),
  ('· to your Larder', '· до твоєї Комори', '· to your Larder'),
  ('Your Resource Bag is too full for this trade.', 'Твоя Торба ресурсів надто повна для цього обміну.', 'Your Resource Bag is too full for this trade.'),
  ('Put in items, materials, dishes and gold, then press', 'Поклади речі, матеріали, страви й золото, а тоді натисни', 'Put in items, materials, dishes and gold, then press'),
  ('Waiting for {0} to accept your request… (they see it under Heroes here and as a card on their screen)', 'Чекаємо, поки {0} прийме твій запит… (він з''являється карткою на екрані того героя)', 'Waiting for {0} to accept your request… (they see it under Heroes here and as a card on their screen)'),
  ('Your bag is full.', 'Твоя сумка повна.', 'Your bag is full.'),
  ('can fight beside you{0}.', 'можуть битися поруч із тобою{0}.', 'can fight beside you{0}.'),
  ('The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.', 'Світ іще завантажується: {0} із {1} частин. А ти тим часом можеш вибрати ім''я.', 'The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.'),
  ('Your kingdom has fallen, so this change is', 'Твоє королівство впало, тож ця зміна', 'Your kingdom has fallen, so this change is'),
  ('and you must then wait 7 days before changing again. You leave a kingdom guild of another side.', 'а потім треба чекати 7 днів до наступної зміни. Ти залишиш королівську гільдію іншої сторони.', 'and you must then wait 7 days before changing again. You leave a kingdom guild of another side.'),
  ('Sail for {0}? You cannot come back to Hearthmoor Isle.', 'Відплисти ({0})? На острів Гартмур уже не повернутися.', 'Sail for {0}? You cannot come back to Hearthmoor Isle.'),
  ('Your finished quests are paid as you leave: {0}.', 'За виконані завдання тобі заплатять, щойно ти відпливеш: {0}.', 'Your finished quests are paid as you leave: {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (13)
with t(k, uk, src) as (values
  ('e_choose_subclass_first', 'Спершу обери підклас', 'Choose your subclass first'),
  ('e_subclasses_open_at_level', 'Підкласи відкриваються на рівні {0}', 'Subclasses open at level {0}'),
  ('e_that_subclass_not_for', 'Цей підклас не для твого класу', 'That subclass is not for your class'),
  ('e_already_have_subclass_class', 'У тебе вже є підклас. Змінити його може твій наставник класу.', 'You already have a subclass. Your class trainer can change it.'),
  ('e_have_no_subclass_change', 'У тебе ще немає підкласу, який можна змінити', 'You have no subclass to change yet'),
  ('e_changing_subclass_costs_gold', 'Зміна підкласу коштує {0} золота', 'Changing your subclass costs {0} gold'),
  ('e_current_subclass_cannot_use', 'Не для твого теперішнього підкласу: {0}', 'Your current subclass cannot use {0}'),
  ('e_that_skill_not_for', 'Це уміння не для твого класу чи підкласу', 'That skill is not for your class or subclass'),
  ('e_belongs_subclass', '{0} належить до підкласу {1}', '{0} belongs to the {1} subclass'),
  ('e_belongs_subclass_change_subclass', '{0} належить до підкласу {1}. Спершу зміни підклас', '{0} belongs to the {1} subclass. Change your subclass first'),
  ('e_taught_subclass_only', '{0}: лише для підкласу {1}', '{0} is taught to the {1} subclass only'),
  ('e_no_branch_points_left', 'Не залишилося очок підкласу', 'No subclass points left'),
  ('e_masteries_on_branch', 'Майстерності тепер ростуть на гілці підкласу в Дереві умінь', 'Masteries now grow on your subclass branch of the Skill tree')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (3)
with t(k, uk, src) as (values
  ('Sharpshooter', 'Гостроокий', 'Sharpshooter'),
  ('Alchemy Workshop', 'Алхімічна майстерня', 'Alchemy Workshop'),
  ('Where the land''s roads meet the walls. Everything else here is built by its guild.', 'Там, де дороги землі сходяться біля мурів. Усе інше тут будує гільдія.', 'Where the land''s roads meet the walls. Everything else here is built by its guild.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
