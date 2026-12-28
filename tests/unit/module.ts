// A module of src/lib as it is, with stand-ins for what it imports (a helper of the tests here, not a test).
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compileModule } from 'svelte/compiler';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url)), root = fileURLToPath(new URL('../../', import.meta.url));
let n = 0;
/** Something whose every name is a function that does nothing. */
export const quiet: any = new Proxy({}, { get: (_, k) => (typeof k === 'string' && k !== 'then' ? () => undefined : undefined) });

/**
 * `code`: what the module says, written as if it stood in src/lib. Files whose path fits `real` are taken as they are; for everything
 * else they import `stand` stands in: the names it has, and functions that do nothing for all others.
 * `how` 'client': with Svelte's real signals; 'server': $state is a plain value.
 */
export async function moduleOf(code: string, real: RegExp, stand: Record<string, unknown> = {}, how: 'server' | 'client' = 'server'): Promise<any> {
  const name = `__stand${n++}`;
  (globalThis as any)[name] = Object.setPrototypeOf(stand, quiet);
  const compile = async (text: string, file: string) => compileModule((await transform(text, { loader: 'ts' })).code, { filename: file, generate: how }).js.code;
  const plugin: Plugin = { name: 'stand', setup(b) {
    b.onResolve({ filter: /^\./ }, (a) => {
      if (/node_modules/.test(a.importer)) return undefined;
      const base = new URL(a.path, `file://${a.importer.replace(/[^/]+$/, '')}`).pathname, path = /\.(json|ts)$/.test(base) ? base : `${base}.ts`;
      return real.test(path) ? { path } : { path, namespace: 'stand' };
    });
    b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: `module.exports = globalThis.${name};`, loader: 'js' }));
    b.onLoad({ filter: /\.svelte\.ts$/ }, async (a) => ({ contents: await compile(readFileSync(a.path, 'utf8'), a.path), loader: 'js', resolveDir: root }));
  } };
  const out = await build({
    stdin: { contents: await compile(code, `${lib}entry.svelte.ts`), resolveDir: root, sourcefile: `${lib}entry.svelte.ts` },
    bundle: true, write: false, format: 'esm', platform: 'node', conditions: how === 'client' ? ['browser'] : [], plugins: [plugin], logLevel: 'silent',
  });
  const dir = mkdtempSync(join(tmpdir(), 'tv-module-'));
  try {
    writeFileSync(join(dir, 'm.mjs'), out.outputFiles[0].text);
    return await import(pathToFileURL(join(dir, 'm.mjs')).href);
  } finally { rmSync(dir, { recursive: true, force: true }); }
}
