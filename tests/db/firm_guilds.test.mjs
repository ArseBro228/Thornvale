// v0.40.6 (migration 0313): guilds, their lands and their sieges. The first part needs two connections at a time, so its heroes and
// guilds are really saved, each with a name of its own; the rest runs in transactions that are rolled back.
import { test, describe, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { randomInt } from 'node:crypto';
import pg from 'pg';
import { useDb, sql, Player, GameError } from './helpers.mjs';

const LETTERS = 'abcdefghijklmnopqrstuvwxyz';
const word = (n = 7) => Array.from({ length: n }, () => LETTERS[randomInt(26)]).join('');
const tag = () => word(4).toUpperCase();

describe('orders and ranks keep their count', () => {
  let root;
  const open = new Set();
  const conn = async () => {
    const c = new pg.Client({ connectionString: process.env.TEST_DB_URL });
    c.on('error', () => {});
    c.on('end', () => open.delete(c));
    await c.connect();
    open.add(c);
    return c;
  };
  const q = async (t, p = []) => (await root.query(t, p)).rows;
  const one = async (t, p = []) => Object.values((await q(t, p))[0] ?? {})[0];
  before(async () => { root = await conn(); });
  after(async () => { for (const c of [...open]) await c.end(); });

  async function run(c, h, fn, args) {
    try {
      await c.query('begin');
      await c.query('set local role authenticated');
      await c.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true)`,
        [JSON.stringify({ sub: h.uid, role: 'authenticated' }), h.uid]);
      const k = Object.keys(args);
      const r = await c.query(`select public.${fn}(${k.map((n, i) => `${n} => $${i + 1}`).join(', ')}) as r`, k.map((x) => args[x]));
      return { ok: true, value: r.rows[0]?.r };
    } catch (e) { return { ok: false, error: e.message, code: e.code }; }
  }
  async function hero(name, rank = 'member') {
    const uid = await one('insert into auth.users (id) values (gen_random_uuid()) returning id');
    const h = { uid, name: name + word(), rank };
    const c = await conn(), r = await run(c, h, 'create_character', { p_name: h.name, p_class: null });
    await c.query('commit');
    await c.end();
    assert.ok(r.ok, r.error);
    h.id = r.value;
    await q(`update public.characters set level = 40, gold = 0, class = 'warden', side = 'kaldmark', action = null, action_ends_at = null, location = 'hearthmoor' where id = $1`, [h.id]);
    return h;
  }
  const join = (g, h, rank = h.rank) => q('insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)', [h.id, g, rank]);
  /** The first hero leads, the others have the rank they were made with. */
  async function guild(...heroes) {
    const g = await one(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [`Firm ${word()}`, tag()]);
    for (const [i, h] of heroes.entries()) await join(g, h, i ? h.rank : 'leader');
    return g;
  }
  const order = (g, h) => one(`insert into public.guild_orders (guild_id, poster, poster_name, prof, kind, what, what_name, tier, qty, gold, post)
    values ($1, $2, $3, 'mining', 'resource', 'ore_1', 'Ore', 1, 10, 1000, 'hearthmoor') returning id`, [g, h.id, h.name]);
  const gold = async (h) => Number(await one('select gold from public.characters where id = $1', [h.id]));
  const ranks = async (g) => (await q('select rank from public.guild_members where guild_id = $1 order by rank', [g])).map((r) => r.rank);

  /** The first request has done its work but is not finished when the second one arrives. */
  async function together([h1, f1, a1], [h2, f2, a2]) {
    const A = await conn(), B = await conn();
    const a = await run(A, h1, f1, a1);
    const second = run(B, h2, f2, a2);
    await new Promise((r) => setTimeout(r, 150));
    await A.query(a.ok ? 'commit' : 'rollback');
    const b = await second;
    await B.query(b.ok ? 'commit' : 'rollback');
    await A.end();
    await B.end();
    assert.ok(a.ok, `the first call: ${a.error}`);
    if (!b.ok) assert.equal(b.code, 'P0001', b.error);   // the game's own words, never a bare database error
    return { a, b };
  }

  test('the gold put aside for an order comes back once when its owner goes', async () => {
    const lead = await hero('Fga'), poster = await hero('Fgb'), smith = await hero('Fgc');
    const g = await guild(lead, poster, smith);
    await q(`insert into public.character_charter_nodes (character_id, node_id, rank) select $1, id, 1 from public.charter_nodes where prof = 'mining' and effect = 'orders' order by id limit 1`, [smith.id]);
    await q(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 50)`, [smith.id]);
    const kick = [lead, 'guild_kick', { p_char: poster.id }];
    const others = { cancel: (o) => [poster, 'order_cancel', { p_id: o }], fill: (o) => [smith, 'order_fill', { p_id: o, p_qty: 10 }] };
    for (const [k, other] of Object.entries(others)) for (const kickFirst of [false, true]) {
      const o = await order(g, poster), was = await gold(poster) + await gold(smith);
      await together(...(kickFirst ? [kick, other(o)] : [other(o), kick]));
      assert.equal(await gold(poster) + await gold(smith) - was, 1000, `${k}, the kick ${kickFirst ? 'first' : 'second'}`);
      assert.notEqual(await one('select status from public.guild_orders where id = $1', [o]), 'open');
      await join(g, poster);
    }
  });

  test('a guild keeps exactly one leader, whoever goes while the lead is handed over', async () => {
    for (const how of ['leave', 'kick']) for (const giveFirst of [true, false]) {
      const lead = await hero('Fra'), heir = await hero('Frb'), off = await hero('Frc', 'officer');
      const g = await guild(lead, heir, off);
      const give = [lead, 'guild_set_rank', { p_char: heir.id, p_rank: 'leader' }];
      const go = how === 'leave' ? [heir, 'guild_leave', {}] : [off, 'guild_kick', { p_char: heir.id }];
      const { b } = await together(...(giveFirst ? [give, go] : [go, give]));
      const all = await ranks(g);
      assert.equal(all.filter((r) => r === 'leader').length, 1, `${how}, the lead handed over ${giveFirst ? 'first' : 'second'}: ${all}`);
      assert.equal(b.ok, false, 'the second one is refused');
    }
  });

  test('at the door of a guild one follows the other: the last place is given once, and nobody joins a guild that is gone', async () => {
    const last = await hero('Fja'), late = await hero('Fjb');
    const small = await guild(last);
    await q('update public.guilds set open = true where id = $1', [small]);
    const gone = await together([last, 'guild_leave', {}], [late, 'guild_request', { p_guild: small }]);
    assert.match(gone.b.error, /No such guild/);
    // One place is left and two want it.
    const lead = await hero('Fjc'), one1 = await hero('Fjd'), two2 = await hero('Fje'), full = await guild(lead), max = await one('select public.guild_max_members()');
    await q('update public.guilds set open = true where id = $1', [full]);
    for (let i = 0; i < max - 2; i++) await join(full, await hero('Fjm'));
    const { b } = await together([one1, 'guild_request', { p_guild: full }], [two2, 'guild_request', { p_guild: full }]);
    assert.match(b.error, /That guild is full/);
    assert.equal((await ranks(full)).length, max);
  });
});

