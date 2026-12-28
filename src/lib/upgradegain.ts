// v0.42.1: what one more upgrade gives a piece, told before it is paid. The smith adds upgrade_step() to the quality of the piece (upgrade_item_core) and
// every number of its own is rounded anew, so a small number may stay as it is for a level or two: then `later` says at which level the first one grows.
// tests/db/upgrade_gain.test.mjs lets the server make the upgrade and compares.
import { __t } from './i18n/index.svelte';
import { itemNums, numRows, numText, type NumRow, type Numbered } from './itemnums';
import { toolPower } from './types';

export interface Gain { key: string; label: string; now: string; then: string }

export function upgradeGain(e: Numbered & { quality?: string | null }, up: number, step: number): { rows: Gain[]; later: { up: number; row: Gain } | null } {
  // A tool has no numbers of its own: it gets stronger as a whole (tool_work).
  if (e.item.slot === 'tool') {
    const power = (n: number, digits: number) => `×${toolPower(e.quality, up + n).toFixed(digits)}`, d = power(0, 2) === power(1, 2) ? 3 : 2;
    return { rows: [{ key: 'power', label: __t('Power'), now: power(0, d), then: power(1, d) }], later: null };
  }
  // Its own numbers only: what is enchanted or set into it does not grow.
  const at = (n: number) => itemNums({ ...e, bonus: {}, quality_mult: (e.quality_mult ?? 1) + step * n, upgrade: up + n } as Numbered);
  const now = at(0);
  const grown = (n: number): Gain[] => {
    const then = at(n);
    return numRows(now, then).map((r: NumRow) => ({ key: r.key, label: r.label, now: numText(r, now[r.key] ?? 0), then: numText(r, then[r.key] ?? 0) })).filter((g) => g.now !== g.then);
  };
  const rows = grown(1);
  if (rows.length) return { rows, later: null };
  for (let n = 2; n <= 40; n++) {
    const g = grown(n);
    if (g.length) return { rows, later: { up: up + n, row: g[0] } };
  }
  return { rows, later: null };
}
