// v0.27.1: the sky. One world clock (Kyiv time), a 28-day year of four seasons, weather that turns every few
// hours, and the hearth-light: cities keep the dark at bay, and beyond their barriers the gloom takes HP.
// The server works all of it out from the time (nothing ticks there); get_my_state() carries `clime`, the sky
// over the hero. Names and descriptions live here; the numbers come from the server.
import { act, game, serverNow } from './game.svelte';
import { supabase } from './supabase';
import { __t } from './i18n/index.svelte';
import { shapeIn } from './shapes';

export type SeasonId = 'winter' | 'spring' | 'summer' | 'autumn';
export type FxKey = 'travel' | 'gloom' | 'ambush' | 'hunt' | 'xp' | 'y_herbs' | 'y_forest' | 'y_mine' | 'y_water' | 'y_food';
export type Fx = Partial<Record<FxKey, number>>;

/** The sky over the hero, from get_my_state(). */
export interface Clime {
  on: boolean;
  tz?: string;
  season?: SeasonId;
  /** 1-7 */
  season_day?: number;
  season_ends?: string;
  night?: boolean;
  /** the next dusk or dawn */
  until?: string;
  /** tonight's dusk and dawn, "HH:MM" world time */
  dusk?: string;
  dawn?: string;
  night_hours?: number;
  weather?: string;
  weather_until?: string | null;
  /** season x weather where the hero is */
  fx?: Fx;
  region?: string;
  /** lands beyond the nearest barrier where the hero stands (0 by a hearth) */
  gloom?: number;
  /** the same for the land as a whole */
  land_gloom?: number;
  /** a city, a village or a guild settlement */
  safe?: boolean;
  /** night dangers count here */
  wild?: boolean;
  underground?: boolean;
  /** v0.38.6: only on the Sunless Coast, where it is always night: the lamp of the land. No `until` = it is out. */
  lamp?: { until?: string; by?: string } | null;
  hearth?: string | null;
  hearth_name?: string | null;
  camp?: boolean;
  /** v0.32.2: the hero sits at their own burning camp */
  pitched?: boolean;
  /** v0.32.2: the hero's camp, wherever it is */
  my_camp?: MyCamp | null;
  /** v0.32.3: someone else's camp the hero sits at */
  sit_camp?: { id: number; owner: string; lit_until: string; lit: boolean } | null;
  /** v0.32.6: the gear of the camp the hero is at (kind -> tier), and the hero's camp gear (packed or in the bag) */
  camp_gear?: Record<string, number> | null;
  camp_kit?: CampKitItem[];
  /** v0.27.7: the fire also heals (Auto-Battle, the road); at a gathering site it only halves the damage */
  fire_heals?: boolean;
  /** v0.27.7: a ward from a shield skill: the gloom takes nothing until then */
  ward_until?: string | null;
  /** natural healing, share of the usual */
  regen?: number;
  /** share of max HP the gloom takes every 5 s */
  tick?: number;
  /** monsters hunt the hero right now */
  aggro?: boolean;
  /** XP multiplier for a fight won here now, from the night alone */
  xp?: number;
}

export const sky = (): Clime | null => {
  const c = game.me?.clime;
  return c && c.on ? c : null;
};

export const SEASONS: { id: SeasonId; icon: string; name: () => string; blurb: () => string }[] = [
  { id: 'winter', icon: '❄', name: () => __t('Winter'), blurb: () => __t('The Long Night. Dusk comes early and the cold bites deeper beyond the hearths; folk go below ground and the mines give more.') },
  { id: 'spring', icon: '🌱', name: () => __t('Spring'), blurb: () => __t('The Thaw. Rain is common, and herbs and timber grow thick.') },
  { id: 'summer', icon: '☀', name: () => __t('Summer'), blurb: () => __t('The High Sun. Short nights, dry roads and full nets.') },
  { id: 'autumn', icon: '🍂', name: () => __t('Autumn'), blurb: () => __t('The Harvest. Fog on the fields, full larders, and beasts fat enough to be worth the hunt.') },
];
export const seasonOf = (id: string | undefined) => SEASONS.find((s) => s.id === id) ?? SEASONS[0];

