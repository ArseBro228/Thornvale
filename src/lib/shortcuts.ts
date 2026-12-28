// v0.42.0: single letters and digits that do something (P the pouch, A attack, 1 to 0 a skill). Speech input and screen readers send such keys
// by themselves, so Settings can switch them off. Every handler for them asks here first; Escape, the arrows and Enter are no shortcuts.
import { prefs } from './prefs.svelte';

/** Somebody types into the thing the key goes to. */
export const typing = (t: EventTarget | null) => !!t && (/^(INPUT|TEXTAREA|SELECT)$/.test((t as HTMLElement).tagName ?? '') || !!(t as HTMLElement).isContentEditable);
/** This key may be a shortcut: they are on, nobody types, and no Ctrl, Alt or ⌘ is held (that key belongs to the browser). */
export const shortcut = (e: KeyboardEvent) => prefs.keys && !e.ctrlKey && !e.metaKey && !e.altKey && !typing(e.target);
