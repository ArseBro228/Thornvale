// v0.42.0: words that stay English in every language because nothing asks the dictionary for them. The build wraps sentences and the
// usual labels (scripts/i18n-preprocess.js); it cannot know whether a single word in a table or a list is a label or an id. Such a
// table goes into trObj({ … }), such a word into __t('…'); an id is shown by its table of names (SLOT_LABEL[x.slot]), never as it is.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { parse } from 'svelte/compiler';
import { classy, transform, transformTs } from '../../scripts/i18n-preprocess.js';

type N = { type?: string; [k: string]: unknown } & Record<string, any>;
const files = [
  ...readdirSync('src/components').filter((f) => f.endsWith('.svelte') && !/^(Admin|Guide)/.test(f)).map((f) => `src/components/${f}`), 'src/App.svelte',
  ...readdirSync('src/lib').filter((f) => f.endsWith('.ts') && !/^(admin|lab)/.test(f)).map((f) => `src/lib/${f}`),
];
const SKIP = new Set(['loc', 'metadata', 'css', 'typeAnnotation', 'leadingComments', 'trailingComments']);
const calls = (c?: N): string => (c?.type === 'Identifier' ? c.name : c?.type === 'MemberExpression' && c.property.type === 'Identifier' ? c.property.name : '');
/** Asks the dictionary itself, or takes ids. */
const KNOWN = new Set(['__t', '__tH', 'w', 'glue', 'trData', 'trServer', 'trObj', 'plural', 'lazy', 'rpc', 'from', 'select', 'eq', 'neq', 'in', 'order', 'channel', 'on', 'startsWith', 'includes', 'endsWith',
  'match', 'test', 'replace', 'replaceAll', 'split', 'indexOf', 'getItem', 'setItem', 'has', 'get', 'set', 'delete', 'RegExp', 'fetch', 'addEventListener', 'is']);
/** Words that are looked up where they are shown: group names of the bonuses (groupLabel), natures (natureName), the trade of a tool. */
const FIELDS = new Set(['word', 'group', 'family', 'prof', 'key']);
const FINE: Record<string, string[]> = {
  'src/App.svelte': ['Fight', 'Hero', 'Skills'],            // names of files, fetched ahead
  'src/components/DeckBook.svelte': ['Cups', 'Blades', 'Suns', 'Moons'],   // {__t(name)}
  'src/lib/city.svelte.ts': ['Hearthmoor'],                 // until the server has said which city
  'src/lib/types.ts': ['Attributes', 'Offence', 'Defence', 'Magic', 'Living', 'Resistances', 'Fortune', 'Summons', 'Work', 'Sp'],   // BONUS_GROUPS (groupLabel shows them); a sign
};

