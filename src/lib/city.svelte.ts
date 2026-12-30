// Cities (Hearthmoor first): belt and apothecary, smith upgrades, quests, auction house, class trainers.
// Since v0.3.5 a city is a place on the travel map and you walk between its spots before using them.
// Kept apart from game.svelte.ts so it can grow without touching the core store.
import { store } from './store';
import { net } from './net';
import { supabase } from './supabase';
import { loadInto, trouble } from './loading.svelte';
import { contentRevs, keptQuery } from './contentcache';
import { act, game, refresh, toast, worldRows } from './game.svelte';
import { englishOf, i18n, trData, __t } from './i18n/index.svelte';
import { CLASSES, type InventoryEntry, type Mount, type ShopItem, type Station } from './types';
import { loadLarder } from './cooking.svelte';
import { matSearch } from './matsearch';
import { goldUp } from './settleview';
import { artUrl } from './art';
import { confirm } from './ask.svelte';

export interface Consumable {
  id: string;
  name: string;
  heal_pct: number;
  mana_pct: number;
  price: number;
  min_level: number;
  flavor: string | null;
  /** Which belt slot it goes on (v0.4.7): medicine or mana. */
  slot?: 'heal' | 'mana' | 'other';
  /** v0.7.0: pouch group. */
  category?: import('./types').ConsumableCategory;
  bomb_mult?: number;
  /** v0.7.5: only alchemists make it; the Apothecary doesn't sell it. */
  brewed_only?: boolean;
}

export type QuestNpc = 'captain' | 'mag' | 'wren' | 'board' | 'steward' | 'harbourmaster'
  // v0.22.15: townsfolk who give beginner errands (they stand at a building or out on the isle: quest_posts).
  | 'nell' | 'corwin' | 'hollin' | 'ebb' | 'tobin' | 'pell' | 'dunmar' | 'hedda' | 'ambrose' | 'marda' | 'orsolya'
  // v0338: the story from level 31 on.
  | 'surveyor';
export type TrainerNpc = 'warden' | 'arcanist' | 'ranger' | 'priest' | 'monk' | 'necromancer' | 'druid' | 'bard' | 'mimic' | 'artificer' | 'oathsworn' | 'twinsoul' | 'marshal' | 'hourkeeper' | 'augur' | 'deathless' | 'tidecaller' | 'unwritten';

export interface CitySpot {
  id: string;
  city: string;
  name: string;
  kind: 'gate' | 'quests' | 'apothecary' | 'smith' | 'auction' | 'trainer' | 'guild' | 'stable' | 'shop' | 'craft' | 'tavern' | 'junk' | 'master' | 'grocer' | 'kitchen' | 'court' | 'market' | 'embassy' | 'homes' | 'plots' | 'shipyard' | 'harbour' | 'bank';
  npc: QuestNpc | TrainerNpc | 'guildmaster' | ShopNpc | 'marda' | 'junk' | 'tilda' | 'brann' | 'ysolde' | 'orrin' | 'linnea' | 'herbalist' | 'petra' | 'jory' | 'bera' | 'ivo' | 'envoys' | 'ashcross' | null;
  /** v0.15.3: the crafting bench that stands here (null on places that craft nothing, and on older databases). */
  station?: Station | null;
  area: 'town' | 'class_hall' | 'market';
  x: number;
  y: number;
  blurb: string | null;
  sort: number;
}

export interface Initiation {
  id: string;
  npc: TrainerNpc;
  title: string;
  intro: string;
  kind: 'kill' | 'zone' | 'land' | 'do';
  target: string;
  need: number;
  reward_gold: number;
  reward_xp: number;
  reward_class: TrainerNpc;
  status: 'active' | 'ready' | null;
  progress: number;
}

export interface TownState {
  spot: string | null;
  walk_to: string | null;
  reset_stats_cost: number;
  reset_tree_cost: number;
  class_switch_cost: number;
  /** Stat points spent above the class base (what a stat reset gives back). */
  stats_spent: number;
  /** Passive points in the skill tree. */
  tree_spent: number;
  initiations: Initiation[];
}

export interface Quest {
  id: string;
  npc: QuestNpc;
  title: string;
  intro: string;
  min_level: number;
  kind: 'kill' | 'zone' | 'land' | 'do';
  target: string;
  need: number;
  repeatable: boolean;
  reward_gold: number;
  reward_xp: number;
  reward_item: string | null;
  reward_consumable: string | null;
  reward_qty: number;
  /** v0.21.5: the keepsake this quest gives (its name). */
  reward_relic?: string | null;
  status: 'active' | 'ready' | 'claimed' | null;
  progress: number;
  times_done: number;
  available_at: string | null;
  /** v0.40.9: a steward's quest in another land: handed in from the quest log, wherever the hero stands. */
  afar?: boolean;
}

export interface Listing {
  id: number;
  price: number;
  seller: string;
  status: 'open' | 'sold' | 'returned';
  buyer: string | null;
  created_at: string;
  expires_at: string;
  closed_at: string | null;
  expired: boolean;
  entry: InventoryEntry & { upgrade?: number };
  /** v0.20.2: who may buy it. */
  scope?: AhScope;
}

export interface CityState {
  belt: string | null;
  /** Mana potion on the belt's mana slot (v0.4.7). */
  belt_mana?: string | null;
  belt_per_fight: number;
  /** Name of the belt you wear, or null. */
  belt_item: string | null;
  pouch_max: number;
  pouch: Record<string, number>;
  shop: Consumable[];
  upgrade_max: number;
  upgrade_step: number;
  upgrades: Record<string, { upgrade: number; cost: number }>;
  quests: Quest[];
  quest_max_active: number;
  /** v0.22.15: story quests of the isle this hero has handed in. */
  story_done?: string[];
  auction_level: number;
  auction_max_listings: number;
  my_listings: Listing[];
  /** The King's Night that is on, or the next one (null: there are none). */
  king?: { starts_at: string; ends_at: string } | null;
}

