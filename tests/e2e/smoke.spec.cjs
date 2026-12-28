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

test('the start page stands there without the game, and the game comes behind it', async ({ page }) => {
  const bad = guard(page), asked = [];
  let open = () => {};
  const until = new Promise((go) => { open = go; });
  page.on('request', (r) => asked.push(new URL(r.url()).pathname));
  await page.route(/\/assets\/(map|state)-[\w-]+\.js$/, async (r) => { await until; await r.continue(); });   // a slow line: the game is not here yet
  await page.goto('/');
  await expect(page.locator('button.primary.big')).toBeVisible();
  await expect.poll(() => asked.some((f) => /\/map-/.test(f))).toBe(true);
  await page.locator('button.primary.big').click();
  await expect(page.locator('.lanterns')).toBeVisible();
  open();
  await expect(page.locator('input[maxlength="16"]')).toBeVisible({ timeout: 30_000 });
  // Whoever is logged in has all of it from the start, and never sees the start page again.
  await page.reload();
  await expect(page.locator('input[maxlength="16"]')).toBeVisible({ timeout: 30_000 });
  expect(bad).toEqual([]);
});

test('a start page that stood open while a release came out starts the new one', async ({ page }) => {
  let gone = true;   // the file of the old release went away, and the start page comes back under its name
  await page.route(/\/assets\/App-[\w-]+\.js$/, (r) => (gone ? r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>x</title>' }) : r.continue()));
  page.on('request', (r) => { if (r.resourceType() === 'fetch' && new URL(r.url()).pathname === '/') gone = false; });
  await page.goto('/');
  await page.locator('button.primary.big').click();
  await expect(page.locator('input[maxlength="16"]')).toBeVisible({ timeout: 40_000 });
  expect(gone).toBe(false);
});

test('a browser that speaks Ukrainian is met in Ukrainian, and the game waits for its words @lang', async ({ page, request }, info) => {
  const cut = await request.get('/shelf.json').then((r) => r.json()).then((s) => s.pieces?.ua, () => null);
  test.skip(!cut || !info.project.name.endsWith('-uk'), 'needs a website with Ukrainian words');
  const bad = guard(page), says = (l) => expect.poll(async () => /[а-яіїєґ]{3,}/i.test(await l.innerText())).toBe(true);
  let open = () => {};
  const until = new Promise((go) => { open = go; });
  await page.route(/\/shelf\/words-ua-ui\./, async (r) => { await until; await r.continue(); });   // a slow line: only the start page's own words are here
  await page.goto('/');
  await expect(page.locator('html')).toHaveAttribute('lang', 'uk');
  await says(page.locator('button.primary.big'));
  await page.locator('button.primary.big').click();
  await expect(page.locator('.lanterns')).toBeVisible();
  await page.waitForTimeout(1500);
  await expect(page.locator('input[maxlength="16"]')).toHaveCount(0);
  open();
  await expect(page.locator('input[maxlength="16"]')).toBeVisible({ timeout: 30_000 });
  await says(page.locator('main, #app').first());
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

test('a guest takes the data along and deletes the account; the pages about it open', async ({ page, isMobile }) => {
  const bad = guard(page);
  const name = await newHero(page);
  if (isMobile) {
    await page.locator('nav.tabbar button').last().click();
    await page.locator('.more .tile', { hasText: 'Settings' }).click();
  } else await page.locator('nav.rail button', { hasText: 'Settings' }).click();
  const settings = page.getByRole('dialog', { name: 'Settings' });
  await settings.getByRole('tab', { name: 'Account' }).click();
  await settings.getByText('Your account and data').click();
  await expect(settings.getByRole('button', { name: 'Change email' })).toHaveCount(0); // a guest has none

  const file = page.waitForEvent('download');
  await settings.getByRole('button', { name: 'Download my data' }).click();
  const got = await file;
  expect(got.suggestedFilename()).toContain(name);
  const data = JSON.parse(require('node:fs').readFileSync(await got.path(), 'utf8'));
  expect(JSON.stringify(data)).toContain(name);

  for (const p of ['privacy', 'terms']) {
    const [tab] = await Promise.all([page.waitForEvent('popup'), settings.locator(`a[href="/${p}"]`).click()]);
    const seen = guard(tab);
    await expect(tab.locator('h1')).toHaveText(p === 'privacy' ? 'Privacy' : 'Terms');
    await tab.getByRole('link', { name: 'Українською' }).click();
    await expect(tab.locator('html')).toHaveAttribute('lang', 'uk');
    expect(await tab.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
    expect(seen).toEqual([]);
    await tab.close();
  }
  expect(bad).toEqual([]);

  const remove = async (typed) => {
    await settings.getByRole('button', { name: 'Delete my account' }).click();
    const ask = page.getByRole('dialog', { name: 'Question' });
    await ask.locator('input').fill(typed);
    await ask.getByRole('button', { name: 'OK' }).click();
  };
  await remove('Somebody');
  await expect(page.getByText('That is not the name of your hero')).toBeVisible();
  await remove(name.toLowerCase());
  await expect(page.getByText('Your account is deleted.')).toBeVisible();
  await page.getByRole('dialog', { name: 'Question' }).getByRole('button', { name: 'OK' }).click();
  await expect(page.getByText('Forgot your password?')).toBeVisible(); // the login screen of a device that has played
  await page.reload();
  await expect(page.getByText('Forgot your password?')).toBeVisible();
  await expect(page.getByText(name)).toHaveCount(0);
});
