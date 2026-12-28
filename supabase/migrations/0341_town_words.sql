-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0341) ----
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

-- Interface, patch notes and journal lines (85)
with t(k, uk, src) as (values
  ('Counts for you: from level {0} on.', 'Тобі зараховується: від рівня {0}.', 'Counts for you: from level {0} on.'),
  ('Counts for you: monsters from level {0} on, in the lands of {1} and in lands without a crown.', 'Тобі зараховуються монстри від рівня {0} у землях корони ({1}) і в землях без корони.', 'Counts for you: monsters from level {0} on, in the lands of {1} and in lands without a crown.'),
  ('Counts for you: monsters from level {0} on, in the lands of {1}.', 'Тобі зараховуються монстри від рівня {0} у землях корони ({1}).', 'Counts for you: monsters from level {0} on, in the lands of {1}.'),
  ('Give up "{0}"? What you did for it is lost.', 'Відмовитися від завдання «{0}»? Усе зроблене для нього пропаде.', 'Give up "{0}"? What you did for it is lost.'),
  ('Pick a piece', 'Обери річ', 'Pick a piece'),
  ('{0} pieces', 'Речей: {0}', '{0} pieces'),
  ('Way', 'Спосіб', 'Way'),
  ('Way of enchanting', 'Спосіб зачарування', 'Way of enchanting'),
  ('By chance', 'Навмання', 'By chance'),
  ('cheap, any of its stats', 'дешево, випадають будь-які', 'cheap, any of its stats'),
  ('Stats you pick', 'На твій вибір', 'Stats you pick'),
  ('stronger, and dearer', 'сильніше й дорожче', 'stronger, and dearer'),
  ('Grand', 'Велике', 'Grand'),
  ('one, beside the others', 'одне, поруч зі звичайними', 'one, beside the others'),
  ('Each stat that comes up is rolled from half of its best to its best:', 'Кожна характеристика, що випаде, дає від половини до повного найкращого значення:', 'Each stat that comes up is rolled from half of its best to its best:'),
  ('You get:', 'Ти отримаєш:', 'You get:'),
  ('You lose:', 'Ти втратиш:', 'You lose:'),
  ('Break it into {0} × {1}', 'Розбити на есенцію: {0} × {1}', 'Break it into {0} × {1}'),
  ('no enchantment yet', 'ще без зачарування', 'no enchantment yet'),
  ('Then you see what it can get and what that costs.', 'Тоді ти побачиш, що вона може отримати й скільки це коштує.', 'Then you see what it can get and what that costs.'),
  ('{0} of {1} possible stats, by chance.', 'характеристик навмання: {0} з {1} можливих.', '{0} of {1} possible stats, by chance.'),
  ('Pick one of the grand enchantments.', 'обери одне з великих зачарувань.', 'Pick one of the grand enchantments.'),
  ('Pick up to {0} of its stats.', 'обери характеристики, найбільше {0}.', 'Pick up to {0} of its stats.'),
  ('Pick a piece first.', 'Спершу обери річ.', 'Pick a piece first.'),
  ('You pick the stats yourself from Enchanting {0} on, and you have {1}.', 'Обирати характеристики можна від Зачаровування {0}, а в тебе {1}.', 'You pick the stats yourself from Enchanting {0} on, and you have {1}.'),
  ('Pick one of them first.', 'Спершу обери одне з них.', 'Pick one of them first.'),
  ('Pick a stat first.', 'Спершу обери характеристику.', 'Pick a stat first.'),
  ('{0} more {1} needed. Essence comes out of gear you break here.', 'Бракує: {0} × {1}. Есенція береться зі спорядження, яке ти тут розбиваєш.', '{0} more {1} needed. Essence comes out of gear you break here.'),
  ('{0} more {1} needed.', 'Бракує: {0} × {1}.', '{0} more {1} needed.'),
  ('Enchant', 'Зачарувати', 'Enchant'),
  ('Waiting here', 'Чекає тут', 'Waiting here'),
  ('{0} an hour{1}', '{0} за годину{1}', '{0} an hour{1}'),
  ('guards ×{0}', 'охоронці ×{0}', 'guards ×{0}'),
  ('Costs a day', 'Коштує за добу', 'Costs a day'),
  ('treasury {0}', 'скарбниця {0}', 'treasury {0}'),
  ('In storage: {0}', 'На складі: {0}', 'In storage: {0}'),
  ('Collect {0} gold', 'Забрати {0} золота', 'Collect {0} gold'),
  ('Collect the goods', 'Забрати товари', 'Collect the goods'),
  ('To level {0} · {1} gold', 'До рівня {0} · {1} золота', 'To level {0} · {1} gold'),
  ('{0} gold a day each, from the treasury. The first day is paid when you hire them.', 'Кожен коштує {0} золота за добу, зі скарбниці. За першу добу платиш одразу, коли наймаєш.', '{0} gold a day each, from the treasury. The first day is paid when you hire them.'),
  ('The treasury cannot pay one more soldier: {0} gold for the first day.', 'Скарбниця не може оплатити ще одного солдата: {0} золота за першу добу.', 'The treasury cannot pay one more soldier: {0} gold for the first day.'),
  ('The garrison is full. A higher level holds more.', 'Гарнізон повний. На вищому рівні вміститься більше.', 'The garrison is full. A higher level holds more.'),
  ('Improvements', 'Покращення', 'Improvements'),
  ('{0} made', 'зроблено: {0}', '{0} made'),
  ('Set the laws of the city', 'Встановити закони міста', 'Set the laws of the city'),
  ('Road toll (gold per journey into the land)', 'Мито на шляху (золота за подорож у цю землю)', 'Road toll (gold per journey into the land)'),
  ('Tear it down…', 'Знести…', 'Tear it down…'),
  ('An officer walks here to have it done.', 'Щоб це зробити, сюди має прийти офіцер.', 'An officer walks here to have it done.'),
  ('Walk here to collect it.', 'Прийди сюди, щоб забрати.', 'Walk here to collect it.'),
  ('Walk here to raid it.', 'Прийди сюди, щоб здійснити набіг.', 'Walk here to raid it.'),
  ('Raiders are at the gate.', 'Біля брами нападники.', 'Raiders are at the gate.'),
  ('Nothing waits here yet.', 'Тут іще нічого не назбиралося.', 'Nothing waits here yet.'),
  ('Somebody attacks it right now.', 'Саме зараз тут уже хтось нападає.', 'Somebody attacks it right now.'),
  ('It is still recovering from the last raid.', 'Поселення ще відновлюється після останнього набігу.', 'It is still recovering from the last raid.'),
  ('You have no health left.', 'У тебе не лишилося здоров''я.', 'You have no health left.'),
  ('{0}, recovering for {1}. It gives its land nothing for now.', '{0}, відновлення ще {1}. Поки що нічого не дає своїй землі.', '{0}, recovering for {1}. It gives its land nothing for now.'),
  ('{0} The building grows on the map as its level rises.', '{0} Що вищий рівень, то більша будівля на мапі.', '{0} The building grows on the map as its level rises.'),
  ('The land and its food', 'Земля та її їжа', 'The land and its food'),
  ('👥 {0}/{1} people · 🌾 {2} food · ⚖ {3} stability', '👥 люди {0}/{1} · 🌾 їжа {2} · ⚖ стабільність {3}', '👥 {0}/{1} people · 🌾 {2} food · ⚖ {3} stability'),
  ('Settlements', 'Поселення', 'Settlements'),
  ('{0} · level {1}{2} · {3}', '{0} · рівень {1}{2} · {3}', '{0} · level {1}{2} · {3}'),
  ('Manage', 'Керувати', 'Manage'),
  ('{0} gold waits', 'чекає золота: {0}', '{0} gold waits'),
  ('goods in storage', 'товари на складі', 'goods in storage'),
  ('{0} already going up', 'уже зводиться: {0}', '{0} already going up'),
  ('Only {0} can go up at a time: finish one first.', 'Одночасно можна зводити щонайбільше {0}: спершу заверши розпочате.', 'Only {0} can go up at a time: finish one first.'),
  ('Trainers to invite or hire', 'Наставники, яких можна запросити чи найняти', 'Trainers to invite or hire'),
  ('Show all {0} metals', 'Показати всі метали ({0})', 'Show all {0} metals'),
  ('You have none of these with you.', 'При тобі немає жодного з них.', 'You have none of these with you.'),
  ('instead of {0}', 'замість: {0}', 'instead of {0}'),
  ('none yet, {0} ingots for all of them', 'ще немає, злитків на всі: {0}', 'none yet, {0} ingots for all of them'),
  ('Materials with you: {0} of {1}', 'Матеріалів при тобі: {0} з {1}', 'Materials with you: {0} of {1}'),
  ('Pick another material for a part first.', 'Спершу обери для якоїсь частини інший матеріал.', 'Pick another material for a part first.'),
  ('Half of the old part comes back.', 'Половина матеріалів старої частини повернеться.', 'Half of the old part comes back.'),
  ('Every place aboard is taken.', 'Усі місця на борту зайняті.', 'Every place aboard is taken.'),
  ('Click any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.', 'Клацни будь-яку воду на мапі або обери порт. Найшвидший шлях іде від води до води й оминає бурі, які тобі видно.', 'Click any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.'),
  ('Tap any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.', 'Торкнися будь-якої води на мапі або обери порт. Найшвидший шлях іде від води до води й оминає бурі, які тобі видно.', 'Tap any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.'),
  (': {0}, +{1} bag slots.', ': {0}, місць у сумці: +{1}.', ': {0}, +{1} bag slots.'),
  ('{0}× as fast, {1}× on long roads', 'швидкість ×{0}, на довгих дорогах ×{1}', '{0}× as fast, {1}× on long roads'),
  ('+{0} bag slots, +{1} materials', 'місць у сумці: +{0}, матеріалів: +{1}', '+{0} bag slots, +{1} materials'),
  ('Not faster than the horse you ride.', 'Не швидший за коня, на якому ти їздиш.', 'Not faster than the horse you ride.'),
  ('All {0} places are taken. Part ways with someone to hire another.', 'Усі місця зайняті ({0}). Відпусти когось, щоб найняти іншого.', 'All {0} places are taken. Part ways with someone to hire another.'),
  ('Your companions', 'Твої супутники', 'Your companions'),
  ('Register for {0} gold', 'Зареєструватися за {0} золота', 'Register for {0} gold'),
  ('It is full, so you cannot buy: sell something here first.', 'Вона повна, тому купити не можна: спершу продай тут щось.', 'It is full, so you cannot buy: sell something here first.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0341 migration'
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
