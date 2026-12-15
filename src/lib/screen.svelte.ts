// v0.22.17: one place that knows whether the game is on a phone-sized screen (the same 860px line as the
// layout), for components that fold things away there.
const mq = typeof window !== 'undefined' ? window.matchMedia('(max-width: 860px)') : null;

export const screen = $state<{ phone: boolean }>({ phone: mq?.matches ?? false });
mq?.addEventListener('change', () => (screen.phone = mq.matches));