export const NPCS: Record<QuestNpc, { name: string; role: string; blurb: string }> = {
  captain: { name: 'Captain Brannoc', role: 'The Watch', blurb: 'A scarred old soldier who keeps the gates and the peace, in that order.' },
  mag: { name: 'Old Mag', role: 'Herbalist', blurb: 'Knows every root in the valley and most of the gossip.' },
  wren: { name: 'Sister Wren', role: 'Chapel of the Drowned', blurb: 'Lays the restless dead to rest, one way or another.' },
  board: { name: 'Bounty board', role: 'Repeatable', blurb: 'Fresh bounties every 20 hours. Only ones near your level are posted.' },
  steward: { name: 'The Steward', role: 'Your crown', blurb: 'Keeps the war rolls of the realm and hands out the first tasks to new arrivals.' },
  surveyor: { name: 'Perpetua Thwaite', role: 'Surveyor of the Accord', blurb: 'Has measured thorns for eleven years, for every crown that pays and for two that do not.' },
  harbourmaster: { name: 'Osric Harrow', role: 'Harbourmaster', blurb: 'Has run the harbour of Hearthmoor for thirty years. Every ship off the isle sails on his word, and none comes back.' },
  nell: { name: 'Nell Gannet', role: 'Beachcomber', blurb: 'Walks the tideline at the Wreck of the Gull.' },
  corwin: { name: 'Corwin Salt', role: 'Old angler', blurb: 'Fishes from the Hearthmoor Isle Shore.' },
  hollin: { name: 'Ada Hollin', role: 'Farmer of Hollin Farm', blurb: 'Keeps the last three fields of Hollin Farm.' },
  ebb: { name: 'Ebb Cotter', role: 'The last quarryman', blurb: 'Sits by the mouth of the Gnawed Deep.' },
  tobin: { name: 'Tobin Ashgrove', role: 'Gatekeeper', blurb: 'Keeps the gate of Hearthmoor.' },
  pell: { name: 'Pell Rooke', role: 'Watch clerk', blurb: 'Keeps the bounty board.' },
  dunmar: { name: 'Dunmar', role: 'Smith', blurb: 'Works the forge of the Enhancement Center.' },
  hedda: { name: 'Marshal Hedda Strand', role: 'Warden trainer', blurb: 'Trains Wardens in the class hall.' },
  ambrose: { name: 'Cook Ambrose Tallow', role: 'Cook of the Watch', blurb: 'Runs the Kitchen.' },
  marda: { name: 'Marda Fenn', role: 'Landlady', blurb: 'Keeps the Thorn & Tankard.' },
  orsolya: { name: 'Orsolya', role: 'Auction master', blurb: 'Keeps the auction house.' },
};

export const TRAINERS: Record<TrainerNpc, { name: string; blurb: string }> = {
  warden: { name: 'Marshal Hedda Strand', blurb: 'Broad as a door and about as easy to move. She teaches you to stand where others run.' },
  arcanist: { name: 'Ember-reader Osk', blurb: 'Keeps a coal in his palm that never goes out. He says it is the same one he started with.' },
  ranger: { name: 'Fenna Longstride', blurb: 'Speaks little, sees everything, and never seems to have walked in through the door.' },
  priest: { name: 'Mother Aldis', blurb: 'Sister Wren\'s teacher, once. Her candles never gutter, even when the door blows open.' },
  monk: { name: 'Brother Tamsin', blurb: 'Sweeps the class hall yard barefoot every morning. Nobody has ever seen him hurry, or lose.' },
  necromancer: { name: 'Vesna Hollowmere', blurb: 'Keeps the coldest room in the class hall and a jar of teeth on the windowsill. Polite to the living; fond of the dead.' },
  druid: { name: 'Old Briar', blurb: 'Nobody remembers Briar arriving. One spring there was an oak in the yard, and then there was a Druid under it.' },
  bard: { name: 'Lark Fennimore', blurb: 'Has a song about every hero in the valley and is always looking for the next one. Plays the tavern most nights, badly on purpose.' },
  mimic: { name: 'Tamsin Twice', blurb: 'Brother Tamsin across the yard says there is only one Tamsin here. So does this one. The lessons are good either way.' },
  oathsworn: { name: 'Aldous Plainword', blurb: 'He sits on nothing, because there is one chair and it is for people who are tired. He says good morning as if he had thought it over.' },
  twinsoul: { name: 'Ilse and Otto', blurb: 'Otto until dark, Ilse after it. They share a house, a chair and a pair of boots, and leave each other notes about the crumbs.' },
  marshal: { name: 'Agatha Bellows', blurb: 'You hear her before you see her, and you see the geese before that. She has never raised her voice. She says it lives up there.' },
  hourkeeper: { name: 'Ottilie Late', blurb: 'She has forty clocks and no idea what time it is. She says that the clocks do not know either, they only have opinions.' },
  augur: { name: 'Madame Perhaps', blurb: 'She has already said good evening to you, some time last week. She is right about most things, and very calm about the others.' },
  deathless: { name: 'Old Tolliver', blurb: 'He digs. He does not ask for whom, and he does not look surprised when somebody asks him for a cup of tea afterwards.' },
  tidecaller: { name: 'Nan Saltmarrow', blurb: 'She lives in a boat that lies upside down, so that it cannot leave without her. There is always tea, and always a wet floor.' },
  unwritten: { name: 'Ann O\'Nym', blurb: 'She writes at a desk in the open air, in the rain, and the paper stays dry. She says that she only borrows the place. She does not say from whom.' },
  artificer: { name: 'Odile Brasswick', blurb: 'She waves before you are close enough to be waved at. Something behind her is hissing. She says it is meant to do that.' },
};

