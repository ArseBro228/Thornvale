// v0.6.8: player preferences from the Settings menu, kept in this browser.
const KEY = 'tv-prefs';
interface Prefs {
  /** v0.39.0: the bag as drawn tiles, or one line for every piece. */
  bagLook: 'grid' | 'list';
  /** Show the italic flavor text under items. */
  flavor: boolean;
  /** Ask before selling one item. */
  confirmSell: boolean;
  /** v0.11.2: ask before dismantling a single item. */
  confirmDismantle: boolean;
  /** v0.9.1: the chat panel is folded away on wide screens. */
  chatHidden: boolean;
  /** v0.22.17: text size for the whole game (the root font size is scaled, app.css). */
  textSize: 'normal' | 'large' | 'xlarge';
}
const DEFAULTS: Prefs = { bagLook: 'grid', flavor: true, confirmSell: false, confirmDismantle: true, chatHidden: false, textSize: 'normal' };

function load(): Prefs {
  try {
    return { ...DEFAULTS, ...JSON.parse(localStorage.getItem(KEY) ?? '{}') };
  } catch {
    return { ...DEFAULTS };
  }
}

export const prefs = $state<Prefs>(load());

/** v0.22.17: html[data-text] switches the text scale in app.css. */
function applyTextSize() {
  if (typeof document === 'undefined') return;
  if (prefs.textSize === 'large' || prefs.textSize === 'xlarge') document.documentElement.dataset.text = prefs.textSize;
  else delete document.documentElement.dataset.text;
}
applyTextSize();

export function savePrefs() {
  localStorage.setItem(KEY, JSON.stringify(prefs));
  applyTextSize();
}
