// v0.14.7: the item database. One searchable index of every item, material and consumable, with
// where each comes from and what it is for. Everything is worked out from the same public content
// tables the server uses (loot tables, shop stock, recipes, quests, gathering places), so it stays
// true when content changes. Rules that live in server functions (dismantling,
// enchanting and rune costs) are mirrored here: keep them in step with the migrations
// named beside each one.
import { ammoKind, type AmmoKind } from './ammo';
import { __t, trObj } from './i18n/index.svelte';
import { supabase } from './supabase';
import { game } from './game.svelte';
import { itemGlyph } from './icons';
import { HEART_LANDS, HEART_WEATHER, heartOf } from './hearts';
import { foeTier, KIN_MANY, leaves } from './spoils';
import {
  ammoCount,
  CAMP_INFO, GATHER_INFO, PROF_LABEL, RESOURCE_KIND, SLOT_LABEL, STAT_NAMES, TIER_LEVELS, consumableText, levelTier, plainValue, rarityName,
  type CampKind, type ItemTemplate, type Monster, type Recipe, type Resource, type StatId, type Zone,
  elWord, modsText, tierName, tierBulk, TIER_LEVEL, matId, foodTier, wearLevel, holderHoldsText, holderPerkText,
} from './types';

export type DbKind = 'item' | 'resource' | 'consumable';
export type DbGroup = 'weapon' | 'armor' | 'jewelry' | 'bag' | 'tool' | 'ammo' | 'material' | 'consumable';
export interface DbLine {
  icon: string;
  /** Bold lead, e.g. "Melee Workshop" or "Boss drop". */
  head: string;
  text: string;
  /** A gathering source (the filter checks this, not the translated head). */
  gather?: boolean;
  /** Other entries this line mentions (shown as links). */
  refs?: { key: string; label: string }[];
  /** Long lists (monsters, places) fold away behind "show all". */
  more?: (string | DbPlace)[];
}
/** A line of a long list that belongs to a place: the window puts what this hero can reach first and says how far it is. */
export interface DbPlace { text: string; zone: string }
const moreText = (m: string | DbPlace) => (typeof m === 'string' ? m : m.text);
export interface DbEntry {
  key: string;
  kind: DbKind;
  group: DbGroup;
  id: string;
  name: string;
  /** "Two-handed sword · lv 12" and the like. */
  sub: string;
  level: number;
  tier: number;
  rarity: string;
  glyph: string;
  tint?: string;
  facts: string[];
  flavor?: string | null;
  sources: DbLine[];
  uses: DbLine[];
  search: string;
}

interface Consumable {
  id: string; name: string; heal_pct: number; mana_pct: number; price: number; min_level: number; flavor: string | null;
  sort: number; slot: string; category: string; atk_pct: number; ward_pct: number; crit_pct: number; buff_turns: number;
  bomb_mult: number; bomb_type: string | null; brewed_only: boolean;
}
interface Quest { id: string; npc: string; title: string; min_level: number; reward_item: string | null; reward_consumable: string | null; reward_qty: number; repeatable: boolean }

export const itemdb = $state({ ready: false, loading: false, error: '', entries: [] as DbEntry[], byKey: {} as Record<string, DbEntry> });

const SHOP: Record<string, string> = { weaponsmith: 'Weaponsmith', armorer: 'Armorer', fletcher: 'Fletcher', curios: 'Arcane curios', toolmaker: 'Toolmaker' };
const STATION_ICON: Record<string, string> = { jewelry: '💍', alchemy: '⚗' };
const STATION: Record<string, string> = { general: 'General Workshop', melee: 'Melee Workshop', ranged: 'Ranged Workshop', arcane: 'Arcane Workshop', jewelry: 'Jewelry Workshop', alchemy: 'Herb Garden (alchemy bench)' };
const QUEST_NPC: Record<string, string> = {
  board: 'the bounty board', captain: 'Captain Brannoc (Watch house)', mag: 'Old Mag (Herb Garden)', wren: 'Sister Wren (Chapel steps)',
  warden: 'the Warden trainer', arcanist: 'the Arcanist trainer', ranger: 'the Ranger trainer', priest: 'the Priest trainer', monk: 'the Monk trainer', necromancer: 'the Necromancer trainer', druid: 'the Druid trainer', bard: 'the Bard trainer', mimic: 'the Mimic trainer', artificer: 'the Artificer trainer', oathsworn: 'the Oathsworn trainer', twinsoul: 'the Twinsoul trainer', marshal: 'the Marshal trainer', hourkeeper: 'the Hourkeeper trainer', augur: 'the Augur trainer', deathless: 'the gravedigger', tidecaller: 'Nan Saltmarrow', unwritten: "Ann O'Nym",
};
const TOOL_USE: Record<string, string> = {
  pick: 'Worn in its own tool slot, it is your pickaxe in mines: it sets your chance (a tool of the mine\'s tier or better is a fair chance), and every tier adds 10% gathering speed, a 12% chance of one more ore on a find and 1% gem chance.',
  axe: 'Worn in its own tool slot, it is your woodaxe in timberwoods: it sets your chance, and every tier adds 10% gathering speed and a 12% chance of one more log on a find.',
  sickle: 'Worn in its own tool slot, it is your sickle in herb glades: it sets your chance, and every tier adds 10% gathering speed and a 12% chance of one more herb on a find.',
  skinknife: 'Worn in its tool slot: +2% chance per tier that a beast leaves a hide.',
  hammer: 'Worn in its tool slot: Smithing work at a workshop costs 4% less gold per tier, and materials have a 3% chance per tier to come out one extra.',
  saw: 'Worn in its tool slot: Woodworking costs 4% less gold per tier, with a 3% chance per tier of one extra material.',
  knife: 'Worn in its tool slot: Leatherworking costs 4% less gold per tier, with a 3% chance per tier of one extra material.',
  needle: 'Worn in its tool slot: Tailoring costs 4% less gold per tier, with a 3% chance per tier of one extra cloth. +2% chance per tier that folk leave rags.',
  mortar: 'Worn in its tool slot: Alchemy costs 4% less gold per tier, with a 3% chance per tier of one extra brew.',
  chisel: 'Worn in its tool slot: Gemcutting costs 4% less gold per tier, with a 3% chance per tier of one extra cut gem.',
  rod: 'Worn in its tool slot: Enchanting work at the Arcane Workshop costs 4% less gold per tier, with a 3% chance per tier of one extra essence.',
  fishrod: 'Worn in its own tool slot, it is your rod at fishing spots: it sets your chance, and every tier adds 10% fishing speed and a 12% chance of one more catch.',
  cookpot: 'Worn in its own tool slot, it is your pot at every kitchen and campfire. Its work lines and power help your Cooking.',
};

