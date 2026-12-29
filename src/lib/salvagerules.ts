// v0.18.1: auto-dismantle rules in words, and Simple mode (one rule) to and from the rules. No
// imports from the app, so the unit tests can load it.
export interface SalvageRule {
  name?: string; on?: boolean; rarities?: string[]; qualities?: string[]; slots?: string[]; armor?: string[]; wtypes?: string[];
  lvl_min?: number | null; lvl_max?: number | null; below?: number | null; max_bonuses?: number | null; unusable?: boolean; name_has?: string; tool_tier_max?: number | null;
}
export interface SalvageCfg { on: boolean; keep: Record<string, unknown>; rules: SalvageRule[] }
const clone = <T,>(x: T): T => JSON.parse(JSON.stringify(x));
const RAR_NAME: Record<string, string> = { trash: 'Junk', common: 'Common', uncommon: 'Uncommon', rare: 'Rare', epic: 'Epic', legendary: 'Legendary', mythical: 'Mythical' };
const QUAL_NAME: Record<string, string> = { crude: 'Crude', normal: 'Normal', fine: 'Fine', superior: 'Superior', masterwork: 'Masterwork' };
export const RARS = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
/** The Simple ladder stops at Rare: Epic and up are only dismantled by a rule you write yourself. */
export const LADDER = ['trash', 'common', 'uncommon', 'rare'];
export const QUALS = ['crude', 'normal', 'fine', 'superior', 'masterwork'];
export const SLOTS = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'belt', 'backpack', 'tool'];
export const ARMOR: Record<string, string> = { robe: 'Robe', light: 'Light', medium: 'Medium', heavy: 'Heavy', '-': 'No armor type' };
export const SIMPLE_BELOW = 5;

// ---------------------------------------------------------------------------
// Simple mode = one rule "Simple": rarities Junk..X, optionally plain items only and 5+ levels below.
// ---------------------------------------------------------------------------
export interface SimpleCfg { upto: string | null; plain: boolean; low: boolean }
/** The Simple view of the rules, or null when they are custom (more rules, or other conditions). */
export function asSimple(c: SalvageCfg): SimpleCfg | null {
  if (!c.rules.length) return { upto: null, plain: false, low: false };
  if (c.rules.length > 1) return null;
  const r = c.rules[0];
  const extra = Object.entries(r).filter(([k, v]) => !['name', 'on', 'rarities', 'max_bonuses', 'below'].includes(k) && v != null && v !== false && v !== '' && !(Array.isArray(v) && !v.length));
  if (extra.length || r.on === false) return null;
  const rs = r.rarities ?? [];
  const n = rs.length;
  if (!n || n > LADDER.length || LADDER.slice(0, n).some((x) => !rs.includes(x))) return null;
  if (r.max_bonuses != null && r.max_bonuses !== 0) return null;
  if (r.below != null && r.below !== SIMPLE_BELOW) return null;
  return { upto: LADDER[n - 1], plain: r.max_bonuses === 0, low: r.below === SIMPLE_BELOW };
}
export function fromSimple<T extends SalvageCfg>(c: T, s: SimpleCfg): T {
  const n = clone(c);
  if (!s.upto) { n.rules = []; return n; }
  const r: SalvageRule = { name: 'Simple', on: true, rarities: LADDER.slice(0, LADDER.indexOf(s.upto) + 1) };
  if (s.plain) r.max_bonuses = 0;
  if (s.low) r.below = SIMPLE_BELOW;
  n.rules = [r];
  return n;
}

