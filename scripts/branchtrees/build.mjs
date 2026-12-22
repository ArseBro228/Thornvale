#!/usr/bin/env node
// v0.34.9 "Sixteen trees": lays every subclass branch out as a tree with roots, a trunk, five boughs and five crowns.
//
//   TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres node scripts/branchtrees/build.mjs > /tmp/branch.jsonl
//
// Reads the branches of 0127-0258 from a database (every node keeps its id and its numbers, except the two late powers of
// each crown, which get a name and an extra effect of their own) and adds the nodes of crowns.mjs and trunks.mjs.
// Prints the rows for the temporary table br_new of supabase/migrations/0259_sixteen_trees.sql.
// The same places are drawn by src/lib/treeart.ts (boughs, leaves): keep CROWN_AT and bough() there in step.
import pg from 'pg';
import { CROWNS } from './crowns.mjs';
import { DARK, GRAFT, TRUNKS } from './trunks.mjs';

const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const old = (await db.query(`select * from public.perks where class = 'branch'`)).rows;
const roles = (await db.query('select id, name from public.class_roles order by sort')).rows;
const specs = (await db.query('select id, name, role from public.subclasses where role is not null order by sort, id')).rows;
await db.end();
if (old.some((p) => p.kind === 'graft')) throw new Error('run on a database without 0259');
const by = Object.fromEntries(old.map((p) => [p.id, p]));

export const CROWN_AT = [[-1010, -40], [-590, -640], [0, -850], [590, -640], [1010, -40]];
const R = 150;
/** The bough from the top of the trunk to a crown, as a cubic curve. */
const bough = (i) => {
  const [x, y] = CROWN_AT[i];
  return [[Math.sign(x) * 34, 400], [x * 0.18, 180 + Math.abs(i - 2) * 60], [x * 0.8, y + 205 + 330 - (Math.abs(i - 2) === 2 ? 120 : 0)], [x, y + 154]];
};
const on = (p, t) => { const u = 1 - t; return [0, 1].map((k) => u * u * u * p[0][k] + 3 * u * u * t * p[1][k] + 3 * u * t * t * p[2][k] + t * t * t * p[3][k]); };
const r3 = (v) => Math.round(v * 1000) / 1000;
const scaled = (fx, k) => Object.fromEntries(Object.entries(fx).filter(([, v]) => v > 0).map(([e, v]) => [e, r3(v * k)]));
const plus = (...l) => l.reduce((o, fx) => { for (const [k, v] of Object.entries(fx)) o[k] = r3((o[k] ?? 0) + v); return o; }, {});