// v0.6.4 city redesign: four districts. v0.12.7: each one is its own area on the unified map.
// v0.16.1: the Hall of Masters is two districts, Class Masters and Profession Masters.
export type District = 'square' | 'market' | 'crafts' | 'hall' | 'masters' | 'homes' | 'port';
export const DISTRICTS: { id: District; name: string; icon: string; blurb: string }[] = [
  { id: 'square', name: 'Central Square', icon: '⛲', blurb: 'The gate, quests, the guild hall, the tavern and the townsfolk.' },
  { id: 'market', name: 'Shops', icon: '🏪', blurb: 'Every shop: gear, arrows, medicine, horses at the Stables, the auction house, the Bank and the Junk Dealer (the only one who buys your loot).' },
  { id: 'crafts', name: 'Workshops', icon: '⚒', blurb: 'Five workshops (Melee, Ranged, Arcane, Jewelry and General), the Herb Garden for alchemy, and the Enhancement Center for upgrades, enchanting and runes.' },
  { id: 'hall', name: 'Class Masters', icon: '🏛', blurb: 'The class wing of the Hall of Masters: a Master for every class. Initiation, subclass and specialization, resets, and lasting class training.' },
  { id: 'masters', name: 'Profession Masters', icon: '🎓', blurb: 'The craft wing of the Hall of Masters: a Master for each of the 12 gathering and crafting professions, selling lasting perks.' },
  // v0.36.5: every city of the world has it, the isle and guild cities do not.
  { id: 'homes', name: 'Homes', icon: '🏠', blurb: 'Home Street, where you can buy a house of your own (a chest and a bed), and Craftsmen\'s Row, where you build a workshop of your own: no fee for the work.' },
  // v0.37.2: only in the nine cities by the sea.
  { id: 'port', name: 'Port', icon: '⚓️', blurb: 'The Shipyard, where you buy the licence and build a ship of your own, and the Harbour, where ships take on sailors and food and set sail.' },
];
export const districtOf = (s: CitySpot): District =>
  s.kind === 'master' ? 'masters'
  : s.kind === 'homes' || s.kind === 'plots' ? 'homes'
  : s.kind === 'shipyard' || s.kind === 'harbour' ? 'port'
  : s.area === 'class_hall' ? 'hall'
  : s.area === 'market' || s.kind === 'auction' || s.kind === 'apothecary' || s.kind === 'junk' || s.kind === 'grocer' || s.kind === 'stable' ? 'market'
  : s.kind === 'smith' || s.kind === 'craft' || s.kind === 'kitchen' || s.id === 'hm_herbs' ? 'crafts'
  : 'square';

/** v0.34.0: the open view of the Enhancement Center (its picture stands in the head of the place). */
const savedEc = store.get('tv-ec-tab');
export const cityView = $state<{ ec: 'upgrade' | 'enchant' | 'runes' }>({ ec: savedEc === 'enchant' || savedEc === 'runes' ? savedEc : 'upgrade' });

/** Professions whose Master also writes charters. */
export const CHARTER_PROFS = ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'alchemy', 'gemcutting', 'enchanting', 'cooking', 'mining', 'woodcutting', 'herbalism', 'skinning', 'fishing'];

const SPOT_ART: Record<string, string> = {
  guild: 'scene-guild', stable: 'scene-stable', tavern: 'scene-tavern', junk: 'scene-junk-dealer', grocer: 'scene-grocer',
  market: 'scene-trade-post', embassy: 'scene-embassy', kitchen: 'scene-kitchen', court: 'scene-royal-court',
  trainer: 'scene-trainer', shop: 'scene-shop', auction: 'scene-auction', homes: 'scene-home', plots: 'scene-plots', shipyard: 'scene-harbour-departure', harbour: 'scene-harbour-departure', bank: 'scene-bank',
};
/** The painting of a building, or null when it has none of its own (then its district's is shown). */
export function spotArt(s: CitySpot): string | null {
  const npc = s.npc as string;
  const k = s.kind === 'craft' ? (s.station === 'alchemy' ? 'scene-alchemy' : 'scene-workshop')
    : s.kind === 'smith' ? (cityView.ec === 'enchant' ? 'scene-enchanting' : cityView.ec === 'runes' ? 'scene-runes' : 'scene-workshop')
    : s.kind === 'master' ? (['woodworking', 'alchemy'].includes(npc) ? 'scene-siege-engines' : CHARTER_PROFS.includes(npc) ? 'scene-charters' : 'scene-trainer')
    : SPOT_ART[s.kind];
  return k && artUrl(k) ? k : null;
}

/**
 * v0.31.3: what a building buys from you, if anything: 'items' (the Junk Dealer: items, materials, consumables),
 * 'goods' (a Market's trade post), 'heroes' (the auction house: you sell to other players). The coin mark
 * (SellTag) follows this wherever a building is listed.
 */
export type SellsWhat = 'items' | 'goods' | 'heroes';
export const sellsAt = (s: Pick<CitySpot, 'kind'>): SellsWhat | null =>
  s.kind === 'junk' ? 'items' : s.kind === 'market' ? 'goods' : s.kind === 'auction' ? 'heroes' : null;

/** Seconds to walk between two spots; same formula as the server's walk_seconds(). */
/** Mirrors city_walk(): horses (mul < 1) shorten walks down to 2 s. */
export function walkSeconds(a: CitySpot | undefined, b: CitySpot, mul = 1): number {
  const base = a ? Math.max(3, Math.round(Math.hypot(a.x - b.x, a.y - b.y))) : 3;
  return mul < 1 ? Math.max(2, Math.round(base * mul)) : base;
}

let rawSpots = $state.raw<CitySpot[]>([]);
export const city = $state({
  state: null as CityState | null,
  /** null on databases older than v0.3.5 (then the City tab works from anywhere, like before). */
  town: null as TownState | null,
  // v0.21.0: kept raw (see game.svelte.ts): hundreds of spots, only ever replaced as a whole.
  get spots(): CitySpot[] { return rawSpots; },
  set spots(v: CitySpot[]) { rawSpots = v; },
  mounts: [] as Mount[],
  /** v0.5.7 market stock (all stalls). */
  shop: [] as ShopItem[],
  listings: [] as Listing[],
  browsing: false,
});

/** The building the hero stands at. Their own state says it first: the town's answer comes a moment later, and with it alone the end of a walk opened the old building once more. */
export const standsAt = (): string | null => game.me?.character.city_spot ?? city.town?.spot ?? null;

/** Loads asked for right behind a hero's state, in the same request: what that state changes is in their answer already. */
let behind = 0;
export async function loadCity(behindState = false) {
  const mine = behindState && net.on && net.kindOf('get_city_state') === 'read' ? 1 : 0;
  behind += mine;
  try {
    await Promise.all([loadInto<CityState>('get_city_state', (st) => {
      // Consumable names and flavor come from the server in English: show them in the player's language.
      if (st?.shop) st.shop = st.shop.map((k) => ({ ...k, name: trData(k.name, 'Consumable'), flavor: trData(k.flavor) }));
      city.state = st;
    }), loadTown()]);
  } finally { behind -= mine; }
}

