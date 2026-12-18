// Makes every game icon from the painted source art/icon-source.png (1024x1024: the square
// icon tile on a dark red ground).
// Usage: node scripts/icons.mjs   (needs Playwright with Chromium available)
//   public/icon-192.png, icon-512.png   the tile alone, rounded corners transparent (manifest "any")
//   public/icon-maskable-512.png        the whole picture, tile inside the safe zone (manifest "maskable")
//   public/apple-touch-icon.png         180x180, square and opaque (iOS rounds the corners itself)
//   public/favicon-32.png, favicon.ico  browser tab (ico holds 16, 32 and 48)
import { chromium } from 'playwright';
import { readFileSync, writeFileSync } from 'node:fs';

const out = (name) => new URL(`../public/${name}`, import.meta.url).pathname;
const src = 'data:image/png;base64,' + readFileSync(new URL('../art/icon-source.png', import.meta.url)).toString('base64');
// Where the tile sits in the source picture (pixels), and its corner radius.
const TILE = { x: 102, y: 105, size: 818, radius: 140 };

const browser = await chromium.launch();
const page = await browser.newPage();
await page.setContent(`<img id="src" src="${src}">`);
await page.waitForFunction(() => document.getElementById('src').complete);

async function render(size, { tile = true, round = false } = {}) {
  const url = await page.evaluate(({ size, tile, round, T }) => {
    const img = document.getElementById('src');
    const c = document.createElement('canvas');
    c.width = c.height = size;
    const g = c.getContext('2d');
    g.imageSmoothingQuality = 'high';
    if (round) {
      g.beginPath();
      g.roundRect(0, 0, size, size, (T.radius / T.size) * size);
      g.clip();
    }
    if (tile) g.drawImage(img, T.x, T.y, T.size, T.size, 0, 0, size, size);
    else g.drawImage(img, 0, 0, size, size);
    return c.toDataURL('image/png');
  }, { size, tile, round, T: TILE });
  return Buffer.from(url.split(',')[1], 'base64');
}

writeFileSync(out('icon-192.png'), await render(192, { round: true }));
writeFileSync(out('icon-512.png'), await render(512, { round: true }));
writeFileSync(out('icon-maskable-512.png'), await render(512, { tile: false }));
writeFileSync(out('apple-touch-icon.png'), await render(180));
writeFileSync(out('favicon-32.png'), await render(32, { round: true }));

// favicon.ico with PNG entries (read by every current browser).
const sizes = [16, 32, 48];
const pngs = [];
for (const s of sizes) pngs.push(await render(s, { round: true }));
const head = Buffer.alloc(6 + 16 * sizes.length);
head.writeUInt16LE(0, 0); head.writeUInt16LE(1, 2); head.writeUInt16LE(sizes.length, 4);
let offset = head.length;
sizes.forEach((s, i) => {
  const e = 6 + 16 * i;
  head.writeUInt8(s, e); head.writeUInt8(s, e + 1); head.writeUInt8(0, e + 2); head.writeUInt8(0, e + 3);
  head.writeUInt16LE(1, e + 4); head.writeUInt16LE(32, e + 6);
  head.writeUInt32LE(pngs[i].length, e + 8); head.writeUInt32LE(offset, e + 12);
  offset += pngs[i].length;
});
writeFileSync(out('favicon.ico'), Buffer.concat([head, ...pngs]));
await browser.close();
