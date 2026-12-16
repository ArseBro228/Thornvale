#!/usr/bin/env node
// v0.26.6: places the trading villages and writes their data block into
// supabase/migrations/0198_trade_posts.sql (between the two "tradegen" marks), and their Ukrainian names into
// scripts/l10n0198/villages.json for the Ukrainian seed.
//
//   KEEP_DB=1 npm run test:db          (a database with every migration before 0198)
//   node scripts/tradegen.mjs
//
// About one open land in three gets one village (never a land with a city, never Hearthmoor Isle).
// Names are built from an adjective and a place noun so each also reads naturally in Ukrainian
// ("Saltford" = "Солоний Брід"). Everything is seeded from the land id, so a re-run gives the same world.
import pg from 'pg';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';

const ROOT = new URL('../', import.meta.url).pathname;
const OUT = ROOT + 'supabase/migrations/0198_trade_posts.sql';
const A = '-- ---- tradegen: villages (written by scripts/tradegen.mjs) ----';
const B = '-- ---- tradegen end ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const ISLE = ['hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch'];

// What a land's terrain makes and lacks (trade groups: farm beast sea mine timber herbal craft drink fuel luxury).
export const TERRAIN = {
  meadow:   { makes: ['farm', 'drink'],   needs: ['mine', 'fuel'] },
  fen:      { makes: ['herbal', 'sea'],   needs: ['timber', 'craft'] },
  highland: { makes: ['beast', 'timber'], needs: ['farm', 'luxury'] },
  ash:      { makes: ['fuel', 'mine'],    needs: ['farm', 'drink'] },
  wither:   { makes: ['herbal'],          needs: ['farm', 'craft'] },
  mountain: { makes: ['mine'],            needs: ['farm', 'timber'] },
  fog:      { makes: ['herbal', 'beast'], needs: ['fuel', 'craft'] },
  fungal:   { makes: ['herbal', 'farm'],  needs: ['timber', 'mine'] },
  coast:    { makes: ['sea'],             needs: ['timber', 'farm'] },
  volcano:  { makes: ['mine', 'fuel'],    needs: ['sea', 'drink'] },
  desert:   { makes: ['luxury'],          needs: ['drink', 'farm'] },
  ice:      { makes: ['beast', 'sea'],    needs: ['fuel', 'farm'] },
  cavern:   { makes: ['mine'],            needs: ['farm', 'herbal'] },
  storm:    { makes: ['timber', 'beast'], needs: ['craft', 'luxury'] },
  crystal:  { makes: ['mine', 'luxury'],  needs: ['farm', 'fuel'] },
};

// [English, Ukrainian masculine, feminine, neuter]
const ADJ = [
  ['Salt', 'Солоний', 'Солона', 'Солоне'], ['Grey', 'Сивий', 'Сива', 'Сиве'], ['Red', 'Червоний', 'Червона', 'Червоне'],
  ['Black', 'Чорний', 'Чорна', 'Чорне'], ['White', 'Білий', 'Біла', 'Біле'], ['Green', 'Зелений', 'Зелена', 'Зелене'],
  ['Old', 'Старий', 'Стара', 'Старе'], ['High', 'Високий', 'Висока', 'Високе'], ['Low', 'Низький', 'Низька', 'Низьке'],
  ['Long', 'Довгий', 'Довга', 'Довге'], ['Cold', 'Холодний', 'Холодна', 'Холодне'], ['Ash', 'Попелястий', 'Попеляста', 'Попелясте'],
  ['Stone', 'Кам\'яний', 'Кам\'яна', 'Кам\'яне'], ['Oak', 'Дубовий', 'Дубова', 'Дубове'], ['Iron', 'Залізний', 'Залізна', 'Залізне'],
  ['Wolf', 'Вовчий', 'Вовча', 'Вовче'], ['Gold', 'Золотий', 'Золота', 'Золоте'], ['Amber', 'Бурштиновий', 'Бурштинова', 'Бурштинове'],
  ['Frost', 'Морозний', 'Морозна', 'Морозне'], ['Sun', 'Сонячний', 'Сонячна', 'Сонячне'], ['Dusk', 'Сутінковий', 'Сутінкова', 'Сутінкове'],
  ['Thorn', 'Терновий', 'Тернова', 'Тернове'], ['Honey', 'Медовий', 'Медова', 'Медове'], ['Bright', 'Ясний', 'Ясна', 'Ясне'],
  ['Barley', 'Ячмінний', 'Ячмінна', 'Ячмінне'], ['Copper', 'Мідний', 'Мідна', 'Мідне'], ['Dry', 'Сухий', 'Суха', 'Сухе'],
  ['Moss', 'Моховий', 'Мохова', 'Мохове'], ['Bramble', 'Ожиновий', 'Ожинова', 'Ожинове'], ['Elder', 'Бузиновий', 'Бузинова', 'Бузинове'],
  ['Hazel', 'Ліщиновий', 'Ліщинова', 'Ліщинове'], ['Raven', 'Воронячий', 'Ворона', 'Вороняче'], ['Silver', 'Срібний', 'Срібна', 'Срібне'],
  ['Wind', 'Вітряний', 'Вітряна', 'Вітряне'], ['Fair', 'Гожий', 'Гожа', 'Гоже'], ['Deep', 'Глибокий', 'Глибока', 'Глибоке'],
];
// Raven feminine reads oddly; give it a proper form.
ADJ.find((a) => a[0] === 'Raven')[2] = 'Воронача';
// [English ending, Ukrainian noun, gender index 1 m / 2 f / 3 n]
const NOUN = [
  ['ford', 'Брід', 1], ['wick', 'Хутір', 1], ['stead', 'Садиба', 2], ['ham', 'Село', 3], ['holm', 'Острівець', 1],
  ['well', 'Криниця', 2], ['mere', 'Озеро', 3], ['cote', 'Кошара', 2], ['bridge', 'Міст', 1], ['brook', 'Потік', 1],
  ['field', 'Поле', 3], ['hollow', 'Балка', 2], ['haven', 'Пристань', 2], ['crag', 'Скеля', 2], ['gate', 'Брама', 2],
  ['mill', 'Млин', 1], ['dale', 'Долина', 2], ['cross', 'Роздоріжжя', 3], ['barrow', 'Курган', 1], ['thorpe', 'Присілок', 1],
];
const COAST_NOUN = new Set(['haven', 'holm', 'mere']);