// ---------------------------------------------------------------------------
// Words
// ---------------------------------------------------------------------------
/** How two names are joined; autosalv.svelte.ts brings the words of the player's language. */
export const JOIN = { or: (a: string, b: string) => `${a} or ${b}`, to: (a: string, b: string) => `${a} to ${b}` };
const list = (xs: string[]) => (xs.length <= 1 ? xs.join('') : JOIN.or(xs.slice(0, -1).join(', '), xs[xs.length - 1]));
/** "Junk", "Common or worse", "Junk to Rare", "Junk, Rare or Epic", "any rarity". */
export function rarityWords(rs: string[] | undefined): string {
  if (!rs?.length) return 'any rarity';
  const ix = rs.map((r) => RARS.indexOf(r)).filter((i) => i >= 0).sort((a, b) => a - b);
  const contiguous = ix.every((v, i) => i === 0 || v === ix[i - 1] + 1);
  if (ix.length === 1) return RAR_NAME[RARS[ix[0]]];
  if (contiguous && ix[0] === 0) return `${RAR_NAME[RARS[ix[ix.length - 1]]]} or worse`;
  if (contiguous) return JOIN.to(RAR_NAME[RARS[ix[0]]], RAR_NAME[RARS[ix[ix.length - 1]]]);
  return list(ix.map((i) => RAR_NAME[RARS[i]]));
}
/** What else a piece must be, for a rule to take it. */
function conditions(r: SalvageRule): string[] {
  const that: string[] = [];
  if (r.below != null) that.push(`that are ${r.below}+ levels below me`);
  if (r.lvl_min != null || r.lvl_max != null) that.push(`of item level ${r.lvl_min ?? 1} to ${r.lvl_max ?? 40}`);
  if (r.max_bonuses === 0) that.push('with no bonus lines');
  else if (r.max_bonuses != null) that.push(`with at most ${r.max_bonuses} bonus line${r.max_bonuses === 1 ? '' : 's'}`);
  if (r.unusable) that.push("that I can't wear yet");
  if (r.name_has?.trim()) that.push(`named "${r.name_has.trim()}"`);
  return that;
}
type Name = (id: string) => string;
const same: Name = (x) => x;
/** One rule as an English sentence: "Dismantle Uncommon or worse that is 5+ levels below me." */
export function ruleSentence(r: SalvageRule, wtypeName = same, slotName = same): string {
  const that = conditions(r), q = r.qualities?.length ? `${list(r.qualities.map((x) => QUAL_NAME[x] ?? x))} ` : '', rarity = q + rarityWords(r.rarities);
  const pl = (w: string) => (/(s|feet|armor|gear)$/i.test(w) ? w : /(ch|sh|x)$/i.test(w) ? `${w}es` : /[^aeiou]y$/i.test(w) ? `${w.slice(0, -1)}ies` : `${w}s`);
  let noun = 'items';
  if (r.slots?.length) noun = list(r.slots.map((s) => pl(slotName(s).toLowerCase())));
  if (r.wtypes?.length) noun = list(r.wtypes.map((w) => pl(wtypeName(w).toLowerCase())));
  if (r.tool_tier_max != null) {
    if (noun === 'items') noun = 'tools';
    that.unshift(`of tier ${r.tool_tier_max} or lower`);
  }
  if (r.armor?.length) noun = `${list(r.armor.map((a) => (a === '-' ? 'no-armor-type' : ARMOR[a].toLowerCase())))} ${noun === 'items' ? 'armor' : noun}`;
  const head = r.rarities?.length ? `Dismantle ${rarity}${noun === 'items' ? '' : ` ${noun}`}` : `Dismantle ${q}${noun} of any rarity`;
  const more = that.length <= 1 ? that.join('') : `${that.slice(0, -1).join(', ')} and ${that[that.length - 1]}`;
  return `${head}${more && ` ${more}`}.`;
}
/** The same in parts that stand side by side, for the other languages: there the words of one sentence ("rare rings") would have to agree with each other. */
export function ruleParts(r: SalvageRule, wtypeName = same, slotName = same): string[] {
  const out = [rarityWords(r.rarities)];
  if (r.qualities?.length) out.push(`Quality: ${list(r.qualities.map((x) => QUAL_NAME[x] ?? x))}`);
  if (r.slots?.length) out.push(list(r.slots.map(slotName)));
  if (r.wtypes?.length) out.push(list(r.wtypes.map(wtypeName)));
  if (r.armor?.length) out.push(`Armor type: ${list(r.armor.map((a) => ARMOR[a] ?? a))}`);
  if (r.tool_tier_max != null) out.push(`Tool tier ${r.tool_tier_max} or lower`);
  return [...out, ...conditions(r)];
}
