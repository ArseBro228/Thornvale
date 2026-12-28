#!/usr/bin/env node
// v0.42.0: appends the new and corrected Ukrainian texts
// to supabase/migrations/0328_plain_words.sql. Ukrainian only.
// Interface keys are checked against the client catalog, codes against
// src/lib/textcodes.json and content against the database, so a typo stops the script.
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0328)
//   node scripts/l10n0328/gen.mjs
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI as TEXTS, NOTES, CODE, CONTENT } from './uk.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const OUT = ROOT + 'supabase/migrations/0328_plain_words.sql';
const MARK = '-- ---- Ukrainian (written by scripts/l10n0328/gen.mjs) ----';
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
// {{Name}} is a name the game already has: it takes that name's translation, or stays English where there is none yet.
const cut = (s) => s.replace(/\{\{[^}]+\}\}/g, '');
const ph = (s) => (cut(s).match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
// "{0} win{1}!": the English ending has no place in Ukrainian.
const LOOSE = new Set(['{0} win{1}!{2}']);
const problems = [];
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
const UI = [...TEXTS, ...NOTES];
const late = new Set(NOTES.map((n) => n[0]));   // the patch notes are written when all parts are joined
for (const [en, uk] of UI) {
  if (!uiKeys.has(en) && !late.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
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
// The gate of a guild's city is content as soon as a guild has built one (migration 0215); a fresh database has none.
const LATER = new Set(["Where the land's roads meet the walls. Everything else here is built by its guild."]);
for (const [en] of CONTENT) if (!content.has(en) && !LATER.has(en)) problems.push(`not content: "${en.slice(0, 60)}"`);
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
for (const [, uk] of [...UI, ...CONTENT]) for (const m of uk.matchAll(/\{\{([^}]+)\}\}/g)) if (!content.has(m[1])) console.warn(`no such name: ${m[1]}`);

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const block = (section, rows) => `with t(k, uk, src) as (values
${rows.map(([k, uk, src]) => `  (${q(k)}, ${q(uk)}, ${q(src)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${section}', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text  -- or whose wording was corrected here; what an admin typed stays (came_in_bulk: the head of this file)
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`;
const NAMES = `drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\\{\\{([^}]+)\\}\\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
`;
const seed = [MARK, NAMES,
  `-- Interface, patch notes and journal lines (${UI.length})`, block('ui', UI.map(([en, uk]) => [en, uk, en])),
  ...(CODE.length ? [`-- Error codes (${CODE.length})`, block('code', CODE)] : []),
  ...(CONTENT.length ? [`-- Game content (${CONTENT.length})`, block('content', CONTENT.map(([en, uk]) => [en, uk, en]))] : []),
  'drop table if exists pg_temp.came_in_bulk;', 'notify pgrst, \'reload schema\';', ''].join('\n');
let sql = readFileSync(OUT, 'utf8');
const at = sql.indexOf(MARK);
sql = at >= 0 ? sql.slice(0, at) : sql.replace(/\nnotify pgrst, 'reload schema';\n$/, '\n');
writeFileSync(OUT, sql + seed);
console.log(`0328: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