export const WEATHER: Record<string, { icon: string; name: () => string; blurb: () => string }> = {
  clear: { icon: '🌤', name: () => __t('Fair weather'), blurb: () => __t('Nothing out of the ordinary.') },
  bright: { icon: '✨', name: () => __t('Bright skies'), blurb: () => __t('A clear sky: sun by day, moon and stars by night. The dark has less to hide in, and everything grows.') },
  wind: { icon: '🍃', name: () => __t('Fair wind'), blurb: () => __t('A steady wind at your back. Roads and sea lanes are quicker.') },
  rain: { icon: '🌧', name: () => __t('Rain'), blurb: () => __t('Steady rain. Good for herbs, trees, fish and the larder; the roads turn a little soft.') },
  fog: { icon: '🌫', name: () => __t('Fog'), blurb: () => __t('You cannot see ten paces. Things that hunt come much closer before you know it.') },
  storm: { icon: '⛈', name: () => __t('Thunderstorm'), blurb: () => __t('Wind, thunder and driving rain. Slow roads and a deeper dark, but the beasts take shelter, and what you do fight teaches you more.') },
  snow: { icon: '🌨', name: () => __t('Snow'), blurb: () => __t('Snow lies on the ground. Slow going and bitter cold, but tracks are easy to follow.') },
  blizzard: { icon: '❄', name: () => __t('Blizzard'), blurb: () => __t('A white wall of wind. Very slow roads and a murderous cold; almost nothing stirs out in it.') },
  heat: { icon: '🔥', name: () => __t('Heatwave'), blurb: () => __t('The air shimmers. Tiring to walk in and hard on green things, but the nights stay light.') },
  sandstorm: { icon: '🏜', name: () => __t('Sandstorm'), blurb: () => __t('The desert is in the air. Slow roads, a dim sun, and raiders who know how to use it.') },
  ashfall: { icon: '🌋', name: () => __t('Ashfall'), blurb: () => __t('Grey ash drifts down and darkens the day. The shaken ground shows fresh ore.') },
};
export const weatherOf = (id: string | undefined) => WEATHER[id ?? 'clear'] ?? WEATHER.clear;

const FX_LABEL: Record<FxKey, { label: () => string; good: 'up' | 'down' }> = {
  travel: { label: () => __t('travel time'), good: 'down' },
  gloom: { label: () => __t('damage of the dark'), good: 'down' },
  ambush: { label: () => __t('ambushes'), good: 'down' },
  hunt: { label: () => __t('time to find a monster'), good: 'down' },
  xp: { label: () => __t('XP from fights'), good: 'up' },
  y_herbs: { label: () => __t('herbs gathered'), good: 'up' },
  y_forest: { label: () => __t('wood gathered'), good: 'up' },
  y_mine: { label: () => __t('ore mined'), good: 'up' },
  y_water: { label: () => __t('fish caught'), good: 'up' },
  y_food: { label: () => __t('food found while gathering'), good: 'up' },
};
export const FX_ORDER: FxKey[] = ['xp', 'y_herbs', 'y_forest', 'y_mine', 'y_water', 'y_food', 'travel', 'hunt', 'ambush', 'gloom'];

export interface FxLine { text: string; good: boolean }
/** "+25% herbs gathered", "−10% travel time"... for every effect that is not x1. */
export function fxLines(fx: Fx | undefined | null): FxLine[] {
  const out: FxLine[] = [];
  for (const k of FX_ORDER) {
    const v = Number(fx?.[k] ?? 1);
    if (!Number.isFinite(v) || Math.abs(v - 1) < 0.005) continue;
    const pct = Math.round(Math.abs(v - 1) * 100);
    out.push({ text: `${v > 1 ? '+' : '−'}${pct}% ${FX_LABEL[k].label()}`, good: (v > 1) === (FX_LABEL[k].good === 'up') });
  }
  return out;
}

/** World time "HH:MM" (Kyiv), from the server clock. */
export function worldClock(now = serverNow()): string {
  try {
    return new Intl.DateTimeFormat('en-GB', { timeZone: sky()?.tz ?? 'Europe/Kiev', hour: '2-digit', minute: '2-digit', hour12: false }).format(new Date(now));
  } catch {
    return new Date(now).toISOString().slice(11, 16);
  }
}

