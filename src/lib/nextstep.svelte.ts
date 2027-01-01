// v0.34.2: the next step of a new hero's story, and the way there.
//
// The beginner's story used to say what to do in words ("walk up to Hearthmoor and find the Watch house"), and the
// player had to find every place on the map alone. This reads the hero's quests, works out the one thing to do
// now, and leads the hero there: road, path and street, one after another, with one button. NextStep.svelte shows it.
import { noUpgrade } from './forgerules';
import { num } from './num';
import { store, visit } from './store';
import { allocate, craft, equip, game, gather, liveHp, planRoute, partyFight, planWalk, startAuto, startFight, ISLE_REGIONS, serverNow, toast, withMe } from './game.svelte';
import { isGiant } from './giants';
import { acceptQuest, chestWorn, city, claimQuest, dialogue, myQuests, questGiver, questGoal, story, trialLevel, upgradeItem, walkSeconds, walkTo, wearAgain, type Quest } from './city.svelte';
import { shortestPath, zonesByRegion } from './areas';
import { STORY } from './storyline';
import { TOWNSFOLK, type Townsperson } from './townsfolk.svelte';
import { autoKills, CLASSES, STAT_NAMES, missingReqs, wearLevel, isleMul, mountMul, POST_LEVEL, postRide, roadMul, tradeGoods, type Battle, type ClassId, type InventoryEntry, type Monster, type Region, type Zone } from './types';
import { capitalId, sideOf } from './sides.svelte';
import { mail } from './mail.svelte';
import { isReady } from './fightend';
import { careFor, courtLeads, HUNT_BELOW, huntOrder, lightestFirst, nearestPlace, offered, villageTab, type Care } from './nextpick';
import { quickest, roadSeconds, type Pace } from './roads';
import { roadSky, sky } from './clime.svelte';
import { claimTask, court } from './court.svelte';
import { kingsTally, kingWaits } from './king.svelte';
import { trData, __t } from './i18n/index.svelte';

/** A place to stand: a zone, and inside a city one of its buildings. */
export interface Target {
  zone: string;
  spot?: string;
  /** What happens on arrival. */
  talk?: { who: string; quest?: string };
}
export interface StepAct { label: string; run: () => void; disabled?: boolean; /** It starts a fight with this monster: the card looks after wounds first. */ fight?: string; /** It only opens this tab: there, the card says what to do instead. */ tab?: string }
export interface Step {
  key: string;
  icon: string;
  title: string;
  text: string;
  target?: Target;
  /** What to press once you are there (or anywhere, when there is no target). */
  act?: StepAct;
  /** Instead of `act`: the button stands in the list of the building, and this sentence says which. */
  inList?: string;
  /** Another way to do the same. */
  alts?: StepAct[];
  progress?: { n: number; of: number };
  /** v0.40.9: what to do before trying again, after a defeat. */
  tips?: string[];
}

// One index per list (the arrays are replaced, never changed in place): the card asks for hundreds of places at a time.
let zoneIndex: { of: unknown; map: Map<string, Zone> } = { of: null, map: new Map() };
function zoneOf(id: string | null | undefined): Zone | undefined {
  if (zoneIndex.of !== game.zones) zoneIndex = { of: game.zones, map: new Map(game.zones.map((z) => [z.id, z])) };
  return id ? zoneIndex.map.get(id) : undefined;
}
let landIndex: { of: unknown; map: Map<string, Region> } = { of: null, map: new Map() };
function landById(id: string | null | undefined): Region | undefined {
  if (landIndex.of !== game.regions) landIndex = { of: game.regions, map: new Map(game.regions.map((r) => [r.id, r])) };
  return id ? landIndex.map.get(id) : undefined;
}
/** The floors of every dungeon from the top down, each with its guardian. */
let floorIndex: { zones: unknown; monsters: unknown; map: Map<string, { zone: Zone; boss?: Monster }[]> } = { zones: null, monsters: null, map: new Map() };
function floorsOf(dungeon: string): { zone: Zone; boss?: Monster }[] {
  if (floorIndex.zones !== game.zones || floorIndex.monsters !== game.monsters) {
    const boss = new Map<string, Monster>(), map: typeof floorIndex.map = new Map();
    for (const m of game.monsters) if (m.kind === 'boss' && !boss.has(m.zone_id)) boss.set(m.zone_id, m);
    for (const z of game.zones) if (z.dungeon) map.set(z.dungeon, [...(map.get(z.dungeon) ?? []), { zone: z, boss: boss.get(z.id) }]);
    for (const floors of map.values()) floors.sort((a, b) => (a.zone.floor ?? 1) - (b.zone.floor ?? 1));
    floorIndex = { zones: game.zones, monsters: game.monsters, map };
  }
  return floorIndex.map.get(dungeon) ?? [];
}
const spotOf = (id: string | undefined) => (id ? city.spots.find((s) => s.id === id) : undefined);
/** The hero's own row first: it changes together with the action, while the town's copy may come a moment later. */
const mySpot = () => game.me?.character.city_spot ?? city.town?.spot ?? null;

export function placeName(t: Target): string {
  const s = spotOf(t.spot);
  return s ? trData(s.name) : trData(zoneOf(t.zone)?.name ?? '');
}

/** Standing there and not on the move. */
export function atTarget(t: Target): boolean {
  const c = game.me?.character;
  if (!c || c.location !== t.zone || c.action === 'travel' || c.action === 'walk') return false;
  return !t.spot || mySpot() === t.spot;
}

/** What this hero brings along on the long roads. */
export function myPace(): Pace {
  const me = game.me!, fx = sideOf(me.character.side)?.fx;
  return { hunt: me.perk_effects?.hunt_speed ?? 0, ride: roadMul(me), side: Number(fx?.road_pct ?? 0), own: Number(fx?.own_road_pct ?? 0), isle: isleMul(me.character.side, zoneOf(me.character.location)?.region) };
}
/** Seconds this hero needs for one long road, as the server will count them. Only a drink or a charter of the guild makes it shorter still. */
export function legSeconds(seconds: number, from: string, to: string, pace = myPace()): number {
  const side = game.me!.character.side;
  return roadSeconds(seconds, pace, !!side && landById(from)?.side === side && landById(to)?.side === side, roadSky(to));
}
/** The quickest ways over the roads from the land this hero stands in, under this sky: one pass, and a new one when one of them changes. The isle's ships are the Harbourmaster's, never a road. */
const ways = $derived.by((): ReturnType<typeof quickest> => {
  const from = zoneOf(game.me?.character.location)?.region;
  if (!from) return new Map();
  const pace = myPace();
  return quickest(from, game.roads.filter((r) => !(r.kind === 'ship' && (ISLE_REGIONS.has(r.a) || ISLE_REGIONS.has(r.b)))),
    (id) => { const l = landById(id); return !!l?.open && !!l.entry; }, (secs, a, b) => legSeconds(secs, a, b, pace));
});
/** The lands on the way from here to another one, and its seconds. */
function roadsTo(to: string): { lands: string[]; total: number } | null {
  const end = ways.get(to), lands: string[] = [];
  if (!end) return null;
  for (let l = to; ways.get(l)!.by; l = ways.get(l)!.by) lands.unshift(l);
  return { lands, total: end.secs };
}
const inLand = (land: string | undefined) => (id: string) => zoneOf(id)?.region === land;

/** v0.40.9: the nearest place where wounds close at night too: this land's town, as gloom_fall() picks it, else the hearth the sky names. */
export function hearthTarget(): Target | undefined {
  const land = zoneOf(game.me?.character.location)?.region;
  const town = game.zones.filter((z) => z.region === land && (z.city || z.trade)).sort((a, b) => Number(!!b.city) - Number(!!a.city))[0]?.id ?? sky()?.hearth;
  return town ? { zone: town } : undefined;
}

