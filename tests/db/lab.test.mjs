// v0.31.4: the Test lab (migration 0222): test heroes that admins create, set up, command and fast-forward,
// on any server where it is switched on (v0.31.5, migration 0224: the players' server too).
import test from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, sql, Player, turnClock } from './helpers.mjs';

useDb();

const LIVE = 'xziudquvqhtipdupznku';

async function admin(name = 'LabBoss') {
  const p = await Player.create(name);
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [p.userId]);
  return p;
}
const labOn = () => sql(`update public.lab_switch set enabled = true`);
const ids = (rows) => rows.map((r) => r.id);

test('the lab is off until switched on, is for admins only, and says when it is on the players\' server', async () => {
  const boss = await admin();
  const player = await Player.create('Plainfolk');
  assert.deepEqual(await boss.call('lab_info'), { on: false });
  await assert.rejects(boss.call('lab_spawn', { p_count: 1 }), /switched off on this server/);
  await assert.rejects(boss.call('lab_list'), /switched off on this server/);
  await labOn();
  assert.equal((await boss.call('lab_info')).on, true);
  assert.equal((await boss.call('lab_info')).release, false);
  assert.deepEqual(await player.call('lab_info'), { on: false });
  for (const [fn, args] of [['lab_spawn', { p_count: 1 }], ['lab_list', {}], ['lab_as', { p_bots: [], p_fn: 'sync' }], ['lab_setup', { p_bots: [], p_set: {} }],
    ['lab_step', { p_bots: [], p_mode: {} }], ['lab_warp', { p_ids: [], p_secs: 60 }], ['lab_remove', { p_bots: [] }], ['lab_catalog', {}], ['lab_scenarios', {}]]) {
    await assert.rejects(player.call(fn, args), /Admins only/, fn);
  }
  // v0.31.5: the switch is the only lock. Through the players' project the lab works the same and says where it is
  await sql(`select set_config('request.jwt.claims', $1, true)`, [JSON.stringify({ iss: `https://${LIVE}.supabase.co/auth/v1` })]);
  const there = await boss.call('lab_info');
  assert.equal(there.on, true);
  assert.equal(there.release, true);
  const made = await boss.call('lab_spawn', { p_count: 1 });
  assert.equal(made.length, 1);
  assert.deepEqual(await player.call('lab_info'), { on: false });
  await assert.rejects(player.call('lab_spawn', { p_count: 1 }), /Admins only/);
  // admins get the test heroes' names for their own lists; a player gets nothing
  assert.deepEqual(await boss.call('lab_hero_names'), [made[0].name]);
  assert.deepEqual(await player.call('lab_hero_names'), []);
  // and off means off, there as anywhere
  await sql(`update public.lab_switch set enabled = false`);
  assert.deepEqual(await boss.call('lab_info'), { on: false });
  await assert.rejects(boss.call('lab_list'), /switched off on this server/);
});

