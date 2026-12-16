-- v0.27.2: the gloom starts at the city walls, and only at night. Re-runnable. Needs 0203.
--
-- Arsen (2026-12-16): outside the city at night he took no damage (0203 put a barrier over the city's whole land
-- and over all of Hearthmoor Isle), and the dark must deal absolutely no damage by day.
--
-- * By day the gloom takes nothing and healing is the usual (gloom_day_tick 0, gloom_day_regen 0). Dungeons used
--   the day numbers, so nothing is taken underground at any hour.
-- * The barrier of a Great Hearth ends at the city walls. regions.gloom now starts at 1: the city's own land (and
--   the lands next to a capital, and Hearthmoor Isle), then one more for every land farther out.
-- * Heroes below level 3 are spared, as they are from night ambushes.

-- HP is written down first, so the new rules count from now and not from each hero's last change.
update public.characters set hp = public.hp_at(id, now()), hp_updated_at = now() where hp_updated_at < now();

update public.combat_tune set val = 0, note = 'share of max HP the gloom takes every 5 s by day: nothing (v0.27.2)' where key = 'gloom_day_tick';
update public.combat_tune set val = 0, note = 'natural healing by day = 1 / (1 + this x gloom): the usual (v0.27.2)' where key = 'gloom_day_regen';
update public.combat_tune set note = 'share of max HP the gloom takes every 5 s at night, in the land around a city (gloom 1)' where key = 'gloom_night_tick';
update public.combat_tune set note = 'gloom damage grows with gloom ^ this' where key = 'gloom_exp';

-- regions.gloom: 1 in a city's own land, in the lands next to a capital and on Hearthmoor Isle; +1 per land farther.
create or replace function public.gloom_rebuild() returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.hearths (zone, radius)
  select z.id, 0 from public.zones z where z.city on conflict (zone) do nothing;

  create temp table _gl on commit drop as
  with recursive walk(region, hearth, d) as (
    select z.region, h.zone, -h.radius from public.hearths h join public.zones z on z.id = h.zone
    union
    select case when rr.a = w.region then rr.b else rr.a end, w.hearth, w.d + 1
      from walk w join public.region_roads rr on rr.a = w.region or rr.b = w.region
     where w.d < 14
  )
  select distinct on (region) region, hearth, greatest(0, d) + 1 as gloom from walk order by region, d, hearth;

  update public.regions r
     set gloom = case when public.on_isle(r.id) then 1 else coalesce(g.gloom, 4) end,
         hearth = case when public.on_isle(r.id) then 'hearthmoor' else g.hearth end,
         wcell = coalesce(r.continent, 'main') || ':' || round(r.x / 9) || ':' || round(r.y / 9)
    from (select r2.id, g2.gloom, g2.hearth from public.regions r2 left join _gl g2 on g2.region = r2.id) g
   where g.id = r.id
     and (r.gloom, r.hearth, r.wcell) is distinct from
         (case when public.on_isle(r.id) then 1 else coalesce(g.gloom, 4) end,
          case when public.on_isle(r.id) then 'hearthmoor' else g.hearth end,
          coalesce(r.continent, 'main') || ':' || round(r.x / 9) || ':' || round(r.y / 9));
  drop table _gl;
end $$;
revoke all on function public.gloom_rebuild() from public, anon, authenticated;
select public.gloom_rebuild();

-- Where the hero is for the gloom. New heroes (below level 3) are spared.
create or replace function public.hero_gloom(c public.characters) returns integer language plpgsql stable as $$
declare g integer;
begin
  if not public.clime_on() or c.action in ('fight', 'pvp') or c.level < 3 then return 0; end if;
  if c.action = 'travel' and c.action_zone is not null then
    select r.gloom into g from public.zones z join public.regions r on r.id = z.region where z.id = c.action_zone;
    return coalesce(g, 0);
  end if;
  return public.zone_gloom(c.location);
end $$;

