// How the fight log is laid out (components/BattleLog.svelte): turns, who a line is about, the number in it, the sums of a turn.
// Free of Svelte so that tests can import it.
import type { BattleLine } from './types';

export type Side = 'hero' | 'pet' | 'foe' | 'info';
/** What a line's number did: your side hit a foe, you were hit, one of yours was hit, you or yours got better, the foe did, mana, a shield. */
export type Tone = 'dealt' | 'taken' | 'hurt' | 'heal' | 'mend' | 'foeheal' | 'mana' | 'guard';
/** `i`: which value of the line is the number; `el`: which one is the damage type; `crit`: which one says critical (true: always). */
export interface Figure { i: number; tone: Tone; el?: number; crit?: number | true }

const f = (i: number, tone: Tone, el?: number): Figure => (el === undefined ? { i, tone } : { i, tone, el });

/** The lines with a number worth seeing at a glance, by code. A new line that deals damage or heals gets a row here. */
export const FIGURES: Record<string, Figure> = {
  // Your side hits.
  l_hit: { i: 1, tone: 'dealt', el: 2, crit: 3 },
  l_for_2: f(2, 'dealt', 3),
  l_cmp_crit: { i: 2, tone: 'dealt', el: 3, crit: true },
  l_cmp_thorns: f(1, 'dealt'),
  l_thorns_tear_for: f(0, 'dealt'),
  l_suffers_from_lingering_spell: f(0, 'dealt', 1),
  l_suffers_from_lingering_spell_2: f(0, 'dealt', 1),
  l_heart: f(1, 'dealt', 2),
  l_heart_opens: f(1, 'dealt', 2),
  l_text: f(1, 'dealt', 2),
  l_combo_splash: f(0, 'dealt', 1),
  l_hour_echo: f(0, 'dealt'),
  l_hour_land: f(0, 'dealt'),
  // You are hit.
  l_for: f(2, 'taken', 3),
  l_flanks_for: f(1, 'taken', 2),
  l_answers_blow_for: f(1, 'taken', 2),
  l_bleed_for: f(0, 'taken'),
  l_burn_for: f(0, 'taken'),
  l_poison_eats_at_for: f(0, 'taken'),
  l_bursts_as_dies_tears: f(1, 'taken'),
  l_its_thorned_hide_tears: f(0, 'taken'),
  l_retribution_own_blow_thrown: f(0, 'taken'),
  l_boiler_bursts: f(0, 'taken'),
  l_oath_broken: f(2, 'taken'),
  l_pay_hp_in_blood: f(0, 'taken'),
  l_gi_crush: f(2, 'taken'),
  l_gi_hit: f(1, 'taken'),
  // One of yours is hit.
  l_turns_on_hits_for: f(2, 'hurt', 3),
  // You get better.
  l_answer_heal: f(0, 'heal'),
  l_recover_hp: f(0, 'heal'),
  l_bind_wounds_hp: f(0, 'heal'),
  l_regrowth_mends_hp: f(0, 'heal'),
  l_roots_drink_deep_hp: f(0, 'heal'),
  l_mends_hp: f(1, 'heal'),
  l_cmp_breath: f(1, 'heal'),
  l_cmp_martyr: f(1, 'heal'),
  l_use_hp: f(1, 'heal'),
  l_oath_mends: f(0, 'heal'),
  l_tide_heal: f(0, 'heal'),
  l_web_gift_hp: f(0, 'heal'),
  l_web_gift_both: f(0, 'heal'),
  l_debt_relief: f(0, 'heal'),
  l_hour_back: f(1, 'heal'),
  l_coin_take: f(1, 'heal'),
  l_undying_refuse_fall_souls: f(1, 'heal'),
  l_plan_guard: f(1, 'heal'),
  // Somebody else of your side gets better: shown, not counted into your sum.
  l_ally_heal: f(2, 'mend'),
  l_ghost_mend: f(0, 'mend'),
  // The foe gets better.
  l_licks_its_wounds_recovers: f(1, 'foeheal'),
  l_rallies_recovers: f(1, 'foeheal'),
  l_regrows_hp: f(1, 'foeheal'),
  l_devours_hp_from_wound: f(1, 'foeheal'),
  l_drinks_hp_from_wound: f(1, 'foeheal'),
  // Mana and shields.
  l_answer_mana: f(0, 'mana'),
  l_burns_away_mana: f(0, 'mana'),
  l_answer_shield: f(0, 'guard'),
  l_web_shield: f(0, 'guard'),
  l_ally_shield: f(2, 'guard'),
  l_order_shields: f(0, 'guard'),
  l_grace_healing_did_not: f(0, 'guard'),
  l_web_start_shield: f(0, 'guard'),
  l_soul_gift_shield: f(0, 'guard'),
  l_raises_barrier_that_will: f(1, 'guard'),
};

