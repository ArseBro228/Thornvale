// v0.42.0 (migration 0328): a shorter key takes its translation along, each thing has one Ukrainian name, and what an admin typed stays as it is.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { useDb, sql } from './helpers.mjs';

useDb();
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];
const file = readFileSync(new URL('../../supabase/migrations/0328_plain_words.sql', import.meta.url), 'utf8');

// stamped like admin_tr_set does it: everything of one call has the same moment
const put = (rows, by) => sql(`insert into public.translations (lang, section, key, text, source, updated_by, updated_at)
  select 'ua', x.s, x.k, x.t, x.src, $2, now() from jsonb_to_recordset($1::jsonb) as x(s text, k text, t text, src text)
  on conflict (lang, section, key) do update set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = excluded.updated_at`, [JSON.stringify(rows), by]);
const words = async () => Object.fromEntries((await sql(`select key, text from public.translations where lang = 'ua'`)).map((r) => [r.key, r.text]));
const rev = () => one(`select rev from public.languages where code = 'ua'`);

test('old names give way to the one name, whole words only and only where the English speaks of the thing; admins keep their own words', async () => {
  await sql(`insert into public.languages (code, name, native, published) values ('ua', 'Ukrainian', 'Українська', false) on conflict do nothing`);
  await put([
    { s: 'ui', k: 'Open the Resource Bag', t: 'Відкрий Торбу ресурсів' }, { s: 'content', k: 'Rope Satchel', t: 'Мотузяна торба' }, { s: 'ui', k: 'your pouch and your bag', t: 'торбинка й торба' },
    { s: 'ui', k: 'The map', t: 'Карта' }, { s: 'ui', k: 'Your deck of cards', t: 'Колода карт' }, { s: 'content', k: 'Heal 20% of your max HP.', t: 'Відновіть 20% вашого макс. HP.' },
    { s: 'ui', k: 'The steward waits', t: 'Намісник чекає' }, { s: 'ui', k: 'The governor waits', t: 'Намісник чекає' }, { s: 'code', k: 'e_x', src: 'The storehouse is empty', t: 'Зі сховища нічого не взяти' },
    { s: 'ui', k: '{0}at {1}', t: '{0}біля {1}' },
  ], 'v0.41.0 migration');
  await put([{ s: 'ui', k: 'Bounty board', t: 'Дошка нагород' }, { s: 'ui', k: 'Rings', t: 'Каблучки' }, { s: 'ui', k: '{0}· you are here', t: '{0}· ось і ти' }], 'Admin One');
  // a file loaded in the Localization tab: many texts in one moment
  await put([{ s: 'ui', k: '✦ Open the skill tree', t: '✦ Відкрити дерево навичок' }, { s: 'ui', k: 'Crude', t: 'Грубий' }, ...Array.from({ length: 20 }, (_, i) => ({ s: 'ui', k: `Line ${i}`, t: `Рядок ${i}` }))], 'Admin Two');
  const before = await rev();
  await sql(file);
  const w = await words();
  assert.deepEqual([w['Open the Resource Bag'], w['Rope Satchel'], w['your pouch and your bag']], ['Відкрий Сумку ресурсів', 'Мотузяна торба', 'торбинка й сумка']);
  assert.deepEqual([w['The map'], w['Your deck of cards'], w['Heal 20% of your max HP.']], ['Мапа', 'Колода карт', 'Відновіть 20% ваших макс. ОЗ.']);
  assert.deepEqual([w['The steward waits'], w['The governor waits'], w.e_x], ['Управитель чекає', 'Намісник чекає', 'Зі складу нічого не взяти']);
  // an admin's words, also under a key that got shorter
  assert.deepEqual([w['Bounty board'], w.Rings, w['· you are here']], ['Дошка нагород', 'Каблучки', '· ось і ти']);
  // but what came with a file is put right like the texts of a migration
  assert.deepEqual([w['✦ Open the skill tree'], w.Crude, w['Line 7']], ['✦ Відкрити дерево умінь', 'Груба', 'Рядок 7']);
  assert.equal(w['at {0}'], 'біля {0}');
  assert.equal(w.Belts, 'Пояси', 'a word nobody asked for before');
  assert.ok(await rev() > before, 'players load the new words');
});

test('run once more it changes nothing, and nobody loads the words again', async () => {
  const [w, r] = [await words(), await rev()];
  await sql(file);
  assert.deepEqual([await words(), await rev()], [w, r]);
});
