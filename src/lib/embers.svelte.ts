// The ways to the ten deeds of the Day's Embers: the nearest place for each, or the window where it is done. Only the panel on the Quests tab loads this.
import { city, myQuests } from './city.svelte';
import { DEEDS, type Deed, type DeedId } from './deeds';
import { act, game, serverNow } from './game.svelte';
import { giverTarget, landSeconds, nearestSpot, secondsTo, stepFor, type Target } from './nextstep.svelte';
import { BOSS_COOLDOWN_MIN, type Zone } from './types';

/** `open`: done right here, in that window or tab. `target`: the hero has to go there. Neither: no way is known. */
export interface Way { deed: Deed; target?: Target; /** seconds to get there, 0 from anywhere */ secs: number; open?: () => void }

/** The nearest of these places, as the road goes: the nearest lands first, then the ways inside them. */
function nearestZone(zones: Zone[]): Target | undefined {
  const side = game.me!.character.side, lands = new Map<string, Zone[]>();
  for (const z of zones) if (z.region) lands.set(z.region, [...(lands.get(z.region) ?? []), z]);
  const near = game.regions.filter((r) => lands.has(r.id) && r.open && (!r.side || r.side === side))
    .map((r) => ({ list: lands.get(r.id)!, road: landSeconds(r.id) ?? Infinity })).filter((l) => l.road < Infinity).sort((a, b) => a.road - b.road).slice(0, 4);
  let best: { zone: string; secs: number } | undefined;
  for (const l of near) {
    if (best && l.road >= best.secs) break;
    for (const z of l.list) {
      const secs = secondsTo({ zone: z.id }) ?? Infinity;
      if (secs < (best?.secs ?? Infinity)) best = { zone: z.id, secs };
    }
  }
  return best && { zone: best.zone };
}
const spot = (fits: Parameters<typeof nearestSpot>[0]): Target | undefined => { const s = nearestSpot(fits); return s && { zone: s.city, spot: s.id }; };
const tab = (id: string) => () => { game.wantTab = id; };

/** A boss this hero can meet now, not of their very own level: one that is a little below is a good evening's work alone. */
function bossPlaces(): Zone[] {
  const me = game.me!, lvl = me.character.level, zones = new Map(game.zones.map((z) => [z.id, z]));
  const back = serverNow() - BOSS_COOLDOWN_MIN * 60_000;
  return game.monsters.filter((m) => m.kind === 'boss' && m.level <= Math.max(5, lvl - 2) && m.level >= lvl - 20 && Date.parse(me.records[m.id]?.last_win_at ?? '1970-01-01') <= back)
    .map((m) => zones.get(m.zone_id)).filter((z): z is Zone => !!z && !z.settlement && (!z.dungeon || z.floor === 1));
}

function wayTo(id: DeedId): { target?: Target; open?: () => void } {
  const me = game.me!, c = me.character;
  switch (id) {
    case 'king': return { open: tab('boss') };
    // One notice is enough: the one that is done, the one in hand, or the board where the next one hangs.
    case 'bounty': {
      const mine = myQuests().filter((q) => q.npc === 'board'), done = mine.find((q) => q.status === 'ready'), on = mine.find((q) => q.status === 'active');
      return { target: done ? giverTarget(done) : (on && stepFor(on)?.target) ?? giverTarget({ id: '', npc: 'board' }) };
    }
    case 'gather': return { target: nearestZone(game.zones.filter((z) => z.gather && !z.settlement && z.min_level <= c.level)) };
    case 'make': case 'town': return { target: spot((s) => s.kind === 'craft') };
    case 'cook': return Object.entries(me.resources ?? {}).some(([k, n]) => n > 0 && k.startsWith('ing_')) ? { open: () => { game.cookTab = 'cook'; game.cookOpen = true; } } : { target: spot((s) => s.kind === 'grocer') };
    case 'court': return { target: spot((s) => s.kind === 'court' && (s.npc === c.side || (s.npc as string) === 'envoys')) };
    case 'own': return c.class && me.perk_points > 0 ? { open: () => { game.perksView = 'perks'; game.wantTab = 'perks'; } } : { target: spot((s) => s.kind === 'auction') };
    case 'ruler': return { target: nearestZone(bossPlaces()) };
    case 'company': return { open: tab('friends') };
  }
}
/** The deeds that are still open today, what is quickest to do first. Company needs somebody else, so it comes last. */
export function waysOpen(done: number): Way[] {
  if (!game.me || !city.spots.length) return [];
  return DEEDS.filter((d) => !(done & d.bit)).map((deed): Way => {
    const w = wayTo(deed.id);
    return { deed, ...w, secs: w.open ? 0 : w.target ? secondsTo(w.target) ?? Infinity : Infinity };
  }).sort((a, b) => Number(a.deed.id === 'company') - Number(b.deed.id === 'company') || a.secs - b.secs || DEEDS.indexOf(a.deed) - DEEDS.indexOf(b.deed));
}

export interface ChestFind { gold: number; xp: number; item: string | null; cipher: number }
export const openChest = () => act<ChestFind>('ember_chest');
