// v0.19.2: the list of every translatable English text in the client, for the admin Localization tab.
//
//   uiCatalog(root)    interface text: [key, category, file] for every string the i18n preprocessor wraps in
//                      __t() (plus hand-written __t('...') calls and every patch note)
//   codeCatalog(root)  fight log lines and errors: [code, category, English template] from textcodes.json
//
// The build writes both to /i18n-catalog.json (vite.config.ts), and the dev server serves it live.
import { readFileSync, readdirSync } from 'node:fs';
import { join, relative } from 'node:path';
import { parse } from 'svelte/compiler';
import { transform, transformTs } from './i18n-preprocess.js';

/** Category of an interface text by the file it first appears in. */
export function uiCategory(file) {
  if (/townsfolk/.test(file)) return 'NPC dialogue';
  if (/patchnotes/.test(file)) return 'Patch notes';
  if (/\/Admin[A-Z]?\w*\.svelte$/.test(file)) return 'Admin panel';
  if (/\/Guide(Ru)?\.svelte$|guidedata/.test(file)) return 'Guide';
  if (/textcodes/.test(file)) return 'Fight log';
  return 'Interface';
}

function walk(dir, out) {
  for (const f of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, f.name);
    if (f.isDirectory()) walk(p, out);
    else if (/\.(svelte|ts)$/.test(f.name) && !/^(whale|sun|end)art\.ts$/.test(f.name)) out.push(p);   // lists of names for pictures: nobody reads them
  }
  return out;
}

/** Titles and change lines of every patch note (the What's new window translates them at render). */
export function patchNoteTexts(root) {
  const code = readFileSync(join(root, 'src', 'lib', 'patchnotes.ts'), 'utf8');
  const ast = parse('<script lang="ts">' + code + '</script>', { modern: true });
  const out = [];
  const str = (n) => (n?.type === 'Literal' && typeof n.value === 'string' ? n.value
    : n?.type === 'TemplateLiteral' && !n.expressions.length ? n.quasis[0].value.cooked : null);
  const visit = (n) => {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) return n.forEach(visit);
    if (n.type === 'Property' && n.key?.name === 'title') { const s = str(n.value); if (s) out.push(s); }
    if (n.type === 'Property' && n.key?.name === 'changes' && n.value?.type === 'ArrayExpression') {
      for (const e of n.value.elements) { const s = str(e); if (s) out.push(s); }
      return;
    }
    for (const k of Object.keys(n)) if (k !== 'parent' && k !== 'loc') visit(n[k]);
  };
  visit(ast.instance.content);
  return out;
}

const TEXTISH = new Set(['name', 'label', 'tool', 'gives', 'noun', 'title', 'blurb', 'text', 'desc', 'short', 'word', 'verb']);

/** String values inside trObj(...) tables (they are translated when read, so the preprocessor never sees them). */
export function trObjTexts(src, isSvelte) {
  const out = [];
  let ast;
  try {
    if (isSvelte) {
      const m = src.match(/<script[^>]*>([\s\S]*?)<\/script>/g);
      if (!m) return out;
      ast = m.map((s) => parse(s.replace(/<script[^>]*>/, '<script lang="ts">'), { modern: true }).instance?.content);
    } else ast = [parse('<script lang="ts">' + src + '</script>', { modern: true }).instance.content];
  } catch { return out; }
  let wordsOk = false; // this table's values are display text (some has a space), so lowercase words are words too
  const grab = (n, inValue) => {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) return n.forEach((x) => grab(x, inValue));
    if (inValue && n.type === 'Literal' && typeof n.value === 'string') {
      if (/[A-Za-z]{2,}/.test(n.value) && (!/^[a-z0-9_.-]+$/.test(n.value) || (wordsOk && /^[a-z]{3,}$/.test(n.value)))) out.push(n.value);
      return;
    }
    // v0.19.4: a lowercase word under a text key in a nested table ({ tool: 'woodaxe', gives: 'logs' }).
    if (inValue && n.type === 'Property' && TEXTISH.has(n.key?.name ?? n.key?.value) && n.value?.type === 'Literal' &&
        typeof n.value.value === 'string' && /^[a-z]{3,}$/.test(n.value.value)) { out.push(n.value.value); return; }
    if (inValue && n.type === 'TemplateLiteral' && !n.expressions.length) { out.push(n.quasis[0].value.cooked); return; }
    if (n.type === 'Property') { grab(n.value, inValue); return; }
    if (!inValue && n.type === 'CallExpression' && n.callee?.name === 'trObj') {
      const vals = [];
      const all = (x) => { if (!x || typeof x !== 'object') return; if (x.type === 'Literal' && typeof x.value === 'string') vals.push(x.value); for (const k of Object.keys(x)) if (k !== 'parent' && k !== 'loc') all(x[k]); };
      all(n.arguments);
      // Only a flat label table ({ canine: 'hunting pack', vermin: 'swarm' }): nested tables hold ids (topic: 'tobin').
      const a0 = n.arguments[0];
      const flat = a0?.type === 'ObjectExpression' && a0.properties.every((pr) => pr.type === 'Property' && pr.value?.type === 'Literal' && typeof pr.value.value === 'string');
      // v0.36.0: or a table of words that stand for themselves ({ savory: 'savory', sweet: 'sweet' }).
      wordsOk = flat && (vals.some((v) => / /.test(v)) || a0.properties.every((pr) => (pr.key?.name ?? pr.key?.value) === pr.value.value));
      grab(n.arguments, true);
      wordsOk = false;
      return;
    }
    for (const k of Object.keys(n)) if (k !== 'parent' && k !== 'loc' && k !== 'start' && k !== 'end') grab(n[k], inValue);
  };
  grab(ast, false);
  return out;
}

