-- Plain words: texts in other languages, and nothing else. No function and no rule of the game changes.
--
--   1. Some texts got a shorter key: a space at the edge of a sentence is no longer a part of it (scripts/i18n-preprocess.js), so "{0}at {1}" is
--      now "at {0}". Their translations come along, in every language and also where an admin wrote them. The old rows stay for pages that are still open.
--   2. One Ukrainian name for each thing: the skill tree, the resource bag, the guide, the bounty board, the steward, HP and more.
--   3. New and corrected Ukrainian texts (scripts/l10n0328/gen.mjs).
--
-- What an admin typed by hand stays as it is. Texts that came by the hundred, in one go (a file loaded in the Localization tab), are put right like
-- those of a migration. It runs in one transaction and may be run again.

drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as   -- twenty and more by one hand within one second: every row has its own moment since 0321
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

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
-- 2. One thing, one name (Ukrainian)
-- ------------------------------------------------------------------------------------------------

-- Many things of the game had two or three names: the points of the "Дерево умінь" were said to belong to a "дерево навичок", the resource bag was a
-- "Сумка" on its page and a "Торба" in a sentence, the steward was also called by the governor's title. Each keeps the name of its button or page now.
-- The first list says where to look: the sections, words the English text has, words it has not, a piece of the old name. The second one has the words.
do $$
declare
  g record; w record; ukrainian text[]; n int;
  a constant text := '(?<![а-яіїєґА-ЯІЇЄҐ''’ʼ])(?:'; z constant text := ')(?![а-яіїєґ''’ʼ])';   -- whole words only
  small constant text := 'абвгґдеєжзиіїйклмнопрстуфхцчшщюя'; big constant text := 'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЮЯ';
  t_old text; t_new text;
