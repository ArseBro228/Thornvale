// Counter-based random numbers (v0.31.1), the browser's twin of the server's rng_* functions (migration 0221).
//
// A value is worked out from (key, stream, index): HMAC-SHA-256(key, stream || 0x00 || index as 8 bytes
// big-endian || block as 4 bytes big-endian). Any index can be asked for at any time, in any order, with
// nothing stored, and the answer is the same on every device and in the database (tests/unit/rng.test.ts and
// tests/db/rng.test.mjs compare them value by value).
//
// IMPORTANT: the keys the server sends here (rng_seeds()) are PUBLIC. They are for things that do not matter:
// spreading timers so that not every player asks at the same second, cosmetic variety. Loot, hits, crits,
// rewards and anything with a price are rolled on the server with numbers no client can see or predict, and
// the server never uses a key it has sent out for anything of its own.

const K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01,
  0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
  0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08,
  0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

/** SHA-256 (FIPS 180-4). Synchronous, because crypto.subtle is async and missing on plain-http pages. */
export function sha256(msg: Uint8Array): Uint8Array {
  const len = msg.length;
  const total = (((len + 9 + 63) >> 6) << 6);
  const buf = new Uint8Array(total);
  buf.set(msg);
  buf[len] = 0x80;
  const dv = new DataView(buf.buffer);
  dv.setUint32(total - 8, Math.floor(len / 0x20000000));
  dv.setUint32(total - 4, (len << 3) >>> 0);
  const h = new Uint32Array([0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]);
  const w = new Uint32Array(64);
  for (let off = 0; off < total; off += 64) {
    for (let i = 0; i < 16; i++) w[i] = dv.getUint32(off + i * 4);
    for (let i = 16; i < 64; i++) {
      const a = w[i - 15], b = w[i - 2];
      const s0 = ((a >>> 7) | (a << 25)) ^ ((a >>> 18) | (a << 14)) ^ (a >>> 3);
      const s1 = ((b >>> 17) | (b << 15)) ^ ((b >>> 19) | (b << 13)) ^ (b >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }
    let a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (let i = 0; i < 64; i++) {
      const S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
      const ch = (e & f) ^ (~e & g);
      const t1 = (hh + S1 + ch + K[i] + w[i]) >>> 0;
      const S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const t2 = (S0 + maj) >>> 0;
      hh = g; g = f; f = e; e = (d + t1) >>> 0; d = c; c = b; b = a; a = (t1 + t2) >>> 0;
    }
    h[0] = (h[0] + a) >>> 0; h[1] = (h[1] + b) >>> 0; h[2] = (h[2] + c) >>> 0; h[3] = (h[3] + d) >>> 0;
    h[4] = (h[4] + e) >>> 0; h[5] = (h[5] + f) >>> 0; h[6] = (h[6] + g) >>> 0; h[7] = (h[7] + hh) >>> 0;
  }
  const out = new Uint8Array(32);
  const odv = new DataView(out.buffer);
  for (let i = 0; i < 8; i++) odv.setUint32(i * 4, h[i]);
  return out;
}

/** HMAC-SHA-256 (RFC 2104). */
export function hmac(key: Uint8Array, msg: Uint8Array): Uint8Array {
  const k = new Uint8Array(64);
  k.set(key.length > 64 ? sha256(key) : key);
  const inner = new Uint8Array(64 + msg.length);
  const outer = new Uint8Array(64 + 32);
  for (let i = 0; i < 64; i++) { inner[i] = k[i] ^ 0x36; outer[i] = k[i] ^ 0x5c; }
  inner.set(msg, 64);
  outer.set(sha256(inner), 64);
  return sha256(outer);
}

export function hexToBytes(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length >> 1);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
  return out;
}
export function bytesToHex(b: Uint8Array): string {
  let s = '';
  for (let i = 0; i < b.length; i++) s += (b[i] < 16 ? '0' : '') + b[i].toString(16);
  return s;
}

const enc = new TextEncoder();

/** The 32-byte block for (key, stream, index, block). `index` is a whole number (64-bit, may be negative). */
export function rngRaw(key: Uint8Array, stream: string, index: number | bigint, block = 0): Uint8Array {
  const s = enc.encode(stream);
  const msg = new Uint8Array(s.length + 1 + 8 + 4);
  msg.set(s);
  const dv = new DataView(msg.buffer);
  dv.setBigInt64(s.length + 1, BigInt(index));
  dv.setInt32(s.length + 9, block);
  return hmac(key, msg);
}

