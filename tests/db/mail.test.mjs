// v0.19.8: mail (letters and parcels).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const arrive = (id) => sql(`update public.mail set arrives_at = now() - interval '1 second' where id = $1`, [id]);
async function setup() {
  const a = await Player.create('Postwen');
  const b = await Player.create('Parcelle');
  await sql(`update public.characters set gold = 1000 where id = any($1)`, [[a.heroId, b.heroId]]);
  await a.moveTo('hearthmoor');
  await b.moveTo('hearthmoor');
  return { a, b };
}

test('letters cost 5 gold, arrive after a minute and can be read anywhere', async () => {
  const { a, b } = await setup();
  const r = await a.call('mail_send', { p_to: 'parcelle', p_subject: 'Hello', p_body: 'Meet me at the gate.' });
  assert.equal(r.fee, 5);
  assert.equal(r.parcel, false);
  assert.equal((await a.hero()).gold, 995);
  assert.equal((await b.call('mail_state')).inbox.length, 0);
  await arrive(r.id);
  const zone = (await sql(`select id from public.zones where not city order by sort limit 1`))[0].id;
  await b.moveTo(zone);
  assert.equal(await b.call('mail_count'), 1);
  const s = await b.call('mail_state');
  assert.equal(s.here, null);
  assert.equal(s.inbox[0].subject, 'Hello');
  assert.equal(s.inbox[0].from, 'Postwen');
  await b.call('mail_read', { p_id: r.id });
  assert.equal(await b.call('mail_count'), 0);
  await b.call('mail_delete', { p_id: r.id });
  assert.equal((await b.call('mail_state')).inbox.length, 0);
});

test('mail only goes out from a post, and not to blocked heroes', async () => {
  const { a, b } = await setup();
  const zone = (await sql(`select id from public.zones where not city order by sort limit 1`))[0].id;
  await a.moveTo(zone);
  await assert.rejects(a.call('mail_send', { p_to: 'Parcelle', p_subject: 'x', p_body: 'y' }), /only send mail from a post/);
  await a.moveTo('hearthmoor');
  await b.call('block_hero', { p_name: 'Postwen' });
  await assert.rejects(a.call('mail_send', { p_to: 'Parcelle', p_subject: 'x', p_body: 'y' }), /blocked/);
  await assert.rejects(a.call('mail_send', { p_to: 'Nobody Here', p_subject: 'x', p_body: 'y' }), /No hero is called/);
});

test('parcels carry items, materials and gold, and are collected at the chosen post', async () => {
  const { a, b } = await setup();
  const tpl = (await sql(`select id from public.item_templates order by id limit 1`))[0].id;
  const [{ id: itemId }] = await sql(`insert into public.inventory (character_id, item_id, upgrade) values ($1, $2, 3) returning id`, [a.heroId, tpl]);
  const res = (await sql(`select id from public.resources order by id limit 1`))[0].id;
  await sql(`insert into public.character_resources values ($1, $2, 7)`, [a.heroId, res]);
  const r = await a.call('mail_send', {
    p_to: 'Parcelle', p_subject: 'Gift', p_body: '', p_post: 'hearthmoor',
    p_items: [itemId], p_res: { [res]: 5 }, p_gold: 100,
  });
  assert.equal(r.fee, 10 + 2 * 2);
  assert.equal((await a.hero()).gold, 1000 - 14 - 100);
  assert.equal((await sql(`select count(*)::int n from public.inventory where id = $1`, [itemId]))[0].n, 0);
  assert.equal((await sql(`select qty from public.character_resources where character_id = $1`, [a.heroId]))[0].qty, 2);
  const secs = (new Date(r.arrives_at) - Date.now()) / 1000;
  assert.ok(secs > 250 && secs <= 300, `parcel to the same post takes 5 minutes, got ${secs}`);
  await arrive(r.id);
  const m = (await b.call('mail_state')).inbox[0];
  assert.equal(m.parcel, true);
  assert.equal(m.items.length, 1);
  assert.equal(m.res[0].qty, 5);
  await assert.rejects(b.call('mail_delete', { p_id: r.id }), /Collect or send back/);
  const zone = (await sql(`select id from public.zones where not city order by sort limit 1`))[0].id;
  await b.moveTo(zone);
  await assert.rejects(b.call('mail_collect', { p_id: r.id }), /waits at Hearthmoor/);
  await b.moveTo('hearthmoor');
  const got = await b.call('mail_collect', { p_id: r.id });
  assert.equal(got.collected, true);
  const inv = (await sql(`select character_id, upgrade from public.inventory where id = $1`, [itemId]))[0];
  assert.equal(inv.character_id, b.heroId);
  assert.equal(inv.upgrade, 3);
  assert.equal((await b.hero()).gold, 1100);
  assert.equal((await sql(`select qty from public.character_resources where character_id = $1`, [b.heroId]))[0].qty, 5);
  await assert.rejects(b.call('mail_collect', { p_id: r.id }), /parcel is gone/);
});

