// v0.22.17: one place that knows whether the game is on a phone-sized screen (the same 860px line as the
// layout), for components that fold things away there.
const mq = typeof window !== 'undefined' ? window.matchMedia('(max-width: 860px)') : null;
const tight = typeof window !== 'undefined' ? window.matchMedia('(max-width: 399px)') : null;

/** `tight`: a narrow phone, where a row of icons leaves no room for a name (v0.40.3). */
export const screen = $state<{ phone: boolean; tight: boolean }>({ phone: mq?.matches ?? false, tight: tight?.matches ?? false });
mq?.addEventListener('change', () => (screen.phone = mq.matches));
tight?.addEventListener('change', () => (screen.tight = tight.matches));
