// v0.39.9: the security headers of the site (public/_headers, which Cloudflare Pages reads). The build fills in the content
// security policy, because it names the inline script of index.html by its hash: worked out here from the built page, the
// hash cannot be forgotten after an edit. Used by vite.config.ts; `vite preview` sends the same headers, with the policy enforced.
import { createHash } from 'node:crypto';

/** Both databases: every site's /watch page talks to both (src/watch/watch.ts). */
export const DATABASES = ['https://xziudquvqhtipdupznku.supabase.co', 'https://lbtgkxpsjhgdwwnicthx.supabase.co'];

/** Hashes of the inline scripts of a page, as a policy names them. */
export const scriptHashes = (html) => [...html.matchAll(/<script(?![^>]*\ssrc=)[^>]*>([\s\S]*?)<\/script>/gi)]
  .map((m) => `'sha256-${createHash('sha256').update(m[1]).digest('base64')}'`);

/** The policy for these pages. `api`: the database this build talks to (a local one is not among the two above). */
export function policy(pages, api) {
  const hosts = [...new Set([...DATABASES, ...(api ? [new URL(api).origin] : [])])].flatMap((h) => [h, h.replace(/^http/, 'ws')]);
  const inline = pages.map((p) => /\son[a-z]+\s*=\s*["']/i.exec(p.replace(/<script[\s\S]*?<\/script>/gi, '').replace(/<!--[\s\S]*?-->/g, ''))).find(Boolean);
  if (inline) throw new Error(`A page has an inline handler (${inline[0].trim()}): the policy blocks those. Use addEventListener.`);
  return [
    `default-src 'self'`,
    `script-src 'self' ${[...new Set(pages.flatMap(scriptHashes))].join(' ')}`.trim(),
    `style-src 'self' 'unsafe-inline'`,            // style attributes of Svelte and of the drawn pictures, watch.html
    `img-src 'self' data: blob:`,                  // baked pieces of the map, figures
    `font-src 'self'`,
    `connect-src 'self' blob: ${hosts.join(' ')}`,  // blob: the map reads its own baked pieces again
    `worker-src 'self'`, `manifest-src 'self'`, `media-src 'self'`,
    `object-src 'none'`, `base-uri 'none'`, `form-action 'self'`, `frame-src 'none'`, `frame-ancestors 'none'`,
  ].join('; ');
}

/** public/_headers with the policy in its place. */
export function fill(template, pages, api) {
  if (template.split('__CSP__').length !== 2) throw new Error('public/_headers must name __CSP__ once');
  const out = template.replace('__CSP__', policy(pages, api));
  const long = out.split('\n').find((l) => l.length > 2000);      // Cloudflare drops longer lines
  if (long) throw new Error(`A line of _headers is too long (${long.length}): ${long.slice(0, 60)}`);
  return out;
}

/** The headers of the block for every page: { name: value }. */
export function forEveryPage(text) {
  const block = /^\/\*\n((?:[ \t]+.*\n?|#.*\n)+)/m.exec(text)?.[1] ?? '';
  return Object.fromEntries([...block.matchAll(/^[ \t]+([\w-]+):[ \t]*(.*)$/gm)].map((m) => [m[1], m[2].trim()]));
}
