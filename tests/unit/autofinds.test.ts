// The report of Auto-Battle (src/lib/autofinds.ts): what beats the gear that is worn now stands first, each find with its own piece in the bag.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { betterFinds, fateOf, groundLeft } from '../../src/lib/autofinds.ts';

const it = (id: string, rarity: string, why: string | null, fate: 'kept' | 'dismantled' | 'left' = 'kept') => ({ id, name: id, rarity, slot: 'chest', why, fate });
const piece = (id: number, item: string, rarity: string, equipped = false) => ({ id, equipped, rarity: rarity as never, acquired_at: `2026-12-28T09:0${id}:00Z`, item: { id: item } });

test('only what was better when it fell, lies in the bag and still beats what is worn comes first; the rarest on top', () => {
  const items = [it('cap', 'rare', 'better'), it('boots', 'epic', 'empty slot'), it('belt', 'rare', 'rarity'), it('robe', 'epic', 'better', 'dismantled'), it('ring', 'rare', 'better'), it('sold', 'epic', 'better')];
  const bag = [piece(1, 'cap', 'rare'), piece(2, 'boots', 'epic'), piece(3, 'belt', 'rare'), piece(4, 'ring', 'rare')];
  const best = betterFinds(items, bag, (p) => p.item.id !== 'ring');   // a better ring has been put on since
  assert.deepEqual(best.map((b) => [b.it.id, b.piece.id]), [['boots', 2], ['cap', 1]]);
});

test('one piece in the bag answers for one find, and what is worn already answers for none', () => {
  const two = [it('cap', 'rare', 'better'), it('cap', 'rare', 'better')];
  assert.deepEqual(betterFinds(two, [piece(1, 'cap', 'rare')], () => true).map((b) => b.piece.id), [1]);
  assert.deepEqual(betterFinds(two, [piece(1, 'cap', 'rare', true)], () => true), []);
  assert.deepEqual(betterFinds(two, [piece(1, 'cap', 'epic')], () => true), []);
});

test('an older report without a fate still knows what was taken apart', () => {
  assert.deepEqual([fateOf({ salvaged: true }), fateOf({ salvaged: false }), fateOf({ fate: 'left', salvaged: false })], ['dismantled', 'kept', 'left']);
});

test('what a full bag left behind lies for 30 minutes after the end of the run at most', () => {
  const end = '2026-12-28T09:00:00Z', at = (m: number) => Date.parse(end) + m * 60_000;
  assert.deepEqual([groundLeft(end, at(0)), groundLeft(end, at(12)), groundLeft(end, at(29.5)), groundLeft(end, at(31)), groundLeft(null, at(90))], [30, 18, 1, 0, 30]);
});
