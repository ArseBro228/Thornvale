#!/usr/bin/env node
// v0.34.0: writes supabase/migrations/0248_l10n_simple_screen.sql, the Ukrainian for the simpler
// screens. Ukrainian only (Arsen, Dec 14). Texts only: every key is checked against the client
// catalog, so a typo stops the script.
//
//   node scripts/l10n0248/gen.mjs
import { writeFileSync } from 'node:fs';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI } from './uk.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;
const OUT = ROOT + 'supabase/migrations/0248_l10n_simple_screen.sql';
const ph = (s) => (s.match(/\{\d\}/g) ?? []).sort().join();
const tags = (s) => (s.match(/<\/?\w+>/g) ?? []).sort().join();
const problems = [];
const seen = new Set();
const uiKeys = new Set(buildCatalog(ROOT).ui.map((r) => r[0]));
for (const [en, uk] of UI) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if (seen.has(en)) problems.push(`twice: "${en.slice(0, 60)}"`);
  if (ph(en) !== ph(uk)) problems.push(`placeholders differ: "${en.slice(0, 60)}"`);
  if (tags(en) !== tags(uk)) problems.push(`tags differ: "${en.slice(0, 60)}"`);
  if (/^\s/.test(en) !== /^\s/.test(uk) || /\s$/.test(en) !== /\s$/.test(uk)) problems.push(`spaces differ: "${en.slice(0, 60)}"`);
  seen.add(en);
}
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const q = (s) => `'${s.replace(/'/g, "''")}'`;
writeFileSync(OUT, `-- v0.34.0: Ukrainian for the simpler screens, the guide's new texts, the admin panel and the patch note.
-- Texts only; re-runnable. Written by scripts/l10n0248/gen.mjs.
with t(k, uk, src) as (values
${UI.map(([en, uk]) => `  (${q(en)}, ${q(uk)}, ${q(en)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.34.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
`);
console.log(`0248: ${UI.length} interface texts`);
