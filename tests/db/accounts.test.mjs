// v0.40.0: logging in with a hero's name, the powers of admins and who does not have them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
/** GoTrue's own columns: `npm run test:db` adds them to its database, an older database of your own may lack them. */
const guests = async (t) => {
  const { n } = await one(`select count(*)::int n from pg_attribute where attrelid = 'auth.users'::regclass and attname in ('is_anonymous', 'deleted_at', 'banned_until') and not attisdropped`);
  if (n < 3) t.skip('auth.users of this database is older than the hosted one: use npm run test:db');
  return n === 3;
};
async function account(name, { password = 'a long secret', email = `${name.toLowerCase()}@example.test`, admin = false } = {}) {
  const p = await Player.create(name);
  await sql(`update auth.users set email = $2, encrypted_password = extensions.crypt($3, extensions.gen_salt('bf', 4)) where id = $1`, [p.userId, email, password]);
  if (admin) await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [p.userId]);
  return { p, email, password };
}
/** Before anybody is signed in: role anon, as the login screen calls it. */
async function login(name, password) {
  await db.query('set local role anon');
  await db.query(`select set_config('request.jwt.claim.sub', '', true)`);
  try {
    return (await db.query('select public.login_email($1, $2) r', [name, password])).rows[0].r;
  } finally {
    await db.query('set local role postgres');
  }
}

test('logging in by name gives the email to whoever knows the password, and the same answer to everybody else', async (t) => {
  if (!(await guests(t))) return;
  const { email, password } = await account('Loginone');
  const guest = await Player.create('Loginguest');
  await sql('update auth.users set is_anonymous = true where id = $1', [guest.userId]);
  assert.deepEqual(await login('Loginone', password), { email });
  assert.deepEqual(await login('  loginONE ', password), { email }, 'capitals and spaces do not matter');
  const no = await login('Loginone', 'something else');
  assert.ok(no.error && !no.email);
  for (const [n, p] of [['Nobody here', password], ['Loginguest', password], ['Loginguest', ''], ['', ''], ['Loginone', null], [null, password], ['%', password], ['Loginone', 'x'.repeat(100)]]) {
    assert.deepEqual(await login(n, p), no, `${n}: no hint whether the name exists`);
  }
});

test('five wrong passwords close a name for a quarter of an hour; the right one in time opens a clean page', async (t) => {
  if (!(await guests(t))) return;
  const { email, password } = await account('Logintwo');
  for (let i = 0; i < 4; i++) await login('Logintwo', 'wrong');
  assert.deepEqual(await login('Logintwo', password), { email });
  for (let i = 0; i < 5; i++) await login('Logintwo', 'wrong');
  const shut = await login('Logintwo', password);
  assert.match(shut.error, /Too many/);
  assert.equal(shut.email, undefined);
  await sql(`update public.login_attempts set at = at - interval '16 minutes'`);
  assert.deepEqual(await login('Logintwo', password), { email });
});

test('a banned or deleted account cannot log in by name', async (t) => {
  if (!(await guests(t))) return;
  const { p, email, password } = await account('Loginthree');
  await sql(`update auth.users set banned_until = now() + interval '1 day' where id = $1`, [p.userId]);
  assert.ok((await login('Loginthree', password)).error);
  await sql(`update auth.users set banned_until = now() - interval '1 day' where id = $1`, [p.userId]);
  assert.deepEqual(await login('Loginthree', password), { email });
  await sql(`update auth.users set deleted_at = now() where id = $1`, [p.userId]);
  assert.ok((await login('Loginthree', password)).error);
});

