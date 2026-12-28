// The finder of lost spaces (scripts/spaces.mjs, part of `npm run check`), and what the translators see of a space that is kept with {' '}.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { lostSpaces } from '../../scripts/spaces.mjs';
import { transform } from '../../scripts/i18n-preprocess.js';

const lost = (src: string) => lostSpaces(src).length;

test('a space at the edge of a block or of an element is lost', () => {
  assert.equal(lost('<p>gold{#if n} (−{n} lost){/if}</p>'), 1);
  assert.equal(lost('<p>{#if q}{q} · {/if}{n}</p>'), 1);
  assert.equal(lost('<b>{name}</b><span> · {detail}</span>'), 1);
  assert.equal(lost('<b>{name}</b>{#if stars} <span>{stars}</span>{/if}'), 1);
  assert.equal(lost('<p>{gold} gold{#each mats as m (m.id)} · {m.name}{/each}</p>'), 1);
  assert.equal(lost('<p>{#each quests as q (q.id)} {q.title}.{/each}</p>'), 1, 'between two rounds of a loop');
  assert.equal(lost('<p>{#if a}{@const b = a}{/if}x{#if a}{@const c = a} {c}{/if}</p>'), 1, 'behind a constant');
  assert.equal(lost('{#snippet line()}<b>a</b><i> b</i>{/snippet}'), 1);
});

test('a space that is there, or that nobody needs, is left alone', () => {
  assert.equal(lost("<p>gold{#if n}{' '}(−{n} lost){/if}</p>"), 0);
  assert.equal(lost('<p>gold {#if n}(−{n} lost){/if}</p>'), 0);
  assert.equal(lost('<p>{#if a}One. {:else}Two.{/if} Three.</p>'), 0);
  assert.equal(lost('<div>{a}</div>{#if n} <p>{n}</p>{/if}'), 0);
  assert.equal(lost('<b>{a}</b><span>&nbsp;{b}</span>'), 0);
  assert.equal(lost('<b>{a}</b>{#if n}\n  <span>{n}</span>\n{/if}'), 0, 'a line break is layout');
});

test("{' '} is no part of a sentence: its key is the same with and without it", () => {
  const keys = (src: string) => [...transform(src).keys];
  assert.deepEqual(keys("<p>{n}{#if n}{' '}at the gate of {city}{/if}</p>"), ['at the gate of {0}']);
  assert.deepEqual(keys("<p>{#if n}Houses {n}.{' '}{/if}<b>{city}</b></p>"), ['Houses {0}.']);
  assert.match(transform("<p>{n}{#if n}{' '}at the gate{/if}</p>").code, /\{#if n\}\{' '\}\{__t\("at the gate"\)\}\{\/if\}/);
});