/** HP per 5 s the gloom takes where the hero stands (0 when none). */
export function gloomBite(maxHp: number): number {
  const c = sky();
  if (wardLeft() > 0) return 0;
  return c && (c.tick ?? 0) > 0 ? Math.max(1, Math.round((c.tick ?? 0) * maxHp)) : 0;
}

/** Seconds the hero's ward against the gloom still lasts (0 when none). */
export function wardLeft(now = serverNow()): number {
  const w = sky()?.ward_until;
  return w ? Math.max(0, Math.ceil((Date.parse(w) - now) / 1000)) : 0;
}

/** Where the hero stands, in words. */
export function gloomWords(c: Clime): string {
  const h = c.hearth_name ?? '';
  if (c.underground) return __t('Underground: no day, no night and no weather down here.');
  if (c.safe) return __t('By a hearth. The dark does not come here.');
  const where = __t('Gloom {0}, nearest Great Hearth: {1}.', [c.land_gloom ?? 0, h]);
  if (c.lamp) return where + ' ' + (c.night ? __t('There is no dawn here: the dark takes HP until somebody lights the lamp of this land.') : __t('The lamp of this land burns, and while it does the dark takes nothing.'));
  return where + ' ' + (c.night ? __t('Until dawn the dark takes HP out here.') : __t('By day the dark takes nothing.'));
}

// --- the almanac (guide) and the weather over the map -------------------------------------------------------

export interface Almanac {
  tune: Record<string, number>;
  seasons: { id: SeasonId; fx: Fx }[];
  weather: { id: string; fx: Fx; weight: number; season_w: Record<string, number>; terrain_w: Record<string, number> }[];
  today: number;
  days: { d: number; season: SeasonId; hours: number }[];
}
export interface SkyMap { at: string; night: boolean; season: SeasonId; weather: Record<string, string>; /** How each weather of this season stretches a road into the land it hangs over; missing while there is no weather. */ roads?: Record<string, number> | null; /** v0.38.6: the lamps that burn on the Sunless Coast, land -> until */ lamps?: Record<string, string>; /** v0.38.8: where the wind blows to now and in the next four turns (0 to 7), and when this one ends */ winds?: number[]; wind_until?: string }

export const climeData = $state<{ open: boolean; almanac: Almanac | null; map: SkyMap | null; mapAt: number }>({
  open: false, almanac: null, map: null, mapAt: 0,
});

export async function loadAlmanac() {
  if (climeData.almanac) return;
  const { data, error } = await supabase.rpc('clime_almanac');
  if (!error && data) climeData.almanac = data as Almanac;
}

/** The weather over every land, asked at most every ten minutes. */
export async function loadSkyMap(force = false) {
  if (!sky()) return;
  if (!force && climeData.map && Date.now() - climeData.mapAt < 10 * 60_000) return;
  climeData.mapAt = Date.now();
  const { data, error } = await supabase.rpc('clime_map');
  if (!error && data) climeData.map = data as SkyMap;
}
export const weatherIn = (region: string | null | undefined): string => (region && climeData.map?.weather?.[region]) || 'clear';
/** What the season and the weather make of a road into this land (1 = as long as it is). Until the weather map is read, the sky over the hero has to do. */
export const roadSky = (region: string): number => (climeData.map ? climeData.map.roads?.[weatherIn(region)] : sky()?.fx?.travel) ?? 1;

/** v0.38.6: when the lamp of a land goes out, or null when it is dark there now. */
export const lampOf = (region: string | null | undefined, now = serverNow()): string | null => {
  const c = sky();
  const until = (region && c?.region === region && c.lamp ? c.lamp.until : region ? climeData.map?.lamps?.[region] : null) ?? null;
  return until && Date.parse(until) > now ? until : null;
};
/** Seconds of light in one log, and the most hours of light a lamp can hold (server: lamp_secs, lamp_hours). */
export const LAMP_LOG_SECS = 360, LAMP_MAX_H = 12;
export async function lampFeed(logs: number) {
  const done = await act('lamp_feed', { p_logs: logs });
  if (done) void loadSkyMap(true);
}

