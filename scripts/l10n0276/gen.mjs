#!/usr/bin/env node
// v0.36.6: appends the Ukrainian texts of the islands and the port cities to supabase/migrations/0276_islands.sql. Ukrainian only (Arsen, Dec 14).
// Names and lines come from uk.mjs, interface texts from ui.mjs. Everything that is put together from names (loot, garrisons, gathering places,
// bounties) is put together here, with the name in quotes so that it needs no case ending. A text of the islands without a translation stops the script.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0276)
//   node scripts/l10n0276/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { LANDS, FAMS, MONS, NOUNS, TOWNS } from './uk.mjs';
import { UI } from './ui.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0276_islands.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0276/gen.mjs) ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
const problems = [];
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of UI) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if (ph(en) !== ph(uk) || tags(en) !== tags(uk)) problems.push(`placeholders or tags differ: "${en.slice(0, 60)}"`);
}

const db = new pg.Client({ connectionString: url });
await db.connect();
const rows = async (q) => (await db.query(q)).rows;
const content = new Set((await rows('select txt from public.tr_content_rows()')).map((r) => r.txt));
const own = `(r.id like 'il\\_%' or z.id in (select id from ports))`;
const ports = `with ports as (select unnest(array['kaldhavn', 'bellquay', 'lionhaven', 'cindermouth', 'mosshithe', 'bannerhaven', 'g_water_kaldhavn', 'g_water_bellquay',
  'g_water_lionhaven', 'g_water_cindermouth', 'g_water_mosshithe', 'g_water_bannerhaven']) id)`;
const lands = await rows(`select r.id, r.name, r.description, r.entry, z.name place, z.description about from public.regions r join public.zones z on z.id = r.entry where r.id like 'il\\_%'`);
const zones = await rows(`${ports} select z.id, z.name, z.description from public.zones z join public.regions r on r.id = z.region where ${own}`);
const mons = await rows(`select m.id, m.name, m.flavor, m.kind from public.monsters m join public.zones z on z.id = m.zone_id where z.region like 'il\\_%'`);
const items = await rows(`select i.name, i.flavor from public.item_templates i where i.id like 'loc\\_ip\\_%' or i.id in (select 'sig_' || m.id from public.monsters m join public.zones z on z.id = m.zone_id where z.region like 'il\\_%')`);
const quests = await rows(`select q.title, q.intro from public.quests q where q.land like 'il\\_%'`);
await db.end();

