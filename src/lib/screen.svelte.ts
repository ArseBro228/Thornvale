// v0.22.17: one place that knows whether the game is on a phone-sized screen (the same 860px line as the
// layout), for components that fold things away there.
const mq = typeof window !== 'undefined' ? window.matchMedia('(max-width: 860px)') : null;
const tight = typeof window !== 'undefined' ? window.matchMedia('(max-width: 399px)') : null;
const hand = typeof window !== 'undefined' ? window.matchMedia('(max-width: 860px), (pointer: coarse) and (max-height: 520px)') : null;
const flat = typeof window !== 'undefined' ? window.matchMedia('(orientation: landscape) and (max-height: 520px)') : null;

/**
 * `tight`: a narrow phone, where a row of icons leaves no room for a name (v0.40.3). `map`: the world map is in view. It stays alive
 * behind the other tabs, so that coming back is instant, but there it need not draw, nor ask who is around.
 * v0.43.5: `hand`: held in the hand, also a phone on its side that is wider than the phone line. `flat`: wide and low (the skill tree).
 */
export const screen = $state<{ phone: boolean; tight: boolean; map: boolean; hand: boolean; flat: boolean }>({
  phone: mq?.matches ?? false, tight: tight?.matches ?? false, map: true, hand: hand?.matches ?? false, flat: flat?.matches ?? false,
});
mq?.addEventListener('change', () => (screen.phone = mq.matches));
tight?.addEventListener('change', () => (screen.tight = tight.matches));
hand?.addEventListener('change', () => (screen.hand = hand.matches));
flat?.addEventListener('change', () => (screen.flat = flat.matches));
