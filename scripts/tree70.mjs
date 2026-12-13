#!/usr/bin/env node
// v0.21.3 (level 70, stage 2): the Thornweb's outer ring for levels 41-70.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/tree70.mjs > /tmp/ring.sql
//
// Reads the live web from a database with 0127+ and prints the insert for the new outer ring (pasted into
// the stage 2 migration). Past each class's far cluster lie two Ascendant clusters (notables need level 50),
// a new keystone (level 60) further out, and between every two neighbours an outer bridge (level 55). Every
// new node needs level 41 or more, so the ring stays shut until the road past 40 starts. Travel nodes give
// +6 of the class's attributes (the inner web gives +4). Every number is a first guess to tune.
import pg from 'pg';

const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const db = new pg.Client({ connectionString: url });
await db.connect();
const web = (await db.query(`select id, kind, x::float x, y::float y, branch from public.perks where class = 'web'`)).rows;
for (const w of web) w.links = [];
const maxSort = (await db.query(`select max(sort)::int m from public.perks`)).rows[0].m;
await db.end();
if (web.some((n) => n.id.startsWith('w_o_'))) throw new Error('run on a database without the outer ring');

const r3 = (v) => Math.round(v * 1000) / 1000;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const pol = (a, r) => { const t = (a * Math.PI) / 180; return [Math.cos(t) * r, Math.sin(t) * r]; };

// Outer minors are a quarter stronger than the inner web's.
const MINOR = {
  Melee: { melee_pct: 0.05 }, Ranged: { ranged_pct: 0.05 }, Spell: { spell_pct: 0.05 }, Summon: { summon_dmg: 0.075 },
  Song: { skill_pct: 0.04, heal_power: 0.04 },
  Physical: { dmg_physical: 0.06 }, Fire: { dmg_fire: 0.06 }, Frost: { dmg_frost: 0.06 }, Lightning: { dmg_lightning: 0.06 },
  Poison: { dmg_poison: 0.06 }, Shadow: { dmg_shadow: 0.06 }, Arcane: { dmg_arcane: 0.06 },
  Life: { hp_pct: 0.05 }, Armor: { def_pct: 0.075 }, Dodge: { dodge: 0.018 }, Block: { block: 0.025 }, Resist: { res_all: 0.035 },
  Recovery: { regen: 0.0025 }, Mana: { mana_pct: 0.06 }, Crit: { crit: 0.018 }, Party: { heal_power: 0.05 },
  Wealth: { gold_pct: 0.05 },
};
const ATTR_KEY = { str: 'a_str', agi: 'a_agi', int: 'a_int', vit: 'a_vit', dex: 'a_dex', spi: 'a_spi', res: 'a_res' };
const ATTR_NAME = { str: 'Strength', agi: 'Agility', int: 'Intellect', vit: 'Vitality', dex: 'Dexterity', spi: 'Spirit', res: 'Resolve' };
const ATTR_STEP = 6;

