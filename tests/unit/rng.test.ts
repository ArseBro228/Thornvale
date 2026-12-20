// v0.31.1: the browser's counter-based generator. tests/db/rng.test.mjs compares it with the database value by
// value; here are the known answers (so it is right even without a database) and its behaviour.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash, createHmac } from 'node:crypto';
import { sha256, hmac, hexToBytes, bytesToHex, rngRaw, rngFloat, rngInt, rngPick, setSeeds, clearSeeds, seedAt, seedsDue, cosmetic, cosmeticInt, worldRoll } from '../../src/lib/rng.ts';

const enc = new TextEncoder();

test('SHA-256 and HMAC-SHA-256 give the published test vectors', () => {
  // FIPS 180-4 examples
  assert.equal(bytesToHex(sha256(enc.encode(''))), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  assert.equal(bytesToHex(sha256(enc.encode('abc'))), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  assert.equal(bytesToHex(sha256(enc.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'))),
    '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');
  // RFC 4231 test cases 1, 2 and 6 (a key longer than a block)
  assert.equal(bytesToHex(hmac(hexToBytes('0b'.repeat(20)), enc.encode('Hi There'))),
    'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7');
  assert.equal(bytesToHex(hmac(enc.encode('Jefe'), enc.encode('what do ya want for nothing?'))),
    '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843');
  assert.equal(bytesToHex(hmac(hexToBytes('aa'.repeat(131)), enc.encode('Test Using Larger Than Block-Size Key - Hash Key First'))),
    '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54');
});

test('the same as the platform\'s own crypto for every length around the block edges', () => {
  for (let n = 0; n <= 200; n++) {
    const m = new Uint8Array(n).map((_, i) => (i * 31 + n) & 255);
    assert.equal(bytesToHex(sha256(m)), createHash('sha256').update(m).digest('hex'), `sha256 of ${n} bytes`);
    const k = new Uint8Array((n * 7) % 150).map((_, i) => (i * 17 + 3) & 255);
    assert.equal(bytesToHex(hmac(k, m)), createHmac('sha256', k).update(m).digest('hex'), `hmac ${k.length}/${n}`);
  }
});

test('fixed vectors (the database test checks the very same ones)', () => {
  const key = hexToBytes('01');
  const b = Buffer.alloc(8); b.writeDoubleBE(rngFloat(key, 'a', 1));
  assert.equal(b.toString('hex'), '3f17ae9d752ae000');
  assert.equal(rngInt(key, 'a', 1, 6), 5);
});

test('a value depends only on key, stream and index: any order, any time, nothing stored', () => {
  const key = hexToBytes('2a'.repeat(32));
  const forward = Array.from({ length: 100 }, (_, i) => rngFloat(key, 's', i));
  const backward = Array.from({ length: 100 }, (_, i) => rngFloat(key, 's', 99 - i)).reverse();
  assert.deepEqual(forward, backward);
  assert.equal(rngFloat(key, 's', 123456789012), rngFloat(key, 's', 123456789012n));
  assert.notEqual(rngFloat(key, 's', 5), rngFloat(key, 't', 5));
  assert.notEqual(rngFloat(key, 's', 5), rngFloat(hexToBytes('2b'.repeat(32)), 's', 5));
  assert.equal(bytesToHex(rngRaw(key, 's', 5, 1)).length, 64);
  assert.notEqual(bytesToHex(rngRaw(key, 's', 5, 0)), bytesToHex(rngRaw(key, 's', 5, 1)));
});

test('distribution: floats are even, whole numbers carry no modulo bias', () => {
  const key = hexToBytes('07');
  const N = 100_000;
  const bins = new Array(100).fill(0);
  let sum = 0;
  for (let i = 0; i < N; i++) { const x = rngFloat(key, 'dist', i); assert.ok(x >= 0 && x < 1); bins[Math.floor(x * 100)]++; sum += x; }
  const chi = bins.reduce((a, c) => a + (c - N / 100) ** 2 / (N / 100), 0);
  assert.ok(chi < 148.23, `chi2 ${chi}`);                       // 99 degrees of freedom, p = 0.001
  assert.ok(Math.abs(sum / N - 0.5) < 0.005);
  const die = new Array(6).fill(0);
  for (let i = 0; i < 60_000; i++) die[rngInt(key, 'die', i, 6)]++;
  assert.ok(die.reduce((a, c) => a + (c - 10_000) ** 2 / 10_000, 0) < 20.52, die.join(','));
  // n = 3 * 2^29: "word % n" would land below 2^30 three times in four; without bias it is two in three
  let low = 0;
  for (let i = 0; i < 20_000; i++) if (rngInt(key, 'bias', i, 1610612736) < 1073741824) low++;
  assert.ok(Math.abs(low / 20_000 - 2 / 3) < 0.015, `${low / 20_000}`);
  assert.equal(rngInt(key, 'x', 1, 1), 0);
  assert.throws(() => rngInt(key, 'x', 1, 0));
  assert.throws(() => rngInt(key, 'x', 1, 2 ** 31));
  // weights
  const picks = [0, 0, 0, 0, 0];
  for (let i = 0; i < 20_000; i++) picks[rngPick(key, 'pick', i, [1, 0, 3, 6])]++;
  assert.equal(picks[0], 0); assert.equal(picks[2], 0);
  assert.ok(Math.abs(picks[1] / 20_000 - 0.1) < 0.01 && Math.abs(picks[3] / 20_000 - 0.3) < 0.015 && Math.abs(picks[4] / 20_000 - 0.6) < 0.015, picks.join(','));
  assert.equal(rngPick(key, 'pick', 1, [0, -1]), 0);
});

test('seeds: the current one until its time is up, then the next one; a refresh is asked for in time', () => {
  clearSeeds();
  assert.equal(seedsDue(1000), true);
  const before = cosmetic('timer', 1, 1000);          // works without seeds too (fixed fallback)
  assert.ok(before >= 0 && before < 1);
  const k = (c: string) => c.repeat(64);
  setSeeds({ period: 1800, cur: { id: 10, key: k('a'), from: 0, until: 1_800_000 }, next: { id: 11, key: k('b'), from: 1_800_000, until: 3_600_000 },
             world: { id: 3, key: k('c'), from: 0, until: 1_800_000 } });
  assert.equal(seedAt(5).id, 10);
  assert.equal(seedAt(1_799_999).id, 10);
  assert.equal(seedAt(1_800_000).id, 11);              // the turn: no gap and no overlap
  assert.equal(seedAt(9_999_999).id, 11);              // long expired (the tab slept): the newest we have, refresh due
  assert.equal(seedsDue(1_000_000), false);
  assert.equal(seedsDue(1_800_000), true);
  // the same roll on any device that holds the same seed
  assert.equal(cosmetic('timer', 7, 100), rngFloat(hexToBytes(k('a')), 'timer', 7));
  assert.equal(cosmetic('timer', 7, 2_000_000), rngFloat(hexToBytes(k('b')), 'timer', 7));
  assert.equal(cosmeticInt('timer', 7, 10, 100), rngInt(hexToBytes(k('a')), 'timer', 7, 10));
  assert.equal(worldRoll('sky', 2), rngFloat(hexToBytes(k('c')), 'sky', 2));
  // junk from the network is ignored, the seeds in use stay
  setSeeds({ cur: { key: 'zz' } });
  setSeeds(null);
  assert.equal(seedAt(5).id, 10);
  clearSeeds();
});