begin
  select array_agg(code) into ukrainian from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%';
  if ukrainian is null then return; end if;
  create temp table one_name as
    select t.lang, t.section, t.key, coalesce(case when t.section = 'code' then t.source else t.key end, '') as en, t.text, t.text as was, '' as grp
      from public.translations t where t.lang = any(ukrainian)
       and (t.updated_by like '%migration' or exists (select 1 from came_in_bulk b where b.lang = t.lang and b.at = date_trunc('second', t.updated_at) and b.who is not distinct from t.updated_by))   -- what an admin typed stays as it is
       and t.text ~ 'HP|[Дд]ерев|[Тт]орб|[Дд]овідник|[Кк]арт|вітов|[Рр]юкзак|[Нн]авич|[Гг]руп|[Гг]урт|таємної шкоди|тінню|мороз|чар|[Хх]арактеристик|сховищ|комор|[Пп]рапор|[Нн]амісник|[Нн]агород|[Сс]пеціалізац';
  for g in select * from (values
      ('tree',     'ui code content', '',                       '',                    '[Дд]ерев'),
      ('hp',       'ui code content', '',                       '',                    'HP'),
      ('res',      'ui code content', '',                       '',                    '[Тт]орб'),
      ('bag',      'ui code',         '\m(bags?|pack|goods)\M', '',                    '[Тт]орб'),
      ('guide',    'ui code content', '\mguide',                '',                    '[Дд]овідник'),
      ('map',      'ui code content', '\mmaps?\M',              '\m(card|deck|chart)', '[Кк]арт|вітов'),
      ('pack',     'ui',              '',                       '',                    '[Рр]юкзак'),
      ('skill',    'ui code',         '\mskills?\M',            '',                    '[Нн]авич'),
      ('party',    'ui code',         '\mparty\M',              '',                    '[Гг]руп|[Гг]урт'),
      ('element',  'ui code content', '\m(frost|shadow|arcane) damage|shadow and arcane',        '',                    'таємної шкоди|тінню|мороз|чар'),
      ('attr',     'ui code content', '\mattributes?\M',        '',                    '[Хх]арактеристик'),
      ('store',    'ui code content', '\mstorehouse',           '',                    'сховищ|комор'),
      ('banner',   'ui code content', '\mbanners?\M',           '\mflag',              '[Пп]рапор'),
      ('steward',  'ui code content', '\msteward',              '\mgovernor',          '[Нн]амісник'),
      ('bounty',   'ui code content', '\mbount(y|ies)\M',       '',                    '[Нн]агород'),
      ('subclass', 'ui code content', '\msubclass',             '',                    '[Сс]пеціалізац')
    ) as v(id, sections, has, hasnt, stem)
  loop
    update one_name o set grp = g.id where o.section = any(string_to_array(g.sections, ' ')) and o.text ~ g.stem and o.en ~* g.has and (g.hasnt = '' or o.en !~* g.hasnt);
    for w in select * from (values
      ('tree', 1, 'дерев(о|а|у|і|ом|ах|ами|ам) (?:навичок|вмінь)', 'дерев\1 умінь'),

      ('hp', 1, 'вашого (?:макс\.|максимального) HP', 'ваших макс. ОЗ'), ('hp', 2, 'твого (?:макс\.|максимального) HP', 'твоїх макс. ОЗ'), ('hp', 3, 'максимального HP', 'максимальних ОЗ'),
      ('hp', 4, 'вашого HP', 'ваших ОЗ'), ('hp', 5, 'твого HP', 'твоїх ОЗ'), ('hp', 6, 'HP спадає', 'ОЗ спадають'), ('hp', 7, 'HP', 'ОЗ'),

      ('res', 1, 'торба ресурсів', 'сумка ресурсів'), ('res', 2, 'торби ресурсів', 'сумки ресурсів'), ('res', 3, 'торбі ресурсів', 'сумці ресурсів'),
      ('res', 4, 'торбу ресурсів', 'сумку ресурсів'), ('res', 5, 'торбою ресурсів', 'сумкою ресурсів'),

      -- "Мотузяна торба", "Торба з пряжками" and "Польові торби" are names of pieces and stay
      ('bag', 1, 'пояс, торба й', 'пояс, наплічник і'), ('bag', 2, '(?<!отузяна )торба(?! з пряжками)', 'сумка'), ('bag', 3, '(?<!(?:отузяної|ольові) )торби', 'сумки'),
      ('bag', 4, 'торбі', 'сумці'), ('bag', 5, 'торбу', 'сумку'), ('bag', 6, 'торбою', 'сумкою'),

      ('guide', 1, '(?<!повний )довідник', 'посібник'), ('guide', 2, 'довідника', 'посібника'), ('guide', 3, 'довіднику', 'посібнику'), ('guide', 4, 'довідником', 'посібником'), ('guide', 5, 'Довідник', 'Посібник'),

      ('map', 1, 'карта', 'мапа'), ('map', 2, 'карти', 'мапи'), ('map', 3, 'карті', 'мапі'), ('map', 4, 'карту', 'мапу'), ('map', 5, 'картою', 'мапою'),
      ('map', 6, 'світова мапа', 'мапа світу'), ('map', 7, 'світової мапи', 'мапи світу'), ('map', 8, 'світовій мапі', 'мапі світу'), ('map', 9, 'світову мапу', 'мапу світу'),

      ('pack', 1, 'рюкзак', 'наплічник'), ('pack', 2, 'рюкзака', 'наплічника'), ('pack', 3, 'рюкзаки', 'наплічники'), ('pack', 4, 'рюкзаків', 'наплічників'),

      -- "навичка" is what a trade has; what a hero does in a fight is an "уміння"
      ('skill', 1, 'використовувати навички', 'використовувати уміння'), ('skill', 2, 'ваші навички заблоковано', 'ваші уміння заблоковано'),
      ('skill', 3, 'забороняє навичку', 'забороняє уміння'), ('skill', 4, 'вашу останню навичку', 'ваше останнє уміння'), ('skill', 5, 'спорядження й навички', 'спорядження й уміння'),
      ('skill', 6, 'дає власні навички', 'дає власні уміння'), ('skill', 7, 'його першу навичку', 'його перше уміння'), ('skill', 8, 'навички мають мальовані', 'уміння мають мальовані'),
      ('skill', 9, 'позначає навички', 'позначає уміння'), ('skill', 10, 'сторінки навичок', 'сторінки умінь'), ('skill', 11, 'усі навички, які', 'усі уміння, які'),
      ('skill', 12, 'першу навичку класу', 'перше уміння класу'),

      ('party', 1, 'ваша група', 'ваш загін'), ('party', 2, 'вашої групи', 'вашого загону'), ('party', 3, 'уся група загинула', 'увесь загін загинув'),
      ('party', 4, 'свій гурт', 'свій загін'), ('party', 5, 'ваш гурт', 'ваш загін'), ('party', 6, 'вашому гурті', 'вашому загоні'), ('party', 7, 'бою гурту', 'бою загону'),
      ('party', 8, 'група та PvP', 'загін і PvP'), ('party', 9, 'знайдіть групу біля', 'знайдіть загін біля'),

      ('element', 1, 'таємної шкоди', 'шкоди таємною магією'), ('element', 2, 'шкоди тінню', 'шкоди темрявою'), ('element', 3, 'шкод(а|и) морозом', 'шкод\1 холодом'),
      ('element', 4, 'шкоди чарами', 'шкоди таємною магією'), ('element', 5, 'вогню, морозу, блискавки, темряви й чарів', 'вогню, холоду, блискавки, темряви й таємної магії'),

      -- "Атрибути" are strength, agility and the rest; "Характеристики" is the page with all numbers
      ('attr', 1, '(оч[а-я]+) характеристик', '\1 атрибутів'), ('attr', 2, 'на \{0\}% більше характеристик', 'атрибути вищі на {0}%'),
      ('attr', 3, 'на \{0\}% менше характеристик', 'атрибути нижчі на {0}%'), ('attr', 4, '(вищі|нижчі) на \{0\}% і броні', '\1 на {0}%, броня теж'),
      ('attr', 5, 'частину характеристик', 'частину атрибутів'), ('attr', 6, 'герой з характеристикою', 'герой з атрибутом'), ('attr', 7, 'певної характеристики', 'певного атрибута'),
      ('attr', 8, 'характеристики стоять', 'атрибути стоять'), ('attr', 9, 'позначає характеристику, якою', 'позначає атрибут, яким'), ('attr', 10, 'біля характеристики', 'біля атрибута'),
      ('attr', 11, 'нижчі характеристики', 'нижчі атрибути'), ('attr', 12, 'до характеристики', 'до атрибута'), ('attr', 13, 'рівень і характеристики', 'рівень і атрибути'),
      ('attr', 14, 'характеристики й броня', 'атрибути й броня'), ('attr', 15, 'потрібні характеристики', 'потрібні атрибути'), ('attr', 16, 'описи характеристик', 'описи атрибутів'),
      ('attr', 17, '\(характеристики, бойов', '(атрибути, бойов'), ('attr', 18, 'автобій, характеристики', 'автобій, атрибути'),
      ('attr', 19, 'кожну характеристику', 'кожен атрибут'), ('attr', 20, 'якою характеристикою', 'яким атрибутом'), ('attr', 21, 'звичну головну характеристику', 'звичний головний атрибут'),

      ('store', 1, 'у сховищі та вашій', 'на складі та у вашій'), ('store', 2, 'для сховища', 'для складу'), ('store', 3, 'для комори', 'для складу'), ('store', 4, 'сховище гільдії', 'склад гільдії'),
      ('store', 5, 'зі сховища', 'зі складу'), ('store', 6, 'скарбниці та комори', 'скарбниці та складу'), ('store', 7, 'скарбниці й комори', 'скарбниці й складу'),

      ('banner', 1, 'із прапором', 'зі стягом'), ('banner', 2, 'прапор', 'стяг'), ('banner', 3, 'прапора', 'стяга'), ('banner', 4, 'прапору', 'стягу'), ('banner', 5, 'прапором', 'стягом'),
      ('banner', 6, 'прапорі', 'стязі'), ('banner', 7, 'прапори', 'стяги'), ('banner', 8, 'прапорів', 'стягів'), ('banner', 9, 'прапорами', 'стягами'),

      -- the governor of a city is the "намісник"
      ('steward', 1, 'намісник', 'управитель'), ('steward', 2, 'намісника', 'управителя'), ('steward', 3, 'наміснику', 'управителю'), ('steward', 4, 'намісникові', 'управителеві'),
      ('steward', 5, 'намісником', 'управителем'), ('steward', 6, 'намісники', 'управителі'), ('steward', 7, 'намісників', 'управителів'), ('steward', 8, 'намісникам', 'управителям'),

      -- the quests of the board are called "Винагорода: …"; a price on a hero's head is a "нагорода за голову"
      ('bounty', 1, 'дошк(а|и|у|ою) нагород(?: за голову)?', 'дошк\1 винагород'), ('bounty', 2, 'дошці нагород(?: за голову)?', 'дошці винагород'),
      ('bounty', 3, 'нагорода за голову:', 'винагорода:'), ('bounty', 4, 'нова нагорода за голову через', 'нова винагорода через'), ('bounty', 5, 'завдання, нагороди за голову', 'завдання, винагороди'),
      ('bounty', 6, 'немає нагород за голову', 'немає винагород'), ('bounty', 7, 'нагороди за голову (в кожній|вивішують)', 'винагороди \1'), ('bounty', 8, 'нові нагороди за голову', 'нові винагороди'),
      ('bounty', 9, 'завдання й нагороди за голов(?:у|и)', 'завдання й винагороди'), ('bounty', 10, 'нагороду за голову провалено', 'винагороду втрачено'),
      ('bounty', 11, 'взяв нагороду за голову', 'узяв завдання з дошки'), ('bounty', 12, 'ця нагорода за голову', 'ця винагорода'), ('bounty', 13, '1 нагороду за голову', '1 винагороду'),
      ('bounty', 14, 'дошки оголошень', 'дошки винагород'), ('bounty', 15, 'здай нагороду з дошки', 'здай винагороду з дошки'),

      ('subclass', 1, 'гілки спеціалізації', 'гілки підкласу'), ('subclass', 2, 'гілці твоєї спеціалізації', 'гілці твого підкласу'), ('subclass', 3, 'кожна спеціалізація має', 'кожен підклас має'),
      ('subclass', 4, 'одну з трьох спеціалізацій', 'один із трьох підкласів'), ('subclass', 5, 'механіки спеціалізацій', 'механіки підкласів'),
      ('subclass', 6, 'вибір спеціалізації показує механіку кожної', 'вибір підкласу показує механіку кожного'), ('subclass', 7, 'їхні спеціалізації, зброю', 'їхні підкласи, зброю'),
      ('subclass', 8, 'посвята, спеціалізація, скидання', 'посвята, підклас і спеціалізація, скидання'), ('subclass', 9, 'разом зі спеціалізацією', 'разом із підкласом'),
      ('subclass', 10, 'вузької спеціалізації', 'спеціалізації'), ('subclass', 11, 'вузькі спеціалізації', 'спеціалізації'), ('subclass', 12, 'спеціалізація — це роль: вона', 'підклас — це роль: він'),
      ('subclass', 13, 'уроку для кожної спеціалізації', 'уроку для кожного підкласу'), ('subclass', 14, 'характеристик спеціалізацій', 'характеристик підкласів'),
      ('subclass', 15, 'нові крихкі спеціалізації', 'нові крихкі підкласи'), ('subclass', 16, 'дуелей 10 спеціалізацій', 'дуелей 10 підкласів')
    ) as v(id, n, old, new) where v.id = g.id order by v.n
    loop
      t_old := translate(left(w.old, 1), small, big) || substr(w.old, 2); t_new := translate(left(w.new, 1), small, big) || substr(w.new, 2);
      update one_name o set text = regexp_replace(regexp_replace(o.text, a || w.old || z, w.new, 'g'), a || t_old || z, t_new, 'g')
       where o.grp = g.id;
    end loop;
  end loop;
  update public.translations t set text = o.text, updated_by = 'v0.42.0 migration', updated_at = now()
    from one_name o where o.text <> o.was and t.lang = o.lang and t.section = o.section and t.key = o.key;
  get diagnostics n = row_count;
  if n > 0 then update public.languages set rev = rev + 1, updated_at = now() where code = any(ukrainian); end if;
  drop table one_name;