/** Seconds from here to there, about; null when no way is known. */
export function secondsTo(t: Target): number | null {
  const me = game.me;
  const from = zoneOf(me?.character.location), to = zoneOf(t.zone);
  if (!me || !from || !to) return null;
  const quick = (1 - (me.perk_effects?.hunt_speed ?? 0)) * isleMul(me.character.side, from.region);
  let secs = 0, at: string = from.id;
  if (from.region !== to.region) {
    const way = roadsTo(to.region ?? '');
    if (!way) return null;
    secs += way.total;
    at = game.regions.find((r) => r.id === to.region)?.entry ?? to.id;
  }
  if (at !== to.id) {
    const p = shortestPath(at, to.id, game.paths, inLand(to.region ?? undefined));
    if (!p) return null;
    secs += p.total * quick * mountMul(me.mount);
  }
  const goal = spotOf(t.spot);
  if (goal) secs += from.id === to.id ? walkSeconds(spotOf(mySpot() ?? undefined) ?? city.spots.find((s) => s.city === to.id && s.kind === 'gate'), goal) : 5;   // no spot yet = by the gate, as city_walk() has it
  return Math.round(secs);
}

/** Road time to a land for this hero, on foot, with the post or on their mount; null when no road leads there. */
export function landSeconds(land: string | null | undefined): number | null {
  const way = land ? ways.get(land) : undefined;
  return way ? Math.round(way.secs) : null;
}

/** How the hero gets along on the long roads, for a way that leads out of this land: on the post, its last levels, and then the best horse they can pay. */
export function roadNote(zone: string | null | undefined): string {
  const me = game.me!, c = me.character;
  if (me.mount || !c.side || !zone || zoneOf(zone)?.region === zoneOf(c.location)?.region) return '';
  const horse = [...city.mounts].sort((a, b) => a.price - b.price)[0];
  if (postRide(me)) {
    if (!horse || c.level < POST_LEVEL - 2)
      return c.side === 'ashcross' ? __t("🐎 On the Council's post, free up to level {0}.", [POST_LEVEL]) : __t("🐎 On the crown's post, free up to level {0}.", [POST_LEVEL]);
    return __t('🐎 The post carries you up to level {0}. After that you need a horse: a {1} costs {2} gold at any Stables, and you have {3}.', [POST_LEVEL, trData(horse.name), num(horse.price), num(c.gold)]);
  }
  const best = city.mounts.filter((m) => m.price <= c.gold && m.min_level <= c.level).sort((a, b) => b.speed - a.speed)[0];
  return best ? __t('🐎 You go on foot. A {0} costs {1} gold at any Stables, and you have {2}.', [trData(best.name), num(best.price), num(c.gold)]) : '';
}

/** Seconds to a place, about, worked out quickly enough for a long list: the road to its land, then the paths inside it. Null when no way is known. */
export function placeSeconds(zone: string): number | null {
  const me = game.me, from = zoneOf(me?.character.location), to = zoneOf(zone);
  const road = landSeconds(to?.region);
  if (!me || !from || !to || road === null) return null;
  const at = from.region === to.region ? from.id : landById(to.region)?.entry ?? to.id;
  const p = shortestPath(at, to.id, game.paths, inLand(to.region));
  return p ? Math.round(road + p.total * (1 - (me.perk_effects?.hunt_speed ?? 0)) * isleMul(me.character.side, from.region) * mountMul(me.mount)) : null;
}
/** Is this land the hero's own side's, or nobody's? The others ask for a border writ. */
export const freeLand = (land: string | null | undefined) => { const l = landById(land); return !l?.side || l.side === game.me?.character.side; };

// ---- the way there ------------------------------------------------------------------------------
export const trail = $state<{ to: Target | null }>({ to: null });
/** What the hero was doing when the trail last sent them on, so one leg is never asked for twice. */
let asked = '';

export function goTo(t: Target) {
  asked = '';
  game.lastBattle = null;
  trail.to = { ...t };
}
export function leaveTrail() {
  trail.to = null;
}

function arrive(t: Target) {
  trail.to = null;
  if (t.talk) { dialogue.quest = t.talk.quest ?? null; dialogue.with = t.talk.who; }
  else game.wantTab = 'adventure';
}

/**
 * Takes the next leg when the hero stands still. Called from an effect in App.svelte whenever the hero's place
 * or action changes; a fight on the way (an ambush) simply holds the trail until it is over.
 */
export async function followTrail() {
  const t = trail.to, me = game.me;
  if (!t || !me || game.busy) return;
  const c = me.character;
  if (atTarget(t)) { arrive(t); return; }
  if (c.auto_monster) { trail.to = null; toast(__t('Stop Auto-Battle first'), 'error'); return; }
  if (c.action || me.battle || game.lastBattle) return;
  if (liveHp() < 1) { trail.to = null; return; }
  const from = zoneOf(c.location), to = zoneOf(t.zone);
  if (!from || !to) { trail.to = null; return; }
  const here = `${c.location}|${mySpot() ?? ''}|${c.action_started_at ?? ''}`;
  if (asked === here) { trail.to = null; return; } // the server refused that leg: the toast says why
  asked = here;
  if (from.region !== to.region) {
    const way = roadsTo(to.region ?? '');
    if (!way?.lands.length) { trail.to = null; return; }
    await planRoute(way.lands);
  } else if (from.id !== to.id) {
    const p = shortestPath(from.id, to.id, game.paths, inLand(to.region ?? undefined));
    if (!p?.zones.length) { trail.to = null; return; }
    await planWalk(p.zones);
  } else {
    const s = spotOf(t.spot);
    if (!s) { trail.to = null; return; }
    await walkTo(s);
  }
  if (trail.to && !game.me?.character.action && !game.me?.battle && !atTarget(t)) trail.to = null;
}

// ---- what to do next ----------------------------------------------------------------------------
/** Townsfolk this hero has talked to while "Faces of Hearthmoor" runs, so the card can name somebody new. */
const metKey = () => `tv-met-${game.me?.character.id ?? ''}`;
export const met = $state<{ ids: string[] }>({ ids: [] });
export function loadMet() {
  met.ids = store.json<string[]>(metKey(), []);
  lost.id = store.get(lostKey()) ?? '';
}
export function noteMet(id: string) {
  if (met.ids.includes(id) || !myQuests().some((q) => q.kind === 'do' && q.target === 'talk' && q.status === 'active')) return;
  met.ids = [...met.ids, id];
  store.setJson(metKey(), met.ids);
}

/** The name the steward's quests of a side go by: every kingdom of players shares first_crown_*, whose places are those of Ashcross. */
const stewardSide = (side: string | null | undefined) => (side?.startsWith('crown_') ? 'crown' : side);
const folk = (npc: string): Townsperson | undefined => TOWNSFOLK.find((p) => (p.gives ?? []).includes(npc));
const cityWith = (spot: string) => city.spots.find((s) => s.id === spot)?.city ?? 'hearthmoor';

