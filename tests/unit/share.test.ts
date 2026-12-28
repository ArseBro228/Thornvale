// A new state of the hero is written into the live one by its differences (src/lib/share.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { share, show } from '../../src/lib/share.ts';
import { moduleOf } from './module.ts';

type Any = any;
const copy = <T>(x: T): T => structuredClone(x);
const frozen = <T>(x: T): T => { if (x && typeof x === 'object') { Object.freeze(x); Object.values(x).forEach(frozen); } return x; };
/** Like Svelte's $state: a write through it stays outside the object it was made of, and is noted. */
function live<T extends object>(value: T, wrote: string[], path = ''): T {
  const own = Array.isArray(value) ? [...value] : { ...value };
  for (const k of Object.keys(own)) (own as Any)[k] = wrap((own as Any)[k], wrote, path ? `${path}.${k}` : k);
  return new Proxy(own, {
    set(t: Any, k, v) { wrote.push(path ? `${path}.${String(k)}` : String(k)); t[k] = wrap(v, wrote, `${path}.${String(k)}`); return true; },
    deleteProperty(t: Any, k) { wrote.push(`-${path ? `${path}.` : ''}${String(k)}`); delete t[k]; return true; },
  }) as T;
}
const made = new WeakSet<object>();
function wrap(v: unknown, wrote: string[], path: string): unknown {
  if (typeof v !== 'object' || v === null || made.has(v)) return v;
  const p = live(v, wrote, path);
  made.add(p);
  return p;
}
/** Takes `now` over as the game does; gives back what was written. */
function take(l: object, was: object, now: object): { next: Any; wrote: string[] } {
  const next = share(was, now);
  const before = log.length;
  show(l, was, next);
  return { next, wrote: log.slice(before) };
}
const log: string[] = [];
const start = <T extends object>(x: T): T => live(x, log) as T;

const hero = () => ({ character: { id: 'h', gold: 10, hp: 50 }, inventory: [{ id: 'a', plus: 1, item: { name: 'Axe' } }, { id: 'b', plus: 0, item: { name: 'Bow' } }, { id: 'c', plus: 3, item: { name: 'Cap' } }], battle: null as Any });

test('an answer without news writes nothing', () => {
  const was = frozen(hero()), l = start(was);
  const { next, wrote } = take(l, was, copy(was));
  assert.equal(next, was, 'the old object stays');
  assert.deepEqual(wrote, []);
});

test('one gold more is one write, and the pieces of gear stay the same objects', () => {
  const was = frozen(hero()), l = start(was), axe = l.inventory[0], bag = l.inventory;
  const now = copy(was) as Any; now.character.gold = 11;
  const { next, wrote } = take(l, was, now);
  assert.deepEqual(wrote, ['character.gold']);
  assert.equal(next.inventory, was.inventory);
  assert.equal(l.inventory, bag);
  assert.equal(l.inventory[0], axe);
  assert.equal(l.character.gold, 11);
});

test('a piece that leaves the bag does not touch the others: they move up as they are', () => {
  const was = frozen(hero()), l = start(was), [, bow, cap] = l.inventory;
  const now = copy(was); now.inventory.splice(0, 1);
  const { wrote } = take(l, was, now);
  assert.deepEqual(copy(l.inventory.map((x) => ({ ...x, item: { ...x.item } }))), now.inventory);
  assert.equal(l.inventory[0], bow);
  assert.equal(l.inventory[1], cap);
  assert.ok(wrote.every((w) => /^inventory\.(\d|length)$/.test(w)), `only places are written, no piece: ${wrote.join(' ')}`);
});

test('a new fight is a new object, a turn of the same fight is not', () => {
  const was = { ...hero(), battle: { id: 7, turn: 1, log: [{ t: 'a' }] } }, l = start(was), fight = l.battle;
  const turn = copy(was); turn.battle.turn = 2; turn.battle.log.push({ t: 'b' });
  const one = take(l, was, turn);
  assert.equal(l.battle, fight);
  assert.deepEqual(one.wrote.sort(), ['battle.log.1', 'battle.turn']);
  const other = copy(turn); other.battle = { id: 8, turn: 1, log: [] };
  take(l, one.next, other);
  assert.notEqual(l.battle, fight, 'whoever still holds the last fight goes on seeing the last fight');
  assert.equal(fight.id, 7);
  assert.equal(l.battle.id, 8);
});

test('rows with one id twice never become one row', () => {
  // Two wolves of a pack have the same id.
  const pack = (a: number, b: number) => ({ pack: [{ id: 'wolf', hp: a }, { id: 'wolf', hp: b }] });
  const was = pack(9, 9), l = start(was);
  const { next } = take(l, was, pack(5, 9));
  assert.deepEqual(l.pack.map((p) => p.hp), [5, 9]);
  const { next: last } = take(l, next, pack(9, 9));
  take(l, last, pack(9, 3));
  assert.deepEqual(l.pack.map((p) => p.hp), [9, 3]);
});

