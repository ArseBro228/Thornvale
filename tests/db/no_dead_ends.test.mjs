// v0.40.0: whatever a hero can begin can be finished, and what a player should know reaches them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const set = (p, s, a = []) => sql(`update public.characters set ${s} where id = $1`, [p.heroId, ...a]);
const cq = (p, id) => one(`select * from public.character_quests where character_id = $1 and quest_id = $2`, [p.heroId, id]);
const give = (p, id, status, progress = 0, done = 0) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, times_done)
  values ($1, $2, $3, $4, now(), $5) on conflict (character_id, quest_id) do update set status = excluded.status, progress = excluded.progress, times_done = excluded.times_done`, [p.heroId, id, status, progress, done]);
const log = (p, kinds) => sql(`select kind, body from public.adventure_log where character_id = $1 and ($2::text[] is null or kind = any($2)) order by id desc`, [p.heroId, kinds ?? null]);
const settle = () => sql(`select id, public.isle_quests_settle(id) n from public.characters where side is not null`);

test('the ship pays finished isle quests and strikes out the others; the mainland keeps its own', async () => {
  const p = await Player.create('Leaver');
  await set(p, `level = 8, xp = 0, city_spot = 'hm_harbour'`);
  await give(p, 'story_moot', 'claimed', 1, 1);
  await p.call('accept_quest', { p_id: 'story_banner' });
  await give(p, 'cap_wolves', 'ready', 8);
  await give(p, 'wren_ghouls', 'active', 3);
  await give(p, 'mag_toads', 'active', 1, 2);
  await give(p, 'mag_fen', 'active', 1);
  const pay = await one(`select reward_gold g, title from public.quests where id = 'cap_wolves'`);
  const before = await p.hero();
  await p.call('choose_side', { p_side: 'sunreach' });
  const h = await p.hero();
  assert.equal(h.location, 'aurelis');
  assert.equal((await cq(p, 'cap_wolves')).status, 'claimed');
  assert.ok(Number(h.gold) >= Number(before.gold) + pay.g);
  assert.equal((await log(p, ['level'])).filter((l) => l.body.startsWith(`Quest done: ${pay.title}.`)).length, 1);
  assert.equal(await cq(p, 'wren_ghouls'), undefined);
  assert.equal((await cq(p, 'mag_toads')).status, 'claimed', 'one done before stays done');
  assert.equal((await cq(p, 'mag_fen')).status, 'active', 'a task of the mainland stays');
  assert.equal((await one(`select count(*)::int n from public.character_quests cq join public.quests q on q.id = cq.quest_id
     where cq.character_id = $1 and cq.status in ('active', 'ready') and public.isle_giver(q)`, [p.heroId])).n, 0);
  // Asked again, nothing is paid twice.
  await settle();
  assert.equal((await p.hero()).gold, h.gold);
});

test('heroes who sailed long ago are paid once, with a full bag too', async () => {
  const p = await Player.create('Sailedlong');
  await set(p, `level = 9, side = 'ashcross', location = 'ashcross', city_spot = null`);
  const item = await one(`select id from public.quests q where public.isle_giver(q) and reward_item is not null order by sort limit 1`);
  await give(p, item.id, 'ready', 99);
  await give(p, 'story_deep', 'active', 0);
  await sql(`insert into public.inventory (character_id, item_id) select $1, 'briar_crown' from generate_series(1, public.bag_capacity($1))`, [p.heroId]);
  await settle();
  assert.equal((await cq(p, item.id)).status, 'claimed');
  assert.equal(await cq(p, 'story_deep'), undefined);
});

test('a finished quest can be given up', async () => {
  const p = await Player.create('Giver');
  await give(p, 'cap_rats', 'ready', 6);
  await p.call('abandon_quest', { p_id: 'cap_rats' });
  assert.equal(await cq(p, 'cap_rats'), undefined);
  await give(p, 'cap_rats', 'ready', 6, 1);
  await p.call('abandon_quest', { p_id: 'cap_rats' });
  assert.equal((await cq(p, 'cap_rats')).status, 'claimed');
});

test('no quest is given on the isle for a deed beyond the sea', async () => {
  const bad = await sql(`select q.id from public.quests q
    left join public.zones z on z.id = case when q.kind = 'zone' then q.target else (select m.zone_id from public.monsters m where m.id = q.target) end
   where q.kind in ('kill', 'zone', 'land') and coalesce(q.max_level, 999) > 0
     and (public.isle_giver(q) or (q.npc = 'board' and q.land is not null and public.on_isle(q.land)))
     and not public.on_isle(case when q.kind = 'land' then q.target else z.region end)`);
  assert.deepEqual(bad.map((r) => r.id), []);
});

test('the letters of Hearthmoor hang on the boards near their places, once for each hero', async () => {
  const p = await Player.create('Lettered');
  await set(p, `level = 30, side = 'sunreach'`);
  const qs = await sql(`select q.*, z.region from public.quests q join public.zones z on z.id = case when q.kind = 'zone' then q.target else (select zone_id from public.monsters where id = q.target) end
    where q.intro like 'A letter from %of Hearthmoor:%' order by q.sort`);
  assert.equal(qs.length, 10);
  for (const q of qs) {
    assert.equal(q.npc, 'board'); assert.equal(q.requires, null); assert.equal(q.land, q.region, q.id);
    // A board on the same continent shows it to a hero of the right level.
    const at = await one(`select s.city, s.id from public.city_spots s join public.zones z on z.id = s.city
       where s.npc = 'board' and $1 = any(public.board_posts($2, 'sunreach', z.region)) order by s.city limit 1`, [q.id, q.min_level]);
    assert.ok(at, `${q.id} hangs somewhere`);
    await p.moveTo(at.city);
    await set(p, 'city_spot = $2', [at.id]);
    await p.call('accept_quest', { p_id: q.id });
    await sql(`update public.character_quests set status = 'ready', progress = $3 where character_id = $1 and quest_id = $2`, [p.heroId, q.id, q.need]);
    await p.call('claim_quest', { p_id: q.id });
    await assert.rejects(p.call('accept_quest', { p_id: q.id }));
  }
});

test('a trial is won on the mainland by any monster near your level, by hand and with Auto-Battle', async () => {
  const p = await Player.create('Turncoat');
  const s = await one(`select id, city from public.city_spots where npc = 'ranger' and city <> 'hearthmoor' limit 1`);
  await set(p, `level = 20, class = 'warden', side = 'ashcross', gold = 100000`);
  await p.moveTo(s.city); await set(p, 'city_spot = $2', [s.id]);
  await p.call('accept_quest', { p_id: 'init_ranger' });
  const near = await one(`select id, zone_id from public.monsters where kind = 'normal' and level = 15 order by id limit 1`);
  const low = await one(`select id, zone_id from public.monsters where kind = 'normal' and level = 14 order by id limit 1`);
  const win = async (m) => sql(`with b as (select (public.battle_new($1, $2, 'manual')).id) select id from b`, [p.heroId, m.id])
    .then(([b]) => sql(`update public.battles set status = 'won', ended_at = now() where id = $1`, [b.id]));
  await win(low);
  assert.equal((await cq(p, 'init_ranger')).progress, 0, 'too easy');
  await win(near);
  assert.equal((await cq(p, 'init_ranger')).progress, 1);
  // Auto-Battle, closed and open
  await sql(`select public.kill_credit($1, $2::jsonb, $3)`, [p.heroId, JSON.stringify({ [near.id]: 1, [low.id]: 5 }), near.zone_id]);
  assert.equal((await cq(p, 'init_ranger')).progress, 2);
  await win(near);
  assert.equal((await cq(p, 'init_ranger')).status, 'ready');
  const cost = Number((await p.hero()).gold);
  await p.call('claim_quest', { p_id: 'init_ranger' });
  assert.equal((await p.hero()).class, 'ranger');
  assert.ok(cost >= Number((await p.hero()).gold));
});

test('on the isle a trial still asks for the Hollow', async () => {
  const p = await Player.create('Islander');
  await set(p, 'level = 5');
  assert.equal((await one(`select public.trial_level(null, 5) l`)).l, null);
  await give(p, 'init_ranger', 'active', 0);
  const m = await one(`select m.id from public.monsters m join public.zones z on z.id = m.zone_id where m.kind = 'normal' and m.id <> 'thornrat' and public.on_isle(z.region) and z.id <> 'mossy_hollow' limit 1`);
  await sql(`with b as (select (public.battle_new($1, $2, 'manual')).id) select id from b`, [p.heroId, m.id])
    .then(([b]) => sql(`update public.battles set status = 'won', ended_at = now() where id = $1`, [b.id]));
  assert.equal((await cq(p, 'init_ranger')).progress, 0);
});

// ---- The Briar King -------------------------------------------------------------------------------

const boss = () => one('select * from public.world_boss');
const struck = (p, dmg, hits, days = 0) => sql(`insert into public.boss_damage (generation, character_id, name, damage, hits, last_at)
  select generation, $1, 'x', $2, $3, now() - make_interval(days => $4) from public.world_boss
  on conflict (generation, character_id) do update set damage = $2, hits = $3, last_at = excluded.last_at`, [p.heroId, dmg, hits, days]);

test('the king wakes with health for those who struck him lately', async () => {
  await sql(`delete from public.boss_damage where true`);
  assert.equal(Number((await one('select public.boss_health() h')).h), 6000);
  const a = await Player.create('Kinglow'), b = await Player.create('Kinghigh');
  await set(a, 'level = 5'); await set(b, 'level = 70');
  await struck(b, 100, 5, 4);
  await struck(a, 100, 5);
  const low = Number((await one('select public.boss_health() h')).h);
  assert.ok(low > 6000 && low < 30000, `for a hero of level 5 alone: ${low}`);
  await struck(b, 100, 40);
  const high = Number((await one('select public.boss_health() h')).h);
  const { s, n } = await one('select public.boss_strike(70) s, public.boss_strikes(70) n');
  assert.ok(high >= s * n && high < s * (n + 2), `${high}`);
});

test('a king too strong for those who are left shrinks once a day, wounds and all', async () => {
  await sql(`delete from public.boss_damage where true`);
  await sql(`update public.world_boss set max_hp = 4000000, hp = 1000000, fitted_at = now() - interval '2 hours'`);
  const p = await Player.create('Lonely');
  await set(p, 'level = 10');
  await struck(p, 10, 1);
  await p.call('attack_boss');
  assert.equal(Number((await boss()).max_hp), 4000000, 'not before a day has passed');
  await sql(`update public.world_boss set fitted_at = now() - interval '25 hours'`);
  await set(p, `last_boss_hit = null`);
  await p.call('attack_boss');
  const w = await boss();
  assert.ok(Number(w.max_hp) < 60000, `${w.max_hp}`);
  assert.ok(Number(w.hp) / Number(w.max_hp) < 0.26);
});

test('his gold and XP go by the level: never less than before, a few good fights for the high', async () => {
  const pay = async (l, s) => { const r = await one('select * from public.boss_pay($1, $2)', [l, s]); return [r.xp, r.gold]; };
  for (const l of [3, 5, 10]) for (const s of [0, 0.1, 0.5, 1]) {
    const [xp, gold] = await pay(l, s);
    assert.ok(xp >= 40 + Math.round(s * 2000) && gold >= 20 + Math.round(s * 800));
  }
  assert.deepEqual(await pay(5, 0.5), [1040, 420]);
  assert.deepEqual(await pay(70, 1), [8460, 1070]);
});

test('his fall pays everybody by their share and wakes the next one with the right health', async () => {
  await sql(`delete from public.boss_damage where true`);
  const a = await Player.create('Fella'), b = await Player.create('Fellb');
  await set(a, 'level = 5, gold = 0, xp = 0'); await set(b, 'level = 60, gold = 0, xp = 0');
  await sql(`delete from public.inventory where character_id = $1`, [b.heroId]);
  await sql(`update public.world_boss set max_hp = 10000, hp = 1, fitted_at = now()`);
  await struck(b, 9000, 3); await struck(a, 999, 3);      // what they did is what he is made of next
  await a.call('attack_boss');
  const [ga, gb] = [await a.hero(), await b.hero()];
  assert.equal(Number(ga.gold), 100);
  assert.ok(Number(gb.gold) >= 740);
  const w = await boss();
  assert.ok(Number(w.max_hp) >= 40 * 35 * 60 && Number(w.hp) === Number(w.max_hp), `${w.max_hp}`);
  const drop = await sql(`select t.* from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1`, [b.heroId]);
  assert.equal(drop.length, 1, 'the strongest always finds something');
  assert.ok(drop[0].min_level >= 55 && drop[0].min_level <= 60 && drop[0].rarity === 'rare', JSON.stringify(drop[0].id));
});

// ---- The journal and the time away -----------------------------------------------------------------

test('fights cannot push news out of the journal, nor news the fights', async () => {
  const p = await Player.create('Journal');
  await sql(`delete from public.adventure_log where character_id = $1`, [p.heroId]);
  await sql(`select public.write_log($1, 'trade', 'sold')`, [p.heroId]);
  await sql(`select public.write_log($1, 'win', 'w' || g) from generate_series(1, 80) g`, [p.heroId]);
  // v0.42.0: tidied by about every eighth line, so a few more than the 30 fights and 50 other lines may stand there
  const few = (n, least) => assert.ok(n >= least && n <= least + 8, `${n} lines instead of ${least} to ${least + 8}`);
  few((await log(p, ['win'])).length, 30);
  assert.equal((await log(p, ['trade'])).length, 1);
  await sql(`select public.write_log($1, 'info', 'i' || g) from generate_series(1, 80) g`, [p.heroId]);
  const all = await log(p);
  few(all.filter((l) => l.kind === 'win').length, 30);
  few(all.filter((l) => l.kind !== 'win').length, 50);
  assert.equal(all[0].body, 'i80');
  assert.ok(['w80', 'w79', 'w51'].every((b) => all.some((l) => l.body === b)), 'the newest ones stay');
  // an action that always writes a fight and a line of another kind: both kinds are tidied
  await sql(`select public.write_log($1, 'win', 'x' || g), public.write_log($1, 'info', 'y' || g) from generate_series(1, 100) g`, [p.heroId]);
  assert.ok((await log(p, ['win'])).length <= 46 && (await log(p, ['info', 'trade'])).length <= 66, 'neither kind grows for ever');
});

test('while_away tells what happened, for a while after coming back', async () => {
  const p = await Player.create('Absent');
  await p.call('sync');
  assert.equal(await p.call('while_away'), null, 'a hero who was never away');
  await sql(`update public.hero_visits set last_at = now() - interval '3 hours' where character_id = $1`, [p.heroId]);
  await sql(`select public.write_log($1, 'trade', 'Somebody bought your sword'), public.write_log($1, 'win', 'You beat a rat')`, [p.heroId]);
  await sql(`update public.adventure_log set created_at = now() - interval '1 hour' where character_id = $1`, [p.heroId]);
  await give(p, 'cap_rats', 'ready', 6);
  await p.call('sync');
  const a = await p.call('while_away');
  assert.ok(a.news.some((n) => n.body === 'Somebody bought your sword'));
  assert.ok(!a.news.some((n) => n.kind === 'win'));
  assert.equal(a.quests, 1); assert.equal(a.letters, 0); assert.equal(a.loan, null); assert.deepEqual(a.sieges, []);
  await p.call('sync');
  assert.ok(await p.call('while_away'), 'another sync does not end it');
  await sql(`update public.hero_visits set back_at = now() - interval '20 minutes' where character_id = $1`, [p.heroId]);
  assert.equal(await p.call('while_away'), null);
});

// ---- A call for help -------------------------------------------------------------------------------

test('a call reaches friends, guild and party, not strangers or blocked heroes; joining needs the place', async () => {
  const [a, friend, mate, blocked, stranger] = [await Player.create('Caller'), await Player.create('Myfriend'), await Player.create('Mymate'), await Player.create('Blockeda'), await Player.create('Strangera')];
  for (const p of [a, friend, mate, blocked, stranger]) await set(p, 'level = 10, seen_at = now()');
  await sql(`insert into public.friends (owner, friend) values ($1, $2), ($2, $1), ($1, $3), ($3, $1)`, [a.heroId, friend.heroId, blocked.heroId]);
  await sql(`insert into public.hero_blocks (owner, blocked) values ($1, $2)`, [blocked.heroId, a.heroId]);
  await set(a, 'gold = 1000000, level = 20'); 
  const g = await one(`insert into public.guilds (name, tag) values ('Helpers', 'HLP') returning id`);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader'), ($1, $3, 'member') on conflict do nothing`, [g.id, a.heroId, mate.heroId]);
  const m = await one(`select m.id, m.zone_id from public.monsters m where m.kind = 'normal' and m.zone_id = 'mossy_hollow' limit 1`);
  await a.moveTo(m.zone_id);
  await sql(`select public.battle_new($1, $2, 'manual')`, [a.heroId, m.id]);
  await set(a, `action = 'fight', action_zone = $2`, [m.zone_id]);
  await a.call('call_for_help');
  for (const p of [friend, mate]) {
    const [f] = await p.call('help_far');
    assert.equal(f.by, 'Caller'); assert.equal(f.zone, m.zone_id); assert.equal(f.here, false);
    await assert.rejects(p.call('join_fight', { p_fight: f.id }), /not where you stand/);
  }
  assert.deepEqual(await blocked.call('help_far'), []);
  assert.deepEqual(await stranger.call('help_far'), []);
  assert.deepEqual(await a.call('help_far'), []);
  await friend.moveTo(m.zone_id);
  const [f] = await friend.call('help_far');
  assert.equal(f.here, true);
  await friend.call('join_fight', { p_fight: f.id });
  assert.deepEqual(await friend.call('help_far'), [], 'gone once you are in it');
});

