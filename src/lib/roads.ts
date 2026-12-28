// How long a long road takes a hero, and the quickest ways over the roads. Mirrors journey_leg_untolled() step by step, so that the
// map, the bar of a journey and the card "Next step" name the time the server will need. No Svelte in here: the tests use it as it is.

/** What a hero brings along: the skill tree, the horse or the crown's post (roadMul), and the traits of their side. */
export interface Pace { hunt: number; ride: number; side: number; own: number; isle: number }

/** Seconds for one road. `own`: from one land of the hero's side to the next. `sky`: the season and the weather over the land ahead. */
export function roadSeconds(seconds: number, p: Pace, own: boolean, sky: number): number {
  const s = Math.max(60, seconds * (1 - p.hunt) * p.ride * Math.max(0.5, 1 + p.side + (own ? p.own : 0)));
  return Math.max(60, Math.max(60, s * sky) * p.isle);
}

/** The quickest way from one land to every land the roads lead to: its seconds, and the land before it. */
export function quickest(from: string, roads: { a: string; b: string; seconds: number }[], open: (land: string) => boolean,
  secs: (seconds: number, from: string, to: string) => number): Map<string, { secs: number; by: string }> {
  const next = new Map<string, [string, number][]>();
  for (const r of roads) for (const [a, b] of [[r.a, r.b], [r.b, r.a]]) {
    const l = next.get(a);
    if (l) l.push([b, r.seconds]); else next.set(a, [[b, r.seconds]]);
  }
  const to = new Map([[from, { secs: 0, by: '' }]]), todo = new Set([from]);
  while (todo.size) {
    let u = '';
    for (const k of todo) if (!u || to.get(k)!.secs < to.get(u)!.secs) u = k;
    todo.delete(u);
    for (const [v, raw] of next.get(u) ?? []) {
      if (!open(v)) continue;
      const t = to.get(u)!.secs + secs(raw, u, v);
      if (t < (to.get(v)?.secs ?? Infinity)) { to.set(v, { secs: t, by: u }); todo.add(v); }
    }
  }
  return to;
}
