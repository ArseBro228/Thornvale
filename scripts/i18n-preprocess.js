// v0.8.3: build-time translation hooks.
//
// A Svelte markup preprocessor that wraps the English text of every component in __t(...), so the
// UI can show another language without hand-editing every string:
//   <p>You have {n} gold.</p>         ->  <p>{__t("You have {0} gold.", [n])}</p>
//   placeholder="Hero name"           ->  placeholder={__t("Hero name")}
//   {done ? 'Ready' : `${n} left`}    ->  {done ? __t("Ready") : __t("{0} left", [n])}
// __t() looks the English text up in the dictionary of the chosen language (src/lib/i18n) and
// falls back to the English text, so anything untranslated still reads fine.
//
// Skipped: <script>, <style>, <code>, <pre>, any element with a data-noi18n attribute, and whole
// files with <!-- i18n:skip --> (the Guide has a hand-written Russian copy).
// scripts/i18n-extract.mjs uses collectKeys() to list every key for the dictionaries.
import { parse } from 'svelte/compiler';
import { readFileSync as _read, readdirSync as _readdir } from 'node:fs';
import { join as _join } from 'node:path';
import MagicString from 'magic-string';

// v0.42.0: + the words the shared parts take: <OneLine sub="…">, <Why text="…">, <Invitation yes="…" no="…">.
const ATTRS = new Set(['title', 'placeholder', 'aria-label', 'alt', 'label', 'sub', 'text', 'yes', 'no']);
const SKIP_TAGS = new Set(['script', 'style', 'code', 'pre', 'svelte:head']);
const LETTERS = /[A-Za-z]{2,}/;
const IMPORT = "import { __t } from '/src/lib/i18n/index.svelte.ts';";

const collapse = (s) => s.replace(/\s+/g, ' ');
// v0.19.3: in files marked <!-- i18n:rich --> (the Guide) a sentence with <strong>/<em>/<b>/<i>/<br> inside is one
// key with the tags kept ("Tap a <strong>district</strong> to see it"), shown with {@html __tH(...)}.
const INLINE = new Set(['strong', 'em', 'b', 'i', 'br']);
let RICH = false;
const IMPORT_H = "import { __t, __tH } from '/src/lib/i18n/index.svelte.ts';";

/** Template for nodes that are only text, values and attribute-less inline tags; null otherwise. */
function richTemplate(nodes, src, keys, args) {
  let t = '';
  for (const n of nodes) {
    if (n.type === 'Text') t += n.data.replace(/[<>]/g, (c) => (c === '<' ? '&lt;' : '&gt;'));
    else if (n.type === 'ExpressionTag') { t += `{${args.length}}`; args.push(exprSource(n.expression, src, keys)); }
    else if (n.type === 'RegularElement' && INLINE.has(n.name) && !(n.attributes ?? []).length) {
      if (n.name === 'br') { t += '<br>'; continue; }
      const inner = richTemplate(n.fragment.nodes, src, keys, args);
      if (inner == null) return null;
      t += `<${n.name}>${inner}</${n.name}>`;
    } else if (n.type === 'Comment') continue;
    else return null;
  }
  return t;
}

function isFragment(v) {
  return v && typeof v === 'object' && v.type === 'Fragment' && Array.isArray(v.nodes);
}

/** Source of an expression with its own display strings wrapped too. */
function exprSource(expr, src, keys) {
  const edits = [];
  exprEdits(expr, src, edits, keys);
  let text = src.slice(expr.start, expr.end);
  edits.sort((a, b) => b[0] - a[0]);
  for (const [a, b, t] of edits) text = text.slice(0, a - expr.start) + t + text.slice(b - expr.start);
  return text;
}

