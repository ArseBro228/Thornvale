// v0.36.3: the shared tree is drawn wider than the server's coordinates: nodes stand apart, and names do not cover each other.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql } from './helpers.mjs';
import { WIDE, ROOM, fogOver, spread, placeNames } from '../../src/lib/treespace.ts';

useDb();

const RADIUS = { start: 104, travel: 9, minor: 19, notable: 46, keystone: 54, fork: 29, grow: 46, curse: 50, combo: 42, gate: 92, sigil: 26 };
// The same sizes as in treeart.ts: the Wanderer's crest and those of the hidden classes are smaller.
const CREST = { wanderer: 0.7, deathless: 0.62, tidecaller: 0.62, unwritten: 0.62 };
const reach = (p) => RADIUS[p.kind] * (p.kind === 'start' ? CREST[p.start_class] ?? 1 : 1);
const web = async () => (await sql(`select * from public.perks where class = 'web' order by id`)).map((p) => ({ ...p, x: Number(p.x), y: Number(p.y) }));
const far = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

test('every node has a place, circles keep their shape, and the halves of a fork stay side by side', async () => {
  const nodes = await web(), at = spread(nodes), by = new Map(nodes.map((p) => [p.id, p]));
  assert.equal(Object.keys(at).length, nodes.length);
  for (const p of nodes) {
    assert.ok(Number.isFinite(at[p.id].x) && Number.isFinite(at[p.id].y), p.id);
    if (p.ring) assert.ok(Math.abs(far(at[p.id], at[p.ring]) - far(p, by.get(p.ring)) * ROOM) < 0.01, p.id);
    if (p.kind === 'start') assert.ok(Math.abs(at[p.id].x - p.x * WIDE) < 0.01 && Math.abs(at[p.id].y - p.y * WIDE) < 0.01, p.id);
    const twin = p.fork && nodes.find((q) => q.fork === p.fork && q.id !== p.id);
    if (twin) assert.ok(Math.abs(far(at[p.id], at[twin.id]) - far(p, twin)) < 0.01, p.id);
  }
});

test('no two nodes touch, and there is clearly more room between them than before', async () => {
  const nodes = await web(), at = spread(nodes), before = [], after = [];
  for (const p of nodes) {
    if (p.kind === 'travel') continue;
    let was = Infinity, is = Infinity;
    for (const q of nodes) {
      if (q === p || q.kind === 'travel' || (p.fork && p.fork === q.fork)) continue;
      const r = reach(p) + reach(q);
      was = Math.min(was, far(p, q) - r); is = Math.min(is, far(at[p.id], at[q.id]) - r);
    }
    assert.ok(is > 0, `${p.id} touches a neighbour`);
    before.push(was); after.push(is);
  }
  const middle = (l) => l.sort((a, b) => a - b)[l.length >> 1];
  assert.ok(middle(after) > middle(before) * 1.5, `${middle(before)} -> ${middle(after)}`);
});

test('no name covers another one, in English and in words a third longer', async () => {
  const nodes = await web(), at = spread(nodes), LETTER = 30;
  for (const name of [(p) => p.name, (p) => p.name + 'x'.repeat(Math.round(p.name.length / 3))]) {
    const spots = placeNames(nodes, at, name, reach), boxes = [];
    for (const p of nodes) {
      const s = spots[p.id];
      if (!s) { assert.ok(['travel', 'minor', 'start'].includes(p.kind), p.id); continue; }
      const w = name(p).length * LETTER * 0.54, l = s.anchor === 'start' ? s.x : s.anchor === 'end' ? s.x - w : s.x - w / 2, b = s.y + s.dy * LETTER;
      boxes.push({ id: p.id, l, r: l + w, t: b - LETTER * 0.75, b: b + LETTER * 0.2 });
    }
    const hits = [];
    boxes.forEach((a, i) => boxes.slice(i + 1).forEach((b) => { if (a.l < b.r && b.l < a.r && a.t < b.b && b.t < a.b) hits.push(`${a.id} / ${b.id}`); }));
    assert.deepEqual(hits, []);
  }
});

test('the fog never hides what a hero owns or can take next, and a class starts with its own land only', async () => {
  const nodes = await web(), { sec, opens } = fogOver(nodes, Math.max(...nodes.map((p) => Math.hypot(p.x, p.y))));
  assert.ok(Object.values(sec).filter((s) => s >= 0).length > 300);
  const seen = (own, id) => assert.ok(sec[id] < 0 || opens[own].includes(sec[id]), `${id} stays in the fog for a hero with ${own}`);
  for (const p of nodes) { seen(p.id, p.id); for (const l of p.links) { seen(p.id, l); seen(l, p.id); } }
  const crests = nodes.filter((p) => p.kind === 'start' && !(p.start_class in CREST));
  assert.equal(crests.length, 15);
  assert.equal(new Set(crests.flatMap((p) => { assert.equal(opens[p.id].length, 1, p.id); return opens[p.id]; })).size, 15);
});
