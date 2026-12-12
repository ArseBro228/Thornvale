// Tiny scanner for plpgsql function bodies: finds log_entry(...) calls and RAISE EXCEPTION statements
// outside string literals and splits their arguments. Used by scripts/textcodes.mjs and the tests.

/** Positions in `src` that are inside a string literal or comment (as a Uint8Array mask). */
export function codeMask(src) {
  const m = new Uint8Array(src.length);
  let i = 0;
  while (i < src.length) {
    const c = src[i];
    if (c === '-' && src[i + 1] === '-') {
      const e = src.indexOf('\n', i); const end = e < 0 ? src.length : e;
      m.fill(1, i, end); i = end; continue;
    }
    if (c === '/' && src[i + 1] === '*') {
      const e = src.indexOf('*/', i + 2); const end = e < 0 ? src.length : e + 2;
      m.fill(1, i, end); i = end; continue;
    }
    if (c === "'") {
      let j = i + 1;
      while (j < src.length) {
        if (src[j] === "'" && src[j + 1] === "'") { j += 2; continue; }
        if (src[j] === "'") break;
        j++;
      }
      m.fill(1, i, j + 1); i = j + 1; continue;
    }
    if (c === '$') {
      const t = /^\$[A-Za-z_]*\$/.exec(src.slice(i, i + 40));
      if (t && !/[A-Za-z0-9_]/.test(src[i - 1] ?? '')) {
        const e = src.indexOf(t[0], i + t[0].length); const end = e < 0 ? src.length : e + t[0].length;
        m.fill(1, i, end); i = end; continue;
      }
    }
    i++;
  }
  return m;
}

/** Splits `s` at top-level commas (outside parens, brackets and strings). */
export function splitArgs(s) {
  const mask = codeMask(s);
  const out = []; let depth = 0; let start = 0;
  for (let i = 0; i < s.length; i++) {
    if (mask[i]) continue;
    const c = s[i];
    if (c === '(' || c === '[') depth++;
    else if (c === ')' || c === ']') depth--;
    else if (c === ',' && depth === 0) { out.push(s.slice(start, i).trim()); start = i + 1; }
  }
  out.push(s.slice(start).trim());
  return out;
}

/** Index of the parenthesis closing the one at `open`. */
function closeParen(src, mask, open) {
  let depth = 0;
  for (let i = open; i < src.length; i++) {
    if (mask[i]) continue;
    if (src[i] === '(') depth++;
    else if (src[i] === ')' && --depth === 0) return i;
  }
  return -1;
}

/** The value of a plain SQL string literal 'it''s', or null. */
export function literal(s) {
  const m = /^'((?:[^']|'')*)'$/s.exec(s.trim());
  return m ? m[1].replace(/''/g, "'") : null;
}

