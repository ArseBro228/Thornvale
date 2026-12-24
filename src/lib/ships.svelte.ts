// v0.37.2: ships of the heroes: the licence, the ships a hero owns or is on, the sea around them, and the chart they plan a voyage on.
// Everything about them comes in one answer, ship_state(); the parts a ship can be made of (ship_catalog) and the waters are asked for once.
import { supabase } from './supabase';
import { overSea } from './beat';
import { act, game, refresh, serverNow, toast } from './game.svelte';
import { confirm } from './ask.svelte';
import { keptQuery } from './contentcache';
import { onPulse } from './pulse';
import { __t, fmtDur, trObj } from './i18n/index.svelte';
import { findWay, shipSpec, stepSecs, voyage, waterAt, type GunKind, type GunNature, type Parts, type Sailing, type ShipBuild, type ShipHull, type ShipNature, type ShipSpec, type Tune, type Voyage, type Water } from './ships';

export type ShipPlace = 'building' | 'docked' | 'anchored' | 'sailing' | 'coming' | 'battle';
/** The guns of a ship: how many, how hard they hit together, how well at each distance. */
export interface Guns { kind: string; metal: string; n: number; blow: number; far: number[]; fx: Record<string, number> }
export interface Ship {
  id: number; name: string; mine: boolean; owner: string; hull: string; build: string; parts: Parts; state: ShipPlace;
  city: string | null; water: number | null; to_water: number | null; from: [number, number] | null; started_at: string | null; arrives_at: string | null;
  /** when the shipwrights or the pilot are done */ ready_at: string | null; route: number[]; dock_at: string | null; hungry: boolean;
  hp: number; spec: ShipSpec; sailors: number; rations: number; /** free room in the hold */ room: number; open_to: 'none' | 'friends' | 'all'; /** v0.38.8: the guild that built it (a galleon), and whether the hero may take the helm now */ guild?: { name: string; tag: string } | null; helm?: boolean; guns: Guns | null; /** what the mates do when they are attacked and nobody is awake */ mood: 'run' | 'fight'; /** the hero can board and load it from here */ reach: boolean; /** v0.40.5: somebody aboard was in the game within the last day, so no pilot takes it away */ held?: boolean; /** the hull no longer sails: where fishermen would tow it, and what part of the cargo that costs */ tow?: { city: string; part: number };
  aboard: { id: string; name: string; level: number; class: string | null }[];
  /** materials the shipyard still waits for, and what the hero has of them (bag and house) */ need?: Record<string, number>; have?: Record<string, number>;
  goods?: Record<string, number>; repair?: { gold: number; mats: Record<string, number> } | null; sailor_price?: number; fetch?: { gold: number; secs: number };
}
export type Sight = 'storm' | 'calm' | 'shoal' | 'wreck' | 'sail' | 'beast' | 'maw';
/** v0.38.8: the Leviathan. It comes up every six hours for two, always in the same water, and has one body for all ships. */
export interface Leviathan { water: number; up: boolean; killed_at: string | null; /** when it dives */ until: string | null; /** when it comes up again */ next: string; hp: number; hp_max: number; ships: { id: number; name: string; hurt: number; fights: boolean }[] }
export interface Seen { k: Sight; until: string; /** who it is: a sail or a beast */ foe?: string; lv?: number; name?: string; /** how strong this ship is against it (1 = equal) */ worth?: number | null }
export interface ShipState {
  licence: boolean; port: string | null; at: 'shipyard' | 'harbour' | null; /** the land on whose beach the hero stands */ landing: string | null;
  sail: { xp: number; level: number; miles: number; storms: number; wrecks: number; fights: number; wins: number; seen: number[] };
  ships: Ship[]; aboard: number | null; /** somebody else's ship the hero is on */ on: Ship | null; here: Ship[]; /** v0.38.8: the galleon of the hero's guild, when somebody else has the helm */ galleon?: Ship | null; leviathan?: Leviathan | null;
  wind: number; wind_until: string; wind_next: number; night: boolean;
  eyes: number[]; sights: Record<string, Seen>;
  /** a boat that would come for the hero; `far`: the passage home from Whalefall, the Sunless Coast or Worldsend */ stranded: { city: string; gold: number; secs?: number; far?: boolean } | null; writs: Record<string, number> | null;
}
export interface SeaFoe { id: string; sort: 'corsair' | 'beast'; name: string; blurb: string; lo: number; hi: number; kinds: number[] }
export interface ShipCatalog { hulls: ShipHull[]; builds: ShipBuild[]; natures: ShipNature[]; guns: GunKind[]; gun_natures: GunNature[]; foes: SeaFoe[]; ports: { city: string; region: string }[]; tune: Tune }

