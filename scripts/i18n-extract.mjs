// Lists every translatable English string: node scripts/i18n-extract.mjs [--missing ru]
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { transform, transformTs } from './i18n-preprocess.js';

const files = [];
const walkDir = (d) => {
  for (const f of readdirSync(d, { withFileTypes: true })) {
    const p = join(d, f.name);
    if (f.isDirectory()) walkDir(p);
    else if (/\.(svelte|ts)$/.test(f.name)) files.push(p);
  }
};
walkDir('src');
const keys = new Map();
for (const f of files) {
  const src = readFileSync(f, 'utf8');
  const found = new Set();
  if (f.endsWith('.svelte')) for (const k of transform(src, f).keys) found.add(k);
  else if (f.includes('/lib/') && !f.includes('/i18n/')) for (const k of transformTs(src, f).keys) found.add(k);
  // Hand-written calls in scripts: __t('...') or __t("...") or __t(`...`) without ${}.
  for (const m of src.matchAll(/__t\(\s*(['"`])((?:\\.|(?!\1).)*)\1/g)) {
    if (!m[2].includes('${')) found.add(m[2].replace(/\\(['"`\\])/g, '$1'));
  }
  for (const k of found) if (!keys.has(k)) keys.set(k, f);
}
const arg = process.argv.indexOf('--missing');
if (arg > 0) {
  const lang = process.argv[arg + 1];
  const dict = JSON.parse(readFileSync(`src/lib/i18n/${lang}.json`, 'utf8'));
  const missing = [...keys].filter(([k]) => !(k in dict));
  writeFileSync(`/tmp/missing-${lang}.json`, JSON.stringify(Object.fromEntries(missing.map(([k, f]) => [k, f])), null, 1));
  console.log(`${missing.length} of ${keys.size} keys missing in ${lang} (list in /tmp/missing-${lang}.json)`);
} else {
  writeFileSync('/tmp/i18n-keys.json', JSON.stringify(Object.fromEntries(keys), null, 1));
  console.log(`${keys.size} keys from ${files.length} files (/tmp/i18n-keys.json)`);
}