/** Every interface text with the files it stands in, the first of them first. */
export function uiFiles(root) {
  const keys = new Map();
  const put = (k, rel) => { const at = keys.get(k); if (at) at.add(rel); else keys.set(k, new Set([rel])); };
  for (const f of walk(join(root, 'src'), [])) {
    const rel = relative(root, f).replaceAll('\\', '/');
    const src = readFileSync(f, 'utf8');
    const found = new Set();
    if (f.endsWith('.svelte')) for (const k of transform(src, f).keys) found.add(k);
    else if (rel.includes('/lib/') && !rel.includes('/i18n/')) for (const k of transformTs(src, f).keys) found.add(k);
    // Hand-written calls: __t('...'), __t("...") or __t(`...`) without ${}.
    if (src.includes('trObj(') && !rel.includes('/i18n/')) for (const k of trObjTexts(src, f.endsWith('.svelte'))) found.add(k);
    for (const m of src.matchAll(/__t\(\s*(['"`])((?:\\.|(?!\1).)*)\1/g)) {
      if (!m[2].includes('${')) found.add(m[2].replace(/\\(['"`\\])/g, '$1'));
    }
    // __t(cond ? 'A' : 'B', args): both texts are keys.
    for (const m of src.matchAll(/__t\(\s*[^'"`(),]+\?\s*(['"])((?:\\.|(?!\1).)*)\1\s*:\s*(['"])((?:\\.|(?!\3).)*)\3/g)) { found.add(m[2]); found.add(m[4]); }
    // plural(n, 'step', 'steps') is translated under the key "step|steps".
    for (const m of src.matchAll(/(?:\bplural|__t\.w)\((?:[^()]|\((?:[^()]|\([^()]*\))*\))+?,\s*'([^']+)',\s*'([^']+)'\)/g)) found.add(`${m[1]}|${m[2]}`);
    for (const k of found) put(k, rel);
  }
  for (const k of patchNoteTexts(root)) put(k, 'src/lib/patchnotes.ts');
  // Pieces of fight lines the client assembles itself (CUSTOM in textcodes.ts): tr('{0} for {1}...', [...]).
  const tc = readFileSync(join(root, 'src', 'lib', 'textcodes.ts'), 'utf8');
  for (const m of tc.matchAll(/\btr\(\s*'((?:[^'\\]|\\.)*)'/g)) put(m[1].replace(/\\'/g, "'"), 'src/lib/textcodes.ts');
  // Words for names the server puts together (trOwn in i18n/index.svelte.ts): glue('your {0}').
  const gl = readFileSync(join(root, 'src', 'lib', 'i18n', 'index.svelte.ts'), 'utf8');
  for (const m of gl.matchAll(/\bglue\('([^']+)'\)/g)) put(m[1], 'src/lib/i18n/index.svelte.ts');
  return keys;
}

export function uiCatalog(root) {
  return [...uiFiles(root)].map(([k, [file]]) => [k, uiCategory(file), file]);
}

export function codeCatalog(root) {
  const { codes } = JSON.parse(readFileSync(join(root, 'src', 'lib', 'textcodes.json'), 'utf8'));
  return Object.entries(codes).map(([k, v]) => [k, v.kind === 'err' ? 'Errors' : 'Fight log', v.text]);
}

/** Sentences the server still writes as plain English (scripts/serverphrases.mjs): [template, 'Server messages', function]. */
export function serverCatalog(root) {
  const { phrases } = JSON.parse(readFileSync(join(root, 'src', 'lib', 'serverphrases.json'), 'utf8'));
  return phrases.map(([t, fn]) => [t, 'Server messages', `server: ${fn}`]);
}

export function buildCatalog(root) {
  const ui = uiCatalog(root);
  const seen = new Set(ui.map((x) => x[0]));
  for (const row of serverCatalog(root)) if (!seen.has(row[0])) { ui.push(row); seen.add(row[0]); }
  return { ui, code: codeCatalog(root) };
}