// Every admin function there is, also those that will be written later.
test('admin functions refuse everybody who is not an admin, before anything else', async () => {
  const p = await Player.create('Plainone');
  const fns = await sql(`select p.oid::regprocedure::text sig, p.proname fn, p.pronargs - p.pronargdefaults n, p.proargtypes::regtype[]::text[] types
                           from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'admin\\_%' and p.prokind = 'f'
                            and has_function_privilege('authenticated', p.oid, 'execute') order by 1`);
  assert.ok(fns.length > 50, `${fns.length} functions`);
  for (const f of ['admin_set_admin', 'admin_set_password', 'admin_give_gold', 'admin_guild_gold', 'admin_land_owner', 'admin_teleport', 'admin_mod_sanction']) assert.ok(fns.some((x) => x.fn === f), f);
  const open = [];
  for (const f of fns) {
    const args = f.types.slice(0, f.n).map((t) => (t === 'uuid' ? `'${p.heroId}'::uuid` : `null::${t}`)).join(', ');
    await db.query('savepoint a');
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    const e = await db.query(`select public.${f.fn}(${args})`).then(() => ({ message: 'it ran' }), (x) => x);
    await db.query('rollback to savepoint a');
    if (e.message !== 'Admins only') open.push(`${f.sig}: ${e.message}`);
  }
  assert.deepEqual(open, []);
  // And nobody at all may call them before signing in.
  const anon = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'admin\\_%' and has_function_privilege('anon', p.oid, 'execute')`);
  for (const { proname } of anon) {
    const f = fns.find((x) => x.fn === proname);
    await db.query('savepoint a');
    await db.query('set local role anon');
    await db.query(`select set_config('request.jwt.claim.sub', '', true)`);
    const e = await db.query(`select public.${proname}(${(f?.types ?? []).slice(0, f?.n).map((t) => `null::${t}`).join(', ')})`).then(() => ({ message: 'it ran' }), (x) => x);
    await db.query('rollback to savepoint a');
    assert.equal(e.message, 'Admins only', `${proname}, not signed in`);
  }
});

test('admins are made by admins, never from guests, and nobody takes the right from themselves', async (t) => {
  if (!(await guests(t))) return;
  const { p: boss } = await account('Bossone', { admin: true });
  const { p: two } = await account('Bosstwo');
  const guest = await Player.create('Bossguest');
  await sql('update auth.users set is_anonymous = true where id = $1', [guest.userId]);
  const is = async (p) => (await one('select count(*)::int n from public.admins where user_id = $1', [p.userId])).n === 1;
  await assert.rejects(boss.call('admin_set_admin', { p_char: guest.heroId, p_admin: true }), /Guest heroes/);
  assert.equal(await is(guest), false);
  await boss.call('admin_set_admin', { p_char: two.heroId, p_admin: true });
  assert.ok(await is(two));
  await assert.rejects(boss.call('admin_set_admin', { p_char: boss.heroId, p_admin: false }), /yourself/);
  await two.call('admin_set_admin', { p_char: boss.heroId, p_admin: false });
  assert.equal(await is(boss), false);
  await assert.rejects(boss.call('admin_set_admin', { p_char: two.heroId, p_admin: false }), /Admins only/);
});

test('an admin sets a new password for a player, never for a guest or another admin', async (t) => {
  if (!(await guests(t))) return;
  const { p: boss } = await account('Passboss', { admin: true });
  const { p: two } = await account('Passtwo', { admin: true });
  const { p: player, email } = await account('Passplayer');
  const guest = await Player.create('Passguest');
  await assert.rejects(boss.call('admin_set_password', { p_char: player.heroId, p_password: 'short' }), /8 to 72/);
  await assert.rejects(boss.call('admin_set_password', { p_char: guest.heroId, p_password: 'long enough' }), /guest/);
  await assert.rejects(boss.call('admin_set_password', { p_char: two.heroId, p_password: 'long enough' }), /another admin/);
  await boss.call('admin_set_password', { p_char: player.heroId, p_password: 'long enough' });
  assert.deepEqual(await login('Passplayer', 'long enough'), { email });
  assert.ok((await login('Passplayer', 'a long secret')).error, 'the old one is gone');
});

test('the lists of the admin panel answer', async (t) => {
  if (!(await guests(t))) return;
  const { p: boss } = await account('Listboss', { admin: true });
  const p = await Player.create('Listplayer');
  await sql('update auth.users set is_anonymous = true where id = $1', [p.userId]);
  assert.equal((await boss.call('admin_find2', { p_query: 'listpl' }))[0].is_guest, true);
  assert.ok((await boss.call('admin_find2', { p_filter: 'admins' })).some((h) => h.name === 'Listboss'));
  assert.ok((await boss.call('admin_find2', { p_query: 'Listplayer', p_filter: 'guests' })).length === 1);
  const h = await boss.call('admin_hero', { p_char: p.heroId });
  assert.ok(h.character.name === 'Listplayer' && h.is_guest && !h.is_admin && h.stats.max_hp > 0);
  assert.ok(await boss.call('admin_hero_more', { p_char: p.heroId }));
  const o = await boss.call('admin_overview');
  assert.ok(o.heroes >= 2 && o.guests >= 1, JSON.stringify(o));
  for (const fn of ['admin_guilds', 'admin_lands', 'admin_junk_cities', 'admin_activity', 'admin_history', 'admin_mod_overview']) await boss.call(fn);
});
