// v0.9.3: generates the data half of supabase/migrations/0062_classless.sql.
// Usage: node scripts/classless.mjs > /tmp/classless.sql
//   * 15 classless skills (scope 'classless': only while you have no class).
//   * The hidden Path of the Wanderer (opens to classless heroes at level 25): a passive tree
//     (class 'wanderer'), 6 skills (scope 'wanderer') and 4 masteries.
// Every number is a first guess to tune.
const r2 = (v) => Math.round(v * 100) / 100;
const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z]+/g, '_').replace(/^_|_$/g, '');
const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const skillCost = (lvl) => (lvl <= 1 ? 20 : Math.round(15 * Math.pow(lvl, 1.6)));
const P = 'physical', M = 'magic', S = 'support';

// [lvl, name, kind, dmg_type, description, fields, {mana, cd}]
const CLASSLESS = [
  [2, 'Dirty Kick', P, 'physical', 'A kick where it hurts. The foe misses its next attack.', { mult: 1.1, stun: true }, { mana: 10, cd: 4 }],
  [5, 'Patch Up', S, 'physical', 'Rags, spit and stubbornness: heal 20% of your max HP.', { heal: 0.2 }, { mana: 12, cd: 5 }],
  [7, 'Rock Throw', P, 'physical', 'Any stone will do. Hit for 140% damage.', { mult: 1.4 }, { mana: 10, cd: 3 }],
  [9, 'Feint', P, 'physical', 'Make it flinch, then hit it: 80% damage, and it hits 30% softer for 2 turns.', { mult: 0.8, weak: 0.3, wturns: 2 }, { mana: 14, cd: 4 }],
  [11, 'Bottle Smash', P, 'physical', 'Break a bottle on the foe: it bleeds for 25% of your attack every turn for 3 turns.', { mult: 1.2, dot: 0.25, dturns: 3 }, { mana: 18, cd: 4 }],
  [14, 'Second Breath', S, 'physical', 'Catch your breath: heal 15% of your max HP and recover 25% of your mana. Costs no mana.', { heal: 0.15, mana: 0.25 }, { mana: 0, cd: 7 }],
  [17, 'Flurry of Fists', P, 'physical', 'Four quick punches of 55% damage.', { mult: 0.55, hits: 4 }, { mana: 22, cd: 4 }],
  [19, 'Makeshift Shield', S, 'physical', 'A pot lid, a plank, a door: a shield of 35% of your max HP.', { shield: 0.35 }, { mana: 20, cd: 6 }],
  [21, 'Hamstring', P, 'physical', 'Cut it low: full damage, and it hits 35% softer for 3 turns.', { mult: 1.0, weak: 0.35, wturns: 3 }, { mana: 24, cd: 5 }],
  [23, 'Gut Punch', P, 'physical', 'A punch that folds it in half: 160% damage, and it misses its next attack.', { mult: 1.6, stun: true }, { mana: 28, cd: 5 }],
  [27, 'Lucky Strike', P, 'physical', 'Sometimes it just works: 220% damage, always a critical hit.', { mult: 2.2, crit: true }, { mana: 35, cd: 6 }],
  [29, 'Desperate Measures', P, 'physical', 'Everything you have left: 150% damage, five times your power on a foe under 30% HP.', { mult: 1.5, exec: 0.3, emult: 5.0 }, { mana: 38, cd: 6 }],
  [33, 'Scrap Bomb', P, 'fire', 'A jar of lamp oil and nails: three blasts of 80% fire damage, and it burns for 3 turns.', { mult: 0.8, hits: 3, dot: 0.4, dturns: 3 }, { mana: 45, cd: 7 }],
  [36, 'Stubborn', S, 'physical', 'Refuse to fall: heal 35% of your max HP, raise a 35% shield and defend this turn.', { heal: 0.35, shield: 0.35, guard: true }, { mana: 40, cd: 8 }],
  [39, "Everyman's Fury", P, 'physical', 'Six blows of 90% damage from someone nobody trained.', { mult: 0.9, hits: 6 }, { mana: 60, cd: 8 }],
];
const WANDERER = [
  [25, 'Road-Worn Resolve', S, 'physical', 'Every road you walked holds you up: heal 30% of your max HP, recover 30% of your mana and raise a 30% shield. Costs no mana.', { heal: 0.3, mana: 0.3, shield: 0.3 }, { mana: 0, cd: 7 }],
  [28, 'Road of Cuts', P, 'physical', 'Eight cuts of 45% damage, and you drain 20% of it as HP.', { mult: 0.45, hits: 8, drain: 0.2 }, { mana: 45, cd: 6 }],
  [31, 'Borrowed Fire', M, 'arcane', 'A spell you once saw an Arcanist cast: 280% arcane magic damage, and it burns for 60% every turn for 4 turns.', { mult: 2.8, dot: 0.6, dturns: 4 }, { mana: 55, cd: 7 }],
  [34, "Nobody's Gambit", P, 'physical', 'All in: 300% damage, always a critical hit, and the foe misses its next attack.', { mult: 3.0, crit: true, stun: true }, { mana: 60, cd: 8 }],
  [37, 'Echo of Every Class', P, 'physical', 'A Warden\'s shield, a Ranger\'s speed, an Arcanist\'s hunger: three hits of 140%, drain 30%, a 30% shield, and the foe hits 30% softer for 2 turns.', { mult: 1.4, hits: 3, drain: 0.3, shield: 0.3, weak: 0.3, wturns: 2 }, { mana: 70, cd: 8 }],
  [40, "Wanderer's End", P, 'physical', 'The last step of a long road: 450% damage, ten times your power on a foe under 35% HP.', { mult: 4.5, exec: 0.35, emult: 10.0 }, { mana: 80, cd: 9 }],
];
const skillRows = [];
function skills(list, scope, sort0) {
  for (const [lvl, name, kind, dt, desc, f, o] of list) {
    skillRows.push(`(${q(slug(name))}, null, ${q(name)}, ${q(desc)}, ${lvl}, ${o.cd}, ${sort0 + lvl}, ${q(scope)}, null, ${q(kind)}, ${o.mana}, ${skillCost(lvl)}, false, `
      + `${f.mult ?? 0}, ${f.hits ?? 1}, ${!!f.crit}, ${!!f.stun}, ${f.heal ?? 0}, ${f.mana ?? 0}, ${f.weak ?? 0}, ${f.wturns ?? 0}, ${f.exec ?? 0}, ${f.emult ?? 0}, `
      + `${f.dot ?? 0}, ${f.dturns ?? 0}, ${!!f.guard}, ${f.drain ?? 0}, ${f.shield ?? 0}, 1, ${q(dt)}, null)`);
  }
}
skills(CLASSLESS, 'classless', 300);
skills(WANDERER, 'wanderer', 400);