test('refused and forgotten parcels go back to the sender', async () => {
  const { a, b } = await setup();
  const r = await a.call('mail_send', { p_to: 'Parcelle', p_subject: '', p_body: '', p_post: 'hearthmoor', p_gold: 50 });
  await arrive(r.id);
  await b.call('mail_return', { p_id: r.id });
  await arrive(r.id);
  let back = (await a.call('mail_state')).inbox[0];
  assert.equal(back.returned, true);
  assert.equal(back.from, 'Parcelle');
  await assert.rejects(a.call('mail_return', { p_id: r.id }), /can't go back/);
  await a.call('mail_collect', { p_id: r.id });
  assert.equal((await a.hero()).gold, 1000 - 10);

  const r2 = await a.call('mail_send', { p_to: 'Parcelle', p_subject: '', p_body: '', p_post: 'hearthmoor', p_gold: 20 });
  await sql(`update public.mail set arrives_at = now() - interval '15 days' where id = $1`, [r2.id]);
  await b.call('mail_state');
  const m = (await sql(`select to_id, returned from public.mail where id = $1`, [r2.id]))[0];
  assert.equal(m.to_id, a.heroId);
  assert.equal(m.returned, true);
});

test('a parcel holds at most 6 stacks and you can send 30 a day', async () => {
  const { a } = await setup();
  const res = (await sql(`select id from public.resources order by id limit 7`)).map((r) => r.id);
  for (const id of res) await sql(`insert into public.character_resources values ($1, $2, 1)`, [a.heroId, id]);
  await assert.rejects(a.call('mail_send', {
    p_to: 'Parcelle', p_subject: '', p_body: '', p_post: 'hearthmoor', p_res: Object.fromEntries(res.map((id) => [id, 1])),
  }), /at most 6 stacks/);
  await sql(`insert into public.mail (from_id, from_name, to_id, arrives_at) select $1, 'Postwen', $1, now() from generate_series(1, 30)`, [a.heroId]);
  await assert.rejects(a.call('mail_send', { p_to: 'Parcelle', p_subject: 'x', p_body: '' }), /at most 30/);
});

// v0.40.7: a post can go, with the settlement it stood in.
test('parcels of a post that is torn down wait in the nearest city of the world', async () => {
  const { a, b } = await setup();
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag) values ('Posthouse', 'PST') returning id`);
  await sql(`insert into public.settlements (region, guild_id, type, name, x, y) select r.id, $1, 'city', 'Letterby', r.x + 0.3, r.y from public.regions r where r.id = 'kl_brackenshade'`, [gid]);
  const [s] = await sql('select id, zone from public.settlements where guild_id = $1', [gid]);   // its place is made by a trigger
  const send = async (over) => { const r = await a.call('mail_send', { p_to: 'Parcelle', p_subject: '', p_body: '', p_gold: 50, ...over }); return r.id; };
  const there = await send({ p_post: s.zone });
  await a.moveTo(s.zone);
  const back = await send({ p_post: 'aurelis' });
  await arrive(back);
  await sql('delete from public.settlements where id = $1', [s.id]);
  const row = async (id) => (await sql('select post, from_post, to_id, returned from public.mail where id = $1', [id]))[0];
  const near = (await row(there)).post;
  assert.ok((await sql('select 1 from public.zones where id = $1 and city and settlement is null', [near])).length, near);
  assert.notEqual(near, 'hearthmoor');
  assert.match((await sql(`select body from public.adventure_log where character_id = $1 and kind = 'trade' order by id desc limit 1`, [b.heroId]))[0].body, /^The post in Letterby is closed\. What waited there for you now waits in /);
  // one is collected there, the other goes back there
  await arrive(there);
  await b.moveTo(near);
  assert.equal((await b.call('mail_state')).inbox.find((m) => m.id === there).post_name, (await b.call('mail_state')).here.name);
  await b.call('mail_collect', { p_id: there });
  await b.call('mail_return', { p_id: back });
  await arrive(back);
  assert.deepEqual(await row(back), { post: near, from_post: 'aurelis', to_id: a.heroId, returned: true });
  await a.moveTo(near);
  await a.call('mail_collect', { p_id: back });
});

test('the inbox shows a hundred, and what can still be collected is always among them', async () => {
  const { b } = await setup();
  const put = (n, more) => sql(`insert into public.mail (from_id, from_name, to_id, subject, res, post, arrives_at, collected_at)
    select null, 'Auction house', $1, 'Order ' || $2::text || g, '{"ore_3": 1}', 'hearthmoor', now() - make_interval(mins => g) - $2::interval, case when $2::text = '0 days' then now() end from generate_series(1, $3::int) g`, [b.heroId, more, n]);
  await put(30, '3 days');      // the older ones still wait
  await put(120, '0 days');     // the newer ones were collected long ago
  const box = async () => (await b.call('mail_state')).inbox;
  const first = await box(), waits = first.filter((m) => !m.collected);
  assert.deepEqual([first.length, waits.length], [100, 30]);
  assert.deepEqual(first.map((m) => m.arrives_at), first.map((m) => m.arrives_at).sort().reverse(), 'the newest on top, as before');
  await b.moveTo('hearthmoor');
  for (const m of waits) await b.call('mail_collect', { p_id: m.id });
  assert.equal(await b.call('mail_count'), Number((await sql(`select count(*) n from public.mail where to_id = $1 and read_at is null and not hidden_to`, [b.heroId]))[0].n));
  assert.ok((await box()).every((m) => m.collected));
  assert.equal(Number((await sql(`select qty from public.character_resources where character_id = $1 and resource_id = 'ore_3'`, [b.heroId]))[0].qty), 30);
});