let spotsLoaded = false;
/** Fetch the city places again (a guild built a city or added a building since they were loaded). */
export function reloadSpots() {
  spotsLoaded = false;
  void contentRevs(true);
}
export async function loadTown() {
  // A city that has no places in our copy was built after we loaded them: fetch again.
  const loc = game.me?.character.location;
  if (spotsLoaded && loc && loc.startsWith('stl_') && !city.spots.some((s) => s.city === loc)) spotsLoaded = false;
  if (!spotsLoaded) {
    // v0.22.4: read page by page (there are more than 1,000 places now, and one answer holds at most 1,000: the
    // last ones were missing), and kept on the device while nothing changed. A reload asked for by reloadSpots()
    // (a guild just built something) asks the server for its change counts again first.
    const data = await worldRows<CitySpot>('city_spots');
    if (data) {
      // Place names and blurbs come from the server in English. v0338: the surveyor's tables have a kind of their own, because pages
      // from before her know no such giver; for everything here they are a place with quests.
      city.spots = ((data ?? []) as CitySpot[]).map((x) => ({ ...x, kind: (x.kind as string) === 'survey' ? 'quests' : x.kind, name: trData(x.name), blurb: trData(x.blurb) }));
      spotsLoaded = true;
    }
  }
  await loadInto<TownState>('get_town', (d) => { city.town = d; });
}

const call = <T>(fn: string, args: Record<string, unknown>, ok?: string) => act<T>(fn, args, true, { ok, also: [() => loadCity(true), 'get_city_state', 'get_town'] });

export const buyConsumable = (id: string, qty: number, name: string) =>
  call('buy_consumable', { p_id: id, p_qty: qty }, `Bought ${qty} × ${name}.`);
export const equipBelt = (id: string | null, slot: 'heal' | 'mana' = 'heal') => call('equip_belt', { p_id: id, p_slot: slot });
export const trainMount = (track: string, label: string) => call<number>('train_mount', { p_track: track }, `${label} trained.`);
export const buyMount = (id: string, name: string) => call<number>('buy_mount', { p_id: id }, `The ${name} is yours.`);

/** Horses for sale (v0.5.3); empty on older databases. */
// ---- v0.5.7 market stalls ----
export type ShopNpc = 'weaponsmith' | 'armorer' | 'fletcher' | 'curios' | 'toolmaker';
export const SHOPKEEPERS: Record<ShopNpc, { name: string; hello: string }> = {
  weaponsmith: { name: 'Dunstan Hale', hello: 'Blades, maces, spears and worse. Mind your fingers on the racks.' },
  armorer: { name: 'Mirela Coss', hello: 'Robes for the bookish, leather for the quick, mail and plate for the stubborn. Shields at the back.' },
  fletcher: { name: 'Tamsin Reed', hello: 'Bows, crossbows and guns, with arrows, bolts and shot by the bundle and something to carry them in. A bow without arrows is a stick with opinions.' },
  curios: { name: 'Old Ysolde', hello: 'Wands, staves and grimoires. Touch nothing that hums.' },
  toolmaker: { name: 'Pell Cooper', hello: 'Plain tools for every trade. Nothing fancy, nothing that breaks the first week. Wear them on your belt, not in your bag.' },
};
let shopLoad: Promise<unknown> | null = null;
export async function loadShops() {
  if (city.shop.length) return;
  await (shopLoad ??= loadInto<ShopItem[]>('shop_stock', (d) => { city.shop = d; }, { from: async () => {
    // v0.36.8: with 18 tiers the shelves hold more than the 1,000 rows one request gives.
    const rows: ShopItem[] = [];
    for (let from = 0; ; from += 1000) {
      const { data, error } = await supabase.from('shop_stock').select('*, item:item_templates(*)').order('sort').order('npc').order('item_id').range(from, from + 999);
      if (error) return { data: null, error };
      rows.push(...((data ?? []) as ShopItem[]));
      if ((data ?? []).length < 1000) return { data: rows, error: null };
    }
  } }).finally(() => (shopLoad = null)));
}

export async function loadMounts() {
  if (city.mounts.length) return;
  // v0.25.9: kept on the device while unchanged (see contentcache.ts).
  await loadInto<Mount[]>('mounts', (d) => { city.mounts = d; }, { from: async () => {
    const data = await keptQuery<Mount>('mounts', 'mounts', () => supabase.from('mounts').select('*').order('sort'));
    return { data, error: data ? null : { message: 'No answer' } };
  } });
}
export const upgradeItem = (id: number) => call<number>('upgrade_item', { p_inventory_id: id });
export async function walkTo(spot: CitySpot) {
  // Refused: the hero is not where this screen thinks they are.
  if (!(await act('city_walk', { p_spot: spot.id }, true, { also: [loadTown, 'get_town'] }))) await Promise.all([refresh(), loadTown()]);
}
export const resetStats = () => call<number>('trainer_reset_stats', {}, 'Stats reset. Spend your points on the Hero tab.');
export const resetTree = () => call<number>('trainer_reset_tree', {}, 'Skill tree and specialization reset.');
/** v0.20.8: a story quest opens as a scene: the giver speaks its intro. */
/** `board`: the Harbourmaster's list of banners is open. `classes` (v0.34.2): the class chooser is open. */
/** `end` (v0338): the last words of a story, nothing begins after them. */
export const story = $state<{ scene: { title: string; npc: string; intro: string; end?: boolean } | null; board: boolean; /** v0.45.4: the moving map of the night the rivers came back is on the screen */ night: boolean; /** the class chooser; a class: opened on that one */ classes: boolean | TrainerNpc }>({ scene: null, board: false, night: false, classes: false });
/** v0.21.5: the lore a brand-new hero hears before waking on the shore (shown once, after the race is chosen).
 *  v0.22.8: it ends where the hero really is now: on the shingle at the Wreck of the Gull. */
