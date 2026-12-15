// v0.19.2: languages and translations managed by admins.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

async function admin(name) {
  const p = await Player.create(name);
  await sql('insert into public.admins (user_id) values ($1)', [p.userId]);
  return p;
}

test('Russian from the old client is published and served with its words', async () => {
  const p = await Player.create('Reader');
  const langs = await p.call('tr_languages');
  assert.deepEqual(langs.map((l) => [l.code, l.published]), [['ru', true]]);
  const d = await p.call('tr_dict', { p_lang: 'ru' });
  assert.ok(Object.keys(d.ui).length > 1500);
  assert.equal(d.ui['unit:m'], 'мин');
  assert.ok(Object.keys(d.content).length > 100);
  // Cached copy still current: nothing to send.
  assert.deepEqual(await p.call('tr_dict', { p_lang: 'ru', p_rev: d.rev }), { rev: d.rev, same: true });
});

test('players cannot touch translations; tables are closed', async () => {
  const p = await Player.create('Sneaky');
  await assert.rejects(p.call('admin_tr_set', { p_lang: 'ru', p_rows: '[]' }), /Admins only/);
  await assert.rejects(p.call('admin_tr_lang_save', { p_code: 'de', p_name: 'German', p_native: 'Deutsch', p_public: true }), /Admins only/);
  await assert.rejects(p.call('admin_tr_content'), /Admins only/);
  const [{ ok }] = await sql(`select has_table_privilege('authenticated', 'public.translations', 'select') as ok`);
  assert.equal(ok, false);
});

test('an admin adds a hidden language, translates, publishes it', async () => {
  const a = await admin('Linguist');
  const p = await Player.create('Player');
  await assert.rejects(a.call('admin_tr_lang_save', { p_code: 'en', p_name: 'English', p_native: 'English', p_public: true }), /source language/);
  await assert.rejects(a.call('admin_tr_lang_save', { p_code: 'German!', p_name: 'German', p_native: 'Deutsch', p_public: false }), /Language code/);
  await a.call('admin_tr_lang_save', { p_code: 'de', p_name: 'German', p_native: 'Deutsch', p_public: false });

  // Hidden: admins see it, players do not.
  assert.ok((await a.call('tr_languages')).some((l) => l.code === 'de'));
  assert.ok(!(await p.call('tr_languages')).some((l) => l.code === 'de'));
  await assert.rejects(p.call('tr_dict', { p_lang: 'de' }), /Unknown language/);

  const r = await a.call('admin_tr_set', { p_lang: 'de', p_rows: JSON.stringify([
    { s: 'ui', k: 'Settings', t: 'Einstellungen' },
    { s: 'code', k: 'e_admins_only', t: 'Nur für Admins', src: 'Admins only' },
    { s: 'content', k: 'Rusty Sword', t: 'Rostiges Schwert' },
  ]) });
  assert.deepEqual([r.saved, r.removed], [3, 0]);
  // Same text again changes nothing; an empty text removes it.
  const again = await a.call('admin_tr_set', { p_lang: 'de', p_rows: JSON.stringify([{ s: 'ui', k: 'Settings', t: 'Einstellungen' }]) });
  assert.equal(again.saved, 0);
  assert.equal(again.rev, r.rev);
  const del = await a.call('admin_tr_set', { p_lang: 'de', p_rows: JSON.stringify([{ s: 'ui', k: 'Settings', t: '  ' }]) });
  assert.equal(del.removed, 1);
  await assert.rejects(a.call('admin_tr_set', { p_lang: 'de', p_rows: JSON.stringify([{ s: 'nope', k: 'x', t: 'y' }]) }), /Bad translation row/);

  const rows = await a.call('admin_tr_rows', { p_lang: 'de' });
  const code = rows.find((x) => x.s === 'code');
  assert.equal(code.src, 'Admins only');
  assert.equal(code.by, 'Linguist');

  await a.call('admin_tr_lang_save', { p_code: 'de', p_name: 'German', p_native: 'Deutsch', p_public: true });
  const d = await p.call('tr_dict', { p_lang: 'de' });
  assert.equal(d.content['Rusty Sword'], 'Rostiges Schwert');
  assert.deepEqual(d.code.e_admins_only, ['Nur für Admins', 'Admins only']);

  const [{ n }] = await sql(`select count(*)::int n from public.admin_actions where admin_name = 'Linguist' and target_name = 'de'`);
  assert.ok(n >= 4);

  await a.call('admin_tr_lang_delete', { p_code: 'de' });
  const [{ left }] = await sql(`select count(*)::int "left" from public.translations where lang = 'de'`);
  assert.equal(left, 0);
});

test('the content list covers items, skills, monsters and places, each text once', async () => {
  const a = await admin('Lister');
  const list = await a.call('admin_tr_content');
  const cats = new Set(list.map((x) => x[0]));
  for (const c of ['Items', 'Skills', 'Skill tree', 'Monsters', 'Places', 'NPCs & quests']) assert.ok(cats.has(c), c);
  const texts = list.map((x) => x[1]);
  assert.equal(new Set(texts).size, texts.length);
  const [{ name }] = await sql(`select name from public.monsters order by id limit 1`);
  assert.ok(texts.includes(name));
});