let raw = $state.raw<ShipState | null>(null);
let cat = $state.raw<ShipCatalog | null>(null);
let sea = $state.raw<Map<number, Water> | null>(null);
/** The places the last answer was asked for, so that it is asked again when the hero moves. */
let askedAt = '';

export const ships = {
  get state(): ShipState | null { return raw; },
  get catalog(): ShipCatalog | null { return cat; },
  get waters(): Map<number, Water> | null { return sea; },
};
/** What the player looks at on the sea chart. `ship`: a ship in the harbour whose voyage is being planned. */
export const chart = $state<{ ship: number | null; pick: number | null; dock: string | null; /** counts up when the map should go to the ship */ show: number }>({ ship: null, pick: null, dock: null, show: 0 });

const natures = $derived.by(() => new Map((cat?.natures ?? []).map((n) => [n.id, n])));

let going: Promise<void> | null = null;
export function loadShips(): Promise<void> {
  going ??= (async () => {
    askedAt = whereKey();
    const { data, error } = await supabase.rpc('ship_state');
    if (!error) raw = (data ?? null) as ShipState | null;
    if (raw?.aboard || raw?.ships.length) void loadCatalog();
  })().finally(() => (going = null));
  return going;
}
export async function loadCatalog() {
  if (cat) return;
  const { data } = await supabase.rpc('ship_catalog');
  if (data) cat = data as ShipCatalog;
}
export async function loadWaters() {
  if (sea) return;
  const rows = await keptQuery<Water>('sea_waters', 'sea_waters', () => supabase.from('sea_waters').select('*').order('id'));
  if (rows?.length) sea = new Map(rows.map((w) => [w.id, w]));
}
export function resetShips() {
  raw = null; cat = null; askedAt = '';
  Object.assign(chart, { ship: null, pick: null, dock: null });
}

/** The number of the water a place is, or null on land. */
export const waterOf = (zone: string | null | undefined): number | null => (zone?.startsWith('sea_') ? Number(zone.slice(4)) : null);
export const waterName = (id: number | null | undefined) => (id == null ? '' : (game.zones.find((z) => z.id === `sea_${id}`)?.name ?? ''));
const whereKey = () => { const c = game.me?.character; return c ? `${c.id}|${c.location}|${c.action === 'sail' ? c.action_zone : ''}|${c.city_spot?.endsWith('_harbour') || c.city_spot?.endsWith('_shipyard') ? c.city_spot : ''}` : ''; };

/** The hero is at sea, on the way or at anchor. */
export const atSea = () => { const c = game.me?.character; return !!c && (c.action === 'sail' || waterOf(c.location) != null); };
/** The ship the hero is on. */
export const myShip = (): Ship | null => (raw?.aboard == null ? null : (raw.ships.find((s) => s.id === raw!.aboard) ?? raw.on));
/** The ship whose voyage the chart shows: the one the hero is on, else the one that is planned in the harbour. */
export const chartShip = (): Ship | null => myShip() ?? (chart.ship == null ? null : (raw?.ships.find((s) => s.id === chart.ship) ?? null));

/**
 * Asks for the ships again when the hero comes to a place where they matter: a port, a landing by the sea, the water itself. Called by the map whenever the hero moves.
 * Heroes who have nothing to do with ships are asked about once.
 */
export function watchShips() {
  const c = game.me?.character;
  if (!c) return;
  const key = whereKey();
  if (key === askedAt) return;
  const z = game.zones.find((x) => x.id === c.location), r = game.regions.find((x) => x.id === z?.region);
  if (raw && !atSea() && !raw.aboard && !z?.city && !overSea(r?.continent) && !(raw.ships.length && r?.entry === z?.id)) return;
  void loadShips();
}
/** News about the ship somebody else commands (it set sail, it came into port), or materials a friend brought. */
export function startShips(): () => void {
  // (In a battle the news are about the battle: seabattle.svelte.ts asks for that.)
  return onPulse('ship', () => { if (game.me && raw && myShip()?.state !== 'battle') void Promise.all([refresh(), loadShips()]); });
}

