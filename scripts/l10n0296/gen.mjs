#!/usr/bin/env node
// v0.38.8: appends the missing Ukrainian texts
// to supabase/migrations/0296_worldsend.sql. Ukrainian only (Arsen, Dec 14).
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script,
// and so does a new text of Worldsend that has no Ukrainian.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0296)
//   npx tsx scripts/l10n0296/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI, CODE } from './uk.mjs';
import { LANDS, TOWNS } from './lands.mjs';
import { BEASTS, FAMILY, PIECES } from './beasts.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0296_worldsend.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0296/gen.mjs) ----';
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
const WALK = {
  'Walk the chains': ['Пройдіться ланцюгами', 'Хтось мусить оглянути ланцюги зблизька, а зблизька означає згори. Перейдіть вісім, які вам до вподоби, і скажіть нам, котрі риплять. Перш ніж іти, гляньте, звідки вітер: коли він дме впоперек, не ходить ніхто.'],
};
/** What has no name from the lists: the water, the beast and the ship. */
const MORE = {
  Fins: 'Плавці',
  'The Maw': 'Паща', 'The water runs downhill here, a little. You try not to think about it.': 'Вода тут трохи тече з гори. Ви намагаєтеся про це не думати.',
  'It has swallowed two islands and a lighthouse. The lighthouse still works: that is what you see when it yawns.': 'Він проковтнув два острови й маяк. Маяк досі світить: це його видно, коли він позіхає.',
  'A town that floats. A guild builds it, and a guild sails it.': 'Місто, яке плаває. Будує його гільдія, і пливе на ньому гільдія.',
};

const db = new pg.Client({ connectionString: url });
await db.connect();
const rows = async (q) => (await db.query(q)).rows;
const content = new Set((await rows('select txt from public.tr_content_rows()')).map((r) => r.txt));
const lands = await rows(`select r.id, r.name, r.description, z.name place, z.description about,
    (select m.name from public.monsters m where m.zone_id = z.id and m.kind = 'boss') lord
  from public.regions r join public.zones z on z.id = r.entry where r.continent = 'worldsend' order by r.id`);
const zones = await rows(`select z.id, z.name, z.description from public.zones z join public.regions r on r.id = z.region where r.continent = 'worldsend' and z.id <> r.entry order by z.id`);
const mons = await rows(`select distinct m.name, m.flavor, m.kind from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where r.continent = 'worldsend' order by m.name, m.flavor`);
const pieces = await rows(`select i.name, i.flavor from public.item_templates i where i.id like 'we\\_%' and i.base_id is null order by i.id`);
const quests = await rows(`select q.title, q.intro from public.quests q left join public.regions r on r.id = q.land where r.continent = 'worldsend' or q.id = 'chains_worldsend' order by q.id`);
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
  'Bare Seam': 'Оголений шов', 'Bolt Hole': 'Діра від болта', 'Chain Pit': 'Ланцюгова яма',
  Lastwood: 'Останні дерева', 'Holdfast Wood': 'Чіпкий ліс', 'Last Trees': 'Крайні дерева',
  'Last Roses': 'Останні троянди', 'Rose Bank': 'Трояндовий укіс', 'Rose Hedge': 'Трояндовий живопліт',
  'Quick Water': 'Швидка вода', 'Tipping Water': 'Вода на похилому', 'Last Shallows': 'Остання мілина',
  'Crooked Pool': 'Крива заводь', 'Leaning Tarn': 'Похиле озерце', 'Tilted Pond': 'Скособочений став', 'Rope Quay': 'Линвовий причал',
};
const ABOUT = {
  'The ground is open here, and you can see how the world is fastened. That grey, warm stuff between the stones is Worldsteel. Take what is loose, and leave what is holding something. Bring a pickaxe.':
    'Земля тут розкрита, і видно, як скріплено світ. Те сіре й тепле між камінням і є світова сталь. Беріть, що хитається, а що тримає, лишіть. Візьміть кайло.',
  'Lastwood: small, crooked, and harder than anything, because it has had the wind in its face for nine thousand years. Bring a woodaxe.':
    'Останні дерева: малі, криві й твердіші за все на світі, бо дев’ять тисяч років стоять обличчям до вітру. Візьміть сокиру.',
  'Last Roses grow here, right at the edge, where nobody picks them. Lie down flat, and reach over. Bring a sickle.':
    'Тут ростуть останні троянди, на самісінькому краю, де їх ніхто не рве. Ляжте долілиць і тягніться за край. Візьміть серп.',
  'The water is in a hurry here. What swims in it is strong, or it would not be here any more. Bring a fishing rod.':
    'Вода тут поспішає. Хто в ній плаває, той дужий, бо інакше його б уже тут не було. Візьміть вудку.',
  'A pool that stands higher on one side than on the other. The fish are used to it. Bring a fishing rod.':
    'Заводь, у якій з одного боку вода стоїть вище, ніж з другого. Риба звикла. Візьміть вудку.',
  'The fishermen sit here with a rope round the waist, and the other end is tied to the church. The fish are good. Bring a fishing rod.':
    'Рибалки сидять тут, обв’язавшись линвою, а другий її кінець прив’язано до церкви. Риба добра. Візьміть вудку.',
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

// The board of Brink. A name that has quotation marks of its own gets the inner ones: „“.
const q1 = (s) => `«${(s ?? 'undefined').replace(/«/g, '„').replace(/»/g, '“')}»`;
for (const q of quests) {
  let m;
  if ((m = /^Bounty: (.*)$/.exec(q.title))) add(q.title, `Винагорода: ${land.get(m[1])}`);
  else if ((m = /^Wanted: (.*)$/.exec(q.title))) add(q.title, `Розшук: ${lord.get(m[1])}`);
  if ((m = /^Whatever lives in (.*) leans on the same chain as we do\. Five less of them, and it creaks less\. Go together, look at the wind first, and do not all stand in one place\.$/.exec(q.intro)))
    add(q.intro, `Усе, що живе в землі ${q1(land.get(m[1]))}, спирається на той самий ланцюг, що й ми. На п’ятьох менше, і він рипітиме менше. Ідіть разом, спершу гляньте, звідки вітер, і не ставайте всі на одному місці.`);
  else if ((m = /^(.*) has settled in (.*), and the ground there is no longer level\. Bring a party, and bring somebody who can heal\. Brink pays for the proof\. Do not bring the whole of it; we have to think of the weight\.$/.exec(q.intro)))
    add(q.intro, `У землі ${q1(land.get(m[2]))} оселився ворог на ім’я ${q1(lord.get(m[1]))}, і земля там більше не рівна. Приведіть загін, і нехай хтось у ньому вміє зцілювати. Окрайок платить за доказ. Цілим не приносьте: нам треба думати про вагу.`);
  else if (WALK[q.title]) { add(q.title, WALK[q.title][0]); add(q.intro, WALK[q.title][1]); }
  else add(q.intro, null);
}

for (const [en, uk] of Object.entries(MORE)) { if (!content.has(en)) problems.push(`not in the content: "${en.slice(0, 60)}"`); add(en, uk); }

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
  select l.code, '${section}', t.k, t.uk, t.src, 'v0.38.8 migration'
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
console.log(`0296: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
