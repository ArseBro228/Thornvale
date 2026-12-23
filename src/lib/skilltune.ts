// v0.34.9: what the skill trees change on the hero's skills. Mirrors skill_tune() of migration 0259
// (tests/db/sixteentrees.test.mjs compares the two), so a skill card shows what the fight will do. Free of Svelte for the tests.
import { opens } from './combos.ts';
import { softLog, softUp } from './softcap.ts';
import type { Skill } from './types';

const r4 = (v: number) => Math.round(v * 10000) / 10000;

export function tuneSkill(s: Skill, w: Record<string, number> | null | undefined): Skill {
  if (!w || !Object.keys(w).length) return s;
  const r: Skill = { ...s };
  const g = (k: string) => Number(w[k] ?? 0), whole = (k: string) => (g(k) >= 1 ? Math.trunc(g(k)) : 0);
  const heal = Number(s.heal_pct ?? 0), shield = Number(s.shield_pct ?? 0);
  const N = (v: unknown) => Number(v ?? 0);
  if (N(r.dot_turns) > 0 && !r.summon) {
    if (g('dot:power') > 0) r.dot_pct = r4(N(r.dot_pct) * (1 + softLog(g('dot:power'), 1)));
    r.dot_turns = N(r.dot_turns) + whole('dot:turns');
    if (g('dot:burst') > 0) {
      const op = opens(r), v = (N(r.dot_pct) * N(r.dot_turns) * softLog(g('dot:burst'), 1)) / Math.max(1, N(r.hits));
      if (N(r.exec_below) > 0) r.exec_mult = r4(N(r.exec_mult) + v);
      r.mult = r4(N(r.mult) + v); r.dot_pct = 0; r.dot_turns = 0;
      r.fx = { ...r.fx, opens: op ?? '' };
    }
  }
  if (r.summon) r.dot_turns = N(r.dot_turns) + whole('summon:turns');
  if (N(r.weak_turns) > 0) r.weak_turns = N(r.weak_turns) + whole('weak:turns');
  if (r.stun && g('stun:weak') > 0) {
    r.weak_pct = Math.max(N(r.weak_turns) > 0 ? N(r.weak_pct) : 0, r4(softUp(g('stun:weak'), 0.6)));
    r.weak_turns = Math.max(N(r.weak_turns), 2);
  }
  if (r.buff_k && N(r.buff_turns) > 0) r.buff_turns = N(r.buff_turns) + whole('buff:turns');
  if (g('heal:shield') > 0 && heal > 0) r.shield_pct = r4(N(r.shield_pct) + heal * softLog(g('heal:shield'), 1));
  if (g('shield:heal') > 0 && shield > 0) r.heal_pct = r4(N(r.heal_pct) + shield * softLog(g('shield:heal'), 1));
  if (g('drain:more') > 0 && N(r.drain_pct) > 0) r.drain_pct = r4(N(r.drain_pct) * (1 + softLog(g('drain:more'), 1)));
  if (g('cost:less') > 0 && r.mana > 0) r.mana = Math.ceil(r4(r.mana * (1 - softUp(g('cost:less'), 0.6))));
  if (g('later:dmg') > 0 && Array.isArray(r.fx?.later)) r.fx = { ...r.fx, later: [r4(N(r.fx.later[0]) * (1 + g('later:dmg'))), r.fx.later[1]] };   // v0.35.5
  // v0.35.6: the dice of an Augur; `dice0` keeps the numbers without the tree, an omen counts with those.
  if ((g('dice:dmg') > 0 || g('dice:low') > 0) && Array.isArray(r.fx?.dice)) {
    const [lo, hi] = (r.fx.dice as number[]).map(N), k = 1 + g('dice:dmg');
    r.fx = { ...r.fx, dice: [r4(Math.min(hi, lo + g('dice:low')) * k), r4(hi * k)], dice0: [lo, hi] };
  }
  if (N(r.mult) > 0) {
    if (N(r.exec_below) > 0) {
      if (g('exec:from') > 0) r.exec_below = r4(softUp(N(r.exec_below) + g('exec:from'), 0.6));
      if (g('exec:dmg') > 0) r.exec_mult = r4(N(r.exec_mult) * (1 + softLog(g('exec:dmg'), 1)));
    }
    const x = g(N(r.hits) > 1 ? 'multi:dmg' : 'single:dmg') + (s.cooldown >= 7 ? g('long:dmg') : s.cooldown <= 5 ? g('short:dmg') : 0);
    if (x > 0) { r.mult = r4(N(r.mult) * (1 + softLog(x, 1))); r.exec_mult = r4(N(r.exec_mult) * (1 + softLog(x, 1))); }
  }
  return r;
}
