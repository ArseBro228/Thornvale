// v0.40.0: a server function the client uses is named in at least one test here. Those that were not when this rule came
// are listed in untested.json, and the list only gets shorter.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { useDb, sql } from './helpers.mjs';

useDb();

const here = new URL('.', import.meta.url).pathname;
const LIST = join(here, 'untested.json');
const files = (dir) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f);
  return statSync(p).isDirectory() ? files(p) : [p];
});

test('no new function of the client without a test', async () => {
  const src = files(join(here, '../../src')).filter((f) => /\.(ts|svelte)$/.test(f) && !/patchnotes/.test(f)).map((f) => readFileSync(f, 'utf8')).join('\n');
  const tests = readdirSync(here).filter((f) => f.endsWith('.mjs') && f !== 'untested.test.mjs').map((f) => readFileSync(join(here, f), 'utf8')).join('\n');
  const quoted = new Set([...src.matchAll(/['"`]([a-z][a-z0-9_]*)['"`]/g)].map((m) => m[1]));
  const words = new Set(tests.match(/[A-Za-z0-9_]+/g));
  const fns = (await sql(`select distinct proname fn from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f' and prorettype <> 'trigger'::regtype
                             and has_function_privilege('authenticated', oid, 'execute') order by 1`)).map((r) => r.fn);
  const untested = fns.filter((f) => quoted.has(f) && !words.has(f));
  const known = JSON.parse(readFileSync(LIST, 'utf8'));
  assert.deepEqual(untested.filter((f) => !known.includes(f)), [], 'write a test that calls these (tests/db): the client uses them and no test names them');
  const over = known.filter((f) => !untested.includes(f));
  if (over.length && process.env.SHORTEN) {
    writeFileSync(LIST, `${JSON.stringify(known.filter((f) => !over.includes(f)), null, 1)}\n`);
    return;
  }
  assert.deepEqual(over, [], 'these have a test now, or are gone: take them out of tests/db/untested.json (SHORTEN=1 npm run test:db -- untested does it)');
});
