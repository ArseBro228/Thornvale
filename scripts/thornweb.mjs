// v0.18.6: generates the shared passive tree ("the Thornweb") for supabase/migrations/0127_thornweb.sql.
// Usage: node scripts/thornweb.mjs > /tmp/web.sql
//
// One web for every class: eight class starts on a ring (Warden at the top, then clockwise Druid,
// Necromancer, Arcanist, Priest, Bard, Ranger, Monk), four home clusters per class, a bridge and an
// inner cluster between each pair of neighbours, a ring of eight general clusters around the centre,
// the Wanderer's secret start in the middle and eight keystones on the far ring. Travel nodes between
// clusters give attributes of the land they cross. Every node has one rank.
// Every number here is a first guess to tune.

const r3 = (v) => Math.round(v * 1000) / 1000;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/!/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);

// What a minor node of each tag gives.
export const MINOR = {
  Melee: { melee_pct: 0.04 }, Ranged: { ranged_pct: 0.04 }, Spell: { spell_pct: 0.04 }, Summon: { summon_dmg: 0.06 },
  Song: { skill_pct: 0.03, heal_power: 0.03 },
  Physical: { dmg_physical: 0.05 }, Fire: { dmg_fire: 0.05 }, Frost: { dmg_frost: 0.05 }, Lightning: { dmg_lightning: 0.05 },
  Poison: { dmg_poison: 0.05 }, Shadow: { dmg_shadow: 0.05 }, Arcane: { dmg_arcane: 0.05 },
  Life: { hp_pct: 0.04 }, Armor: { def_pct: 0.06 }, Dodge: { dodge: 0.015 }, Block: { block: 0.02 }, Resist: { res_all: 0.03 },
  Recovery: { regen: 0.002 }, Mana: { mana_pct: 0.05 }, Crit: { crit: 0.015 }, Party: { heal_power: 0.04 },
  Wealth: { gold_pct: 0.04 },
};
const WEALTH_ROT = [{ gold_pct: 0.04 }, { xp_pct: 0.03 }, { loot_pct: 0.03 }];
const ATTR_KEY = { str: 'a_str', agi: 'a_agi', int: 'a_int', vit: 'a_vit', dex: 'a_dex', spi: 'a_spi', res: 'a_res' };
const ATTR_NAME = { str: 'Strength', agi: 'Agility', int: 'Intellect', vit: 'Vitality', dex: 'Dexterity', spi: 'Spirit', res: 'Resolve' };
const ATTR_STEP = 4;

