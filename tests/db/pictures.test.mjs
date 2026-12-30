// v0.42.4: everything in the world that has a name finds its painting, and every painting is shown somewhere.
// The names come from the database with every migration in it, so a new monster, city or companion without a picture fails here.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { DUNGEON, mobKeys, monsterFamily } from '../../src/lib/mobfamily.ts';
import { slugOf } from '../../src/lib/i18n/english.ts';
import { Player, sql, useDb } from './helpers.mjs';

useDb();

const root = new URL('../../src/', import.meta.url);
const files = (dir) => new Set(readdirSync(new URL(`assets/${dir}/`, root)).filter((f) => f.endsWith('.webp')).map((f) => f.slice(0, -5)));
const ART = files('art'), STAGE = files('stage');
const list = async (q) => (await sql(q)).map((r) => Object.values(r)[0]);
const monsters = () => list('select distinct name from public.monsters order by 1');
/** The portrait of a monster, as mobArt() in areas.ts finds it. */
const portrait = (name) => mobKeys(name).find((k) => ART.has(`mob-${k}`));

test('every monster has a portrait and a figure for the fight, and they are the same creature', async () => {
  const names = await monsters();
  assert.ok(names.length > 3000);
  assert.deepEqual(names.filter((n) => !monsterFamily(n)), [], 'src/lib/mobfamily.ts does not know what these are');
  // The first picture on its list is its own or that of its family; a figure that is missing would show another beast in the fight.
  assert.deepEqual(names.filter((n) => !portrait(n) || portrait(n) !== mobKeys(n).find((k) => STAGE.has(k))), []);
});

// Words that say which animal it is, and the pictures that show one.
const ANIMALS = {
  'crab|lobster|shrimp': 'crab', 'wol(f|ves)|howler': 'wolf', 'hounds?|mastiff|lurcher': 'hound', 'jackals?|hyenas?': 'jackal', 'bears?': 'bear', 'boars?|hogs?|sows?|tuskers?': 'boar', 'rams?|goats?': 'ram', 'stags?|harts?|elks?|deer': 'stag',
  'lynx|cats?|panthers?': 'cat', 'rats?|voles?': 'rat', 'moles?': 'mole', 'bats?': 'bat', 'moths?': 'moth', 'wasps?|gnats?': 'swarm', 'hawks?|rocs?|falcons?|eagles?|harriers?': 'hawk', 'gulls?|petrels?|skuas?|fulmars?|cormorants?': 'gull',
  'crows?|ravens?|owls?|vultures?|magpies?|jackdaws?|parrots?|herons?|cranes?|rooks?': 'bird', 'harpy|harpies': 'harpy', 'gryphons?|griffons?|hippogriffs?': 'gryphon', 'wyverns?': 'wyvern', 'drakes?|dragons?': 'serpent wyvern', 'wyrms?': 'serpent wurm',
  'wurms?|worms?': 'wurm', 'serpents?|snakes?|vipers?|asps?|constrictors?': 'snake', 'eels?|lampreys?': 'eel', 'sharks?|pikes?|anglers?|fish': 'fish', 'seals?|walrus(es)?': 'seal', 'turtles?|tortoises?|snappers?': 'turtle', 'toads?|frogs?|croakers?': 'reptile',
  'salamanders?|skinks?|iguanas?|crocodiles?': 'lizard', 'scarabs?|beetles?|weevils?|ticks?|fleas?|louse|mites?': 'beetle', 'spiders?|tarantulas?': 'spider', 'scorpions?': 'scorpion', 'centipedes?': 'centipede', 'leech(es)?|slugs?': 'leech', 'mammoths?': 'mammoth', 'bulls?': 'beast mammoth seal',
  'yetis?|apes?': 'yeti', 'rabbits?': 'thorn-rabbit', 'owlbears?': 'owlbear', 'kobolds?': 'kobold', 'trolls?|ogres?': 'giant', 'selkies?|sirens?': 'siren', 'mumm(y|ies)': 'mummy', 'banshees?': 'banshee', 'djinns?': 'djinn', 'treants?': 'treant', 'dryads?': 'dryad', 'wisps?': 'wisp',
};
/** What a name says besides: people named after an animal, spirits of one, creatures of another kind that only sound like it. */
const NOT_THAT = new Set(['Master of Hounds Grizel', 'Master of Hounds Brisa', 'Drip Hound', 'Jackal-Headed Guard', 'Crow-Nest Shot', 'What the Owl Is Afraid Of', 'Hallgerd, Drake-Rider', 'Dragon Cultist', 'Gull Harpy', 'Edge Swift']);

test('a name with an animal in it shows that animal', async () => {
  const wrong = [];
  for (const name of await monsters()) {
    const bare = name.replace(DUNGEON, ''), key = portrait(name);
    if (NOT_THAT.has(bare) || key === slugOf(bare) || / garrison$/i.test(name)) continue;   // (a painting of its own; soldiers of a place that is called so)
    for (const [words, right] of Object.entries(ANIMALS)) if (new RegExp(`\\b(${words})\\b`, 'i').test(bare) && !right.split(' ').includes(key)) wrong.push(`${name}: ${key}, not ${right}`);
  }
  assert.deepEqual(wrong, []);
});

