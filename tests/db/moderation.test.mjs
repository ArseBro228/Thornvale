// v0.20.1: chat moderation (warn, mute, ban, reports, word filter, slow mode) and realtime topics.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function admin(name) {
  const p = await Player.create(name);
  await sql('insert into public.admins (user_id) values ($1)', [p.userId]);
  return p;
}
const lastLine = async () => (await sql('select * from public.chat_messages order by id desc limit 1'))[0];

test('players cannot use moderation tools', async () => {
  const p = await Player.create('Nosy');
  const q = await Player.create('Target');
  await assert.rejects(p.call('admin_mod_sanction', { p_char: q.heroId, p_kind: 'mute', p_minutes: 10, p_reason: 'x' }), /Admins only/);
  await assert.rejects(p.call('admin_mod_overview'), /Admins only/);
  await assert.rejects(p.call('admin_mod_reports', { p_status: 'open' }), /Admins only/);
});

test('a mute stops Global, Guild and Party chat until lifted; the player sees the notice once', async () => {
  const a = await admin('Modder');
  const p = await Player.create('Loudmouth');
  await p.call('send_chat', { p_body: 'hello' });
  const sid = await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'mute', p_minutes: 60, p_reason: 'spam' });
  await sql(`update public.characters set last_chat_at = null where id = $1`, [p.heroId]);
  await assert.rejects(p.call('send_chat', { p_body: 'again' }), /muted for 60 more min. Reason: spam/);
  await assert.rejects(p.call('party_say', { p_body: 'x' }), /not in a party|muted/);
  const st = await p.call('my_chat_status');
  assert.ok(st.muted_until);
  assert.equal(st.mute_reason, 'spam');
  assert.equal(st.notices.length, 1);
  await p.call('chat_notices_seen');
  assert.equal((await p.call('my_chat_status')).notices.length, 0);
  // Lifting it lets them talk again.
  await a.call('admin_mod_lift', { p_id: sid });
  await p.call('send_chat', { p_body: 'sorry' });
  assert.equal((await lastLine()).body, 'sorry');
  // Admins are not muted or banned.
  await assert.rejects(a.call('admin_mod_sanction', { p_char: a.heroId, p_kind: 'ban', p_minutes: 0, p_reason: 'x' }), /Admins can't/);
});

test('a ban keeps the hero out of the game with the reason; it ends on time or when lifted', async () => {
  const a = await admin('Banhammer');
  const p = await Player.create('Cheater');
  const sid = await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'ban', p_minutes: 0, p_reason: 'botting' });
  await assert.rejects(p.call('sync'), /banned for good. Reason: botting/);
  await assert.rejects(p.call('send_chat', { p_body: 'hi' }), /Create a hero/);
  await assert.rejects(p.call('create_character', { p_name: 'Cheater2', p_class: null }), /already have a hero/);
  await a.call('admin_mod_lift', { p_id: sid });
  assert.ok(await p.call('sync'));
  await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'ban', p_minutes: 30, p_reason: 'cool off' });
  await assert.rejects(p.call('sync'), /banned until .* Reason: cool off/);
  await sql(`update public.chat_sanctions set until = now() - interval '1 minute' where character_id = $1 and kind = 'ban'`, [p.heroId]);
  await sql(`update public.characters set banned_until = now() - interval '1 minute' where id = $1`, [p.heroId]);
  assert.ok(await p.call('sync'));
  // Warnings need a reason and show up as a notice.
  await assert.rejects(a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'warn', p_minutes: null, p_reason: ' ' }), /Write a reason/);
  await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'warn', p_minutes: null, p_reason: 'be nice' });
  assert.deepEqual((await p.call('my_chat_status')).notices.map((n) => n.reason), ['be nice']);
  const h = await a.call('admin_mod_hero', { p_char: p.heroId });
  assert.equal(h.sanctions.length, 3);
});

