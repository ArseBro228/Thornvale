// v0.14.8: catalogs the guide's Tables tab shows that the game does not keep in memory otherwise.
import { supabase } from './supabase';

export interface GuideConsumable {
  id: string; name: string; category: string; slot: string; min_level: number; price: number; heal_pct: number; mana_pct: number;
  atk_pct: number; ward_pct: number; crit_pct: number; buff_turns: number; bomb_mult: number; bomb_type: string | null; brewed_only: boolean;
}
export interface GuideMount { id: string; name: string; price: number; min_level: number; speed: number; bag: number }
export interface GuideRune { id: string; name: string; glyph: string; blurb: string; base: number; stat: string }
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
      supabase.from('consumables').select('*').order('sort'),
      supabase.from('mounts').select('*').order('sort'),
      supabase.from('rune_kinds').select('*').order('sort'),
      supabase.from('settlement_types').select('*').order('sort'),
    ]);
    guideData.consumables = (c.data ?? []) as GuideConsumable[];
    guideData.mounts = (m.data ?? []) as GuideMount[];
    guideData.runes = (r.data ?? []) as GuideRune[];
    guideData.buildings = (b.data ?? []) as GuideBuilding[];
    guideData.ready = true;
  } finally {
    guideData.loading = false;
  }
}