const the = (s) => s.replace(/^The /, '');
const fam = new Map(FAMS);
/** A name in quotes: «» outside, „“ for a name that has its own. */
const q1 = (s) => `«${s.replace(/«/g, '„').replace(/»/g, '“')}»`;
const out = new Map();
const add = (en, uk) => { if (en) out.set(en, uk ? uk.replace(/(?<=\p{L})'(?=\p{L})/gu, '’') : null); };

// Lands, their hunting places and their lords
const place = new Map(), land = new Map(), who = new Map();
for (const l of lands) {
  const uk = LANDS[l.name];
  if (!uk) { problems.push(`no land ${l.name}`); continue; }
  land.set(l.name, uk[0]); place.set(l.place, uk[2]);
  add(l.name, uk[0]); add(l.description, uk[1]); add(l.place, uk[2]); add(l.about, fam.get(l.about));
}
for (const m of mons) {
  const g = /^(.*) Garrison$/.exec(m.name);
  if (g) {
    const uk = [...land].find(([en]) => the(en) === g[1])?.[1] ?? '';
    who.set(m.name, `Гарнізон ${q1(uk)}`); add(m.name, who.get(m.name)); add(m.flavor, `Тут стоять солдати того, хто тримає острів ${q1(uk)}.`);
    continue;
  }
  const uk = MONS[m.name];
  if (uk) { who.set(m.name, uk[0]); add(m.name, uk[0]); add(m.flavor, uk[1] ?? fam.get(m.flavor)); }
}
{
  // A lord is named with their island.
  const lordOf = new Map();
  for (const q of quests) { const m = /^(.*) holds (.*)\. The harbourmasters have put/.exec(q.intro); if (m) lordOf.set(m[1], m[2]); }
  for (const m of mons) if (!who.has(m.name)) {
    const uk = LANDS[lordOf.get(m.name)]?.[3];
    who.set(m.name, uk); add(m.name, uk); add(m.flavor, fam.get(m.flavor));
  }
}

// Gathering places, garrisons, villages, ports
const SITE = { Diggings: 'Копальні', Timberwood: 'Лісосіка', 'Herb Glade': 'Трав’яна галявина', Shore: 'Берег', Lake: 'Озеро', 'Ice Holes': 'Ополонки', Wharf: 'Причал' };
const ABOUT = {
  'Old workings in the rock above the tide. Bring a pickaxe; ore and sometimes gems wait inside.': 'Старі виробки в скелі, вище за приплив. Візьміть кайло: усередині чекає руда, а часом і самоцвіти.',
  'Wind-bent timber, tough and full of salt. Good for planks and hafts. Bring a woodaxe.': 'Зігнуті вітром дерева, міцні й просолені. Добрі на дошки й держаки. Візьміть сокиру.',
  'Herbs that only grow where the spray reaches them. Bring a sickle.': 'Трави, що ростуть лише там, куди долітають бризки. Візьміть серп.',
  'Holes cut through the ice. Bring a fishing rod and warm gloves: cold-water fish.': 'Прорубані в кризі ополонки. Візьміть вудку й теплі рукавиці: тут холодноводна риба.',
  'Still water in the middle of the island, fresh as rain. Bring a fishing rod: lake fish and crayfish.': 'Тиха вода посеред острова, прісна, мов дощ. Візьміть вудку: тут озерна риба й раки.',
  'Rocks and shingle where the sea comes in. Bring a fishing rod: sea fish, shellfish, roe and kelp.': 'Скелі й галька, куди заходить море. Візьміть вудку: тут морська риба, молюски, ікра й водорості.',
  'A plank wharf with mooring posts, watched from the town wall. Bring a fishing rod. Nothing lairs here.': 'Дощатий причал зі стовпами для линв, за яким наглядають із міського муру. Візьміть вудку. Лігв тут немає.',
};
const named = new Map([...land].map(([en, uk]) => [the(en), uk]));
for (const z of zones) {
  if (place.has(z.name)) continue;
  const town = TOWNS[z.name];
  if (town) { add(z.name, town[0]); add(z.description, town[1]); continue; }
  const kind = Object.keys(SITE).find((k) => z.name.endsWith(' ' + k));
  const of = kind && z.name.slice(0, -kind.length - 1), uk = named.get(of) ?? named.get(the(of ?? '')) ?? TOWNS[of]?.[0];
  add(z.name, uk && `${SITE[kind]} ${q1(uk)}`);
  add(z.description, ABOUT[z.description]);
}

// Loot: "Boarding Brute's Marlinspike", "Tallow Pools Hearth Locket"
const nouns = Object.keys(NOUNS).sort((a, b) => b.length - a.length);
const placeThe = new Map([...place].map(([en, uk]) => [the(en), uk]));
for (const i of items) {
  const noun = nouns.find((n) => i.name.endsWith(' ' + n));
  const of = noun ? i.name.slice(0, -noun.length - 1) : '', bare = of.replace(/'s$/, '').replace(/s'$/, 's');
  const uk = who.get(of) ?? who.get(bare) ?? placeThe.get(of) ?? placeThe.get(the(of)) ?? placeThe.get(bare)
    ?? [...who].find(([en]) => the(en) === of || the(en) === bare)?.[1];
  add(i.name, noun && uk && `${NOUNS[noun]} ${q1(uk)}`);
  let m;
  if ((m = /^A keepsake of (.*)\. Any monster there may carry one, but seldom\.$/.exec(i.flavor))) add(i.flavor, `Пам’ятка з місця ${q1(place.get(m[1]) ?? '')}. Її може мати будь-який тамтешній ворог, але рідко.`);
  else if ((m = /^Made and worn only around (.*); any monster there may drop it\.$/.exec(i.flavor))) add(i.flavor, `Таке роблять і носять лише тут: ${place.get(m[1])}. Може випасти з будь-якого тамтешнього ворога.`);
  else if ((m = /^Only the (.*) of (.*) drops this\.$/.exec(i.flavor)) || (m = /^Only (.*) of (.*) drops this\.$/.exec(i.flavor))) add(i.flavor, `Здобич лише з одного ворога: ${who.get(m[1]) ?? who.get('The ' + m[1])} (${land.get(m[2])}).`);
  else add(i.flavor, undefined);
}

// Bounties
for (const q of quests) {
  let m;
  if ((m = /^Bounty: (.*)$/.exec(q.title))) add(q.title, `Винагорода: ${land.get(m[1])}`);
  else if ((m = /^Wanted: (.*)$/.exec(q.title))) add(q.title, `Розшук: ${who.get(m[1])}`);
  if ((m = /^The harbourmasters pay for every beast culled on (.*), because ships will not land there otherwise\. Fifteen will do\.$/.exec(q.intro)))
    add(q.intro, `Начальники портів платять за кожного звіра, вбитого на острові ${q1(land.get(m[1]))}, бо інакше кораблі туди не пристають. П’ятнадцяти вистачить.`);
  else if ((m = /^(.*) holds (.*)\. The harbourmasters have put a price on that head\. Look for the lair; do not go alone if you can help it\.$/.exec(q.intro)))
    add(q.intro, `Острів ${q1(land.get(m[2]))} тримає ворог на ім’я ${q1(who.get(m[1]) ?? '')}. Начальники портів призначили ціну за цю голову. Шукайте лігво й, коли можна, не йдіть самі.`);
}

const CONTENT = [];
for (const [en, uk] of out) {
  if (!content.has(en)) continue;   // not shown by itself
  if (!uk || /undefined|null|«»/.test(uk)) problems.push(`no Ukrainian: "${en.slice(0, 90)}"`);
  else CONTENT.push([en, uk]);
}
if (process.argv.includes('--list')) { for (const r of CONTENT) console.log(r.join('\t')); }
if (problems.length) { console.error(problems.slice(0, 60).join('\n') + `\n${problems.length} problems`); process.exit(1); }

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const block = (section, list) => `with t(k, uk) as (values
${list.map(([k, uk]) => `  (${q(k)}, ${q(uk)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${section}', t.k, t.uk, t.k, 'v0.36.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`;
const seed = [MARK,
  `-- Interface, guide and patch notes (${UI.length})`, block('ui', UI),
  `-- Islands, ports, monsters, loot and bounties (${CONTENT.length})`, block('content', CONTENT),
  'notify pgrst, \'reload schema\';', ''].join('\n');
let sql = readFileSync(OUT, 'utf8');
const at = sql.indexOf(MARK);
sql = at >= 0 ? sql.slice(0, at) : sql.replace(/\nnotify pgrst, 'reload schema';\n$/, '\n');
writeFileSync(OUT, sql + seed);
console.log(`0276: ${UI.length} ui, ${CONTENT.length} content rows`);