// [name, tags, fx, flavor, second notable?: [name, fx, flavor, extra]]
const CLASSES = [
  { id: 'warden', attr: ['str', 'vit'], home: [
    ['Iron Hide', ['Armor', 'Life'], { def_pct: 0.15, res_all: 0.04 }, 'Scarred leather over scarred skin.'],
    ['Shield Wall', ['Block', 'Armor'], { block: 0.06, def_pct: 0.06 }, 'Shoulder to shoulder, nothing passes.',
      ['Crown of Thorns', { thorns: 0.35 }, 'The Wardens\' old oath, worn as a circlet of briar.', { req_level: 20, id: 'wa_crown_of_thorns',
        rule: 'Your reflected damage is counted from the full blow, before your armor and Physical Resistance soften it. Without the Crown, thorns only reflect the damage that gets through.' }]],
    ['Heavy Hand', ['Melee', 'Physical'], { melee_pct: 0.10, dmg_physical: 0.06 }, 'Two hands on the haft, all your weight behind it.',
      ['Crushing Blow', { crit_dmg: 0.25, pen: 0.03 }, 'Some blows are not meant to be parried.']],
    ['Hold the Gate', ['Life', 'Recovery'], { hp_pct: 0.10, regen: 0.003 }, 'The last Warden standing keeps the gate.'],
  ] },
  { id: 'druid', attr: ['int', 'vit'], home: [
    ['Green Mend', ['Recovery', 'Party'], { heal_power: 0.12, regen: 0.003 }, 'Moss closes every wound in time.'],
    ['Bark Skin', ['Armor', 'Life'], { def_pct: 0.10, hp_pct: 0.05 }, 'Old oak does not flinch.'],
    ['Wild Shapes', ['Melee', 'Life'], { melee_pct: 0.08, hp_pct: 0.06 }, 'Claw, hoof and antler.',
      ['Pack Instinct', { double_strike: 0.06, melee_pct: 0.05 }, 'The wolf never bites only once.']],
    ['Storm Root', ['Spell', 'Lightning'], { dmg_lightning: 0.10, spell_pct: 0.04 }, 'Lightning remembers the tallest tree.'],
  ] },
  { id: 'necromancer', attr: ['int', 'res'], home: [
    ['Reaper\'s Edge', ['Melee', 'Shadow'], { melee_pct: 0.08, dmg_shadow: 0.06 }, 'A scythe is a farmer\'s tool. So is this.'],
    ['Blood Rite', ['Life', 'Spell'], { spell_pct: 0.08, hp_pct: 0.04 }, 'Every spell is paid for, one way or another.'],
    ['Grave Legion', ['Summon', 'Shadow'], { summon_dmg: 0.10, summon_hp: 0.10 }, 'The hollow is crowded, and they all answer.',
      ['Bone Tithe', { summon_leech: 0.05, lifesteal: 0.02 }, 'What the dead take, they bring back to you.']],
    ['Rot and Ruin', ['Poison', 'Spell'], { dmg_poison: 0.10, spell_pct: 0.04 }, 'Slow, patient and certain.'],
  ] },
  { id: 'arcanist', attr: ['int', 'spi'], home: [
    ['Deep Well', ['Mana', 'Spell'], { mana_pct: 0.15, mregen: 0.01 }, 'Draw from deeper than the others dare.'],
    ['Frost Script', ['Frost', 'Spell'], { dmg_frost: 0.10, spell_pct: 0.04 }, 'Runes written in rime.'],
    ['Ember Lore', ['Fire', 'Spell'], { dmg_fire: 0.12, spell_pct: 0.04 }, 'The first thing the hedge-mages learned.',
      ['Kindling', { crit: 0.03, crit_dmg: 0.15 }, 'One spark, well placed.']],
    ['Arc Lightning', ['Lightning', 'Crit'], { dmg_lightning: 0.08, crit: 0.02 }, 'It never strikes where you expect.'],
  ] },
  { id: 'priest', attr: ['spi', 'int'], home: [
    ['Shepherd\'s Ward', ['Resist', 'Party'], { res_all: 0.06, heal_power: 0.05 }, 'No lamb strays while the bell rings.'],
    ['Holy Wrath', ['Arcane', 'Spell'], { dmg_arcane: 0.10, boss_pct: 0.05 }, 'Light burns what hides from it.'],
    ['Chapel Light', ['Party', 'Recovery'], { heal_power: 0.15 }, 'A lantern in every window of the Hollow.',
      ['Lantern Bearer', { heal_power: 0.06, ally_hp: 0.06 }, 'Those who walk with you walk in light.']],
    ['Shadow Rites', ['Shadow', 'Spell'], { dmg_shadow: 0.08, lifesteal: 0.02 }, 'Some prayers are answered from below.'],
  ] },
  { id: 'bard', attr: ['dex', 'spi'], home: [
    ['Tavern Tales', ['Wealth', 'Party'], { gold_pct: 0.08, xp_pct: 0.05 }, 'Every story is worth a round.'],
    ['Crescendo', ['Song', 'Spell'], { skill_pct: 0.06, crit: 0.02 }, 'Build it, build it, then let it fall.'],
    ['War Songs', ['Song', 'Party'], { skill_pct: 0.06, heal_power: 0.06 }, 'A song for the shield wall.',
      ['Encore', { ally_dmg: 0.06, skill_pct: 0.04 }, 'They want more, and so do you.']],
    ['Dirty Tricks', ['Dodge', 'Crit'], { dodge: 0.03, weaken: 0.04 }, 'Sand in the eyes is an old song too.'],
  ] },
  { id: 'ranger', attr: ['dex', 'agi'], home: [
    ['Fleet Foot', ['Dodge', 'Wealth'], { dodge: 0.03, hunt_speed: 0.04 }, 'Light on the moss, gone before the snap.'],
    ['Venom Barbs', ['Poison', 'Ranged'], { dmg_poison: 0.08, ranged_pct: 0.04 }, 'Dipped in fen-adder.'],
    ['Longbow', ['Ranged', 'Crit'], { ranged_pct: 0.08, crit_dmg: 0.15 }, 'Yew from the thorn-woods, string of gut.',
      ['Deadeye', { first_strike: 0.25, acc: 0.03 }, 'The first arrow decides the hunt.']],
    ['Hunter\'s Pack', ['Summon', 'Ranged'], { pet: 0.10, ranged_pct: 0.04 }, 'You never hunt alone.'],
  ] },
  { id: 'monk', attr: ['agi', 'dex'], home: [
    ['Iron Body', ['Armor', 'Life'], { def_pct: 0.10, unarmed: 0.05 }, 'Ten thousand mornings of cold water.'],
    ['Still Mind', ['Mana', 'Recovery'], { mregen: 0.01, mana_pct: 0.06 }, 'Breathe in. The fight can wait.'],
    ['Empty Hand', ['Melee', 'Physical'], { unarmed: 0.10, melee_pct: 0.05 }, 'Nothing in the hand, everything in the strike.',
      ['Hundred Palms', { double_strike: 0.07 }, 'Count them, if you can.']],
    ['Wind Step', ['Dodge', 'Melee'], { dodge: 0.025, melee_pct: 0.04 }, 'Where the blow lands, you were.'],
  ] },
];
const BRIDGE = [
  ['Bearhide', ['Life', 'Armor'], { hp_pct: 0.06, def_pct: 0.06 }, 'Warden and druid both learned from the bear.'],
  ['Cycle of Rot', ['Poison', 'Summon'], { dmg_poison: 0.06, summon_dmg: 0.06 }, 'What rots feeds what grows. What grows dies.'],
  ['Hexcraft', ['Shadow', 'Spell'], { weaken: 0.05, dmg_shadow: 0.06 }, 'Curses whispered in two old tongues.'],
  ['Runed Ward', ['Resist', 'Arcane'], { res_all: 0.05, dmg_arcane: 0.06 }, 'Chapel runes over a mage\'s door.'],
  ['Hymn and Choir', ['Song', 'Party'], { heal_power: 0.08, ally_dmg: 0.05 }, 'Hymns and tavern songs share more notes than priests admit.'],
  ['Quick Fingers', ['Crit', 'Ranged'], { crit: 0.03, ranged_pct: 0.04 }, 'A plucked string, a loosed arrow.'],
  ['Hunter\'s Reflex', ['Dodge', 'Crit'], { dodge: 0.02, crit: 0.02 }, 'Step aside, and answer.'],
  ['Brawler', ['Melee', 'Physical'], { melee_pct: 0.08, boss_pct: 0.04 }, 'Tavern-floor fighting, monastery-polished.'],
];
const INNER = [
  ['Earthen Might', ['Physical', 'Armor'], { dmg_physical: 0.08, pen: 0.03 }, 'Stone and root push back.'],
  ['Venom Lore', ['Poison', 'Recovery'], { dmg_poison: 0.06, lifesteal: 0.02 }, 'Every venom is a medicine in the right dose.'],
  ['Frost Grave', ['Frost', 'Shadow'], { dmg_frost: 0.06, dmg_shadow: 0.06 }, 'Cold keeps the dead fresh.'],
  ['Arcane Font', ['Arcane', 'Mana'], { dmg_arcane: 0.08, mregen: 0.008 }, 'A spring of raw power under the chapel.'],
  ['Storm Chorus', ['Lightning', 'Song'], { dmg_lightning: 0.08, skill_pct: 0.03 }, 'Thunder keeps the beat.'],
  ['Fire Arrows', ['Fire', 'Ranged'], { dmg_fire: 0.08, ranged_pct: 0.03 }, 'Pitch, rag and a lantern.'],
  ['Shadow Step', ['Shadow', 'Dodge'], { dmg_shadow: 0.06, dodge: 0.02 }, 'Into the dark between two heartbeats.'],
  ['Endurance', ['Life', 'Recovery'], { hp_pct: 0.08, regen: 0.002 }, 'Get up. Again.'],
];
// Sigils (stage 4 of the update): one diamond node in every bridge and inner cluster.
const SIGILS = [
  ['bulwark', 'Bulwark Sigil'], ['rot', 'Rot Sigil'], ['hex', 'Hex Sigil'], ['overcharge', 'Overcharge Sigil'],
  ['chorus', 'Chorus Sigil'], ['split', 'Split Sigil'], ['swift', 'Swift Sigil'], ['leech', 'Leech Sigil'],
  ['stone', 'Brand of Stone'], ['venom', 'Venom Sigil'], ['frost', 'Brand of Frost'], ['arcana', 'Brand of Arcana'],
  ['storm', 'Storm Sigil'], ['ember', 'Ember Sigil'], ['echo', 'Echo Sigil'], ['mending', 'Mending Sigil'],
];
const HUB = [
  ['Vigor', ['Life'], { hp_pct: 0.06 }], ['Warding', ['Resist'], { res_all: 0.05 }], ['Kingslayer', ['Crit'], { boss_pct: 0.10 }],
  ['Deep Breath', ['Mana'], { mana_pct: 0.08, mregen: 0.006 }], ['Scholar', ['Wealth'], { xp_pct: 0.08 }],
  ['Fortune', ['Wealth'], { gold_pct: 0.10, loot_pct: 0.05 }], ['Wayfarer', ['Wealth'], { hunt_speed: 0.06 }],
  ['Precision', ['Crit'], { acc: 0.03, crit: 0.02 }],
];
// Keystones: a big gain and a real cost. (Rule-bending versions come with the balance stage.)
const KEY = [
  ['Iron Oath', { block: 0.15, def_pct: 0.15, dodge: -0.30 }, 'You stop stepping aside. You never needed to.'],
  ['Blight Bloom', { dmg_poison: 0.25, hp_pct: -0.08 }, 'You carry the rot inside you now.'],
  ['Blood Price', { spell_pct: 0.20, lifesteal: 0.04, hp_pct: -0.10 }, 'Every spell is paid in red.'],
  ['Glass Lantern', { spell_pct: 0.35, hp_pct: -0.25 }, 'The brightest flame, the thinnest glass.'],
  ['One Voice', { skill_pct: 0.20, heal_power: 0.15, def_pct: -0.15 }, 'Sing alone, and sing louder than a choir.'],
  ['Thousand Cuts', { double_strike: 0.15, atk_pct: 0.08, crit: -0.20 }, 'Never the perfect blow. Just one more.'],
  ['Last Ember', { atk_pct: 0.20, spell_pct: 0.15, hp_pct: -0.10, regen: -0.01 }, 'Burn bright; you will not burn long.'],
  ['Unbroken', { tenacity: 0.25, hp_pct: 0.08, dodge: -0.10 }, 'Stunned? Not today. Not ever.'],
];