// Tree: root + 4 branches (n1, n2, n3a, n3b, n4 notable, keystone lv30, apex lv38).
// n2 nodes also link to the next branch's n2, so the tree is a ring you can walk around.
const BRANCHES = [
  ['Scrapper', -90, [['Bare Knuckles', 'atk_pct', 0.04], ['Scrappy', 'double_strike', 0.04], ['Cheap Shots', 'crit_dmg', 0.12], ['Hungry', 'lifesteal', 0.025],
    ['Street Fighter', 'atk_pct', 0.08], ['Brawler\'s Luck', 'double_strike', 0.2, 'Nobody taught you to fight. That is why nobody can read you.'], ['Nobody\'s Champion', 'atk_pct', 0.3, 'The valley never gave you a banner. You never needed one.']]],
  ['Survivor', 0, [['Thick Skin', 'hp_pct', 0.05], ['Weathered', 'def_pct', 0.05], ['Old Scars', 'res_all', 0.035], ['Light Sleeper', 'dodge', 0.012],
    ['Hard to Kill', 'hp_pct', 0.1], ['Cockroach', 'res_all', 0.12, 'Fire, frost, poison, curses: you have had them all, and here you are.'], ['Unkillable', 'hp_pct', 0.3, 'Death keeps a list. Your name is always at the bottom.']]],
  ['Trickster', 90, [['Quick Hands', 'crit', 0.015], ['Head Start', 'first_strike', 0.2], ['Dirty Tricks', 'weaken', 0.035], ['Improviser', 'skill_pct', 0.05],
    ['Jack of All Trades', 'spell_pct', 0.08], ['Every Trick in the Book', 'skill_pct', 0.3, 'You learned a little from everyone, and it adds up.'], ['Lucky Fool', 'crit', 0.12, 'Fortune favours the bold, and also you.']]],
  ['Road', 180, [['Long Legs', 'hunt_speed', 0.04], ['Pocketful', 'gold_pct', 0.06], ['Sharp Eyes', 'loot_pct', 0.08], ['Lessons of the Road', 'xp_pct', 0.05],
    ['Giant Killer', 'boss_pct', 0.08], ['Thornbreaker', 'thorns', 0.3, 'The briars learned to fear the one who walks alone.'], ['Master of No One', 'boss_pct', 0.35, 'No lord, no guild, no trainer. Just you, and the biggest thing in the valley.']]],
];
function at(angle, r, side) {
  const a = (angle * Math.PI) / 180;
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux;
  return [r2(ux * r + vx * side), r2(uy * r + vy * side)];
}
const rows = [];
let sort = 0;
const add = (n) => (rows.push(n), n.id);
const root = add({ id: 'wd_root', branch: null, tier: 1, kind: 'root', name: 'Nobody\'s Road', flavor: 'You never took an oath. The road took you anyway.',
  effect: 'hp_pct', per: 0.05, max: 1, x: 0, y: 0, links: [], lvl: 25, sort: sort++ });
