import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PATCH_NOTES } from '../../src/lib/patchnotes.ts';

// v0.21.0: the game decides whether to show "What's new" from package.json's version (the patch notes load later,
// on their own), so the newest patch note and package.json must name the same version.
test('package.json version matches the newest patch note', () => {
  const pkg = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8'));
  assert.equal(pkg.version, PATCH_NOTES[0].version);
});