test('players cannot reach the parts that act as someone else', async () => {
  await labOn();
  const p = await Player.create('Sneaky');
  const boss = await admin();
  for (const [fn, args] of [['lab_wear', { p_user: boss.userId }], ['lab_call', { p_fn: 'sync', p_args: {} }], ['lab_try', { p_user: boss.userId, p_fn: 'sync', p_args: {} }],
    ['lab_unwear', { p_sub: boss.userId, p_claims: '' }], ['lab_setup_one', { p_char: p.heroId, p_user: p.userId, p_set: {}, p_i: 1, me: null }], ['lab_unhook', { p_char: p.heroId }], ['lab_on', {}], ['lab_check', {}]]) {
    await assert.rejects(p.call(fn, args), /permission denied/, fn);
  }
  const anon = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'lab\\_%' and has_function_privilege('anon', p.oid, 'execute')`);
  assert.deepEqual(anon, []);
});

test('bots are made beside the admin, set up as asked, and without arrival lines in the chat', async () => {
  await labOn();
  const boss = await admin();
  await boss.moveTo('mossy_hollow');
  const made = await boss.call('lab_spawn', { p_count: 4, p_opts: { squad: 'raid', set: { level: 14, class: 'spread', role: 'auto', race: 'spread', side: 'spread', stats: 'auto', gear: 'auto', skills: 'auto', gold: 777, heal: true } } });
  assert.equal(made.length, 4);
  assert.deepEqual(made.map((m) => m.err ?? ''), ['', '', '', '']);
  assert.deepEqual(made.map((m) => m.name), ['Bot_001', 'Bot_002', 'Bot_003', 'Bot_004']);
  const heroes = await sql(`select c.*, (select count(*) from public.inventory i where i.character_id = c.id and i.equipped) as worn,
                                   (select count(*) from public.character_skills k where k.character_id = c.id and k.equipped) as skills
                              from public.characters c where c.id = any($1) order by c.name`, [ids(made)]);
  for (const h of heroes) {
    assert.equal(h.level, 14);
    assert.equal(h.location, 'mossy_hollow');
    assert.equal(h.gold, 777);
    assert.equal(h.stat_points, 0);
    assert.ok(h.class && h.role && h.race && h.side, 'class, subclass, race and side are set');
    assert.ok(Number(h.worn) >= 5, `${h.name} wears ${h.worn} things`);
    assert.ok(Number(h.skills) >= 2, `${h.name} has ${h.skills} skills ready`);
  }
  assert.equal(new Set(heroes.map((h) => h.class)).size, 4, 'classes are dealt out in turn');
  assert.deepEqual(await sql(`select body from public.chat_messages where body like 'Bot\\_%arrived%'`), []);
  const list = await boss.call('lab_list');
  assert.equal(list.length, 4);
  assert.equal(list[0].squad, 'raid');
  assert.equal(list[0].location_name, 'Mossy Hollow');
  // nobody can log in as a bot
  const users = await sql(`select u.encrypted_password, u.email from auth.users u join public.lab_bots b on b.user_id = u.id`);
  assert.ok(users.every((u) => u.encrypted_password == null && /@bots\.thornvale\.invalid$/.test(u.email)));
  // one line in the admin history, not one per hero
  const notes = await sql(`select action, detail from public.admin_actions order by id`);
  assert.deepEqual(notes.map((n) => n.action), ['lab_spawn']);
});

test('a command is carried out by every bot as itself, and one refusal does not stop the others', async () => {
  await labOn();
  const boss = await admin();
  await boss.moveTo('mossy_hollow');
  const bots = ids(await boss.call('lab_spawn', { p_count: 3, p_opts: { set: { level: 8 } } }));
  const said = await boss.call('lab_as', { p_bots: bots, p_fn: 'send_chat', p_args: { p_body: 'Hello $me_name, I am $self_name ($i of $n), after $prev_name' } });
  assert.deepEqual(said.map((s) => s.ok), [true, true, true]);
  const chat = await sql(`select author, body from public.chat_messages where author like 'Bot\\_%' order by id`);
  assert.deepEqual(chat.map((c) => `${c.author}: ${c.body}`), [
    'Bot_001: Hello LabBoss, I am Bot_001 (1 of 3), after Bot_003',
    'Bot_002: Hello LabBoss, I am Bot_002 (2 of 3), after Bot_001',
    'Bot_003: Hello LabBoss, I am Bot_003 (3 of 3), after Bot_002',
  ]);
  // $monster picks a monster of the bot's own place; a bot that cannot (it is elsewhere, in a city) is refused alone
  await boss.call('lab_setup', { p_bots: [bots[2]], p_set: { place: { zone: 'hearthmoor', spot: 'hm_gate' } } });
  const fights = await boss.call('lab_as', { p_bots: bots, p_fn: 'start_fight', p_args: { p_monster: 'thornrat' } });
  assert.deepEqual(fights.map((f) => f.ok), [true, true, false]);
  assert.ok(fights[2].err);
  assert.equal((await sql(`select count(*)::int as c from public.battles where character_id = any($1) and status = 'active'`, [bots]))[0].c, 2);
  // the admin is still the admin afterwards, and the bots are not admins while they act
  assert.equal(await boss.call('is_admin'), true);
  const am = await boss.call('lab_as', { p_bots: [bots[0]], p_fn: 'is_admin', p_opts: { full: true } });
  assert.equal(am[0].r, false);
  // only what a player may call
  for (const fn of ['admin_give_gold', 'lab_remove', 'give_xp', 'play', 'no_such_thing']) {
    const r = await boss.call('lab_as', { p_bots: [bots[0]], p_fn: fn, p_args: {} });
    assert.equal(r[0].ok, false, fn);
    assert.match(r[0].err, /No player action/, fn);
  }
  // values are values, never SQL
  const inj = await boss.call('lab_as', { p_bots: [bots[2]], p_fn: 'guild_list', p_args: { p_search: `'); delete from public.characters; --` } });
  assert.equal(inj[0].ok, true);
  assert.ok((await sql(`select count(*)::int as c from public.characters`))[0].c >= 4);
  // a real player's hero can never be worn
  const real = await Player.create('RealOne');
  assert.deepEqual(await boss.call('lab_as', { p_bots: [real.heroId], p_fn: 'send_chat', p_args: { p_body: 'not me' } }), []);
});

test('autopilot: bots answer invitations, hunt and fight on their own', async () => {
  await labOn();
  await turnClock(0);
  const boss = await admin();
  await boss.moveTo('mossy_hollow');
  const bots = ids(await boss.call('lab_spawn', { p_count: 2, p_opts: { set: { level: 10, class: 'warden', stats: 'auto', gear: 'auto', heal: true } } }));
  await sql(`update public.characters set level = 10 where id = $1`, [boss.heroId]);
  await boss.call('party_invite', { p_name: 'Bot_001' });
  await boss.call('friend_add', { p_name: 'Bot_002' });
  assert.equal((await boss.call('lab_list')).reduce((n, b) => n + b.waiting, 0), 2);
  const did = await boss.call('lab_step', { p_bots: bots, p_mode: { answer: true } });
  assert.deepEqual(did.map((d) => d.did), [['joined a party'], ['accepted a friend']]);
  assert.equal((await sql(`select count(*)::int as c from public.party_members where character_id = $1`, [bots[0]]))[0].c, 1);
  assert.equal((await sql(`select count(*)::int as c from public.friends where owner = $1`, [bots[1]]))[0].c, 1);
  // the second bot hunts alone until a fight is over
  let ended = 0;
  for (let i = 0; i < 120 && !ended; i++) {
    await boss.call('lab_step', { p_bots: [bots[1]], p_mode: { hunt: true, fight: 'skills', monster: 'thornrat' } });
    ended = (await sql(`select count(*)::int as c from public.battles where character_id = $1 and status <> 'active'`, [bots[1]]))[0].c;
  }
  assert.ok(ended >= 1, 'a hunt was fought to its end');
});

