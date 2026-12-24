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
// Everything the client uses to send a call by name: supabase.rpc and the wrappers around it.
const CALLER = /(^|\.)(rpc|act|partyAct|adminCall|call|run|read|ask|say|send|fetchRpc)$/;
// Wrappers that add an argument of their own: `run` of the two hero pages of the admin panel adds the open hero.
const ADDS = { 'components/Admin.svelte run': ['p_char'], 'components/AdminHeroMore.svelte run': ['p_char'] };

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
function calls() {
  const found = [];
  for (const path of files(SRC)) for (const [text, at] of code(path)) {
    const file = relative(SRC, path);
    const tree = ts.createSourceFile('x.ts', text, ts.ScriptTarget.Latest, true);
    const visit = (n) => {
      if (ts.isCallExpression(n) && n.arguments.length && ts.isStringLiteralLike(n.arguments[0]) && /^[a-z][a-z0-9]*(_[a-z0-9]+)*$/.test(n.arguments[0].text)) {
        const by = n.expression.getText(tree);
        // Any other wrapper is known by what it is given: an object with nothing but p_... in it.
        const obj = n.arguments.slice(1).find((a) => ts.isObjectLiteralExpression(a) && a.properties.length && a.properties.every((p) => ts.isSpreadAssignment(p) || /^p_/.test(p.name.getText(tree))));
        const named = (obj?.properties ?? []).filter((p) => !ts.isSpreadAssignment(p)).map((p) => p.name.getText(tree));
        if (CALLER.test(by) || named.length) {
          const second = n.arguments[1];
          found.push({
            fn: n.arguments[0].text, by, where: `${file}:${tree.getLineAndCharacterOfPosition(n.getStart(tree)).line + 1 + at}`,
            args: [...named, ...(ADDS[`${file} ${by}`] ?? [])],
            // Only a call without arguments, or with all of them written out, says which ones are left out.
            whole: /rpc$/.test(by) || obj ? (!second || !!obj) && !obj?.properties.some(ts.isSpreadAssignment) : false,
          });
        }
      }
      ts.forEachChild(n, visit);
    };
    visit(tree);
  }
  return found;
}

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
    // run('sword') may be anything; .rpc('sword') or something with p_ arguments is a call to the server.
    if (!forms) { if (/rpc$/.test(c.by) || c.args.length) bad.push(`${c.where} ${c.fn}: no such function`); continue; }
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