/** Where the giver of a quest stands. */
export function giverTarget(q: { id: string; npc: string }): Target | undefined {
  if (q.npc === 'board') return nearestBoard();
  const p = folk(q.npc);
  if (p?.zone) return { zone: p.zone, talk: { who: p.id, quest: q.id } };
  if (p?.spot) return { zone: cityWith(p.spot), spot: p.spot, talk: { who: p.id, quest: q.id } };
  // Class trainers and the stewards: they have a building with their quests in it, not a conversation.
  if (q.npc !== 'steward' && game.me?.character.side) {   // v0.40.0: off the isle, the trainer who is nearest by road
    const s = nearestSpot((x) => x.npc === q.npc && x.city !== 'hearthmoor');
    if (s) return { zone: s.city, spot: s.id };
  }
  const home = q.npc === 'steward' ? capitalId(sideOf(stewardSide(game.me?.character.side) === 'crown' ? 'ashcross' : game.me?.character.side)) : 'hearthmoor';
  const s = city.spots.find((x) => x.npc === q.npc && x.city === home);
  return s && { zone: s.city, spot: s.id };
}

/** Every Bounty board: by the gate of a city, and in a village at the trader's shed (a village has no buildings to walk between: the place is enough). */
let boardsOf: { spots: unknown; zones: unknown; all: Target[] } | null = null;
function boards(): Target[] {
  if (boardsOf?.spots !== city.spots || boardsOf.zones !== game.zones)
    boardsOf = { spots: city.spots, zones: game.zones, all: [...city.spots.filter((s) => s.npc === 'board').map((s): Target => ({ zone: s.city, spot: s.id })),
      ...game.zones.filter(hasVillageBoard).map((z): Target => ({ zone: z.id }))] };
  return boardsOf.all;
}
export const hasVillageBoard = (z: Zone | undefined) => !!z?.trade && !z.city;
/** Any board takes and pays a bounty: the one here, else the nearest by road, in the hero's own lands or in one without a crown. */
export function nearestBoard(): Target | undefined {
  const at = zoneOf(game.me?.character.location);
  const landOf = (t: Target) => zoneOf(t.zone)?.region;
  return boards().find((t) => t.zone === at?.id)
    ?? nearestPlace(boards(), (t) => landSeconds(landOf(t)), (t) => landOf(t) === at?.region || freeLand(landOf(t)), (t) => placeSeconds(t.zone));
}
/** Which tab a village opens with. */
export function firstVillageTab(): 'board' | 'main' {
  const board = (city.state?.quests ?? []).filter((q) => q.npc === 'board');
  return villageTab({ ready: board.some((q) => q.status === 'ready'), goods: tradeGoods(game.me!.resources) > 0,
    open: myQuests().length < (city.state?.quest_max_active ?? 6) && board.some(takeable) });
}
/** Can this notice be taken now? One that was done before comes back after a while. */
const takeable = (q: Quest) => q.min_level <= game.me!.character.level && (!q.status || (q.status === 'claimed' && q.repeatable && Date.parse(q.available_at ?? '') <= serverNow()));
/** The hall of a court that serves this hero: the one in the own capital or one of the envoys, whichever is nearer. */
export function courtTarget(): Target | undefined {
  const side = game.me?.character.side;
  const s = side ? nearestSpot((x) => x.kind === 'court' && (x.npc === side || x.npc === 'envoys')) : undefined;
  return s && { zone: s.city, spot: s.id };
}
/** Such a building here, or else the one that is nearest by road. */
export function nearestSpot(fits: (s: (typeof city.spots)[number]) => boolean) {
  const here = game.me?.character.location;
  const all = city.spots.filter(fits);
  const away = (id: string) => landSeconds(zoneOf(id)?.region) ?? Infinity;
  return all.find((s) => s.city === here) ?? all.reduce<(typeof all)[number] | undefined>((a, b) => (away(b.city) < (a ? away(a.city) : Infinity) ? b : a), undefined);
}

const huntable = (m: Monster) => {
  const z = zoneOf(m.zone_id);
  return m.kind === 'normal' && !!z && !z.dungeon && !z.gather && !z.settlement;
};
/** How long a monster takes to bring down, about: a shell eats most of the first blow, a phasing one slips away, a coward flees. */
const effort = (m: Monster) => m.hp * m.atk * (m.traits?.includes('shell') ? 2 : 1) * (m.traits?.includes('phasing') ? 1.4 : 1) * (m.traits?.includes('coward') ? 3 : 1);
/** The best monster for a hero of this level out of a list: of the highest level that is not above them, the easiest. */
export function fair(list: Monster[]): Monster | undefined {
  const lvl = game.me?.character.level ?? 1;
  const by = [...list].sort((a, b) => a.level - b.level || effort(b) - effort(a));
  const top = by.filter((m) => m.level <= lvl).at(-1);
  return top ?? by.filter((m) => m.level === by[0].level).at(-1);
}

function fightAct(m: Monster | undefined): StepAct | undefined {
  if (!m) return undefined;
  const me = game.me!;
  const together = withMe() > 0;
  return {
    label: together ? __t('👥 Fight together: {0}', [m.name]) : m.kind === 'boss' ? __t('⚔ Challenge {0}', [m.name]) : __t('⚔ Fight: {0}', [m.name]),
    disabled: game.busy || !!me.character.action || !!me.character.auto_monster || liveHp() < 1,
    run: () => { game.wantTab = 'adventure'; void (together || isGiant(m) ? partyFight(m.id) : startFight(m.id)); },
    fight: m.id,
  };
}

function autoAct(m: Monster): StepAct {
  const me = game.me!;
  // v0.34.4: before it is unlocked for this monster, the button counts the wins instead of answering with an error.
  const wins = me.records[m.id]?.kills ?? 0, need = autoKills(m, game.zones);
  const locked = wins < need;
  return { label: locked ? __t('♾ Auto-Battle: {0} of {1} wins', [wins, need]) : __t('♾ Auto-Battle'), disabled: locked || game.busy || !!me.character.action || !!me.character.auto_monster || !!me.battle || liveHp() < 1, run: () => { game.wantTab = 'adventure'; void startAuto(m.id); } };
}

// ---- after a defeat (v0.40.9) --------------------------------------------------------------------
/** The monster that won the last fight. Kept on the device: a reload does not make it any easier. */
const lost = $state<{ id: string }>({ id: '' });
const lostKey = () => `tv-lost-${game.me?.character.id ?? ''}`;
/** Called with every result: a defeat is remembered until this monster is beaten or another fight is lost. */
export function noteResult(b: Pick<Battle, 'monster_id' | 'status'> | null) {
  if (!b || (b.status !== 'lost' && !(b.status === 'won' && b.monster_id === lost.id))) return;
  lost.id = b.status === 'lost' ? b.monster_id : '';
  store.set(lostKey(), lost.id);
}
const beatMe = (m: Monster) => { const r = game.me!.records[m.id]; return lost.id === m.id || (!!r && r.deaths > 0 && !r.kills); };
/** Up to three things that would make the difference, the hero's own first; what a button can do has one. */
function afterDefeat(): { tips: string[]; alts: StepAct[] } {
  const me = game.me!, c = me.character, tips: string[] = [], alts: StepAct[] = [];
  const left = c.stat_points + (c.class ? me.perk_points : 0);
  if (left) tips.push(__t('Spend your points: {0} are left.', [left]));   // their buttons stand at the foot of the card
  const gear = spareGear();
  if (gear.length) {
    tips.push(__t('Put on what lies in your bag.'));
    alts.push({ label: __t('🎽 Put all {0} on', [gear.length]), disabled: game.busy, run: () => { void (async () => { for (const e of gear) await equip(e.id); })(); } });
  }
  const sk = game.skills.filter((s) => me.my_skills?.[s.id] === true).sort((a, b) => a.min_level - b.min_level)[0];
  if (sk) tips.push(__t('Use {0}: in a fight your skills have buttons of their own.', [__t(sk.name)]));
  if (city.state && (city.state.pouch?.bandage ?? 0) < 3) {
    tips.push(__t('Buy bandages: they heal you in the middle of a fight.'));
    const shop = nearestSpot((s) => s.kind === 'apothecary');
    if (shop && tips.length <= 3) alts.push({ label: __t('🩹 To the apothecary'), run: () => goTo({ zone: shop.city, spot: shop.id }) });
  }
  tips.push(__t('Call for help in the fight when it goes badly.'));
  return { tips: tips.slice(0, 3), alts };
}
/** The step to a monster that won last time says so, and what to do first. */
function wise(s: Step, m: Monster | undefined): Step {
  if (!m || !beatMe(m)) return s;
  const a = afterDefeat();
  return { ...s, text: __t('{0} beat you last time. Before you try again:', [m.name]), tips: a.tips, alts: [...(s.alts ?? []), ...a.alts] };
}