/** A number in [0, 1) with 53 random bits. */
export function rngFloat(key: Uint8Array, stream: string, index: number | bigint): number {
  const h = rngRaw(key, stream, index, 0);
  // The top 53 of the first 56 bits: 32 bits * 2^21 + the top 21 of the next 24 (all exact in a double).
  const hi = ((h[0] << 24) | (h[1] << 16) | (h[2] << 8) | h[3]) >>> 0;
  const lo = ((h[4] << 16) | (h[5] << 8) | h[6]) >>> 3;
  return (hi * 2097152 + lo) / 9007199254740992;
}

/** A whole number in [0, n) without modulo bias (rejection sampling over 32-bit words). n: 1 .. 2^31-1. */
export function rngInt(key: Uint8Array, stream: string, index: number | bigint, n: number): number {
  if (!Number.isInteger(n) || n < 1 || n > 2147483647) throw new Error('rngInt: n must be 1 .. 2^31-1');
  if (n === 1) return 0;
  const lim = Math.floor(4294967296 / n) * n;
  let h: Uint8Array = new Uint8Array(0);
  for (let j = 0; j < 128; j++) {
    if (j % 8 === 0) h = rngRaw(key, stream, index, j >> 3);
    const o = (j % 8) * 4;
    const w = ((h[o] << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3]) >>> 0;
    if (w < lim) return w % n;
  }
  throw new Error('rngInt: no word accepted'); // chance below 2^-128
}

/** Picks position 1..n by weight; 0 when no weight is positive. (The server's version works in exact decimals;
 *  this one in doubles, so use weights that are whole numbers or simple fractions when both must agree.) */
export function rngPick(key: Uint8Array, stream: string, index: number | bigint, weights: number[]): number {
  let total = 0;
  for (const w of weights) if (w > 0) total += w;
  if (total <= 0) return 0;
  const x = rngFloat(key, stream, index) * total;
  let acc = 0, last = 0;
  for (let i = 0; i < weights.length; i++) {
    if (weights[i] > 0) {
      acc += weights[i]; last = i + 1;
      if (x < acc) return i + 1;
    }
  }
  return last;
}

// ---- the public seeds the server hands out ----------------------------------------------------------------

export type Seed = { id: number; key: string; from: number; until: number };
export type Seeds = { period: number; cur: Seed; next: Seed; world: Seed };

let seeds: Seeds | null = null;
const keyCache = new Map<string, Uint8Array>();
// Before the first seeds arrive (or against an older server) cosmetic rolls still work, from a fixed key.
const FALLBACK: Seed = { id: 0, key: '00', from: 0, until: Number.MAX_SAFE_INTEGER };

/** Takes the answer of rng_seeds(). Anything that does not look like seeds is ignored. */
export function setSeeds(s: unknown) {
  const x = s as Seeds | null;
  const ok = (d: Seed | undefined) => !!d && typeof d.key === 'string' && /^[0-9a-f]{64}$/.test(d.key) && d.until > d.from;
  if (!x || !ok(x.cur) || !ok(x.next) || !ok(x.world)) return;
  seeds = x;
  keyCache.clear();
}
export function clearSeeds() { seeds = null; keyCache.clear(); }

/** The hero's seed in force at server time `at` (ms): the current one, or the next one once its time has come. */
export function seedAt(at: number): Seed {
  if (!seeds) return FALLBACK;
  if (at >= seeds.next.from && at < seeds.next.until) return seeds.next;
  if (at < seeds.cur.until) return seeds.cur;
  return seeds.next; // both are over: a refresh is due (seedsDue), keep working with the newest one meanwhile
}

/** True when new seeds should be asked for with the next request: none yet, or the next one is already in use. */
export function seedsDue(at: number): boolean {
  return !seeds || at >= seeds.next.from;
}

function keyOf(s: Seed): Uint8Array {
  let k = keyCache.get(s.key);
  if (!k) { k = hexToBytes(s.key); keyCache.set(s.key, k); }
  return k;
}

/** A cosmetic roll in [0, 1) from the hero's own seed. Never for anything that matters (see the top of this file). */
export function cosmetic(stream: string, index: number, at: number): number {
  return rngFloat(keyOf(seedAt(at)), stream, index);
}
/** A cosmetic whole number in [0, n) from the hero's own seed. */
export function cosmeticInt(stream: string, index: number, n: number, at: number): number {
  return rngInt(keyOf(seedAt(at)), stream, index, n);
}
/** A cosmetic roll every player shares (the world's seed). */
export function worldRoll(stream: string, index: number): number {
  return rngFloat(keyOf(seeds?.world ?? FALLBACK), stream, index);
}