test('a word that is shown is asked for in the dictionary', () => {
  const bad: string[] = [];
  for (const f of files) {
    const src = readFileSync(f, 'utf8');
    if (src.includes('i18n:skip')) continue;
    const ts = f.endsWith('.ts'), out = ts ? transformTs(src, f) : transform(src, f);
    const code = ts ? `<script lang="ts">${out.code}</script>` : out.code;
    const walk = (n: N, parent?: N) => {
      if (!n || typeof n !== 'object') return;
      if (Array.isArray(n)) { n.forEach((x) => walk(x, parent)); return; }
      const t = n.type ?? '';
      if ((/^TS/.test(t) && !/^TS(As|Satisfies|NonNull)/.test(t)) || t === 'ImportDeclaration' || t === 'StyleSheet' || t === 'Comment') return;
      if ((t === 'CallExpression' || t === 'NewExpression') && KNOWN.has(calls(n.callee))) { walk(n.callee, n); return; }
      if (t === 'BinaryExpression' && /^[!=]==?$/.test(n.operator)) return;
      if (t === 'Property' && FIELDS.has(n.key?.name ?? n.key?.value)) return;
      if (t === 'Literal' && typeof n.value === 'string' && /^[A-Z][a-z]+(?:'s)?$/.test(n.value)) {
        if (!(parent?.type === 'Property' && parent.key === n) && !FINE[f]?.includes(n.value)) bad.push(`${f}:${code.slice(0, n.start).split('\n').length}: '${n.value}'`);
        return;
      }
      for (const [k, v] of Object.entries(n)) if (!SKIP.has(k)) walk(v as N, n);
    };
    const ast = parse(code, { modern: true }) as unknown as N;
    walk(ast.fragment); walk(ast.instance?.content); walk(ast.module?.content);
  }
  assert.deepEqual(bad, []);
});

// "Rare chest", "crude make": what the tables call a thing is an id, and an id is English.
const IDS = new Set(['slot', 'quality', 'rarity', 'prof', 'cls', 'stat', 'terrain', 'element', 'el', 'dmg_type', 'dtype', 'armor_type', 'wtype', 'tool_kind', 'camp_kind']);
test('an id is never printed as it is', () => {
  const bad: string[] = [];
  const shown = (e: N | undefined, hit: (x: N) => void): void => {
    if (!e) return;
    if (e.type === 'MemberExpression' && !e.computed && IDS.has(e.property.name)) hit(e);
    else if (e.type === 'LogicalExpression') { shown(e.operator === '&&' ? e.right : e.left, hit); if (e.operator === '||') shown(e.right, hit); }
    else if (e.type === 'ConditionalExpression') { shown(e.consequent, hit); shown(e.alternate, hit); }
    else if (e.type === 'TemplateLiteral') e.expressions.forEach((x: N) => shown(x, hit));
    else if (e.type === 'CallExpression' && /^(toLowerCase|toUpperCase|join)$/.test(calls(e.callee))) shown(e.callee.object, hit);
  };
  for (const f of files.filter((x) => x.endsWith('.svelte'))) {
    const src = readFileSync(f, 'utf8');
    if (src.includes('i18n:skip')) continue;
    const walk = (n: N) => {
      if (!n || typeof n !== 'object') return;
      if (Array.isArray(n)) { n.forEach(walk); return; }
      if (n.type === 'Attribute' && !/^(title|label|placeholder|alt|aria-label|text|sub)$/.test(n.name)) return;
      if (n.type === 'ExpressionTag') shown(n.expression, (x) => bad.push(`${f}:${src.slice(0, x.start).split('\n').length}: {${src.slice(x.start, x.end)}}`));
      // x[0].toUpperCase() + x.slice(1): an id with a capital letter is still an id
      if (n.type === 'BinaryExpression' && n.operator === '+' && n.left.type === 'CallExpression' && calls(n.left.callee) === 'toUpperCase' && n.right.type === 'CallExpression' && calls(n.right.callee) === 'slice')
        bad.push(`${f}:${src.slice(0, n.start).split('\n').length}: ${src.slice(n.start, n.end)}`);
      for (const [k, v] of Object.entries(n)) if (!SKIP.has(k)) walk(v as N);
    };
    walk((parse(src, { modern: true }) as unknown as N).fragment);
  }
  assert.deepEqual(bad, []);
});

test('the build knows a word for a count and the words of the shared parts', () => {
  const keys = (src: string) => [...transform(src, 'X.svelte').keys].sort();
  assert.deepEqual(keys("<p>{n} {n === 1 ? 'recipe' : 'recipes'}</p>"), ['recipe|recipes'], 'with all its plural forms');
  assert.deepEqual(keys("<p>Used in {n} {n !== 1 ? 'recipes' : 'recipe'}.</p>"), ['Used in {0} {1}.', 'recipe|recipes']);
  assert.deepEqual(keys("<p>Your {which === 1 ? 'first ' : 'second '}path</p>"), ['Your {0}path', 'first ', 'second '], 'a number that counts nothing');
  assert.deepEqual(keys('<OneLine title="The lamp is out" sub="Buy oil in the shop" />'), ['Buy oil in the shop', 'The lamp is out']);
  assert.deepEqual(keys("<Why text={full ? 'Full' : null} /><Invitation yes=\"Open\" no=\"Later\" />"), ['Full', 'Later', 'Open']);
  assert.deepEqual(keys("<p>{__t(own(e) ? 'yours' : lent(e) ? 'lent to you' : 'of the guild')}</p>"), ['lent to you', 'of the guild', 'yours'], 'every text a choice may come out as');
});

// Two small words that are both names of styles ("at sea") look like a class list to the build.
test('no text is taken for a list of style names', () => {
  for (const f of files) {
    const src = readFileSync(f, 'utf8');
    if (!src.includes('i18n:skip')) (f.endsWith('.ts') ? transformTs : transform)(src, f);
  }
  assert.deepEqual([...classy].sort(), ['bonus kind', 'bonus lines', 'empty slot', 'no rules', 'other member', 'other members'], "ids of the server and what stands in __t.w(…) are fine here; a text needs __t('…') around it");
});