/** A good place to grow: where a fair fight is, nearest first. */
function growStep(key: string, title: string, text: string): Step {
  const c = game.me!.character;
  const mine = zoneOf(c.location);
  const isle = !!mine?.region && ISLE_REGIONS.has(mine.region);
  const near = game.monsters.filter((m) => {
    if (!huntable(m)) return false;
    const r = zoneOf(m.zone_id)?.region;
    return isle ? ISLE_REGIONS.has(r ?? '') : r === mine?.region;
  });
  const best = fair(near);
  // A fair fight right here beats a walk to one that is a level better.
  const here = fair(near.filter((m) => m.zone_id === c.location));
  const pick = here && best && here.level >= best.level - 1 && here.level <= c.level + 1 ? here : best;
  return wise({ key, icon: '⭐', title, text, target: pick && { zone: pick.zone_id }, act: fightAct(pick), alts: pick && atTarget({ zone: pick.zone_id }) ? [autoAct(pick)] : undefined }, pick);
}

/**
 * Where a hero past the first hunting grounds grows best: the nearest place with a monster of their level or a little
 * under it, in their own kingdom's lands or in lands without a crown. Fights pay less the further below you they are (huntOrder).
 */
function huntStep(key: string, title: string, text: string): Step {
  const c = game.me!.character;
  const mine = zoneOf(c.location)?.region;
  let pick: { m: Monster; cost: number } | undefined;
  const byZone = new Map<string, Monster[]>();
  for (const m of game.monsters) if (m.level <= c.level && m.level >= c.level - HUNT_BELOW && huntable(m)) byZone.set(m.zone_id, [...(byZone.get(m.zone_id) ?? []), m]);
  for (const [zone, list] of byZone) {
    const land = landById(zoneOf(zone)?.region);
    if (!land?.open || (land.id !== mine && land.side && land.side !== c.side)) continue;
    const road = landSeconds(land.id);
    if (road === null) continue;
    const secs = zone === c.location ? 0 : road + 60;
    const m = fair(list);
    if (!m) continue;
    const cost = huntOrder(secs, c.level - m.level);
    if (!pick || cost < pick.cost) pick = { m, cost };
  }
  if (!pick) return growStep(key, title, text);
  return wise({ key, icon: '⭐', title, text, target: { zone: pick.m.zone_id }, act: fightAct(pick.m), alts: atTarget({ zone: pick.m.zone_id }) ? [autoAct(pick.m)] : undefined }, pick.m);
}

const openTab = (tab: string): (() => void) => () => { game.wantTab = tab; };

const GLADE = 'g_herbs_hearthmoor_vale';
const standing = () => { const me = game.me!; return game.busy || !!me.character.action || !!me.character.auto_monster || !!me.battle; };
const gatherAct = (): StepAct => ({ label: __t('🌿 Gather'), disabled: standing() || liveHp() < 1, run: () => { void gather(); } });

/** Herbs, with the sickle the story gives: bare hands find something on one try in ten, the sickle on every second. */
function gatherStep(base: Omit<Step, 'text'>): Step {
  const sickles = game.me!.inventory.filter((e) => e.item.tool_kind === 'sickle');
  if (sickles.length && !sickles.some((e) => e.equipped))
    return { ...base, text: __t('You have a sickle in your bag. With it you find herbs five times as often as with bare hands.'),
      act: { label: __t('🛠 Equip: {0}', [sickles[0].name]), disabled: game.busy, run: () => { void equip(sickles[0].id); } } };
  return { ...base, target: { zone: GLADE }, act: gatherAct(),
    text: sickles.length ? __t('The herb glade is safe ground. Each try takes about half a minute; found or not, it counts.')
      : __t('The herb glade is safe ground. Each try takes about half a minute; found or not, it counts. With a Copper Sickle from the Toolmaker you find far more.') };
}

/** Something this hero can pay for right now: bandages first, then the simplest work. */
function craftStep(base: Omit<Step, 'text'>): Step {
  const me = game.me!, have = me.resources ?? {};
  // A full pouch takes no more of a brew.
  const fits = (r: { out_kind: string; out_id: string; out_qty: number }) => r.out_kind !== 'consumable' || (city.state?.pouch?.[r.out_id] ?? 0) + r.out_qty <= (city.state?.pouch_max ?? 0);
  const can = game.recipes
    .filter((r) => fits(r) && r.tier <= 1 && (r.prof_level ?? 0) === 0 && r.gold <= me.character.gold && r.kind !== 'gear' && Object.entries(r.inputs).every(([k, n]) => (have[k] ?? 0) >= n))
    .sort((a, b) => Number(b.out_id === 'bandage') - Number(a.out_id === 'bandage') || Number(b.kind === 'medicine') - Number(a.kind === 'medicine') || a.gold - b.gold)[0];
  const spot = can && city.spots.find((s) => s.city === 'hearthmoor' && s.station === (can.station ?? 'general'));
  if (!can || !spot) return { ...base, target: { zone: GLADE }, act: gatherAct(), text: __t('Two herbs make five bandages. Gather in the herb glade until you have them.') };
  return { ...base, target: { zone: 'hearthmoor', spot: spot.id }, text: __t('You have what it takes to make this: {0}. The bench does the work; you may walk away once it is done.', [trData(can.name)]),
    act: { label: __t('🔨 Make: {0}', [trData(can.name)]), disabled: standing(), run: () => { void craft(can.id); } } };
}

/** The first Auto-Battle: against the monster this hero has beaten most often, or one more win towards it. */
function autoStep(base: Omit<Step, 'text'>): Step {
  const c = game.me!.character, land = zoneOf(c.location)?.region, isle = ISLE_REGIONS.has(land ?? '');
  const wins = (m: Monster) => game.me!.records[m.id]?.kills ?? 0;
  const list = game.monsters.filter((m) => huntable(m) && m.level <= c.level + 1 && ISLE_REGIONS.has(zoneOf(m.zone_id)?.region ?? '') === isle && (isle || zoneOf(m.zone_id)?.region === land));
  const far = (m: Monster) => (m.zone_id === c.location ? 0 : (landSeconds(zoneOf(m.zone_id)?.region) ?? 1e6) + 60);
  const open = list.filter((m) => wins(m) >= autoKills(m, game.zones)).sort((a, b) => far(a) - far(b) || b.level - a.level)[0];
  const m = open ?? list.sort((a, b) => wins(b) - wins(a) || far(a) - far(b))[0];
  if (!m) return { ...base, text: '' };
  const text = open ? __t('Your hero fights on alone, also while you are away. Stop it whenever you like.')
    : __t('{0} of {1} wins against {2}: then Auto-Battle fights it for you.', [wins(m), autoKills(m, game.zones), m.name]);
  return { ...base, text, target: { zone: m.zone_id }, act: open ? autoAct(m) : fightAct(m) };
}
const pathAct = (): StepAct => ({ tab: 'perks', label: __t('🔀 Show me the choices'), run: () => { game.perksView = 'skills'; game.wantTab = 'perks'; } });
/** How to do an active quest. */
const writeLetter = () => { mail.social = 'mail'; mail.write = true; game.wantTab = 'friends'; };

