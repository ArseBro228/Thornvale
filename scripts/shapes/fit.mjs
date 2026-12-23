#!/usr/bin/env node
// v0.38.0: measures the drawings of lib/shapeart.ts (v0.38.7: and lib/brewart.ts) in a browser and writes src/lib/shapefit.ts (brewfit.ts): how to bring the big ones back onto the
// canvas (8 to 392, 12 to 392).
// Run it after a drawing has changed. It needs Playwright, which is not a dependency of the game:
//   NODE_PATH=$(npm root -g) node scripts/shapes/fit.mjs
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch();
for (const [art, list, out, name] of [['shapeart', 'SHAPE_PICTURES', 'shapefit', 'FIT'], ['brewart', 'BREW_PICTURES', 'brewfit', 'BREW_FIT']]) {
  const r = await build({ entryPoints: [`${ROOT}src/lib/${art}.ts`], bundle: true, format: 'esm', write: false });
  const { [list]: PICTURES } = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
  const page = await browser.newPage();
  const pics = Object.entries(PICTURES).map(([id, p]) => [id, p()]);
  await page.setContent(`<svg viewBox="0 0 400 400" width="400" height="400">${pics.map(([id, p]) => `<g id="${id}"><g transform="rotate(${p.tilt} 200 200)">${p.shapes.map((s) => `<path d="${s.d}" ${s.turn ? `transform="${s.turn}"` : ''} fill="${s.fill ? 'red' : 'none'}" ${s.width ? `stroke="red" stroke-width="${s.width}"` : ''}/>`).join('')}</g></g>`).join('')}</svg>`);
  // the box of each stroke by itself: a box around a turned group would be too big
  const boxes = await page.evaluate(() => [...document.querySelectorAll('svg > g')].map((g) => {
    const o = g.ownerSVGElement.getBoundingClientRect(), b = [1e9, 1e9, -1e9, -1e9];
    for (const p of g.querySelectorAll('path')) {
      const m = p.getScreenCTM(), n = p.getTotalLength(), w = (Number(p.getAttribute('stroke-width')) || 0) / 2;
      for (let i = 0; i <= 60; i++) { const q = p.getPointAtLength((n * i) / 60).matrixTransform(m), x = q.x - o.x, y = q.y - o.y; b[0] = Math.min(b[0], x - w); b[1] = Math.min(b[1], y - w); b[2] = Math.max(b[2], x + w); b[3] = Math.max(b[3], y + w); }
    }
    return [g.id, b];
  }));
  await page.close();
  const [L, T, R, B] = [8, 12, 392, 392], fit = {};
  for (const [id, [x0, y0, x1, y1]] of boxes) {
    if (x0 >= L && y0 >= T && x1 <= R && y1 <= B) continue;
    const k = Math.min(1, (R - L) / (x1 - x0), (B - T) / (y1 - y0));
    const move = (lo, hi, a, b) => (k * lo < a ? a - k * lo : k * hi > b ? b - k * hi : 0);
    // made smaller it stays in the middle; then it is pushed in from the side where it still sticks out
    const cx = 200 * (1 - k), cy = 200 * (1 - k), dx = move(x0 + cx / k, x1 + cx / k, L, R), dy = move(y0 + cy / k, y1 + cy / k, T, B);
    fit[id] = [Math.round((cx + dx) * 10) / 10, Math.round((cy + dy) * 10) / 10, Math.floor(k * 1000) / 1000];
  }
  writeFileSync(`${ROOT}src/lib/${out}.ts`, `// Written by scripts/shapes/fit.mjs: x, y and scale for the drawings of lib/${art}.ts that are bigger than the canvas.
export const ${name}: Record<string, [number, number, number]> = {
${Object.entries(fit).map(([k, v]) => `  ${k}: [${v.join(', ')}],`).join('\n')}
};
`);
  console.log(`${Object.keys(fit).length} of ${boxes.length} drawings fitted`);
}
await browser.close();
