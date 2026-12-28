import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PATCH_NOTES } from '../../src/lib/patchnotes.ts';
import { hasNews, older } from '../../src/lib/versions.ts';

// v0.21.0: the game decides whether to show "What's new" from package.json's version (the patch notes load later,
// on their own), so the newest patch note and package.json must name the same version.
test('package.json version matches the newest patch note', () => {
  const pkg = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8'));
  assert.equal(pkg.version, PATCH_NOTES[0].version);
});

// v0.42.0: the window "What's new" opened empty on devices that had already seen a newer version than the site has.
test("What's new opens after an update, never after a step back", () => {
  assert.equal(hasNews('0.41.5', '0.41.6'), true);
  assert.equal(hasNews('0.9.9', '0.41.6'), true);
  assert.equal(hasNews('0.41.6', '0.41.6'), false);
  assert.equal(hasNews('0.41.7', '0.41.6'), false, 'the site went back a version');
  assert.equal(hasNews('0.42.0', '0.41.6'), false);
  assert.equal(hasNews(null, '0.41.6'), false, 'the first visit');
  // Whenever it opens, there is a note to show: the newest one is newer than what was seen.
  for (const seen of ['0.1.0', '0.40.3', PATCH_NOTES[1].version]) assert.ok(PATCH_NOTES.some((n) => older(seen, n.version)) && hasNews(seen, PATCH_NOTES[0].version));
});