// ---------------------------------------------------------------------------
const N = [];
const R0 = 780;
const pol = (a, r) => { const t = (a * Math.PI) / 180; return [Math.cos(t) * r, Math.sin(t) * r]; };
function node(o) { o.links = []; o.tags ??= []; N.push(o); return o; }
function link(a, b) { if (a === b || a.links.includes(b.id) || b.links.includes(a.id)) return; b.links.push(a.id); }
let tcount = 0;
function chain(a, b, attrs) {
  const d = Math.hypot(b.x - a.x, b.y - a.y), n = Math.max(0, Math.round(d / 80) - 1);
  let p = a;
  for (let i = 1; i <= n; i++) {
    const t = i / (n + 1), at = attrs[i % attrs.length];
    const t2 = node({ id: `w_t${++tcount}`, kind: 'travel', x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t,
      name: `${ATTR_NAME[at]}`, fx: { [ATTR_KEY[at]]: ATTR_STEP }, branch: 'Travel' });
    link(p, t2); p = t2;
  }
  link(p, b);
}
let wrot = 0;
function minorFx(tag) { return tag === 'Wealth' ? WEALTH_ROT[wrot++ % WEALTH_ROT.length] : MINOR[tag]; }
function cluster(a, r, def, size, region, extra = {}) {
  const [cx, cy] = pol(a, r), rad = size > 6 ? 70 : size > 4 ? 56 : 40;
  const [nm, tags, fx, flavor, second] = def;
  const base = 'w_' + slug(nm);
  const c = { minors: [], name: nm, x: cx, y: cy };
  const no = node({ id: base, kind: 'notable', x: cx, y: cy, name: nm, fx, tags, flavor, branch: nm, ...extra });
  for (let i = 0; i < size; i++) {
    const [dx, dy] = pol(i / size * 360 + a, rad);
    let m;
    if (second && i === Math.floor(size / 2)) {
      const [n2, f2, fl2, ex2] = second;
      m = node({ id: ex2?.id ?? 'w_' + slug(n2), kind: 'notable', x: cx + dx, y: cy + dy, name: n2, fx: f2, tags, flavor: fl2, branch: nm,
        req_level: ex2?.req_level, rule: ex2?.rule });
    } else {
      const tg = tags[i % tags.length];
      m = node({ id: `${base}_${i + 1}`, kind: 'minor', x: cx + dx, y: cy + dy, name: tg, fx: minorFx(tg), tags: [tg], branch: nm });
    }
    c.minors.push(m);
  }
  for (let i = 0; i < size; i++) link(c.minors[i], c.minors[(i + 1) % size]);
  link(no, c.minors[0]); link(no, c.minors[Math.floor(size / 2)]);
  c.near = (x, y) => {
    let b = null, bd = 1e18;
    for (const m of c.minors) { if (m.kind !== 'minor') continue; const d = (m.x - x) ** 2 + (m.y - y) ** 2; if (d < bd) { bd = d; b = m; } }
    return b;
  };
  return c;
}
const join = (c1, c2, attrs) => chain(c1.near(c2.x, c2.y), c2.near(c1.x, c1.y), attrs);
const joinN = (n, c, attrs) => chain(n, c.near(n.x, n.y), attrs);
function sigil(m, [sid, name]) {
  const old = m.id;
  m.kind = 'sigil'; m.sigil = sid; m.name = name; m.id = 'w_sigil_' + sid;
  for (const o of N) o.links = o.links.map((l) => (l === old ? m.id : l));
  // A Sigil node also keeps its minor's bonus, so it is never a dead step.
}

