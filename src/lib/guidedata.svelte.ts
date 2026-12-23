// v0.14.8: catalogs the guide's Tables tab shows that the game does not keep in memory otherwise.
import { supabase } from './supabase';
import { keptQuery } from './contentcache';

export interface GuideConsumable {
  id: string; name: string; category: string; slot: string; min_level: number; price: number; heal_pct: number; mana_pct: number;
  atk_pct: number; ward_pct: number; crit_pct: number; buff_turns: number; bomb_mult: number; bomb_type: string | null; brewed_only: boolean;
}
export interface GuideMount { id: string; name: string; price: number; min_level: number; speed: number; bag: number }
export interface GuideRune { id: string; name: string; glyph: string; blurb: string; base: number; stat: string; letter?: string | null; means?: string | null }
export interface GuideBuilding {
  id: string; name: string; icon: string; cost: number; max_per_land: number; housing: number; workers: number; gold_hour: number;
  food_hour: number; res_kind: string | null; res_hour: number; blurb: string;
}
export const guideData = $state({
  ready: false, loading: false,
  consumables: [] as GuideConsumable[], mounts: [] as GuideMount[], runes: [] as GuideRune[], buildings: [] as GuideBuilding[],
});

export async function loadGuideData(): Promise<void> {
  if (guideData.ready || guideData.loading) return;
  guideData.loading = true;
  try {
    const [c, m, r, b] = await Promise.all([
      // v0.25.9: kept on the device while unchanged (see contentcache.ts).
      keptQuery<GuideConsumable>('consumables', 'consumables', () => supabase.from('consumables').select('*').not('id', 'like', '%~%').order('sort')),
      keptQuery<GuideMount>('mounts', 'mounts', () => supabase.from('mounts').select('*').order('sort')),
      keptQuery<GuideRune>('rune_kinds', 'rune_kinds', () => supabase.from('rune_kinds').select('*').order('sort')),
      keptQuery<GuideBuilding>('settlement_types', 'settlement_types', () => supabase.from('settlement_types').select('*').order('sort')),
    ]);
    guideData.consumables = c ?? [];
    guideData.mounts = m ?? [];
    guideData.runes = r ?? [];
    guideData.buildings = b ?? [];
    guideData.ready = true;
  } finally {
    guideData.loading = false;
  }
}