export const PROLOGUE = {
  title: 'Washed ashore',
  npc: '',
  intro: 'Forty years ago the Empire of Vael ruled the world from the Heartstone, a crystal the size of a hill at its heart. Then the stone cracked, and thorns poured out of it like blood from a wound. They call it the Thornfall. Six great houses fled outward and each crowned itself: Kaldmark in the frozen north, Duskmere on the drowned coast, the Sunreach Dominion, Varnholt under the mountains, the Sylvarran Covenant of the groves and Valdremar of the oath-knights. The Accord of Ashes gave the crater to no one, and the Free City of Ashcross rose on its rim. The crowns have fought over the corpse of the empire ever since. Now the thorns are waking again, and in the southern wild something that calls itself the Briar King stirs. You were aboard the Gull, a refugee ship running for Hearthmoor Isle, the one harbour in the south the wars had not reached, when a thorn storm broke her apart. The sea gave back only you. You wake on wet shingle with salt in your mouth, among the ribs of the Gull, and someone is hauling you up by the collar.',
};
/** v0338: the end of "The Unfinished" (first_<side>_16 to _30). */
export const UNFINISHED = {
  title: 'A white place',
  intro: 'Her answer comes with the next post. "Ten times, you write, and he still has not finished his sentence. Nor have I. I have rolled up the map. There is one white place left on it, about the size of a hand, and I am leaving it white. Somebody must have something to come back for." Under it, in smaller ink: "A thorn has come up between the stones of my doorstep. I step over it."',
};
/** The piece on the hero's chest, if there is one. */
export const chestWorn = () => game.me?.inventory.find((e) => e.equipped && e.item.slot === 'chest');
/** Puts it on once more (the server takes that as putting it on). */
export async function wearAgain() {
  const e = chestWorn();
  if (e) await call('equip_item', { p_inventory_id: e.id, p_slot: e.equip_slot ?? 'chest' });
}
/** v0.22.15: `quiet` when the giver has already told the story in a conversation (no scene after). */
export async function acceptQuest(id: string, quiet = false) {
  const q = city.state?.quests?.find((x) => x.id === id);
  const r = await call('accept_quest', { p_id: id }, quiet ? undefined : 'Quest accepted.');
  // v0.40.3: "Dry clothes" for a hero who has put the found vest on already: the vest is worn once more, which is what counts.
  if (r !== null && q?.kind === 'do' && q.target === 'equip') await wearAgain();
  if (r !== null && q && !quiet && (id.startsWith('story_') || id.startsWith('first_') || id.startsWith('rivers_'))) story.scene = { title: q.title, npc: q.npc, intro: q.intro };
  return r;
}
/** v0.22.15: who you are talking to (the dialogue window), by townsperson id. */
/** v0.34.2: `quest` opens the conversation right at that quest. */
export const dialogue = $state<{ with: string | null; quest: string | null }>({ with: null, quest: null });
export const abandonQuest = (id: string) => call('abandon_quest', { p_id: id });
/** v0.40.3: the one question before a quest is dropped, wherever its button stands. Null when the player keeps it (or the server refused). */
export async function askAbandon(q: { id: string; title: string; npc: string; status: string | null; repeatable?: boolean }) {
  const back = !q.repeatable || q.npc in TRAINERS;
  const text = q.status === 'ready' ? __t('Give up {0}? It is finished: its reward would be lost.', [q.title])
    : back ? `Abandon ${q.title}? Your progress is lost, but you can take it again from ${questGiver(q.npc)}.` : `Abandon ${q.title}? Your progress is lost.`;
  return (await confirm(text, { yes: 'Abandon', danger: true })) ? abandonQuest(q.id) : null;
}
export const aClass = (id: TrainerNpc) => __t(/^(a|o|hour)/.test(id) ? 'an {0}' : 'a {0}', [CLASSES[id].name]);
/** `quiet`: the talk says it by itself. */
export async function claimQuest(id: string, quiet = false) {
  // v0.42.5: from afar, or on joining a class, nothing else on the screen says what came of it.
  const q = city.state?.quests.find((x) => x.id === id), init = city.town?.initiations.find((x) => x.id === id);
  const r = await call('claim_quest', { p_id: id }, quiet ? undefined : init ? __t('You are now {0}. The weapon of the class is in your hand, and its first skill is ready.', [aClass(init.reward_class)])
    : q ? __t('Quest done: {0}. {1}', [q.title, questRewards(q)]) : 'Quest done. Reward collected.');
  // v0338: the last of the surveyor's quests is answered by post.
  if (r !== null && /^first_.*_30$/.test(id)) story.scene = { ...UNFINISHED, npc: 'surveyor', end: true };
  return r;
}
export const listItem = (id: number, price: number, scope: AhScope = 'global') =>
  call('auction_list', { p_inventory_id: id, p_price: price, p_scope: scope }, 'Listed on the auction house.');
export const cancelListing = (id: number) => call('auction_cancel', { p_listing: id }, 'Back in your bag.');

export async function buyListing(id: number) {
  const ok = await call('auction_buy', { p_listing: id }, 'Bought. It is in your bag.');
  await browse(lastQuery);
  return ok;
}

export interface AhFilters {
  rarities?: string[];
  lvl_min?: number | null;
  lvl_max?: number | null;
  price_max?: number | null;
  kind?: string;
  usable?: boolean;
  affordable?: boolean;
  enchanted?: boolean;
  /** v0.20.2: only listings of this reach. */
  scope?: AhScope;
}
let lastQuery: { search: string; slot: string; sort: string; page: number; filters?: AhFilters } = { search: '', slot: '', sort: 'new', page: 0 };
let browseN = 0;
export async function browse(q = lastQuery) {
  lastQuery = q;
  const my = ++browseN;     // v0.39.8: answers can cross; only the newest question's is shown
  const show = (d: Listing[] | null) => { if (my === browseN) { city.listings = d ?? []; city.browsing = false; } };
  city.browsing = true;
  trouble.auction_browse = null;
  await loadInto('auction_browse', show, {
    refused: () => show([]),
    // The server looks the names up in the player's language as well: a word like "boots" fits hundreds of pieces, too many to send along as for materials.
    args: { p_search: q.search || null, p_slot: q.slot || null, p_sort: q.sort, p_page: q.page, p_filters: q.search ? { ...q.filters, lang: i18n.lang } : q.filters ?? {} },
  });
}

