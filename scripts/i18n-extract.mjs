// Lists every translatable English text of the client: node scripts/i18n-extract.mjs
// (v0.19.2: translations live in the database and are edited in the admin panel's Localization tab;
// this writes the same catalog the build serves at /i18n-catalog.json, for a quick look.)
import { writeFileSync } from 'node:fs';
import { buildCatalog } from './i18n-catalog.mjs';

const cat = buildCatalog(process.cwd());
writeFileSync('/tmp/i18n-catalog.json', JSON.stringify(cat, null, 1));
const by = {};
for (const [, c] of [...cat.ui, ...cat.code]) by[c] = (by[c] ?? 0) + 1;
console.log(`${cat.ui.length} interface texts, ${cat.code.length} codes (/tmp/i18n-catalog.json)`);
for (const [c, n] of Object.entries(by)) console.log(`  ${c}: ${n}`);
