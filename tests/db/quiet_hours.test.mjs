// v0.42.0 (migration 0323): what is kept, and what the minute looks at. The test heroes are in lab_heartbeat.test.mjs, the notes of the minute in minute_run.test.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql, Player, clime } from './helpers.mjs';

useDb();

const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];
const ago = (days) => `now() - interval '${days} days'`;

test('a fight older than three days keeps its line in the history, not its report', async () => {
  const p = await Player.create('Oldfight');
  const fight = (days, status = 'won') => one(`insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, status, hero_hp, hero_max_hp, monster_hp, monster_max_hp, turn, xp, hero, log, m_state, h_state, started_at, ended_at)
    values ($1, 'thornrat', 'Thornrat', 3, 1, 'manual', '${status}', 5, 9, 0, 9, 7, 12, '{"name": "Oldfight"}', '[{"t": 1, "text": "You hit."}]', '{"a": 1}', '{"b": 2}', ${ago(days)}, ${status === 'active' ? 'null' : ago(days)}) returning id::int`, [p.heroId]);
  const old = await fight(4), young = await fight(2), running = await fight(5, 'active');
  // what a fight gets when it begins stays out of the way: put the reports back in
  await sql(`update public.battles set log = '[{"t": 1, "text": "You hit."}]', hero = '{"name": "Oldfight"}' where id = any ($1)`, [[old, young, running]]);
  assert.equal((await one('select public.retention_sweep()')).fight_reports, 1);
  const list = await p.call('battles_recent', { p_limit: 15 });
  const [a, b] = [list.find((x) => x.id === old), list.find((x) => x.id === young)];
  assert.deepEqual([a.monster_name, a.status, a.turn, a.xp, a.log, a.hero_hp], ['Thornrat', 'won', 7, 12, [], 5]);
  assert.equal(b.log.length, 1);
  assert.equal(await one('select jsonb_array_length(log) from public.battles where id = $1', [running]), 1, 'a fight that still runs is never touched');
  assert.equal((await one('select public.retention_sweep()')).fight_reports, undefined, 'done once');
});

