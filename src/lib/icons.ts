// v0.6.9: one small icon system for items, materials and skills.
// Item icons: line glyphs (SlotIcon) on a tile tinted by rarity. Skill icons: a filled glyph on a
// colourful gradient by damage type, so skills read as a little more vivid than items.
import { englishOf } from './i18n/index.svelte';
import type { DmgType, ItemTemplate, Skill, WeaponType } from './types';

/** Filled glyphs for skills, 32x32 viewBox. */
export const SKILL_GLYPHS: Record<string, string> = {
  sword: 'M24 3h5v5L14 23l-5-5zM7 18l7 7-2 2-2-2-4 4-2-2 4-4-2-2z',
  axe: 'M9 29L23 9l2 1L11 30zM19 6c4-3 9-3 11 0-1 5-4 8-8 9z',
  hammer: 'M7 28l12-12 2 2L9 30zM14 9l7-7 9 9-7 7z',
  arrow: 'M4 28l2 0 17-17 0 4 3-3 0-6-6 0-3 3 4 0L4 26zM4 24l-1 6 6-1z',
  arrows: 'M3 23L19 7l-3 0 3-3h6v6l-3 3 0-3L6 26zM10 29L24 15l-3 0 3-3h5v5l-3 3 0-3L13 31z',
  flame: 'M16 30c-6 0-10-4-10-10 0-5 4-8 5-13 2 3 2 6 4 7 1-4 3-8 7-11-1 5 4 9 4 15 0 7-4 12-10 12zm0-3c3 0 4-2 4-5 0-2-2-4-3-6-1 2-2 3-3 3 0-1 0-2-1-3-1 2-2 4-2 6 0 3 2 5 5 5z',
  frost: 'M15 2h2v28h-2zM2 15h28v2H2zM5.3 6.7l1.4-1.4 20 20-1.4 1.4zM5.3 25.3l20-20 1.4 1.4-20 20zM12 4l4 4 4-4 1 1-5 5-5-5zM12 28l4-4 4 4 1-1-5-5-5 5zM4 12l4 4-4 4 1 1 5-5-5-5zM28 12l-4 4 4 4-1 1-5-5 5-5z',
  bolt: 'M19 2L6 18h8l-3 12 15-17h-9z',
  drop: 'M16 3c5 8 10 12 10 18a10 10 0 01-20 0c0-6 5-10 10-18zm-4 17c0 3 2 5 4 5v-2c-1 0-2-1-2-3z',
  skull: 'M16 3C9 3 5 8 5 14c0 4 2 6 4 7v5h3v-3h2v3h4v-3h2v3h3v-5c2-1 4-3 4-7 0-6-4-11-11-11zm-5 9a3 3 0 110 6 3 3 0 010-6zm10 0a3 3 0 110 6 3 3 0 010-6zm-5 6l2 3h-4z',
  fang: 'M4 6h24c0 6-3 10-6 12l-2 11-3-10h-2l-3 10-2-11C7 16 4 12 4 6z',
  shield: 'M16 2l12 4v9c0 8-6 13-12 15C10 28 4 23 4 15V6zm0 4v20c4-2 8-6 8-11V9z',
  heart: 'M16 28C5 20 3 15 3 11a6.5 6.5 0 0113-2 6.5 6.5 0 0113 2c0 4-2 9-13 17z',
  cross: 'M12 3h8v9h9v8h-9v9h-8v-9H3v-8h9z',
  horn: 'M3 13h5l12-8v22L8 19H3zM23 10c3 2 3 10 0 12l-1-2c2-2 2-6 0-8zM26 6c6 5 6 15 0 20l-1-2c4-4 4-12 0-16z',
  paw: 'M16 16c4 0 8 5 8 9 0 3-3 3-5 2s-4-1-6 0-5 1-5-2c0-4 4-9 8-9zM8 8a3 4 0 110 8 3 4 0 010-8zM24 8a3 4 0 110 8 3 4 0 010-8zM12 3a3 4 0 110 8 3 4 0 010-8zM20 3a3 4 0 110 8 3 4 0 010-8z',
  leaf: 'M5 27C5 13 13 4 28 4c0 15-9 23-23 23zm3-3l13-13-1-1L7 23z',
  eye: 'M16 7C9 7 4 12 2 16c2 4 7 9 14 9s12-5 14-9c-2-4-7-9-14-9zm0 4a5 5 0 110 10 5 5 0 010-10zm0 3a2 2 0 100 4 2 2 0 000-4z',
  swirl: 'M16 4a12 12 0 11-12 12h3a9 9 0 109-9c-4 0-7 3-7 7s3 6 6 6 4-2 4-4-1-3-3-3v-3c4 0 6 3 6 6s-3 7-7 7-9-4-9-9 4-10 10-10z',
  star: 'M16 2l4 9 10 1-7 7 2 10-9-5-9 5 2-10-7-7 10-1z',
  fist: 'M8 12h16v4c0 7-4 12-9 12h-2c-3 0-5-2-5-5zM8 7h4v5H8zM13 5h4v7h-4zM18 6h4v6h-4zM23 8h3v5h-3z',
  wind: 'M3 11h17a4 4 0 10-4-4h-3a7 7 0 117 7H3zM3 17h22a4 4 0 11-4 4h3a1 1 0 101-1H3zM3 23h10v3H3z',
  moon: 'M20 3A13 13 0 1029 21 11 11 0 0120 3z',
  stone: 'M6 22l4-12 8-4 8 6 2 10-8 6H12z',
  // v0.35.7: a candle, a ghost, a coin and a spade.
  candle: 'M16 2c3 4 5 6 5 9a5 5 0 0 1-10 0c0-3 2-5 5-9zM11 18h10v12H11zM13 20v5h2v-5z',
  ghost: 'M16 3c6 0 10 4 10 10v16l-4-3-3 3-3-3-3 3-3-3-4 3V13C6 7 10 3 16 3zM12 11a2 2.600 0 1 0 .01 0zM20 11a2 2.600 0 1 0 .01 0z',
  coin: 'M16 3a13 13 0 1 0 .01 0zM16 7a9 9 0 1 1-.01 0zM14 11h4v2h3v3h-7v1h7v5h-3v2h-4v-2h-3v-3h7v-1h-7v-5h3z',
  spade: 'M12 2h8v3h-2.500v11H23v6c0 4-3 7-7 9-4-2-7-5-7-9v-6h5.500V5H12z',
  // v0.35.9: an ink bottle, an empty page, an open book, a note and a red pencil.
  book: 'M3 6c5-2 9-1 12 2v19c-3-3-7-4-12-2zM29 6c-5-2-9-1-12 2v19c3-3 7-4 12-2zM6 10v2c3-.700 5 0 7 1v-2c-2-1-4-1.700-7-1zM26 10v2c-3-.700-5 0-7 1v-2c2-1 4-1.700 7-1z',
  note: 'M12 4l14-2v19a4.500 4.500 0 1 1-3-4.200V9l-8 1.200V25a4.500 4.500 0 1 1-3-4.200z',
  inkwell: 'M12 3h8v4h-2v3c5 1 8 5 8 10v6a3 3 0 0 1-3 3H9a3 3 0 0 1-3-3v-6c0-5 3-9 8-10V7h-2zM10 19c2-2 4 1 6 0s4-2 6 0v6H10z',
  page: 'M7 3h12l6 6v20H7zM18 5v5h5zM10 14h12v2H10zM10 19h12v2H10zM10 24h7v2h-7z',
  pencil: 'M23 3l6 6-3 3-6-6zM18.500 7.500l6 6L11 27l-6-6zM4 22.500L9.500 28 3 29.500z',
  // v0.35.8: a wave, a trident, a shell and a crescent.
  wave: 'M2 24c5 0 8-3 9-8 1-6 5-10 11-10 5 0 8 3 8 7 0 3-2 5-5 5 1-3-1-5-3-5-3 0-4 3-3 6 1 4 5 5 11 5v5H2zM2 11h5v3H2zM4 5h6v3H4z',
  trident: 'M14.500 2h3v11H21V5l-1.500 1L22.500 1l3 5L24 5v9c0 3-2 4-6.500 4V31h-3V18C10 18 8 17 8 14V5L6.500 6l3-5 3 5L11 5v8h3.500z',
  shell: 'M16 3C8 3 3 10 3 17l9 9-2 3h12l-2-3 9-9c0-7-5-14-13-14zM15 24L9 9l2-1 5 15zM17 23l5-15 2 1-6 15zM14.500 6h3v16h-3z',
  crescent: 'M20 3a13.500 13.500 0 1 0 8.500 19A11 11 0 0 1 20 3zM25 6l1 3 3 1-3 1-1 3-1-3-3-1 3-1z',
  gear: 'M13.5 2h5l.8 3.800 2.600 1.100 3.300-2.100 3.500 3.500-2.100 3.300 1.100 2.600 3.800.8v5l-3.800.8-1.100 2.600 2.100 3.300-3.500 3.500-3.300-2.100-2.600 1.100-.8 3.800h-5l-.8-3.800-2.600-1.100-3.300 2.100-3.500-3.500 2.100-3.300-1.100-2.600L.5 20v-5l3.800-.8 1.100-2.600-2.100-3.300 3.500-3.500 3.300 2.100 2.600-1.100zM16 11.500a6 6 0 100 12 6 6 0 000-12z',
  flask: 'M11 2h10v3h-2v8l9 13a2.800 2.800 0 01-2.400 4H6.400A2.800 2.800 0 014 26l9-13V5h-2zM12.500 19l-4 6h15l-4-6z',
  valve: 'M14.500 2h3v6.200a8 8 0 015.900 5.300H30v3h-6.500a8 8 0 01-6 5.800V30h-3v-7.700a8 8 0 01-6-5.800H2v-3h6.600a8 8 0 015.900-5.300zM16 11.500a4 4 0 100 8 4 4 0 000-8z',
  quill: 'M28 3C17 4 10 10 8 20l-4 9 2 1 4-8c9-1 16-8 18-19zM12 19c2-5 6-9 11-12-3 5-7 9-11 12z',
  seal: 'M16 2a10 10 0 100 20 10 10 0 000-20zm0 4a6 6 0 110 12 6 6 0 010-12zM8.500 21.500L5.500 30l5-1.500 3 2.500 2-7zM23.500 21.500l3 8.500-5-1.500-3 2.500-2-7z',
  brokenseal: 'M15 3A12 12 0 006.500 24l5-7.500-4.500-3 7-4.500zM19.500 4l-3.500 7 5 3.500L14.500 23 12 28.500A12 12 0 0019.500 4z',
  palm: 'M11 30c-3.500-3-6-8-7-12 0-2 2.200-2.200 3.200-.8L9.500 21V7.500c0-2.800 3.600-2.800 3.600 0V15h1V4.500c0-2.800 3.600-2.800 3.600 0V15h1V6c0-2.800 3.600-2.800 3.600 0v10h1v-5.500c0-2.800 3.600-2.800 3.600 0V22c0 4-2 6-3.400 8z',
  weight: 'M16 3a5 5 0 00-4.600 7H8L4 29h24l-4-19h-3.400A5 5 0 0016 3zm0 3a2 2 0 110 4 2 2 0 010-4z',
  dagger: 'M27 2l3 3-13 15-3-3zM12 18l2 2-2 2 3 3-2 2-3-3-4 4-2-2 4-4-3-3 2-2 3 3z',
};