const center = node({ id: 'w_start_wanderer', kind: 'start', x: 0, y: 0, name: 'Wanderer\'s Crossroads', fx: {}, start_class: 'wanderer',
  flavor: 'No master, no road. Every way leads out from here.', branch: 'Start' });
const H = [];
CLASSES.forEach((C, i) => {
  const a = i * 45 - 90;
  const [x, y] = pol(a, R0);
  C.start = node({ id: `w_start_${C.id}`, kind: 'start', x, y, name: C.id, fx: {}, start_class: C.id, branch: 'Start' });
  const inward = cluster(a, R0 - 250, C.home[0], 5, C.id);
  const left = cluster(a - 15, R0 + 150, C.home[1], 6, C.id);
  const mid = cluster(a, R0 + 290, C.home[2], 8, C.id);
  const right = cluster(a + 15, R0 + 150, C.home[3], 6, C.id);
  C.cl = { inward, left, mid, right };
  joinN(C.start, inward, C.attr); joinN(C.start, left, C.attr); joinN(C.start, right, C.attr);
  join(left, mid, C.attr); join(right, mid, C.attr);
  H.push(cluster(a, 280, HUB[i], 4, 'hub'));
  join(inward, H[i], C.attr);
});
CLASSES.forEach((C, i) => {
  const a = i * 45 - 90 + 22.5, D = CLASSES[(i + 1) % 8], mix = [C.attr[0], D.attr[0]];
  const br = cluster(a, R0 - 10, BRIDGE[i], 6, 'bridge');
  const inn = cluster(a, 510, INNER[i], 6, 'inner');
  join(C.cl.right, br, C.attr); join(D.cl.left, br, D.attr);
  join(C.cl.inward, inn, C.attr); join(D.cl.inward, inn, D.attr);
  join(br, inn, mix);
  join(H[i], H[(i + 1) % 8], mix);
  sigil(br.minors[2], SIGILS[i * 2]); sigil(inn.minors[2], SIGILS[i * 2 + 1]);
  const [kx, ky] = pol(a, R0 + 420);
  const k = node({ id: 'w_key_' + slug(KEY[i][0]), kind: 'keystone', x: kx, y: ky, name: KEY[i][0], fx: KEY[i][1], flavor: KEY[i][2], branch: 'Keystone' });
  joinN(k, br, mix);
});
H.forEach((h) => chain(center, h.near(0, 0), ['vit', 'res']));
// The Wanderer's four old masteries sit around the centre, for classless heroes only.
[['Lone Wolf', { crit: 0.06, atk_pct: 0.25 }], ['Patchwork Armor', { hp_pct: 0.2, def_pct: 0.25, res_all: 0.06 }],
 ['Beggar\'s Fortune', { xp_pct: 0.15, gold_pct: 0.3, loot_pct: 0.3 }], ['Wild Card', { def_pct: -0.1, skill_pct: 0.25, double_strike: 0.2 }]]
  .forEach(([nm, fx], i) => {
    const [x, y] = pol(i * 90 - 45 + 22.5, 120);
    const n = node({ id: 'w_wd_' + slug(nm), kind: 'notable', x, y, name: nm, fx, req_start: 'wanderer', branch: 'Wanderer\'s Path',
      flavor: 'Only a hero without a master finds this.', req_level: 25 });
    link(center, n);
  });

