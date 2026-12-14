#!/usr/bin/env node
// v0.22.15: appends the Ukrainian for the longer isle story to supabase/migrations/0169_isle_story.sql.
// Arsen asked for Ukrainian only (no Russian) from Dec 14 on.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0169)
//   node scripts/l10n0169/gen.mjs
//
// Interface keys are checked against the client catalog and content keys against the quests and keepsakes in the
// database, so a typo stops the script. The seed is written between two marker lines, so a re-run replaces it.
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI } from './ui.mjs';
import { FOLK } from './folk.mjs';
import { CONTENT } from './content.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const OUT = ROOT + 'supabase/migrations/0169_isle_story.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0169/gen.mjs) ----';

const problems = [];
const rows = { ui: new Map(), content: new Map() };
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const fix = (s) => s.replace(/ʼ/g, "'");          // the live Ukrainian uses a plain apostrophe
function add(sec, en, uk) {
  uk = fix(uk);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: "${en.slice(0, 60)}"`);
  const old = rows[sec].get(en);
  if (old !== undefined && old !== uk) problems.push(`two translations for "${en.slice(0, 60)}"`);
  rows[sec].set(en, uk);
}

const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of [...UI, ...FOLK]) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  add('ui', en, uk);
}

const db = new pg.Client({ connectionString: url });
await db.connect();
const texts = new Set((await db.query(`
  select title t from public.quests where id like 'story\\_%' union select intro from public.quests where id like 'story\\_%'
  union select name from public.story_relics union select flavor from public.story_relics`)).rows.map((r) => r.t));
await db.end();
for (const [en, uk] of CONTENT) {
  if (!texts.has(en)) problems.push(`not a game text: "${en.slice(0, 80)}"`);
  add('content', en, uk);
}
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const sq = (s) => `'${String(s).replace(/'/g, "''")}'`;
function block(sec, label) {
  const list = [...rows[sec].entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1));
  return `-- ${label} (${list.length})
with t(k, uk) as (values
${list.map(([k, uk]) => `  (${sq(k)}, ${sq(uk)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${sec}', t.k, t.uk, t.k, 'v0.22.15 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`;
}
let sql = readFileSync(OUT, 'utf8');
const at = sql.indexOf(MARK);
if (at >= 0) sql = sql.slice(0, at);
sql = sql.trimEnd() + `\n\n${MARK}
-- Goes to any language that looks Ukrainian (code uk/ua or the name). Rows an admin already wrote are kept.
` + block('ui', 'Interface, townsfolk and patch notes') + '\n' + block('content', 'Quests and keepsakes');
writeFileSync(OUT, sql);
console.log(`ui ${rows.ui.size}, content ${rows.content.size} -> ${OUT}`);
