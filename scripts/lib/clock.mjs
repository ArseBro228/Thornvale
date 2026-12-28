// Gives a throwaway Postgres server a clock and dice that can be set from outside (clock.c). For a container of startBox.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, closeSync, mkdtempSync, openSync, rmSync, writeFileSync, writeSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SOURCE = join(dirname(fileURLToPath(import.meta.url)), 'clock.c');
const PIDS = 65536; // as in clock.c

export class Clock {
  /** Builds the library and an empty table of moments, both in a folder of their own that the container looks into. */
  constructor() {
    this.dir = mkdtempSync(join(tmpdir(), 'thornvale-clock-'));
    chmodSync(this.dir, 0o755); // the server runs as another user
    try {
      execFileSync(process.env.CC || 'cc', ['-O2', '-shared', '-fPIC', '-nostdlib', '-U_FORTIFY_SOURCE', '-fno-stack-protector', '-o', join(this.dir, 'clock.so'), SOURCE], { stdio: ['ignore', 'inherit', 'inherit'] });
    } catch (e) {
      rmSync(this.dir, { recursive: true });
      throw new Error(`scripts/lib/clock.c could not be built. It takes a C compiler (\`cc\`, or CC=...) and Linux: ${e.message}`);
    }
    writeFileSync(join(this.dir, 'rows'), Buffer.alloc(PIDS * 16));
    this.rows = openSync(join(this.dir, 'rows'), 'r+');
  }

  /** More options for `docker create`. */
  get box() { return ['-v', `${this.dir}:/clock:ro`, '-e', 'LD_PRELOAD=/clock/clock.so', '-e', 'CLOCK_FILE=/clock/rows']; }

  #write(row, number, seed) {
    const b = Buffer.alloc(16);
    b.writeDoubleLE(number, 0);
    b.writeBigUInt64LE(seed, 8);
    writeSync(this.rows, b, 0, 16, row * 16);
  }

  /** The process `pid` of the server sees this moment (seconds since 1970) and these dice until it is told otherwise. */
  tell(pid, now, seed) { this.#write(pid, now, createHash('md5').update(String(seed)).digest().readBigUInt64LE(0)); }

  /** For everybody else on the server the clock goes on as usual, only so many seconds ahead. */
  moveBy(seconds) { this.#write(0, seconds, 0n); }

  remove() {
    closeSync(this.rows);
    rmSync(this.dir, { recursive: true, force: true });
  }
}
