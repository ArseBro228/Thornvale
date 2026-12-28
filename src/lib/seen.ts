// Asking by the clock, but only while somebody looks at the page. Most news need no clock at all: they come with the heartbeat (pulse.ts).

/** Runs `fn` once, `ms` from now; behind another tab it waits until the page is in view again. Returns the way to call it off. */
export function onceSeen(fn: () => unknown, ms: number): () => void {
  const stop = () => { clearTimeout(t); document.removeEventListener('visibilitychange', go); };
  const go = () => { if (document.hidden) return; stop(); void fn(); };
  const t = setTimeout(() => { document.addEventListener('visibilitychange', go); go(); }, ms);
  return stop;
}

/** Runs `ask` every `ms` while the page is in view; a page that comes back asks at once if its turn was missed. Returns the way to stop. */
export function whileSeen(ask: () => unknown, ms: number): () => void {
  let stop: () => void;
  const next = () => { stop = onceSeen(() => { next(); return ask(); }, ms); };
  next();
  return () => stop();
}