test('autopilot: a bot accepts a duel and takes its turns', async () => {
  await labOn();
  await turnClock(0);
  const boss = await admin();
  await sql(`update public.characters set level = 12 where id = $1`, [boss.heroId]);
  const [bot] = ids(await boss.call('lab_spawn', { p_count: 1, p_opts: { set: { level: 12, class: 'ranger', stats: 'auto', gear: 'auto', heal: true } } }));
  const loc = (await boss.hero()).location;
  assert.equal((await sql(`select location from public.characters where id = $1`, [bot]))[0].location, loc);
  await boss.call('pvp_challenge', { p_target: bot, p_stake: 0 });
  await boss.call('lab_step', { p_bots: [bot], p_mode: { answer: true } });
  const f = (await sql(`select id, status, live from public.pvp_fights where target = $1 order by id desc limit 1`, [bot]))[0];
  assert.equal(f.status, 'active');
  let acted = 0;
  for (let i = 0; i < 60; i++) {
    const st = (await sql(`select status, state from public.pvp_fights where id = $1`, [f.id]))[0];
    if (st.status !== 'active') break;
    const actor = st.state.f[st.state.actor];
    if (actor && actor.id === bot) {
      const d = await boss.call('lab_step', { p_bots: [bot], p_mode: { duel: true } });
      if (d.length) acted++;
    } else {
      await boss.call('pvp_act', { p_id: f.id, p_action: 'attack', p_target: null }).catch(() => {});
    }
  }
  assert.ok(acted >= 1, 'the bot struck on its turn');
});

test('skipping time: a journey that takes minutes is over after the skip, cooldowns too', async () => {
  await labOn();
  const boss = await admin();
  const [bot] = ids(await boss.call('lab_spawn', { p_count: 1, p_opts: { set: { level: 20, place: { zone: 'hearthmoor', spot: 'hm_gate' } } } }));
  const roads = await sql(`select p.b as zone from public.zone_paths p where p.a = 'hearthmoor' limit 5`).catch(() => []);
  const target = roads[0]?.zone ?? 'mossy_hollow';
  await sql(`update public.characters set discovered = discovered || $2::text[], muted_until = now() + interval '50 minutes',
                    boss_cds = jsonb_build_object('x', now() + interval '50 minutes') where id = $1`, [bot, [target]]);
  const go = await boss.call('lab_as', { p_bots: [bot], p_fn: 'travel', p_args: { p_zone: target } });
  assert.equal(go[0].ok, true, go[0].err);
  const before = (await sql(`select action, action_ends_at, location, muted_until from public.characters where id = $1`, [bot]))[0];
  assert.equal(before.action, 'travel');
  const w = await boss.call('lab_warp', { p_ids: [bot], p_secs: 3600 });
  assert.equal(w.heroes, 1);
  const after = (await sql(`select action, location, muted_until, boss_cds, now() as now from public.characters where id = $1`, [bot]))[0];
  assert.equal(after.action, null, 'the journey is over');
  assert.notEqual(after.location, 'hearthmoor');
  assert.ok(after.muted_until < after.now, 'an hour passed for the mute');
  assert.ok(new Date(after.boss_cds.x) < after.now, 'and for cooldowns kept as JSON');
  // a real player's hero is never touched; the admin's own may be
  const real = await Player.create('RealTwo');
  await sql(`update public.characters set muted_until = now() + interval '50 minutes' where id = any($1)`, [[real.heroId, boss.heroId]]);
  const w2 = await boss.call('lab_warp', { p_ids: [real.heroId, boss.heroId], p_secs: 3600 });
  assert.equal(w2.heroes, 1);
  const m = await sql(`select name, muted_until > now() as muted from public.characters where id = any($1) order by name`, [[real.heroId, boss.heroId]]);
  assert.deepEqual(m, [{ name: 'LabBoss', muted: false }, { name: 'RealTwo', muted: true }]);
});

test('set-up in bulk: gold, items, place, health; the admin\'s own hero may be included, real players never', async () => {
  await labOn();
  const boss = await admin();
  const real = await Player.create('RealThree');
  const bots = ids(await boss.call('lab_spawn', { p_count: 2 }));
  const r = await boss.call('lab_setup', { p_bots: [...bots, boss.heroId, real.heroId], p_set: { gold: 5000, items: [{ id: 'rusty_sword', count: 2 }], place: { zone: 'mossy_hollow' }, hp_pct: 50, squad: 'blue' } });
  assert.deepEqual(r.map((x) => x.name).sort(), ['Bot_001', 'Bot_002', 'LabBoss']);
  const rows = await sql(`select name, gold, location from public.characters where id = any($1) order by name`, [[...bots, boss.heroId, real.heroId]]);
  assert.deepEqual(rows.filter((x) => x.name !== 'RealThree').map((x) => [x.gold, x.location]), [[5000, 'mossy_hollow'], [5000, 'mossy_hollow'], [5000, 'mossy_hollow']]);
  assert.notEqual(rows.find((x) => x.name === 'RealThree').gold, 5000);
  assert.equal((await sql(`select count(*)::int as c from public.inventory where character_id = $1 and item_id = 'rusty_sword'`, [bots[0]]))[0].c, 2);
  assert.deepEqual((await boss.call('lab_list')).map((b) => b.squad), ['blue', 'blue']);
  // a problem with one thing is reported and the rest is still done
  const bad = await boss.call('lab_setup', { p_bots: [bots[0]], p_set: { class: 'nonsense', gold: 9 } });
  assert.equal(bad[0].ok, false);
  assert.match(bad[0].err, /unknown class/);
  assert.equal((await sql(`select gold from public.characters where id = $1`, [bots[0]]))[0].gold, 9);
});