test('sieges, wars and the damage done to earlier world bosses go 90 days after they are over', async () => {
  const p = await Player.create('Oldwar');
  const guild = (name, tag) => one(`insert into public.guilds (name, tag, side) values ($1, $2, 'kaldmark') returning id`, [name, tag]);
  const a = await guild('Oldwar One', 'OWA'), b = await guild('Oldwar Two', 'OWB');
  const lands = (await sql(`select id from public.regions where open and not water order by id limit 3`)).map((r) => r.id);
  const siege = async (land, status, days) => {
    const id = await one(`insert into public.sieges (region, attacker_name, attacker_tag, attacker_color, defender_kind, starts_at, ends_at, garrison_max, garrison_hp, status, resolved_at)
      values ($1, 'x', 'X', '#fff', 'lord', ${ago(days)}, ${ago(days)}, 1, 1, $2, ${status === 'pending' ? 'null' : ago(days)}) returning id::int`, [land, status]);
    await sql(`insert into public.siege_actions (siege_id, character_id, name, side) values ($1, $2, 'Oldwar', 'attack')`, [id, p.heroId]);
    return id;
  };
  const sieges = [await siege(lands[0], 'won', 95), await siege(lands[1], 'failed', 80), await siege(lands[2], 'pending', 95)];
  const war = async (status, days) => {
    const id = await one(`insert into public.guild_wars (attacker, defender, claims, opens_at, ends_at, status, ended_at) values ($1, $2, '{}', ${ago(days)}, ${ago(days)}, $3, ${status === 'ended' ? ago(days) : 'null'}) returning id::int`, [a, b, status]);
    await sql(`insert into public.war_events (war_id, side, kind) values ($1, 'a', 'kill')`, [id]);
    await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) values ($1, $2, 'a', now())`, [id, a]);
    return id;
  };
  const wars = [await war('ended', 95), await war('ended', 80), await war('open', 95)];
  const gen = await one('select generation from public.world_boss');
  const dmg = (g, days) => sql(`insert into public.boss_damage (generation, character_id, name, damage, hits, last_at) values ($1, $2, 'Oldwar', 5, 1, ${ago(days)}) on conflict (generation, character_id) do update set last_at = excluded.last_at`, [g, p.heroId]);
  await dmg(gen, 200); await dmg(gen - 1, 95); await dmg(gen - 2, 80);
  await sql(`insert into public.languages (code, name, native) values ('xq', 'Test', 'Test') on conflict do nothing`);
  await sql(`insert into public.translations_gone (lang, section, key, at) values ('xq', 'ui', 'long ago', ${ago(181)}), ('xq', 'ui', 'lately', ${ago(170)})`);
  const o = await one('select public.retention_sweep()');
  assert.deepEqual([o.sieges, o.wars, o.boss_damage, o.words_gone], [1, 1, 1, 1], JSON.stringify(o));
  const left = async (t, ids) => (await sql(`select id::int from public.${t} where id = any ($1) order by id`, [ids])).map((r) => r.id);
  assert.deepEqual(await left('sieges', sieges), sieges.slice(1));
  assert.deepEqual(await left('guild_wars', wars), wars.slice(1));
  assert.equal(await one('select count(*)::int from public.siege_actions where siege_id = any ($1)', [sieges]), 2);
  assert.equal(await one('select count(*)::int from public.war_events where war_id = any ($1)', [wars]), 2);
  assert.deepEqual((await sql('select generation from public.boss_damage where character_id = $1 order by 1', [p.heroId])).map((r) => r.generation), [gen - 2, gen], 'the boss that stands now keeps all of its damage');
});

test('the English of a translation is stored only where it is not the key, and everybody reads the same as before', async () => {
  const boss = await Player.create('Wordy');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await sql(`insert into public.languages (code, name, native, published) values ('xq', 'Test', 'Test', true) on conflict do nothing`);
  const rows = [{ s: 'ui', k: 'Quiet hours', t: 'Тихі години' }, { s: 'content', k: 'Old Mill', t: 'Старий млин', src: 'Old Mill' }, { s: 'code', k: 'e_quiet', t: 'Тихо, {0}', src: 'Quiet, {0}' }];
  assert.equal((await boss.call('admin_tr_set', { p_lang: 'xq', p_rows: JSON.stringify(rows) })).saved, 3);
  const stored = Object.fromEntries((await sql(`select key, source from public.translations where lang = 'xq'`)).map((r) => [r.key, r.source]));
  assert.deepEqual(stored, { 'Quiet hours': null, 'Old Mill': null, e_quiet: 'Quiet, {0}' });
  assert.deepEqual((await boss.call('admin_tr_rows', { p_lang: 'xq' })).map((r) => [r.k, r.src]).sort(), [['Old Mill', 'Old Mill'], ['Quiet hours', 'Quiet hours'], ['e_quiet', 'Quiet, {0}']]);
  const d = await boss.call('tr_dict', { p_lang: 'xq' });
  assert.deepEqual([d.ui, d.content, d.code], [{ 'Quiet hours': 'Тихі години' }, { 'Old Mill': 'Старий млин' }, { e_quiet: ['Тихо, {0}', 'Quiet, {0}'] }]);
  // the same text once more is nothing new: no player loads it again
  await sql(`update public.translations set updated_at = now() - interval '9 days' where lang = 'xq'`);
  assert.equal((await boss.call('admin_tr_set', { p_lang: 'xq', p_rows: JSON.stringify(rows) })).saved, 0);
  await sql(`update public.translations set source = key where lang = 'xq' and section = 'ui'`);
  assert.equal(await one(`select count(*)::int from public.translations where lang = 'xq' and updated_at > now() - interval '8 days'`), 0);
  await sql(`update public.translations set text = 'Година тиші' where lang = 'xq' and section = 'ui'`);
  assert.equal(await one(`select count(*)::int from public.translations where lang = 'xq' and updated_at > now() - interval '8 days'`), 1);
});

test('tidying up the second copies that are there already changes nothing for anybody (docs/RELEASES.md, Storage)', async () => {
  const boss = await Player.create('Tidy');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  const lang = await one('select lang from public.translations where source = key group by lang order by count(*) desc limit 1');
  assert.ok(lang, 'the old rows are still as they were');
  const read = async () => ({ book: await boss.call('tr_dict', { p_lang: lang }), table: (await boss.call('admin_tr_rows', { p_lang: lang })).map((r) => JSON.stringify(r)).sort(),
    stamps: await one(`select md5(string_agg(concat(lang, section, key, updated_at), '' order by lang, section, key)) from public.translations`) });
  // until then the same words again are nothing new, and a migration (the block of scripts/l10n…/gen.mjs) leaves an admin's own wording alone
  const [old] = await sql(`select section, key, text from public.translations where lang = $1 and source = key and section = 'ui' order by md5(key) limit 1`, [lang]);
  assert.equal((await boss.call('admin_tr_set', { p_lang: lang, p_rows: JSON.stringify([{ s: old.section, k: old.key, t: old.text }]) })).saved, 0);
  const block = (words) => sql(`insert into public.translations (lang, section, key, text, source, updated_by) values ($1, 'ui', $2, $3, $2, 'v0.42.0 migration') on conflict (lang, section, key) do update
      set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
      where translations.source is distinct from excluded.source or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text) returning text`, [lang, old.key, words]);
  await sql('alter table public.translations disable trigger translations_touch');
  await sql(`update public.translations set updated_by = 'Wordy' where lang = $1 and section = 'ui' and key = $2`, [lang, old.key]);
  await sql('alter table public.translations enable trigger translations_touch');
  assert.deepEqual(await block('Something else'), []);
  const before = await read(), line = /^ *(update public\.translations [^;]*;)/m.exec(readFileSync(new URL('../../docs/RELEASES.md', import.meta.url), 'utf8'))[1];
  await sql(line);
  assert.equal(await one('select count(*)::int from public.translations where source = key'), 0);
  assert.deepEqual(await read(), before);
  assert.deepEqual(await block('Something else'), [], 'the same after it');
});

test('lands are worked out every half an hour, and every five minutes while somebody who sees them is online', async () => {
  const LAND = 'kl_greyton', OTHER = 'kl_heathley', p = await Player.create('Landlord');
  const g = await one(`insert into public.guilds (name, tag, side) values ('Quiet Lands', 'QLA', 'kaldmark') returning id`);
  const h = await one(`insert into public.guilds (name, tag, side) values ('Loud Lands', 'LLA', 'kaldmark') returning id`);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [p.heroId, g]);
  for (const [l, who] of [[LAND, g], [OTHER, h]]) {
    await sql(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'village', 'Quiet village', q[1], q[2] from (select public.settlement_spot($1) q) z`, [l, who]);
  }
  const fresh = async (mins, seen) => {
    await sql(`update public.land_economy set updated_at = now() - make_interval(mins => $2) where region = any ($1)`, [[LAND, OTHER], mins]);
    await sql(`update public.characters set seen_at = now() - make_interval(mins => $2) where id = $1`, [p.heroId, seen]);
    await sql('select public.lands_tick()');
    return Object.fromEntries((await sql(`select region, updated_at = now() as f from public.land_economy where region = any ($1)`, [[LAND, OTHER]])).map((r) => [r.region, r.f]));
  };
  assert.deepEqual(await fresh(4, 1), { [LAND]: false, [OTHER]: false });
  assert.deepEqual(await fresh(6, 1), { [LAND]: true, [OTHER]: false }, 'the land of the guild that is online');
  assert.deepEqual(await fresh(6, 15), { [LAND]: false, [OTHER]: false }, 'nobody there to see it');
  assert.deepEqual(await fresh(31, 15), { [LAND]: true, [OTHER]: true });
});