/** A guardian on the way down to this monster that has not fallen yet: the first one, or none when the stair is open. */
function stairTo(m: Monster): Monster | undefined {
  const z = zoneOf(m.zone_id);
  if (!z?.dungeon || (z.floor ?? 1) < 2) return undefined;
  const above = (zonesByRegion(game.zones).get(z.region ?? '') ?? []).filter((f) => f.dungeon === z.dungeon && (f.floor ?? 1) < z.floor!).sort((a, b) => (a.floor ?? 0) - (b.floor ?? 0));
  for (const f of above) {
    const g = game.monsters.find((x) => x.zone_id === f.id && x.kind === 'boss');
    if (g && !(game.me!.records[g.id]?.kills > 0)) return g;
  }
  return undefined;
}

function doing(q: Quest): Step {
  const base = { key: `do:${q.id}`, icon: STORY[q.id]?.icon ?? '🎯', title: questGoal(q), progress: q.need > 1 ? { n: q.progress, of: q.need } : undefined };
  if (trialLevel(q)) return { ...huntStep(base.key, base.title, __t('A trial of the class hall: every monster near your level counts.')), icon: base.icon, progress: base.progress };
  if (q.kind !== 'do') {
    const list =
      q.kind === 'kill' ? game.monsters.filter((m) => m.id === q.target)
      : q.kind === 'zone' ? game.monsters.filter((m) => m.zone_id === q.target && m.kind === 'normal')
      : game.monsters.filter((m) => huntable(m) && zoneOf(m.zone_id)?.region === q.target);
    let m = fair(list);
    const lvl = game.me!.character.level;
    const down = m && stairTo(m);
    if (down && m) {
      const floor = zoneOf(m.zone_id)?.floor ?? 1;
      m = down;
      return wise({ ...base, target: { zone: m.zone_id }, act: fightAct(m),
        text: __t('It waits on floor {0}. The stair is barred by the guardian of floor {1}: {2}. Beat each guardian once and the way stays open.', [floor, zoneOf(m.zone_id)?.floor ?? 1, m.name]) }, m);
    }
    const text = m && m.level > lvl + 1
      ? __t('It is level {0} and you are level {1}: put on your best gear, take bandages, and call for help in the fight if it goes badly.', [m.level, lvl])
      : m && lvl >= 10 ? (q.kind === 'kill' ? __t('Level {0}. It lives here: {1}.', [m.level, placeName({ zone: m.zone_id })])   // (v0.42.1: how to fight is for the first levels)
        : __t('Every win there counts. A fair fight for you: {0}, level {1}. Place: {2}.', [m.name, m.level, placeName({ zone: m.zone_id })]))
      : __t('Attack each turn. When the monster gathers itself for a heavy blow, press Defend.');
    // Many wins of the same kind: Auto-Battle does them as well.
    const known = !!m && ((game.me!.records[m.id]?.kills ?? 0) >= autoKills(m, game.zones) || !!game.me!.character.side);
    const alts = m && q.need > 1 && known && m.level <= lvl + 1 && atTarget({ zone: m.zone_id }) ? [autoAct(m)] : undefined;
    return wise({ ...base, text, target: m && { zone: m.zone_id }, act: fightAct(m), alts }, m);
  }
  const at = (spot: string, text: string, act?: StepAct, alts?: StepAct[]): Step => ({ ...base, text, target: { zone: cityWith(spot), spot }, act, alts });
  switch (q.target) {
    case 'equip': {
      const worn = chestWorn();
      if (worn) return { ...base, text: __t('You wear it already: put it on once more, and the quest is done.'), act: { label: __t('🛠 Equip: {0}', [worn.name]), disabled: game.busy, run: () => { void wearAgain(); } } };
      return { ...base, text: __t('On the Hero page, tap the empty Chest slot (or a piece in your bag) and press Equip.'), act: { tab: 'hero', label: __t('Open the Hero page'), run: () => { game.heroView = 'gear'; game.wantTab = 'hero'; } } };
    }
    case 'talk': {
      const c = game.me!.character;
      const list = TOWNSFOLK.filter((p) => p.spot && cityWith(p.spot) === 'hearthmoor' && !met.ids.includes(p.id));
      const p = list.find((x) => x.spot === mySpot() && c.location === 'hearthmoor') ?? list[0];
      if (!p) return { ...base, text: __t('Open the People tab of any place in town.'), target: { zone: 'hearthmoor' } };
      return { ...base, text: __t('{0} is one of them. The People tab of every place lists who stands there.', [p.name]), target: { zone: 'hearthmoor', spot: p.spot, talk: { who: p.id } },
        act: { label: __t('💬 Talk to {0}', [p.name]), run: () => { dialogue.quest = null; dialogue.with = p.id; } } };
    }
    case 'sell': return { ...at('hm_junk', __t('Something you no longer need: your old weapon, for example.')), inList: __t('Tick it in the sale list, then press Sell.') };
    case 'buy': return { ...at('hm_apothecary', __t('Bandages heal you in a fight, so they are a good first buy. Any other shop counts too.')), inList: __t('Press Buy in the shop list.') };
    case 'gather': case 'gather_herbs': return gatherStep(base);
    case 'craft': return craftStep(base);
    case 'level': return growStep(base.key, base.title, __t('Every win gives experience. So does every quest: people with a ❗ have work for you.'));
    case 'class': {
      const init = city.town?.initiations ?? [];
      const ready = init.find((i) => i.status === 'ready');
      const active = init.find((i) => i.status === 'active');
      if (ready) {
        const cls = CLASSES[ready.npc as ClassId]?.name ?? '';
        return { ...base, key: `in:${ready.id}`, icon: '🏛', title: __t('Join your class: {0}', [cls]), text: __t('You have proved yourself. Your trainer hands you the weapon and the first skill of the class.'),
          target: { zone: 'hearthmoor', spot: `hm_${ready.npc}` }, act: { label: __t('🏛 Join: {0}', [cls]), disabled: game.busy, run: () => { void claimQuest(ready.id); } } };
      }
      if (active) return { ...doing({ ...active, repeatable: false } as unknown as Quest), key: `init:${active.id}`, icon: '🏛', progress: { n: active.progress, of: active.need } };
      // Standing before a trainer: take that one's initiation, or look at the others again.
      const here = game.me!.character.location === 'hearthmoor' ? init.find((i) => i.npc === spotOf(mySpot() ?? undefined)?.npc) : undefined;
      const compare: StepAct = { label: __t('🎭 Compare the classes'), run: () => { story.classes = true; } };
      if (here) return { ...base, text: __t('Take this initiation (a few easy fights in Mossy Hollow) and you join the class. Or look at the others first.'),
        act: { label: __t('🏛 Take: {0}', [here.title]), disabled: game.busy, run: () => { void acceptQuest(here.id); } }, alts: [compare] };
      return { ...base, text: __t('This decides how you fight. Look at all of them, pick one, and its trainer gives you a few easy fights to prove yourself.'), act: compare };
    }
    case 'envoy': {
      // The Smith can be asked twice, so a hero who knows nobody yet can do both errands here.
      const costs = city.state?.upgrades ?? {}, gold = game.me!.character.gold;
      const own = game.me!.inventory.filter((e) => e.equipped && !noUpgrade(e.item) && costs[String(e.id)] && costs[String(e.id)].cost <= gold);
      const pick = own.sort((a, b) => Number(b.item.slot === 'weapon') - Number(a.item.slot === 'weapon') || costs[String(a.id)].cost - costs[String(b.id)].cost)[0];
      return { ...at('hm_smithy', pick
          ? __t('The Smith makes a piece stronger for gold, and each time counts as an errand. A letter, a companion from the tavern or a friendly duel count too.')
          : __t('Any two of four: upgrade an item here, send a letter, hire a companion at the tavern, or fight a friendly duel.')),
        act: pick && { label: __t('⬆ Upgrade: {0} ({1} gold)', [pick.name, costs[String(pick.id)].cost]), disabled: game.busy, run: () => { void upgradeItem(pick.id); } },
        alts: [
          { label: __t('✉ Write a letter'), run: writeLetter },
          { label: __t('🍺 To the tavern'), run: () => goTo({ zone: 'hearthmoor', spot: 'hm_tavern' }) },
        ] };
    }
    case 'auto': return autoStep(base);
    case 'king': return { ...base, icon: '👑', text: __t('Every strike counts, from wherever you are. Between two of them you catch your breath for half a minute.'), act: { tab: 'boss', label: __t('Strike the king'), run: openTab('boss') } };
    case 'role': return { ...base, icon: '🔀', text: __t('Two paths lead on from your class. Read both: the skills you get from now on follow the one you take.'), act: pathAct() };
    case 'spec': return { ...base, icon: '🔀', text: __t('Five specializations grow from your subclass. Each brings its own skills and its own branch of the tree.'), act: pathAct() };
    case 'mail': return { ...base, text: __t('A letter to any hero counts, also one to a friend from the isle.'), act: { tab: 'friends', label: __t('✉ Write a letter'), run: writeLetter } };
    case 'side': return { ...at('hm_harbour', __t('Compare the six kingdoms and the free city, then board. The ship sails at once and there is no way back.'), { label: __t('⚓ Choose a banner'), run: () => { story.board = true; } }) };
    default: {
      const tip = STORY[q.id]?.tip;
      return { ...base, text: tip ?? '', act: { tab: 'quests', label: __t('Open the quest log'), run: openTab('quests') } };
    }
  }
}

