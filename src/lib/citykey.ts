// v0.41.6: when the city has to be fetched again (free of Svelte, so tests can import it).
//
// The city's answer holds the quests on offer, the shelves, what an upgrade costs and what you have at auction. It used to be
// fetched after every fight, because a fight moves the quests on and empties the pouch: the hero's own state says both now
// (quests_now, pouch), and followHero() writes them into what is here already.
import type { CityState, TownState } from './city.svelte';
import type { MyState } from './types';

/** Lines about a fight: none of them changes anything in the city. */
const FIGHT_LINES = ['win', 'loss', 'loot'];

/** Changes whenever something in the city may be different. */
export function cityKey(me: MyState): string {
  const c = me.character;
  if (!me.quests_now) return `${me.log[0]?.id ?? 0}|${me.battle?.id ?? 0}|${c.location}`;   // a server before v0.41.6
  return [
    c.location, c.level, c.class, c.side ?? '',
    Object.entries(me.quests_now).map(([id, q]) => `${id}:${q[0]}`).sort().join(),
    Object.keys(me.pouch ?? {}).sort().join(),
    me.inventory.map((i) => `${i.id}:${i.equipped ? 1 : 0}:${i.upgrade ?? 0}`).sort().join(),
    me.log.find((l) => !FIGHT_LINES.includes(l.kind))?.id ?? 0,
  ].join('|');
}

/** Writes how far the quests are and what is in the pouch into the city as it was fetched. */
export function followHero(me: MyState, state: CityState | null, town: TownState | null) {
  const now = me.quests_now;
  if (!now) return;
  for (const q of [...(state?.quests ?? []), ...(town?.initiations ?? [])]) {
    const n = now[q.id];
    if (!n) continue;
    if (q.status !== n[0]) q.status = n[0];
    if (q.progress !== n[1]) q.progress = n[1];
  }
  if (state && me.pouch && JSON.stringify(state.pouch) !== JSON.stringify(me.pouch)) state.pouch = { ...me.pouch };
}
