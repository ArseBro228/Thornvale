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
import MagicString from 'magic-string';

const ATTRS = new Set(['title', 'placeholder', 'aria-label', 'alt', 'label']);
const SKIP_TAGS = new Set(['script', 'style', 'code', 'pre', 'svelte:head']);
const LETTERS = /[A-Za-z]{2,}/;
// Lower-case single words that are shown as text (a lone lower-case word is usually an id).
const WORDS = new Set(['turn', 'turns', 'walk', 'ride', 'walking', 'riding', 'none', 'nobody', 'guest', 'admin', 'level', 'levels',
  'win', 'wins', 'loss', 'losses', 'member', 'members', 'officer', 'leader', 'gold', 'point', 'points', 'slot', 'slots', 'day', 'days',
  'hour', 'hours', 'minute', 'minutes', 'second', 'seconds', 'fight', 'fights', 'item', 'items', 'kill', 'kills', 'time', 'times',
  'piece', 'pieces', 'use', 'uses', 'charge', 'charges', 'step', 'steps', 'land', 'lands', 'place', 'places', 'hero', 'heroes',
  'soldier', 'soldiers', 'empty', 'equipped', 'locked', 'ready', 'done', 'active', 'away', 'here', 'you', 'on', 'off', 'yes', 'no']);
const IMPORT = "import { __t } from '/src/lib/i18n/index.svelte.ts';";

const collapse = (s) => s.replace(/\s+/g, ' ');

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
      if (typeof expr.value === 'string' && LETTERS.test(expr.value) && !/^[a-z0-9_-]+$/.test(expr.value) || (typeof expr.value === 'string' && /^[a-z]{3,}$/.test(expr.value) && WORDS.has(expr.value))) {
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
          tmpl += `{${i}}`;
          // v0.8.6: words chosen inside the template (`${n === 1 ? 'step' : 'steps'}`) are translated too.
          args.push(exprSource(expr.expressions[i], src, keys));
        }
      });
      if (!LETTERS.test(tmpl.replace(/\{\d+\}/g, ''))) return;
      keys.add(tmpl);
      out.push([expr.start, expr.end, `__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})`]);
      return;
    }
    case 'ConditionalExpression':
      exprEdits(expr.consequent, src, out, keys);
      exprEdits(expr.alternate, src, out, keys);
      return;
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
    default:
      return;
  }
}

function hasNoI18n(node) {
  return (node.attributes ?? []).some((a) => a.type === 'Attribute' && a.name === 'data-noi18n');
}

function processAttributes(node, src, out, keys) {
  for (const a of node.attributes ?? []) {
    if (a.type !== 'Attribute') continue;
    const val = a.value;
    if (val === true) continue;
    const parts = Array.isArray(val) ? val : [val];
    if (!ATTRS.has(a.name)) {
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
        tmpl += `{${args.length}}`;
        args.push(src.slice(p.expression.start, p.expression.end));
      }
    }
    tmpl = collapse(tmpl).trim();
    if (!LETTERS.test(tmpl.replace(/\{\d+\}/g, ''))) continue;
    keys.add(tmpl);
    out.push([a.start, a.end, `${a.name}={__t(${JSON.stringify(tmpl)}${args.length ? `, [${args.join(', ')}]` : ''})}`]);
  }
}

function processNodes(nodes, src, out, keys) {
  let run = [];
  const flush = () => {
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
        tmpl += `{${args.length}}`;
        args.push(exprSource(n.expression, src, keys));
      }
    }
    // A leading or trailing &nbsp; sits inside the replaced range: keep it outside the key.
    const lead = /^\s*/.exec(tmpl)[0].includes('\u00a0') ? '"\\u00a0" + ' : '';
    const trail = /\s*$/.exec(tmpl)[0].includes('\u00a0') ? ' + "\\u00a0"' : '';
    tmpl = collapse(tmpl).trim();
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
const PROPS = new Set(['label', 'name', 'blurb', 'title', 'hint', 'desc', 'description', 'text', 'ok', 'okText', 'what', 'verb', 'per',
  'note', 'intro', 'help', 'tip', 'msg', 'message', 'reason', 'warn', 'empty', 'caption', 'subtitle']);