// ---------------------------------------------------------------------------
const ids = new Set();
for (const n of N) { if (ids.has(n.id)) throw new Error('duplicate id ' + n.id); ids.add(n.id); }
const rows = N.map((n, i) => {
  const fx = Object.fromEntries(Object.entries(n.fx ?? {}).map(([k, v]) => [k, r3(v)]));
  const tags = `array[${n.tags.map(q).join(',')}]::text[]`;
  const links = `array[${n.links.map(q).join(',')}]::text[]`;
  return `(${q(n.id)}, 'web', ${q(n.branch)}, 1, ${i}, ${q(n.kind)}, ${q(n.name)}, ${q(n.flavor ?? null)}, 'multi', 0, 1, ${Math.round(n.x)}, ${Math.round(n.y)}, ${links}, ${n.req_level ?? 1}, ${q(n.rule ?? null)}, ${tags}, ${q(JSON.stringify(fx))}::jsonb, ${q(n.start_class ?? null)}, ${q(n.sigil ?? null)}, ${q(n.req_start ?? null)})`;
});
console.log(`-- Generated by scripts/thornweb.mjs: ${N.length} nodes.`);
console.log(`insert into web_new (id, class, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_level, rule, tags, fx, start_class, sigil, req_start) values`);
console.log(rows.join(',\n') + ';');
