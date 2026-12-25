// v0.41.1 (0318): the private line between a player and the administration.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => Object.values((await sql(q, a))[0] ?? {})[0];
const code = (k) => (e) => { assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; };
async function admin(name) {
  const p = await Player.create(name);
  await sql('insert into public.admins (user_id) values ($1)', [p.userId]);
  return p;
}
const say = (p, body) => p.call('support_say', { p_body: body });
const answer = (a, p, body) => a.call('admin_support_say', { p_char: p.heroId, p_body: body });
const texts = (l) => l.messages.map((m) => `${m.admin ? 'A' : 'P'}:${m.body}`);
/** Makes everything said so far older, so that the limit for a minute is out of the way. */
const later = () => sql(`update public.support_messages set created_at = created_at - interval '2 minutes'`);

test('a question and its answer; the player sees no name, admins do', async () => {
  const a = await admin('Helper'), p = await Player.create('Asker');
  assert.deepEqual(await p.call('support_state'), { messages: [], new: 0, closed: false, more: false });
  assert.equal(await a.call('admin_support_waiting'), 0);
  await say(p, '  My horse is gone \n');
  assert.equal(await a.call('admin_support_waiting'), 1);
  const list = await a.call('admin_support_list', {});
  assert.deepEqual([list.waiting, list.lines.length, list.lines[0].name, list.lines[0].body, list.lines[0].by, 'rank' in list.lines[0]], [1, 1, 'Asker', 'My horse is gone', null, false]);
  assert.equal((await p.call('pulse')).support, 0);
  await answer(a, p, 'Look in the stables');
  assert.equal((await p.call('pulse')).support, 1);
  const s = await p.call('support_state');
  assert.deepEqual(texts(s), ['P:My horse is gone', 'A:Look in the stables']);
  assert.equal(s.new, 1);
  assert.ok(!JSON.stringify(s).includes('Helper'), 'who answered is for admins');
  assert.equal(await a.call('admin_support_waiting'), 0);
  const l = await a.call('admin_support_line', { p_char: p.heroId });
  assert.deepEqual(l.messages.map((m) => m.by), [null, 'Helper']);
  assert.equal(l.seen, 0);
  await p.call('support_seen', { p_id: s.messages[1].id + 1000 });   // never further than what is there
  assert.equal((await p.call('support_state')).new, 0);
  assert.equal((await a.call('admin_support_line', { p_char: p.heroId })).seen, s.messages[1].id);
  await answer(a, p, 'Found it?');
  assert.equal((await p.call('support_state')).new, 1);
});

test('nobody reads the line of another player, and players have no way to the tools of admins', async () => {
  const a = await admin('Helper'), p = await Player.create('Asker'), q = await Player.create('Nosy');
  await say(p, 'secret');
  await answer(a, p, 'also secret');
  assert.deepEqual((await q.call('support_state')).messages, []);
  for (const [f, args] of [['admin_support_waiting', {}], ['admin_support_list', {}], ['admin_support_line', { p_char: p.heroId }], ['admin_support_say', { p_char: p.heroId, p_body: 'x' }], ['admin_support_close', { p_char: p.heroId }]])
    await assert.rejects(q.call(f, args), /Admins only/, f);
  for (const r of ['anon', 'authenticated']) {
    for (const t of ['support_lines', 'support_messages']) assert.equal(await one(`select has_table_privilege($1, 'public.' || $2, 'select, insert, update, delete')`, [r, t]), false, `${r} ${t}`);
    for (const f of ['support_hero()', 'support_new(uuid)']) assert.equal(await one(`select has_function_privilege($1, 'public.' || $2, 'execute')`, [r, f]), false, `${r} ${f}`);
  }
  assert.equal(await one(`select has_function_privilege('anon', 'public.support_say(text)', 'execute')`), false);
  const none = await Player.create();
  await assert.rejects(none.call('support_say', { p_body: 'hi' }), code('e_no_hero'));
});

test('a muted and a banned hero can write and read', async () => {
  const a = await admin('Helper'), p = await Player.create('Loud');
  for (const kind of ['mute', 'ban']) await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: kind, p_minutes: 60, p_reason: 'spam' });
  await assert.rejects(p.call('sync'), code('e_banned_until'));
  await say(p, 'Why?');
  await answer(a, p, 'Because of the spam');
  assert.deepEqual(texts(await p.call('support_state')), ['P:Why?', 'A:Because of the spam']);
  assert.deepEqual([(await a.call('admin_support_list', { p_filter: 'all' })).lines[0]].map((r) => [r.banned, r.muted]), [[true, true]]);
});

test('empty, too long, too fast, too many without an answer', async () => {
  const a = await admin('Helper'), p = await Player.create('Eager');
  await assert.rejects(say(p, ' \n '), code('e_support_empty'));
  await assert.rejects(say(p, 'x'.repeat(1001)), code('e_support_long'));
  await say(p, 'x'.repeat(1000));
  for (let i = 0; i < 5; i++) await say(p, `more ${i}`);
  await assert.rejects(say(p, 'too fast'), code('e_support_fast'));
  await later();
  for (let i = 0; i < 14; i++) { await say(p, `again ${i}`); if (i % 5 === 4) await later(); }
  await later();
  await assert.rejects(say(p, 'the 21st'), code('e_support_wait'));
  await answer(a, p, 'I am here');
  await say(p, 'good');
  await assert.rejects(answer(a, p, ''), code('e_support_empty'));
  await assert.rejects(answer(a, p, 'x'.repeat(2001)), code('e_support_long'));
});

