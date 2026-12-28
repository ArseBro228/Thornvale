// v0.42.0: the drawings of gear (forgeart.ts with all it imports) are 70 kB, and the first screen shows none of them. They are a file of their
// own, which comes behind the first screen (App.svelte) or when somebody draws a piece sooner. Until it is here a drawing is empty and a tile
// shows the sign of its kind; a component that asked draws again when it comes. So everybody takes the drawings from here, never from forgeart.ts.
import type { Picture } from './artkit';
import type { Drawn } from './plainkey';

let art = $state.raw<typeof import('./forgeart') | null>(null);
let going: Promise<unknown> | null = null;
/** Fetches the drawings. One that did not come is asked for again the next time somebody draws. */
export const loadArt = (): Promise<unknown> => (going ??= import('./forgeart').then((m) => { art = m; }, () => { going = null; }));
/** Are the drawings here? (Whoever keeps what it has drawn asks first.) */
export function artHere(): boolean {
  if (!art) void loadArt();
  return !!art;
}
const NOTHING: Picture = { tilt: 0, shapes: [] };
/** A drawing by its key: a shape, or one of the plain ones. */
export const drawing = (key: string): Picture => (artHere() ? art!.drawing(key) : NOTHING);
/** The drawing of an item template as the workshops make it. */
export const pictureOf = (t: Drawn): Picture => (artHere() ? art!.pictureOf(t) : NOTHING);