/** Every name the game asks for that comes out of the database, or out of a list in the source. */
async function asked() {
  const all = (prefix, ids) => ids.map((x) => `${prefix}-${x}`), src = (f) => readFileSync(new URL(f, root), 'utf8');
  const kinds = await list('select distinct kind from public.dungeons'), types = await list('select id from public.settlement_types'), terrains = await list('select distinct terrain from public.regions');
  const districts = [...src('lib/city.svelte.ts').matchAll(/^ {2}\{ id: '(\w+)', name: /gm)].map((m) => m[1]);
  assert.equal(districts.length, 7, 'the quarters of a city (DISTRICTS)');
  return {
    companions: all('companion', await list('select id from public.mercenaries')),
    mounts: all('mount', [...(await list('select id from public.mounts')), ...(await list('select id from public.pack_mounts'))]),
    crests: all('crest', await list(`select id from public.sides where kind in ('kingdom', 'neutral')`)),
    houses: all('house', await list('select size from public.home_sizes')),
    cities: all('city', (await list('select name from public.zones where city')).map(slugOf)),
    dungeons: all('scene-dungeon', kinds), settlements: all('settlement', types), terrains: all('terrain', terrains), quarters: all('district', districts),
    signs: ['icon-city', 'icon-town', 'icon-village', 'icon-lair', 'icon-land', 'icon-land-town', 'icon-land-capital', ...all('icon-district', districts), ...all('icon-stl', types), ...all('icon-dungeon', kinds), ...all('icon-hunt', terrains),
      ...all('icon-gather', await list('select distinct gather from public.zones where gather is not null'))],
    heroes: (await list('select id from public.races')).flatMap((r) => FIRST.concat(SECOND).flatMap((c) => [`hero-${r}-${c}-m`, `hero-${r}-${c}-f`])), hidden: all('hero-any', SECOND),
  };
}
const FIRST = ['warden', 'arcanist', 'ranger', 'priest', 'monk', 'necromancer', 'druid', 'bard'], SECOND = ['artificer', 'mimic', 'oathsworn', 'twinsoul', 'marshal', 'hourkeeper', 'augur', 'deathless', 'tidecaller', 'unwritten'];

test('cities, companions, mounts, crests, houses, quarters and dungeons have a painting each', async () => {
  for (const [what, slots] of Object.entries(await asked())) {
    assert.ok(slots.length > 4, what);
    assert.deepEqual(slots.filter((s) => !ART.has(s)), [], what);
  }
});

test('every painting is shown somewhere', async () => {
  const used = new Set(Object.values(await asked()).flat());
  for (const n of await monsters()) used.add(`mob-${portrait(n)}`);
  for (const n of await list('select name from public.zones')) used.add(`place-${slugOf(n)}`);
  for (const n of await list('select name from public.regions')) used.add(`land-${slugOf(n)}`);
  for (const r of await list('select id from public.class_roles')) used.add(`tree-${r}`);
  // what the source names by itself: scenes, people, and the painting of the start page
  const text = readdirSync(root, { recursive: true }).filter((f) => /\.(ts|svelte)$/.test(f)).map((f) => readFileSync(new URL(f.replaceAll('\\', '/'), root), 'utf8')).join('\n');
  for (const m of text.matchAll(/['"`/](scene-[a-z-]+|tree-web|login|race-picker|side-picker)(?=['"`.])/g)) used.add(m[1]);
  for (const m of text.matchAll(/^ {4}id: '([a-z_]+)',$/gm)) used.add(`npc-${m[1]}`);
  assert.deepEqual([...ART].filter((a) => !used.has(a)), []);
});

test('a hired companion says who it is, in a fight and to everybody in a ring, so that it has its painted face there', async () => {
  const [p, rival] = [await Player.create('Tavernfriend'), await Player.create('Ringrival')];
  await sql(`update public.characters set level = 20, gold = 5000000, location = 'hearthmoor', city_spot = 'hm_tavern' where id = $1`, [p.heroId]);
  await sql(`update public.characters set class = 'ranger' where id = $1`, [rival.heroId]);
  await p.call('tavern_state');
  await sql(`update public.tavern_boards set recruits = jsonb_set(jsonb_set(recruits, '{0,taken}', 'false'), '{0,merc}', '"hedge_witch"') where character_id = $1`, [p.heroId]);
  await p.call('tavern_hire_recruit', { p_slot: 1 });
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [p.heroId, rival.heroId]);
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`,
    [p.heroId, rival.heroId, JSON.stringify({ f, order: [0, 1], pos: 0, round: 1, dist: 1, actor: 0 })]);
  for (const who of [p, rival]) {
    const [{ seen }] = await sql('select public.pvp_live_json(p, $2) seen from public.pvp_fights p where id = $1', [id, who.heroId]);
    // the wolf of a ranger is known by its id
    assert.deepEqual(seen.fighters.map((x) => x.pets.map((y) => y.merc ?? y.id)), [['hedge_witch'], ['wolf']]);
  }
  await sql(`update public.pvp_fights set status = 'cancelled', live = false where id = $1`, [id]);
  await p.moveTo('mossy_hollow');
  await sql('update public.characters set city_spot = null where id = $1', [p.heroId]);
  await p.call('start_fight', { p_monster: 'thornrat' });
  const [{ pets }] = await sql(`select pets from public.battles where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.deepEqual(pets.map((x) => x.merc), ['hedge_witch']);
  assert.ok(ART.has('companion-hedge_witch'));
});
