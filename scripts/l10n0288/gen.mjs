#!/usr/bin/env node
// v0.38.1: appends the missing Ukrainian texts
// to supabase/migrations/0288_whalefall.sql. Ukrainian only (Arsen, Dec 14).
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script,
// and so does a new text of Whalefall that has no Ukrainian.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0288)
//   npx tsx scripts/l10n0288/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI, CODE } from './uk.mjs';
import { LANDS, TOWNS } from './lands.mjs';
import { BEASTS, FAMILY, PIECES } from './beasts.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0288_whalefall.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0288/gen.mjs) ----';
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

const db = new pg.Client({ connectionString: url });
await db.connect();
const rows = async (q) => (await db.query(q)).rows;
const content = new Set((await rows('select txt from public.tr_content_rows()')).map((r) => r.txt));
const lands = await rows(`select r.id, r.name, r.description, z.name place, z.description about,
    (select m.name from public.monsters m where m.zone_id = z.id and m.kind = 'boss') lord
  from public.regions r join public.zones z on z.id = r.entry where r.continent = 'whalefall' order by r.id`);
const zones = await rows(`select z.id, z.name, z.description from public.zones z join public.regions r on r.id = z.region where r.continent = 'whalefall' and z.id <> r.entry order by z.id`);
const mons = await rows(`select distinct m.name, m.flavor, m.kind from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.continent = 'whalefall' order by m.name, m.flavor`);
const pieces = await rows(`select i.name, i.flavor from public.item_templates i where i.id like 'wf\\_%' and i.base_id is null order by i.id`);
const quests = await rows(`select q.title, q.intro from public.quests q join public.regions r on r.id = q.land where r.continent = 'whalefall' order by q.id`);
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

// Gathering places are named after their land: "Ambergris Bone Pit"
const SITE = {
  'Bone Cuts': 'Кістяні розрізи', 'Bone Pit': 'Кістяна яма', 'Marrow Shaft': 'Мозкова шахта',
  'Standing Bonewood': 'Стоячі костодерева', 'Bonewood Grove': 'Гай костодерев', Bonewood: 'Костодерева',
  Marrowcaps: 'Кістяні гриби', 'Cap Field': 'Грибне поле', 'Pale Meadow': 'Бліда лука',
  Undertow: 'Зворотна течія', 'Bone Shallows': 'Кістяна мілина', Shore: 'Берег',
  'Ice Holes': 'Ополонки', 'Black Ice': 'Чорна крига', 'Seal Holes': 'Тюленячі ополонки',
  'Still Pool': 'Тиха заводь', 'Warm Pool': 'Тепла заводь', 'Ichor Pool': 'Сукровична заводь', Wharf: 'Причал',
};
const ABOUT = {
  'Steps cut into the great bone. Deep in it runs Godmarrow, white and heavy, and sometimes a pearl has grown in a hollow. Bring a pickaxe.':
    'Сходинки, вирубані у великій кістці. Глибоко в ній залягає божа кістка, біла й важка, а в порожнинах часом виростає перлина. Візьміть кайло.',
  'Trees that grew on bone and turned into something in between. They ring when you hit them. Bring a woodaxe.':
    'Дерева, що виросли на кістці й стали чимось середнім. Якщо вдарити, вони дзвенять. Візьміть сокиру.',
  'Marrowcaps, white and fat, in every crack where it is warm. Bring a sickle, and do not breathe through your mouth.':
    'Кістяні гриби, білі й гладкі, у кожній теплій щілині. Візьміть серп і не дихайте ротом.',
  'The sea comes in between the bones, and big fish come with it. Bring a fishing rod, and a friend who watches your back.':
    'Між кістками заходить море, а з ним велика риба. Візьміть вудку й друга, який пильнуватиме вашу спину.',
  'Holes in the ice, as black as ink. Bring a fishing rod and warm gloves.': 'Ополонки в кризі, чорні, мов чорнило. Візьміть вудку й теплі рукавиці.',
  'A pool in a hollow of the body, warm and a little too red. Fish live in it. Nobody asks what they eat. Bring a fishing rod.':
    'Заводь у западині тіла, тепла й трохи зачервона. У ній живе риба. Що вона їсть, ніхто не питає. Візьміть вудку.',
  'Planks laid over a rib, with rings for the boats. The guards throw stones at whatever comes out of the water. Bring a fishing rod.':
    'Дошки, покладені на ребро, з кільцями для човнів. Варта кидає каміння в усе, що вилазить із води. Візьміть вудку.',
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

// The board of Ribharbour. A name that has quotation marks of its own gets the inner ones: „“.
const q1 = (s) => `«${(s ?? 'undefined').replace(/«/g, '„').replace(/»/g, '“')}»`;
for (const q of quests) {
  let m;
  if ((m = /^Bounty: (.*)$/.exec(q.title))) add(q.title, `Винагорода: ${land.get(m[1])}`);
  else if ((m = /^Wanted: (.*)$/.exec(q.title))) add(q.title, `Розшук: ${lord.get(m[1])}`);
  if ((m = /^Ribharbour pays for every beast that is put down in (.*)\. Five will do\. Do not go alone: the clerk has stopped writing down the names of those who did\.$/.exec(q.intro)))
    add(q.intro, `Реберна Гавань платить за кожного звіра, убитого в землі ${q1(land.get(m[1]))}. П’ятьох вистачить. Не йдіть самі: писар уже не записує імена тих, хто пішов сам.`);
  else if ((m = /^(.*) holds (.*)\. Bring a party, and bring somebody who can heal\. Ribharbour pays for the proof\.$/.exec(q.intro)))
    add(q.intro, `Землю ${q1(land.get(m[2]))} тримає ворог на ім’я ${q1(lord.get(m[1]))}. Приведіть загін, і нехай хтось у ньому вміє зцілювати. Реберна Гавань платить за доказ.`);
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
  select l.code, '${section}', t.k, t.uk, t.src, 'v0.38.1 migration'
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
console.log(`0288: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
