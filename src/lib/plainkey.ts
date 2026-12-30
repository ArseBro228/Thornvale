// v0.42.0: which plain drawing a kind of gear has, without the drawings themselves (forgeart.ts, which comes later: gearart.svelte.ts).
export type Drawn = { id: string; slot: string; wtype?: string | null; armor_type?: string | null; spikes?: number; tool_kind?: string | null; camp_kind?: string | null; base_id?: string | null; forge?: { look?: string } | null };
/** v0.44.3: a design of the Free Forge is drawn, when its maker chose no look, as the piece it was built on. */
export const baseId = (t: { id: string; base_id?: string | null; forge?: unknown }): string => (t.forge && t.base_id ? t.base_id : t.id);

const HEADS: Record<string, string> = {
  heavy_head: 'helm', plumehelm: 'plume', blindfold: 'band', goggles: 'band', veil: 'band', antlercrown: 'crown', bonecirclet: 'crown', mask: 'mask', featherhat: 'hat', light_head: 'hat', souwester: 'hat', paperhat: 'hat',
};
/** Jewelry that was not made in a workshop looks like one of its patterns. */
const FOUND: Record<string, string> = { ring: 'swift', necklace: 'focus', artifact: 'idol' };
/** Places whose heavy pieces have a drawing apart from the soft ones. */
const TWO = ['shoulders', 'hands', 'legs', 'feet'];
/** The key of the plain drawing for a kind of piece. */
export function plainKey(t: Drawn): string {
  const id = baseId(t);
  if (FOUND[t.slot]) return /^craft_([a-z]+)_\d/.exec(id)?.[1] ?? FOUND[t.slot];   // v0.38.3: jewelry (lib/jewelart.ts)
  // v0.43.6: ammunition goes by what it is, which its id says (bolts_x, shot_x).
  const kit = t.slot === 'tool' ? `tool_${t.tool_kind}` : t.slot === 'camp' ? `camp_${t.camp_kind}` : t.slot === 'arrows' ? /^(bolts|shot)_/.exec(id)?.[1] ?? 'arrows' : t.slot === 'holder' ? /^(boltpouch|shotbag)_/.exec(id)?.[1] ?? 'quiver' : ({ belt: 'belt', backpack: 'pack' } as Record<string, string>)[t.slot];
  if (kit) return kit;   // v0.38.5: lib/toolart.ts
  let key = 'piece';
  if (t.slot === 'weapon') key = t.wtype ?? key;
  else if (t.slot === 'shield') key = Number(t.spikes ?? 0) > 0 ? 'spiked' : 'shield';
  else if (t.slot === 'head') key = HEADS[id.replace(/^shop_/, '').replace(/_\d+$/, '')] ?? (t.armor_type === 'heavy' ? 'helm' : 'hood');
  else if (t.slot === 'chest') key = t.armor_type === 'heavy' ? 'chest_heavy' : t.armor_type === 'robe' ? 'chest_robe' : 'chest_soft';
  else if (TWO.includes(t.slot)) key = `${t.slot}_${t.armor_type === 'heavy' ? 'heavy' : 'soft'}`;
  return key;
}
