// v0.40.3: what every window of the game does with the keyboard, in one place. On the box with role="dialog":
//
//   <div class="panel modal" role="dialog" aria-label="Settings" tabindex="-1" {@attach holdFocus} onkeydown={...Escape}>
//
// It takes the focus when it opens, keeps Tab inside, and gives the focus back to what opened it. Escape and the phone's Back
// button go to the window on top (lib/pwa.svelte.ts), which closes itself in its own onkeydown. A window that cannot be closed
// (a duel, the choice of a race) says so with data-stays.

interface Open { node: HTMLElement; from: HTMLElement | null; /** the window `from` stood in */ under?: Open }
let stack: Open[] = [];
/** The "Loading…" window goes just before the screen it waited for is known here: that one takes over who opened it. */
let gone: Open | undefined;
let heard: (() => void) | null = null;
/** Called whenever a window opened or closed. */
export const onWindows = (fn: () => void) => { heard = fn; };

const shown = (e: Element) => e.getClientRects().length > 0;
/** How high it lies: the outermost z-index above it decides. */
function height(node: HTMLElement) {
  let z = 0;
  for (let e: HTMLElement | null = node; e; e = e.parentElement) z = Number(getComputedStyle(e).zIndex) || z;
  return z;
}
/** The windows on the screen, the one on top last. */
export const windows = (which = '[role="dialog"], [aria-modal="true"]') => [...document.querySelectorAll<HTMLElement>(which)].filter(shown)
  .map((node) => ({ node, z: height(node) })).sort((a, b) => a.z - b.z).map((w) => w.node);   // the same height: the later one in the page
export const topWindow = () => windows().at(-1);

const CAN = ['a[href]', 'button', 'input', 'select', 'textarea', 'summary', '[tabindex]'].join();   // a list: one string would go to the translators
/** What Tab stops at in `box`, in order. */
const stops = (box: HTMLElement) => [...box.querySelectorAll<HTMLElement>(CAN)].filter((e) => e.tabIndex >= 0 && !(e as HTMLButtonElement).disabled && shown(e) && getComputedStyle(e).visibility !== 'hidden');

function onTab(e: KeyboardEvent) {
  if (e.key !== 'Tab' || e.ctrlKey || e.altKey || e.metaKey) return;
  const box = topWindow(), at = document.activeElement as HTMLElement | null;
  if (!box) return;
  const list = stops(box), first = list[0], last = list.at(-1);
  if (first && at && box.contains(at) && at !== (e.shiftKey ? first : last) && !(e.shiftKey && at === box)) return;   // the browser's own next one is inside
  // A card of an Info lies outside: Tab in it is the browser's.
  if (at?.closest('[popover]') && !box.contains(at)) return;
  e.preventDefault();
  (e.shiftKey ? last ?? box : first ?? box).focus();
}

/** What Back would close: the window on top, or a card that is no window but closes on Escape (onBack). */
export const closable = () => windows('[role="dialog"], [aria-modal="true"], [data-back]').filter((w) => w.dataset.stays === undefined);
/** What keeps an entry in the history: also a window that stays (a duel), or Back would walk out of the game from under it. */
export const guarded = () => windows('[role="dialog"], [aria-modal="true"], [data-back]');
/** The screen under the windows was shown again: a window that opened while it was hidden gets the focus and its entry now. */
export function revealed() {
  const top = topWindow();
  if (top && !top.contains(document.activeElement)) top.focus({ preventScroll: true });
  heard?.();
}
/** For such a card: Back closes it as it closes a window. */
export function onBack(node: HTMLElement) {
  const from = document.activeElement as HTMLElement | null;
  node.dataset.back = '';
  heard?.();
  return () => {
    if ((adrift() || node.contains(document.activeElement)) && from?.isConnected && !node.contains(from) && (topWindow()?.contains(from) ?? true)) from.focus({ preventScroll: true });
    heard?.();
  };
}

/** Nothing has the focus (its button went away or was switched off). */
export const adrift = () => !document.activeElement || document.activeElement === document.body;

export function holdFocus(node: HTMLElement) {
  if (!stack.length) document.addEventListener('keydown', onTab);
  const at = document.activeElement as HTMLElement | null;
  const from = at && at !== document.body && !node.contains(at) ? at : null;
  const me: Open = { node, from, under: from ? stack.filter((o) => o.node.contains(from)).at(-1) : gone };
  gone = undefined;
  stack.push(me);
  node.setAttribute('aria-modal', 'true');
  if (!node.hasAttribute('tabindex')) node.tabIndex = -1;
  if (!node.contains(at) && topWindow() === node) node.focus({ preventScroll: true });
  heard?.();
  return () => {
    stack = stack.filter((o) => o !== me);
    if (!stack.length) document.removeEventListener('keydown', onTab);
    if (adrift() || node.contains(document.activeElement)) {
      // Back to what opened it; if that is gone too (a tile of More), to what opened that.
      let o: Open | undefined = me;
      while (o && !(o.from?.isConnected && shown(o.from) && !node.contains(o.from))) o = o.under;
      const top = windows().filter((w) => w !== node).at(-1);
      const to = o?.from && (!top || top.contains(o.from)) ? o.from : top;
      if (top && !stack.some((o) => o.node === top)) gone = me;
      to?.focus({ preventScroll: true });
    }
    heard?.();
  };
}
