// v0.40.0: every server function the client names exists, players may call it, and it takes the argument names the client
// sends. supabase.rpc() takes any text, so the type check cannot notice a wrong name: this test does.
//
// To see whether a new migration breaks tabs that are still open with the released client, run it against that source:
//   git worktree add /tmp/released origin/release
//   CLIENT_SRC=/tmp/released/src npm run test:db -- client_calls
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import ts from 'typescript';
import { useDb, sql } from './helpers.mjs';

useDb();

const SRC = process.env.CLIENT_SRC ?? new URL('../../src/', import.meta.url).pathname;
// What sends a call by its name. Everything that hands the name it is given on to one of these (call(), run(), mine() ...) is found by helpers().
const SENDS = /(^|\.)(rpc|act|partyAct|adminCall|fetchRpc|loadInto)$/;
// Wrappers that add an argument of their own: `run` of the two hero pages of the admin panel adds the open hero.
const ADDS = { 'components/AdminHeroes.svelte run': ['p_char'], 'components/Admin.svelte run': ['p_char'], 'components/AdminHeroMore.svelte run': ['p_char'] };

const files = (dir) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f);
  return statSync(p).isDirectory() ? files(p) : /\.(ts|svelte)$/.test(f) && !/patchnotes|textcodes/.test(f) ? [p] : [];
});
/** The code of a file: of a component its scripts and the handlers in its markup, on the lines where they stand. */
function code(path) {
  const text = readFileSync(path, 'utf8');
  if (!path.endsWith('.svelte')) return [[text, 0]];
  const line = (i) => text.slice(0, i).split('\n').length - 1;
  const scripts = [...text.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map((m) => [m[1], line(m.index)]);
  const markup = text.replace(/<(script|style)[\s\S]*?<\/\1>/g, (s) => s.replace(/[^\n]/g, ' '));
  // {(e) => run('x', { ... })}: the braces are matched by counting, because the arguments have braces of their own.
  const handlers = [];
  for (const m of markup.matchAll(/=\{(?=[^{}]*=>)/g)) {
    let deep = 1, i = m.index + 2;
    for (; i < markup.length && deep; i++) deep += markup[i] === '{' ? 1 : markup[i] === '}' ? -1 : 0;
    handlers.push([`(${markup.slice(m.index + 2, i - 1)});`, line(m.index)]);
  }
  return [...scripts, ...handlers];
}
/** Every piece of code of the client, read once. */
const trees = files(SRC).flatMap((path) => code(path).map(([text, at]) => ({ file: relative(SRC, path), at, tree: ts.createSourceFile('x.ts', text, ts.ScriptTarget.Latest, true) })));
/** The helpers: functions that give their first argument on as the name of a call. By file, because a short name may mean something else elsewhere; those that are exported count wherever they are imported. */
function helpers() {
  const known = new Map(), open = new Set();        // file -> names, names that other files import
  const brings = new Map(), own = new Map();        // file -> what it imports, the functions it has itself: act() of a fight page is another act()
  const calls = (file, by) => (SENDS.test(by) && !own.get(file)?.has(by)) || known.get(file)?.has(by) || (open.has(by) && brings.get(file)?.has(by));
  for (const { file, tree } of trees) for (const n of tree.statements) if (ts.isImportDeclaration(n) && n.importClause?.namedBindings && ts.isNamedImports(n.importClause.namedBindings)) {
    for (const e of n.importClause.namedBindings.elements) brings.set(file, (brings.get(file) ?? new Set()).add(e.name.text));
  }
  for (let more = true, round = 0; more || round < 2; round++) {        // the first round only learns whose names are whose
    if (round === 1) known.clear(), open.clear();
    more = false;
    for (const { file, tree } of trees) {
      const visit = (n) => {
        const fn = ts.isFunctionDeclaration(n) ? n : ts.isVariableDeclaration(n) && n.initializer && (ts.isArrowFunction(n.initializer) || ts.isFunctionExpression(n.initializer)) ? n.initializer : null;
        const name = fn && n.name && ts.isIdentifier(n.name) ? n.name.text : null, first = fn?.parameters[0];
        if (name) own.set(file, (own.get(file) ?? new Set()).add(name));
        if (name && fn.body && first && ts.isIdentifier(first.name) && !known.get(file)?.has(name)) {
          let gives = false;
          const look = (m) => { if (ts.isCallExpression(m) && m.arguments[0] && ts.isIdentifier(m.arguments[0]) && m.arguments[0].text === first.name.text && calls(file, m.expression.getText(tree))) gives = true; else if (!gives) ts.forEachChild(m, look); };
          look(fn.body);
          if (gives) {
            known.set(file, (known.get(file) ?? new Set()).add(name)); more = true;
            const holder = ts.isFunctionDeclaration(n) ? n : n.parent.parent;
            if (holder.modifiers?.some((x) => x.kind === ts.SyntaxKind.ExportKeyword)) open.add(name);
          }
        }
        ts.forEachChild(n, visit);
      };
      visit(tree);
    }
  }
  return { calls, names: [...known].flatMap(([file, set]) => [...set].map((n) => `${file} ${n}`)).sort() };
}
const HELPERS = helpers();
/** The reads that an action takes along: act('x', args, true, { also: [load, 'my_guild'] }). */
function along() {
  const found = [];
  for (const { file, at, tree } of trees) {
    const visit = (n) => {
      if (ts.isArrayLiteralExpression(n) && n.elements.length > 1 && (ts.isPropertyAssignment(n.parent) || ts.isVariableDeclaration(n.parent)) && /\balso\b/.test(n.parent.getText(tree).slice(0, 80))) {
        for (const e of n.elements.slice(1)) if (ts.isStringLiteralLike(e)) found.push({ fn: e.text, where: `${file}:${tree.getLineAndCharacterOfPosition(e.getStart(tree)).line + 1 + at}` });
      }
      ts.forEachChild(n, visit);
    };
    visit(tree);
  }
  return found;
}
function calls() {
  const found = [];
  for (const { file, at, tree } of trees) {
    const visit = (n) => {
      if (ts.isCallExpression(n) && n.arguments.length && ts.isStringLiteralLike(n.arguments[0]) && /^[a-z][a-z0-9]*(_[a-z0-9]+)*$/.test(n.arguments[0].text)) {
        const by = n.expression.getText(tree);
        // Any other wrapper is known by what it is given: an object with nothing but p_... in it.
        const plain = (a) => a && ts.isObjectLiteralExpression(a) && a.properties.length > 0 && a.properties.every((p) => ts.isSpreadAssignment(p) || /^p_/.test(p.name.getText(tree)));
        // loadInto(name, what to do with it, { args: { p_...: ... } }); with `from` it is no call at all, the name is only a name.
        const given = /loadInto$/.test(by) && n.arguments[2] && ts.isObjectLiteralExpression(n.arguments[2]) ? n.arguments[2].properties : [];
        const opt = (k) => given.find((p) => p.name?.getText(tree) === k)?.initializer;
        if (opt('from')) return ts.forEachChild(n, visit);
        const obj = n.arguments.slice(1).find(plain) ?? (plain(opt('args')) ? opt('args') : undefined);
        const named = (obj?.properties ?? []).filter((p) => !ts.isSpreadAssignment(p)).map((p) => p.name.getText(tree));
        if (HELPERS.calls(file, by) || named.length) {
          const second = n.arguments[1];
          found.push({
            fn: n.arguments[0].text, by, where: `${file}:${tree.getLineAndCharacterOfPosition(n.getStart(tree)).line + 1 + at}`,
            args: [...named, ...(ADDS[`${file} ${by}`] ?? [])],
            // Only a call without arguments, or with all of them written out, says which ones are left out.
            whole: /loadInto$/.test(by) ? !given.length || !!obj : /rpc$/.test(by) || obj ? (!second || !!obj) && !obj?.properties.some(ts.isSpreadAssignment) : false,
          });
        }
      }
      ts.forEachChild(n, visit);
    };
    visit(tree);
  }
  return found;
}

test('helpers that send a call by the name they are given are found by themselves', () => {
  if (process.env.CLIENT_SRC) return;
  for (const n of ['lib/lab.svelte.ts mine', 'lib/guild.svelte.ts call', 'lib/chat.svelte.ts say', 'lib/bank.svelte.ts run']) assert.ok(HELPERS.names.includes(n), `${n} is not among them: ${HELPERS.names.join(', ')}`);
});

test('what an action takes along is something the client may read', async () => {
  const kinds = new Map((await sql('select fn, kind from public.play_rules')).map((r) => [r.fn, r.kind]));
  const open = new Set((await sql(`select proname fn from pg_proc where pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', oid, 'execute')`)).map((r) => r.fn));
  const all = along();
  if (!process.env.CLIENT_SRC) assert.ok(all.length >= 8, `only ${all.length} found`);
  assert.deepEqual(all.filter((x) => !open.has(x.fn) || kinds.get(x.fn) === 'act').map((x) => `${x.where} ${x.fn}`), []);
});

test('every call of the client names a function players may call, with arguments it takes', async () => {
  const rows = await sql(`select proname fn, coalesce(proargnames, '{}') names, coalesce(proargmodes::text[], '{}') modes, pronargs - pronargdefaults needed,
      has_function_privilege('authenticated', oid, 'execute') open from pg_proc where pronamespace = 'public'::regnamespace`);
  const fns = Map.groupBy(rows.map((r) => {
    const takes = r.names.filter((_, i) => !r.modes.length || 'ibv'.includes(r.modes[i]));
    return { fn: r.fn, takes, needs: takes.slice(0, r.needed), open: r.open };
  }), (r) => r.fn);
  const all = calls();
  const bad = [];
  for (const c of all) {
    const forms = fns.get(c.fn);
      if (!forms) { if (HELPERS.calls(c.where.split(':')[0], c.by) || c.args.length) bad.push(`${c.where} ${c.fn}: no such function`); continue; }
    const open = forms.filter((f) => f.open);
    if (!open.length) { bad.push(`${c.where} ${c.fn}: players may not call it`); continue; }
    if (!open.some((f) => c.args.every((a) => f.takes.includes(a)) && (!c.whole || f.needs.every((a) => c.args.includes(a))))) {
      bad.push(`${c.where} ${c.fn}: sent (${c.args}), the server takes ${open.map((f) => `(${f.takes}), needs (${f.needs})`).join(' or ')}`);
    }
  }
  const names = new Set(all.filter((c) => fns.has(c.fn)).map((c) => c.fn));
  // If the client's way of calling changes, this test must not go quiet.
  if (!process.env.CLIENT_SRC) assert.ok(names.size > 400, `only ${names.size} functions found in the client`);
  for (const n of ['sync', 'fight_action', 'admin_set_admin', 'trade_set', 'guild_kick']) assert.ok(names.has(n), `${n} was not found in the client`);
  assert.deepEqual(bad, []);
});