/** "20:00 to 06:00" from night hours (night is centred on 01:00). */
export function nightSpan(hours: number): string {
  const half = hours * 30;
  const f = (m: number) => {
    const x = ((Math.round(m) % 1440) + 1440) % 1440;
    return `${String(Math.floor(x / 60)).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}`;
  };
  return `${f(25 * 60 - half)} – ${f(60 + half)}`;
}

// ---------------------------------------------------------------------------
// v0.32.2: pitched camps. A camp in the wild burns logs from the Resource Bag; while its owner stays in that
// place the night takes a quarter instead of half and healing runs at 75% at least.
// ---------------------------------------------------------------------------
export interface MyCamp {
  id: number; zone: string; zone_name: string; region: string; lit_until: string; lit: boolean; made_at: string;
  here: boolean; open_to: 'all' | 'friends' | 'me'; gear: Record<string, unknown>;
  /** v0.32.3: heroes sitting at it now */
  guests?: number;
}
/** v0.32.3: a camp in the hero's place. */
export interface CampHere { id: number; owner: string; mine: boolean; lit_until: string; lit: boolean; open_to: MyCamp['open_to']; may_sit: boolean; sitting: boolean; guests: number }
export const camps = $state({ here: [] as CampHere[] });
export async function loadCampsHere() {
  const { data } = await supabase.rpc('camps_here');
  camps.here = (data as CampHere[]) ?? [];
}
/** Logs it takes to make camp, minutes one log burns, most hours of fire (same as the server's dials). */
export const CAMP_WOOD = 10, CAMP_LOG_MIN = 12, CAMP_MAX_H = 12;
/** v0.38.5: minutes one log burns with this Camp kit: a Grill makes them last, a Bread Oven eats them. */
export const logMinutes = (kit: CampKitItem[]): number => CAMP_LOG_MIN * (1 + kit.filter((x) => x.packed).reduce((a, x) => a + Number(shapeIn(x.item_id)?.mods.c_fire ?? 0), 0));
/** Logs of any wood in the Resource Bag. */
export const logsHeld = () => Object.entries(game.me?.resources ?? {})
  .filter(([id, n]) => n > 0 && game.resources[id]?.kind === 'wood').reduce((a, [, n]) => a + n, 0);
export const campMake = () => act('camp_make', {});
export const campFeed = (n: number) => act('camp_feed', { p_logs: n });
export const campStrike = () => act('camp_strike', {});
export const OPEN_TO: Record<MyCamp['open_to'], () => string> = {
  all: () => __t('Everyone'), friends: () => __t('Party, guild and friends'), me: () => __t('Only me'),
};
export async function campSit(id: number) { await act('camp_sit', { p_camp: id }); await loadCampsHere(); }
export async function campLeave() { await act('camp_leave', {}); await loadCampsHere(); }
/** v0.32.6: camp gear in the Camp kit. */
export interface CampKitItem { id: number; item_id: string; name: string; kind: string; tier: number; packed: boolean }
export const campPack = (id: number) => act('camp_pack', { p_inventory_id: id });
export const campUnpack = (id: number) => act('camp_unpack', { p_inventory_id: id });
export async function campOpen(o: MyCamp['open_to']) { await act('camp_open', { p_open: o }); await loadCampsHere(); }

// ---------------------------------------------------------------------------
// v0.33.9: the Camp tab of the Cooking & camp window (camp_info in 0247).
// ---------------------------------------------------------------------------
export interface CampRecipe { id: string; name: string; prof: string; prof_level: number; gold: number; inputs: Record<string, number>; my_level: number; held: Record<string, number> }
export interface CampRung { kind: string; have: number; next: number; shop: number | null; recipe: CampRecipe | null }
export interface CampInfo {
  camp: MyCamp | null; wild: boolean; pitched: boolean; gear_here: Record<string, number> | null; kit: CampKitItem[];
  logs: number; food_auto: boolean; in_city: boolean; ladder: CampRung[];
}
export const campTab = $state({ info: null as CampInfo | null });
export async function loadCampInfo() {
  const { data } = await supabase.rpc('camp_info');
  campTab.info = (data as CampInfo) ?? null;
}
export async function setFoodAuto(on: boolean) {
  await act('food_set_auto', { p_on: on });
  await loadCampInfo();
}