describe('ranks, taxes, sieges', () => {
  useDb();
  const guild = async (heroes, { treasury = 0 } = {}) => {
    const [{ id }] = await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, 'kaldmark', $3) returning id`, [`Firm ${word()}`, tag(), treasury]);
    for (const [i, h] of heroes.entries()) await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)`, [h.heroId, id, i ? 'member' : 'leader']);
    return id;
  };

  test('a land pays the same taxes however often it is worked out', async () => {
    const land = 'kl_greyton', g = await guild([]);
    await sql('select public.land_set_owner($1, $2)', [land, g]);
    for (const t of ['village', 'city', 'farm', 'camp']) {
      await sql(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, $3, $4, p[1], p[2] from (select public.settlement_spot($1) p) z`, [land, g, t, `Firmtax ${t}`]);
    }
    await sql('insert into public.land_economy (region) values ($1) on conflict do nothing', [land]);
    const pays = async (n, secs, people) => {
      await sql(`update public.settlements set stash = 0, stash_at = now(), res_stash = '{}' where region = $1`, [land]);
      await sql(`update public.land_economy set population = $2, food = 5000, stability = 80, tax_rest = '{}' where region = $1`, [land, people]);
      // A transaction has one clock, so the land's own is set back.
      await sql(`do $$ begin for i in 1..${n} loop
        update public.land_economy set updated_at = now() - interval '${secs} seconds' where region = '${land}';
        perform public.economy_tick('${land}'); end loop; end $$`);
      return Number((await sql('select sum(stash) s from public.settlements where region = $1', [land]))[0].s);
    };
    // A full land, and one that still grows (there the hour-long steps of a long tick are a little coarser).
    for (const [people, all, off, steps] of [[200, 10800, 0.01, [[3, 3600], [144, 75]]], [10, 86400, 0.05, [[144, 600]]]]) {
      const long = await pays(1, all, people);
      assert.ok(long > 1000 * all / 86400, `${people} people: ${long}`);
      for (const [n, secs] of steps) {
        const often = await pays(n, secs, people);
        assert.ok(Math.abs(often - long) <= long * off + 1, `${people} people, ${n} x ${secs} s: ${often} instead of ${long}`);
      }
    }
  });

  // ---- lands and sieges ----------------------------------------------------------------------
  const val = async (t, p = []) => Object.values((await sql(t, p))[0] ?? {})[0];
  const LAND = 'sedgemoor', OTHER = 'rotmire';
  const hero = async (name, land = null) => {
    const h = await Player.create(name);
    await sql(`update public.characters set level = 60, class = 'warden', side = 'kaldmark', gold = 100000 where id = $1`, [h.heroId]);
    if (land) await h.moveTo(await val('select entry from public.regions where id = $1', [land]));
    return h;
  };
  const siege = (land, attacker, { defender = null, walls = 100000, ends = '20 minutes', breached = false } = {}) => val(`insert into public.sieges
      (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref, defender_name, starts_at, ends_at, garrison_max, garrison_hp, breached_at, battle_at)
    values ($1, $2, 'Us', 'US', '#aa0000', $3, $4, 'Them', now() - interval '10 minutes', now() + $5::interval, $6, $6, case when $7 then now() end, case when $7 then now() + $5::interval end) returning id`,
    [land, attacker, defender ? 'guild' : 'lord', defender, ends, walls, breached]);
  const state = async (id) => (await sql('select * from public.sieges where id = $1', [id]))[0];
  const building = (land, g, type) => val(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, $3, $4, p[1], p[2] from (select public.settlement_spot($1) p) z returning id`, [land, g, type, `Firm ${type} ${word()}`]);
  const code = (k) => (e) => { assert.ok(e instanceof GameError, e.message); assert.equal(JSON.parse(e.details).k, k, e.message); return true; };
  /** Every message for the lands' channels from here on: [topic, event, payload]. */
  const news = async (run) => {
    await sql('create table if not exists public.zz_news (n int generated always as identity, topic text, event text, d jsonb)');
    await sql(`create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void language sql security definer as $$ insert into public.zz_news (topic, event, d) values (p_topic, p_event, p_payload) $$`);
    const from = await val('select coalesce(max(n), 0) from public.zz_news');
    await sql(`select set_config('tv.told_sieges', '', true), set_config('tv.told_settlements', '', true)`);
    await run();
    return (await sql(`select topic, event, d from public.zz_news where n > $1 and topic in ('tv:sieges', 'tv:settlements') order by n`, [from]));
  };

  test('while a siege is open nobody of it can end the guild or tear the land down', async () => {
    const a = await hero('Besieger', LAND), a2 = await hero('Besiegertwo', LAND), d = await hero('Holder', LAND);
    const ga = await guild([a, a2]), gd = await guild([d]);
    await sql('select public.land_set_owner($1, $2)', [LAND, gd]);
    const camp = await building(LAND, gd, 'camp');
    const id = await siege(LAND, ga, { defender: gd });
    await assert.rejects(d.call('guild_leave'), code('e_leave_siege'));
    await assert.rejects(d.call('guild_disband'), code('e_disband_siege'));
    await assert.rejects(a.call('guild_disband'), code('e_disband_siege'));
    await assert.rejects(d.call('settlement_demolish', { p_id: camp }), code('e_not_while_land_under'));
    await a2.call('guild_leave');   // one of several may go
    assert.equal((await state(id)).status, 'pending');
    await sql(`update public.sieges set status = 'failed', resolved_at = now() where id = $1`, [id]);
    await d.call('settlement_demolish', { p_id: camp });
    await d.call('guild_leave');
    await a.call('guild_disband');
  });

  test('time runs out: a wild land is held, one whose guild is gone is taken', async () => {
    const a = await hero('Taker', LAND), ga = await guild([a]);
    const wild = await siege(LAND, ga, { ends: '-1 second' });
    await sql('select public.siege_tick()');
    assert.equal((await state(wild)).status, 'failed');
    const gone = await siege(OTHER, ga, { ends: '-1 second', defender: '00000000-0000-4000-8000-000000000001' });
    await sql('select public.siege_tick()');
    assert.equal((await state(gone)).status, 'won');
    assert.equal(await val('select owner_ref from public.regions where id = $1', [OTHER]), ga);
  });

  test('a call of a player moves on the siege of that land only, the minute all of them one by one', async () => {
    const a = await hero('Mover', LAND), b = await hero('Movertwo');
    const here = await siege(LAND, await guild([a]), { ends: '-1 second' }), far = await siege(OTHER, await guild([b]), { ends: '-2 seconds' });
    assert.deepEqual((await val('select public.siege_due()')).map(Number).filter((x) => [here, far].map(Number).includes(x)), [Number(far), Number(here)], 'the longest waiting first');
    await a.call('siege_state');
    assert.deepEqual([(await state(here)).status, (await state(far)).status], ['failed', 'pending']);
    const src = await val(`select pg_get_functiondef('public.minute_run()'::regprocedure)`);
    assert.match(src, /siege_settle\(%s\)[\s\S]*?commit;[\s\S]*?end loop/);
  });

  test('who stands on the field: names for the two sides and for whoever is in the land, health when the battle is called', async () => {
    const a = await hero('Fielder', LAND), hurt = await hero('Hurtone', LAND), away = await hero('Awayone', OTHER), d = await hero('Warden', LAND), x = await hero('Stranger', OTHER);
    const ga = await guild([a, hurt, away]), gd = await guild([d]);
    await sql('select public.land_set_owner($1, $2)', [LAND, gd]);
    const id = await siege(LAND, ga, { defender: gd });
    await sql('select public.set_hp($1, 0)', [hurt.heroId]);
    const field = async (h) => (await h.call('siege_state')).sieges.find((s) => Number(s.id) === Number(id)).field;
    assert.deepEqual((await field(away)).attackers.map((h) => h.name).sort(), ['Fielder', 'Hurtone']);
    assert.deepEqual((await field(d)).defenders.map((h) => h.name), ['Warden']);
    assert.equal(await field(x), null, 'far away and of no side');
    await x.moveTo(await val('select entry from public.regions where id = $1', [LAND]));
    assert.ok(await field(x));
    assert.deepEqual(await val('select public.siege_callable($1, $2)', [LAND, ga]), `{${a.heroId}}`.slice(1, -1).split(','), 'who has no health is not called');
  });

  test('news: a strike tells the new walls, a change of the siege calls everybody, stores and taxes call nobody', async () => {
    const a = await hero('Striker', LAND), ga = await guild([a]);
    const id = await siege(LAND, ga);
    let n = await news(() => a.call('siege_strike'));
    const s = await state(id);
    assert.ok(Number(s.garrison_hp) < 100000);
    assert.deepEqual(n, [{ topic: 'tv:sieges', event: 'wall', d: { id: Number(id), hp: Number(s.garrison_hp), sfx: {} } }]);
    n = await news(() => sql(`update public.sieges set status = 'failed', resolved_at = now() where id = $1`, [id]));
    assert.deepEqual(n.map((x) => x.event), ['news']);

    await sql('select public.land_set_owner($1, $2)', [LAND, ga]);
    const v = await building(LAND, ga, 'village');
    await sql(`update public.land_economy set population = 50, food = 5000, updated_at = now() - interval '5 hours' where region = $1`, [LAND]);
    n = await news(() => sql('select public.lands_tick()'));
    assert.ok(Number(await val('select stash from public.settlements where id = $1', [v])) > 0, 'the minute works the land out');
    assert.deepEqual(n, []);
    n = await news(() => sql('update public.settlements set soldiers = 3 where id = $1', [v]));
    assert.deepEqual(n.map((x) => [x.topic, x.event]), [['tv:settlements', 'news']]);
  });

  test('looking at the settlements works out the own land at most, and never one that was just worked out', async () => {
    const a = await hero('Looker', LAND), ga = await guild([a]);
    for (const l of [LAND, OTHER]) { await sql('select public.land_set_owner($1, $2)', [l, ga]); await building(l, ga, 'village'); }
    await sql(`update public.land_economy set updated_at = now() - interval '1 hour' where region = any($1)`, [[LAND, OTHER]]);
    const at = async () => Object.fromEntries((await sql(`select region, updated_at = now() as fresh from public.land_economy where region = any($1)`, [[LAND, OTHER]])).map((r) => [r.region, r.fresh]));
    const n = await news(() => a.call('settlement_state'));
    assert.deepEqual(await at(), { [LAND]: true, [OTHER]: false });
    assert.deepEqual(n, []);
    assert.ok((await val('select public.tick_parts()')).flat().includes('lands'));
  });

  test('a land that was empty starts anew with its first building', async () => {
    const g = await guild([]);
    await sql(`insert into public.land_economy (region, updated_at) values ($1, now() - interval '3 days') on conflict (region) do update set updated_at = excluded.updated_at`, [LAND]);
    await sql('select public.land_set_owner($1, $2)', [LAND, g]);
    await building(LAND, g, 'camp');
    assert.equal(await val('select updated_at = now() from public.land_economy where region = $1', [LAND]), true);
    await sql(`update public.land_economy set updated_at = now() - interval '1 hour' where region = $1`, [LAND]);
    await building(LAND, g, 'farm');
    assert.equal(await val('select updated_at = now() from public.land_economy where region = $1', [LAND]), false, 'the second one changes nothing');
  });

  // ---- what is said before and after -----------------------------------------------------------
  test('an invite stands on the Guild page and in the heartbeat until it is answered', async () => {
    const a = await hero('Inviter'), b = await hero('Invited'), g = await guild([a]);
    const quiet = (await b.call('pulse')).guild;
    assert.deepEqual((await b.call('my_guild')).invites, []);
    await a.call('guild_invite', { p_char: b.heroId });
    const [i] = (await b.call('my_guild')).invites;
    assert.deepEqual([i.guild_id, i.by, i.members], [g, 'Inviter', 1]);
    assert.notEqual((await b.call('pulse')).guild, quiet);
    await sql(`update public.guild_invites set created_at = now() - interval '25 hours' where character_id = $1`, [b.heroId]);
    assert.deepEqual((await b.call('my_guild')).invites, [], 'a day old: over');
    assert.equal((await b.call('pulse')).guild, quiet);
    await a.call('guild_invite', { p_char: b.heroId });
    await b.call('guild_invite_answer', { p_guild: g, p_accept: true });
    assert.equal((await b.call('my_guild')).guild.id, g);
  });

  test('what a siege asks for is told before it is paid: the walls as they will stand, and the own strike', async () => {
    const a = await hero('Reckoner', LAND), g = await guild([a]);
    const land = (await sql('select * from public.regions where id = $1', [LAND]))[0];
    assert.notEqual(land.owner_kind, 'guild');
    const q = await a.call('siege_quote', { p_region: LAND });
    assert.equal(q.battle, false);
    assert.equal(q.secs, 1800);
    await sql('select public.stats_forget()').catch(() => {});
    const id = await a.call('siege_declare', { p_region: LAND });
    assert.equal(Number((await state(id)).garrison_max), q.walls);
    let sum = 0;
    for (let i = 0; i < 120; i++) {
      await sql('update public.sieges set garrison_hp = garrison_max where id = $1', [id]);
      await sql(`update public.siege_actions set last_at = now() - interval '1 hour' where siege_id = $1`, [id]);
      await sql('select public.set_hp($1, 100000)', [a.heroId]);
      sum += (await a.call('siege_strike')).amount;
    }
    assert.ok(Math.abs(sum / 120 / q.hit - 1) < 0.08, `strikes of ${sum / 120} on average, ${q.hit} were promised`);
    assert.equal(q.strikes, Math.ceil(q.walls / q.hit));
    const note = await val(`select body from public.guild_chat where guild_id = $1 order by id desc limit 1`, [g]);
    assert.match(note, /Break its walls within 30 minutes, or the siege is lost/);
  });

  test('a city can go though a guild was founded in it and a hero is busy there', async () => {
    const a = await hero('Mayor', LAND), b = await hero('Founder', LAND), g = await guild([a]), other = await guild([b]);
    await sql('select public.land_set_owner($1, $2)', [LAND, g]);
    const id = await building(LAND, g, 'city'), zone = await val('select zone from public.settlements where id = $1', [id]);
    await sql('update public.guilds set founded_in = $2 where id = $1', [other, zone]);
    await sql(`update public.characters set location = $2, action = 'pvp', action_zone = $2 where id = $1`, [b.heroId, zone]);
    await a.call('settlement_demolish', { p_id: id });
    assert.equal(await val('select founded_in from public.guilds where id = $1', [other]), null);
    const h = await b.hero();
    assert.equal(h.action_zone, null);
    assert.notEqual(h.location, zone);
  });

  test('the storehouse of a guild is for its members', async () => {
    const a = await hero('Storer'), b = await hero('Peeker'), g = await guild([a]);
    await sql(`insert into public.guild_resources (guild_id, resource_id, qty) values ($1, 'ore_1', 7)`, [g]);
    assert.equal(await val(`select has_table_privilege('authenticated', 'public.guild_resources', 'select') or has_table_privilege('anon', 'public.guild_resources', 'select')`), false);
    assert.deepEqual((await a.call('settlement_state')).storehouse, { ore_1: 7 });
    assert.deepEqual((await b.call('settlement_state')).storehouse, {});
  });

  test('the list of guilds says what stands between them and us, as the functions for two guilds do', async () => {
    const a = await hero('Envoy'), me = await guild([a]);
    const [pact, truce, ally, foe, front, free] = [await guild([]), await guild([]), await guild([]), await guild([]), await guild([]), await guild([])];
    const two = [[pact, 'pacts', 'ends_at'], [truce, 'truces', 'until']];
    for (const [x, t, col] of two) await sql(`insert into public.guild_${t} (a, b, ${col}) values (least($1::uuid, $2::uuid), greatest($1::uuid, $2::uuid), now() + interval '1 day')`, [me, x]);
    const al = await val(`insert into public.alliances (name, color, founder, ends_at) values ('Firm Hands', '#ffffff', $1, now() + interval '9 days') returning id`, [me]);
    for (const x of [me, ally]) await sql('insert into public.alliance_members (guild_id, alliance_id) values ($1, $2)', [x, al]);
    const w = await val(`insert into public.guild_wars (attacker, defender, claims, opens_at, ends_at, cost, status) values ($1, $2, '{}', now(), now() + interval '6 days', 1, 'open') returning id`, [foe, me]);
    await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) values ($1, $2, 'a', now()), ($1, $3, 'd', now())`, [w, foe, me]);
    await sql(`update public.guilds set side = (select case when f.a = 'kaldmark' then f.b else f.a end from public.war_fronts f where 'kaldmark' in (f.a, f.b) limit 1) where id = $1`, [front]);
    await sql('update public.guilds set independent = true where id = $1', [free]);
    const st = await a.call('diplo_state'), by = Object.fromEntries(st.guilds.map((x) => [x.id, x]));
    assert.deepEqual([pact, truce, ally, foe, front, free].map((x) => by[x].relation), ['pact', 'truce', 'allied', 'war', 'neutral', 'neutral']);
    assert.deepEqual([by[front].front_clash, by[free].front_clash, by[ally].same_crown, by[free].same_crown, by[ally].alliance], [true, false, true, false, 'Firm Hands']);
    for (const x of st.guilds) {
      const [r] = await sql('select public.guild_relation($1, $2) r, public.diplo_front_clash($1, $2) f, (select count(*)::int from public.guild_members where guild_id = $2) n', [me, x.id]);
      assert.deepEqual([x.relation, x.front_clash, x.members], [r.r, r.f, r.n], x.name);
    }
  });
});
