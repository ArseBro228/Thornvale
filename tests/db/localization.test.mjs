// v0.19.2: languages and translations managed by admins.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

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