test('reports copy the line, reach the admin queue and admin chat, and can be closed', async () => {
  const a = await admin('Sheriff');
  const p = await Player.create('Rude');
  const r = await Player.create('Witness');
  await p.call('send_chat', { p_body: 'you all stink' });
  const line = await lastLine();
  await assert.rejects(p.call('report_chat', { p_channel: 'global', p_id: line.id, p_reason: 'insult' }), /report yourself/);
  await assert.rejects(r.call('report_chat', { p_channel: 'global', p_id: line.id, p_reason: '' }), /Say why/);
  await r.call('report_chat', { p_channel: 'global', p_id: line.id, p_reason: 'insult' });
  await assert.rejects(r.call('report_chat', { p_channel: 'global', p_id: line.id, p_reason: 'insult' }), /already reported/);
  const ov = await a.call('admin_mod_overview');
  assert.equal(ov.open_reports, 1);
  const reps = await a.call('admin_mod_reports', { p_status: 'open' });
  assert.equal(reps[0].body, 'you all stink');
  assert.equal(reps[0].reporter, 'Witness');
  const note = (await sql(`select body from public.admin_chat where kind = 'system' order by id desc limit 1`))[0];
  assert.match(note.body, /Witness reported Rude/);
  // Deleting the line keeps the report.
  await a.call('admin_mod_delete', { p_channel: 'global', p_id: line.id });
  assert.equal((await sql('select count(*)::int n from public.chat_messages where id = $1', [line.id]))[0].n, 0);
  await a.call('admin_mod_report_close', { p_id: reps[0].id, p_status: 'done' });
  assert.equal((await a.call('admin_mod_reports', { p_status: 'open' })).length, 0);
  assert.equal((await a.call('admin_mod_reports', { p_status: 'all' }))[0].handled_by, 'Sheriff');
  // Guild lines can only be reported by members of that guild.
  await assert.rejects(r.call('report_chat', { p_channel: 'guild', p_id: 1, p_reason: 'x' }), /gone/);
});

test('mute with purge deletes recent lines; the word filter masks words; slow mode and level gate Global', async () => {
  const a = await admin('Janitor');
  const p = await Player.create('Spammer');
  await p.call('send_chat', { p_body: 'buy gold' });
  await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'mute', p_minutes: 5, p_reason: '', p_purge: true });
  assert.equal((await sql('select count(*)::int n from public.chat_messages where character_id = $1', [p.heroId]))[0].n, 0);

  const q = await Player.create('Potty');
  await a.call('admin_mod_filter', { p_word: 'Darn', p_on: true });
  await q.call('send_chat', { p_body: 'darn it, DARN. darnation' });
  assert.equal((await lastLine()).body, '**** it, ****. darnation');
  await a.call('admin_mod_filter', { p_word: 'darn', p_on: false });

  await a.call('admin_mod_config', { p_cooldown: 30, p_min_level: 3 });
  await sql(`update public.characters set last_chat_at = null where id = $1`, [q.heroId]);
  await assert.rejects(q.call('send_chat', { p_body: 'hi' }), /opens at level 3/);
  await sql(`update public.characters set level = 5 where id = $1`, [q.heroId]);
  await q.call('send_chat', { p_body: 'hi' });
  await sql(`update public.characters set last_chat_at = now() - interval '10 seconds' where id = $1`, [q.heroId]);
  await assert.rejects(q.call('send_chat', { p_body: 'hi' }), /Slow mode: wait/);
  // Admins skip slow mode and the level gate.
  await a.call('send_chat', { p_body: 'rules apply' });
});

test('realtime topics: who may listen', async () => {
  const a = await admin('Listener');
  const p = await Player.create('Plain');
  const other = await Player.create('Other');
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:world' }), true);
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:admin' }), false);
  assert.equal(await a.call('rt_can_listen', { p_topic: 'tv:admin' }), true);
  assert.equal(await p.call('rt_can_listen', { p_topic: `tv:me:${p.heroId}` }), true);
  assert.equal(await p.call('rt_can_listen', { p_topic: `tv:me:${other.heroId}` }), false);
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:guild:00000000-0000-0000-0000-000000000000' }), false);
  assert.equal(await p.call('rt_can_listen', { p_topic: 'tv:party:1' }), false);
  assert.equal(await p.call('rt_can_listen', { p_topic: 'something' }), false);
});
