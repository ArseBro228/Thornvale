// "Battles at Sea": which orders can be given, and what they will about do: the same rules and sums as sea_cannot() and sea_play() on the server (tests/db/seabattle.test.mjs compares them).
// Nothing here knows about the game's state; that is seabattle.svelte.ts.
export type Post = 'helm' | 'guns' | 'deck' | 'board';
export type Helm = 'close' | 'side' | 'dodge' | 'away';
export type Gun = 'round' | 'chain' | 'grape';
export type Deck = 'fix' | 'mend' | 'brace';
export type Boarders = 'shoot' | 'repel' | 'hook' | 'board';
export interface Orders { helm: Helm; guns: Gun; deck: Deck; board: Boarders }
export const POSTS: Post[] = ['helm', 'guns', 'deck', 'board'];
export const ORDERS: { helm: Helm[]; guns: Gun[]; deck: Deck[]; board: Boarders[] } = { helm: ['side', 'dodge', 'close', 'away'], guns: ['round', 'chain', 'grape'], deck: ['fix', 'mend', 'brace'], board: ['shoot', 'repel', 'hook', 'board'] };
/** What they are about to do; against a ship of players: what is in its guns, or that it has none. */
export type Plan = 'idle' | 'chase' | 'round' | 'chain' | 'grape' | 'boardme' | 'patch' | 'flee' | 'rise' | 'grab' | 'crush' | 'wave' | 'ink' | 'ram' | 'shell' | 'snap' | 'spit' | 'bite' | 'dive' | 'breach' | 'sing' | /** the Leviathan: it opens the Maw */ 'maw';
export type End = 'apart' | 'taken' | 'struck' | 'sunk' | 'dead' | 'calmed' | 'fled' | 'gone' | 'lost';

/** How a battle stands (the letters are explained at sea_play in the migration). */
export interface SeaStand {
  d: number; turn: number; mh: number; ms: number; mc: number; m0: number; fh: number; fs: number; fc: number; xh: number; xs: number; xc: number;
  plan: Plan | null; end: End | null; sort: 'corsair' | 'beast' | 'ship'; foe: string; name: string; ink: boolean; dive: boolean; shell: boolean; held: boolean; hook: boolean; burn: number; sleep: boolean;
  might: number; give: number; take: number; pace: number; far: number[] | null; fx: Record<string, number>; odds?: number;
  log: { t: number; w: string; x: string; k?: string; p?: unknown[] }[]; shots?: [who: 'me' | 'foe', kind: Gun][]; said?: Plan; did?: Partial<Orders>;
  /** Only between ships of players (seaduel.ts): what is in the own guns, what each kind of shot does to them at each distance, and what the shot in their guns does here. */ load?: Gun | null; blow?: Record<Gun, number[]>; threat?: number[];
}
export type Skills = Partial<Record<Post, number>>;

export type No = 'near' | 'tied' | 'held' | 'unarmed' | 'far' | 'beast' | 'side';
/** Why an order cannot be given now, or null. */
export function cannot(st: SeaStand, post: Post, order: string): No | null {
  const beast = st.sort === 'beast';
  if (post === 'helm') return order === 'close' && st.d === 0 ? 'near' : order === 'away' && st.held ? 'held' : null;
  if (post === 'guns') return !st.far ? 'unarmed' : order === 'grape' && st.d > 1 ? 'far' : null;
  if (post === 'board') return (order === 'hook' || order === 'board') && beast ? 'beast' : (order === 'shoot' || order === 'hook') && st.d > 1 ? 'far' : order === 'board' && st.d > 0 ? 'side' : null;
  return null;
}

/** How far away they are when the guns go off. */
export function distanceAfter(st: SeaStand, o: Orders): number {
  if (o.board === 'hook' && !cannot(st, 'board', 'hook')) return 0;
  if (o.helm === 'close' && !st.held) return Math.max(0, st.d - 1);
  if (o.helm === 'away' && !st.held) return Math.min(3, st.d + 1);
  return st.d;
}