end $$;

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

-- Interface, patch notes and journal lines (157)
with t(k, uk, src) as (values
  ('more', 'далі', 'more'),
  ('less', 'згорнути', 'less'),
  (', more than you have', ', більше, ніж у тебе є', ', more than you have'),
  ('(level {0}) wants to trade with you.', '(рівень {0}) пропонує тобі обмін.', '(level {0}) wants to trade with you.'),
  ('{0} asked you to trade. To answer, find them under Here now and choose Trade.', 'Тобі пропонували обмін: {0}. Щоб відповісти, знайди цього героя в списку «Зараз тут» і вибери «Обмін».', '{0} asked you to trade. To answer, find them under Here now and choose Trade.'),
  ('Bounty board', 'Дошка винагород', 'Bounty board'),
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
  ('Your Resource Bag and Larder are empty.', 'Твоя Сумка ресурсів і Комора страв порожні.', 'Your Resource Bag and Larder are empty.'),
  ('· to your Larder', '· до твоєї Комори', '· to your Larder'),
  ('Your Resource Bag is too full for this trade.', 'Твоя Сумка ресурсів надто повна для цього обміну.', 'Your Resource Bag is too full for this trade.'),
  ('Put in items, materials, dishes and gold, then press', 'Поклади речі, матеріали, страви й золото, а тоді натисни', 'Put in items, materials, dishes and gold, then press'),
  ('Waiting for {0} to accept your request… (they see it under Heroes here and as a card on their screen)', 'Чекаємо, поки {0} прийме твій запит… (він з''являється карткою на екрані того героя)', 'Waiting for {0} to accept your request… (they see it under Heroes here and as a card on their screen)'),
  ('Your bag is full.', 'Твоя сумка повна.', 'Your bag is full.'),
  ('can fight beside you{0}.', 'можуть битися поруч із тобою{0}.', 'can fight beside you{0}.'),
  ('The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.', 'Світ іще завантажується: {0} із {1} частин. А ти тим часом можеш вибрати ім''я.', 'The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.'),
  ('Your kingdom has fallen, so this change is', 'Твоє королівство впало, тож ця зміна', 'Your kingdom has fallen, so this change is'),
  ('and you must then wait 7 days before changing again. You leave a kingdom guild of another side.', 'а потім треба чекати 7 днів до наступної зміни. Ти залишиш королівську гільдію іншої сторони.', 'and you must then wait 7 days before changing again. You leave a kingdom guild of another side.'),
  ('Sail for {0}? You cannot come back to Hearthmoor Isle.', 'Відплисти ({0})? На острів Гартмур уже не повернутися.', 'Sail for {0}? You cannot come back to Hearthmoor Isle.'),
  ('Your finished quests are paid as you leave: {0}.', 'За виконані завдання тобі заплатять, щойно ти відпливеш: {0}.', 'Your finished quests are paid as you leave: {0}.'),
  ('Single keys as shortcuts (P opens the pouch, A attacks). Switch them off if you talk to your device.', 'Окремі клавіші як швидкі команди (P відкриває торбинку, A атакує). Вимкни їх, якщо керуєш пристроєм голосом.', 'Single keys as shortcuts (P opens the pouch, A attacks). Switch them off if you talk to your device.'),
  ('<strong>Keys:</strong> in a fight A attack or advance, R fall back, S skills (then 1-9 and 0), I items, D defend, B belt medicine, M belt mana potion, W skip the turn. Anywhere: P opens the pouch, K the Cooking & camp window, Esc closes a window. In the skill tree: + and − zoom, arrows move, 0 fits. Settings can switch the single letters and numbers off.', '<strong>Клавіші:</strong> у бою A — атакувати або наблизитися, R — відступити, S — уміння (далі 1-9 і 0), I — предмети, D — захищатися, B — ліки з пояса, M — зілля мани з пояса, W — пропустити хід. Будь-де: P відкриває торбинку, K — вікно «Кухня й табір», Esc закриває вікно. У дереві умінь: + і − змінюють масштаб, стрілки рухають, 0 вміщує все. Окремі літери й цифри можна вимкнути в Налаштуваннях.', '<strong>Keys:</strong> in a fight A attack or advance, R fall back, S skills (then 1-9 and 0), I items, D defend, B belt medicine, M belt mana potion, W skip the turn. Anywhere: P opens the pouch, K the Cooking & camp window, Esc closes a window. In the skill tree: + and − zoom, arrows move, 0 fits. Settings can switch the single letters and numbers off.'),
  ('Districts', 'Квартали', 'Districts'),
  ('Chapters', 'Розділи', 'Chapters'),
  ('Log in or create an account', 'Вхід або новий акаунт', 'Log in or create an account'),
  ('Kind of settings', 'Вид налаштувань', 'Kind of settings'),
  ('Search for a guild', 'Пошук гільдії', 'Search for a guild'),
  ('Gold to give', 'Скільки золота віддати', 'Gold to give'),
  ('Another amount', 'Інша кількість', 'Another amount'),
  ('One soldier less', 'На одного солдата менше', 'One soldier less'),
  ('One soldier more', 'На одного солдата більше', 'One soldier more'),
  ('{0}: not found yet', '{0}: ще не знайдено', '{0}: not found yet')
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
       or (translations.text is distinct from excluded.text  -- or whose wording was corrected here; what an admin typed stays (came_in_bulk: the head of this file)
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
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
       or (translations.text is distinct from excluded.text  -- or whose wording was corrected here; what an admin typed stays (came_in_bulk: the head of this file)
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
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
       or (translations.text is distinct from excluded.text  -- or whose wording was corrected here; what an admin typed stays (came_in_bulk: the head of this file)
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