// ---------------------------------------------------------------------------
// v0.15.4: materials on the auction house (0103). A listing is a stack of one material at a price
// per unit; buyers take any part of it.
// ---------------------------------------------------------------------------
export interface MatListing {
  id: number;
  resource_id: string;
  name: string;
  kind: string;
  tier: number;
  /** What the Junk Dealer pays for one. */
  value: number;
  qty: number;
  qty_start: number;
  unit_price: number;
  /** Gold paid out to the seller so far, after the cut. */
  earned: number;
  seller: string;
  mine: boolean;
  status: 'open' | 'sold' | 'returned';
  created_at: string;
  expires_at: string;
  closed_at: string | null;
  expired: boolean;
  /** v0.20.2: who may buy it. */
  scope?: AhScope;
  /** v0.32.1: a stack of a cooked dish or drink (kind 'dish'); it goes to and from the Larder. */
  dish_id?: number;
  /** v0.45.1: a lot of ammunition (kind 'ammo'): qty counts hundreds and the price is for one hundred. */
  ammo_id?: string;
  name_parts?: { adj: string; ing: string; noun: string } | null;
  quality?: number;
  drink?: boolean;
  minutes?: number;
  bonus?: Record<string, number>;
}
export interface MatQuery { search: string; kind: string; tier: number; sort: string; page: number }
export const matMarket = $state({ listings: [] as MatListing[], mine: [] as MatListing[], max: 10, browsing: false, /** your own have been asked for */ ready: false, wants: { open: 0, waits: 0 }, /** by kind of material: the part of the listing fee your charters save */ haggle: {} as Record<string, number> });
let lastMatQuery: MatQuery = { search: '', kind: '', tier: 0, sort: 'cheap', page: 0 };
let browseMatsN = 0;
/** v0.42.3: a material is found by the name the player reads. */
export const searchFor = (typed: string) => matSearch(typed, [...Object.values(game.resources), ...Object.values(game.arrowTypes)].map((r) => r.name), englishOf);
export async function browseMats(q: MatQuery = lastMatQuery) {
  lastMatQuery = q;
  const my = ++browseMatsN;
  const show = (d: MatListing[] | null) => { if (my === browseMatsN) { matMarket.listings = d ?? []; matMarket.browsing = false; } };
  matMarket.browsing = true;
  trouble.auction_browse_resources = null;
  await loadInto('auction_browse_resources', show, {
    refused: () => show([]),
    args: { p_search: searchFor(q.search), p_kind: q.kind || null, p_tier: q.tier || null, p_sort: q.sort, p_page: q.page },
  });
}
export async function loadMyMats() {
  await loadInto<{ listings: MatListing[]; max: number; wants?: { open: number; waits: number }; haggle?: Record<string, number> }>('auction_my_resources', (d) => {
    Object.assign(matMarket, { mine: d.listings ?? [], max: d.max ?? 10, wants: d.wants ?? matMarket.wants, haggle: d.haggle ?? {}, ready: true });
  });
}
export async function listMaterial(id: string, qty: number, unitPrice: number, scope: AhScope = 'global') {
  const ok = await call('auction_list_resource', { p_res: id, p_qty: qty, p_unit_price: unitPrice, p_scope: scope }, 'Listed on the auction house.');
  await Promise.all([loadMyMats(), browseMats()]);
  return ok;
}
/** v0.32.1: put cooked dishes from the Larder up for sale. */
export async function listDish(id: number, qty: number, unitPrice: number, scope: AhScope = 'global') {
  const ok = await call('auction_list_dish', { p_dish: id, p_qty: qty, p_unit_price: unitPrice, p_scope: scope }, 'Listed on the auction house.');
  await Promise.all([loadMyMats(), browseMats(), loadLarder()]);
  return ok;
}
/** v0.45.1: ammunition from the ammunition slot, by the hundred. */
export async function listAmmo(id: string, lots: number, lotPrice: number, scope: AhScope = 'global') {
  const ok = await call('auction_list_ammo', { p_item: id, p_qty: lots, p_unit_price: lotPrice, p_scope: scope }, 'Listed on the auction house.');
  await Promise.all([loadMyMats(), browseMats()]);
  return ok;
}
/** Where a listing's goods come from and go back to. */
export const listingHome = (l: { dish_id?: number; ammo_id?: string }) => (l.dish_id ? 'larder' : l.ammo_id ? 'slot' : 'bag');
export async function buyMaterial(id: number, qty: number, home: 'bag' | 'larder' | 'slot' = 'bag') {
  const ok = await call('auction_buy_resource', { p_listing: id, p_qty: qty },
    home === 'larder' ? 'Bought. It is in your Larder.' : home === 'slot' ? 'Bought. It is in your ammunition slot.' : 'Bought. It is in your Resource Bag.');
  await browseMats();
  if (home === 'larder') await loadLarder();
  return ok;
}
export async function cancelMaterial(id: number, home: 'bag' | 'larder' | 'slot' = 'bag') {
  const ok = await call('auction_cancel_resource', { p_listing: id },
    home === 'larder' ? 'Back in your Larder.' : home === 'slot' ? 'Back in your ammunition slot.' : 'Back in your Resource Bag.');
  await Promise.all([loadMyMats(), browseMats()]);
  if (home === 'larder') await loadLarder();
  return ok;
}

/** Auction listing fee and cut, same as the server. */
export const auctionFee = (price: number) => Math.max(1, Math.ceil(price * 0.02));
export const auctionCut = (price: number) => Math.ceil(price * 0.05);