-- ---- Ukrainian (written by scripts/l10n0204/gen.mjs) ----
-- Interface, patch notes and journal lines (24)
with t(k, uk, src) as (values
  ('<strong>Night</strong> runs from dusk to dawn, about 21:00 to 05:00. Until dawn every ordinary monster outside a hearth place is aggressive: they ambush about 2.5 times as often (on arrival, on the road, while gathering, on Auto-Battle), come to the noise of a fight more often, and find a hero who stands idle in the wild within a few minutes. A fight won out there at night pays 15% more XP, plus 2% for every step of gloom. Heroes below level 3 are left alone.', '<strong>Ніч</strong> триває від сутінок до світанку, приблизно з 21:00 до 05:00. До світанку кожен звичайний монстр поза місцями з вогнищем агресивний: вони влаштовують засідки приблизно у 2,5 раза частіше (після прибуття, в дорозі, під час збирання, в Автобої), частіше збігаються на шум бою і за кілька хвилин знаходять героя, який стоїть без діла в дикій місцевості. Бій, виграний там уночі, дає на 15% більше досвіду, плюс 2% за кожен ступінь мороку. Героїв до 3 рівня не чіпають.', '<strong>Night</strong> runs from dusk to dawn, about 21:00 to 05:00. Until dawn every ordinary monster outside a hearth place is aggressive: they ambush about 2.5 times as often (on arrival, on the road, while gathering, on Auto-Battle), come to the noise of a fight more often, and find a hero who stands idle in the wild within a few minutes. A fight won out there at night pays 15% more XP, plus 2% for every step of gloom. Heroes below level 3 are left alone.'),
  ('<strong>Hearths.</strong> Every city keeps a Great Hearth. Its light is a barrier that ends at the city walls. Cities, villages (each keeps a hearth-stone) and guild settlements are <strong>hearth places</strong>: nothing hunts you there, by day or night.', '<strong>Вогнища.</strong> Кожне місто береже Велике Вогнище. Його світло стоїть бар''єром, який закінчується на міських мурах. Міста, села (кожне береже вогнищевий камінь) і поселення гільдій — це <strong>місця з вогнищем</strong>: там на вас ніхто не полює ні вдень, ні вночі.', '<strong>Hearths.</strong> Every city keeps a Great Hearth. Its light is a barrier that ends at the city walls. Cities, villages (each keeps a hearth-stone) and guild settlements are <strong>hearth places</strong>: nothing hunts you there, by day or night.'),
  ('<strong>The gloom</strong> (v0.27.2) is everything outside hearth places. By day it takes nothing and you heal as usual. At night the dark takes a share of your max HP every 5 seconds and natural healing stops: 0.6% in the land around a city (gloom 1; the lands next to a capital and Hearthmoor Isle count as 1 too), growing with every land farther out (about 1.2% at gloom 3, 2.7% at gloom 10). Heroes below level 3 are spared. Dungeons are underground: no gloom and no weather there.', '<strong>Морок</strong> (v0.27.2) — це все поза місцями з вогнищем. Удень він не забирає нічого, і ви гоїтеся як звичайно. Уночі темрява кожні 5 секунд забирає частку вашого максимального HP, а природне загоєння зупиняється: 0,6% у землі довкола міста (морок 1; землі поруч зі столицею та острів Гартмур теж рахуються як 1), і більше з кожною дальшою землею (близько 1,2% при мороці 3, 2,7% при мороці 10). Героїв до 3 рівня морок не чіпає. Підземелля лежать під землею: там немає ні мороку, ні погоди.', '<strong>The gloom</strong> (v0.27.2) is everything outside hearth places. By day it takes nothing and you heal as usual. At night the dark takes a share of your max HP every 5 seconds and natural healing stops: 0.6% in the land around a city (gloom 1; the lands next to a capital and Hearthmoor Isle count as 1 too), growing with every land farther out (about 1.2% at gloom 3, 2.7% at gloom 10). Heroes below level 3 are spared. Dungeons are underground: no gloom and no weather there.'),
  ('The land panel on the world map shows the gloom of a land, which hearth is nearest, and the weather there now.', 'Панель землі на карті світу показує морок землі, яке вогнище найближче і яка там зараз погода.', 'The land panel on the world map shows the gloom of a land, which hearth is nearest, and the weather there now.'),
  ('Underground', 'Під землею', 'Underground'),
  ('Beyond the walls', 'За мурами', 'Beyond the walls'),
  ('Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross, and the barrier ends at the city walls. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe. Everywhere else is the gloom.', 'Кожне місто береже Велике Вогнище, запалене від давнього вогнищевого вогню. Його світло стоїть бар''єром, якого темрява не може перетнути, і цей бар''єр закінчується на міських мурах. Села й поселення гільдій бережуть вогнищевий камінь з однією жариною: саме це місце безпечне. Усе інше — морок.', 'Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross, and the barrier ends at the city walls. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe. Everywhere else is the gloom.'),
  ('By day the sun holds the gloom down: it takes nothing and you heal as usual. At night, outside a hearth place, your wounds do not close and the dark takes a share of your HP every 5 seconds. It is weakest in the land around a city (gloom 1) and grows with every land farther out. Weather and season change it too. Heroes below level 3 are spared.', 'Удень сонце притискає морок: він не забирає нічого, і ви гоїтеся як звичайно. Уночі поза місцями з вогнищем рани не гояться, а темрява кожні 5 секунд забирає частку вашого HP. Найслабша вона в землі довкола міста (морок 1) і міцнішає з кожною дальшою землею. Погода й пора року теж її змінюють. Героїв до 3 рівня вона не чіпає.', 'By day the sun holds the gloom down: it takes nothing and you heal as usual. At night, outside a hearth place, your wounds do not close and the dark takes a share of your HP every 5 seconds. It is weakest in the land around a city (gloom 1) and grows with every land farther out. Weather and season change it too. Heroes below level 3 are spared.'),
  ('Gloom of the land', 'Морок землі', 'Gloom of the land'),
  ('On Auto-Battle, while gathering and on the road you keep a fire at night: the dark takes half as much, and you heal at {0}% of the usual speed. If even that cannot keep up, Auto-Battle stops.', 'В Автобої, під час збирання та в дорозі ви вночі тримаєте вогонь: темрява забирає вдвічі менше, а ви гоїтеся на {0}% звичної швидкості. Якщо й цього не досить, Автобій зупиняється.', 'On Auto-Battle, while gathering and on the road you keep a fire at night: the dark takes half as much, and you heal at {0}% of the usual speed. If even that cannot keep up, Auto-Battle stops.'),
  ('Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {0}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{1}% XP, and {2}% more for every step of gloom. Dungeons are underground: no night, no gloom and no weather there.', 'Ніч: від сутінок до світанку кожен звичайний монстр поза місцями з вогнищем стає агресивним: вони влаштовують засідки приблизно в {0}× частіше, частіше збігаються на шум бою і знаходять героя, який стоїть без діла в дикій місцевості. Бій, виграний там уночі, дає +{1}% досвіду і ще {2}% за кожен ступінь мороку. Підземелля лежать під землею: там немає ні ночі, ні мороку, ні погоди.', 'Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {0}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{1}% XP, and {2}% more for every step of gloom. Dungeons are underground: no night, no gloom and no weather there.'),
  ('The map shows the gloom of each land and which hearth is nearest.', 'Карта показує морок кожної землі і яке вогнище найближче.', 'The map shows the gloom of each land and which hearth is nearest.'),
  ('🌑 {0} At night the dark takes HP every 5 s outside cities and villages.', '🌑 {0} Уночі темрява забирає HP кожні 5 с поза містами й селами.', '🌑 {0} At night the dark takes HP every 5 s outside cities and villages.'),
  ('Gloom {0}, nearest Great Hearth: {1}.', 'Морок {0}, найближче Велике Вогнище: {1}.', 'Gloom {0}, nearest Great Hearth: {1}.'),
  ('Until dawn the dark takes HP out here.', 'До світанку темрява забирає тут HP.', 'Until dawn the dark takes HP out here.'),
  ('By day the dark takes nothing.', 'Удень темрява не забирає нічого.', 'By day the dark takes nothing.'),
  ('Night at the walls', 'Ніч біля мурів', 'Night at the walls'),
  ('The gloom now starts at the city walls. Outside cities, villages and guild settlements the dark takes HP at night everywhere, Hearthmoor Isle included: 0.6% of your HP every 5 seconds in the land around a city, and more with every land farther out. Before, a city''s whole land and the whole isle were covered.', 'Морок тепер починається від міських мурів. Поза містами, селами й поселеннями гільдій темрява вночі забирає HP всюди, і на острові Гартмур теж: 0,6% вашого HP кожні 5 секунд у землі довкола міста і більше з кожною дальшою землею. Раніше вся земля міста й увесь острів були накриті.', 'The gloom now starts at the city walls. Outside cities, villages and guild settlements the dark takes HP at night everywhere, Hearthmoor Isle included: 0.6% of your HP every 5 seconds in the land around a city, and more with every land farther out. Before, a city''s whole land and the whole isle were covered.'),
  ('By day the dark takes nothing at all, and you heal at the usual speed everywhere. Dungeons are free of the gloom at any hour.', 'Удень темрява не забирає взагалі нічого, і ви всюди гоїтеся зі звичною швидкістю. У підземеллях мороку немає о будь-якій годині.', 'By day the dark takes nothing at all, and you heal at the usual speed everywhere. Dungeons are free of the gloom at any hour.'),
  ('Heroes below level 3 are spared by the gloom, as they are by night ambushes. Auto-Battle, gathering and travel still keep a fire that halves the damage and keeps you healing.', 'Героїв до 3 рівня морок не чіпає, як і нічні засідки. Автобій, збирання й подорож і далі тримають вогонь, який удвічі зменшує шкоду і дає гоїтися.', 'Heroes below level 3 are spared by the gloom, as they are by night ambushes. Auto-Battle, gathering and travel still keep a fire that halves the damage and keeps you healing.'),
  ('The sky window, the map and the guide now show the gloom of a land as a number: 1 around a city, growing with distance.', 'Вікно неба, карта й довідник тепер показують морок землі числом: 1 довкола міста, і більше з відстанню.', 'The sky window, the map and the guide now show the gloom of a land as a number: 1 around a city, growing with distance.'),
  ('Walk out of the gate at night and keep walking. You will be cold, and hunted, and the dark will take a little of you with every few breaths. That is the edge, and it lies at the wall. The Great Hearth keeps the dark off these streets, and thins it as far as the shore. It is why this isle was still here for the valley to flee to.', 'Вийди вночі за браму і йди собі. Тобі буде холодно, на тебе полюватимуть, і темрява з кожними кількома подихами забиратиме з тебе потроху. Оце і є край, і лежить він біля муру. Велике Вогнище не пускає темряву на ці вулиці й розріджує її аж до берега. Тому цей острів і лишився, щоб долині було куди тікати.', 'Walk out of the gate at night and keep walking. You will be cold, and hunted, and the dark will take a little of you with every few breaths. That is the edge, and it lies at the wall. The Great Hearth keeps the dark off these streets, and thins it as far as the shore. It is why this isle was still here for the valley to flee to.'),
  ('Every city over the water keeps a Great Hearth, lit from a coal of the old fire. Each holds a barrier as far as its own walls, and its glow thins the dark over the land around. A capital, where a hundred keepers feed the fire, thins it one land further. And every village worth the name keeps a hearth-stone with one ember in it: enough to make the green itself safe, and no more.', 'Кожне місто за водою береже Велике Вогнище, запалене від жарини давнього вогню. Кожне тримає бар''єр до власних мурів, а його заграва розріджує темряву над землею довкола. Столиця, де вогонь годує сотня хранителів, розріджує її на одну землю далі. А кожне село, варте цієї назви, береже вогнищевий камінь з однією жариною: досить, щоб сам вигін був безпечний, і не більше.', 'Every city over the water keeps a Great Hearth, lit from a coal of the old fire. Each holds a barrier as far as its own walls, and its glow thins the dark over the land around. A capital, where a hundred keepers feed the fire, thins it one land further. And every village worth the name keeps a hearth-stone with one ember in it: enough to make the green itself safe, and no more.'),
  ('Past the walls is what we call the gloom. It is the dark that came with the thorns. The sun holds it down, so by day it takes nothing. After dusk it takes the warmth out of you: a little with every few breaths, and more the farther you are from a hearth. Wounds do not close out there at night. A camp fire helps. A hearth-stone helps more.', 'За мурами те, що ми звемо мороком. Це темрява, яка прийшла з тернами. Сонце притискає її, тож удень вона не забирає нічого. Після сутінок вона забирає з тебе тепло: потроху з кожними кількома подихами, і більше що далі ти від вогнища. Уночі рани там не гояться. Табірне вогнище допомагає. Вогнищевий камінь допомагає більше.', 'Past the walls is what we call the gloom. It is the dark that came with the thorns. The sun holds it down, so by day it takes nothing. After dusk it takes the warmth out of you: a little with every few breaths, and more the farther you are from a hearth. Wounds do not close out there at night. A camp fire helps. A hearth-stone helps more.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