export { levelTier };
const pct = (x: number, d = 0) => `${(x * 100).toFixed(d).replace(/\.0+$/, '')}%`;
const n = (x: number) => Math.round(x).toLocaleString();

async function all<T>(table: string, order: string): Promise<T[]> {
  const out: T[] = [];
  for (let from = 0; ; from += 1000) {
    let q = supabase.from(table).select('*');
    if (table === 'item_templates' || table === 'consumables') q = q.not('id', 'like', '%~%'); // v0.37.8: not the reforged ones, they are the same pieces at another level; nor shapes and forms
    const { data, error } = await q.order(order).range(from, from + 999);
    if (error) throw new Error(error.message);
    out.push(...((data ?? []) as T[]));
    if (!data || data.length < 1000) return out;
  }
}

function groupOf(t: ItemTemplate): DbGroup {
  if (t.slot === 'weapon' || t.slot === 'shield') return 'weapon';
  if (t.slot === 'arrows' || t.slot === 'holder') return 'ammo';
  if (t.slot === 'ring' || t.slot === 'necklace' || t.slot === 'artifact') return 'jewelry';
  if (t.slot === 'backpack' || t.slot === 'mount') return 'bag';
  if (t.slot === 'tool' || t.slot === 'tome' || t.slot === 'camp') return 'tool';
  return 'armor';
}

/** What an unrolled, plain copy breaks down into. Mirrors dismantle_yield() of 0073, with the amounts of 0274. */
function salvage(t: ItemTemplate): { mats: string[]; n: number } | null {
  if (t.slot === 'mount' || t.slot === 'tome' || t.slot === 'arrows') return null;
  if (t.slot === 'holder') return { mats: ['leather'], n: 2 };   // v0.44.1: always two, whatever it is
  const hands = game.weaponTypes[t.wtype ?? '']?.hands ?? 1;
  const big = t.slot === 'chest' || t.slot === 'legs' || (t.slot === 'weapon' && hands === 2);
  const rr = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'].indexOf(t.rarity);
  const share = t.slot === 'legs' ? 0.33 : ['head', 'shoulders', 'hands', 'feet'].includes(t.slot) ? 0.45 : 1;
  const bulk = tierBulk(levelTier(Math.max(1, t.min_level)));
  const x = (1 + (big ? 0.5 : 0) + Math.floor(Math.max(0, rr) / 2)) * (['belt', 'backpack', 'ring', 'necklace', 'artifact'].includes(t.slot) ? Math.min(5, bulk) : bulk) / 3 * share;
  let mats: string[];
  if (t.slot === 'weapon') mats = ['bow', 'crossbow', 'qstaff', 'staff', 'wand', 'totem', 'lute', 'deck', 'quill'].includes(t.wtype ?? '') ? ['plank'] : t.wtype === 'grimoire' ? ['leather', 'herb'] : ['ingot'];
  else if (t.slot === 'shield' || t.slot === 'tool') mats = [t.tool_kind === 'fishrod' || t.tool_kind === 'rod' ? 'plank' : 'ingot'];
  else if (t.slot === 'backpack') mats = ['cloth', 'leather'];
  else if (t.slot === 'belt') mats = ['leather'];
  else if (t.slot === 'ring' || t.slot === 'necklace') mats = ['gem'];
  else if (t.slot === 'artifact') mats = ['essence'];
  else if (t.armor_type === 'heavy') mats = ['ingot'];
  else if (t.armor_type === 'medium') mats = ['ingot', 'leather'];
  else if (t.armor_type === 'robe') mats = ['cloth'];
  else mats = ['leather'];
  // A piece too small for a whole bar gives two raw units (0274).
  const raw: Record<string, string> = { ingot: 'ore', plank: 'wood', leather: 'hide', cloth: 'rag' };
  if (x < 0.75 && raw[mats[0]]) return { mats: [raw[mats[0]]], n: 2 };
  return { mats, n: Math.max(1, Math.round(x)) };
}
/** Which kinds of gear give this material when dismantled. */
/** What a piece of each kind of ammunition is for. */
const AMMO_USE: Record<AmmoKind, string> = trObj({
  arrow: 'Goes to your ammunition slot (Hero tab), not your bag. A bow uses one arrow per hit; with no arrows it hits for 60%.',
  bolt: 'Goes to your ammunition slot (Hero tab), not your bag. A crossbow uses one bolt per hit; with no bolts it hits for 60%.',
  shot: 'Goes to your ammunition slot (Hero tab), not your bag. A pistol, a musket or a blunderbuss uses one shot per hit; with none it hits for 60%.',
});
const SALVAGE_FROM: Record<string, string> = {
  ingot: 'metal weapons, shields, tools, heavy and medium armor',
  plank: 'bows, quarterstaves, staves and wands',
  leather: 'light and medium armor, belts, backpacks and grimoires',
  cloth: 'robes and backpacks',
  herb: 'grimoires',
  gem: 'rings and necklaces',
  essence: 'artifacts, and any piece that is rare or better or enchanted',
  cutgem: 'epic or better gear (1 for epic, 2 for legendary, 3 for mythical)',
};

