// Actions on their way to the server, counted (v0.39.8), so the first of two to finish does not free the buttons for both.
import { untrack } from 'svelte';

let n = $state(0);

export const isBusy = (): boolean => n > 0;
/**
 * v0.41.2: counting must not look like reading. An effect that starts an action would otherwise wait for the very number it
 * has just changed and run again without end: opening a hero in the admin panel sent the same question a thousand times.
 */
export function setBusy(on: boolean) {
  untrack(() => { n = Math.max(0, n + (on ? 1 : -1)); });
}