// ---------------------------------------------------------------------------
// v0.20.2: auction scopes (0139). A seller picks who may buy: their guild (half the fee), their kingdom
// (the normal fee) or everyone (one and a half times). Side perks change the fee first.
// ---------------------------------------------------------------------------
export type AhScope = 'guild' | 'kingdom' | 'global';
export const AH_SCOPES: AhScope[] = ['guild', 'kingdom', 'global'];
export const SCOPE_MULT: Record<AhScope, number> = { guild: 0.5, kingdom: 1, global: 1.5 };
export const SCOPE_LABEL: Record<AhScope, string> = { guild: 'My guild', kingdom: 'My kingdom', global: 'Everyone' };
export const SCOPE_ICON: Record<AhScope, string> = { guild: '⚑', kingdom: '♜', global: '◎' };
type SideFx = Record<string, number> | null;
/** The fee the server takes for listing at this price and reach, with the hero's side perk. `haggle`: the part of it a Haggler's charter saves on this material. */
export function listingFee(price: number, scope: AhScope, fx?: SideFx, haggle = 0): number {
  const mult = fx?.auction_fee_mult || 1;
  const add = fx?.auction_fee_add ?? 0;
  const side = Math.max(1, Math.ceil(auctionFee(price) * mult + price * add));
  // the server takes the fee for the kingdom first, and then what the reach adds to it or gives back
  return Math.max(1, goldUp(side * (1 - haggle))) + Math.max(1, Math.ceil(side * SCOPE_MULT[scope])) - side;
}
/** That fee in percent, before the reach, as the forms name it. */
export const feePct = (fx?: SideFx): number => Math.round(20 * (fx?.auction_fee_mult || 1) + 1000 * (fx?.auction_fee_add ?? 0)) / 10;

// ---------------------------------------------------------------------------
// Quest log (v0.3.6): active quests are shown everywhere, not only in the city,
// and monsters that count toward one are marked on the map and in fights.
// ---------------------------------------------------------------------------

/** Active or finished-but-not-handed-in quests, initiations included (they count toward the limit too). */
export function myQuests(): Quest[] {
  return city.state ? city.state.quests.filter((q) => q.status === 'active' || q.status === 'ready') : [];
}

/** The land a place lies in. */
const landOfZone = (zid: string | undefined) => game.zones.find((z) => z.id === zid)?.region;

/**
 * v0.40.0: a trainer's trial on the mainland. The first ones are fought in Mossy Hollow, and no ship goes back there, so for a hero
 * with a banner every win over a monster of this level or higher counts (trial_level() on the server). null = no such trial.
 */
export function trialLevel(q: { id?: string }): number | null {
  const c = game.me?.character;
  return c?.side && q.id?.startsWith('init_') ? Math.max(1, c.level - 5) : null;
}

/** Quests still counting kills that this monster advances (kill quests for it, win-in-place quests for its place, bounties for its land). */
export function questsFor(m: { id: string; zone_id: string; level?: number }): Quest[] {
  const land = landOfZone(m.zone_id);
  return myQuests().filter(
    (q) =>
      q.status === 'active' &&
      ((trialLevel(q) ?? Infinity) <= (m.level ?? 0) || (q.kind === 'kill' && q.target === m.id) || (q.kind === 'zone' && q.target === m.zone_id) || (q.kind === 'land' && q.target === land)),
  );
}

/** Zones where some active quest can be advanced. */
export function questZones(monsters: { id: string; zone_id: string }[]): Set<string> {
  const out = new Set<string>();
  for (const q of myQuests()) {
    if (q.status !== 'active' || trialLevel(q)) continue;
    if (q.kind === 'zone') out.add(q.target);
    else if (q.kind === 'land') {
      // v0.15.7: a land bounty counts in every hunting place of that land.
      const zs = new Set(game.zones.filter((z) => z.region === q.target).map((z) => z.id));
      for (const m of monsters) if (zs.has(m.zone_id)) out.add(m.zone_id);
    } else {
      const m = monsters.find((x) => x.id === q.target);
      if (m) out.add(m.zone_id);
    }
  }
  return out;
}

/** Who gives a quest (quest givers and class trainers). */
export function questGiver(npc: string): string {
  if (npc in NPCS) return NPCS[npc as QuestNpc].name;
  if (npc in TRAINERS) return TRAINERS[npc as TrainerNpc].name;
  return npc;
}

let lastQuestLoad = 0;
let pendingQuestLoad: ReturnType<typeof setTimeout> | null = null;
/** Reloads quest progress at most every few seconds. `byState`: because the hero's state changed; a load behind that state has it already. */
export function refreshQuests(byState = false) {
  if (pendingQuestLoad || (byState && behind)) return;
  const wait = Math.max(0, 3000 - (Date.now() - lastQuestLoad));
  pendingQuestLoad = setTimeout(() => {
    pendingQuestLoad = null;
    lastQuestLoad = Date.now();
    void loadCity();
  }, wait);
}

/** "Defeat 6 × Thornrat" / "Win 10 fights in Mossy Hollow" / "Win 15 fights anywhere in the Gloomwood". */
export function questGoal(q: Pick<Quest, 'kind' | 'need' | 'target'> & { id?: string }): string {
  const trial = trialLevel(q);
  if (trial) return __t('Win {0} fights against monsters of level {1} or higher, anywhere', [q.need, trial]);
  if (q.kind === 'do') return doGoal(q.target, q.need);
  if (q.kind === 'land') {
    const land = game.regions.find((r) => r.id === q.target)?.name ?? q.target;
    return `Win ${q.need} fights anywhere in ${land.replace(/^The /, 'the ')}`;
  }
  const name =
    q.kind === 'kill'
      ? (game.monsters.find((m) => m.id === q.target)?.name ?? q.target)
      : (game.zones.find((z) => z.id === q.target)?.name ?? q.target);
  if (q.kind === 'zone') return `Win ${q.need} fights in ${name}`;
  return q.need === 1 ? `Defeat ${name}` : `Defeat ${q.need} × ${name}`;
}