/** The template and arguments of format('tpl', a, b) or a plain 'literal'; null for anything else. */
export function template(expr) {
  const lit = literal(expr);
  if (lit != null) return { tpl: lit, args: [] };
  const m = /^format\s*\(/i.exec(expr.trim());
  if (!m) return null;
  const e = expr.trim();
  const mask = codeMask(e);
  const close = closeParen(e, mask, e.indexOf('('));
  if (close !== e.length - 1) return null;
  const args = splitArgs(e.slice(e.indexOf('(') + 1, close));
  const tpl = literal(args[0]);
  if (tpl == null) return null;
  // Only %s / %L style placeholders, no positional ones (%1$s) to keep templates simple.
  if (/%\d+\$/.test(tpl)) return null;
  return { tpl, args: args.slice(1) };
}

/** Every `public.log_entry(` (or bare `log_entry(`) call outside strings: {start, end, args}. */
export function logCalls(src) {
  const mask = codeMask(src);
  const out = [];
  const re = /(?:public\.)?log_entry\s*\(/g;
  let m;
  while ((m = re.exec(src))) {
    if (mask[m.index]) continue;
    if (/[A-Za-z0-9_.]/.test(src[m.index - 1] ?? '') && !src.slice(m.index).startsWith('public.')) continue;
    const open = m.index + m[0].length - 1;
    const close = closeParen(src, mask, open);
    if (close < 0) continue;
    out.push({ start: m.index, end: close + 1, args: splitArgs(src.slice(open + 1, close)) });
  }
  return out;
}

/** Every RAISE EXCEPTION statement outside strings: {start, end, text, fmt, args, hasUsing}. */
export function raises(src) {
  const mask = codeMask(src);
  const out = [];
  const re = /\braise\s+exception\b/gi;
  let m;
  while ((m = re.exec(src))) {
    if (mask[m.index]) continue;
    let i = m.index + m[0].length; let depth = 0;
    for (; i < src.length; i++) {
      if (mask[i]) continue;
      if (src[i] === '(') depth++;
      else if (src[i] === ')') depth--;
      else if (src[i] === ';' && depth === 0) break;
    }
    const body = src.slice(m.index + m[0].length, i).trim();
    const um = /\busing\b/i.exec(body.replace(/'(?:[^']|'')*'/g, (s) => ' '.repeat(s.length)));
    const head = um ? body.slice(0, um.index).trim() : body;
    const parts = head ? splitArgs(head) : [];
    out.push({ start: m.index, end: i, text: body, fmt: parts.length ? literal(parts[0]) : null, args: parts.slice(1), hasUsing: !!um });
  }
  return out;
}

/**
 * Splits a whole `case ... end` expression into its parts, or returns null.
 * {subject, arms: [{when, then}], else} (subject null for a searched CASE, else null when missing).
 */
export function parseCase(expr) {
  const e = expr.trim();
  if (!/^case\b/i.test(e) || !/\bend$/i.test(e)) return null;
  const mask = codeMask(e);
  const toks = []; // [kind, index, length] at depth 0 of parens and nested CASEs
  let paren = 0; let cdepth = 0;
  const re = /\b(case|when|then|else|end)\b|[()]/gi;
  let m;
  while ((m = re.exec(e))) {
    if (mask[m.index]) continue;
    const t = m[0].toLowerCase();
    if (t === '(') { paren++; continue; }
    if (t === ')') { paren--; continue; }
    if (paren) continue;
    if (t === 'case') { cdepth++; if (cdepth === 1) toks.push(['case', m.index, 4]); continue; }
    if (t === 'end') { if (cdepth === 1) toks.push(['end', m.index, 3]); cdepth--; continue; }
    if (cdepth === 1) toks.push([t, m.index, t.length]);
  }
  if (!toks.length || toks[0][0] !== 'case' || toks.at(-1)[0] !== 'end' || toks.at(-1)[1] + 3 !== e.length) return null;
  const piece = (a, b) => e.slice(toks[a][1] + toks[a][2], toks[b][1]).trim();
  const out = { subject: piece(0, 1) || null, arms: [], else: null };
  for (let i = 1; i < toks.length - 1; i++) {
    if (toks[i][0] === 'when') {
      if (toks[i + 1]?.[0] !== 'then') return null;
      out.arms.push({ when: piece(i, i + 1), then: piece(i + 1, i + 2) });
      i++;
    } else if (toks[i][0] === 'else') out.else = piece(i, i + 1);
    else return null;
  }
  return out.arms.length ? out : null;
}

/**
 * Turns a text expression into a list of branches, each a plain template expression:
 * `case c when x then format('A %s', d) else 'B' end` or `format(case k when .. then 'A %s' .. end, d)`.
 * Returns {build(fn)} that rebuilds the CASE with fn(branchExpr) in every arm, or null.
 */
export function branches(expr) {
  const e = expr.trim();
  const c = parseCase(e);
  if (c) {
    const parts = [...c.arms.map((a) => a.then), ...(c.else != null ? [c.else] : [])];
    return {
      parts,
      build: (fn) =>
        `case${c.subject ? ' ' + c.subject : ''} ${c.arms.map((a) => `when ${a.when} then ${fn(a.then)}`).join(' ')}` +
        `${c.else != null ? ` else ${fn(c.else)}` : ''} end`,
    };
  }
  const f = /^format\s*\(/i.exec(e);
  if (f && e.endsWith(')')) {
    const args = splitArgs(e.slice(e.indexOf('(') + 1, -1));
    const inner = parseCase(args[0]);
    if (inner) {
      const rest = args.slice(1).join(', ');
      const wrap = (t) => `format(${t}${rest ? ', ' + rest : ''})`;
      const sub = {
        subject: inner.subject,
        arms: inner.arms.map((a) => ({ when: a.when, then: wrap(a.then) })),
        else: inner.else != null ? wrap(inner.else) : null,
      };
      const parts = [...sub.arms.map((a) => a.then), ...(sub.else != null ? [sub.else] : [])];
      return {
        parts,
        build: (fn) =>
          `case${sub.subject ? ' ' + sub.subject : ''} ${sub.arms.map((a) => `when ${a.when} then ${fn(a.then)}`).join(' ')}` +
          `${sub.else != null ? ` else ${fn(sub.else)}` : ''} end`,
      };
    }
  }
  return null;
}
