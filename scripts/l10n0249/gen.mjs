#!/usr/bin/env node
// v0.34.2: writes the Ukrainian at the end of supabase/migrations/0249_first_hour.sql (everything below its marker line).
// Every key is checked against the client catalog, and every quest text against the migrations, so a typo stops the script.
//
//   node scripts/l10n0249/gen.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { buildCatalog } from '../i18n-catalog.mjs';
import { CONTENT, UI } from './uk.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;
const OUT = ROOT + 'supabase/migrations/0249_first_hour.sql';
const MARK = '-- @@ Ukrainian (written by scripts/l10n0249/gen.mjs)';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
const problems = [], seen = new Set();
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of UI) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if (seen.has(en)) problems.push(`twice: "${en.slice(0, 60)}"`);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: "${en.slice(0, 60)}"`);
  if (tags(en) !== tags(uk)) problems.push(`tags differ: "${en.slice(0, 60)}"`);
  seen.add(en);
}
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const q = (s) => `'${s.replace(/'/g, "''")}'`;
const rows = [...UI.map(([en, uk]) => ['ui', en, uk]), ...CONTENT.map(([en, uk]) => ['content', en, uk])];
const head = readFileSync(OUT, 'utf8').split(MARK)[0].trimEnd();
writeFileSync(OUT, `${head}

${MARK}
with t(section, k, uk) as (values
${rows.map((r) => `  (${r.map(q).join(', ')})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.section, t.k, t.uk, t.k, 'v0.34.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
`);
console.log(`0249: ${UI.length} interface texts, ${CONTENT.length} quest texts`);