test('one long tick of a land pays what many short ones pay', async () => {
  const LAND = 'kl_greyton';
  const g = await one(`insert into public.guilds (name, tag, side) values ('Quiet Lands', 'QLA', 'kaldmark') returning id`);
  const s = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'village', 'Quiet village', q[1], q[2] from (select public.settlement_spot($1) q) z returning id`, [LAND, g]);
  const run = async (steps) => {
    await sql(`update public.land_economy set population = 40, food = 4000, stability = 70, tax_rest = '{}' where region = $1`, [LAND]);
    await sql(`update public.settlements set stash = 0, stash_at = now() where id = $1`, [s]);
    for (let i = 0; i < steps; i++) {
      await sql(`update public.land_economy set updated_at = now() - make_interval(mins => $2) where region = $1`, [LAND, 360 / steps]);
      await sql(`update public.settlements set stash_at = stash_at - make_interval(mins => $2) where id = $1`, [s, 360 / steps]);
      await sql('select public.economy_tick($1)', [LAND]);
    }
    return Number(await one('select public.settlement_stash(st) from public.settlements st where id = $1', [s]));
  };
  const short = await run(72), long = await run(12);
  assert.ok(short > 50 && Math.abs(long / short - 1) < 0.02, `${short} in steps of five minutes, ${long} in steps of thirty`);
});

test('the weather is written down again only where it changes', async () => {
  await clime({ on: true });
  await sql('delete from public.weather_now where true');
  const all = await one('select public.weather_fill()');
  assert.equal(all, await one('select count(*)::int from public.regions where open and not water'));
  // each row holds to the end of its three hours, or to midnight where another season begins before that
  assert.equal(await one(`select count(*)::int from public.weather_now w where w.until <= now() or w.until > public.weather_until(w.region, now())`), 0);
  assert.equal(await one(`select count(*)::int from public.weather_now w where w.kind is distinct from public.weather_at(w.region, now())
     or w.season <> public.season_at(w.until - interval '1 second') or w.block <> public.weather_block((select wcell from public.regions r where r.id = w.region), w.until - interval '1 second')
     or public.weather_at(w.region, w.until - interval '1 second') <> w.kind`), 0, 'it says the same up to its last second');
  assert.equal(await one(`select count(*)::int from public.weather_now w where public.season_at(w.until) = w.season and w.until <> public.weather_until(w.region, now())`), 0);
  // the same at any other hour of four weeks (one year of seasons)
  assert.deepEqual((await sql(`select count(*)::int n, count(*) filter (where cut)::int > 0 cut, count(*) filter (where holds <= t or not (case when cut then holds < block_end and season_after <> season else holds = block_end end)
        or season_last <> season or kind_last <> kind)::int bad
      from (select t, h.holds, u.block_end, h.holds <> u.block_end cut, public.season_at(t) season, public.season_at(h.holds) season_after, public.season_at(h.holds - interval '1 second') season_last,
                   public.weather_at(r.id, t) kind, public.weather_at(r.id, h.holds - interval '1 second') kind_last
              from (select id from public.regions where open and not water order by md5(id) limit 2) r cross join generate_series(now(), now() + interval '28 days', interval '97 minutes') t
              cross join lateral (select public.weather_holds(r.id, t) holds) h cross join lateral (select public.weather_until(r.id, t) block_end) u) x`))[0], { n: 2 * (Math.floor(28 * 1440 / 97) + 1), cut: true, bad: 0 });
  assert.equal(await one('select public.weather_fill()'), 0);
  // what has run out is worked out again, and nothing else
  const some = (await sql(`update public.weather_now set until = now(), kind = 'nothing' where region in (select region from public.weather_now order by region limit 7) returning region`)).map((r) => r.region);
  const xmins = async () => Object.fromEntries((await sql('select region, xmin::text || ctid::text as v from public.weather_now')).map((r) => [r.region, r.v]));
  const before = await xmins();
  assert.equal(await one('select public.weather_fill()'), 7);
  const after = await xmins();
  assert.deepEqual(Object.keys(after).filter((r) => after[r] !== before[r]).sort(), some.sort());
  assert.equal(await one(`select count(*)::int from public.weather_now w where w.kind = 'nothing' or w.until <= now()`), 0);
  // a land that opens gets its line with the next change, one that closes loses it (the map works out on the spot what is not written down)
  const [gone, next] = some;
  await sql('update public.regions set open = false where id = $1', [gone]);
  await sql(`update public.weather_now set until = now() where region = $1`, [gone]);
  assert.equal(await one('select public.weather_fill()'), 0);
  assert.equal(await one('select count(*)::int from public.weather_now where region = $1', [gone]), 0);
  await sql('update public.regions set open = true where id = $1', [gone]);
  await sql(`update public.weather_now set until = now() where region = $1`, [next]);
  assert.equal(await one('select public.weather_fill()'), 2);
});

test('the journal and the days played have one index each, and it is the one their questions use', async () => {
  for (const [t, cols] of [['adventure_log', '(character_id, id)'], ['hero_days', '(character_id, day)']]) {
    const idx = await sql(`select indexdef from pg_indexes where schemaname = 'public' and tablename = $1`, [t]);
    assert.equal(idx.length, 1, t);
    assert.ok(idx[0].indexdef.includes(cols), idx[0].indexdef);
  }
});