// Per class: the far cluster to grow from, two Ascendant notables [name, tags, fx, flavor] and a keystone.
const CLASSES = [
  { id: 'warden', attr: ['str', 'vit'], far: 'w_heavy_hand',
    asc: [['Bastion Eternal', ['Armor', 'Block'], { def_pct: 0.20, block: 0.06, res_all: 0.04 }, 'Walls fall. You were never a wall.'],
          ['Giant\'s Reach', ['Melee', 'Physical'], { melee_pct: 0.16, dmg_physical: 0.08, pen: 0.03 }, 'Swung from the shoulder of a mountain.']],
    key: ['Last Bastion', { hp_pct: 0.30, def_pct: 0.20, atk_pct: -0.15 }, 'You will not fall first. You will not fall at all.'] },
  { id: 'druid', attr: ['int', 'vit'], far: 'w_wild_shapes',
    asc: [['Elder Grove', ['Recovery', 'Life'], { heal_power: 0.18, regen: 0.004, hp_pct: 0.06 }, 'Roots older than the kingdoms drink with you.'],
          ['Primal Fury', ['Melee', 'Lightning'], { melee_pct: 0.12, dmg_lightning: 0.10, crit: 0.02 }, 'The storm and the wolf share one throat.']],
    key: ['Heart of the Wild', { hp_pct: 0.15, melee_pct: 0.20, mana_pct: -0.25 }, 'Forget the words. Remember the teeth.'] },
  { id: 'necromancer', attr: ['int', 'res'], far: 'w_grave_legion',
    asc: [['Legion Unending', ['Summon', 'Shadow'], { summon_dmg: 0.16, summon_hp: 0.16, dmg_shadow: 0.06 }, 'The hollow empties. Every one of them answers.'],
          ['Plague Lord', ['Poison', 'Spell'], { dmg_poison: 0.14, spell_pct: 0.08, weaken: 0.03 }, 'Where you walk, the grass grows grey.']],
    key: ['Lich\'s Bargain', { spell_pct: 0.30, lifesteal: 0.05, hp_pct: -0.20 }, 'You traded the heartbeat. You never missed it.'] },
  { id: 'arcanist', attr: ['int', 'spi'], far: 'w_ember_lore',
    asc: [['Archmage\'s Well', ['Mana', 'Spell'], { mana_pct: 0.20, mregen: 0.012, spell_pct: 0.08 }, 'The well has a bottom. You have not found it.'],
          ['Elemental Lord', ['Fire', 'Frost'], { dmg_fire: 0.10, dmg_frost: 0.10, dmg_lightning: 0.10 }, 'Fire, frost and storm, all at once, all yours.']],
    key: ['Singularity', { spell_pct: 0.40, crit: 0.04, mana_pct: -0.30, hp_pct: -0.10 }, 'All of it, into one point.'] },
  { id: 'priest', attr: ['spi', 'int'], far: 'w_chapel_light',
    asc: [['Saint\'s Halo', ['Party', 'Resist'], { heal_power: 0.18, res_all: 0.06, ally_hp: 0.06 }, 'They see the light and walk toward it.'],
          ['Wrath of Heaven', ['Arcane', 'Crit'], { dmg_arcane: 0.14, boss_pct: 0.08, crit: 0.02 }, 'Some sins are answered at once.']],
    key: ['Martyr\'s Vow', { heal_power: 0.35, res_all: 0.08, spell_pct: -0.15 }, 'Every wound you take, one of them does not.'] },
  { id: 'bard', attr: ['dex', 'spi'], far: 'w_war_songs',
    asc: [['Legendary Ballad', ['Song', 'Party'], { skill_pct: 0.10, ally_dmg: 0.08, heal_power: 0.06 }, 'Sung in every tavern on every continent.'],
          ['Golden Tongue', ['Wealth', 'Crit'], { gold_pct: 0.12, xp_pct: 0.06, crit: 0.02 }, 'Paid in coin, in drinks and in stories.']],
    key: ['Swan Song', { skill_pct: 0.30, double_strike: 0.08, hp_pct: -0.15 }, 'Your best song is always the last one.'] },
  { id: 'ranger', attr: ['dex', 'agi'], far: 'w_longbow',
    asc: [['Apex Hunter', ['Ranged', 'Crit'], { ranged_pct: 0.14, crit_dmg: 0.20, acc: 0.03 }, 'Everything in the forest knows your name.'],
          ['Ghost of the Wilds', ['Dodge', 'Poison'], { dodge: 0.04, dmg_poison: 0.10, hunt_speed: 0.05 }, 'Seen once, by the last thing that saw you.']],
    key: ['One Arrow', { crit_dmg: 0.60, first_strike: 0.30, double_strike: -0.20 }, 'You only ever needed the one.'] },
  { id: 'monk', attr: ['agi', 'dex'], far: 'w_empty_hand',
    asc: [['Diamond Body', ['Armor', 'Life'], { def_pct: 0.14, hp_pct: 0.08, unarmed: 0.06 }, 'A blade rings off the skin like a bell.'],
          ['Thousand Hands', ['Melee', 'Dodge'], { unarmed: 0.12, double_strike: 0.06, dodge: 0.02 }, 'They counted nine hundred. They were wrong.']],
    key: ['Perfect Emptiness', { dodge: 0.08, double_strike: 0.10, def_pct: -0.25 }, 'Nothing to hit. Nothing to hold. Nothing.'] },
];
const BRIDGE = [
  ['Wildwall', ['Life', 'Armor'], { hp_pct: 0.08, def_pct: 0.08, regen: 0.002 }, 'Bark and iron, grown together.'],
  ['Grave Garden', ['Poison', 'Summon'], { dmg_poison: 0.08, summon_dmg: 0.08 }, 'Plant the dead. Something always comes up.'],
  ['Forbidden Script', ['Shadow', 'Spell'], { dmg_shadow: 0.08, spell_pct: 0.06 }, 'Written on bone, read by candle.'],
  ['Cathedral Runes', ['Arcane', 'Resist'], { dmg_arcane: 0.08, res_all: 0.05 }, 'The old chapels were never only chapels.'],
  ['Choir of Ages', ['Song', 'Party'], { heal_power: 0.10, ally_dmg: 0.06 }, 'Every voice that ever sang here sings again.'],
  ['Storm Fletching', ['Ranged', 'Lightning'], { ranged_pct: 0.06, dmg_lightning: 0.08 }, 'Feathers taken from a thunderbird.'],
  ['Shadow Dance', ['Dodge', 'Crit'], { dodge: 0.03, crit: 0.03 }, 'Two steps where they saw one.'],
  ['Iron Discipline', ['Melee', 'Armor'], { melee_pct: 0.08, def_pct: 0.06, boss_pct: 0.05 }, 'Barracks and monastery both wake before dawn.'],
];