/** Background gradient per damage type (dark, bright). Support skills get their own green-gold. */
export const SKILL_COLORS: Record<DmgType | 'support', [string, string]> = {
  physical: ['#4a3a24', '#c9a14a'],
  fire: ['#5a1a0c', '#f07a2e'],
  frost: ['#123a52', '#7fd0f3'],
  lightning: ['#3a2a5c', '#f0d461'],
  poison: ['#1e3a14', '#8cc06a'],
  shadow: ['#1e1430', '#9a73d6'],
  arcane: ['#3a1440', '#e08ae0'],
  support: ['#1d3a2a', '#d8c870'],
};

const RULES: [RegExp, string][] = [
  [/bandage|mend|heal|renew|regrow|second wind|salve/i, 'cross'],
  [/vampir|drain|leech|bite|fang/i, 'fang'],
  [/soul|death|doom|reap|curse|wither|hex/i, 'skull'],
  [/titan|grip|heavy blow/i, 'fist'],
  [/starfall|star|throw sand/i, 'star'],
  [/shield|wall|ward|guard|bulwark|bastion|fortress|unbreakable|stoneskin|iron skin|bark|aegis|fortif|parry/i, 'shield'],
  [/meditat|focus|clarity|insight|deadeye|mark|hunter'?s eye|aim/i, 'eye'],
  [/rally|cry|shout|roar|call|howl|war ?cry|taunt|challenge/i, 'horn'],
  [/wolf|pack|beast|alpha|companion|pet|maul/i, 'paw'],
  [/vine|briar|thorn|root|bramble|growth|nature|entangle/i, 'leaf'],
  [/volley|rain|storm of arrows|barrage|multi/i, 'arrows'],
  [/arrow|shot|snipe|bow|pierce/i, 'arrow'],
  [/meteor|fire|flame|burn|immolat|inferno|ember|cataclysm|ash|scorch/i, 'flame'],
  [/frost|ice|freez|blizzard|chill|glacial|winter/i, 'frost'],
  [/lightning|thunder|storm|spark|shock|static/i, 'bolt'],
  [/poison|venom|toxic|blight|plague/i, 'drop'],
  [/shadow|step|vanish|night|dark|eclipse/i, 'moon'],
  [/arcane|missile|nova|surge|rift|blink|mana|orb|lotus/i, 'swirl'],
  [/gust|wind|whirl|tempest/i, 'wind'],
  [/smash|slam|crush|hammer|bash|stun|quake|earth/i, 'hammer'],
  [/cleave|axe|chop|execute|reav|decapitat|sunder/i, 'axe'],
  [/blade|stab|backstab|dagger|knife|eviscer/i, 'dagger'],
  [/blow|punch|fist|brawl/i, 'fist'],
  [/strike|slash|cut|sword|edge|riposte|lunge|thrust/i, 'sword'],
];

/** The Echo of a monster's move: by its id, so that the sign is the same in every language. */
const ECHO_GLYPH: Record<string, string> = {
  pierce: 'arrow', heavy: 'hammer', windup: 'wind', flurry: 'arrows', bleed: 'dagger', burn: 'flame', poison: 'drop', sunder: 'axe', drain: 'fang', mend: 'cross',
  enfeeble: 'frost', barrier: 'shield', mana_burn: 'swirl', silence: 'horn', daze: 'fist', counter: 'sword', hex: 'skull', steal: 'star', guard: 'shield', rally: 'horn',
};

const OF_ELEMENT: Record<string, string> = { fire: 'flame', frost: 'frost', lightning: 'bolt', poison: 'drop', shadow: 'moon', arcane: 'swirl', physical: 'quill' };

/** Pick a glyph for a skill from its name, then its flags, then its damage type. */
export function skillGlyph(s: Pick<Skill, 'name' | 'kind'> & Partial<Pick<Skill, 'dmg_type' | 'id'>> & Record<string, unknown>): string {
  const echo = s.id?.startsWith('ec_') ? ECHO_GLYPH[s.id.slice(3)] : undefined;
  if (echo) return echo;
  // v0.35.1: what an Artificer builds, mixes and lets out.
  const fx = (s.fx ?? {}) as Record<string, unknown>;
  if (fx.machine || fx.fit || fx.work) return 'gear';
  if (fx.mix || fx.brew) return 'flask';
  if (fx.vent || fx.cool || fx.burst) return 'valve';
  // v0.35.2: what an Oathsworn swears, keeps and breaks.
  if (fx.breaks) return 'brokenseal';
  if (fx.forbid) return 'palm';
  if (fx.swears) return 'quill';
  if (fx.sworn || (fx.weigh && s.kind === 'support')) return 'seal';
  if (fx.heavy) return 'weight';
  // v0.35.9: what an Unwritten writes looks like the element it strikes with; an empty page and an ink look like what they are.
  if (fx.ink) return 'inkwell';
  if (fx.strikes) return 'pencil';
  if (fx.refrain) return 'note';
  if (fx.page) return fx.great ? 'book' : fx.reads ? OF_ELEMENT[s.dmg_type ?? ''] ?? 'quill' : 'page';
  // v0.35.8: what the sea brings a Tidecaller.
  if (fx.spring || fx.lune) return 'crescent';
  if (fx.shoal || fx.find) return 'shell';
  if (fx.swell || fx.ebbs || fx.high || /^(the_seventh_wave|cold_feet|forty_fathoms)$/.test(s.id ?? '')) return 'wave';
  if (fx.low || /^(three_points|everything_that_floats|line_and_all)$/.test(s.id ?? '')) return 'trident';
  // v0.35.7: what a Deathless lights, leaves and collects.
  if (fx.wick || fx.snuff) return 'candle';
  if (fx.coin || fx.toll || fx.cross) return 'coin';
  if (fx.out || fx.gone || fx.slip || fx.tear) return 'ghost';
  if (/^(first_shovel|loose_earth|six_feet|mind_the_roots|straight_edges|a_stone_on_top)$/.test(s.id ?? '')) return 'spade';
  const text = `${englishOf(s.name)} ${s.id ?? ''}`;
  for (const [re, g] of RULES) if (re.test(text)) return g;
  if (Number(s.heal_pct ?? 0) > 0) return 'cross';
  if (Number(s.shield_pct ?? 0) > 0 || s.guard) return 'shield';
  if (s.summon) return 'paw';
  switch (s.dmg_type) {
    case 'fire': return 'flame';
    case 'frost': return 'frost';
    case 'lightning': return 'bolt';
    case 'poison': return 'drop';
    case 'shadow': return 'moon';
    case 'arcane': return 'swirl';
  }
  return s.kind === 'support' ? 'star' : 'sword';
}

/** Which line icon (SlotIcon kind) fits an item: weapon family in the hands, the slot elsewhere. */
export function itemGlyph(t: Pick<ItemTemplate, 'slot' | 'name' | 'name_en'> & { wtype?: string | null; tool_kind?: string | null; ammo_kind?: string | null }, wtypes: Record<string, WeaponType> = {}): string {
  if (t.slot === 'weapon') {
    switch (wtypes[t.wtype ?? '']?.family ?? t.wtype) {
      case 'bow': return 'bow';
      case 'crossbow': return 'crossbow';
      case 'firearm': return 'gun';
      case 'vowblade': return 'vowblade';
      case 'twinblade': return 'twinblade';
      case 'bannerspear': return 'bannerspear';
      case 'clockhand': return 'clockhand';
      case 'gravespade': return 'gravespade';
      case 'trident': return 'trident';
      case 'quill': return 'quillpen';
      case 'deck': return 'deck';
      case 'wand': return 'wand';
      case 'grimoire': return 'grimoire';
      case 'staff': return 'staff';
      case 'blunt': return 'mace';
      case 'pierce': return 'dagger';
      case 'polearm': return 'spear';
      case 'unarmed': return 'hands';
      default: return /axe/i.test(t.name_en ?? englishOf(t.name)) ? 'axe' : 'weapon';
    }
  }
  if (t.slot === 'tool') return t.tool_kind === 'axe' ? 'axe' : t.tool_kind === 'sickle' ? 'sickle' : 'tool';
  if (t.slot === 'holder') return `holder_${t.ammo_kind ?? 'arrow'}`;
  return t.slot;
}

/** Line icon for a material by kind. */
export const RESOURCE_GLYPH: Record<string, string> = {
  ore: 'ore', ingot: 'ingot', gem: 'gem', cutgem: 'gem', wood: 'wood', plank: 'plank', herb: 'herb', hide: 'hide', leather: 'hide', rag: 'rag', cloth: 'cloth',
  essence: 'essence', rune: 'rune', food: 'herb', oath: 'rune', charter: 'rune', cargo: 'wood', heart: 'heart',
};
/** Tint for a material tile by kind. */
export const RESOURCE_TINT: Record<string, string> = {
  ore: '#9aa3ad', ingot: '#c9cfd6', gem: '#7fd0f3', cutgem: '#a8e4ff', wood: '#a7834f', plank: '#c9a46a', herb: '#8cc06a',
  hide: '#b98a5e', leather: '#c99a6a', rag: '#b7a7b8', cloth: '#d6b8d0', essence: '#c88ef0', rune: '#e0c26a', food: '#e0a070', oath: '#f0b860', charter: '#e7c45a', cargo: '#d8b878', heart: '#ff9a6b',
};