/** An action, then a fresh look at the ships. */
async function run<T>(fn: string, args?: Record<string, unknown>): Promise<T | null> {
  const r = await act<T>(fn, args);
  await loadShips();
  return r;
}
export const buyLicence = () => run('ship_licence_buy');
export const beginShip = (name: string, hull: string, build: string, parts: Parts) => run<number>('ship_begin', { p_name: name, p_hull: hull, p_build: build, p_parts: parts });
/** Brings everything the hero has of what is missing. */
export const giveShip = (s: Ship) => run<{ given: number; done: boolean }>('ship_give', { p_ship: s.id, p_goods: s.need ?? {} });
export const refitShip = (id: number, part: string, res: string) => run('ship_refit', { p_ship: id, p_part: part, p_res: res });
export const repairShip = (id: number) => run('ship_repair', { p_ship: id });
export const renameShip = (id: number, name: string) => run('ship_rename', { p_ship: id, p_name: name });
export const openShip = (id: number, to: Ship['open_to']) => run('ship_open', { p_ship: id, p_open: to });
export const breakShip = (id: number) => run('ship_break', { p_ship: id });
export const armShip = (id: number, kind: string, metal: string) => run('ship_arm', { p_ship: id, p_kind: kind, p_metal: metal });
export const setMood = (id: number, mood: Ship['mood']) => run('ship_mood', { p_ship: id, p_mood: mood });
export const hireSailors = (id: number, n: number) => run('ship_hire', { p_ship: id, p_n: n });
export const buyRations = (id: number, n: number) => run('ship_stock', { p_ship: id, p_n: n });
export const loadHold = (id: number, goods: Record<string, number>) => run<{ moved: number }>('ship_load', { p_ship: id, p_goods: goods });
export const unloadHold = (id: number, goods: Record<string, number>) => run<{ moved: number }>('ship_unload', { p_ship: id, p_goods: goods });
export const fetchShip = (id: number) => run('ship_fetch', { p_ship: id });
export const boardShip = (id: number) => run('ship_board', { p_ship: id });
export const goAshore = (region: string | null = null) => run('ship_ashore', { p_region: region });
export const haltShip = (id: number) => run('ship_halt', { p_ship: id });
export const dockShip = (id: number, city: string) => run('ship_dock', { p_ship: id, p_city: city });
/** v0.38.8, the galleon of a guild: an officer takes the helm; any member carries the cargo into the store of the guild. */
export const takeHelm = (id: number) => run('ship_helm', { p_ship: id });
export const storeHold = (id: number) => run<{ moved: number }>('ship_store', { p_ship: id });
/** Asks, then sends for the boat that takes the hero to a port. */
export async function callRescue() {
  const w = raw?.stranded;
  if (!w) return;
  const p = [game.zones.find((z) => z.id === w.city)?.name ?? '', fmtDur(w.secs ?? 2700), w.gold.toLocaleString()];
  if (await confirm(w.far ? __t('A pilot takes you home to {0}. It takes {1} and costs {2} gold.', p) : __t('A fishing boat takes you to {0}. It takes {1} and costs {2} gold.', p))) await run('sea_rescue');
}
/** v0.40.5: the hull no longer sails: fishermen tow the ship from where it lies. */
export const towShip = (id: number) => run<{ city: string; gone: number }>('ship_tow', { p_ship: id });
export async function sailShip(id: number, route: number[], dock: string | null) {
  const r = await run<string>('ship_sail', { p_ship: id, p_route: route, p_dock: dock });
  if (r) Object.assign(chart, { ship: null, pick: null, dock: null });
  return r;
}
export async function salvageWreck() {
  const r = await run<{ gold: number; res: Record<string, number> }>('ship_salvage');
  if (r) toast(__t('From the wreck: {0} gold{1}.', [r.gold.toLocaleString(), Object.entries(r.res).map(([id, n]) => `, ${n} × ${game.resources[id]?.name ?? id}`).join('')]));
  return r;
}

// ---- the chart ----
/** Where the wind blows to, for "The wind blows to the ...". */
/** Where the wind blows to: 0 east, 1 south-east … 7 north-east. (Single lowercase words reach the translators only through __t.) */
export const windTo = (w: number): string => [__t('east'), __t('south-east'), __t('south'), __t('south-west'), __t('west'), __t('north-west'), __t('north'), __t('north-east')][w];
export const SEA_KIND: string[] = trObj(['', 'Home waters', 'The outer ocean', 'The dark water', 'The edge of the world']);
export const SIGHT: Record<Sight, { icon: string; name: string; what: string }> = trObj({
  storm: { icon: '⛈', name: 'A storm', what: 'It will cost the ship some of its hull. Sailing grows half as much again in it.' },
  calm: { icon: '〰', name: 'No wind', what: 'Flat water. Sailing into it takes a third longer.' },
  shoal: { icon: '🐟', name: 'Gulls over a shoal', what: 'Drop anchor and fish: twice as many lucky catches.' },
  wreck: { icon: '⚓', name: 'A mast above the water', what: 'A wreck. Drop anchor and search it: some gold and materials, once for every hero.' },
  sail: { icon: '🏴', name: 'A strange sail', what: 'Corsairs. In home waters they only watch you, further out they attack.' },
  beast: { icon: '🐙', name: 'Something big under the water', what: 'A sea beast. In dark water it attacks what sails over it.' },
  maw: { icon: '🌀', name: 'The Maw is open', what: 'The Leviathan. It waits until somebody attacks it, and it has the same body for all the ships that come.' },
});