/** Lines that stand out by themselves. */
export function lineStyle(k: string | undefined): 'combo' | 'warn' | 'fall' | '' {
  if (!k) return '';
  if (/^l_(combo(_grand|_chain|_duet|_first|_new)?|clash)$/.test(k)) return 'combo';
  if (/^l_(w_|gathers_itself_for_crushing$|draws_back_for_blow$|gi_(warn2?|low|eye)$)/.test(k)) return 'warn';
  if (/^l_(fall$|falls|whole_party_has_fallen$)/.test(k)) return 'fall';
  return '';
}

export function sideOf(l: BattleLine): Side {
  // The wound a spell of yours left is yours, though the server writes it in the colour of the companions.
  if (l.k?.startsWith('l_suffers_from_lingering_spell')) return 'hero';
  return l.w === 'monster' ? 'foe' : l.w;
}

/**
 * Lines that the monster in front (or one of its own name) says about itself. Under a heading with its name the name is
 * left out of them. Lines that tell of a newcomer keep it: "… comes running to help" is about another one.
 */
const OWN_DEED = /^l_(for|flanks_for|attacks_dodge|lunges_from_flank_dodge|away|closes_in_can_reach|gathers_its_strength|gathers_itself_for_crushing|holds_its_guard|draws_back_for_blow|flies_into_rage_hits|licks_its_wounds_recovers|devours_hp_from_wound|drinks_hp_from_wound|raises_barrier_that_will|rallies_recovers|regrows_hp|lets_out_chilling_roar|turns_on_hits_for|answers_blow_for|stunned_cannot_strike|stunned_cannot_move|shrugs_off_stun|breath_sizes_up|poise_reels|ghost_through|loses_interest_slinks_away|loses_its_nerve_bolts|calls_for_help|w_[a-z_]+)$/;

/** "Cave Rat claws you for 4." under the heading "Cave Rat" reads "Claws you for 4."; null when the line stays whole. */
export function withoutName(k: string | undefined, text: string, foe: string): string | null {
  if (!foe || !k || !OWN_DEED.test(k)) return null;
  const bare = foe.replace(/^(The|An?) /, '');
  for (const name of [`The ${bare}`, `An ${bare}`, `A ${bare}`, bare]) {
    if (!text.startsWith(`${name} `) && !text.startsWith(`${name}: `)) continue;
    const rest = text.slice(name.length).replace(/^[\s:]+/, '');
    return rest ? rest[0].toLocaleUpperCase() + rest.slice(1) : null;
  }
  return null;
}

/** A value that no fight produces: the line is worded with it, and the word it became is where the number stands. */
export const MARK = 918273645;

/** The line with MARK in place of its number, or null when it has no number to show. */
export function marked(l: BattleLine): BattleLine | null {
  const fig = l.k ? FIGURES[l.k] : undefined;
  if (!fig || typeof l.p?.[fig.i] !== 'number') return null;
  return { ...l, p: l.p.map((v, i) => (i === fig.i ? MARK : v)) };
}

/**
 * The words of a line cut around its number: [before, after]. `worded` is the wording of the marked line; a wording that
 * did not use the values (the server's own English in a party) is searched for the number itself. null: no number in it.
 */
export function cutAt(worded: string, plain: string, value: number): [string, string] | null {
  const parts = worded.split(String(MARK));
  if (parts.length === 2) return [parts[0], parts[1]];
  const m = new RegExp(`(?<![\\d.,])${value}(?![\\d%]|[.,]\\d)`).exec(plain);
  return m ? [plain.slice(0, m.index), plain.slice(m.index + m[0].length)] : null;
}

export interface Sums { dealt: number; taken: number; healed: number }

/** What a turn came to: all your side did to the foes, and what you (`me`, in a party) lost and got back. */
export function sums(lines: BattleLine[], me = ''): Sums {
  const s: Sums = { dealt: 0, taken: 0, healed: 0 };
  for (const l of lines) {
    const mine = !l.n || l.n === me;
    if (l.k === 'l_hit' && mine) s.healed += Number(l.p?.[6] ?? 0) || 0;   // what your blow drained
    const fig = l.k ? FIGURES[l.k] : undefined;
    const v = fig ? Number(l.p?.[fig.i] ?? 0) || 0 : 0;
    if (!fig || !v) continue;
    if (fig.tone === 'dealt') s.dealt += v;
    else if (fig.tone === 'taken' && mine) s.taken += v;
    else if (fig.tone === 'heal' && mine) s.healed += v;
  }
  return s;
}

export interface Turn { t: number; from: number; lines: BattleLine[] }

/** The log in turns, in the order it was written; `from` is where a turn begins in the log. */
export function turns(log: BattleLine[]): Turn[] {
  const out: Turn[] = [];
  log.forEach((l, i) => {
    const last = out[out.length - 1];
    if (last && last.t === l.t) last.lines.push(l);
    else out.push({ t: l.t, from: i, lines: [l] });
  });
  return out;
}
