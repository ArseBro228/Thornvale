#!/usr/bin/env node
// The Ukrainian of a release, from a word list into its migration. One tool for all of them (up to 0330 every release had a copy of its own).
//
//   scripts/l10n0333/uk.mjs           export const UI = [[English, Ukrainian], ...], NOTES (the same, for patch notes), CODE = [[code, Ukrainian, English], ...],
//                                     CONTENT = [[English, Ukrainian], ...]; whatever is not there counts as empty.
//                                     LATER = [English, ...]: content that a fresh database does not have yet
//   npm run l10n -- 0333              writes the list to the end of supabase/migrations/0333_*.sql; again after every change of the list
//   npm run l10n -- 0333 two_words    the same, and makes supabase/migrations/0333_two_words.sql first, for a release that has only texts
//
// Interface keys are checked against the client, codes against src/lib/textcodes.json and content against a database with every migration
// (TEST_DB_URL, or the one that `KEEP_DB=1 npm run test:db` leaves on 54329), so a typo stops the script.
import pg from 'pg';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from './i18n-catalog.mjs';

const ROOT = fileURLToPath(new URL('../', import.meta.url)), DIR = `${ROOT}supabase/migrations/`;
const [no, words] = process.argv.slice(2);
const stop = (text) => { console.error(text); process.exit(1); };
if (!/^\d{4}$/.test(no ?? '')) stop('Which release? npm run l10n -- 0333 [two_words]');
const LIST = `${ROOT}scripts/l10n${no}/uk.mjs`;
if (!existsSync(LIST)) stop(`There is no scripts/l10n${no}/uk.mjs`);
let file = readdirSync(DIR).find((f) => f.startsWith(`${no}_`));
if (!file) {
  if (!/^[a-z0-9]+(_[a-z0-9]+)*$/.test(words ?? '')) stop(`There is no migration ${no} yet. For one with texts only: npm run l10n -- ${no} two_words`);
  file = `${no}_${words}.sql`;
  writeFileSync(DIR + file, '-- Ukrainian texts, and nothing else. It may be run again.\n\n');
}
const { UI: TEXTS = [], NOTES = [], CODE = [], CONTENT = [], LATER = [] } = await import(LIST);
const MARK = `-- ---- Ukrainian (written by npm run l10n -- ${no}) ----`;

// {{Name}} is a name the game already has: it takes that name's translation, or stays English where there is none yet.
const cut = (s) => s.replace(/\{\{[^}]+\}\}/g, '');
const ph = (s) => (cut(s).match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
// "{0} win{1}!": the English ending has no place in Ukrainian, nor has "soldier" or "soldiers" behind a number that stands elsewhere.
const LOOSE = new Set(['{0} win{1}!{2}', 'Send {0} {1} of {2} away? The gold paid for them does not come back. Left in the garrison: {3}.',
  'Hire {0} {1} for {2}? {3} gold now, then {4} gold a day from the treasury for the whole garrison.']);
const problems = [];
const keys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
const UI = [...TEXTS, ...NOTES], late = new Set(NOTES.map((n) => n[0]));   // the patch notes are written when all parts are joined
for (const [en, uk] of UI) {
  if (!keys.has(en) && !late.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if ((ph(en) !== ph(uk) && !LOOSE.has(en)) || tags(en) !== tags(uk)) problems.push(`placeholders or tags differ: "${en.slice(0, 60)}"`);
}
const codes = JSON.parse(readFileSync(`${ROOT}src/lib/textcodes.json`, 'utf8')).codes;
for (const [k, uk, en] of CODE) {
  if (codes[k]?.text !== en) problems.push(`code ${k} text differs`);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: ${k}`);
}
for (const list of [UI, CODE, CONTENT]) {
  const seen = new Set();
  for (const [k] of list) if (seen.size === seen.add(k).size) problems.push(`twice in the list: "${k.slice(0, 60)}"`);
}
for (const [en, uk] of [...UI, ...CONTENT, ...CODE.map((c) => [c[2], c[1]])]) if (/—/.test(uk) && !/—/.test(en)) problems.push(`a long dash: "${uk.slice(0, 60)}"`);
const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect().catch((e) => stop(`No database: ${e.message}. KEEP_DB=1 npm run test:db leaves one, TEST_DB_URL names another.`));
const content = new Set((await db.query('select txt from public.tr_content_rows()')).rows.map((r) => r.txt));
await db.end();
for (const [en] of CONTENT) if (!content.has(en) && !LATER.includes(en)) problems.push(`not content: "${en.slice(0, 60)}"`);
if (problems.length) stop(problems.join('\n'));
for (const [, uk] of [...UI, ...CONTENT]) for (const m of uk.matchAll(/\{\{([^}]+)\}\}/g)) if (!content.has(m[1])) console.warn(`no such name: ${m[1]}`);

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const block = (title, section, rows) => (rows.length ? `-- ${title} (${rows.length})
with t(k, uk, src) as (values
${rows.map(([k, uk, src]) => `  (${q(k)}, ${q(uk)}, ${q(src)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${section}', t.k, pg_temp.names(l.code, t.uk), t.src, '${no} migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

` : '');
const HEAD = `drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\\{\\{([^}]+)\\}\\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;
`;
const texts = [MARK, HEAD, block('Interface, patch notes and journal lines', 'ui', UI.map(([en, uk]) => [en, uk, en])),
  block('Error codes', 'code', CODE), block('Game content', 'content', CONTENT.map(([en, uk]) => [en, uk, en]))].join('\n').replace(/\n{3,}/g, '\n\n');
const sql = readFileSync(DIR + file, 'utf8'), at = sql.indexOf(MARK);
writeFileSync(DIR + file, `${(at >= 0 ? sql.slice(0, at) : sql.replace(/\nnotify pgrst, 'reload schema';\n$/, '\n'))}${texts}drop table if exists pg_temp.came_in_bulk;\nnotify pgrst, 'reload schema';\n`);
console.log(`${file}: ${UI.length} ui, ${CODE.length} codes, ${CONTENT.length} content rows`);