/** Rewrites string literals and template literals in the "result" positions of an expression. */
function exprEdits(expr, src, out, keys) {
  if (!expr) return;
  switch (expr.type) {
    case 'Literal':
      // v0.42.0: a lone lower-case word too ("sold", "nothing"): what stands here is shown, so it is no id. (In scripts it mostly is one: there it needs __t().)
      if (typeof expr.value === 'string' && LETTERS.test(expr.value) && (/^[a-z-]+$/.test(expr.value) || !/^[a-z0-9_-]+$/.test(expr.value))) {
        keys.add(expr.value);
        out.push([expr.start, expr.end, `__t(${JSON.stringify(expr.value)})`]);
      }
      return;
    case 'TemplateLiteral': {
      let tmpl = '';
      const args = [];
      expr.quasis.forEach((q, i) => {
        tmpl += q.value.cooked;
        if (i < expr.expressions.length) {
          // v0.8.6: words chosen inside the template (`${n === 1 ? 'step' : 'steps'}`) are translated too.
          const e = expr.expressions[i];
          let a;
          [tmpl, a] = templatePart(tmpl, i, e, src, keys, () => { const x = argSource(e, src, keys); return x !== src.slice(e.start, e.end) ? x : exprSource(e, src, keys); });
          args.push(a);
        }
      });
      if (!LETTERS.test(tmpl.replace(/\{\d+\}/g, ''))) { const v = valuesOnly(expr, tmpl, args, src); if (v) out.push([expr.start, expr.end, v]); return; }
      keys.add(tmpl);
      out.push([expr.start, expr.end, `__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})`]);
      return;
    }
    case 'ConditionalExpression': {
      // v0.42.0: {n} {n === 1 ? 'recipe' : 'recipes'}: the word for a count, with its plural forms (as in scripts).
      const count = countWord(expr, src, keys);
      if (count) { out.push([expr.start, expr.end, count]); return; }
      exprEdits(expr.consequent, src, out, keys);
      exprEdits(expr.alternate, src, out, keys);
      return;
    }
    case 'LogicalExpression':
      if (expr.operator === '??' || expr.operator === '||') {
        exprEdits(expr.left, src, out, keys);
        exprEdits(expr.right, src, out, keys);
      } else if (expr.operator === '&&') {
        exprEdits(expr.right, src, out, keys);
      }
      return;
    case 'BinaryExpression':
      // 'a' + b + 'c': leave alone (rare, and translating halves reads badly).
      return;
    case 'CallExpression':
      // v0.19.4: list.map((z) => `${z.name} (tier ${z.tier})`).join(', '): text built inside callbacks.
      scriptEdits(expr, src, out, keys);
      return;
    default:
      return;
  }
}

function hasNoI18n(node) {
  return (node.attributes ?? []).some((a) => a.type === 'Attribute' && a.name === 'data-noi18n');
}

function processAttributes(node, src, out, keys) {
  for (const a of node.attributes ?? []) {
    if (a.type !== 'Attribute' || a.name === 'class' || a.name === 'style') continue;   // no words for a player in there
    const val = a.value;
    if (val === true) continue;
    const parts = Array.isArray(val) ? val : [val];
    if (!ATTRS.has(a.name)) {
      // v0.19.3: handlers and other expressions: sentences inside them (toasts, confirms) are wrapped too.
      if (parts.length === 1 && parts[0].type === 'ExpressionTag') scriptEdits(parts[0].expression, src, out, keys);
      continue;
    }
    if (parts.length === 1 && parts[0].type === 'ExpressionTag') {
      exprEdits(parts[0].expression, src, out, keys);
      continue;
    }
    let tmpl = '';
    const args = [];
    for (const p of parts) {
      if (p.type === 'Text') tmpl += p.data;
      else if (p.type === 'ExpressionTag') {
        // v0.19.4: sentences chosen inside the attribute's values are translated too.
        let a;
        [tmpl, a] = templatePart(tmpl, args.length, p.expression, src, keys, () => exprSource(p.expression, src, keys));
        args.push(a);
      }
    }
    tmpl = collapse(tmpl).trim();
    if (!LETTERS.test(tmpl.replace(/\{\d+\}/g, ''))) continue;
    keys.add(tmpl);
    out.push([a.start, a.end, `${a.name}={__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})}`]);
  }
}

/** Only a space: written as such, or as {' '}. */
const blank = (n) => (n.type === 'Text' ? /^[ \t\r\n]*$/.test(n.data)
  : n.expression.type === 'Literal' && typeof n.expression.value === 'string' && /^ *$/.test(n.expression.value));