/** Prose: starts with a capital letter and has a space ("Join a guild to lay sieges"), never an id or a CSS class. */
const isProse = (n) => (n?.type === 'Literal' && typeof n.value === 'string' && /^[A-Z]/.test(n.value) && /\s/.test(n.value)) ||
  (n?.type === 'TemplateLiteral' && /^[A-Z]/.test(n.quasis[0].value.cooked) && n.quasis.some((q) => /\s/.test(q.value.cooked))) ||
  (n?.type === 'ConditionalExpression' && (isProse(n.consequent) || isProse(n.alternate)));
const capWord = (n) => n?.type === 'Literal' && typeof n.value === 'string' && /^[A-Z][a-z]/.test(n.value);
const looksLikeText = (v) => LETTERS.test(v) && (/\s/.test(v) || /^[A-Z]/.test(v));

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
        tmpl += `{${i}}`;
        args.push(src.slice(node.expressions[i].start, node.expressions[i].end));
      }
    });
    const bare = tmpl.replace(/\{\d+\}/g, '');
    if (!LETTERS.test(bare) || !(/\s/.test(bare) || /^[A-Z]/.test(bare.trim()))) return;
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

function calleeName(c) {
  if (!c) return '';
  if (c.type === 'Identifier') return c.name;
  if (c.type === 'MemberExpression' && !c.computed && c.property.type === 'Identifier') return c.property.name;
  return '';
}

/** Finds display strings in a script AST: arguments of toast()/confirm()/call()…, and label/name/… properties. */
export function scriptEdits(program, src, out, keys) {
  const seen = new Set();
  const visit = (node) => {
    if (!node || typeof node !== 'object' || seen.has(node)) return;
    seen.add(node);
    if (Array.isArray(node)) { node.forEach(visit); return; }
    if (node.type === 'CallExpression' && CALLS.has(calleeName(node.callee))) {
      for (const a of node.arguments) scriptLiteral(a, src, out, keys);
    } else if (node.type === 'Property' && !node.computed && node.key &&
               PROPS.has(node.key.type === 'Identifier' ? node.key.name : node.key.value)) {
      scriptLiteral(node.value, src, out, keys);
    } else if (node.type === 'CallExpression' && calleeName(node.callee) === '__t') {
      return; // already wrapped by hand
    } else if ((node.type === 'ReturnStatement' || node.type === 'ArrowFunctionExpression') && isProse(node.type === 'ReturnStatement' ? node.argument : node.body)) {
      // return 'Join a guild to lay sieges'; () => 'Some sentence'
      scriptLiteral(node.type === 'ReturnStatement' ? node.argument : node.body, src, out, keys);
    } else if (node.type === 'ObjectExpression' && node.properties.length >= 2 &&
               node.properties.every((pr) => pr.type === 'Property' && capWord(pr.value))) {
      // A label map: { physical: 'Physical', magic: 'Magic' }
      for (const pr of node.properties) scriptLiteral(pr.value, src, out, keys);
    }
    for (const [k, v] of Object.entries(node)) {
      if (k === 'parent' || k === 'loc' || k === 'metadata' || k === 'leadingComments' || k === 'trailingComments') continue;
      if (v && typeof v === 'object') visit(v);
    }
  };
  visit(program);
}

/** Same for a plain .ts module (src/lib), parsed through Svelte's TypeScript-aware parser. */
export function transformTs(code, filename = '') {
  const keys = new Set();
  if (code.includes('i18n:skip')) return { code, keys, changed: false };
  const pre = '<script lang="ts">';
  const ast = parse(pre + code + '</script>', { modern: true, filename });
  const out = [];
  scriptEdits(ast.instance.content, pre + code, out, keys);
  if (!out.length) return { code, keys, changed: false };
  const s = new MagicString(code);
  out.sort((a, b) => a[0] - b[0] || b[1] - a[1]);
  let lastEnd = -1;
  for (const [a, b, text] of out) {
    if (a < lastEnd) continue;
    s.overwrite(a - pre.length, b - pre.length, text);
    lastEnd = b;
  }
  if (!/import \{[^}]*__t[^}]*\} from/.test(code)) s.prepend(IMPORT + '\n');
  return { code: s.toString(), keys, changed: true, map: s.generateMap({ hires: true, source: filename }) };
}

/** Returns { code, keys } with every English text wrapped in __t(). */
export function transform(content, filename = '') {
  const keys = new Set();
  if (content.includes('<!-- i18n:skip -->')) return { code: content, keys, changed: false };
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
    if (!already) s.appendLeft(open, `\n  ${IMPORT}`);
  } else {
    s.prepend(`<script lang="ts">\n  ${IMPORT}\n</script>\n`);
  }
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
