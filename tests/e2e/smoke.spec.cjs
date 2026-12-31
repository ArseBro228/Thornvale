// The journeys that must never break, in a real browser against a local backend with every migration (see run.mjs).
const { join } = require('node:path');
const { test, expect, devices } = require(join(process.env.PLAYWRIGHT, 'test'));

// Names of heroes are letters only.
const uniq = () => 'E' + Array.from({ length: 9 }, () => String.fromCharCode(97 + Math.floor(Math.random() * 26))).join('');

/** Any console error, uncaught exception or refused request on this page ends up in the list. */
function guard(page) {
  const bad = [];
  page.on('pageerror', (e) => bad.push(`uncaught: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') bad.push(`console: ${m.text().slice(0, 300)}`); });
  page.on('response', async (r) => {
    if (r.status() < 400) return;
    const at = bad.push(`${r.status()} ${r.request().method()} ${r.url()}`) - 1;
    bad[at] += ` ${(await r.text().catch(() => '')).slice(0, 200)}`; // why it was refused
  });
  return bad;
}

/** Something arranged by hand: SQL in the database behind the site (E2E_DB, one on this machine: see run.mjs). */
async function arrange(text, args) {
  const { once } = await import('../../scripts/lib/migrate.mjs');
  return (await once(process.env.E2E_DB, text, args)).rows;
}

/**
 * Does the site have a line on which the server tells news (Realtime)? Asked beside the game, so that a broken game is not taken for a
 * missing line: a word sent to ourselves on a topic of our own has to come back.
 */
async function liveLine(page, sockets) {
  await expect.poll(() => sockets.length, { timeout: 15_000 }).toBeGreaterThan(0);
  return page.evaluate((url) => new Promise((done) => {
    const topic = `realtime:probe-${Math.random()}`, ws = new WebSocket(url), say = (event, payload, ref) => ws.send(JSON.stringify(url.includes('vsn=2') ? ['1', ref, topic, event, payload] : { topic, event, payload, ref, join_ref: '1' }));
    const end = (answer) => { done(answer); ws.close(); };
    setTimeout(end, 5000, false);
    ws.onerror = () => end(false);
    ws.onopen = () => say('phx_join', { config: { broadcast: { self: true, ack: false }, presence: { key: '' }, postgres_changes: [], private: false } }, '1');
    ws.onmessage = (m) => {
      if (String(m.data).includes('back to me')) end(true);
      else if (String(m.data).includes('phx_reply') && String(m.data).includes('"ok"')) say('broadcast', { type: 'broadcast', event: 'probe', payload: { text: 'back to me' } }, '2');
    };
  }), sockets[0]);
}

/** A player of their own beside the one of the test: another browser window, on a PC or a phone. */
async function player(browser, options = { viewport: { width: 1366, height: 850 } }) {
  const context = await browser.newContext({ serviceWorkers: 'block', locale: 'en-US', ...options });
  const page = await context.newPage(), bad = guard(page), sockets = [];
  page.on('websocket', (w) => sockets.push(w.url()));
  return { page, bad, sockets, name: await newHero(page), close: () => context.close() };
}

// Without the live line news comes with the heartbeat, which beats every 30 seconds at the slowest.
const NEWS = { timeout: 45_000 };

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
  await expect(page.locator('#app').getByText(name).first()).toBeVisible();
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

test('a hurt hero can read the next-step card under the Hero screen, and it leaves the screen to be seen', async ({ page }) => {
  const bad = guard(page);
  const name = await newHero(page);
  await arrange('update public.characters set hp = 20, hp_updated_at = now() where name = $1', [name]);
  await page.reload();
  await page.locator('nav button:visible', { hasText: 'Hero' }).first().click();
  const card = page.locator('.step-dock .next');
  await expect(card).toContainText('You are hurt');
  // v0.43.5 on a PC: the warning took the whole width, the title wrapped letter by letter, and the card, stuck to the bottom, hid the screen.
  expect((await card.locator('.what .tx').boundingBox()).width).toBeGreaterThan(100);
  expect((await card.boundingBox()).height).toBeLessThan(page.viewportSize().height / 3);
  expect(bad).toEqual([]);
});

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

test('the keys 1 to 7 open the screens, Enter goes to the chat and Escape comes back', async ({ page, isMobile }) => {
  test.skip(isMobile, 'a phone has no keys');
  const bad = guard(page);
  await newHero(page);
  const tabs = page.locator('nav.rail .rg').first().locator('button'), n = Math.min(await tabs.count(), 7);
  expect(n).toBeGreaterThan(3);
  for (const i of [2, n - 1, 0, 1]) {
    await page.keyboard.press(String(i + 1));
    await expect(tabs.nth(i)).toHaveAttribute('aria-current', 'page');
  }
  await page.keyboard.press('Enter');
  const box = page.locator('aside input').last();
  await expect(box).toBeFocused();
  await page.keyboard.type('3');                                       // in the chat a number is a word
  await expect(box).toHaveValue('3');
  await expect(tabs.nth(1)).toHaveAttribute('aria-current', 'page');
  await page.keyboard.press('Escape');
  await expect(box).not.toBeFocused();
  await page.keyboard.press('3');
  await expect(tabs.nth(2)).toHaveAttribute('aria-current', 'page');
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

test('whoever comes back sees the bar and the menu at once, as a picture until the game stands', async ({ page, isMobile }) => {
  const bad = guard(page), name = await newHero(page);
  let open = () => {};
  const until = new Promise((go) => { open = go; });
  await page.route(/\/assets\/(map|state)-[\w-]+\.js$/, async (r) => { await until; await r.continue(); });   // a slow line: the game is not here yet
  await page.reload({ waitUntil: 'commit' });
  const hull = page.locator('#hull');
  await expect(hull.locator(isMobile ? 'nav.tabbar' : 'nav.rail')).toBeVisible();
  await expect(hull.getByText(name).first()).toBeVisible();
  expect(await hull.evaluate((el) => el.inert && el.getAttribute('aria-hidden') === 'true')).toBe(true);
  open();
  await expect(page.locator('#app').getByText(name).first()).toBeVisible();
  await expect(hull).toHaveCount(0);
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

test('words that come after the game has begun: the bar and the menu say themselves anew, without a new page', async ({ page, isMobile }) => {
  test.skip(isMobile, 'the same code as on a PC');
  test.skip(!(await arrange(`select 1 from public.languages where code = 'ua' and published`)).length, 'this backend has no Ukrainian');
  const bad = guard(page);
  await newHero(page);
  await page.evaluate(() => { localStorage.setItem('tv-lang', 'ua'); });
  let open = () => {};
  const until = new Promise((go) => { open = go; });
  await page.route(/\/rpc\/(tr_news|tr_dict)|\/shelf(\.json|\/)/, async (r) => { await until; await r.continue(); });
  await page.reload({ waitUntil: 'commit' });
  const menu = page.locator('#app nav.rail .rg').first();
  await expect(menu).toContainText('Quests', { timeout: 40_000 });     // ten seconds in which no word came: the game begins in English
  await page.evaluate(() => { window.stillHere = true; });
  open();
  await expect(menu).toContainText('Завдання', { timeout: 40_000 });
  await expect(page.locator('#app header')).toContainText('Рів.');
  expect(await page.evaluate(() => window.stillHere)).toBe(true);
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
  const [a, b] = [await player(browser), await player(browser)];
  test.skip(!(await liveLine(b.page, b.sockets)), 'This backend has no Realtime server that tells news, so no line can arrive at once. `npm run db:local` starts one.');
  const line = `hello ${uniq()}`;
  await a.page.locator('aside input[type=text], aside input:not([type])').last().fill(line);
  await a.page.getByRole('button', { name: 'Send' }).click();
  await expect(b.page.locator('aside').getByText(line)).toBeVisible({ timeout: 10_000 });
  // A piece goes the same way: its name at once, its card when somebody taps it.
  await arrange(`insert into public.inventory (character_id, item_id) select id, 'shop_mask_1' from public.characters where name = $1`, [a.name]);
  await a.page.reload();
  await a.page.locator('nav.rail button', { hasText: 'Hero' }).first().click();
  await a.page.locator('main button[aria-label$="Fox Mask"]').filter({ visible: true }).first().click();
  await a.page.getByRole('button', { name: 'Show it in the chat' }).click();
  await a.page.waitForTimeout(2000);   // the chat takes a line every two seconds
  await a.page.getByRole('button', { name: 'Send' }).click();
  await b.page.locator('aside li').filter({ hasText: a.name }).getByRole('button', { name: 'Fox Mask' }).click({ timeout: 10_000 });
  await expect(b.page.getByRole('dialog', { name: `Shown by ${a.name}` }).getByText('Fox Mask').first()).toBeVisible();
  expect([...a.bad, ...b.bad]).toEqual([]);
});

/** Goes to the screen with this name: the menu at the side, or the bar at the bottom of a phone. */
const goTo = (page, name) => page.locator('nav.rail button, nav.tabbar button').filter({ hasText: name, visible: true }).first().click();

test('a hero makes a sword in the workshop and wears it', async ({ page, isMobile }) => {
  const bad = guard(page), name = await newHero(page);
  await arrange(`update public.characters set location = 'hearthmoor', gold = 500 where name = $1`, [name]);
  await arrange(`update public.characters set city_spot = 'hm_workshop_melee' where name = $1`, [name]);
  await arrange(`insert into public.character_resources (character_id, resource_id, qty) select id, r, 9 from public.characters, unnest(array['ingot_1', 'plank_1']) r where name = $1`, [name]);
  await page.reload();
  if (isMobile) await page.getByRole('button', { name: 'Weapons' }).click();
  await expect(page.getByText('Copper Sword').first()).toBeVisible();
  // a building has most of the window on a PC, and what it offers begins in its upper half
  if (!isMobile) {
    expect((await page.locator('.umap .side').boundingBox()).width).toBeGreaterThan(600);
    expect((await page.locator('.area-panel .pb').boundingBox()).y).toBeLessThan(330);
  }
  await page.getByRole('button', { name: /^(Craft|Attempt)(?! max)/ }).first().click();
  const work = page.getByText('Making Copper Sword');
  await expect(work.first()).toBeVisible();
  await expect(work).toHaveCount(0, { timeout: 45_000 }); // it takes twenty seconds
  if (isMobile) await page.keyboard.press('Escape'); // the workshop is a sheet over the city there
  await goTo(page, 'Hero');
  const view = (name) => (isMobile ? page.getByRole('tab', { name }).click() : null);   // on a phone the bag is a view of its own
  await view(/^Bag/);
  await page.locator('main button[aria-label$="Copper Sword"]').filter({ visible: true }).first().click();
  await page.getByRole('button', { name: 'Main hand', exact: true }).click();
  await view(/^Gear/);
  await expect(page.locator('main button[aria-label^="Main hand"][aria-label$="Copper Sword"]').filter({ visible: true })).toBeVisible();
  const [worn] = await arrange(`select i.equip_slot from public.inventory i join public.characters c on c.id = i.character_id where c.name = $1 and i.item_id = 'shop_slash1_1'`, [name]);
  expect(worn.equip_slot).toBe('hand1');
  expect(bad).toEqual([]);
});

test('a hero shows a mask in the chat, and the line opens its card', async ({ page, isMobile }) => {   // (a mask: other journeys look for a sword on the page)
  const bad = guard(page), name = await newHero(page);
  await arrange(`insert into public.inventory (character_id, item_id) select id, 'shop_mask_1' from public.characters where name = $1`, [name]);
  await page.reload();
  await goTo(page, 'Hero');
  if (isMobile) await page.getByRole('tab', { name: /^Bag/ }).click();   // on a phone the bag is a view of its own
  await page.locator('main button[aria-label$="Fox Mask"]').filter({ visible: true }).first().click();
  await page.getByRole('button', { name: 'Show it in the chat' }).click();
  const chat = page.locator('aside').filter({ has: page.getByRole('button', { name: 'Send' }) });
  await expect(chat.locator('.waits')).toContainText('Fox Mask');
  await chat.locator('input').last().fill(`look, ${name}`);
  await chat.getByRole('button', { name: 'Send' }).click();
  await expect(chat.locator('.waits')).toHaveCount(0);
  // Without the live line the chat hears of a new line only when it is loaded.
  await page.waitForTimeout(1500);
  await page.reload();
  if (isMobile) { await goTo(page, 'More'); await page.locator('.more .tile', { hasText: 'Chat' }).click(); }
  // The card is the picture of that moment: the mask itself may be gone.
  await arrange(`delete from public.inventory i using public.characters c where c.id = i.character_id and c.name = $1 and i.item_id = 'shop_mask_1'`, [name]);
  await chat.locator('li').filter({ hasText: `look, ${name}` }).last().getByRole('button', { name: 'Fox Mask' }).click();
  const card = page.getByRole('dialog', { name: `Shown by ${name}` });
  await expect(card.getByText('Fox Mask').first()).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(card).toHaveCount(0);
  expect(bad).toEqual([]);
});

test('two heroes trade a sword for gold, one on a PC and one on a phone', async ({ browser, isMobile }) => {
  test.skip(isMobile, 'one of the two is on a phone anyway');
  const [a, b] = [await player(browser), await player(browser, devices['Pixel 7'])];
  await arrange(`insert into public.inventory (character_id, item_id) select id, 'shop_slash1_1' from public.characters where name = $1`, [a.name]);
  await arrange(`update public.characters set gold = 300 where name = $1`, [b.name]);
  await Promise.all([a.page.reload(), b.page.reload()]);
  await a.page.getByRole('tab', { name: /Here now/ }).click();
  await a.page.locator('.heroes li button.row', { hasText: b.name }).click();
  await a.page.getByRole('button', { name: /Trade/ }).click();
  await b.page.getByRole('button', { name: 'Open trade' }).click(NEWS);
  const [pc, phone] = [a.page.getByRole('dialog', { name: 'Trade' }), b.page.getByRole('dialog', { name: 'Trade' })];
  await expect(pc.getByRole('heading', { name: 'You give' })).toBeVisible(NEWS);

  await pc.locator('button.cell[title*="Copper Sword"]').click();
  await pc.getByRole('button', { name: 'Update offer' }).click();
  await expect(phone.getByText('Copper Sword').first()).toBeVisible(NEWS);
  await phone.getByLabel('Gold').fill('120');
  await phone.getByRole('button', { name: 'Update offer' }).click();
  await expect(pc.locator('.goldc')).toHaveText('120', NEWS);
  await pc.getByRole('button', { name: /^Accept/ }).click();
  await phone.getByRole('button', { name: 'Accept and trade' }).click(NEWS);

  await expect(phone).toHaveCount(0);
  await expect(pc).toHaveCount(0, NEWS);
  const has = async (h) => (await arrange(`select gold::int, (select count(*)::int from public.inventory i where i.character_id = c.id and i.item_id = 'shop_slash1_1') swords from public.characters c where name = $1`, [h.name]))[0];
  expect([await has(a), await has(b)]).toEqual([{ gold: 130, swords: 0 }, { gold: 180, swords: 1 }]); // a new hero has 10 gold
  expect([...a.bad, ...b.bad]).toEqual([]);
  await a.close();
  await b.close();
});

test('two heroes fight a monster together, one on a PC and one on a phone', async ({ browser, isMobile }) => {
  test.skip(isMobile, 'one of the two is on a phone anyway');
  const [a, b] = [await player(browser), await player(browser, devices['Pixel 7'])];
  await a.page.getByRole('tab', { name: /Here now/ }).click();
  await a.page.locator('.heroes li button.row', { hasText: b.name }).click();
  await a.page.getByRole('button', { name: /Invite to party/ }).click();
  await b.page.getByRole('button', { name: 'Join', exact: true }).first().click(NEWS);
  await a.page.getByRole('tab', { name: /Monsters/ }).click();
  await a.page.getByRole('button', { name: /Fight together: 2/ }).first().click(NEWS);   // the button says how many stand together
  const windows = [a, b].map((p) => p.page.locator('.fight-window'));
  for (const w of windows) await expect(w.getByText('Your party of 2 faces')).toBeVisible(NEWS);
  // Both attack whenever it is their move, until the fight is over for both.
  const over = async (w) => (await w.locator('.actions button.primary.big').count()) === 0;
  await expect(async () => {
    for (const w of windows) await w.locator('.actions button.primary.big').click({ timeout: 700 }).catch(() => {});
    expect(await Promise.all(windows.map(over))).toEqual([true, true]);
  }).toPass({ timeout: 80_000, intervals: [200] });
  for (const w of windows) expect(await w.innerText()).not.toMatch(/undefined|NaN|\[object/);
  const rows = await arrange(`select name, xp, action from public.characters where name = any($1)`, [[a.name, b.name]]);
  for (const h of rows) expect(Number(h.xp), `${h.name} learned something`).toBeGreaterThan(0);
  // This test strikes at every chance. A blow in the first two seconds of a turn, or while the other one ends the fight, is refused: as it should be.
  expect([...a.bad, ...b.bad].filter((x) => !/e_turn_too_soon|e_are_not_in_fight|console: .*status of 400/.test(x))).toEqual([]);
  await a.close();
  await b.close();
});

test('the night the rivers came back: a new hero never knew it otherwise, an old one sees it once, and the guide shows it again', async ({ page, isMobile }) => {
  const bad = guard(page), name = await newHero(page), night = page.getByRole('dialog', { name: 'The Night the Rivers Came Back' });
  await expect(night).toHaveCount(0);
  // The same hero as somebody who knew the old world, on a device that has not shown it yet.
  await arrange('update public.characters set level = 5, kills = 20 where name = $1', [name]);
  await page.evaluate(() => { for (const k of Object.keys(localStorage)) if (k.startsWith('tv-rivers-')) localStorage.removeItem(k); });
  await page.reload();
  // Where the browser lets no page sound before a touch, the story waits for one.
  const begin = night.getByRole('button', { name: 'Begin', exact: true });
  await expect(async () => {
    if (await begin.isVisible()) await begin.click({ timeout: 500 }).catch(() => {});
    await expect(night.locator('.words')).toBeVisible({ timeout: 500 });
  }).toPass();
  await expect(night.getByRole('button', { name: 'Sound' })).toHaveAttribute('aria-pressed', 'true');
  await expect(night.locator('.words')).toContainText('Forty years ago');
  await expect(night.getByRole('button', { name: 'Next' })).toBeEnabled();
  for (let i = 0; i < 7; i++) await night.getByRole('button', { name: 'Next' }).click();
  await expect(night.locator('h2')).toHaveText('The Night the Rivers Came Back');
  await expect(night.getByRole('region')).toContainText('at 3:00 at night');
  await night.locator('button.primary').click();
  await expect(night).toHaveCount(0);
  await page.reload();
  await expect(page.locator(isMobile ? 'nav.tabbar' : 'nav.rail')).toBeVisible();
  await page.waitForTimeout(1500);
  await expect(night).toHaveCount(0);
  expect(bad).toEqual([]);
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
