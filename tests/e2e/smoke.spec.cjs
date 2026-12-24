// The journeys that must never break, in a real browser against a local backend with every migration (see run.mjs).
const { join } = require('node:path');
const { test, expect } = require(join(process.env.PLAYWRIGHT, 'test'));

// Names of heroes are letters only.
const uniq = () => 'E' + Array.from({ length: 9 }, () => String.fromCharCode(97 + Math.floor(Math.random() * 26))).join('');

/** Any console error, uncaught exception or refused request on this page ends up in the list. */
function guard(page) {
  const bad = [];
  page.on('pageerror', (e) => bad.push(`uncaught: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') bad.push(`console: ${m.text().slice(0, 300)}`); });
  page.on('response', (r) => { if (r.status() >= 400) bad.push(`${r.status()} ${r.request().method()} ${r.url()}`); });
  return bad;
}

/** Play as guest, name, race, and past the story. */
async function newHero(page) {
  const name = uniq();
  await page.goto('/');
  await page.locator('button.primary.big').click();
  await page.locator('input[maxlength="16"]').fill(name);
  await page.locator('form button.primary').click();
  await page.locator('button.race').first().click();
  await page.getByRole('dialog').locator('button.primary').click();
  await page.locator('.scene button.link').click(); // Skip
  await expect(page.locator('.scene')).toHaveCount(0);
  return name;
}

test('a guest makes a hero and fights the first fight to its end; the hero is still there after a reload @lang', async ({ page }) => {
  const bad = guard(page);
  const name = await newHero(page);
  await page.locator('button.primary', { hasText: '⚔' }).first().click();
  const fight = page.locator('.fight-window');
  const attack = fight.locator('.actions button.primary.big');
  await expect(attack).toBeVisible();
  await expect(async () => {
    if (await attack.isVisible()) await attack.click({ timeout: 1500 }).catch(() => {});
    await expect(attack).toHaveCount(0, { timeout: 300 });
  }).toPass({ timeout: 60_000 });
  await expect(fight.locator('button').last()).toBeVisible();
  expect(await fight.innerText()).not.toMatch(/undefined|NaN|\[object/);
  await page.reload();
  await expect(page.getByText(name).first()).toBeVisible();
  expect(bad).toEqual([]);
});

/** Opens the views (tabs inside a screen) of the open screen, one after the other. */
async function views(page) {
  const tabs = page.locator('main [role=tablist] button[role=tab]:visible:enabled');
  for (let i = 0; i < Math.min(await tabs.count(), 12); i++) {
    const b = tabs.nth(i);
    if (!(await b.isVisible())) continue;
    await b.click({ timeout: 3000 }).catch(() => {}); // a tab may go away with the view it opened
    await page.waitForTimeout(350);
  }
}

test('every screen and every view in it opens', async ({ page, isMobile }) => {
  const bad = guard(page);
  await newHero(page);
  if (!isMobile) {
    const tabs = page.locator('nav.rail .rg').first().locator('button');
    expect(await tabs.count()).toBeGreaterThan(3);
    for (let i = 0; i < await tabs.count(); i++) {
      await tabs.nth(i).click();
      await expect(tabs.nth(i)).toHaveClass(/active/);
      await page.waitForTimeout(700);
      await views(page);
    }
  } else {
    const bar = page.locator('nav.tabbar button');
    const n = (await bar.count()) - 1; // the last one is More
    expect(n).toBeGreaterThan(2);
    for (let i = 0; i < n; i++) {
      await bar.nth(i).click();
      await page.waitForTimeout(700);
      await views(page);
    }
    await bar.last().click();
    const tiles = await page.locator('.more .tile').count();
    expect(tiles).toBeGreaterThan(3);
    for (let i = 0; i < tiles; i++) {
      if (!(await page.locator('.more .tiles').isVisible())) await bar.last().click();
      await page.locator('.more .tile').nth(i).click();
      await page.waitForTimeout(700);
      await page.keyboard.press('Escape');
    }
  }
  await expect(page.getByText(/could not be shown|went wrong/i)).toHaveCount(0);
  expect(bad).toEqual([]);
});

test('every window of the side menu opens and closes', async ({ page, isMobile }) => {
  test.skip(isMobile, 'on a phone these are the tiles of More');
  const bad = guard(page);
  await newHero(page);
  const low = page.locator('nav.rail .rg.low button');
  expect(await low.count()).toBeGreaterThan(2);
  for (let i = 0; i < await low.count(); i++) {
    await low.nth(i).click();
    await expect(page.getByRole('dialog').last()).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(page.getByRole('dialog')).toHaveCount(0);
  }
  expect(bad).toEqual([]);
});

test('the screens nobody opened yet come behind the game, and a slow one does not start it again', async ({ page }) => {
  const bad = guard(page), files = [];
  page.on('response', (r) => files.push(new URL(r.url()).pathname));
  await page.route(/\/assets\/(Hero|Skills)-[\w-]+\.css$/, async (r) => { await new Promise((go) => setTimeout(go, 7000)); await r.continue(); });
  await page.goto('/');
  await expect(page.locator('button.primary.big')).toBeVisible();
  expect(files.filter((f) => /\/(City|Fight|Guild|Hero|Skills|WhatsNew|Guide)-/.test(f))).toEqual([]);
  await newHero(page);
  await page.evaluate(() => { window.sameGame = true; });
  await expect.poll(() => files.some((f) => /\/QuestLog-/.test(f)), { timeout: 40_000 }).toBe(true);
  await page.waitForTimeout(1500);
  expect(await page.evaluate(() => window.sameGame)).toBe(true);
  expect(bad).toEqual([]);
});

test('two players: one says a line, the other reads it at once', async ({ browser, isMobile }) => {
  test.skip(isMobile, 'the same code as on a PC');
  const open = async () => {
    const context = await browser.newContext({ serviceWorkers: 'block', viewport: { width: 1366, height: 850 } });
    const page = await context.newPage();
    await newHero(page);
    return page;
  };
  const [a, b] = [await open(), await open()];
  const line = `hello ${uniq()}`;
  await a.locator('aside input[type=text], aside input:not([type])').last().fill(line);
  await a.getByRole('button', { name: 'Send' }).click();
  await expect(b.locator('aside').getByText(line)).toBeVisible({ timeout: 10_000 });
  await a.context().close();
  await b.context().close();
});