function inputsText(r: Recipe): string {
  return Object.entries(r.inputs).map(([k, q]) => `${q} × ${game.resources[k]?.name ?? k}`).join(', ');
}
function recipeLine(r: Recipe, ref: (k: string) => { key: string; label: string } | null): DbLine {
  const need = r.prof && (r.prof_level ?? 0) > 0 ? ` Needs ${PROF_LABEL[r.prof] ?? r.prof} ${r.prof_level}.` : r.prof ? ` Trains ${PROF_LABEL[r.prof] ?? r.prof}.` : '';
  return {
    icon: STATION_ICON[r.station ?? ''] ?? '⚒', head: STATION[r.station ?? 'general'],
    text: `${r.name}${r.out_qty > 1 ? __t(' (makes {0})', [r.out_qty]) : ''}: ${inputsText(r)}, ${n(r.gold)} gold.${need}`,
    refs: Object.keys(r.inputs).map((k) => ref('resource:' + k)).filter((x): x is { key: string; label: string } => !!x),
  };
}

export async function loadItemDb(force = false): Promise<void> {
  if ((itemdb.ready && !force) || itemdb.loading) return;
  itemdb.loading = true;
  itemdb.error = '';
  try {
    const [items, mloot, zloot, stock, cons, quests, mounts, stypes, facs] = await Promise.all([
      all<ItemTemplate>('item_templates', 'id'),
      all<{ monster_id: string; item_id: string; chance: number | null }>('monster_loot', 'monster_id'),
      all<{ zone_id: string; item_id: string; chance: number }>('zone_loot', 'zone_id'),
      all<{ npc: string; item_id: string; price: number }>('shop_stock', 'item_id'),
      all<Consumable>('consumables', 'sort'),
      all<Quest>('quests', 'sort'),
      all<{ id: string; name: string; price: number; min_level: number; bag: number; speed: number }>('mounts', 'sort'),
      all<{ id: string; name: string; res_kind: string | null; res_hour: number }>('settlement_types', 'sort'),
      all<{ id: string; name: string; res: Record<string, number> }>('city_facilities', 'sort'),
    ]);
    build(items, mloot, zloot, stock, cons, quests, mounts, stypes, facs);
    itemdb.ready = true;
  } catch (e) {
    itemdb.error = e instanceof Error ? e.message : String(e);
  } finally {
    itemdb.loading = false;
  }
}