/** What a volley takes off them, on average. */
export function volley(st: SeaStand, o: Orders, gun: Gun, sk: Skills = {}): number {
  if (!st.far) return 0;
  const { fx } = st, d = distanceAfter(st, o), side = o.helm === 'side' || (o.helm === 'close' && st.d === 0) || (st.held && o.helm === 'away');
  return Math.max(1, { round: 12, chain: 17, grape: 7.5 }[gun] * st.far[d] * st.give * (1 + (sk.guns ?? 0)) * (side ? 1.45 + (fx.side ?? 0) + (sk.helm ?? 0) * 0.5 : 1)
    * (st.ink && !fx.clear ? 0.5 : 1) * (st.dive ? 0.4 : 1) * (st.shell ? 0.5 : 1)
    * (1 + (fx.dmg ?? 0) + (fx[gun] ?? 0) + (d <= 1 ? (fx.near ?? 0) : (fx.far ?? 0)) + (st.turn === 1 ? (fx.first ?? 0) : 0)) * (1 + (fx.twice ?? 0)));
}

export interface Hurt { hull: number; sails: number; crew: number }
type Way = 'gun' | 'sea' | 'body';
/** What they do to the ship with the thing they have announced, on average, when these orders are given. */
export function answer(st: SeaStand, o: Orders, sk: Skills = {}): Hurt {
  const out: Hurt = { hull: 0, sails: 0, crew: 0 };
  let d = distanceAfter(st, o);
  const p = st.plan;
  if (p === 'chase' || p === 'rise' || p === 'dive') d = p === 'chase' ? Math.max(0, d - 1) : Math.max(Math.min(1, d), d - 1);
  const repel = o.board === 'repel', hits: [keyof Hurt, number, Way][] =
    p === 'chase' ? [['hull', 12, 'gun']] : p === 'round' ? [['hull', 26, 'gun']] : p === 'chain' ? [['sails', 24, 'gun'], ['hull', 5, 'gun']] : p === 'grape' ? [['crew', d > 1 ? 4 : 8, 'gun']]
    : p === 'boardme' ? (d === 0 ? [['crew', repel ? Math.round(11 * (0.45 - (sk.board ?? 0))) : 11, 'body']] : []) : p === 'grab' ? (d <= 1 && st.fs > 15 ? [['hull', 14, 'sea']] : [])
    : p === 'crush' ? (d === 0 && st.fs > 15 ? [['hull', 26, 'body']] : []) : p === 'wave' ? [['hull', 9, 'sea'], ['sails', 10, 'sea'], ['crew', 5, 'sea']] : p === 'ink' ? [['hull', 9, 'body']]
    : p === 'ram' ? (d <= 1 ? [['hull', 23, 'sea']] : []) : p === 'snap' ? [['crew', repel ? 5 : 10, 'body']] : p === 'spit' ? [['sails', 22, 'sea'], ['hull', 5, 'sea']] : p === 'bite' ? [['hull', 17, 'body'], ['crew', 5, 'body']]
    : p === 'breach' ? [['hull', 18, 'sea'], ['sails', 12, 'sea']] : p === 'sing' ? [['crew', 5, 'body']] : p === 'maw' ? (d <= 1 ? [['hull', 34, 'sea'], ['crew', 6, 'sea']] : []) : [];
  for (const [part, n, how] of hits) {
    out[part] += Math.max(1, n * st.might * (o.deck === 'brace' ? 0.65 * (1 - (sk.deck ?? 0) * (p === 'sing' ? 0.4 : 1)) : 1)
      * (how === 'body' ? 1 : o.helm === 'dodge' ? 0.55 * (1 - (sk.helm ?? 0)) : o.helm === 'side' || (o.helm === 'close' && st.d === 0) || (st.held && (o.helm === 'away' || o.helm === 'close')) ? 1.22 : 1)
      * (how === 'gun' ? [1.2, 1.1, 0.9, 0.65][d] * (1 - (st.fx.blind ?? 0)) : 1) * (part === 'hull' ? st.take : part === 'sails' ? Math.sqrt(st.take) : 1));
  }
  return out;
}

/** What the deck brings back. */
export function mended(st: SeaStand, order: Deck, sk: Skills = {}): number {
  const x = (1 + 2 * (sk.deck ?? 0)) * (st.sleep ? 0.4 : 1);
  return order === 'fix' ? Math.min(100 - st.mh, Math.round(8 * x)) : order === 'mend' ? Math.min(100 - st.ms, Math.round(15 * x)) : 0;
}
/** Sailors (or rage) that muskets and harpoons take. */
export const shots = (sk: Skills = {}) => 2.6 * (1 + 2 * (sk.board ?? 0));
