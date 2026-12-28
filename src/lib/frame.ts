// v0.43.0: the frame of the game as it stood when you left: the bar on top and the menu. It is kept on the device, and index.html shows it (#hull)
// from the first moment of the next start until the real one stands in its place (App.svelte). It is only a picture: nothing in it can be pressed or
// is read aloud. Only the same release, language and kind of screen draw it, because the looks and the words in it are of that day.
import { store } from './store';

const KEY = 'tv-frame';
export interface Frame { css: string; lang: string; phone: boolean; /** the size of the text (Settings) */ text: string; html: string }

/** What changes by itself while nobody looks (a time that is left), and what lies over the page. */
const GONE = '[role="dialog"], .card-back, .dot, .cnt', TIMES = '.tm, .rp, .lt';

/** The bar and the menu of the page as text; the middle and the chat are there, but empty. */
export function pictureOf(layout: Element): string {
  const out = layout.cloneNode(false) as Element;
  for (const part of layout.children) if (part.matches('header, nav, main, aside')) out.append(part.cloneNode(part.matches('header, nav')));
  for (const el of out.querySelectorAll(GONE)) el.remove();
  for (const el of out.querySelectorAll(TIMES)) el.textContent = '';
  for (const el of out.querySelectorAll('*')) {
    for (const a of ['id', 'title', 'aria-current', 'aria-label', 'tabindex']) el.removeAttribute(a);
    el.classList.remove('active');
  }
  return out.outerHTML;
}

/** The real frame stands (or something else than the game does): the picture goes. */
export const dropHull = () => document.getElementById('hull')?.remove();

/** For the element with the bar and the menu: keeps its picture whenever the page goes out of sight, but only for the account this device is logged in as. */
export function keepFrame(phone: () => boolean, lang: () => string, mine: () => boolean) {
  return (layout: Element) => {
    const css = (window as { tvCss?: string[] }).tvCss;   // index.html: the looks of this release
    if (!css?.length) return;
    const keep = (e: Event) => {
      if (e.type === 'visibilitychange' && document.visibilityState === 'visible') return;
      if (!mine()) return store.del(KEY);
      store.setJson(KEY, { css: css.join(), lang: lang(), phone: phone(), text: document.documentElement.dataset.text ?? '', html: pictureOf(layout) } satisfies Frame);
    };
    document.addEventListener('visibilitychange', keep);
    addEventListener('pagehide', keep);
    return () => { document.removeEventListener('visibilitychange', keep); removeEventListener('pagehide', keep); };
  };
}
