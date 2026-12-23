#!/usr/bin/env node
// v0.37.2: appends the missing Ukrainian texts
// to supabase/migrations/0278_ships.sql. Ukrainian only (Arsen, Dec 14).
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0278)
//   node scripts/l10n0278/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI, CODE, CONTENT as WORDS_BY_HAND } from './uk.mjs';
import { ABOUT, NOUNS, ROADS, WORDS } from '../ships/seawords.mjs';
import { LANDS, TOWNS } from '../l10n0276/uk.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0278_ships.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0278/gen.mjs) ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
// "{0} win{1}!": the English ending has no place in Ukrainian.
const LOOSE = new Set(['{0} win{1}!{2}']);
const problems = [];
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of UI) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if ((ph(en) !== ph(uk) && !LOOSE.has(en)) || tags(en) !== tags(uk)) problems.push(`placeholders or tags differ: "${en.slice(0, 60)}"`);
}
const codes = JSON.parse(readFileSync(ROOT + 'src/lib/textcodes.json', 'utf8')).codes;
for (const [k, uk, en] of CODE) {
  if (!codes[k] || codes[k].text !== en) problems.push(`code ${k} text differs`);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: ${k}`);
}
const db = new pg.Client({ connectionString: url });
await db.connect();
const content = new Set((await db.query('select txt from public.tr_content_rows()')).rows.map((r) => r.txt));
const waters = (await db.query("select name from public.zones where id like 'sea\\_%' order by name")).rows.map((r) => r.name);
await db.end();

// "Gull Reach" becomes «Плесо «Чайка»»: the word stands in quotes, so it needs no case ending.
const nouns = new Map(Object.values(NOUNS).flat());
const words = new Map(Object.values(WORDS).flat());
for (const [en, uk] of [...Object.entries(LANDS), ...Object.entries(TOWNS)]) { words.set(en, uk[0]); words.set(en.replace(/^The /, ''), uk[0]); }
for (const [en, uk] of [['Varrow Landing', 'Варровська Пристань'], ['Dustwater', 'Пилова Вода'], ['Last Wharf', 'Остання Пристань']]) words.set(en, uk);
nouns.set(ROADS[0], ROADS[1]);
const CONTENT = [...WORDS_BY_HAND, ...Object.values(ABOUT).flat()];
for (const name of waters) {
  const cut = name.lastIndexOf(' '), word = words.get(name.slice(0, cut)), noun = nouns.get(name.slice(cut + 1));
  if (word && noun) CONTENT.push([name, `${noun} «${word}»`]); else problems.push(`no Ukrainian for the water "${name}"`);
}
for (const [en] of CONTENT) if (!content.has(en)) problems.push(`not content: "${en.slice(0, 60)}"`);
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const block = (section, rows) => `with t(k, uk, src) as (values
${rows.map(([k, uk, src]) => `  (${q(k)}, ${q(uk)}, ${q(src)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${section}', t.k, t.uk, t.src, 'v0.37.2 migration'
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
  ...(CODE.length ? [`-- Error codes (${CODE.length})`, block('code', CODE)] : []),
  ...(CONTENT.length ? [`-- Game content (${CONTENT.length})`, block('content', CONTENT.map(([en, uk]) => [en, uk, en]))] : []),
  'notify pgrst, \'reload schema\';', ''].join('\n');
let sql = readFileSync(OUT, 'utf8');
const at = sql.indexOf(MARK);
sql = at >= 0 ? sql.slice(0, at) : sql.replace(/\nnotify pgrst, 'reload schema';\n$/, '\n');
writeFileSync(OUT, sql + seed);
console.log(`0278: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
