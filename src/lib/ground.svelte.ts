// v0.11.4: what lies on the ground where the hero stands.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';

export interface GroundItem {
  id: number;
  item_id: string;
  name: string;
  rarity: string | null;
  dropper: string | null;
  mine: boolean;
  dropped_at: string;
  expires_at: string;
  quality: string | null;
  enchanted: boolean;
  upgrade: number;
  /** v0.25.1: left here by a full bag after a fight. */
  left_full?: boolean;
}
export const ground = $state({ items: [] as GroundItem[] });

export async function loadGround() {
  const { data, error } = await supabase.rpc('ground_here');
  if (!error) ground.items = (data ?? []) as GroundItem[];
}
export async function dropItem(id: number, name: string) {
  const r = await act<string>('drop_item', { p_inv: id });
  if (r) toast(`Dropped ${name}. Anyone here can pick it up for the next 30 minutes.`);
  await loadGround();
}