// ---- Forests, days, the admin panel ----------------------------------------------------------------

test('Worldthorn grows in three lands of level 70, each with a road and a place on the map', async () => {
  const f = await sql(`select z.*, (select count(*)::int from public.zone_paths p where z.id in (p.a, p.b)) roads,
     exists (select 1 from public.place_spots s where s.key = z.id) spot from public.zones z where z.gather = 'forest' and z.gather_tier = 15`);
  assert.equal(f.length, 3);
  for (const z of f) { assert.ok(z.roads > 0 && z.spot && z.min_level >= 70, z.id); }
  const p = await Player.create('Feller');
  await set(p, `level = 75, side = 'sunreach', gold = 1000000`);
  await p.moveTo(f[0].id);
  await p.call('gather', {}).catch((e) => assert.match(e.message, /axe|level|skill/i));
});

test('who played on a day, and the world once a day', async () => {
  const p = await Player.create('Daily');
  await p.call('sync');
  assert.equal((await one(`select count(*)::int n from public.hero_days where character_id = $1`, [p.heroId])).n, 1);
  await sql(`delete from public.world_days where true`);
  await sql(`insert into public.hero_days select (now() at time zone 'utc')::date - 1, $1, 1`, [p.heroId]);
  assert.equal((await one('select public.world_day_note() r')).r, true);
  assert.equal((await one('select public.world_day_note() r')).r, false);
  const w = await one(`select * from public.world_days`);
  assert.ok(w.active >= 1 && w.heroes >= 1 && Number(w.gold_purse) >= 0);
  assert.ok((await one(`select public.tick_parts()::text t`)).t.includes('world_day_note'), 'the minute writes it');
});

test('admin_stats is for admins, and counts who came back', async () => {
  const p = await Player.create('Nosy');
  await assert.rejects(p.call('admin_stats'), /Admins only/);
  assert.equal((await one(`select has_function_privilege('anon', 'public.admin_stats()', 'execute') r`)).r, false);
});

test('admin_stats: numbers', async () => {
  const a = await Player.create('Statboss'), old = await Player.create('Oldtimer');
  await sql(`insert into public.admins (user_id) values ($1)`, [a.userId]);
  await set(old, `created_at = now() - interval '40 days', level = 23`);
  await sql(`insert into public.hero_days select (now() at time zone 'utc')::date - 30, $1, 9`, [old.heroId]);
  await set(old, `seen_at = now() - interval '30 days'`);
  const s = await a.call('admin_stats');
  const w = s.weeks.find((x) => x.of30 > 0);
  assert.ok(w.d1 >= 1 && w.d7 >= 1 && w.d30 >= 0);
  assert.ok(s.story.length >= 15 && s.levels.some((l) => l.lo === 20) && s.classes.length >= 1);
  assert.ok(Array.isArray(s.days) && Array.isArray(s.gone) && Array.isArray(s.steward));
});
