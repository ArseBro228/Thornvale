// The first choices (components/Chooser.svelte): every people of the game has its line, the classes it fits and a portrait that exists;
// every kingdom has the painting of its capital. A new people or a new portrait set shows up here.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';

const src = (f: string) => readFileSync(new URL(`../../src/${f}`, import.meta.url), 'utf8');
const art = new Set(readdirSync(new URL('../../src/assets/art/', import.meta.url)).map((f) => f.replace(/\.webp$/, '')));
const picker = src('components/RacePicker.svelte');
const peoples = [...new Set([...art].map((f) => /^hero-([a-z]+)-/.exec(f)?.[1]).filter((r) => r && r !== 'any'))].sort();

test('every people has one line, its classes and a portrait of its own', () => {
  assert.equal(peoples.length, 6);
  const fits = [...picker.matchAll(/^ {4}(\w+): \{ cls: \[([^\]]+)\], look: '(m|f)' \}/gm)].map((m) => ({ race: m[1], cls: m[2].match(/\w+/g)!, look: m[3] }));
  assert.deepEqual(fits.map((f) => f.race).sort(), peoples);
  const lines = /const LINE[^{]*\{([\s\S]*?)\n {2}\}/.exec(picker)![1];
  const classes = new Set(/CLASS_ORDER: ClassId\[\] = \[([^\]]+)\]/.exec(src('lib/classinfo.ts'))![1].match(/\w+/g));
  for (const f of fits) {
    assert.match(lines, new RegExp(`\\b${f.race}: '[^']+\\.'`), `no line for ${f.race}`);
    assert.ok(art.has(`hero-${f.race}-${f.cls[0]}-${f.look}`), `no portrait hero-${f.race}-${f.cls[0]}-${f.look}`);
    for (const c of f.cls) assert.ok(classes.has(c), `${f.race}: ${c} is no class one can choose`);
  }
});

test('every choice that makes a hero stands in one frame, and the journeys find its rows and the one button', () => {
  for (const [f, kind] of [['RacePicker', 'race'], ['SidePicker', 'side'], ['ClassChooser', 'cls'], ['SpecChooser', 'way']]) {
    const s = src(`components/${f}.svelte`);
    assert.match(s, new RegExp(`<Chooser kind="${kind}"`), f);
    assert.doesNotMatch(s, /role="dialog"|class="primary/, `${f}: the window and the gold button are the frame's`);
  }
  const frame = src('components/Chooser.svelte');
  assert.equal(frame.match(/class="primary/g)?.length, 1);
  assert.match(frame, /class="opt \{kind\}"/);
  assert.match(frame, /loading="lazy"/);   // no portrait comes before its row is in sight
});

test('a subclass or a specialization is taken in the window only, and not before its level', () => {
  const s = src('components/SpecChooser.svelte');
  assert.equal(s.match(/choose(Role|Subclass|SecondSpec)\(/g)?.length, 3);
  assert.match(/async function take\(\)[\s\S]*?\n {2}\}/.exec(s)![0], /chooseRole\(id\)[\s\S]*chooseSecondSpec\(id\)[\s\S]*chooseSubclass\(id\)/);
  assert.match(s, /busy=\{game\.busy \|\| !ready\}/);
});

test('every capital has its painting', () => {
  for (const city of ['skarnhold', 'saltgrave', 'aurelis', 'emberdeep', 'lirethal', 'crownwatch', 'ashcross']) assert.ok(art.has(`city-${city}`), city);
});
