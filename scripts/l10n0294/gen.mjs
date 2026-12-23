#!/usr/bin/env node
// v0.38.6: appends the missing Ukrainian texts
// to supabase/migrations/0294_sunless_coast.sql. Ukrainian only (Arsen, Dec 14).
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script,
// and so does a new text of the Sunless Coast that has no Ukrainian.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0294)
//   npx tsx scripts/l10n0294/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI, CODE } from './uk.mjs';
import { LANDS, TOWNS } from './lands.mjs';
import { BEASTS, FAMILY, PIECES } from './beasts.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0294_sunless_coast.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0294/gen.mjs) ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
const problems = [];
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of UI) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if (ph(en) !== ph(uk) || tags(en) !== tags(uk)) problems.push(`placeholders or tags differ: "${en.slice(0, 60)}"`);
}
const codes = JSON.parse(readFileSync(ROOT + 'src/lib/textcodes.json', 'utf8')).codes;
for (const [k, uk, en] of CODE) {
  if (!codes[k] || codes[k].text !== en) problems.push(`code ${k} text differs`);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: ${k}`);
}

/** The one task of the board that needs no party. */
const LAMPS = {
  'Keep the lamps burning': ['Нехай лампи горять', 'Ліхтарників у Ґнотовій Гавані дев’ятеро, а ламп дев’яносто чотири. Куди б ви не йшли узбережжям, беріть із собою дрова й підкладайте в кожну лампу, яку минаєте. Шістдесят колод, це шість годин дня для когось.'],
};

const db = new pg.Client({ connectionString: url });
await db.connect();
const rows = async (q) => (await db.query(q)).rows;
const content = new Set((await rows('select txt from public.tr_content_rows()')).map((r) => r.txt));
const lands = await rows(`select r.id, r.name, r.description, z.name place, z.description about,
    (select m.name from public.monsters m where m.zone_id = z.id and m.kind = 'boss') lord
  from public.regions r join public.zones z on z.id = r.entry where r.continent = 'sunless' order by r.id`);
const zones = await rows(`select z.id, z.name, z.description from public.zones z join public.regions r on r.id = z.region where r.continent = 'sunless' and z.id <> r.entry order by z.id`);
const mons = await rows(`select distinct m.name, m.flavor, m.kind from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.continent = 'sunless' order by m.name, m.flavor`);
const pieces = await rows(`select i.name, i.flavor from public.item_templates i where i.id like 'sl\\_%' and i.base_id is null order by i.id`);
const quests = await rows(`select q.title, q.intro from public.quests q left join public.regions r on r.id = q.land where r.continent = 'sunless' or q.id = 'lamps_sunless' order by q.id`);
await db.end();

const out = new Map();
const add = (en, uk) => { if (en && content.has(en)) out.set(en, uk ?? null); };
const land = new Map(), lord = new Map();
for (const l of lands) {
  const [name, desc, place, who] = LANDS[l.name] ?? [];
  land.set(l.name, name); lord.set(l.lord, who);
  add(l.name, name); add(l.description, desc); add(l.place, place); add(l.about, FAMILY[l.about]); add(l.lord, who);
}
for (const m of mons) if (!lord.has(m.name)) { add(m.name, BEASTS[m.name]?.[0]); add(m.flavor, BEASTS[m.name]?.[1]); } else add(m.flavor, FAMILY[m.flavor]);
for (const i of pieces) { add(i.name, PIECES[i.name]?.[0]); add(i.flavor, PIECES[i.name]?.[1]); }

// Gathering places are named after their land: "Low Glim Black Shaft"
const SITE = {
  'Black Shaft': 'Чорна шахта', 'Dark Vein': 'Темна жила', 'Gloom Cut': 'Морочний розріз',
  Lanternwood: 'Ліхтарні дерева', 'Amber Grove': 'Бурштиновий гай', 'Glowing Wood': 'Ліс, що світиться',
  Nightlilies: 'Нічні лілії', 'Pale Beds': 'Бліді грядки', 'Lily Field': 'Поле лілій',
  'Black Surf': 'Чорний прибій', 'Night Shore': 'Нічний берег', 'Dark Shallows': 'Темна мілина',
  'Blind Pool': 'Сліпа заводь', 'Ink Pool': 'Чорнильна заводь', 'Black Pool': 'Чорна заводь', 'Lamp Quay': 'Ламповий причал',
};
const ABOUT = {
  'A shaft with a black shine in its walls. That is Gloomsilver: hold up the lamp, and the vein is where the light is missing. Sometimes an Eclipse Stone lies in it. Bring a pickaxe.':
    'Шахта з чорним полиском на стінах. Це морочне срібло: підніміть лампу, і жила там, де бракує світла. Часом у ній лежить камінь затемнення. Візьміть кайло.',
  'Lanternwood: old trees with light in their grain, gold and slow, like honey. They grew here before it was dark. Bring a woodaxe.':
    'Ліхтарні дерева: старі, зі світлом у волокнах, золотим і повільним, мов мед. Вони росли тут, іще коли не було темно. Візьміть сокиру.',
  'Nightlilies, white and wide open. They shut when you hold a light to them, so pick them by feel. Bring a sickle.':
    'Нічні лілії, білі й широко розкриті. Від світла вони стуляються, тож рвіть їх навпомацки. Візьміть серп.',
  'Black water on black stones. What swims here has never seen a hook, or anything else. Bring a fishing rod.':
    'Чорна вода на чорному камінні. Те, що тут плаває, ніколи не бачило гачка й нічого іншого теж. Візьміть вудку.',
  'A pool without a reflection. The fish in it have no eyes and very good manners. Bring a fishing rod.':
    'Заводь без відображення. Риба в ній не має очей, зате має дуже гарні манери. Візьміть вудку.',
  'A long quay with a lamp on every bollard. The fishermen put out a small light on the water, and wait to see who comes. Bring a fishing rod.':
    'Довгий причал із лампою на кожному кнехті. Рибалки пускають на воду маленький вогник і чекають, хто припливе. Візьміть вудку.',
};
const the = (s) => s.replace(/^The /, '');
const named = new Map([...[...land].map(([en, uk]) => [the(en), uk]), ...Object.entries(TOWNS).map(([en, [uk]]) => [en, uk])]);
const kinds = Object.keys(SITE).sort((a, b) => b.length - a.length);
for (const z of zones) {
  if (TOWNS[z.name]) { add(z.name, TOWNS[z.name][0]); add(z.description, TOWNS[z.name][1]); continue; }
  const kind = kinds.find((k) => z.name.endsWith(' ' + k)), uk = kind && named.get(the(z.name.slice(0, -kind.length - 1)));
  add(z.name, uk && `${SITE[kind]} «${uk}»`);
  add(z.description, ABOUT[z.description]);
}

// The board of Wickhaven. A name that has quotation marks of its own gets the inner ones: „“.
const q1 = (s) => `«${(s ?? 'undefined').replace(/«/g, '„').replace(/»/g, '“')}»`;
for (const q of quests) {
  let m;
  if ((m = /^Bounty: (.*)$/.exec(q.title))) add(q.title, `Винагорода: ${land.get(m[1])}`);
  else if ((m = /^Wanted: (.*)$/.exec(q.title))) add(q.title, `Розшук: ${lord.get(m[1])}`);
  if ((m = /^Every beast that is put down in (.*) is one more night that a lamp stays lit\. Five will do\. Go together, and bring a light that somebody can stand over\.$/.exec(q.intro)))
    add(q.intro, `Кожен звір, убитий у землі ${q1(land.get(m[1]))}, це ще одна ніч, коли лампа не згасне. П’ятьох вистачить. Ідіть разом і візьміть світло, над яким хтось зможе стати.`);
  else if ((m = /^(.*) sits in the dark of (.*)\. Bring a party, and bring somebody who can heal\. Wickhaven pays for the proof, and asks you to describe it slowly\.$/.exec(q.intro)))
    add(q.intro, `У темряві землі ${q1(land.get(m[2]))} сидить ворог на ім’я ${q1(lord.get(m[1]))}. Приведіть загін, і нехай хтось у ньому вміє зцілювати. Ґнотова Гавань платить за доказ і просить розповідати повільно.`);
  else if (LAMPS[q.title]) { add(q.title, LAMPS[q.title][0]); add(q.intro, LAMPS[q.title][1]); }
  else add(q.intro, null);
}

const CONTENT = [];
for (const [en, uk] of out) {
  if (!uk || /undefined|null|«»/.test(uk)) problems.push(`no Ukrainian: "${en.slice(0, 90)}"`);
  else CONTENT.push([en, uk]);
}
if (process.argv.includes('--list')) for (const r of CONTENT) console.log(r.join('\t'));
if (problems.length) { console.error(problems.slice(0, 60).join('\n') + `\n${problems.length} problems`); process.exit(1); }

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const block = (section, list) => `with t(k, uk, src) as (values
${list.map(([k, uk, src]) => `  (${q(k)}, ${q(uk)}, ${q(src)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${section}', t.k, t.uk, t.src, 'v0.38.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`;
const seed = [MARK,
  `-- Interface, patch notes and journal lines (${UI.length})`, block('ui', UI.map(([en, uk]) => [en, uk, en])),
  `-- Log lines and errors (${CODE.length})`, block('code', CODE),
  `-- Game content (${CONTENT.length})`, block('content', CONTENT.map(([en, uk]) => [en, uk, en])),
  'notify pgrst, \'reload schema\';', ''].join('\n');
let sql = readFileSync(OUT, 'utf8');
const at = sql.indexOf(MARK);
sql = at >= 0 ? sql.slice(0, at) : sql.replace(/\nnotify pgrst, 'reload schema';\n$/, '\n');
if (!sql.endsWith('\n')) sql += '\n';
writeFileSync(OUT, sql + seed);
console.log(`0294: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