/** The point of the map (in miles) where the ship lies or moves right now. */
export function shipAt(s: Ship | null, now = serverNow()): { x: number; y: number } | null {
  if (!s) return null;
  const w = s.to_water ?? s.water, q = w != null ? sea?.get(w) : undefined;
  if (s.state === 'sailing' && s.from && q && s.started_at && s.arrives_at) {
    const a = new Date(s.started_at).getTime(), b = new Date(s.arrives_at).getTime(), t = Math.max(0, Math.min(1, (now - a) / Math.max(1, b - a)));
    return { x: s.from[0] + (q.x - s.from[0]) * t, y: s.from[1] + (q.y - s.from[1]) * t };
  }
  if (q) return q;
  const r = game.regions.find((x) => x.id === portRegion(s.city));
  return r ? { x: r.x, y: r.y } : null;
}
export const portRegion = (city: string | null | undefined): string | null => (city ? (game.zones.find((z) => z.id === city)?.region ?? null) : null);
/** The ports that can be entered from a water. */
export const portsAt = (w: Water | null | undefined): string[] => (!w || !cat ? [] : cat.ports.filter((p) => w.shore.includes(p.region)).map((p) => p.city));

/** What the sums of a voyage need to know about the ship and the weather. */
export function sailing(s: Ship): Sailing | null {
  if (!raw || !cat) return null;
  const calm = new Set(Object.entries(raw.sights).filter(([, v]) => v.k === 'calm').map(([id]) => Number(id)));
  return { spec: s.spec, sailors: s.sailors, level: s.mine ? raw.sail.level : 0, night: raw.night, wind: raw.wind, tune: cat.tune, calm };
}
/** Whoever is seen there comes after a ship that sails into that water: corsairs from the outer ocean on (but not after a much stronger ship), beasts from the dark water on. */
export const willAttack = (id: number, v: Seen | undefined): boolean => {
  const kind = sea?.get(id)?.kind ?? 1;
  return v?.k === 'sail' ? kind >= 2 && (v.worth ?? 0) < (cat?.tune.ship_shy ?? 1.4) : v?.k === 'beast' && kind >= 3;
};
const storms = () => new Set(Object.entries(raw?.sights ?? {}).filter(([id, v]) => v.k === 'storm' || willAttack(Number(id), v)).map(([id]) => Number(id)));
/** The waters the ship can enter first. */
export function firstWaters(s: Ship): number[] {
  if (!sea) return [];
  if (s.water != null) return sea.get(s.water)?.near ?? [];
  const r = portRegion(s.city);
  return r ? [...sea.values()].filter((w) => w.shore.includes(r)).map((w) => w.id) : [];
}
/** The quickest way to a water, or into a port. */
export function wayTo(s: Ship, to: { water: number } | { city: string }): Voyage | null {
  const q = sailing(s), at = shipAt(s);
  if (!q || !sea || !at || s.state === 'sailing' || s.state === 'battle') return null;
  const region = 'city' in to ? portRegion(to.city) : null, goal = 'water' in to ? to.water : null;
  const done = (w: Water) => (region ? w.shore.includes(region) : w.id === goal);
  // Already before that port: no way to sail, only the harbour to enter.
  if (region && s.water != null && done(sea.get(s.water)!)) return voyage(sea, at, [], q);
  return findWay(sea, at, firstWaters(s), done, q, storms());
}
export const stepTo = (s: Ship, id: number): number | null => { const q = sailing(s), at = shipAt(s), w = sea?.get(id); return q && at && w ? stepSecs(q, at, w) : null; };
export const waterUnder = (x: number, y: number) => (sea ? waterAt(sea.values(), x, y) : null);

/** What a ship of these parts would be. */
export function specOf(hull: string, build: string, parts: Partial<Parts>): ShipSpec | null {
  const h = cat?.hulls.find((x) => x.id === hull), b = cat?.builds.find((x) => x.id === build);
  return h && b ? shipSpec(h, b, parts, natures) : null;
}