/** The way of any quest in the log: a place where it can be done, when there is one. */
export const stepFor = (q: Quest): Step | null => (game.me && q.status === 'active' ? doing(q) : null);

function handIn(q: Quest): Step {
  // v0.40.9: the steward's work in another land is paid where the hero stands.
  if (q.afar && q.status === 'ready')
    return { key: `letter:${q.id}`, icon: '✔', title: __t('Hand in: {0}', [q.title]), text: q.npc === 'steward' ? __t('You hand this one in from where you stand: a letter goes to the steward.') : __t('You hand this one in from where you stand: {0} gets a letter.', [questGiver(q.npc)]),
      act: { label: __t('✔ Hand in'), disabled: game.busy, run: () => { void claimQuest(q.id); } } };
  const p = folk(q.npc);
  const t = giverTarget(q);
  return {
    key: `in:${q.id}`, icon: '✔', title: __t('Hand in: {0}', [q.title]), target: t,
    text: q.npc === 'board' ? __t('Any Bounty board pays you. The nearest one hangs in {0}.', [t ? trData(zoneOf(t.zone)?.name ?? '') : ''])
      : __t('{0} is waiting for you at {1}.', [questGiver(q.npc), t ? placeName(t) : '']),
    act: p ? { label: __t('💬 Talk to {0}', [p.name]), run: () => { dialogue.quest = q.id; dialogue.with = p.id; } }
      : { label: __t('✔ Hand in'), disabled: game.busy, run: () => { void claimQuest(q.id); } },
  };
}
function take(q: Quest): Step {
  const s = handIn(q);
  return { ...s, ...(folk(q.npc) ? {} : { act: { label: __t('❗ Accept'), disabled: game.busy, run: () => { void acceptQuest(q.id); } } }), key: `new:${q.id}`, icon: '❗', title: __t('New quest: {0}', [q.title]), text: __t('{0} has the next part of the story, at {1}.', [questGiver(q.npc), s.target ? placeName(s.target) : '']) };
}

/** Errands worth a detour while the story waits for a level: one hero alone can do each of them. */
const DETOURS = ['story_points', 'story_salvage', 'story_flotsam', 'story_fish', 'story_cook', 'story_wild'];

/** The level from which a hero is past the hunting ground at the gate: bounties, Auto-Battle and the lands further out. */
const PREP_LEVEL = 10;
/** v0.34.4: from here on the hero is on their own (the story ends at 30), and the card stops reminding of points. */
const CARE_LEVEL = 30;
const WEAR = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring', 'artifact', 'belt', 'backpack'];
/** "Later" on a card about points or gear: quiet until the next level, also after a reload. */
const later = $state({ at: visit.get('tv-later') ?? '' });

/** Finds in the bag for places where the hero wears nothing: one piece for each, the best of them. */
function spareGear(): InventoryEntry[] {
  const me = game.me!, c = me.character;
  const worn = new Set(me.inventory.filter((e) => e.equipped).map((e) => e.item.slot));
  const best = new Map<string, InventoryEntry>();
  const worth = (e: InventoryEntry) => e.item.min_level * 100 + e.value;
  for (const e of me.inventory) {
    const s = e.item.slot;
    if (e.equipped || !WEAR.includes(s) || worn.has(s) || e.curse || wearLevel(e.item.min_level) > c.level || missingReqs(e.item, me.stats, me.profs).length) continue;
    const b = best.get(s);
    if (!b || worth(e) > worth(b)) best.set(s, e);
  }
  return [...best.values()];
}

/**
 * Points not spent and finds not worn are the whole difference between a hopeless fight and a fair one: with neither,
 * no class beats the first story boss, and nothing in the story ever said so.
 */
function getReady(s: Step | null): Step | null {
  const c = game.me!.character;
  if (c.level > CARE_LEVEL || c.action || c.auto_monster || trail.to || later.at === `${c.id}:${c.level}`) return null;
  const alts: StepAct[] = [{ label: s ? __t('Later: {0}', [s.title]) : __t('Later'), run: () => { later.at = `${c.id}:${c.level}`; visit.set('tv-later', later.at); } }];
  // The two choices of the class ladder: nothing asked for them, and a hero without them is far weaker than the level says.
  if (c.class && ((c.level >= 10 && !c.role) || (c.level >= 20 && c.role && !c.subclass)))
    return {
      key: 'path', icon: '🔀', title: c.role ? __t('Choose your specialization') : __t('Choose your subclass'),
      text: c.role ? __t('Five specializations grow from your subclass. Each brings its own skills and its own branch of the tree.')
        : __t('Two paths lead on from your class. Read both: the skills you get from now on follow the one you take.'),
      act: pathAct(), alts,
    };
  if (c.class && c.stat_points >= 5) {
    const main = CLASSES[c.class].primary, a = Math.ceil(c.stat_points / 2), b = c.stat_points - a;
    return {
      key: 'points', icon: '⬆', title: __t('Spend your {0} attribute points', [c.stat_points]),
      text: __t('They make you far stronger, and every level brings five more. {0} is what your class strikes with; Vitality is your health. Half and half is a good start.', [STAT_NAMES[main]]),
      act: { label: __t('⬆ +{0} {1}, +{2} Vitality', [a, STAT_NAMES[main], b]), disabled: game.busy, run: () => { void (async () => { await allocate(main, a); await allocate('vit', b); })(); } },
      alts: [{ label: __t('Choose myself'), run: () => { game.heroView = 'stats'; game.wantTab = 'hero'; } }, ...alts],
    };
  }
  if (c.class && game.me!.perk_points >= 3)
    return {
      key: 'tree', icon: '✦', title: __t('Spend your {0} skill tree points', [game.me!.perk_points]),
      text: __t('Each point takes one more node of the tree: health, damage, or a new trick for your class. The ones you can reach glow.'),
      act: { tab: 'tree', label: __t('✦ Open the skill tree'), run: () => { game.perksView = 'perks'; game.wantTab = 'perks'; } }, alts,
    };
  const gear = spareGear();
  if (gear.length)
    return {
      key: 'gear', icon: '🎽', title: __t('Put on what you found'),
      text: __t('In your bag, for places where you wear nothing yet: {0}.', [gear.map((e) => e.name).join(', ')]),
      act: { label: gear.length === 1 ? __t('🎽 Put it on') : __t('🎽 Put all {0} on', [gear.length]), disabled: game.busy, run: () => { void (async () => { for (const e of gear) await equip(e.id); })(); } },
      alts: [{ label: __t('Show my bag'), run: () => { game.heroView = 'gear'; game.wantTab = 'hero'; } }, ...alts],
    };
  return null;
}

