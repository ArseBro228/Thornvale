// Two requests at the same moment (0357). They need two connections, so what they do is really saved; everything is taken away at the end.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';

let a, b;
const users = [];
before(async () => {
  [a, b] = [0, 1].map(() => new pg.Client({ connectionString: process.env.TEST_DB_URL }));
  await a.connect(); await b.connect();
});
after(async () => {
  await a.query('rollback'); await b.query('rollback');
  await a.query('delete from public.guilds where id in (select m.guild_id from public.guild_members m join public.characters c on c.id = m.character_id where c.user_id = any($1))', [users]);
  await a.query('delete from public.guilds where name like $1', ['Loose%']);
  await a.query('delete from public.settlements where name = $1', ['Looseton']);
  await a.query('delete from public.characters where user_id = any($1)', [users]);
  await a.query('delete from auth.users where id = any($1)', [users]);
  await a.end(); await b.end();
});
const one = async (t, p = []) => Object.values((await a.query(t, p)).rows[0] ?? {})[0];
async function hero(name) {
  const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
  users.push(uid);
  return { uid, id: await one(`insert into public.characters (user_id, name, level, location, str, agi, intellect, vit, hp, gold) values ($1, $2, 30, 'ashcross', 10, 10, 10, 10, 100, 1000) returning id`,
    [uid, name + Math.random().toString(36).replace(/[^a-z]/g, '').slice(0, 6)]) };
}
/** `first` is done but not saved when the player's call arrives; what the call is told. */
async function meanwhile(first, args, h, call, params) {
  await a.query('begin');
  await a.query(first, args);
  await b.query('begin');
  await b.query('set local role authenticated');
  await b.query(`select set_config('request.jwt.claim.sub', $1, true)`, [h.uid]);
  const asked = b.query(call, params).then(() => null, (e) => JSON.parse(e.detail ?? '{}').k ?? e.message);
  await new Promise((r) => setTimeout(r, 300));
  await a.query('commit');
  const said = await asked;
  await b.query('rollback');
  return said;
}

test('asking a guild that is being disbanded at that moment says that it is gone', async () => {
  const h = await hero('Asker'), gid = await one(`insert into public.guilds (name, tag, side, open) values ('Loose Ends', 'LOSE', null, false) returning id`);
  assert.equal(await meanwhile('delete from public.guilds where id = $1', [gid], h, 'select public.guild_request($1)', [gid]), 'e_no_such_guild');
});

test('soldiers hired while the treasury is being emptied: the answer names the price', async () => {
  const h = await hero('Hirer');
  const gid = await one(`insert into public.guilds (name, tag, side, treasury) values ('Loose Coin', 'LOSC', 'valdremar', 1000000) returning id`);
  await a.query(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [h.id, gid]);
  const land = await one(`select r.id from public.regions r where r.entry is not null and not public.on_isle(r.id) and owner_kind is distinct from 'guild' and not exists (select 1 from public.settlements s where s.region = r.id) order by r.id desc limit 1`);
  const sid = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select r.id, $2, 'city', 'Looseton', r.x + 0.3, r.y from public.regions r where r.id = $1 returning id`, [land, gid]);
  assert.equal(await meanwhile('update public.guilds set treasury = 0 where id = $1', [gid], h, 'select public.settlement_garrison($1, 5)', [sid]), 'e_hiring_soldier_costs_gold');
});
