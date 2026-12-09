// v0.6.8: player preferences from the Settings menu, kept in this browser.
const KEY = 'tv-prefs';
interface Prefs {
  /** Bag rows show one line until tapped. */
  compactBag: boolean;
  /** Show the italic flavor text under items. */
  flavor: boolean;
  /** Ask before selling one item. */
  confirmSell: boolean;
}
const DEFAULTS: Prefs = { compactBag: true, flavor: true, confirmSell: false };

function load(): Prefs {
  try {
    return { ...DEFAULTS, ...JSON.parse(localStorage.getItem(KEY) ?? '{}') };
  } catch {
    return { ...DEFAULTS };
  }
}

export const prefs = $state<Prefs>(load());

export function savePrefs() {
  localStorage.setItem(KEY, JSON.stringify(prefs));
}