test('v0.19.3: summons, sigil fits, tree rules, class roles and announcements are in the content list', async () => {
  const a = await admin('Lister2');
  const texts = new Set((await a.call('admin_tr_content')).map((x) => x[1]));
  for (const q of [
    `select summon as t from public.skills where summon is not null limit 1`,
    `select fits as t from public.sigils where fits is not null limit 1`,
    `select rule as t from public.perks where rule is not null and rule <> '' limit 1`,
    `select role as t from public.class_roles where role is not null limit 1`,
    `select body as t from public.chat_messages where kind = 'system' and character_id is null limit 1`,
  ]) {
    const [r] = await sql(q);
    if (r) assert.ok(texts.has(r.t), `${q}: ${r.t}`);
  }
});

// v0.22.18: the Localization tab reads its lists in pages.
async function contentPages(a, limit) {
  const out = [];
  let after = null, total = null, pages = 0;
  do {
    const p = await a.call('admin_tr_content_page', { p_after: after, p_limit: limit });
    if (after === null) total = p.total; else assert.equal(p.total, undefined);
    assert.ok(p.rows.length <= limit);
    out.push(...p.rows);
    after = p.next;
    pages++;
  } while (after);
  return { out, total, pages };
}

test('v0.22.18: the content list in pages is the whole list, each text once', async () => {
  const a = await admin('Pager');
  await a.call('admin_tr_content_sync');
  const whole = await a.call('admin_tr_content');
  const { out, total, pages } = await contentPages(a, 4000);
  assert.ok(pages > 2, `${pages} pages`);
  assert.equal(total, whole.length);
  assert.equal(out.length, whole.length);
  const key = (x) => x.join('\u0001');
  assert.deepEqual(out.map(key).sort(), whole.map(key).sort());
});

test('v0.22.18: the stored content list follows the game: only changed texts are written', async () => {
  const a = await admin('Syncer');
  await a.call('admin_tr_content_sync');
  assert.equal((await a.call('admin_tr_content_sync')).changed, 0);
  await sql(`insert into public.chat_messages (author, kind, body) values ('System', 'system', 'The lighthouse of Tessel is lit again.')`);
  const [{ id, name }] = await sql(`select id, name from public.monsters order by id limit 1`);
  await sql(`update public.monsters set name = 'Quillback Test Rat' where id = $1`, [id]);
  const s = await a.call('admin_tr_content_sync');
  assert.ok(s.changed >= 2 && s.changed <= 8, `changed ${s.changed}`);
  // Just the changes come back, for the tab to put into the list it already shows.
  assert.ok(s.added.some((x) => x[0] === 'Monsters' && x[1] === 'Quillback Test Rat'));
  assert.ok(s.added.some((x) => x[0] === 'Announcements' && x[1] === 'The lighthouse of Tessel is lit again.'));
  assert.equal(s.added.length + s.removed.length, s.changed);
  assert.equal(s.n, (await a.call('admin_tr_content')).length);
  const texts = new Set((await contentPages(a, 5000)).out.map((x) => x[1]));
  assert.ok(texts.has('The lighthouse of Tessel is lit again.'));
  assert.ok(texts.has('Quillback Test Rat'));
  assert.ok(!texts.has(name) || name === 'Quillback Test Rat' ||
    (await sql(`select 1 from public.tr_content_rows() where txt = $1`, [name])).length === 1);
  assert.equal((await a.call('admin_tr_content_sync')).changed, 0);
});

test('v0.22.18: a language\'s translations in pages are all of them, in key order', async () => {
  const a = await admin('RowPager');
  const whole = await a.call('admin_tr_rows', { p_lang: 'ru' });
  const out = [];
  let after = null, total = null;
  do {
    const p = await a.call('admin_tr_rows_page', { p_lang: 'ru', p_after_s: after?.[0] ?? null, p_after_k: after?.[1] ?? null, p_limit: 1500 });
    if (after === null) total = p.total;
    assert.ok(p.rows.length <= 1500);
    out.push(...p.rows);
    after = p.next;
  } while (after);
  assert.equal(total, whole.length);
  assert.equal(out.length, whole.length);
  const have = new Map(whole.map((r) => [`${r.s}\u0001${r.k}`, r]));
  assert.equal(new Set(out.map((r) => `${r[0]}\u0001${r[1]}`)).size, out.length);
  for (const [s, k, t, src, by] of out) {
    const w = have.get(`${s}\u0001${k}`);
    assert.ok(w, `${s} ${k}`);
    assert.equal(t, w.t);
    assert.equal(by, w.by);
    // The English it was made from is sent only when it is not the key itself.
    assert.equal(src, w.src === k ? null : w.src);
  }
  assert.ok(out.some((r) => r[0] === 'code' && r[3]), 'code rows keep their source');
  assert.deepEqual((await a.call('admin_tr_rows_page', { p_lang: 'xx' })).rows, []);
});

test('v0.22.18: players cannot read the paged lists', async () => {
  const p = await Player.create('Peeker');
  for (const [fn, args] of [['admin_tr_content_page', {}], ['admin_tr_rows_page', { p_lang: 'ru' }], ['admin_tr_content_sync', {}]]) {
    await assert.rejects(() => p.call(fn, args), /Admins only/);
  }
  await assert.rejects(() => p.call('tr_content_sync'), /permission denied/);
  await assert.rejects(() => p.call('tr_content_rows'), /permission denied/);
  await assert.rejects(async () => {
    await p.call('tr_languages');   // leaves the role as authenticated inside call()
    await db.query('savepoint peek');
    try { await db.query('set local role authenticated'); await db.query('select * from public.tr_content_list limit 1'); }
    finally { await db.query('rollback to savepoint peek'); await db.query('set local role postgres'); }
  }, /permission denied/);
});