function build(
  items: ItemTemplate[], mlootAll: { monster_id: string; item_id: string; chance: number | null }[], zloot: { zone_id: string; item_id: string; chance: number }[],
  stock: { npc: string; item_id: string; price: number }[], cons: Consumable[], quests: Quest[],
  mounts: { id: string; name: string; price: number; min_level: number; bag: number; speed: number }[],
  stypes: { id: string; name: string; res_kind: string | null; res_hour: number }[], facs: { id: string; name: string; res: Record<string, number> }[],
) {
  const zones: Record<string, Zone> = Object.fromEntries(game.zones.map((z) => [z.id, z]));
  const regions = Object.fromEntries(game.regions.map((r) => [r.id, r]));
  const monsters: Record<string, Monster> = Object.fromEntries(game.monsters.map((m) => [m.id, m]));
  const itemName: Record<string, string> = Object.fromEntries(items.map((t) => [t.id, t.name]));
  const conName: Record<string, string> = Object.fromEntries(cons.map((c) => [c.id, c.name]));
  const where = (zid: string) => {
    const z = zones[zid];
    if (!z) return zid;
    const land = z.region ? regions[z.region]?.name : null;
    return land && land !== z.name ? `${z.name} (${land})` : z.name;
  };
  const ref = (key: string): { key: string; label: string } | null => {
    const [k, id] = key.split(':');
    const label = k === 'resource' ? game.resources[id]?.name : k === 'item' ? itemName[id] : conName[id];
    return label ? { key, label } : null;
  };
  const recipesOut: Record<string, Recipe[]> = {};
  const recipesIn: Record<string, Recipe[]> = {};
  for (const r of game.recipes) {
    (recipesOut[`${r.out_kind}:${r.out_id}`] ??= []).push(r);
    for (const k of Object.keys(r.inputs)) (recipesIn[k] ??= []).push(r);
  }
  const outRef = (r: Recipe) => ref(`${r.out_kind}:${r.out_id}`);
  // v0.18.3: monster_loot holds boss lists (no chance) and each ordinary monster's own pieces (a chance).
  const mloot = mlootAll.filter((l) => l.chance == null);
  const ownLoot = mlootAll.filter((l) => l.chance != null);
  const lootByMonster: Record<string, string[]> = {};
  for (const l of mloot) (lootByMonster[l.monster_id] ??= []).push(l.item_id);
  const zoneMonsters: Record<string, Monster[]> = {};
  for (const m of game.monsters) if (m.kind !== 'boss' && (m.kind as string) !== 'guard' && !lootByMonster[m.id]) (zoneMonsters[m.zone_id] ??= []).push(m);
  const tomeSkills = game.skills.filter((s) => (s as unknown as { tome?: boolean }).tome);
  const entries: DbEntry[] = [];
  const STATS: StatId[] = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];

  // --- Items -------------------------------------------------------------------------------
  for (const t of items) {
    const wt = t.slot === 'weapon' ? game.weaponTypes[t.wtype ?? ''] : null;
    const facts: string[] = [];
    if (t.atk) facts.push(`${t.atk} attack`);
    if (t.def) facts.push(`${t.def} armor`);
    for (const s of STATS) if ((t as unknown as Record<string, number>)[s]) facts.push(`+${(t as unknown as Record<string, number>)[s]} ${STAT_NAMES[s]}`);
    facts.push(...modsText(t.mods));
    if (t.spell_power) facts.push(`+${pct(Number(t.spell_power))} spell damage`);
    if (t.spikes) facts.push(`Spikes ${pct(Number(t.spikes), 1)}`);
    if (t.speed) facts.push(`${Number(t.speed) > 0 ? '+' : ''}${t.speed} attack speed`);
    if (t.capacity) facts.push(`+${t.capacity} bag slots`);
    if (t.res_capacity) facts.push(`+${n(t.res_capacity)} resource capacity`);
    if (t.mount_speed) facts.push(`+${pct(Number(t.mount_speed))} travel speed`);
    if (t.belt_uses) facts.push(`${t.belt_uses} consumable uses per fight, carries ${t.belt_carry} of each`);
    if (t.ammo) facts.push(`${ammoCount(ammoKind(t.id), t.ammo)}${t.atk_type ? __t(', {0} damage', [elWord(t.atk_type)]) : ''}`);
    const req: string[] = [];
    if (t.min_level > 1) req.push(`level ${wearLevel(t.min_level)}`);
    if (t.req_str) req.push(`${t.req_str} Strength`);
    if (t.req_dex) req.push(`${t.req_dex} Dexterity`);
    if (t.req_agi) req.push(`${t.req_agi} Agility`);
    if (t.req_int) req.push(`${t.req_int} Intellect`);
    if (t.prof && (t.prof_level ?? 0) > 0) req.push(`${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`);

    const sources: DbLine[] = [];
    for (const s of stock.filter((x) => x.item_id === t.id)) {
      sources.push({ icon: '🏪', head: SHOP[s.npc] ?? s.npc, text: `Sold for ${n(s.price)} gold in the Shops district of every city.` });
    }
    const mt = mounts.find((m) => m.id === t.id);
    if (mt) sources.push({ icon: '🐎', head: 'Stables', text: `Hobb Tanner sells it for ${n(mt.price)} gold from level ${mt.min_level}, at the Stables of every city.` });
    for (const r of recipesOut[`item:${t.id}`] ?? []) sources.push(recipeLine(r, ref));
    const bosses = mloot.filter((l) => l.item_id === t.id).map((l) => monsters[l.monster_id]).filter(Boolean).sort((a, b) => a.level - b.level);
    if (bosses.length) {
      const lines = bosses.map((m): DbPlace => ({ zone: m.zone_id, text: `${m.name}, lv ${m.level}, ${where(m.zone_id)}: 1 in ${lootByMonster[m.id].length}` }));
      sources.push({
        icon: '☠', head: bosses.length === 1 ? 'Boss drop' : `Boss drop (${bosses.length} bosses)`,
        text: bosses.length === 1 ? `${lines[0].text}. A boss always drops one item from its own list.` : 'A boss always drops one item from its own list; the chance is 1 in the size of that list.',
        more: bosses.length === 1 ? undefined : lines,
      });
    }
    const zl = zloot.filter((l) => l.item_id === t.id && zones[l.zone_id]).sort((a, b) => (zones[a.zone_id].min_level - zones[b.zone_id].min_level) || b.chance - a.chance);
    if (zl.length) {
      const lines = zl.map((l): DbPlace => {
        const ms = zoneMonsters[l.zone_id] ?? [];
        return { zone: l.zone_id, text: `${where(l.zone_id)}, lv ${zones[l.zone_id].min_level}+: ${pct(Number(l.chance), 1)} a win${ms.length ? ` (${ms.map((m) => m.name).join(', ')})` : ''}` };
      });
      sources.push({
        icon: '⚔', head: zl.length === 1 ? `Only in ${zones[zl[0].zone_id].name}` : `Monster drop (${zl.length} places)`,
        text: (zl.length === 1 ? `${lines[0].text}. ` : '') + 'Any ordinary monster of the place can drop it; ambushers roll three times the chance. At most one item drops per win, and loot bonuses from skills raise the chance.',
        more: zl.length === 1 ? undefined : lines,
      });
    }
    if (t.id === 'camp_hearth_1') sources.push({ icon: '🏰', head: 'Dungeon chests', text: 'The last chest of every dungeon, the first time you reach the bottom: 10%. Nothing else holds one.' });
    for (const l of ownLoot.filter((x) => x.item_id === t.id && t.id !== 'camp_hearth_1')) {
      const m = monsters[l.monster_id];
      if (!m) continue;
      const amb = m.kind === 'aggressive';
      sources.push({
        icon: '⚔', head: `${m.name} only`,
        text: `${m.name}, lv ${m.level}${amb ? ' ambusher' : ''}, ${where(m.zone_id)}: ${pct(Number(l.chance) * (amb ? 3 : 1), 1)} a win. No other monster drops it. At most one item drops per win, and loot bonuses from skills raise the chance.`,
      });
    }
    for (const q of quests.filter((x) => x.reward_item === t.id)) {
      sources.push({ icon: '📜', head: 'Quest reward', text: `"${q.title}" from ${QUEST_NPC[q.npc] ?? q.npc}${q.min_level > 1 ? __t(', from level {0}', [q.min_level]) : ''}.` });
    }
    if (t.id.startsWith('junk_')) sources.push({ icon: '🎪', head: 'Junk Dealer\'s cart', text: 'One of Magpie Venn\'s strange curios. Three of them are on his cart every hour, sold by auction. A curio has about a 35% chance to carry a hidden curse.' });
    if (['kingsthorn_blade', 'briar_crown', 'heartwood_charm'].includes(t.id)) sources.push({ icon: '👑', head: 'World boss', text: 'When the Briar King falls, the hero who dealt the most damage gets one of his three relics, and everyone else who hurt him has a 25% chance of one.' });
    const starter: Record<string, string> = { oak_cudgel: 'Every new hero starts with one.', worn_belt: 'Every new hero starts with one.', rusty_sword: 'Given when you join the Wardens.', ash_wand: 'Given when you join the Arcanists.', hunting_bow: 'Given when you join the Rangers.', chapel_mace: 'Given when you join the Priests.', training_staff: 'Given when you join the Monks.' };
    if (starter[t.id]) sources.push({ icon: '🎁', head: 'Starting gear', text: starter[t.id] });
    if (t.slot === 'holder') sources.push({ icon: '⚖', head: 'Other players', text: 'The auction house (from level 5) when someone lists one, or a direct trade with a hero standing beside you.' });
    else if (t.slot !== 'tome') sources.push({ icon: '⚖', head: 'Other players', text: 'The auction house (from level 5) when someone lists one, a direct trade with a hero standing beside you, or the Junk Dealer\'s hourly cart of pawned finds.' });

    const uses: DbLine[] = [];
    if (t.slot === 'tool') {
      uses.push({ icon: '🛠', head: 'Tool', text: (TOOL_USE[t.tool_kind ?? ''] ?? 'Worn in its own tool slot.') + (req.length ? ` Needs ${req.join(', ')}.` : '') });
    } else if (t.slot === 'camp' && t.camp_kind) {
      const ci = CAMP_INFO[t.camp_kind as CampKind];
      uses.push({ icon: ci?.icon ?? '⛺', head: 'Camp kit', text: `${ci ? ci.does(t.tool_tier ?? 1) + ' ' : ''}Pack it into your Camp kit from the sky window (one of each kind): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality.` });
    } else if (t.slot === 'tome') {
      uses.push({ icon: '📖', head: 'Learn a tome skill', text: `Spent when you learn one of the strongest skills (it also costs 2 skill points and gold). ${tomeSkills.length} skills need one.`, more: tomeSkills.map((s) => `${s.name} (level ${s.min_level})`) });
    } else if (t.slot === 'arrows') {
      uses.push({ icon: '🏹', head: 'Ammunition', text: AMMO_USE[ammoKind(t.id)] });
    } else if (t.slot === 'holder' && t.ammo_kind) {
      uses.push({ icon: '🎯', head: 'Wear it', text: `${holderHoldsText(t.ammo_kind, t.holds ?? 0)}. ${holderPerkText(t.ammo_kind, Number(t.perk ?? 0))}.` });
    } else if (t.slot === 'mount') {
      uses.push({ icon: '🐎', head: 'Ride it', text: 'Worn in the Mount slot: faster walks, paths and long roads (five times the bonus on long roads), more bag slots and more Resource Bag room. Hobb trains Gait, Saddlebags and Barding.' });
    } else if (t.slot === 'backpack') {
      uses.push({ icon: '🎒', head: 'Wear it', text: 'Worn in the Backpack slot: more bag slots and more Resource Bag room. Quality and Smith upgrades raise both numbers.' });
    } else {
      uses.push({ icon: '🛡', head: 'Wear it', text: `${SLOT_LABEL[t.slot] ?? t.slot} slot${wt ? ` (${wt.name}, ${wt.hands === 2 ? __t('two hands') : __t('one hand')})` : ''}.${req.length ? ` Needs ${req.join(', ')}.` : ' No requirements.'}` });
    }
    if (!['tome', 'arrows', 'mount', 'tool', 'camp', 'holder'].includes(t.slot)) {
      uses.push({ icon: '⬆', head: 'Improve it', text: `Enhancement Center: Smith upgrades (+8% base stats a level, no cap)${t.slot === 'backpack' ? '' : __t(', enchanting and rune sockets (1 for common and uncommon, 2 for rare, 3 for epic and better)')}.` });
    }
    const sv = salvage(t);
    if (sv) {
      const tier = levelTier(Math.max(1, t.min_level));
      const ids = (sv.n > 1 ? sv.mats : sv.mats.slice(0, 1)).map((m) => matId(m, tier));
      const amt = sv.mats.length === 2 && sv.n > 1 ? [Math.max(1, Math.floor((sv.n + 1) / 2)), Math.max(1, Math.floor(sv.n / 2))] : [sv.n];
      uses.push({
        icon: '🔨', head: 'Dismantle',
        text: t.slot === 'holder' ? `Gives ${amt[0]} × ${game.resources[ids[0]]?.name ?? ids[0]}.` : `A plain one gives ${ids.map((id, i) => `${amt[i]} × ${game.resources[id]?.name ?? id}`).join(' and ')}. Rarer, better-made and upgraded copies give more; rare or better and enchanted ones add essence, epic or better add cut gems.`,
        refs: ids.map((id) => ref('resource:' + id)).filter((x): x is { key: string; label: string } => !!x),
      });
    }
    if (t.slot === 'holder') uses.push({ icon: '💰', head: 'Sell it', text: `The Junk Dealer pays about ${n(t.made_value ?? 0)} gold for one that a hero made. Or list it at the auction house.` });
    else if (t.slot !== 'tome') uses.push({ icon: '💰', head: 'Sell it', text: t.made_value ? `The Junk Dealer pays about ${n(t.made_value)} gold for one that a hero made, and ${n(plainValue(t))} for one from a shop or a monster. Rarity and quality change it. Or list it at the auction house.` : `The Junk Dealer pays about ${n(plainValue(t))} gold for a plain one (rarity and quality change it). Or list it at the auction house.` });

    const sub = [wt ? wt.name : t.slot === 'tool' ? 'Tool' : (SLOT_LABEL[t.slot] ?? t.slot), t.armor_type ? { robe: 'robe', light: 'light armor', medium: 'medium armor', heavy: 'heavy armor' }[t.armor_type] : '', t.tool_tier ? tierName(t.tool_tier) : `${tierName(levelTier(t.min_level))} · lv ${t.min_level}`, rarityName(t.rarity)].filter(Boolean).join(' · ');
    entries.push({
      key: 'item:' + t.id, kind: 'item', group: groupOf(t), id: t.id, name: t.name, sub, level: t.min_level, tier: t.tool_tier ?? levelTier(t.min_level),
      rarity: t.rarity, glyph: glyphOf(t), facts: req.length && t.slot !== 'tool' ? [...facts, `Needs ${req.join(', ')}`] : facts, flavor: t.flavor, sources, uses,
      // v0.18.3: a monster's or a place's name finds what it drops.
      search: `${t.name} ${sub} ${t.slot} ${t.wtype ?? ''} ${sources.filter((l) => l.icon === '⚔' || l.icon === '☠').map((l) => `${l.head} ${l.text} ${(l.more ?? []).map(moreText).join(' ')}`).join(' ')}`.toLowerCase(),
    });
  }

  // --- Materials ---------------------------------------------------------------------------
  const huntable = game.monsters.filter((m) => (m.kind as string) !== 'guard' && zones[m.zone_id]);
  for (const r of Object.values(game.resources) as Resource[]) {
    const sources: DbLine[] = [];
    const lv = TIER_LEVELS[r.tier - 1];
    const gk = r.kind === 'ore' || r.kind === 'gem' ? 'mine' : r.kind === 'wood' ? 'forest' : r.kind === 'herb' ? 'herbs' : null;
    if (gk) {
      const places = game.zones.filter((z) => z.gather === gk && z.gather_tier === r.tier).sort((a, b) => a.min_level - b.min_level);
      if (places.length) {
        sources.push({
          icon: GATHER_INFO[gk].icon, gather: true, head: 'Gathering',
          text: r.kind === 'gem'
            ? `Mines of the ${tierName(r.tier)} tier (lands of level ${lv}): a find has a 15% chance of a gem as well, +1% per pickaxe tier.`
            : `${gk === 'mine' ? 'Mines' : gk === 'forest' ? 'Timberwoods' : 'Herb glades'} of the ${tierName(r.tier)} tier (lands of level ${lv}) with a ${GATHER_INFO[gk].tool}. Gather, ×10, ×50 or Auto-Gather.`,
          more: places.map((z) => ({ zone: z.id, text: `${where(z.id)}, lv ${z.min_level}+` })),
        });
      }
    }
    // v0.36.8: what the guardians of deep dungeons lie on (deep_hoard()). Since v0.38.8 the three highest tiers come from the far lands alone.
    if (r.tier === 15 && ['ore', 'wood', 'hide', 'herb', 'gem', 'rag'].includes(r.kind)) {
      sources.push({ icon: '⛓', head: 'Under the dungeons', text: 'Floor guardians of level 65 and up lie on one kind of raw material of this tier each time you beat them.' });
    }
    // v0.21.7: ingredients for the pot.
    const ing = r.kind === 'food' ? game.ingredients[r.id] : undefined;
    // v0.35.8: nobody admits to more than this.
    if (r.id === 'ing_golden_fish') sources.push({ icon: GATHER_INFO.water.icon, head: 'Fishing', text: 'Every old fisherman has had one on the hook. All of them say that they threw it back.' });
    if (ing?.source === 'fishing') {
      const grp = (z: (typeof game.zones)[number]) => (z.water === 'lake' || z.water === 'river' ? 'fresh' : z.water ?? 'fresh');
      const places = game.zones.filter((z) => z.gather === 'water' && foodTier(z.gather_tier ?? 1) === r.tier && (ing.waters ?? []).includes(grp(z))).sort((a, b) => a.min_level - b.min_level);
      // v0.37.2: the 634 waters of the open sea are one line, not 634.
      const shore = places.filter((z) => !z.id.startsWith('sea_')), out = places.length - shore.length;
      sources.push({
        icon: GATHER_INFO.water.icon, gather: true, head: 'Fishing',
        text: `Fishing spots of the ${tierName(r.tier)} tier (lands of level ${lv}) with a fishing rod. Fish come three times as often as shellfish, roe and seaweed.`,
        more: [...shore.map((z) => ({ zone: z.id, text: `${where(z.id)}, lv ${z.min_level}+` })), ...(out ? [__t('From a ship: {0} waters of the open sea', [out])] : [])],
      });
    } else if (ing && (ing.source === 'herbs' || ing.source === 'forest' || ing.source === 'mine')) {
      const gk2 = ing.source === 'herbs' ? 'herbs' : ing.source;
      sources.push({
        icon: GATHER_INFO[gk2].icon, gather: true, head: 'Gathering, now and then',
        text: `A find at a ${GATHER_INFO[gk2].name.toLowerCase()} of the ${tierName(r.tier)} tier or better sometimes brings one as well (${ing.source === 'mine' ? '6' : '12'}% a find). Higher places give the better kind.`,
      });
    } else if (ing?.source === 'monster') {
      sources.push({
        icon: '⚔', head: 'Beasts',
        text: ing.family === 'meat'
          ? `Beasts of level ${lv} (not people, the dead, spirits or constructs) leave meat 30% of the time, +0.2% per Skinning level.`
          : `Now and then from beasts: ${ing.family === 'venom' ? 'spiders, scorpions and snakes' : ing.family === 'honey' ? 'bees and wasps' : ing.family === 'egg' ? 'birds' : 'other beasts and dragons'}.`,
      });
    } else if (ing?.source === 'farm') {
      sources.push({
        icon: '🧺', head: 'The Grocer',
        text: r.value === 0 ? 'Free from the Grocer\'s well in every city.' : `Sold by the Grocer in ${r.tier <= 3 ? 'every city' : r.tier <= 7 ? 'every kingdom city and port' : 'the port towns across the sea'} for ${r.value * 2} gold.`,
      });
    }
    // v0.37.4: what a monster leaves depends on what it is (kin_spoils of 0282).
    for (const k of game.kinSpoils.filter((x) => x.res_kind === r.kind)) {
      const ms = huntable.filter((m) => foeTier(m) === r.tier && leaves(m).includes(k)).sort((a, b) => a.level - b.level);
      if (!ms.length) continue;
      const often = Number(k.base) >= 1 ? 'Every one of them leaves some' : `One in ${Math.round(1 / Number(k.base))} leaves some (${Math.round(Number(k.base) * 100)}%)`;
      sources.push({
        icon: '⚔', head: `${KIN_MANY[k.kin]} (${ms.length})`,
        text: k.prof ? `${often}, +0.3% per ${PROF_LABEL[k.prof]} level and +2% per tier of the tool. More from an ambusher, most from a boss.` : `${often}. More from an ambusher, most from a boss.`,
        more: ms.map((m) => ({ zone: m.zone_id, text: `${m.name}, lv ${m.level}${m.kind === 'boss' ? ' boss' : m.kind === 'aggressive' ? ' ambusher' : ''}, ${where(m.zone_id)}` })),
      });
    }
    // v0.37.6: the six hearts belong to lands, not to tiers.
    const hrt = heartOf(r.id);
    if (hrt) {
      const lands = game.regions.filter((x) => x.open && hrt.lands.includes(x.terrain ?? '')).sort((a, b) => a.min_level - b.min_level).map((x) => __t('{0}, from level {1}', [x.name, x.min_level]));
      sources.push({ icon: '⛏', gather: true, head: __t('Gathering in its lands ({0})', [lands.length]), text: __t('In {0}: about one find in 40 brings one as well, and twice as many {1}. Any place to gather will do, whatever its tier.', [HEART_LANDS[hrt.element], HEART_WEATHER[hrt.element]]), more: lands });
      sources.push({ icon: '⚔', head: __t('Monsters of its lands'), text: __t('One in 100 carries one, an ambusher one in 50, a boss one in 4. Monsters far below your level hardly ever do.') });
    }
    if (r.kind === 'oath') {
      const band = ({ 1: '1-14', 4: '15-29', 7: '30-39', 9: '40-54', 11: '55+' } as Record<number, string>)[r.tier] ?? lv;
      sources.push({ icon: '⛓', head: 'Dungeons', text: `Only in dungeons, from monsters of level ${band}: a floor's guardian always leaves 1-2 (and often one of the band below), other dungeon monsters now and then (5%, +1% per floor).` });
    }
    if (r.kind === 'charter') {
      const from = ({ 3: 'a floor guardian in a dungeon of level 10 and up (30%), now and then any dungeon monster there (1%)', 6: 'a guardian on floor 4 or deeper of a dungeon of level 25 and up (15%)', 11: 'the last guardian of a dungeon of level 40 and up (20%)' } as Record<number, string>)[r.tier] ?? 'dungeon guardians';
      sources.push({ icon: '⛓', head: 'Dungeons', text: `From ${from}.` });
      sources.push({ icon: '👑', head: 'Royal Court', text: r.tier === 3 ? 'The reward for a hard daily task, and for weekly tasks below level 25.' : r.tier === 6 ? 'The reward for a weekly task from level 25.' : 'A 25% chance on a weekly task from level 40.' });
    }
    for (const rc of recipesOut[`resource:${r.id}`] ?? []) sources.push(recipeLine(rc, ref));
    if (SALVAGE_FROM[r.kind]) sources.push({ icon: '🔨', head: 'Dismantling', text: `Take apart ${SALVAGE_FROM[r.kind]} of level ${lv} (🔨 in your bag, or auto-dismantle rules).${r.kind === 'essence' ? ' Disenchanting gear at the Enhancement Center gives essence too.' : ''}` });
    if (r.tier <= 15) for (const st of stypes.filter((s) => s.res_kind === r.kind)) {
      sources.push({ icon: '🏘', head: `Guild ${st.name.toLowerCase()}`, text: `A guild's ${st.name} in a land of level ${lv} makes about ${st.res_hour} an hour for the guild storehouse. Officers hand storehouse goods out to members; raiders carry off half.` });
    }
    if (r.kind === 'gem' && r.tier <= 15 && stypes.some((s) => s.res_kind === 'ore')) sources.push({ icon: '🏘', head: 'Guild mine', text: `A guild's Mine in a land of level ${lv} turns up a gem now and then.` });
    sources.push({ icon: '🎪', head: 'Other players and the Junk Dealer', text: 'The auction house has a Materials side (from level 5): heroes list stacks at a price for one, and you buy as many as you want. The Junk Dealer\'s hourly cart has one bundle of materials (by auction). Guild mates can share through the guild storehouse.' });

    const uses: DbLine[] = [];
    const rin = (recipesIn[r.id] ?? []).slice().sort((a, b) => a.sort - b.sort);
    const byStation: Record<string, Recipe[]> = {};
    for (const rc of rin) (byStation[rc.station ?? 'general'] ??= []).push(rc);
    for (const [st, list] of Object.entries(byStation)) {
      uses.push({
        icon: STATION_ICON[st] ?? '⚒', head: `${STATION[st]} (${list.length} ${list.length === 1 ? 'recipe' : 'recipes'})`,
        text: list.length <= 3 ? list.map((rc) => `${rc.name} takes ${rc.inputs[r.id]}`).join('; ') + '.' : `Used in ${list.length} recipes here.`,
        more: list.length <= 3 ? undefined : list.map((rc) => `${rc.name}: ${inputsText(rc)}, ${n(rc.gold)} gold${rc.prof && rc.prof_level ? `, ${PROF_LABEL[rc.prof] ?? rc.prof} ${rc.prof_level}` : ''}`),
        refs: list.slice(0, 40).map(outRef).filter((x): x is { key: string; label: string } => !!x),
      });
    }
    if (hrt) {
      uses.push({ icon: '⚔', head: __t('Weapons'), text: __t('Set it into a weapon at the Melee, Ranged or Arcane Workshop: every blow also deals a part of its damage with the element, and one in five leaves the foe open for a combo. Both are doubled {0}.', [HEART_WEATHER[hrt.element]]) });
      uses.push({ icon: '⛨', head: __t('Shields and armor'), text: __t('They resist the element, and your own blows of it get a little stronger.') });
    }
    if (r.kind === 'charter') uses.push({ icon: '📜', head: 'Specialist Charters', text: 'Every rank of a perk of a Specialist Charter takes them, at the Master of the profession. The charter itself is unlocked at the Royal Court.' });
    if (r.kind === 'oath') uses.push({ icon: '🍺', head: 'Companion Ascension', text: 'At a tavern, a companion at the top level of its rarity ascends one rarity for gold and Oath materials.' });
    if (r.kind === 'essence') {
      uses.push({ icon: '✧', head: 'Enchanting', text: `Enchanting gear of level ${lv}: 2 per line for a random enchant, 6 per line (plus a cut gem) for a targeted one.` });
      const rk = Number(r.id.split('_')[1]); // runes count by the number of the essence: 8, 9 and 10 for the last ranks, none of the later ones
      const rune = rk === 1 ? 'Inscribing a rank I rune takes 4 (with 1 Cut Quartz and 40 gold). Combining and refining runes take essence too.' : rk > 10 ? '' : rk > 6 ? `Combining three rank ${rk - 1} runes takes ${(rk - 1) * 2}.` : `Combining three rank ${rk - 1} runes takes ${(rk - 1) * 2}; refining runes of ranks ${2 * rk - 3} and ${2 * rk - 2} takes it too.`;
      if (rune) uses.push({ icon: 'ᚱ', head: 'Runes', text: rune });
    }
    if (r.kind === 'cutgem') {
      uses.push({ icon: '✧', head: 'Targeted enchanting', text: `1 per line when you choose the stats on gear of level ${lv} (Enchanting 10+).` });
      if (r.tier === 1) uses.push({ icon: 'ᚱ', head: 'Runes', text: 'Inscribing a rank I rune takes 1 (with 4 Faint Motes and 40 gold).' });
    }
    for (const f of facs.filter((x) => x.res?.[r.id])) uses.push({ icon: '🏗', head: 'City works', text: `A guild city's ${f.name.toLowerCase()} takes ${f.res[r.id]} from the guild storehouse.` });
    uses.push({ icon: '💰', head: 'Sell or share', text: `The Junk Dealer pays ${n(r.value)} gold each. Other heroes may pay more: list a stack on the Materials side of the auction house. You can also give it to your guild's storehouse.` });

    entries.push({
      key: 'resource:' + r.id, kind: 'resource', group: 'material', id: r.id, name: r.name, sub: hrt ? __t('Heart · no tier') : `${RESOURCE_KIND[r.kind] ?? r.kind} · ${tierName(r.tier)} · lands of level ${lv}`,
      level: TIER_LEVEL[r.tier - 1] ?? 1, tier: hrt ? 0 : r.tier, rarity: 'common', glyph: 'res:' + r.kind, facts: [`Worth ${n(r.value)} gold`, 'Kept in the Resource Bag'],
      sources, uses, search: `${r.name} ${RESOURCE_KIND[r.kind] ?? ''} ${r.kind} material resource ${hrt ? hrt.element : `tier ${r.tier} ${tierName(r.tier)}`}`.toLowerCase(),
    });
  }

  // --- Consumables ---------------------------------------------------------------------------
  const CAT: Record<string, string> = { medical: 'Medical supply', potion: 'Healing potion', mana: 'Mana potion', other: 'Combat item' };
  for (const c of cons) {
    const sources: DbLine[] = [];
    if (!c.brewed_only) sources.push({ icon: '🏪', head: 'Apothecary', text: `Sold for ${n(c.price)} gold${c.min_level > 1 ? __t(' from level {0}', [c.min_level]) : ''} in the Shops district of every city.` });
    for (const rc of recipesOut[`consumable:${c.id}`] ?? []) sources.push(recipeLine(rc, ref));
    if (c.brewed_only) sources.push({ icon: '⚗', head: 'Brewed only', text: 'No shop sells it: only alchemists make it (the alchemy bench at the Herb Garden).' });
    for (const q of quests.filter((x) => x.reward_consumable === c.id)) sources.push({ icon: '📜', head: 'Quest reward', text: `${q.reward_qty} from "${q.title}" (${QUEST_NPC[q.npc] ?? q.npc}${q.repeatable ? __t(', repeatable') : ''}).` });
    if (c.id === 'bandage') sources.push({ icon: '🎁', head: 'Starting kit', text: 'Every new hero starts with 20.' });
    if (c.id === 'dewdrop_vial') sources.push({ icon: '🎁', head: 'Starting kit', text: 'Every new hero starts with 10.' });
    sources.push({ icon: '🎪', head: 'Junk Dealer\'s cart', text: 'His hourly cart has one bundle of brews, sold by auction.' });
    const effect = Number(c.heal_pct) > 0 || Number(c.mana_pct) > 0
      ? [Number(c.heal_pct) > 0 ? `Heals ${pct(Number(c.heal_pct))} of your max HP` : '', Number(c.mana_pct) > 0 ? `Restores ${pct(Number(c.mana_pct))} of your max mana` : ''].filter(Boolean).join(', ')
      : consumableText(c as unknown as Parameters<typeof consumableText>[0]);
    const uses: DbLine[] = [{
      icon: '🧪', head: 'Use it in a fight', text: `${effect}. Using it ends your turn and counts against your belt's ${c.slot === 'heal' ? 'healing' : c.slot === 'mana' ? 'mana' : 'other'} uses for that fight.`
        + (c.slot === 'other' ? '' : ` Put it in your belt's ${c.slot === 'heal' ? 'medicine' : 'mana'} quick slot and key ${c.slot === 'heal' ? 'B' : 'M'} and Auto-Battle use it.`),
    }];
    entries.push({
      key: 'consumable:' + c.id, kind: 'consumable', group: 'consumable', id: c.id, name: c.name, sub: `${CAT[c.category] ?? 'Consumable'} · ${tierName(levelTier(c.min_level))} · lv ${c.min_level}`,
      level: c.min_level, tier: levelTier(c.min_level), rarity: 'common', glyph: 'con:' + (c.bomb_mult ? 'bomb' : c.category), facts: [effect, 'Kept in the consumables pouch (no bag space)'],
      flavor: c.flavor, sources, uses, search: `${c.name} ${CAT[c.category] ?? ''} consumable potion`.toLowerCase(),
    });
  }

  entries.sort((a, b) => a.name.localeCompare(b.name));
  itemdb.entries = entries;
  itemdb.byKey = Object.fromEntries(entries.map((e) => [e.key, e]));
}

function glyphOf(t: ItemTemplate): string {
  return itemGlyph(t, game.weaponTypes);
}
