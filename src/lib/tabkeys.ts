// v0.42.0: a row of tabs by keyboard, one way everywhere: the Tab key stops once (at the open one), the arrows, Home and End walk along the row and
// open what they reach. `use:tabKeys` on the row (role="tablist"); the tabs in it carry role="tab" and aria-selected. HScroll and Tabs have it.

/** Which of `n` tabs the key leads to from number `i`, round the ends; null: not a key of a row. */
export function tabAt(key: string, i: number, n: number): number | null {
  if (n < 1) return null;
  if (key === 'Home') return 0;
  if (key === 'End') return n - 1;
  const step = key === 'ArrowRight' ? 1 : key === 'ArrowLeft' ? -1 : 0;
  return step ? (i + step + n) % n : null;
}

export function tabKeys(row: HTMLElement, on = true) {
  if (!on) return {};
  const all = () => [...row.querySelectorAll<HTMLButtonElement>('[role="tab"]:not(:disabled)')];
  const mark = () => {
    const tabs = all(), open = tabs.find((t) => t.getAttribute('aria-selected') === 'true') ?? tabs[0];
    for (const t of tabs) { const i = t === open ? 0 : -1; if (t.tabIndex !== i) t.tabIndex = i; }
  };
  const key = (e: KeyboardEvent) => {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    const tabs = all(), now = tabs.indexOf((e.target as Element).closest('[role="tab"]') as HTMLButtonElement), to = now < 0 ? null : tabAt(e.key, now, tabs.length);
    if (to === null) return;
    e.preventDefault();
    e.stopPropagation();   // the map and the skill tree move by arrows too
    if (to !== now) { tabs[to].focus(); tabs[to].click(); }
  };
  mark();
  const seen = new MutationObserver(mark);
  seen.observe(row, { childList: true, subtree: true, attributes: true, attributeFilter: ['aria-selected', 'disabled'] });
  row.addEventListener('keydown', key);
  return { destroy() { seen.disconnect(); row.removeEventListener('keydown', key); } };
}