test('closed, opened again by the next word, and the lists of the admins', async () => {
  const a = await admin('Helper'), p = await Player.create('First'), q = await Player.create('Second'), r = await Player.create('Quiet');
  await say(p, 'one'); await say(q, 'two');
  await sql(`update public.support_lines set last_at = now() - interval '1 hour' where character_id = $1`, [p.heroId]);
  const names = async (f, s = '') => (await a.call('admin_support_list', { p_filter: f, p_query: s })).lines.map((l) => l.name);
  assert.deepEqual(await names('waiting'), ['First', 'Second'], 'the longest wait first');
  assert.deepEqual(await names('all'), ['Second', 'First'], 'the newest first');
  await a.call('admin_support_close', { p_char: p.heroId, p_closed: true });
  assert.deepEqual([await names('waiting'), await names('open'), await names('closed')], [['Second'], ['Second'], ['First']]);
  assert.equal((await p.call('support_state')).closed, true);
  assert.equal((await a.call('admin_support_line', { p_char: p.heroId })).closed_by, 'Helper');
  await a.call('admin_support_close', { p_char: p.heroId, p_closed: false });
  assert.deepEqual(await names('waiting'), ['First', 'Second'], 'opened again, the question still waits');
  await a.call('admin_support_close', { p_char: p.heroId, p_closed: true });
  await say(p, 'and another thing');
  assert.equal((await names('waiting')).length, 2);
  assert.deepEqual(await names('all', 'fir'), ['First']);
  assert.deepEqual(await names('all', '%'), []);
  // An admin may begin.
  assert.deepEqual((await a.call('admin_support_line', { p_char: r.heroId })).messages, []);
  await answer(a, r, 'Hello, is all well?');
  assert.equal((await r.call('support_state')).new, 1);
});

test('a long line comes in pages', async () => {
  const a = await admin('Helper'), p = await Player.create('Talker');
  await say(p, 'm0');
  await sql(`insert into public.support_messages (character_id, body) select $1, 'm' || i from generate_series(1, 119) i order by i`, [p.heroId]);
  const seen = [];
  for (let before = null, more = true; more;) {
    const s = await p.call('support_state', before ? { p_before: before } : {});
    seen.unshift(...s.messages.map((m) => m.body));
    before = s.messages[0].id;
    more = s.more;
  }
  assert.deepEqual(seen, Array.from({ length: 120 }, (_, i) => `m${i}`));
  const l = await a.call('admin_support_line', { p_char: p.heroId });
  assert.deepEqual([l.messages.length, l.messages[49].body, l.more], [50, 'm119', true]);
});

test('what a player takes along, what goes with time and with a hero who leaves', async () => {
  const a = await admin('Helper'), p = await Player.create('Leaver'), q = await Player.create('Stayer');
  for (const x of [p, q]) { await say(x, 'a question'); await answer(a, x, 'an answer'); }
  const o = await p.call('export_my_data');
  assert.deepEqual(o.support.map((m) => [m.from, m.text]), [['you', 'a question'], ['administration', 'an answer']]);
  assert.ok(!JSON.stringify(o).includes('Helper'));
  await p.call('delete_my_account', { p_name: 'Leaver' });
  assert.equal(Number(await one('select count(*) from public.support_messages')), 2);
  // An admin who is none any more leaves the answers, without the name.
  await a.call('admin_support_close', { p_char: q.heroId });
  await sql('delete from public.admins where user_id = $1', [a.userId]);
  await a.call('delete_my_account', { p_name: 'Helper' });
  assert.deepEqual((await sql('select l.closed_by, m.admin_name from public.support_lines l join public.support_messages m using (character_id) order by m.id')).map((r) => [r.closed_by, r.admin_name]),
    [['a hero who left', null], ['a hero who left', 'a hero who left']]);
  // Half a year after the last word; whoever still waits for an answer keeps the line.
  const r = await Player.create('Waiter');
  await say(r, 'hello?');
  await sql(`update public.support_lines set last_at = now() - interval '179 days'`);
  await sql('select public.retention_sweep()');
  assert.equal(Number(await one('select count(*) from public.support_lines')), 2);
  await sql(`update public.support_lines set last_at = now() - interval '181 days'`);
  await sql('select public.retention_sweep()');
  assert.deepEqual((await sql('select character_id from public.support_lines')).map((x) => x.character_id), [r.heroId]);
});

test('nudges: the admins for a question, the player for an answer', async () => {
  // The test database has no Realtime: a stand-in writes down what would be sent.
  await sql(`create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void language plpgsql security definer as $$
    begin insert into sent values (p_topic, p_event, p_payload); end $$`);
  await sql('create temp table sent (topic text, event text, d jsonb) on commit drop');
  await sql('grant all on sent to public');
  const a = await admin('Helper'), p = await Player.create('Asker');
  await sql('delete from sent');
  await say(p, 'one'); await say(p, 'two'); await answer(a, p, 'yes'); await say(p, 'three');
  const got = (await sql(`select topic, event, d from sent where event = 'support' or d ->> 'k' = 'support'`)).map((r) => [r.topic, r.d.fresh ?? r.d.k]);
  assert.deepEqual(got, [['tv:admin', true], ['tv:admin', false], [`tv:me:${p.heroId}`, 'support'], ['tv:admin', false], ['tv:admin', true]]);
  assert.ok(!JSON.stringify(await sql('select d from sent')).includes('three'), 'the words themselves are not sent about');
});