function processNodes(nodes, src, out, keys) {
  if (RICH && nodes.some((n) => n.type === 'RegularElement' && INLINE.has(n.name)) &&
      nodes.some((n) => n.type === 'Text' && LETTERS.test(n.data))) {
    const args = [];
    const tpl = richTemplate(nodes, src, keys, args);
    if (tpl != null) {
      const real = nodes.filter((n) => n.type !== 'Comment' && !(n.type === 'Text' && !n.data.trim()));
      let start = real[0].start, end = real[real.length - 1].end;
      const first = real[0], last = real[real.length - 1];
      if (first.type === 'Text') start += first.raw.length - first.raw.trimStart().length;
      if (last.type === 'Text') end -= last.raw.length - last.raw.trimEnd().length;
      const key = collapse(tpl).trim();
      keys.add(key);
      out.push([start, end, `{@html __tH(${JSON.stringify(key)}${args.length ? `, [${args.join(', ')}]` : ''})}`]);
      return;
    }
  }
  let run = [];
  const flush = () => {
    // {' '} at the edge keeps a space that Svelte would drop there. It is no part of the sentence: the key stays the same with and without it.
    while (run.length && blank(run[0])) run.shift();
    while (run.length && blank(run[run.length - 1])) run.pop();
    if (!run.length) return;
    const texts = run.filter((n) => n.type === 'Text');
    const plain = texts.map((t) => t.data).join('');
    if (!LETTERS.test(plain)) {
      // No words: still look inside the expressions for strings.
      for (const n of run) if (n.type === 'ExpressionTag') exprEdits(n.expression, src, out, keys);
      run = [];
      return;
    }
    let start = run[0].start;
    let end = run[run.length - 1].end;
    const first = run[0];
    const last = run[run.length - 1];
    if (first.type === 'Text') start += first.raw.length - first.raw.trimStart().length;
    if (last.type === 'Text') end -= last.raw.length - last.raw.trimEnd().length;
    let tmpl = '';
    const args = [];
    for (const n of run) {
      if (n.type === 'Text') tmpl += n.data;
      else {
        // v0.19.4: {n} arrow{n === 1 ? '' : 's'} -> the word goes into the value with its plural forms.
        let a;
        [tmpl, a] = templatePart(tmpl, args.length, n.expression, src, keys, () => exprSource(n.expression, src, keys));
        args.push(a);
      }
    }
    // A leading or trailing &nbsp; sits inside the replaced range: keep it outside the key.
    const lead = /^\s*/.exec(tmpl)[0].includes('\u00a0') ? '"\\u00a0" + ' : '';
    const trail = /\s*$/.exec(tmpl)[0].includes('\u00a0') ? ' + "\\u00a0"' : '';
    tmpl = collapse(tmpl).trim();
    if (!LETTERS.test(tmpl.replace(/\{\d+\}/g, ''))) {
      // Only values left ({n} {arrows}): no key, just the values in place.
      const js = '`' + tmpl.replace(/[`\\$]/g, (c) => '\\' + c).replace(/\{(\d+)\}/g, (m, i) => '${' + args[Number(i)] + '}') + '`';
      out.push([start, end, `{${lead}${js}${trail}}`]);
      run = [];
      return;
    }
    keys.add(tmpl);
    out.push([start, end, `{${lead}__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})${trail}}`]);
    run = [];
  };
  for (const n of nodes) {
    if (n.type === 'Text' || n.type === 'ExpressionTag') {
      run.push(n);
      continue;
    }
    flush();
    if (n.type === 'Comment') continue;
    walk(n, src, out, keys);
  }
  flush();
}

function walk(node, src, out, keys) {
  if (!node || typeof node !== 'object') return;
  if ((node.type === 'RegularElement' || node.type === 'SvelteElement') && (SKIP_TAGS.has(node.name) || hasNoI18n(node))) return;
  if (node.type === 'RegularElement' || node.type === 'Component' || node.type === 'SvelteElement' || node.type === 'SvelteComponent') {
    processAttributes(node, src, out, keys);
  }
  for (const [k, v] of Object.entries(node)) {
    if (k === 'attributes' || k === 'expression' || k === 'metadata') continue;
    if (isFragment(v)) processNodes(v.nodes, src, out, keys);
  }
}

// ---- strings in scripts ----------------------------------------------------------------------
const CALLS = new Set(['toast', 'confirm', 'alert', 'prompt', 'call', 'adminCall', 'act', 'run']);
const PROPS = new Set(['label', 'name', 'blurb', 'title', 'hint', 'desc', 'description', 'text', 'ok', 'okText', 'yes', 'what', 'verb', 'per',
  'note', 'intro', 'help', 'tip', 'msg', 'message', 'reason', 'warn', 'empty', 'caption', 'subtitle', 'short', 'head', 'heading',
  'header', 'sub', 'tooltip', 'button', 'cta', 'singular', 'noun', 'lead', 'long', 'full', 'more', 'less', 'flavor', 'lore', 'v', 'k', 'detail', 'details', 'sub', 'info', 'line']);
/** Prose: starts with a capital letter and has a space ("Join a guild to lay sieges"), never an id or a CSS class. */
const isProse = (n) => (n?.type === 'Literal' && typeof n.value === 'string' && /^[A-Z]/.test(n.value) && /\s/.test(n.value)) ||
  (n?.type === 'TemplateLiteral' && /^[A-Z]/.test(n.quasis[0].value.cooked) && n.quasis.some((q) => /\s/.test(q.value.cooked))) ||
  (n?.type === 'ConditionalExpression' && (isProse(n.consequent) || isProse(n.alternate)));
/** A label value: 'Physical', `Class (${x})`, or a ternary of those. */
const labelish = (n) => capWord(n) || (n?.type === 'TemplateLiteral' && /^[A-Z][a-z]/.test(n.quasis[0].value.cooked)) ||
  (n?.type === 'ConditionalExpression' && labelish(n.consequent) && labelish(n.alternate));
const capWord = (n) => n?.type === 'Literal' && typeof n.value === 'string' && /^[A-Z][a-z]/.test(n.value);
const looksLikeText = (v) => LETTERS.test(v) && (/\s/.test(v) || /^[A-Z]/.test(v));

const word = (n) => n?.type === 'Literal' && typeof n.value === 'string' && /^[A-Za-z][a-z -]{2,}$/.test(n.value);   // v0.27.2: 'Walking', 'Auto-gathering' too
/** n === 1 ? 'land' : 'lands' -> __t.w(n, 'land', 'lands') (plural forms); null for anything else (which === 1 ? 'first ' : 'second ' counts nothing). */
function countWord(e, src, keys) {
  const t = e.test;
  if (!(word(e.consequent) && word(e.alternate) && !/ $/.test(e.consequent.value) && t.type === 'BinaryExpression' && ['===', '!=='].includes(t.operator) &&
      t.right.type === 'Literal' && t.right.value === 1)) return null;
  const [one, other] = t.operator === '===' ? [e.consequent.value, e.alternate.value] : [e.alternate.value, e.consequent.value];
  keys.add(`${one}|${other}`);
  return `__t.w(${src.slice(t.left.start, t.left.end)}, ${JSON.stringify(one)}, ${JSON.stringify(other)})`;
}

/**
 * v0.19.3: source for a value inside a wrapped template. A word picked by a ternary is translated too:
 * n === 1 ? 'land' : 'lands' -> __t.w(n, 'land', 'lands') (plural forms); x ? 'healing' : 'mana' -> __t('healing')...
 */
function argSource(e, src, keys) {
  const raw = src.slice(e.start, e.end);
  // v0.27.2: a fallback word or phrase after ?? or || ("${name ?? 'Someone'} calls") is translated too.
  if (e.type === 'LogicalExpression' && (e.operator === '??' || e.operator === '||') && e.right.type === 'Literal' &&
      typeof e.right.value === 'string' && /^[A-Z][A-Za-z' -]{2,}$/.test(e.right.value)) {
    keys.add(e.right.value);
    return `(${src.slice(e.left.start, e.left.end)} ${e.operator} __t(${JSON.stringify(e.right.value)}))`;
  }
  if (e.type !== 'ConditionalExpression') return raw;
  const count = countWord(e, src, keys);
  if (count) return count;
  const t = e.test;
  const side = (n) => {
    if (word(n)) { keys.add(n.value); return `__t(${JSON.stringify(n.value)})`; }
    if (n.type === 'ConditionalExpression') return argSource(n, src, keys);
    return src.slice(n.start, n.end);
  };
  if (!(word(e.consequent) || word(e.alternate) || e.consequent.type === 'ConditionalExpression' || e.alternate.type === 'ConditionalExpression')) return raw;
  return `(${src.slice(t.start, t.end)} ? ${side(e.consequent)} : ${side(e.alternate)})`;
}

/**
 * v0.19.4: `${n} turn${n === 1 ? '' : 's'}` -> the word goes into the value: __t.w(n, 'turn', 'turns'), so languages
 * with more plural forms (Ukrainian, Russian) get them. Returns { count, suffix } or null.
 */
function suffixPlural(e, src) {
  if (e?.type !== 'ConditionalExpression') return null;
  const lit = (n) => n?.type === 'Literal' && typeof n.value === 'string' ? n.value : null;
  const a = lit(e.consequent), b = lit(e.alternate), t = e.test;
  if (a == null || b == null || t?.type !== 'BinaryExpression' || t.right?.type !== 'Literal' || t.right.value !== 1) return null;
  const count = src.slice(t.left.start, t.left.end);
  if (['===', '=='].includes(t.operator) && a === '' && /^(s|es)$/.test(b)) return { count, suffix: b };
  if (['!==', '!=', '>'].includes(t.operator) && b === '' && /^(s|es)$/.test(a)) return { count, suffix: a };
  return null;
}
/** Appends one ${} of a template: the word-plural case, or the usual {i}. */
function templatePart(tmpl, i, e, src, keys, other) {
  const sp = suffixPlural(e, src);
  const m = sp && /([A-Za-z]+)$/.exec(tmpl);
  if (m) {
    const one = m[1], many = one + sp.suffix;
    keys.add(`${one}|${many}`);
    return [tmpl.slice(0, -one.length) + `{${i}}`, `__t.w(${sp.count}, ${JSON.stringify(one)}, ${JSON.stringify(many)})`];
  }
  return [tmpl + `{${i}}`, other()];
}

/** A template left with values only after the plural word moved into a value: rebuild it as a plain template. */
function valuesOnly(node, tmpl, args, src) {
  const raws = node.expressions.map((e) => src.slice(e.start, e.end));
  if (args.every((a, i) => a === raws[i])) return null;
  return '`' + tmpl.replace(/[`\\$]/g, (c) => '\\' + c).replace(/\{(\d+)\}/g, (m, i) => '${' + args[Number(i)] + '}') + '`';
}

function forceLit(node, out, keys) {
  keys.add(node.value);
  out.push([node.start, node.end, `__t(${JSON.stringify(node.value)})`]);
}

function scriptLiteral(node, src, out, keys) {
  if (!node) return;
  if (node.type === 'Literal' && typeof node.value === 'string') {
    if (looksLikeText(node.value)) {
      keys.add(node.value);
      out.push([node.start, node.end, `__t(${JSON.stringify(node.value)})`]);
    }
  } else if (node.type === 'TemplateLiteral') {
    let tmpl = '';
    const args = [];
    node.quasis.forEach((q, i) => {
      tmpl += q.value.cooked;
      if (i < node.expressions.length) {
        let a;
        [tmpl, a] = templatePart(tmpl, i, node.expressions[i], src, keys, () => argSource(node.expressions[i], src, keys));
        args.push(a);
      }
    });
    const bare = tmpl.replace(/\{\d+\}/g, '');
    if (!LETTERS.test(bare)) { const v = valuesOnly(node, tmpl, args, src); if (v) out.push([node.start, node.end, v]); return; }
    if (!(/\s/.test(bare) || /^[A-Z]/.test(bare.trim()))) return;
    keys.add(tmpl);
    out.push([node.start, node.end, `__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})`]);
  } else if (node.type === 'ConditionalExpression') {
    scriptLiteral(node.consequent, src, out, keys);
    scriptLiteral(node.alternate, src, out, keys);
  } else if (node.type === 'LogicalExpression' && (node.operator === '??' || node.operator === '||')) {
    scriptLiteral(node.left, src, out, keys);
    scriptLiteral(node.right, src, out, keys);
  }
}

/** __t(worn(e) ? 'worn' : 'in your bag'): wrapped by hand, and every text it may come out as is a key. */
function choices(n, keys) {
  if (n?.type !== 'ConditionalExpression') return;
  for (const x of [n.consequent, n.alternate]) if (x.type === 'Literal' && typeof x.value === 'string') keys.add(x.value); else choices(x, keys);
}

function calleeName(c) {
  if (!c) return '';
  if (c.type === 'Identifier') return c.name;
  if (c.type === 'MemberExpression' && !c.computed && c.property.type === 'Identifier') return c.property.name;
  return '';
}

/** Finds display strings in a script AST: arguments of toast()/confirm()/call()…, and label/name/… properties. */
export function scriptEdits(program, src, out, keys) {
  const seen = new Set();
  // cmp: inside a comparison or an id-taking call, where a string is a value the code checks, not text.
  const visit = (node, parent, pkey, cmp = false) => {
    if (!node || typeof node !== 'object' || seen.has(node)) return;
    seen.add(node);
    if (Array.isArray(node)) { node.forEach((n) => visit(n, parent, pkey, cmp)); return; }
    // A callback passed to such a call is ordinary code again: .on('event', () => toast('Joined!'))
    if (node.type === 'ArrowFunctionExpression' || node.type === 'FunctionExpression') cmp = false;
    if (node.type === 'CallExpression' && CALLS.has(calleeName(node.callee))) {
      for (const a of node.arguments) scriptLiteral(a, src, out, keys);
    } else if (node.type === 'Property' && !node.computed && node.key &&
               PROPS.has(node.key.type === 'Identifier' ? node.key.name : node.key.value)) {
      scriptLiteral(node.value, src, out, keys);
    } else if (node.type === 'CallExpression' && ['__t', '__tH', 'trData', 'trServer', 'plural', 'tr', 't'].includes(calleeName(node.callee))) {
      if (calleeName(node.callee) === '__t') choices(node.arguments[0], keys);
      return; // already wrapped by hand
    } else if ((node.type === 'ReturnStatement' || node.type === 'ArrowFunctionExpression') && isProse(node.type === 'ReturnStatement' ? node.argument : node.body)) {
      // return 'Join a guild to lay sieges'; () => 'Some sentence'
      scriptLiteral(node.type === 'ReturnStatement' ? node.argument : node.body, src, out, keys);
    } else if (node.type === 'ObjectExpression' && node.properties.length >= 2 &&
               node.properties.every((pr) => pr.type === 'Property' && labelish(pr.value)) && node.properties.some((pr) => capWord(pr.value))) {
      // A label map: { physical: 'Physical', magic: 'Magic' }
      for (const pr of node.properties) scriptLiteral(pr.value, src, out, keys);
    } else if (!cmp && node.type === 'Literal' && typeof node.value === 'string' && /^[A-Z][a-z]+$/.test(node.value) &&
               ((parent?.type === 'ConditionalExpression' && pkey !== 'test') || (parent?.type === 'LogicalExpression' && pkey === 'right')) &&
               !COMMON_IDS.has(node.value)) {
      // v0.19.3: a one-word label picked in a ternary: area.type === 'city' ? 'Buildings' : 'Monsters'
      scriptLiteral(node, src, out, keys);
      return;
    } else if (!cmp && node.type === 'Literal' && typeof node.value === 'string' && /^\s*(and|or|then|or else)\s*$/.test(node.value) &&
               parent?.type === 'CallExpression' && calleeName(parent.callee) === 'join') {
      // v0.19.4: list.join(' and ')
      forceLit(node, out, keys);
      return;
    } else if (!cmp && node.type === 'Literal' && typeof node.value === 'string' && /^[a-z]{3,}$/.test(node.value) && !COMMON_IDS.has(node.value) &&
               ((parent?.type === 'ConditionalExpression' && pkey !== 'test' && [parent.consequent, parent.alternate].some((b) => b !== node && (b.type === 'Literal' || b.type === 'TemplateLiteral') && (sentence(b) || wordy(b)))) ||
                (parent?.type === 'LogicalExpression' && pkey === 'right' && parent.left?.type === 'MemberExpression' && /_(NAME|LABEL)S?$/.test(parent.left.object?.name ?? '')))) {
      // v0.19.3: a lowercase word beside text: leader ? 'leads a pack' : 'pack'; PACK_NAME[k] ?? 'pack'
      forceLit(node, out, keys);
      return;
    } else if (!cmp && (node.type === 'Literal' || node.type === 'TemplateLiteral') && (sentence(node) || (node.type === 'TemplateLiteral' && node.expressions.some((e) => suffixPlural(e, src))) || wordy(node, (parent?.type === 'CallExpression' && parent.callee?.property?.name === 'push') || (parent?.type === 'Property' && pkey === 'value') || parent?.type === 'ArrayExpression')) && freeContext(parent, pkey, node) && !FONTS.test(String(node.value ?? ''))) {
      // v0.19.3: any other sentence ("Rule saved", `Win ${n} fights`) where it is not an id, key or comparison.
      scriptLiteral(node, src, out, keys);
      return;
    }
    const inCmp = cmp || (node.type === 'BinaryExpression' && ['===', '!==', '==', '!='].includes(node.operator)) ||
      (node.type === 'SwitchCase') || ((node.type === 'CallExpression' || node.type === 'NewExpression') && ID_CALLS.has(calleeName(node.callee)));
    for (const [k, v] of Object.entries(node)) {
      if (k === 'parent' || k === 'loc' || k === 'metadata' || k === 'leadingComments' || k === 'trailingComments') continue;
      // A call's callee and a switch's body are not part of the comparison.
      const c = inCmp && !(node.type === 'SwitchCase' && k === 'consequent') && !(k === 'callee');
      if (v && typeof v === 'object') visit(v, node, k, c);
    }
  };
  visit(program, null, null);
}

// Capitalised words that are keys or ids, not labels.
const COMMON_IDS = new Set(['Escape', 'Enter', 'Tab', 'Shift', 'Control', 'Alt', 'Meta', 'Backspace', 'Delete', 'ArrowLeft', 'ArrowRight',
  'ArrowUp', 'ArrowDown', 'Home', 'End', 'PageUp', 'PageDown', 'GET', 'POST']);
// Every CSS class name the game uses, so a class list in a script ('good small') is never taken for text.
let CSS = null;
function cssClasses() {
  if (CSS) return CSS;
  CSS = new Set();
  const take = (t) => { for (const m of t.matchAll(/\.([a-z][a-z0-9_-]*)/g)) CSS.add(m[1]); for (const m of t.matchAll(/class(?::|=)["{']?([a-z][a-z0-9 _-]*)/g)) for (const w of m[1].split(/\s+/)) CSS.add(w); };
  const walkDir = (d) => {
    for (const f of _readdir(d, { withFileTypes: true })) {
      const p = _join(d, f.name);
      if (f.isDirectory()) walkDir(p);
      else if (/\.(svelte|css)$/.test(f.name)) take(_read(p, 'utf8'));
    }
  };
  try { walkDir(_join(process.cwd(), 'src')); } catch { /* not in the repo root */ }
  return CSS;
}
/** v0.42.0: phrases that were taken for lists of style names. tests/unit/one-word-labels.test.ts knows them all: a text among them needs __t() by hand. */
export const classy = new Set();
/** Words a player reads, in any case: "per fight", `${n} armor` (not an id, CSS class list, URL or key). */
function wordy(n, pushed = false) {
  const text = n.type === 'Literal' ? (typeof n.value === 'string' ? n.value : '') : n.quasis.map((q) => q.value.cooked).join('\u0001');
  if (/^[a-z_]+(,\s*[a-z_]+)+$/.test(text.trim()) || /^\((pointer|hover|max-width|min-width|orientation|prefers|display-mode)/.test(text)) return false;
  if (!text || /:\/\/|^[#./]|[=<>{}\\]|^\s*[a-z0-9_-]+\s*$|\b(px|rem|em|deg|vh|vw)\b|^[a-z-]+\(|^--/.test(text)) return false;
  const words = text.split(/[^A-Za-z']+/).filter((w) => w.length >= 2);
  if (!words.some((w) => w.length >= 3)) return false;
  // Needs a standalone word next to a space (or a value): "armor" in "\u0001 armor".
  if (!/(^|[\s\u0001(])[A-Za-z']{2,}([\s\u0001.,:;!?)]|$)/.test(text)) return false;
  if (!/[\s\u0001]/.test(text)) return false;
  const css = cssClasses();
  // Parts pushed onto a list of stat bits (`${n} armor`) are text even when the words double as CSS classes.
  // A class list never has punctuation; "(tier {0})" or "+{0}% summon dmg" is text even when its words are class names.
  // v0.42.0: nor a value beside a space ("then {0} more {1}", "piece {0} of {1}"): the more parts the game has, the more of its words are names of styles.
  if (!pushed && !/[(),.:;·!?%+…]| \u0001|\u0001 /.test(text) && words.every((w) => css.has(w))) { classy.add(text); return false; }
  return true;
}
const FONTS = /^(Times New Roman|Segoe UI|Segoe UI Symbol|Noto|Apple Color Emoji|Courier New)/;
/** A sentence a player reads: starts with a capital letter and has at least two words. */
function sentence(n) {
  const text = n.type === 'Literal' ? (typeof n.value === 'string' ? n.value : '')
    : n.quasis.map((q) => q.value.cooked).join('{}');
  const bare = text.replace(/\{\}/g, ' ').trim();
  return /^[A-Z][a-z']*[ ,:;.!?-]/.test(bare) && (bare.match(/[A-Za-z]{2,}/g) ?? []).length >= 2 && !FONTS.test(bare) && !/[_/\\]|\.(png|svg|json)|^[A-Z][a-z]+(-[A-Z][a-z]+)+$/.test(bare);
}
// Calls whose string arguments are ids, queries or patterns, never text to show.
const ID_CALLS = new Set(['rpc', 'from', 'select', 'eq', 'neq', 'in', 'order', 'channel', 'on', 'startsWith', 'includes', 'endsWith',
  'match', 'test', 'replace', 'replaceAll', 'split', 'indexOf', 'querySelector', 'querySelectorAll', 'getItem', 'setItem', 'removeItem',
  'has', 'get', 'set', 'delete', 'RegExp', 'fetch', 'addEventListener', 'getElementById', 'createElement', 'setAttribute', 'is', 'filter',
  'ilike', 'like', 'contains', 'trObj']);
const ID_PROPS = new Set(['id', 'key', 'kind', 'slot', 'type', 'class', 'cls', 'icon', 'font', 'fontFamily', 'color', 'style', 'href', 'src',
  'url', 'code', 'ref', 'value']);
function freeContext(parent, pkey, node) {
  if (!parent) return true;
  if (parent.type === 'BinaryExpression' && ['===', '!==', '==', '!='].includes(parent.operator)) return false;
  if (parent.type === 'SwitchCase' && pkey === 'test') return false;
  if (parent.type === 'Property' && pkey === 'key') return false;
  if (parent.type === 'Property' && ID_PROPS.has(parent.key?.name ?? parent.key?.value)) return false;
  if (parent.type === 'ImportDeclaration' || parent.type === 'ExportNamedDeclaration' || parent.type === 'ExportAllDeclaration') return false;
  if (parent.type === 'MemberExpression' && pkey === 'property') return false;
  if ((parent.type === 'CallExpression' || parent.type === 'NewExpression') && pkey === 'arguments' && ID_CALLS.has(calleeName(parent.callee))) return false;
  if (/^TS/.test(parent.type)) return false;
  if (parent.type === 'TaggedTemplateExpression') return false;
  return true;
}

/**
 * v0.42.3: the labels of a table that stands in a module, { id: 'global', label: 'Global' }, are read when they are shown and not once when the
 * file loads: `get label() { return (__t("Global")); }`. So they follow words that come later and a change of the language. Only plain texts in
 * a `const` of the module itself: what a function builds is built anew anyway, and what another function made of a table at the start stays as it was.
 */
function liveLabels(program, src, out) {
  const found = [];
  const bare = (n) => { while (n && /^TS(As|Satisfies|NonNull)Expression$/.test(n.type)) n = n.expression; return n; };
  const text = (n) => out.some(([a, b]) => a >= n.start && b <= n.end) || /\b__t\(/.test(src.slice(n.start, n.end));
  const plain = (n) => { n = bare(n); return !n || ['Literal', 'TemplateLiteral', 'Identifier', 'MemberExpression'].includes(n.type) || (n.type === 'CallExpression' && calleeName(n.callee) === '__t')
    || (n.type === 'ConditionalExpression' && plain(n.consequent) && plain(n.alternate)) || (n.type === 'BinaryExpression' && plain(n.left) && plain(n.right)) || (n.type === 'ArrayExpression' && n.elements.every(plain)); };
  const look = (n) => {
    n = bare(n);
    if (n?.type === 'ArrayExpression') n.elements.forEach(look);
    if (n?.type !== 'ObjectExpression') return;
    for (const p of n.properties) {
      if (p.type !== 'Property' || p.kind !== 'init' || p.method || p.shorthand || p.computed || !text(p.value)) continue;
      if (plain(p.value)) found.push(p); else look(p.value);
    }
  };
  for (const s of program.body) {
    const d = s.type === 'ExportNamedDeclaration' ? s.declaration : s;
    if (d?.type === 'VariableDeclaration' && d.kind === 'const') for (const v of d.declarations) look(v.init);
  }
  return found;
}

/** Same for a plain .ts module (src/lib), parsed through Svelte's TypeScript-aware parser. */
export function transformTs(code, filename = '') {
  const keys = new Set();
  if (code.includes('i18n:skip')) return { code, keys, changed: false };
  const pre = '<script lang="ts">';
  const ast = parse(pre + code + '</script>', { modern: true, filename });
  const out = [];
  scriptEdits(ast.instance.content, pre + code, out, keys);
  const live = /notes\b/.test(filename) ? [] : liveLabels(ast.instance.content, pre + code, out);   // (the patch notes are read in a window that comes after the words)
  if (!out.length && !live.length) return { code, keys, changed: false };
  const s = new MagicString(code);
  out.sort((a, b) => a[0] - b[0] || b[1] - a[1]);
  let lastEnd = -1;
  for (const [a, b, text] of out) {
    if (a < lastEnd) continue;
    s.overwrite(a - pre.length, b - pre.length, text);
    lastEnd = b;
  }
  for (const p of live) {
    const from = p.start - pre.length, key = code.slice(from, p.key.end - pre.length);
    s.overwrite(from, code.indexOf(':', p.key.end - pre.length) + 1, `get ${key}() { return (`);
    s.appendLeft(p.end - pre.length, '); }');
  }
  if (!/import \{[^}]*__t[^}]*\} from/.test(code)) s.prepend(IMPORT + '\n');
  return { code: s.toString(), keys, changed: true, map: s.generateMap({ hires: true, source: filename }) };
}

/** Returns { code, keys } with every English text wrapped in __t(). */
export function transform(content, filename = '') {
  const keys = new Set();
  if (content.includes('<!-- i18n:skip -->')) return { code: content, keys, changed: false };
  RICH = content.includes('<!-- i18n:rich -->');
  const ast = parse(content, { modern: true, filename });
  const out = [];
  processNodes(ast.fragment.nodes, content, out, keys);
  if (ast.instance) scriptEdits(ast.instance.content, content, out, keys);
  if (ast.module) scriptEdits(ast.module.content, content, out, keys);
  if (!out.length) return { code: content, keys, changed: false };
  const s = new MagicString(content);
  // Inner edits (inside an attribute already replaced) are dropped: keep the outermost.
  out.sort((a, b) => a[0] - b[0] || b[1] - a[1]);
  let lastEnd = -1;
  for (const [a, b, text] of out) {
    if (a < lastEnd) continue;
    s.overwrite(a, b, text);
    lastEnd = b;
  }
  const inst = ast.instance;
  if (inst) {
    const already = /import \{[^}]*__t[^}]*\} from/.test(content.slice(inst.start, inst.end));
    const open = content.indexOf('>', inst.start) + 1;
    if (!already) s.appendLeft(open, `\n  ${RICH ? IMPORT_H : IMPORT}`);
  } else {
    s.prepend(`<script lang="ts">\n  ${RICH ? IMPORT_H : IMPORT}\n</script>\n`);
  }
  RICH = false;
  return { code: s.toString(), keys, changed: true, map: s.generateMap({ hires: true, source: filename }) };
}

/** Vite plugin for the .ts modules in src/lib. */
export function i18nVite() {
  return {
    name: 'thornvale-i18n-ts',
    enforce: 'pre',
    transform(code, id) {
      if (!/\/src\/lib\/[^?]*\.ts$/.test(id) || id.includes('/i18n/')) return null;
      const r = transformTs(code, id);
      return r.changed ? { code: r.code, map: r.map } : null;
    },
  };
}

export function i18nPreprocess() {
  return {
    name: 'thornvale-i18n',
    markup({ content, filename }) {
      if (!filename || !filename.includes('/src/') || filename.includes('node_modules')) return;
      const r = transform(content, filename);
      if (!r.changed) return;
      return { code: r.code, map: r.map };
    },
  };
}