/** Is the hero hurt, and do wounds close where they stand? */
export function bleeding(now = serverNow()): Care {
  if (!game.me) return null;
  const k = sky(), ward = !!k?.ward_until && Date.parse(k.ward_until) > now;
  return careFor({ hp: liveHp(now), max: game.me.stats.max_hp, regen: k?.regen ?? 1, tick: ward ? 0 : (k?.tick ?? 0) });
}
/** What to do now: first the hero's own points and gear, then the story. Worked out once for everybody who asks: the card, the panel under it, the end of a fight. */
const current = $derived.by((): Step | null => {
  let s = storyStep();
  // v0.40.3: on a slow line the kingdoms come after the quests: until then nobody knows where the steward stands, and "Accept" would only be refused.
  if (s && !s.target && /^(in|new):/.test(s.key)) s = null;
  // v0.40.9: out in the dark with open wounds the way to a hearth comes first (NextStep.svelte shows it); points can wait.
  if (s?.act?.fight && !game.me?.battle && bleeding()?.kind === 'dark') return s;
  // v0.42.5: what is done is handed in first: no fight lies on that way which points or gear would decide.
  if (game.me && !game.me.battle && !isReady(s?.key) && (s || !game.me.character.side || game.me.character.level >= PREP_LEVEL)) s = getReady(s) ?? s;
  return (kingWaits() && kingsStep(s)) || s;
});
export const nextStep = (): Step | null => current;

/** The night the hero said "Later" to. */
const skipped = $state({ night: '' });
/** One hour a week the Briar King comes first, from wherever the hero is, until ten strikes are done. */
function kingsStep(s: Step | null): Step | undefined {
  const n = city.state?.king, mine = kingsTally();
  if (!n || game.me!.battle || skipped.night === n.starts_at) return undefined;
  return {
    key: 'king', icon: '👑', title: __t("The King's Night has begun"), progress: mine?.hits ? { n: mine.hits, of: mine.need } : undefined,
    text: __t('The Briar King does not stay down tonight. Strike him from wherever you are: every fall makes the chest bigger.'),
    act: { tab: 'boss', label: __t('Strike the king'), run: openTab('boss') },
    alts: [{ label: s ? __t('Later: {0}', [s.title]) : __t('Later'), run: () => { skipped.night = n.starts_at; } }],
  };
}

/** The story waits for a level (`next`, when it is known): bounties pay twice for the fights that lead there. */
function between(next: number | null): Step {
  const c = game.me!.character, st = city.state!;
  const board = st.quests.filter((q) => q.npc === 'board');
  const done = board.find((q) => q.status === 'ready'), on = board.filter((q) => q.status === 'active');
  if (done && c.location === giverTarget(done)?.zone) return handIn(done);
  if (on.length) {
    // The one that can be done here, else the nearest.
    const away = (q: Quest) => { const t = doing(q).target; return t ? (t.zone === c.location ? 0 : (landSeconds(zoneOf(t.zone)?.region) ?? 1e6) + 60) : 1e7; };
    const q = on.map((x) => [x, away(x)] as const).sort((a, b) => a[1] - b[1])[0][0];
    return { ...doing(q), icon: '📌' };
  }
  if (done) return handIn(done);
  const title = next ? __t('Reach level {0}', [next]) : __t('Grow stronger');
  const text = next ? __t('The story goes on at level {0}. Every win brings you closer, and a bounty pays for the same wins a second time.', [next])
    : __t('Every win brings you closer to the next level, and a bounty pays for the same wins a second time.');
  const hunt = huntStep(`grow:${next ?? 'on'}`, title, text);
  // A notice worth taking: open now, no harder than the hero.
  const free = board.filter((q) => takeable(q) && !(q.kind === 'kill' && q.need === 1) && myQuests().length < (st.quest_max_active ?? 6));
  const at = free.length ? giverTarget({ id: '', npc: 'board' }) : undefined;
  if (!at) return hunt;
  if (c.location === at.zone && !hunt.alts) {
    const best = noticesFirst(free)[0];
    return { key: `board:${next ?? 'on'}`, icon: '📌', title: __t('Take a bounty'), text, target: at,
      act: { label: __t('❗ Accept: {0}', [best.title]), disabled: game.busy, run: () => { void acceptQuest(best.id); } },
      alts: [{ label: __t('Just hunt'), run: () => { if (hunt.target) goTo(hunt.target); } }] };
  }
  return { ...hunt, alts: [...(hunt.alts ?? []), { label: __t('📌 To the Bounty board'), run: () => goTo(at) }] };
}