/** v0.20.7: story quests about something the hero does, or a state the hero reaches. */
export function doGoal(target: string, need: number): string {
  switch (target) {
    case 'equip': return 'Put on a piece of gear';
    case 'sell': return 'Sell something to the Junk Dealer or a shop';
    case 'buy': return 'Buy something at a shop';
    case 'gather': return need === 1 ? 'Gather once at a gathering place' : `Gather ${need} times at gathering places`;
    case 'lamp': return `Feed the lamps of the Sunless Coast with ${need} logs`;
    case 'bridge': return __t('Cross a main bridge between two kingdoms');
    case 'ford': return __t('Cross a river without a bridge: at a ford, or straight through the water');
    case 'chain': return `Walk over ${need} chains of Worldsend`;
    case 'craft': return 'Craft something at a bench or a workshop';
    case 'mail': return 'Send a letter or a parcel';
    case 'duel': return 'Fight a duel';
    case 'upgrade': return 'Upgrade an item at the Smith';
    case 'companion': return 'Hire a companion at a tavern';
    case 'envoy': return `Do ${need} of the envoys' errands: a duel, a letter, an upgrade or a companion`;
    case 'level': return `Reach level ${need}`;
    case 'class': return 'Take a class at a trainer';
    case 'role': return __t('Choose your subclass');
    case 'spec': return __t('Choose your specialization');
    case 'side': return game.me?.character.side ? 'Hear the steward out' : 'Choose a banner at the harbour and board your ship';
    // v0.22.15: the beginner errands.
    case 'talk': return __t('Talk to {0} people of Hearthmoor', [need]);
    case 'stats': return __t('Spend an attribute point on the Hero tab');
    case 'perk': return __t('Learn a node on the skill tree');
    case 'auto': return __t('Start Auto-Battle once');
    case 'cook': return __t('Cook a dish in a kitchen');
    case 'dismantle': return __t('Dismantle an item');
    case 'auction': return __t('List something on the auction house');
    case 'bounty': return __t('Hand in a bounty from the board');
    case 'party': return __t('Fight beside another hero');
    case 'gather_water': return __t('Fish {0} times', [need]);
    case 'gather_herbs': return __t('Gather herbs {0} times', [need]);
    case 'gather_forest': return __t('Cut wood {0} times', [need]);
    case 'gather_mine': return __t('Mine {0} times', [need]);
    case 'gather_wild': return __t('Gather {0} times at a wild resource site', [need]);
    case 'king': return __t('Strike the Briar King {0} times', [need]);
    default: return target;
  }
}

/** v0.15.7: where to go, in words the map uses: the lair for a boss, and the land when it is not where you are. */
export function questPlace(q: Pick<Quest, 'kind' | 'target'> & { id?: string }): string | null {
  if (q.kind === 'do' || trialLevel(q)) return null;
  if (q.kind === 'land') return game.regions.find((r) => r.id === q.target)?.name ?? null;
  const mon = q.kind === 'kill' ? game.monsters.find((m) => m.id === q.target) : undefined;
  const zid = q.kind === 'zone' ? q.target : mon?.zone_id;
  const z = game.zones.find((x) => x.id === zid);
  if (!z) return null;
  const land = game.regions.find((r) => r.id === z.region)?.name;
  if (q.kind === 'zone') return land ?? null; // the goal already names the place
  const spot = mon?.kind === 'boss' ? `its lair in ${z.name}` : z.name;
  return land ? `${spot}, ${land}` : spot;
}

/** The same as a few words behind the goal. A land bounty names its land in the goal itself. */
export function questAt(q: Pick<Quest, 'kind' | 'target'> & { id?: string }): string {
  const where = q.kind === 'land' ? null : questPlace(q);
  return !where ? '' : ' ' + (q.kind === 'kill' ? __t('· at {0}', [where]) : __t('· in {0}', [where]));
}

/** Is the hero standing where this quest counts? */
export function questHere(q: Pick<Quest, 'kind' | 'target'> & { id?: string }, zoneId: string | undefined): boolean {
  if (!zoneId || trialLevel(q)) return false;
  if (q.kind === 'land') return landOfZone(zoneId) === q.target;
  const zid = q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id;
  return zid === zoneId;
}

// v0.15.7: the board of the fallen (heroes beaten by a monster one of their quests asked for).
export interface Fallen {
  id: number; hero: string; level: number; quest: string; board: boolean;
  monster_id: string; monster: string; monster_level: number; place: string | null; land: string | null;
  purse: number; at: string; avenged_by: string | null; avenged_at: string | null; open: boolean; mine: boolean;
}
export const fallen = $state({ list: [] as Fallen[], loaded: false });
export async function loadFallen() {
  await loadInto<Fallen[] | null>('fallen_board', (d) => { fallen.list = d ?? []; fallen.loaded = true; });
}

export function questRewards(q: Quest, cls?: string): string {
  const r = [__t('{0} gold', [q.reward_gold.toLocaleString()]), __t('{0} XP', [q.reward_xp.toLocaleString()])];
  if (cls) r.unshift(__t('class: {0}', [cls]));
  if (q.reward_item) r.push(q.reward_item);
  if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
  if (q.reward_relic) r.push(__t('keepsake: {0}', [q.reward_relic]));
  return r.join(' · ');
}

// ---------------------------------------------------------------------------
// v0.9.2: the Junk Dealer. The only buyer for items and materials, and a small odd stock that
// changes every hour (one shared stock for the whole world).
// ---------------------------------------------------------------------------
export interface JunkOffer {
  hour: number;
  slot: number;
  kind: 'oddity' | 'find' | 'crafted' | 'tool' | 'consumable' | 'resource';
  ref: string;
  qty: number;
  /** v0.12.4: the starting bid. */
  price: number;
  bid: number | null;
  bids: number;
  ends_at: string | null;
  min_bid: number;
  top: string | null;
  mine: boolean;
  name: string;
  item: import('./types').ItemTemplate | null;
  flavor: string | null;
}
export const junk = $state({ stock: [] as JunkOffer[], next_at: null as string | null, loading: false, city: 'hearthmoor', city_name: 'Hearthmoor' });
export async function loadJunk() {
  junk.loading = true;
  try {
    const { data, error } = await supabase.rpc('junk_state');
    if (!error && data) {
      junk.stock = (data.stock ?? []) as JunkOffer[];
      junk.next_at = data.next_at;
      // v0.17.0: every city's dealer has his own cart.
      junk.city = data.city ?? 'hearthmoor';
      junk.city_name = data.city_name ?? 'Hearthmoor';
    }
  } finally {
    junk.loading = false;
  }
}
/** v0.12.4: everything at the Junk Dealer is auctioned. The gold is held until you are outbid. */
export async function bidJunk(o: JunkOffer, amount: number) {
  const r = await call<string>('junk_bid', { p_hour: o.hour, p_slot: o.slot, p_amount: amount });
  if (r) toast(`You bid ${amount.toLocaleString()} gold on ${r}.`);
  await loadJunk();
}
export const JUNK_DEALER = { name: 'Magpie Venn', hello: "Everything has a price, love, and I know all of them. I'll take what you don't want. Mind the jar, it bites." };
