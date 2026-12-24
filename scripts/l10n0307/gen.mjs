#!/usr/bin/env node
// v0.39.9: appends the missing Ukrainian texts
// to supabase/migrations/0307_house_rules.sql. Ukrainian only (Arsen, Dec 14).
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script.
//
// It also writes the list of all earlier migrations with their md5 into it (table migration_log): run it again when one of
// 0304 to 0306 was still changed before the release. tests/db/house_rules.test.mjs compares the two.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0307)
//   node scripts/l10n0307/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { migrationFiles } from '../lib/migrate.mjs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI as TEXTS, NOTES, CODE, CONTENT } from './uk.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0307_house_rules.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0307/gen.mjs) ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
// "{0} win{1}!": the English ending has no place in Ukrainian.
const LOOSE = new Set(['{0} win{1}!{2}']);
const problems = [];
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
const UI = [...TEXTS, ...NOTES.filter(([en]) => uiKeys.has(en))];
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
await db.end();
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
  select l.code, '${section}', t.k, t.uk, t.src, 'v0.39.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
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
const ran = migrationFiles().filter((f) => f.name < '0307');
// Its own md5 cannot stand in the file itself; release-bundle.mjs writes the true one over it.
const log = `insert into public.migration_log (name, md5) values
${[...ran, { name: '0307_house_rules.sql', md5: '-' }].map((f) => `  ('${f.name}', '${f.md5}')`).join(',\n')}
on conflict (name) do nothing;`;
if (!/-- LOG\n[\s\S]*-- \/LOG/.test(sql)) throw new Error('no place for the log');
sql = sql.replace(/-- LOG\n[\s\S]*-- \/LOG/, () => `-- LOG\n${log}\n-- /LOG`);
writeFileSync(OUT, sql + seed);
console.log(`0307: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows, ${ran.length} earlier migrations`);