function hash(s) {
  let h = 2166136261;
  for (const ch of s) { h ^= ch.codePointAt(0); h = Math.imul(h, 16777619); }
  return h >>> 0;
}

const db = new pg.Client({ connectionString: url });
await db.connect();
const lands = (await db.query(`
  select r.id, r.name, r.terrain, r.min_level, r.entry, coalesce(r.side, '') side, coalesce(r.continent, '') continent
    from public.regions r
   where r.open and not r.water and r.entry is not null
     and not exists (select 1 from public.zones z where z.region = r.id and z.city)
   order by r.id`)).rows;
const taken = (await db.query(`select name from public.zones where id not like 'v\\_%' union select name from public.regions`)).rows.map((r) => r.name);
await db.end();

const rows = [];
const used = new Set(taken);
for (const l of lands) {
  if (ISLE.includes(l.id)) continue;
  const h = hash(l.id);
  if (h % 3 !== 0) continue;
  const roll = (h >>> 8) % 100;
  const size = roll < 55 ? 'hamlet' : roll < 87 ? 'village' : 'town';
  const t = TERRAIN[l.terrain] ?? TERRAIN.meadow;
  const makes = size === 'town' && !t.makes.includes('craft') ? [...t.makes, 'craft'] : [...t.makes];
  const needs = t.needs.filter((g) => !makes.includes(g));
  let name, ua;
  for (let tries = 0; ; tries++) {
    const a = ADJ[hash(`${l.id}#adj${tries}`) % ADJ.length];
    const nouns = l.terrain === 'coast' ? NOUN : NOUN.filter((n) => !COAST_NOUN.has(n[0]) || n[0] === 'mere');
    const n = nouns[hash(`${l.id}#noun${tries}`) % nouns.length];
    name = a[0] + n[0];
    ua = `${a[n[2]]} ${n[1]}`;
    if (!used.has(name)) break;
    if (tries > 50) throw new Error('no free name for ' + l.id);
  }
  used.add(name);
  rows.push({ id: 'v_' + l.id, region: l.id, entry: l.entry, name, ua, size, makes, needs, terrain: l.terrain });
}

const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const arr = (a) => `array[${a.map(q).join(', ')}]::text[]`;
const block = [A,
  `-- ${rows.length} villages: ${['hamlet', 'village', 'town'].map((s) => `${rows.filter((r) => r.size === s).length} ${s}s`).join(', ')}`,
  'create temp table tv_villages (id text, region text, entry text, name text, size text, makes text[], needs text[]) on commit drop;',
  'insert into tv_villages values',
  rows.map((r) => `  (${q(r.id)}, ${q(r.region)}, ${q(r.entry)}, ${q(r.name)}, ${q(r.size)}, ${arr(r.makes)}, ${arr(r.needs)})`).join(',\n') + ';',
  B].join('\n');
let sql = readFileSync(OUT, 'utf8');
const i = sql.indexOf(A), j = sql.indexOf(B);
if (i < 0 || j < 0) throw new Error('marks not found in ' + OUT);
sql = sql.slice(0, i) + block + sql.slice(j + B.length);
writeFileSync(OUT, sql);
mkdirSync(ROOT + 'scripts/l10n0198', { recursive: true });
writeFileSync(ROOT + 'scripts/l10n0198/villages.json', JSON.stringify(rows.map((r) => [r.name, r.ua]), null, 1) + '\n');
console.log(`0198: ${rows.length} villages`);