test('whatever changes, the live state shows the new answer, and neither answer is written to', () => {
  let seed = 7;
  const rnd = (n: number) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor((seed / 2147483648) * n); };
  const row = (): Any => (rnd(6) ? { id: 'abcdef'[rnd(6)], n: rnd(3), ...(rnd(2) ? { more: { k: rnd(3), l: Array.from({ length: rnd(3) }, () => rnd(3)) } } : {}) } : rnd(3));
  const state = (): Any => ({ n: rnd(3), rows: Array.from({ length: rnd(7) }, row), ...(rnd(2) ? { side: rnd(2) ? row() : null } : {}), ...(rnd(3) ? { list: Array.from({ length: rnd(4) }, () => rnd(2)) } : {}) });
  const plain = (x: Any): Any => (Array.isArray(x) ? Array.from({ length: x.length }, (_, i) => plain(x[i])) : x && typeof x === 'object' ? Object.fromEntries(Object.keys(x).map((k) => [k, plain(x[k])])) : x);
  for (let round = 0; round < 400; round++) {
    let was = frozen(state());
    const l = start(was);
    for (let step = 0; step < 12; step++) {
      // Now and then only a small change, as in the game.
      const now = frozen(rnd(3) ? { ...copy(was), rows: copy(was.rows).filter(() => rnd(5)).concat(rnd(3) ? [] : [row()]) } : state());
      const next = share(was, now);
      assert.deepEqual(next, now);
      show(l, was, next);
      assert.deepEqual(plain(l), plain(now));
      was = next;
    }
  }
});

test('with Svelte\'s own state: only what shows a changed value works again', async () => {
  const m = await moduleOf(`
    import { flushSync } from 'svelte';
    import { share, show } from './share.ts';
    export function play(first, answers) {
      const game = $state({ me: first }), runs = { gold: 0, tiles: 0, bag: 0 };
      let was = first;
      const end = $effect.root(() => {
        const me = $derived(game.me);
        $effect(() => { void me.character.gold; runs.gold++; });
        for (const i of [0, 1, 2]) $effect(() => { void me.inventory[i]?.item.name; void me.inventory[i]?.plus; runs.tiles++; });
        $effect(() => { void me.inventory.map((x) => x.id).join(); runs.bag++; });
      });
      flushSync();
      const out = [{ ...runs }];
      for (const now of answers) {
        const next = share(was, now), before = { ...runs };
        show(game.me, was, next);
        was = next;
        flushSync();
        out.push({ gold: runs.gold - before.gold, tiles: runs.tiles - before.tiles, bag: runs.bag - before.bag });
      }
      const end_state = JSON.stringify(game.me);
      end();
      return { out, end_state };
    }`, /\/share\.ts$/, {}, 'client');
  const gold = hero(); gold.character.gold = 11;
  const better = copy(gold); better.inventory[1].plus = 7;
  const sold = copy(better); sold.inventory.splice(0, 1);
  const { out, end_state } = m.play(hero(), [copy(hero()), gold, better, sold]);
  assert.deepEqual(out, [
    { gold: 1, tiles: 3, bag: 1 },
    { gold: 0, tiles: 0, bag: 0 },     // no news: nobody works
    { gold: 1, tiles: 0, bag: 0 },     // gold: only the purse
    { gold: 0, tiles: 1, bag: 0 },     // one piece got better: only its tile
    { gold: 0, tiles: 3, bag: 1 },     // one was sold: its place and those behind it
  ]);
  assert.deepEqual(JSON.parse(end_state), sold);
});

test('nobody writes into the hero\'s state past the one place that takes it over (showMe, patchMe)', () => {
  const files = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((f) => (f.isDirectory() ? files(`${d}/${f.name}`) : /\.(ts|svelte)$/.test(f.name) ? [`${d}/${f.name}`] : []));
  const direct = files('src').flatMap((f) => [...readFileSync(f, 'utf8').matchAll(/\bgame\.me[!?]?(\.[\w.!?[\]]+)?\s*(=(?![=>])|\+=|-=|\+\+|--)[^\n]*/g)].map((m) => `${f}: ${m[0]}`));
  assert.deepEqual(direct, ['src/lib/game.svelte.ts: game.me = s;']);
});

test('an effect waits for a value of the hero\'s state, never for a thing in it: a thing stays the same object while its inside changes', () => {
  const values = /(\.|\b)(id|location|city_spot|action|action_zone|class|level|gold)$/;
  const files = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((f) => (f.isDirectory() ? files(`${d}/${f.name}`) : /\.(ts|svelte)$/.test(f.name) ? [`${d}/${f.name}`] : []));
  const things = files('src').flatMap((f) => [...readFileSync(f, 'utf8').matchAll(/\bvoid ((?:game\.)?me\b[\w.!?[\]]*)/g)].filter((m) => !values.test(m[1])).map((m) => `${f}: ${m[0]}`));
  assert.deepEqual(things, []);
});
