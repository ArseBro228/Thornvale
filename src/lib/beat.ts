// v0.38.2: the heart under Whalefall beats once in three hours. With every beat a third of the roads that move closes and another third opens,
// and in eleven of the 121 lands the ground opens. Nothing of this is stored: it follows from the time and from the number (`beat`) of the
// road or land. The server works it out in beat_wait() and beat_open(); tests/db/whalefall.test.mjs compares the two. Times are in milliseconds.

export const BEAT_MS = 3 * 60 * 60 * 1000;
export const beatNo = (at: number) => Math.floor(at / BEAT_MS);
/** When the next beat comes. */
export const beatUntil = (at: number) => (beatNo(at) + 1) * BEAT_MS;
/** Seconds until a road is open again; 0 = it is open now. Without a number a road never closes. */
export const beatWait = (beat: number | null | undefined, at: number) => (beat != null && (beatNo(at) + beat) % 3 === 0 ? (beatUntil(at) - at) / 1000 : 0);
/** Has the ground of this land opened? Twice as much is dug, cut, picked and fished there. */
export const beatOpen = (beat: number | null | undefined, at: number) => beat != null && (beat * 7 + beatNo(at) * 5) % 11 === 0;

/** Lands one can only sail to: the islands and the far lands (server: isle_land). */
export const overSea = (continent: string | null | undefined) => !!continent && (continent.startsWith('isle_') || continent === 'whalefall' || continent === 'sunless' || continent === 'worldsend');
