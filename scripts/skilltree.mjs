// Generates the passive skill tree rows for supabase/migrations/0014_skill_tree.sql.
// Usage: node scripts/skilltree.mjs > /tmp/tree.sql   (then paste between the GENERATED markers)
//
// Each class has one tree. The root sits in the middle and six branches grow outward:
// the three path (subclass) branches point up, lower right and lower left, and three
// general branches sit between them. Any node next to one you own can be learned, so
// heroes can wander into other branches; only a path's capstone needs that path.
// Coordinates are in "steps" from the root (y grows downward, like the screen).

const SUB_ANGLES = [-90, 30, 150];
const UTIL_ANGLES = [-30, 90, 210];
const SCALE = 0.7; // path perks were tuned for 18 points; the tree gives up to 40

const classes = {
  warden: {
    root: ['Oath of the Wall', 'hp_pct', 0.04, 'Every Warden begins with a promise to hold.'],
    subs: ['bulwark', 'thornguard', 'warbringer'],
    utils: [
      ['Might', [['Brawn', 'atk_pct', 0.03, 3], ['Keen Edge', 'crit', 0.01, 3], ['Crushing Blows', 'crit_dmg', 0.10, 2], ['Shield Rush', 'first_strike', 0.20, 2]]],
      ['Grit', [['Toughness', 'hp_pct', 0.03, 3], ['Steel Nerves', 'def_pct', 0.03, 3], ['Stubborn', 'weaken', 0.03, 2], ['Battle Hardened', 'lifesteal', 0.015, 2]]],
      'spoils',
    ],
  },
  arcanist: {
    root: ['Spark of the Old Wood', 'atk_pct', 0.03, 'The first spell every Arcanist learns is to listen.'],
    subs: ['emberwright', 'hexweaver', 'rootcaller'],
    utils: [
      ['Focus', [['Clarity', 'crit', 0.01, 3], ['Arcane Surge', 'crit_dmg', 0.10, 3], ['Overchannel', 'atk_pct', 0.04, 2], ['Quickening', 'double_strike', 0.04, 2]]],
      ['Ward', [['Mana Shell', 'hp_pct', 0.03, 3], ['Blink', 'dodge', 0.01, 3], ['Glyph Armor', 'def_pct', 0.05, 2], ['Hex Mirror', 'thorns', 0.10, 2]]],
      'spoils',
    ],
  },
  ranger: {
    root: ['Call of the Trail', 'dodge', 0.01, 'The valley is wide. A Ranger knows every path.'],
    subs: ['sharpshooter', 'shadowstalker', 'beastmaster'],
    utils: [
      ['Edge', [['Honed', 'atk_pct', 0.03, 3], ['Quick Draw', 'first_strike', 0.20, 3], ['Vital Points', 'crit', 0.015, 2], ['Rapid Fire', 'double_strike', 0.04, 2]]],
      ['Wilds', [['Trailblazer', 'hunt_speed', 0.04, 3], ['Fleet', 'dodge', 0.01, 3], ['Survivalist', 'hp_pct', 0.04, 2], ['Thick Hide', 'def_pct', 0.04, 2]]],
      'spoils',
    ],
  },
};
const SPOILS = ['Spoils', [['Scavenger', 'gold_pct', 0.05, 3], ['Scholar', 'xp_pct', 0.04, 3], ['Trophy Hunter', 'loot_pct', 0.06, 2], ['Wayfinder', 'hunt_speed', 0.04, 2]]];

// The old per-path perks (0004), in tier order: t1a, t1b, t2a, t2b, t3a, t3b, capstone.
const paths = {
  bulwark: [['Iron Skin','def_pct',0.06,3,'Scars harden into plate.'],['Deep Roots','hp_pct',0.05,3],['Intimidate','weaken',0.05,3,'They hesitate. They always hesitate.'],['Second Wind','lifesteal',0.03,3],['Shieldwall','def_pct',0.08,2],['Oakheart','hp_pct',0.08,2],['Unbreakable','def_pct',0.20,1,'The valley could fall. You would not.']],
  thornguard: [['Barbed Mail','thorns',0.15,3],['Hardened','def_pct',0.05,3],['Briar Hide','thorns',0.15,3,'Your skin bristles with green spines.'],['Blood Thorns','lifesteal',0.03,3],['Rooted','hp_pct',0.07,2],['Spite','atk_pct',0.05,2],['Crown of Thorns','thorns',0.50,1,'You and the briars are one now.']],
  warbringer: [['Heavy Blows','atk_pct',0.04,3],['Opening Strike','first_strike',0.25,3],['Cleave','double_strike',0.05,3],['Brutal','crit_dmg',0.15,3],['Bloodlust','lifesteal',0.04,2],['Kingslayer','boss_pct',0.10,2,'Crowns break like anything else.'],['Warlord','atk_pct',0.15,1]],
  emberwright: [['Kindling','atk_pct',0.04,3],['Flashfire','first_strike',0.30,3,'The first spell is always the loudest.'],['Searing Mind','crit',0.02,3],['Combustion','crit_dmg',0.15,3],['Wildfire','double_strike',0.06,2],['Ash Shield','def_pct',0.08,2],['Inferno','atk_pct',0.18,1,'Let it all burn.']],
  hexweaver: [['Withering Curse','weaken',0.05,3],['Soul Siphon','lifesteal',0.03,3],['Ill Omen','crit',0.02,3],['Hex of Plenty','gold_pct',0.08,3,'Their purses feel lighter. Yours, heavier.'],['Doom','boss_pct',0.10,2],['Warding Sigil','hp_pct',0.07,2],['Grand Malediction','weaken',0.20,1,'Even kings kneel to a good curse.']],
  rootcaller: [['Barkskin','def_pct',0.06,3],['Verdant Vigor','hp_pct',0.05,3],['Thornlash','pet',0.08,3,'Vines rise from the ground to whip your foes.'],['Forager','loot_pct',0.10,3],['Lifebloom','lifesteal',0.04,2],['Swift Paths','hunt_speed',0.06,2,'The forest opens a way for you.'],['Heart of the Grove','pet',0.30,1]],
  sharpshooter: [['Steady Aim','crit',0.02,3],['Ambush','first_strike',0.30,3],['Piercing Shots','atk_pct',0.04,3],['Deadeye','crit_dmg',0.15,3],['Volley','double_strike',0.06,2],['Big Game','boss_pct',0.10,2],['Perfect Shot','crit_dmg',0.60,1,'Through the eye. Every time.']],
  shadowstalker: [['Light Feet','dodge',0.015,3],['Pickpocket','gold_pct',0.08,3],['Twin Blades','double_strike',0.05,3],['Vanish','dodge',0.02,3],['Treasure Sense','loot_pct',0.12,2],['Backstab','first_strike',0.40,2],['Phantom','double_strike',0.15,1,'Two of you? Three? Nobody is sure.']],
  beastmaster: [['Wolf Companion','pet',0.08,3,'A grey wolf hunts at your side.'],['Tracker','hunt_speed',0.06,3],['Pack Tactics','atk_pct',0.04,3],['Thick Fur','hp_pct',0.05,3],['Hunting Lore','xp_pct',0.08,2],['Savage Bond','lifesteal',0.04,2],['Alpha','pet',0.30,1,'The whole forest answers your howl.']],
};

