// v0.42.0: one thing has one name in Ukrainian (docs/DEVELOPMENT.md, "Translations"). Migration 0328 put the texts right that were there before;
// this looks at the word lists of the releases after it (scripts/l10n<number>/uk.mjs), so that an old name does not come back with a new text.
import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readdirSync } from 'node:fs';

/** Where the English speaks of the thing (and of nothing else that is called so), the Ukrainian must not have the old name. */
const NAMES: { en?: RegExp; not?: RegExp; old: RegExp; say: string }[] = [
  { old: /(?<!\p{L})HP(?!\p{L})/u, say: 'ОЗ' },
  { old: /дерев\p{L}* (навичок|вмінь)/iu, say: 'Дерево умінь' },
  { old: /рюкзак/iu, say: 'наплічник' },
  { en: /\bresource bag/i, old: /торб/iu, say: 'Сумка ресурсів' },
  { en: /\bguide\b/i, old: /довідник/iu, say: 'Посібник' },
  { en: /\bmaps?\b/i, not: /\b(card|deck|chart)/i, old: /(?<!\p{L})карт(а|и|і|у|ою|ах|ами)?(?!\p{L})/iu, say: 'мапа' },
  { en: /\bstorehouse/i, old: /сховищ|комор/iu, say: 'склад' },
  { en: /\bstewards?\b/i, not: /\bgovernor/i, old: /намісник/iu, say: 'управитель' },
  { en: /\bsubclass/i, not: /\bspeciali[sz]/i, old: /спеціалізац/iu, say: 'підклас' },
  { en: /\bbanners?\b/i, not: /\bflag/i, old: /прапор/iu, say: 'стяг' },
  { en: /\bparty\b/i, not: /\bGroup Auto/, old: /(?<!\p{L})(груп|гурт)/iu, say: 'загін' },
  { en: /\bbounty board/i, old: /дошк\p{L}* (нагород|оголошень)/iu, say: 'Дошка винагород' },
  { en: /\b(frost|shadow|arcane) damage/i, old: /мороз|тінню|чарами|таємної шкоди/iu, say: 'шкода холодом, темрявою, таємною магією' },
];
const wrong = (en: string, uk: string) => NAMES.filter((n) => (!n.en || n.en.test(en)) && !n.not?.test(en) && n.old.test(uk)).map((n) => n.say);

test('an old name is known when it is seen, and another thing with the same word is left alone', () => {
  assert.deepEqual(wrong('Open the Resource Bag', 'Відкрий Торбу ресурсів'), ['Сумка ресурсів']);
  assert.deepEqual(wrong('Heal 20 HP', 'Відновлює 20 HP'), ['ОЗ']);
  assert.deepEqual(wrong('Show the map', 'Показати карту'), ['мапа']);
  assert.deepEqual([wrong('Your deck of cards and the map', 'Твоя колода карт і мапа'), wrong('The way to the vault', 'Дорога до сховища'), wrong('Rope Satchel', 'Мотузяна торба'), wrong('Choose a specialization', 'Обери спеціалізацію')], [[], [], [], []]);
});

test('the texts of a new release use the names the game has', async () => {
  const bad: string[] = [], root = new URL('../../scripts/', import.meta.url);
  for (const d of readdirSync(root).filter((n) => Number(/^l10n(\d{4})$/.exec(n)?.[1]) >= 328)) {
    const file = new URL(`${d}/uk.mjs`, root);
    if (!existsSync(file)) continue;
    const { UI = [], NOTES = [], CODE = [], CONTENT = [] } = await import(file.href);
    // an entry of CODE is [code, Ukrainian, English]
    for (const [en, uk] of [...UI, ...NOTES, ...CONTENT, ...CODE.map((r: string[]) => [r[2], r[1]])]) for (const say of wrong(en, uk)) bad.push(`${d}: "${uk.slice(0, 70)}" (${en.slice(0, 50)}): say ${say}`);
  }
  assert.deepEqual(bad, []);
});