const out = [];
let sort = 0;
/** A node of the tree. One that is there already keeps what is not named here. */
function put(id, x, y, links, o = {}) {
  out.push({ id, sort: sort++, x: Math.round(x), y: Math.round(y), links, ...o });
  return id;
}
for (const role of roles) {
  const T = TRUNKS[role.id], b = (s) => `b_${role.id}_${s}`, mine = old.filter((p) => p.req_role === role.id);
  if (!T) throw new Error(`no trunk for ${role.id}`);
  sort = 0;
  const base = { req_role: role.id, branch: role.name };
  const add = (id, kind, name, fx, flavor, lvl, x, y, links, o = {}) => put(id, x, y, links, { ...base, kind, name, fx, flavor, req_level: lvl, ...o });
  // ---- the trunk
  put(b('root'), 0, 905, []);
  put(b('t1'), 0, 745, [b('root')]);
  put(b('t2'), 0, 625, [b('t1')]);
  const [n1, f1, w1, n2, f2, w2] = T.fork;
  const A = add(b('fork_a'), 'fork', n1, f1, w1, 12, -33, 475, [b('t2')], { fork: b('fork') });
  const B = add(b('fork_b'), 'fork', n2, f2, w2, 12, 33, 475, [b('t2')], { fork: b('fork') });
  const top = put(b('fork'), 0, 335, [b('t2'), A, B]);
  // ---- small boughs: the masteries and the graft
  const mast = mine.filter((p) => p.mastery && !p.subclass_id && p.id !== b('t2')).sort((p, q) => p.req_level - q.req_level);
  const at = { 10: [-350, 635, 't1'], 15: [355, 530, 't2'], 25: [-355, 390, 't2'] };
  for (const p of mast) {
    const [x, y, l] = at[p.req_level] ?? [];
    if (!l) throw new Error(`${p.id}: no place on the trunk`);
    put(p.id, x, y, [b(l)], DARK.includes(p.mastery.replace(/^m_/, '')) ? { kind: 'curse' } : {});
  }
  if (by.nc_dread_command.req_role === role.id) put('nc_dread_command', 330, 690, [b('t1')]);
  add(b('graft'), 'graft', GRAFT[0], {}, GRAFT[2], 45, 350, 370, [b('t2')], { rule: GRAFT[1] });
  // ---- the roots: the late levels
  put(b('d1'), 0, 1090, [b('root')]);
  put(b('d2'), -270, 1190, [b('d1')]);
  put(b('d3'), -450, 1262, [b('d2')]);
  put(b('d4'), -640, 1300, [b('d3')]);
  add(b('combo'), 'combo', T.combo[0], T.combo[1], T.combo[2], 40, 270, 1190, [b('d1')]);
  add(b('curse'), 'curse', T.curse[0], T.curse[1], T.curse[2], 50, 620, 1290, [b('combo')]);

  // ---- the five crowns
  const five = specs.filter((s) => s.role === role.id);
  if (five.length !== 5) throw new Error(`${role.id} has ${five.length} specializations`);
  five.forEach((s, i) => {
    const C = CROWNS[s.id], [x, y] = CROWN_AT[i], bo = bough(i);
    if (!C) throw new Error(`no crown for ${s.id}`);
    // the old road: first named node, two masteries, keystone, then six late nodes
    const road = [];
    for (let p = mine.find((q) => q.subclass_id === s.id && q.links.includes(b('fork'))); p; p = mine.find((q) => q.subclass_id === s.id && q.links.includes(p.id))) road.push(p);
    if (road.length !== 10 || road[3].kind !== 'keystone') throw new Error(`${s.id}: ${road.map((p) => p.id)}`);
    const [k0, m1, m2, cap, x1, x2, x3, x4, x5, x6] = road.map((p) => p.id);
    const own = { req_role: role.id, branch: s.name, subclass_id: s.id, req_subclass: s.id };
    const say = (id, kind, name, fx, flavor, lvl, [px, py], links, o = {}) => put(id, px, py, links, { ...own, kind, name, fx, flavor, req_level: lvl, ...o });
    const pt = (j) => { const a = ((90 + j * 45) * Math.PI) / 180; return [x + Math.cos(a) * R, y + Math.sin(a) * R]; };
    const F = on(bo, 0.48), N = on(bo, 0.77);
    const fa = say(`${s.id}_fork_a`, 'fork', C.fork[0], C.fork[1], null, 20, [F[0] - 33, F[1]], [top], { fork: `${s.id}_fork` });
    const fb = say(`${s.id}_fork_b`, 'fork', C.fork[2], C.fork[3], null, 20, [F[0] + 33, F[1]], [top], { fork: `${s.id}_fork` });
    const n0 = say(`${s.id}_n0`, 'minor', s.name, { hp_pct: 0.03, res_all: 0.01 }, null, 20, N, [top, fa, fb]);
    const inRing = { ring: cap };
    put(k0, ...pt(0), [n0], inRing);
    const n1 = say(`${s.id}_n1`, 'minor', s.name, scaled(road[0].fx, 0.25), null, 22, pt(1), [k0], inRing);
    put(m1, ...pt(2), [n1], inRing);
    put(x1, ...pt(3), [m1], { ...inRing, req_level: 28 });
    const g = say(`${s.id}_grow`, 'grow', C.grow[0], C.grow[1], C.grow[5], 30, pt(4), [x1], { ...inRing, grow: { deed: C.grow[2], goal: C.grow[3], steps: C.grow[4] } });
    put(x2, ...pt(5), [g], { ...inRing, req_level: 32 });
    put(m2, ...pt(6), [x2], inRing);
    say(`${s.id}_n2`, 'minor', s.name, scaled(road[3].fx, 0.25), null, 25, pt(7), [m2, k0], inRing);
    put(cap, x, y, [k0, g], { ring_fx: C.ring, ring_n: 8 });
    put(x3, x, y - 268, [g], { name: C.high[0], flavor: C.high[1] });
    put(x4, x - 66, y - 352, [x3]);
    put(x5, x + 66, y - 352, [x3]);
    put(x6, x, y - 442, [x4, x5], { name: C.last[0], flavor: C.last[2], fx: plus(scaled(by[x6].fx, 0.75), C.last[1]) });
  });
  const left = mine.filter((p) => !out.some((q) => q.id === p.id));
  if (left.length) throw new Error(`${role.id}: no place for ${left.map((p) => p.id)}`);
}
const ids = new Set(out.map((p) => p.id));
if (ids.size !== out.length) throw new Error('two nodes share an id');
for (const p of out) for (const l of p.links) if (!ids.has(l)) throw new Error(`${p.id} -> ${l}`);
if (process.argv[1]?.endsWith('build.mjs')) {
  console.log(out.map((p) => JSON.stringify(Object.fromEntries(Object.entries(p).filter(([, v]) => v !== null && !(Array.isArray(v) && !v.length))))).join(',\n'));
  console.error(`${out.length} nodes, ${out.length - old.length} new`);
}