/** v0.40.0: the last guardian of a dungeon this hero has not cleared, of their level or up to twelve below: the nearest one. */
function dungeonStep(): Step | undefined {
  const me = game.me!, c = me.character, beaten = (m: Monster) => me.records[m.id]?.kills > 0;
  const left = game.dungeons.filter((d) => {
    if (d.min_level > c.level || d.min_level < c.level - 12) return false;
    const land = landById(d.region);
    if (!land?.open || (land.side && land.side !== c.side) || landSeconds(d.region) === null) return false;
    const last = floorsOf(d.id).find((f) => (f.zone.floor ?? 1) === d.floors)?.boss;
    return !!last && !beaten(last);
  }).sort((a, b) => (landSeconds(a.region) ?? 0) - (landSeconds(b.region) ?? 0))[0];
  if (!left) return undefined;
  // Down to the first guardian still standing: each one bars the stair behind it until this hero has beaten it once.
  const guard = floorsOf(left.id).map((f) => f.boss).find((m) => m && !beaten(m));
  return wise({
    key: `dungeon:${left.id}`, icon: '🗝', title: __t('Clear a dungeon: {0}', [trData(left.name)]), target: { zone: guard?.zone_id ?? left.entry }, act: fightAct(guard),
    text: __t('Level {0}, {1} floors. You have not beaten its last guardian yet. Take medicine, and company if you can.', [left.min_level, left.floors]),
  }, guard);
}
/** The court of the hero's side: a finished task to hand in, or one worth taking. */
function courtStep(): Step | undefined {
  const st = court.state;
  if (!st || st.side !== game.me!.character.side) return undefined;
  const target = courtTarget();
  if (!target) return undefined;
  const done = st.tasks.find((t) => t.status === 'ready');
  if (done) return { key: `court:${done.id}`, icon: '👑', title: __t('Hand in: {0}', [done.title]), target, text: __t('{0} is waiting for you at {1}.', [__t('The court'), placeName(target)]),
    act: { label: __t('✔ Hand in'), disabled: game.busy, run: () => { void claimTask(done.id); } } };
  if (st.tasks.some((t) => t.status === 'active')) return undefined;
  const open = st.tasks.find((t) => !t.status && t.period === 'daily') ?? st.tasks.find((t) => !t.status);
  return open && { key: 'court:take', icon: '👑', title: __t('Take a task at the court'), target,
    text: __t('Today for example: {0}. The court pays in gold, experience and reputation.', [open.title]), act: { tab: 'city', label: __t('Read the tasks'), run: () => { court.look = true; openTab('city')(); } } };
}
/** v0.40.9: while the story waits for a level, the court has work too: it leads the card in its own city and is a button below it anywhere else. */
function withCourt(base: Step): Step {
  const royal = courtStep();
  if (!royal?.target) return base;
  const go = (s: Step): StepAct => (s.target && !atTarget(s.target) ? { label: `${s.icon} ${s.title}`, run: () => goTo(s.target!) } : s.act ?? { label: s.title, run: openTab('adventure') });
  if (courtLeads(game.me!.character.location === royal.target.zone, royal.key !== 'court:take', secondsTo(royal.target))) return { ...royal, alts: [go(base), ...(base.alts ?? [])] };
  return { ...base, alts: [...(base.alts ?? []), go(royal)] };
}
/**
 * Past the story there is no one road, so the card names a few and takes turns: a bounty the hero carries and a finished court
 * task come first, then every day another idea leads and the others are buttons below it.
 */
function onward(): Step {
  const base = between(null), royal = courtStep();
  if (base.key.startsWith('in:') || base.key.startsWith('do:')) return base;
  if (royal?.key !== 'court:take' && royal) return royal;
  const ideas = [base, dungeonStep(), royal].filter((x): x is Step => !!x);
  const lead = ideas[Math.floor(serverNow() / 86400000) % ideas.length];
  const others = ideas.filter((x) => x !== lead && x.target).map((x): StepAct => ({ label: `${x.icon} ${x.title}`, run: () => goTo(x.target!) }));
  return { ...lead, alts: [...(lead.alts ?? []), ...others] };
}

/** How well a notice suits the hero: near their level, and near on the road (twenty minutes count like a level). */
function noticeOrder(q: Pick<Quest, 'kind' | 'target' | 'min_level'>): number {
  const c = game.me!.character;
  const land = q.kind === 'land' ? q.target : zoneOf(q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id)?.region;
  return Math.abs(q.min_level + 1 - c.level) + (q.min_level > c.level ? 5 : 0) + (landSeconds(land) ?? 36000) / 1200;
}
/** Notices, the ones that suit the hero first. */
export const noticesFirst = <Q extends Pick<Quest, 'kind' | 'target' | 'min_level'>>(all: Q[]): Q[] => lightestFirst(all, noticeOrder, (a, b) => a.min_level - b.min_level);
/** Road time to where a notice sends you. */
export const noticeSeconds = (q: Pick<Quest, 'kind' | 'target'>) =>
  landSeconds(q.kind === 'land' ? q.target : zoneOf(q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id)?.region);

/** The story alone: the quest log shows its next part while it waits at its giver (`new:<quest>`). */
export function storyStep(): Step | null {
  const me = game.me, st = city.state;
  if (!me || !st || !me.character.race || !city.spots.length) return null;
  const c = me.character;
  // The surveyor's part goes on in a kingdom of players too, by the name of the side the hero came from (story_side() on the server).
  const line = (q: Quest) => (c.side ? q.id.startsWith(`first_${stewardSide(c.side)}_`) || q.npc === 'surveyor' : !!STORY[q.id]?.main);
  // Whoever went past Auto-Battle before it was a part of the story is not sent back for it.
  const past = (q: Quest) => q.id === 'story_auto' && !q.status && !!st.story_done?.includes('story_teller');
  const qs = st.quests.filter((q) => line(q) && !past(q)).sort((a, b) => order(a.id) - order(b.id));
  const of = (s: string) => qs.find((q) => q.status === s);
  const ready = of('ready');
  if (ready) return handIn(ready);
  const active = of('active');
  if (active) return doing(active);
  const offer = offered(qs.filter((q) => !q.status), c.level);   // v0.40.9: one that can be taken now goes before one that waits for a level
  if (!offer) {
    // In a kingdom with nothing left to take yet: the steward has more work later, and the lands further out are for level 10.
    if (!c.side) return null;
    if (c.level >= PREP_LEVEL) return c.level < CARE_LEVEL ? withCourt(between(null)) : onward();
    const g = growStep('grow:10', __t('Reach level {0}', [PREP_LEVEL]), __t('The lands further out begin around level {0}. Hunt close to home until then: the steward has more work for you as you grow.', [PREP_LEVEL]));
    return g.target ? withCourt(g) : null;
  }
  if (offer.min_level <= c.level) {
    if (myQuests().length >= (st.quest_max_active ?? 6))
      return { key: 'full', icon: '📜', title: __t('Your quest log is full'), text: __t('Hand in or abandon a quest to go on with the story.'), act: { tab: 'quests', label: __t('Open the quest log'), run: openTab('quests') } };
    return take(offer);
  }
  if (c.side) return withCourt(between(offer.min_level));
  const grow = growStep(`grow:${offer.min_level}`, __t('Reach level {0}', [offer.min_level]), __t('The story goes on at level {0}. Win fights, or help somebody with an errand.', [offer.min_level]));
  const errand = DETOURS.map((id) => st.quests.find((q) => q.id === id && q.status !== 'claimed' && (q.status || q.min_level <= c.level))).find(Boolean);
  if (errand) {
    const t = giverTarget(errand);
    const tip = STORY[errand.id];
    if (t) grow.alts = [...(grow.alts ?? []), { label: errand.status === 'active' ? __t('📜 Errand: {0}', [tip.learn]) : __t('❗ Errand: {0}', [tip.learn]), run: () => (errand.status === 'active' ? openTab('quests')() : goTo(t)) }];
  }
  return grow;
}
const ORDER = Object.keys(STORY);
const order = (id: string) => { const i = ORDER.indexOf(id); return i < 0 ? 999 : i; };

/** The step worth showing on the result of a fight: not "fight the same thing again", which has its own button. */
export function stepAfterFight(): Step | null {
  const s = nextStep();
  if (s && trail.to) return s;
  if (!s || (!s.target && !s.act)) return null;
  return s.target && atTarget(s.target) && !s.target.talk && (!s.act || s.act.fight) ? null : s;
}

/** Points a new hero has not spent yet: easy to miss, and the difference between a hard fight and an easy one. `step`: the step that already speaks of its own. */
export function unspent(step = ''): StepAct[] {
  const me = game.me;
  if (!me) return [];
  const c = me.character, list: StepAct[] = [];
  if (c.stat_points > 0) list.push({ label: __t('⬆ Attribute points: {0}', [c.stat_points]), run: () => { game.heroView = 'stats'; game.wantTab = 'hero'; } });
  if (c.class && me.perk_points > 0 && step !== 'tree') list.push({ label: __t('✦ Skill tree points: {0}', [me.perk_points]), run: () => { game.perksView = 'perks'; game.wantTab = 'perks'; } });
  return list;
}
