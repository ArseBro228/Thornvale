// v0.43.2: the class preview says what one point of a class's main attribute adds to damage. The numbers live in the client
// (src/lib/classdmg.ts), so here the server's own stat sheet is asked: give a hero 100 points more and see what comes of it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, Player, sql } from './helpers.mjs';
import { ATTACK_PER_POINT, CLASS_DMG, CLASS_HALF, pointDamage } from '../../src/lib/classdmg.ts';

useDb();

// The main attribute as the screens name it (CLASSES in types.ts, which needs the browser to load).
const types = readFileSync(new URL('../../src/lib/types.ts', import.meta.url), 'utf8');
const block = types.slice(types.indexOf('export const CLASSES:'), types.indexOf('export const className'));
const PRIMARY = Object.fromEntries([...block.matchAll(/^  (\w+): \{\n(?:    .*\n)*?    primary: '(\w+)',/gm)].map((m) => [m[1], m[2]]));

test('the client knows the factor of every class', async () => {
  const rows = await sql('select class, dmg::float dmg from public.class_balance');
  assert.deepEqual(Object.fromEntries(rows.map((r) => [r.class, r.dmg])), CLASS_DMG);
  assert.deepEqual(Object.keys(PRIMARY).sort(), Object.keys(CLASS_DMG).sort());
});

test('a point of the main attribute adds what the preview says, with the weapon the trainer hands over', async () => {
  let i = 0;
  for (const cls of Object.keys(CLASS_DMG)) {
    const p = await Player.create(`Dmg${String.fromCharCode(65 + i++)}hero`);
    // Level 70: the soft cap (20 + 4 a level) is far above the points given here.
    await sql(`update public.characters set class = $2, level = 70, str = 10, dex = 10, agi = 10, intellect = 10, spirit = 10, vit = 10, resolve = 10 where id = $1`, [p.heroId, cls]);
    await sql('delete from public.inventory where character_id = $1', [p.heroId]);
    await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, public.class_weapon($2), true, 'hand1')`, [p.heroId, cls]);
    const sheet = async () => (await sql('select atk, matk from public.char_stats($1)', [p.heroId]))[0];
    const gain = async (attr) => {
      const a = await sheet();
      await sql(`update public.characters set ${attr} = ${attr} + 100 where id = $1`, [p.heroId]);
      const b = await sheet();
      await sql(`update public.characters set ${attr} = ${attr} - 100 where id = $1`, [p.heroId]);
      return { atk: b.atk - a.atk, matk: b.matk - a.matk };
    };
    const near = (got, want, what) => assert.ok(Math.abs(got - want) <= 1, `${cls}: ${what} gained ${got}, the preview says ${want}`);
    const main = await gain(PRIMARY[cls]);
    const want = 100 * pointDamage(cls);
    if (cls === 'priest') {
      // The one class whose first weapon does not strike with its main attribute: the preview says so.
      near(main.matk, want, 'spell attack');
      near(main.atk, 0, 'mace attack from Intellect');
      near((await gain('str')).atk, want, 'mace attack from Strength');
    } else near(main.atk, want, 'attack');
    const half = CLASS_HALF[cls];
    if (half) near((await gain(half)).atk, 50 * ATTACK_PER_POINT * CLASS_DMG[cls], `attack from ${half}`);
  }
});
