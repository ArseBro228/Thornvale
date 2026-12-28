// v0.42.1: two decisions of the panel of a place and of the map beside it, apart from the components so that tests/unit/place-view.test.ts can ask them.
import type { Monster } from './types';

/**
 * The one monster whose Fight button is gold: the one a quest asks for, also when it is strong, else one that is a fair fight for this level. Never one that
 * cannot be fought now (`ready`), and none at all when everything here is far above the hero. `best` picks one of several (`fair()` in nextstep.svelte.ts).
 */
export function goldFight(list: Monster[], level: number, on: { ready: (m: Monster) => boolean; asked: (m: Monster) => boolean; best: (l: Monster[]) => Monster | undefined }): string | null {
  const can = list.filter((m) => m.kind !== 'aggressive' && on.ready(m));   // (an ambusher finds you, nobody hunts it)
  const asked = can.filter(on.asked), fit = can.filter((m) => m.kind === 'normal' && m.level <= level + 2);
  return (asked.length ? on.best(asked) : fit.length ? on.best(fit) : undefined)?.id ?? null;
}

export interface At { x: number; y: number; z: number }
/** A camera that keeps the point `p` of the map clear of the chat docked in the lower left corner (its name stands under it), moved as little as that takes. */
export function clearOf(to: At, p: readonly number[], map: { w: number; h: number }, dock: { w: number; h: number }): At {
  if (!dock.w || !dock.h) return to;
  const right = dock.w + 44 - ((p[0] - to.x) * to.z + map.w / 2), up = (p[1] - to.y) * to.z + map.h / 2 - (map.h - dock.h - 64);
  if (right <= 0 || up <= 0) return to;
  return right < up ? { ...to, x: to.x - right / to.z } : { ...to, y: to.y + up / to.z };
}