const N = [];
function node(o) { o.links = []; o.tags ??= []; N.push(o); return o; }
function link(a, b) { if (a.id === b.id || a.links.includes(b.id) || b.links.includes(a.id)) return; b.links.push(a.id); }
let tcount = 0;
function chain(a, b, attrs) {
  const d = Math.hypot(b.x - a.x, b.y - a.y), n = Math.max(0, Math.round(d / 80) - 1);
  let p = a;
  for (let i = 1; i <= n; i++) {
    const t = i / (n + 1), at = attrs[i % attrs.length];
    const t2 = node({ id: `w_o_t${++tcount}`, kind: 'travel', x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t,
      name: ATTR_NAME[at], fx: { [ATTR_KEY[at]]: ATTR_STEP }, branch: 'Travel', req_level: 41 });
    link(p, t2); p = t2;
  }
  link(p, b);
}
function cluster(a, r, def, size, req) {
  const [cx, cy] = pol(a, r), rad = 56;
  const [nm, tags, fx, flavor] = def;
  const base = 'w_o_' + slug(nm);
  const no = node({ id: base, kind: 'notable', x: cx, y: cy, name: nm, fx, tags, flavor, branch: nm, req_level: req });
  const minors = [];
  for (let i = 0; i < size; i++) {
    const [dx, dy] = pol((i / size) * 360 + a, rad), tg = tags[i % tags.length];
    minors.push(node({ id: `${base}_${i + 1}`, kind: 'minor', x: cx + dx, y: cy + dy, name: tg, fx: MINOR[tg], tags: [tg], branch: nm, req_level: 41 }));
  }
  for (let i = 0; i < size; i++) link(minors[i], minors[(i + 1) % size]);
  link(no, minors[0]); link(no, minors[Math.floor(size / 2)]);
  const near = (x, y) => minors.reduce((b, m) => ((m.x - x) ** 2 + (m.y - y) ** 2 < (b.x - x) ** 2 + (b.y - y) ** 2 ? m : b));
  return { x: cx, y: cy, near };
}
const old = (id) => { const n = web.find((w) => w.id === id); if (!n) throw new Error('no web node ' + id); return n; };
const nearOld = (branch, x, y) => web.filter((w) => w.branch === old(branch).branch && w.kind === 'minor')
  .reduce((b, m) => ((m.x - x) ** 2 + (m.y - y) ** 2 < (b.x - x) ** 2 + (b.y - y) ** 2 ? m : b));

const outer = CLASSES.map((C, i) => {
  const a = i * 45 - 90;
  const A = [cluster(a - 9, 1390, C.asc[0], 6, 50), cluster(a + 9, 1390, C.asc[1], 6, 50)];
  for (const c of A) chain(nearOld(C.far, c.x, c.y), c.near(0, 0), C.attr);
  const [kx, ky] = pol(a, 1660);
  const k = node({ id: 'w_o_key_' + slug(C.key[0]), kind: 'keystone', x: kx, y: ky, name: C.key[0], fx: C.key[1], flavor: C.key[2],
    branch: 'Keystone', req_level: 60 });
  chain(A[0].near(kx, ky), k, C.attr);
  chain(A[1].near(kx, ky), k, C.attr);
  return { C, A, a };
});
outer.forEach(({ C, A, a }, i) => {
  const D = outer[(i + 1) % 8];
  const br = cluster(a + 22.5, 1560, BRIDGE[i], 6, 55);
  chain(A[1].near(br.x, br.y), br.near(A[1].x, A[1].y), C.attr);
  chain(D.A[0].near(br.x, br.y), br.near(D.A[0].x, D.A[0].y), D.C.attr);
});

const ids = new Set(web.map((w) => w.id));
for (const n of N) { if (ids.has(n.id)) throw new Error('duplicate id ' + n.id); ids.add(n.id); }
const rows = N.map((n, i) => {
  const fx = Object.fromEntries(Object.entries(n.fx ?? {}).map(([k, v]) => [k, r3(v)]));
  return `(${q(n.id)}, 'web', ${q(n.branch)}, 1, ${maxSort + 1 + i}, ${q(n.kind)}, ${q(n.name)}, ${q(n.flavor ?? null)}, 'multi', 0, 1, ${Math.round(n.x)}, ${Math.round(n.y)}, array[${n.links.map(q).join(',')}]::text[], ${n.req_level}, null, array[${n.tags.map(q).join(',')}]::text[], ${q(JSON.stringify(fx))}::jsonb)`;
});
console.log(`-- Generated by scripts/tree70.mjs: ${N.length} new Thornweb nodes.`);
console.log(`insert into public.perks (id, class, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_level, rule, tags, fx) values`);
console.log(rows.join(',\n') + '\non conflict (id) do nothing;');