const n2s = [];
for (const [branch, ang, d] of BRANCHES) {
  const mk = (k, tier, r, side, links, kind, max, lvl = 25) => {
    const [name, effect, per, flavor] = d[k];
    const [x, y] = at(ang, r, side);
    return add({ id: `wd_${slug(name)}`, branch, tier, kind, name, flavor: flavor ?? null, effect, per, max, x, y, links, lvl, sort: sort++ });
  };
  const n1 = mk(0, 1, 1.3, 0, [root], 'minor', 3);
  const n2 = mk(1, 2, 2.35, 0, [n1], 'minor', 3);
  const n3a = mk(2, 2, 3.35, -0.65, [n2], 'minor', 3);
  const n3b = mk(3, 2, 3.35, 0.65, [n2], 'minor', 3);
  const n4 = mk(4, 3, 4.35, 0, [n3a, n3b], 'notable', 2);
  const ks = mk(5, 4, 5.35, 0, [n4], 'keystone', 1, 30);
  mk(6, 5, 6.45, 0, [ks], 'keystone', 1, 38);
  n2s.push(n2);
}
n2s.forEach((id, i) => rows.find((r) => r.id === id).links.push(n2s[(i + 1) % n2s.length]));
const ids = new Set(rows.map((r) => r.id));
if (ids.size !== rows.length) throw new Error('duplicate id');
for (const r of rows) for (const l of r.links) if (!ids.has(l)) throw new Error(`bad link ${r.id} -> ${l}`);
for (let i = 0; i < rows.length; i++) for (let j = i + 1; j < rows.length; j++)
  if (Math.hypot(rows[i].x - rows[j].x, rows[i].y - rows[j].y) < 0.72) throw new Error(`too close ${rows[i].id} ${rows[j].id}`);

const MASTERIES = [
  ['Lone Wolf', { atk_pct: 0.25, crit: 0.06 }, 'No party, no problem.'],
  ['Patchwork Armor', { def_pct: 0.25, hp_pct: 0.2, res_all: 0.06 }, 'Every piece from a different battlefield.'],
  ['Beggar\'s Fortune', { gold_pct: 0.3, loot_pct: 0.3, xp_pct: 0.15 }, 'The road provides, if you look down.'],
  ['Wild Card', { double_strike: 0.2, skill_pct: 0.25, def_pct: -0.1 }, 'Nobody knows what you will do next. Least of all you.'],
];

const out = [];
out.push('-- classless and wanderer skills');
out.push('insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, '
  + 'mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon) values');
out.push(skillRows.join(',\n') + '\non conflict (id) do nothing;');
out.push('\n-- the Path of the Wanderer');
out.push('insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values');
out.push(rows.map((r) => `(${q(r.id)}, 'wanderer', null, ${q(r.branch)}, ${r.tier}, ${r.sort}, ${q(r.kind)}, ${q(r.name)}, ${q(r.flavor)}, ${q(r.effect)}, ${r.per}, ${r.max}, ${r.x}, ${r.y}, '{${r.links.join(',')}}', null, ${r.lvl}, null)`).join(',\n')
  + '\non conflict (id) do nothing;');
out.push('\ninsert into public.masteries (id, class, subclass, name, flavor, effects, sort) values');
out.push(MASTERIES.map(([n, e, f], i) => `(${q(`m_${slug(n)}`)}, 'wanderer', null, ${q(n)}, ${q(f)}, '${JSON.stringify(e)}', ${i})`).join(',\n') + '\non conflict (id) do nothing;');
console.log(out.join('\n'));
console.error(`${skillRows.length} skills, ${rows.length} nodes, ${rows.reduce((a, r) => a + r.max, 0)} ranks, ${MASTERIES.length} masteries`);