test('removing bots removes the hero, its account and an emptied guild, and only bots', async () => {
  await labOn();
  const boss = await admin();
  const real = await Player.create('RealFour');
  const bots = ids(await boss.call('lab_spawn', { p_count: 3, p_opts: { set: { level: 30, gold: 5000000, side: 'spread', place: { zone: 'hearthmoor', spot: 'hm_guildhall' } } } }));
  const g = await boss.call('lab_as', { p_bots: [bots[0]], p_fn: 'guild_found', p_args: { p_name: 'Lab Rats', p_tag: 'LAB', p_motto: 'squeak' } });
  assert.equal(g[0].ok, true, g[0].err);
  await boss.call('lab_setup', { p_bots: [bots[1]], p_set: { place: 'mossy_hollow' } });
  const fight = await boss.call('lab_as', { p_bots: [bots[1]], p_fn: 'start_fight', p_args: { p_monster: '$monster' } });
  assert.equal(fight[0].ok, true, fight[0].err);
  const n = await boss.call('lab_remove', { p_bots: [...bots, real.heroId, boss.heroId] });
  assert.equal(n, 3);
  assert.equal((await sql(`select count(*)::int as c from public.characters where name like 'Bot\\_%'`))[0].c, 0);
  assert.equal((await sql(`select count(*)::int as c from auth.users where email like '%@bots.thornvale.invalid'`))[0].c, 0);
  assert.equal((await sql(`select count(*)::int as c from public.guilds where tag = 'LAB'`))[0].c, 0);
  assert.equal((await sql(`select count(*)::int as c from public.characters where id = any($1)`, [[real.heroId, boss.heroId]]))[0].c, 2);
  assert.deepEqual(await boss.call('lab_list'), []);
  // numbers go on from the highest one left
  await boss.call('lab_spawn', { p_count: 1, p_opts: { name: 'Raider' } });
  assert.deepEqual((await boss.call('lab_list')).map((b) => b.name), ['Raider_001']);
});

test('limits: bots per call and in all, names', async () => {
  await labOn();
  const boss = await admin();
  await assert.rejects(boss.call('lab_spawn', { p_count: 26 }), /1 to 25/);
  await assert.rejects(boss.call('lab_spawn', { p_count: 1, p_opts: { name: 'bad name!' } }), /letters or numbers/);
  await sql(`update public.lab_switch set max_bots = 2`);
  await assert.rejects(boss.call('lab_spawn', { p_count: 3 }), /more than 2 test heroes/);
  assert.equal((await boss.call('lab_spawn', { p_count: 2 })).length, 2);
});

test('the list of actions, a bot seen in full, saved scenarios', async () => {
  await labOn();
  const boss = await admin();
  const cat = await boss.call('lab_catalog');
  const chat = cat.find((c) => c.fn === 'send_chat');
  assert.deepEqual(chat.args, [{ n: 'p_body', t: 'text', opt: false }, { n: 'p_item', t: 'bigint', opt: true }]);
  const fa = cat.find((c) => c.fn === 'fight_action');
  assert.deepEqual(fa.args.map((a) => [a.n, a.opt]), [['p_action', false], ['p_since', true], ['p_battle', true], ['p_held', true]]);
  assert.ok(cat.length > 300);
  assert.ok(!cat.some((c) => /^(admin_|lab_|play$|play_)/.test(c.fn)));
  const [bot] = ids(await boss.call('lab_spawn', { p_count: 1 }));
  const st = await boss.call('lab_peek', { p_bot: bot });
  assert.equal(st.character.name, 'Bot_001');
  assert.equal(await boss.call('is_admin'), true);
  await assert.rejects(boss.call('lab_peek', { p_bot: boss.heroId }), /not a test hero/);
  const id = await boss.call('lab_scenario_save', { p_name: 'Crowd', p_about: 'ten heroes beside me', p_steps: JSON.stringify([{ do: 'spawn', count: 10 }]) });
  await boss.call('lab_scenario_save', { p_name: 'Crowd', p_about: 'changed', p_steps: JSON.stringify([{ do: 'spawn', count: 12 }]) });
  const all = await boss.call('lab_scenarios');
  assert.equal(all.length, 1);
  assert.equal(all[0].about, 'changed');
  assert.equal(all[0].steps[0].count, 12);
  await boss.call('lab_scenario_delete', { p_id: id });
  assert.deepEqual(await boss.call('lab_scenarios'), []);
});

test('a requirement of 0 is never unmet, even for a hero with an attribute below zero', async () => {
  const p = await Player.create('Frostling');
  await sql(`update public.characters set race = 'hrim', level = 14, dex = 0 where id = $1`, [p.heroId]);
  const dex = (await sql(`select dex from public.char_stats($1)`, [p.heroId]))[0].dex;
  const item = (await sql(`select id from public.item_templates where slot = 'ring' and req_dex = 0 and req_str = 0 and req_agi = 0 and req_int = 0 and prof is null and min_level <= 14 limit 1`))[0].id;
  const [{ inv }] = await sql(`select public.roll_item($1, $2) as inv`, [p.heroId, item]);
  if (dex < 0) await p.call('equip_item', { p_inventory_id: inv });
  await sql(`update public.characters set dex = -50 where id = $1`, [p.heroId]);
  const [{ inv: inv2 }] = await sql(`select public.roll_item($1, $2) as inv`, [p.heroId, item]);
  await p.call('equip_item', { p_inventory_id: inv2 });
});