const slug = (s) => s.toLowerCase().replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const r3 = (v) => Math.round(v * 1000) / 1000;
const r2 = (v) => Math.round(v * 100) / 100;
function at(angle, r, side) {
  const a = (angle * Math.PI) / 180;
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux;
  return [r2(ux * r + vx * side), r2(uy * r + vy * side)];
}

const rows = [];
function add(n) { rows.push(n); return n.id; }

for (const [cls, def] of Object.entries(classes)) {
  const p = cls.slice(0, 2);
  let sort = 0;
  const root = add({ id: `${p}_root`, cls, sub: null, tier: 1, sort: sort++, kind: 'root', name: def.root[0], flavor: def.root[3],
    effect: def.root[1], per: def.root[2], max: 1, x: 0, y: 0, links: [], reqSub: null, reqLvl: 1 });
  const ringT1b = [];
  def.subs.forEach((sub, i) => {
    const ang = SUB_ANGLES[i];
    const [a1, b1, a2, b2, a3, b3, cap] = paths[sub];
    const mk = (d, tier, r, side, links, kind = 'minor', reqSub = null, reqLvl = 1, scale = SCALE) =>
      add({ id: `${p}_${slug(d[0])}`, cls, sub, tier, sort: sort++, kind, name: d[0], flavor: d[4] ?? null, effect: d[1],
        per: r3(d[2] * scale), max: d[3], x: at(ang, r, side)[0], y: at(ang, r, side)[1], links, reqSub, reqLvl });
    const n1 = mk(a1, 1, 1.25, 0, [root]);
    const n2 = mk(b1, 1, 2.3, 0, [n1]);
    const n3 = mk(a2, 2, 3.3, -0.85, [n2]);
    const n4 = mk(b2, 2, 3.3, 0.85, [n2]);
    const n5 = mk(a3, 3, 4.35, -1.0, [n3], 'notable');
    const n6 = mk(b3, 3, 4.35, 1.0, [n4], 'notable');
    mk(cap, 4, 5.4, 0, [n5, n6], 'keystone', sub, 20, 1);
    ringT1b[i] = n2;
  });
  def.utils.map((u) => (u === 'spoils' ? SPOILS : u)).forEach(([branch, nodes], i) => {
    const ang = UTIL_ANGLES[i];
    const [u1, u2, u3, u4] = nodes;
    const mk = (d, tier, r, side, links) =>
      add({ id: `${p}_${slug(d[0])}`, cls, sub: null, branch, tier, sort: sort++, kind: 'minor', name: d[0], flavor: null,
        effect: d[1], per: d[2], max: d[3], x: at(ang, r, side)[0], y: at(ang, r, side)[1], links, reqSub: null, reqLvl: 1 });
    const n1 = mk(u1, 1, 1.25, 0, [root]);
    // The second node also bridges to the path branches on either side.
    const n2 = mk(u2, 2, 2.3, 0, [n1, ringT1b[i], ringT1b[(i + 1) % 3]]);
    mk(u3, 3, 3.25, -0.7, [n2]);
    mk(u4, 3, 3.25, 0.7, [n2]);
  });
}

// Every id must be unique, every link must point at a real node.
const ids = new Set(rows.map((r) => r.id));
if (ids.size !== rows.length) throw new Error('duplicate perk id');
for (const r of rows) for (const l of r.links) if (!ids.has(l)) throw new Error(`bad link ${r.id} -> ${l}`);

const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const arr = (a) => `'{${a.join(',')}}'`;
console.log('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level) values');
console.log(rows.map((r) =>
  `(${q(r.id)}, ${q(r.cls)}, ${q(r.sub)}, ${q(r.branch ?? null)}, ${r.tier}, ${r.sort}, ${q(r.kind)}, ${q(r.name)}, ${q(r.flavor)}, ${q(r.effect)}, ${r.per}, ${r.max}, ${r.x}, ${r.y}, ${arr(r.links)}, ${q(r.reqSub)}, ${r.reqLvl})`,
).join(',\n') + ';');
console.error(`${rows.length} nodes, ${rows.reduce((a, r) => a + r.max, 0)} ranks`);
