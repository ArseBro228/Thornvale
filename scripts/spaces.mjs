#!/usr/bin/env node
// Finds words that run together, like "gold(−8,897 lost)". Part of `npm run check`.
//
//   node scripts/spaces.mjs          lists the places, and fails when there is one
//   node scripts/spaces.mjs --fix    writes {' '} into all of them
//
// Svelte drops white space at the start and at the end of every element and block: `gold{#if lost} (−{lost}){/if}` prints "gold(−8)". A space that
// is meant is written as {' '}: `gold{#if lost}{' '}(−{lost}){/if}`. It is no part of the sentence for the translators (scripts/i18n-preprocess.js).
// A line break at such a place is layout and is left alone.
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { parse } from 'svelte/compiler';

/** Elements that stand in the line, and those of them whose words touch the words around them. */
const TOUCH = new Set(['span', 'strong', 'em', 'b', 'i', 'small', 'a', 'label', 'code', 'mark', 'time', 'abbr', 'sup', 'sub', 'tspan']);
const INLINE = new Set([...TOUCH, 'button', 'kbd']);
/** These print nothing where they stand. */
const NOTHING = new Set(['Comment', 'ConstTag', 'DeclarationTag', 'DebugTag', 'SnippetBlock', 'SvelteHead', 'SvelteWindow', 'SvelteDocument', 'SvelteBody', 'TitleElement', 'StyleElement', 'Script']);
const shown = (fragment) => (fragment?.nodes ?? []).filter((n) => !NOTHING.has(n.type));
const inner = (n) => (n.type === 'IfBlock' ? [n.consequent, n.alternate] : n.type === 'EachBlock' ? [n.body, n.fallback] : n.type === 'AwaitBlock' ? [n.pending, n.then, n.catch] : [n.fragment]).filter(Boolean);

/** Does this node print something that touches what follows it (side 1) or what stands before it (side 0)? */
function touches(n, side) {
  if (!n) return false;
  const edge = (text) => (side ? /[^ \t\r\n]$/ : /^[^ \t\r\n]/).test(text);
  switch (n.type) {
    case 'Text': return edge(n.data);
    case 'ExpressionTag': return n.expression.type !== 'Literal' || edge(String(n.expression.value));
    case 'RegularElement': case 'SvelteElement': return INLINE.has(n.name);
    case 'Component': case 'SvelteComponent': case 'RenderTag': case 'HtmlTag': return true;
    default: return inner(n).some((f) => { const list = shown(f); return touches(side ? list[list.length - 1] : list[0], side); });
  }
}

/** The lost spaces of one component: [start, end] in its source. */
export function lostSpaces(src) {
  const found = [];
  /** before, after: does something touch this fragment from outside? */
  const look = (fragment, before, after) => {
    const list = shown(fragment);
    if (!list.length) return;
    const first = list[0], last = list[list.length - 1];
    const lead = first.type === 'Text' ? /^[ \t\r\n]*/.exec(first.raw)[0] : '', trail = last.type === 'Text' ? /[ \t\r\n]*$/.exec(last.raw)[0] : '';
    const onlySpace = (n, gap) => gap.length === n.raw.length;
    if (lead && !/\n/.test(lead) && before && (!onlySpace(first, lead) || touches(list[1], 0))) found.push([first.start, first.start + lead.length]);
    if (trail && !/\n/.test(trail) && after && !(first === last && onlySpace(last, trail)) && (!onlySpace(last, trail) || touches(list[list.length - 2], 1))) found.push([last.end - trail.length, last.end]);
    list.forEach((n, i) => {
      const prev = i ? touches(list[i - 1], 1) : before, next = i < list.length - 1 ? touches(list[i + 1], 0) : after;
      for (const f of inner(n)) {
        const items = shown(f), loop = n.type === 'EachBlock' && f === n.body;
        if (n.type === 'RegularElement' || n.type === 'SvelteElement') look(f, TOUCH.has(n.name) && prev, TOUCH.has(n.name) && next);
        else if (n.type === 'Component' || n.type === 'SvelteComponent') look(f, false, false);
        else look(f, prev || (loop && touches(items[items.length - 1], 1)), next || (loop && touches(items[0], 0)));
      }
      if (n.type === 'SnippetBlock') look(n.body, false, false);
    });
  };
  const root = parse(src, { modern: true }).fragment;
  look(root, false, false);
  const snippets = (n) => { if (!n || typeof n !== 'object') return; if (Array.isArray(n)) { n.forEach(snippets); return; } if (n.type === 'SnippetBlock') look(n.body, false, false); for (const [k, v] of Object.entries(n)) if (k !== 'metadata' && k !== 'expression' && k !== 'attributes') snippets(v); };
  snippets(root);
  return found.sort((a, b) => a[0] - b[0]);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const fix = process.argv.includes('--fix'), bad = [];
  let seen = 0;
  for (const dir of ['src', 'src/components']) for (const f of readdirSync(dir).filter((x) => x.endsWith('.svelte'))) {
    const file = join(dir, f), src = readFileSync(file, 'utf8'), lost = lostSpaces(src);
    seen++;
    for (const [a, b] of lost) bad.push(`${file}:${src.slice(0, a).split('\n').length}  …${src.slice(Math.max(0, a - 40), b + 40).replace(/\s+/g, ' ')}…`);
    if (fix && lost.length) writeFileSync(file, lost.reduceRight((s, [a, b]) => `${s.slice(0, a)}{' '}${s.slice(b)}`, src));
  }
  if (seen < 200) { console.error(`Only ${seen} components found: run it from the root of the project.`); process.exit(1); }
  if (bad.length) console[fix ? 'log' : 'error'](`${fix ? 'Written' : "Spaces that Svelte drops: write {' '} there, or run node scripts/spaces.mjs --fix"} (${bad.length}):\n${bad.join('\n')}`);
  if (bad.length && !fix) process.exit(1);
}