// Sieges: the warning, the breath between strikes and the muster are all clocks, so the lab's time skip (with the
// heroes' guilds) and its siege autopilot carry a whole siege, walls and land battle, in moments.
test('test heroes carry a whole siege: a ruler\'s land falls, a guild\'s land is fought for', async () => {
  await labOn();
  const boss = await admin();
  const kit = { level: 30, class: 'spread', role: 'auto', race: 'spread', side: 'duskmere', stats: 'auto', gear: 'auto', skills: 'auto', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' }, heal: true };
  const zone = (await sql(`select z.id from public.zones z where z.region = 'lisle_fens' order by z.id limit 1`))[0].id;
  const siege = async () => (await sql(`select status, extract(epoch from starts_at - now())::int as opens, extract(epoch from ends_at - now())::int as ends, garrison_hp, breached_at,
                                                extract(epoch from battle_at - now())::int as battle from public.sieges order by id desc limit 1`))[0];
  const army = async (name, guild, tag) => {
    const a = ids(await boss.call('lab_spawn', { p_count: 5, p_opts: { name, squad: name, set: kit } }));
    await boss.call('lab_as', { p_bots: [a[0]], p_fn: 'guild_found', p_args: { p_name: guild, p_tag: tag, p_motto: 'x' } });
    await boss.call('lab_as', { p_bots: [a[0]], p_fn: 'guild_settings', p_args: { p_motto: 'x', p_open: true, p_color: null } });
    await boss.call('lab_as', { p_bots: a.slice(1), p_fn: 'guild_request', p_args: { p_guild: '$first_guild' }, p_opts: { all: a } });
    await boss.call('lab_setup', { p_bots: a, p_set: { place: zone, heal: true } });
    return a;
  };
  const walls = async (who) => {
    for (let k = 0; k < 60; k++) {
      const did = await boss.call('lab_step', { p_bots: who, p_mode: { siege: true } });
      if (!did.length) return k;
      await boss.call('lab_warp', { p_ids: who, p_secs: 61 });
    }
    return 60;
  };

  // 1. a land held by a world ruler
  const rams = await army('Ram', 'Lab Rams', 'LRAM');
  const dec = await boss.call('lab_as', { p_bots: [rams[0]], p_fn: 'siege_declare', p_args: { p_region: '$self_region' } });
  assert.equal(dec[0].ok, true, dec[0].err);
  let s = await siege();
  // v0.33.0: no warning any more: the 30 minute encirclement starts at once
  assert.ok(s.opens <= 0 && s.opens >= -5, `opens ${s.opens}`);
  assert.ok(s.ends > 1790 && s.ends <= 1800, `ends ${s.ends}`);
  const first = await boss.call('lab_step', { p_bots: rams, p_mode: { siege: true } });
  assert.equal(first.length, 5);
  assert.match(first[0].did.join(), /struck the walls/);
  assert.deepEqual(await boss.call('lab_step', { p_bots: rams, p_mode: { siege: true } }), [], 'one strike a minute, quietly');
  await boss.call('lab_warp', { p_ids: rams, p_secs: 61 });
  assert.ok(await walls(rams) < 60);
  assert.equal((await siege()).status, 'won');
  assert.deepEqual((await sql(`select owner_kind, owner_name from public.regions where id = 'lisle_fens'`))[0], { owner_kind: 'guild', owner_name: 'Lab Rams' });

  // 2. another guild comes for it: defenders mend, the walls fall, the muster passes, the land battle is played out
  await boss.call('lab_warp', { p_ids: rams, p_secs: 24 * 3600 + 60, p_guild: true });      // the truce after the first siege
  await boss.call('lab_setup', { p_bots: rams, p_set: { heal: true } });
  const wolves = await army('Wolf', 'Lab Wolves', 'LWLF');
  // v0.32.9: a guild's land can only be besieged in an open war that claims it
  await sql(`with w as (insert into public.guild_wars (attacker, defender, claims, opens_at, ends_at, status)
               select (select id from public.guilds where tag = 'LWLF'), (select id from public.guilds where tag = 'LRAM'),
                      array['lisle_fens'], now(), now() + interval '7 days', 'open' returning id, attacker, defender)
             insert into public.war_sides (war_id, guild_id, side, joined_at)
             select id, attacker, 'a', now() from w union all select id, defender, 'd', now() from w`);
  const dec2 = await boss.call('lab_as', { p_bots: [wolves[0]], p_fn: 'siege_declare', p_args: { p_region: 'lisle_fens' } });
  assert.equal(dec2[0].ok, true, dec2[0].err);
  const mend = await boss.call('lab_step', { p_bots: rams.slice(0, 2), p_mode: { siege: true } });
  assert.match(mend.map((r) => r.did.join()).join(), /mended the walls/);
  assert.ok(await walls(wolves) < 60);
  s = await siege();
  assert.equal(s.status, 'pending');
  assert.ok(s.breached_at, 'the walls are down');
  // v0.33.0: the battle waits for minute 30 of the encirclement
  await boss.call('lab_warp', { p_ids: wolves, p_secs: Math.max(0, s.ends) + 30, p_guild: true });
  await boss.call('lab_as', { p_bots: [wolves[0]], p_fn: 'siege_state', p_args: {} });
  const field = (await sql(`select side_a, side_b from public.pvp_fights where kind = 'siege' and status = 'active'`))[0];
  assert.ok(field, 'the battle for the land has begun');
  assert.equal(field.side_a.length + field.side_b.length, 10, 'both guilds stand in it');
  const all = [...wolves, ...rams];
  let turns = 0;
  await turnClock(0);
  for (let k = 0; k < 400 && (await siege()).status === 'pending'; k++) {
    turns += (await boss.call('lab_step', { p_bots: all, p_mode: { duel: true } })).length;
  }
  assert.ok(turns > 5, `${turns} turns taken`);
  assert.match((await siege()).status, /^(won|failed)$/);
});

// Found on the test server: the first admin there was a fresh level 1 hero with no side, "side: 'mine'" gave the
// heroes none, and none of them could found a guild.
test('"my side" still gives the heroes a side when the admin has none', async () => {
  await labOn();
  const boss = await admin();
  assert.equal((await sql(`select side from public.characters where user_id = $1`, [boss.userId]))[0].side, null);
  const made = await boss.call('lab_spawn', { p_count: 2, p_opts: { set: { level: 30, side: 'mine', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' } } } });
  assert.equal(made[0].ok, true, made[0].err);
  const sides = await sql(`select distinct side from public.characters where id = any ($1)`, [ids(made)]);
  assert.equal(sides.length, 1);
  assert.ok(sides[0].side, 'they share one side');
  // and a level 1 hero asked for a subclass "if it can have one" is made without a complaint
  const young = await boss.call('lab_spawn', { p_count: 1, p_opts: { set: { level: 1, class: 'spread', role: 'auto', spec: 'auto', stats: 'auto', gear: 'auto', skills: 'auto' } } });
  assert.equal(young[0].ok, true, young[0].err);
  const found = await boss.call('lab_as', { p_bots: [made[0].id], p_fn: 'guild_found', p_args: { p_name: 'Sideless Few', p_tag: 'SIDE', p_motto: 'x' } });
  assert.equal(found[0].ok, true, found[0].err);
  await boss.call('lab_as', { p_bots: [made[0].id], p_fn: 'guild_settings', p_args: { p_motto: 'x', p_open: true, p_color: null } });
  const join = await boss.call('lab_as', { p_bots: [made[1].id], p_fn: 'guild_request', p_args: { p_guild: '$first_guild' }, p_opts: { all: ids(made) } });
  assert.equal(join[0].ok, true, join[0].err);
});

// ---- v0.31.6 (migration 0225): life on the server, chat lines, ordinary names --------------------------------
/** What cron does: no request, no signed-in user. */
async function serverTurn(bots) {
  await sql(`update public.lab_bots set live_next = now() where character_id = any ($1) and live is not null`, [bots]);
  await sql(`select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '', true)`);
  return (await sql(`select public.lab_live_tick() as n`))[0].n;
}

test('heroes told to live on the server take their turns with no admin and no browser', async () => {
  await labOn();
  const boss = await admin();
  const player = await Player.create('Onlooker');
  await boss.moveTo('mossy_hollow');
  const made = await boss.call('lab_spawn', { p_count: 3, p_opts: { squad: 'res', natural: true, set: { level: 14, class: 'spread', role: 'auto', stats: 'auto', gear: 'auto', skills: 'auto', heal: true } } });
  const bots = ids(made);
  for (const m of made) assert.match(m.name, /^[A-Z][A-Za-z]+[0-9]{0,2}$/, m.name);
  assert.equal(await serverTurn(bots), 0, 'nobody lives yet');
  await assert.rejects(player.call('lab_live_set', { p_bots: bots, p_mode: {} }), /Admins only/);
  for (const [fn, args] of [['lab_live_tick', { p_max: 5 }], ['lab_live_one', { b: null }], ['lab_say', { p_bot: null, p_hero: null, p_free: true }], ['lab_step_core', { p_bots: bots, p_mode: {} }], ['lab_name', {}]]) {
    await assert.rejects(player.call(fn, args), /permission denied/, fn);
  }
  assert.equal(await boss.call('lab_live_set', { p_bots: bots, p_mode: { wander: false, chat: 'off', langs: ['ua', 'xx'] } }), 3);
  const rows = await sql(`select live, lang from public.lab_bots where character_id = any ($1)`, [bots]);
  assert.deepEqual(rows[0].live, { hunt: true, wander: false, answer: true, duels: false, chat: 'off' });
  assert.deepEqual([...new Set(rows.map((r) => r.lang))], ['ua'], 'only languages that have lines');
  assert.equal(await serverTurn(bots), 3);
  let list = (await boss.call('lab_list')).filter((b) => bots.includes(b.id));
  for (const b of list) {
    assert.ok(b.fight, `${b.name} started a fight: ${b.live_did}`);
    assert.match(b.live_did, /^attacked /);
    assert.ok(b.live_at && b.seen_at);
  }
  assert.equal((await sql(`select count(*)::int as n from public.lab_bots where character_id = any ($1) and live_next > now()`, [bots]))[0].n, 3, 'the next turn is in the future');
  // they are "online" for players, by name
  assert.deepEqual(await player.call('online_now'), made.map((m) => m.name).sort());
  assert.equal((await boss.call('lab_info')).life.living, 3);
  // turn by turn the fights are fought to the end
  let won = 0;
  for (let k = 0; k < 80 && !won; k++) {
    await serverTurn(bots);
    won = (await sql(`select count(*)::int as n from public.battles where character_id = any ($1) and status = 'won'`, [bots]))[0].n;
  }
  assert.ok(won > 0, 'a fight was won');
  // once a monster allows Auto-Battle (enough wins against it), an idle hero starts it instead of a fight by hand
  const one = bots[0];
  await sql(`update public.battles set status = 'fled' where character_id = $1 and status = 'active'`, [one]);
  await sql(`update public.characters set action = null, action_ends_at = null, auto_monster = null, hp = 99999 where id = $1`, [one]);
  await sql(`insert into public.monster_records (character_id, monster_id, kills)
             select $1, m.id, 50 from public.monsters m where m.zone_id = 'mossy_hollow' and m.kind = 'normal'
             on conflict (character_id, monster_id) do update set kills = 50`, [one]);
  await serverTurn([one]);
  const [auto] = await sql(`select c.auto_monster, b.live_did from public.characters c join public.lab_bots b on b.character_id = c.id where c.id = $1`, [one]);
  assert.ok(auto.auto_monster, auto.live_did);
  assert.match(auto.live_did, /started Auto-Battle on /);
  // stopping: no more turns, no longer online
  assert.equal(await boss.call('lab_live_set', { p_bots: bots, p_mode: null }), 3);
  assert.equal(await serverTurn(bots), 0);
  assert.deepEqual(await player.call('online_now'), []);
  // with the lab switched off nothing lives
  await boss.call('lab_live_set', { p_bots: bots, p_mode: {} });
  await sql(`update public.lab_switch set enabled = false`);
  assert.equal(await serverTurn(bots), 0);
});

test('living heroes walk to neighbouring places of their level and answer invitations, but not duels unless told', async () => {
  await labOn();
  const boss = await admin();
  await boss.moveTo('hearthmoor');
  const made = await boss.call('lab_spawn', { p_count: 2, p_opts: { set: { level: 14, heal: true } } });
  const bots = ids(made);
  await boss.call('lab_live_set', { p_bots: bots, p_mode: { hunt: false, wander: true, chat: 'off' } });
  let away = 0;
  for (let k = 0; k < 30 && away < 2; k++) {
    await serverTurn(bots);
    away = (await sql(`select count(*)::int as n from public.characters where id = any ($1) and action = 'travel'`, [bots]))[0].n;
  }
  assert.equal(away, 2, 'both set out');
  const roads = await sql(`select c.action_zone, z.dungeon, z.min_level from public.characters c join public.zones z on z.id = c.action_zone where c.id = any ($1)`, [bots]);
  for (const r of roads) { assert.equal(r.dungeon, null); assert.ok(r.min_level <= 14); }
  // the road ends by the hero's own heartbeat on a later turn
  await sql(`update public.characters set action_ends_at = now() - interval '1 second', action_started_at = now() - interval '5 minutes' where id = any ($1)`, [bots]);
  await boss.call('lab_live_set', { p_bots: bots, p_mode: { hunt: false, wander: false, chat: 'off' } });
  await serverTurn(bots);
  const there = await sql(`select location, action from public.characters where id = any ($1)`, [bots]);
  for (const h of there) { assert.notEqual(h.location, 'hearthmoor'); assert.equal(h.action, null); }
  // a party invitation is accepted on the next turn; a duel challenge waits
  await boss.moveTo(there[0].location);
  await sql(`update public.characters set location = $2 where id = any ($1)`, [bots, there[0].location]);
  await boss.call('party_invite_id', { p_char: bots[0] });
  await boss.call('pvp_challenge', { p_target: bots[1], p_stake: 0 });
  await serverTurn(bots);
  assert.equal((await sql(`select count(*)::int as n from public.party_members where character_id = $1`, [bots[0]]))[0].n, 1);
  assert.equal((await sql(`select status from public.pvp_fights where target = $1`, [bots[1]]))[0].status, 'pending');
  await boss.call('lab_live_set', { p_bots: [bots[1]], p_mode: { hunt: false, wander: false, duels: true, chat: 'off' } });
  await serverTurn([bots[1]]);
  assert.notEqual((await sql(`select status from public.pvp_fights where target = $1`, [bots[1]]))[0].status, 'pending');
});

test('test heroes speak lines from the list, rarely: one hero, one place and Global each have their waiting time', async () => {
  await labOn();
  const boss = await admin();
  await boss.moveTo('mossy_hollow');
  const made = await boss.call('lab_spawn', { p_count: 4, p_opts: { set: { level: 10 } } });
  const bots = ids(made);
  const said = (rows) => rows.flatMap((r) => r.did).filter((d) => d.startsWith('said'));
  const globals = async () => (await sql(`select m.body from public.chat_messages m where m.character_id = any ($1) order by m.id`, [bots])).map((r) => r.body);
  // nobody else stands here (an admin's own seen_at is old): they speak in Global, and only one line fits in five minutes
  await sql(`update public.characters set seen_at = now() - interval '1 hour' where id = $1`, [boss.heroId]);
  const first = said(await boss.call('lab_step', { p_bots: bots, p_mode: { chat: 1 } }));
  assert.equal(first.length, 1, first.join(' | '));
  assert.equal((await globals()).length, 1);
  assert.deepEqual(said(await boss.call('lab_step', { p_bots: bots, p_mode: { chat: 1 } })), [], 'too soon for Global');
  // the line is one from the list (its {place} and {monster} filled in)
  const [line] = await globals();
  assert.ok(!/[{}]/.test(line), line);
  assert.equal((await sql(`select count(*)::int as n from public.lab_phrases where used_at is not null`))[0].n, 1);
  // Global is free again, but the hero who spoke stays silent for its own 25 minutes
  await sql(`update public.lab_switch set said_global_at = now() - interval '10 minutes'`);
  const [speaker] = await sql(`select character_id from public.lab_bots where said_at is not null`);
  assert.deepEqual(said(await boss.call('lab_step', { p_bots: [speaker.character_id], p_mode: { chat: 1 } })), []);
  // a real player stands here now: most lines go to Location chat, one per place in three minutes
  const guest = await Player.create('Listener');
  await guest.moveTo('mossy_hollow');
  await sql(`update public.characters set seen_at = now() where id = $1`, [guest.heroId]);
  let here = 0;
  for (let k = 0; k < 12 && !here; k++) {
    await sql(`update public.lab_bots set said_at = null where character_id = any ($1)`, [bots]);
    await sql(`update public.lab_switch set said_global_at = null`);
    await boss.call('lab_step', { p_bots: bots, p_mode: { chat: 1 } });
    here = (await sql(`select count(*)::int as n from public.place_chat where zone = 'mossy_hollow'`))[0].n;
  }
  assert.equal(here, 1, 'one line in the place, then the place waits');
  // chat load tests skip the waiting times (the game's own two seconds between a hero's lines still hold)
  await sql(`update public.characters set last_chat_at = null where id = any ($1)`, [bots]);
  const free = said(await boss.call('lab_step', { p_bots: bots, p_mode: { chat: 1, chat_free: true } }));
  assert.equal(free.length, 4);
  // Ukrainian speakers get Ukrainian lines
  await boss.call('lab_live_set', { p_bots: bots, p_mode: { langs: ['ua'], chat: 'off' } });
  await sql(`delete from public.chat_messages where character_id = any ($1)`, [bots]);
  await sql(`delete from public.place_chat`);
  await sql(`update public.characters set seen_at = now() - interval '1 hour' where id = $1`, [guest.heroId]);
  await sql(`update public.characters set last_chat_at = null where id = any ($1)`, [bots]);
  await boss.call('lab_step', { p_bots: bots, p_mode: { chat: 1, chat_free: true } });
  assert.equal((await globals()).length, 4);
  for (const l of await globals()) assert.match(l, /[а-яіїєґ]/i, l);
});

test('admins keep the list of chat lines and the pace; players do not', async () => {
  await labOn();
  const boss = await admin();
  const player = await Player.create('Curious');
  const before = await boss.call('lab_phrases_list');
  assert.ok(before.filter((p) => p.lang === 'en').length >= 100 && before.filter((p) => p.lang === 'ua').length >= 80, `${before.length} lines`);
  assert.equal(await boss.call('lab_phrases_add', { p_lang: 'en', p_kind: 'city', p_scope: 'place', p_lines: ['  a brand new line  ', '', 'a brand new line', 'second new line'] }), 2);
  const mine = (await boss.call('lab_phrases_list')).filter((p) => p.body.includes('new line'));
  assert.deepEqual(mine.map((p) => [p.kind, p.scope, p.body]), [['city', 'place', 'a brand new line'], ['city', 'place', 'second new line']]);
  assert.equal(await boss.call('lab_phrases_del', { p_ids: mine.map((p) => p.id) }), 2);
  const life = (await boss.call('lab_live_config', { p: { live_batch: 5000, chat_gap_global: 1, chat_gap_hero: 600 } })).life;
  assert.deepEqual([life.live_batch, life.chat_gap_global, life.chat_gap_place, life.chat_gap_hero], [300, 10, 180, 600]);
  for (const [fn, args] of [['lab_phrases_list', {}], ['lab_phrases_add', { p_lang: 'en', p_kind: 'any', p_scope: 'both', p_lines: ['x'] }], ['lab_phrases_del', { p_ids: [1] }],
    ['lab_live_config', { p: {} }], ['lab_live_poke', { p_bots: [] }]]) {
    await assert.rejects(player.call(fn, args), /Admins only/, fn);
  }
  assert.deepEqual(await player.call('online_now'), []);
});

// ---- v0.41.5 (migration 0320): the test heroes leave room on a small server ----------------------------------
test('test heroes rest after a slow round and step aside when the server has just been busy', async () => {
  const wait = async (set) => { await sql(`update public.lab_switch set ${set}`); return (await sql('select public.lab_live_wait() as w'))[0].w; };
  assert.equal(await wait('live_began_at = null, live_ms = null'), null, 'the first round ever');
  assert.equal(await wait(`live_began_at = now() - interval '3 minutes', live_ms = 900`), null);
  assert.equal(await wait(`live_began_at = now() - interval '3 minutes', live_ms = 10001`), 'slow');
  assert.equal(await wait(`live_began_at = now() - interval '3 minutes', live_ms = null`), 'slow', 'a round that never ended');
  assert.equal(await wait(`live_began_at = now() - interval '11 minutes', live_ms = null`), null);
  const def = (await sql(`select pg_get_functiondef('public.lab_live_run()'::regprocedure) as d`))[0].d;
  assert.ok(def.indexOf('lab_live_wait') > 0 && def.indexOf('lab_live_wait') < def.indexOf('lab_live_tick'));
  const player = await Player.create('Nosy');
  await assert.rejects(player.call('lab_live_wait'), /permission denied/);
});
