// "Robbery at Sea": a battle between two ships of players. Both crews give their orders at the same time, so the window can only say what is sure: what is in the guns of both, and what the own orders make of it.
// The same rules and sums as duel_cannot() and sea_clash() on the server (tests/db/searobbery.test.mjs compares them).
import type { Deck, Gun, Hurt, No, Orders, Post, SeaStand, Skills } from './seabattle';

/** Why an order cannot be given now, or null. (Muskets are ready two steps away already: the ships may come nearer before they fire.) */
export function duelCannot(st: SeaStand, post: Post, order: string): No | null {
  if (post === 'helm') return order === 'away' && st.hook ? 'tied' : null;
  if (post === 'guns') return !st.far ? 'unarmed' : null;
  if (post === 'board') return (order === 'shoot' && st.d > 2) || (order === 'hook' && st.d > 1) ? 'far' : order === 'board' && st.d > 0 ? 'side' : null;
  return null;
}

/** How far apart they are if the others keep their course. Beyond 3 the ship has got away. */
export const duelNext = (st: SeaStand, o: Orders): number => (o.board === 'hook' && st.d <= 1 ? 0 : o.helm === 'close' ? Math.max(0, st.d - 1) : o.helm === 'away' && !st.hook ? st.d + 1 : st.d);

/** How much of a volley goes out with this order at the helm. */
export const aim = (st: SeaStand, helm: Orders['helm'], sk: Skills = {}): number => (helm === 'side' ? 1.45 + (st.fx.side ?? 0) + 0.5 * (sk.helm ?? 0) : helm === 'close' ? 0.75 : helm === 'dodge' ? 0.6 : 0.45);

/** What the guns do on average with this shot, at a distance. */
export const duelVolley = (st: SeaStand, helm: Orders['helm'], gun: Gun, d: number, sk: Skills = {}): number => (st.far && st.blow ? Math.max(1, st.blow[gun][Math.min(3, d)] * aim(st, helm, sk)) : 0);

/** What the shot in their guns does with these orders, if they keep their course and neither turn their side nor weave. */
export function duelHarm(st: SeaStand, o: Orders, sk: Skills = {}): Hurt {
  const out: Hurt = { hull: 0, sails: 0, crew: 0 }, d = duelNext(st, o);
  if (d > 3 || !st.threat || st.plan === 'idle' || !st.plan) return out;
  out[st.plan === 'round' ? 'hull' : st.plan === 'chain' ? 'sails' : 'crew'] = Math.max(1, st.threat[d] * (o.helm === 'dodge' ? 0.6 * (1 - (sk.helm ?? 0)) : o.helm === 'side' ? 1.22 : 1) * (o.deck === 'brace' ? 0.65 * (1 - (sk.deck ?? 0)) : 1));
  return out;
}

/** What the deck brings back. */
export const duelMended = (st: SeaStand, order: Deck, sk: Skills = {}): number =>
  (order === 'fix' ? Math.min(100 - st.mh, Math.round(6 * (1 + 2 * (sk.deck ?? 0)))) : order === 'mend' ? Math.min(100 - st.ms, Math.round(10 * (1 + 2 * (sk.deck ?? 0)))) : 0);
