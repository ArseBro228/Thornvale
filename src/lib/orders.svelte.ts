// v0.25.5: the guild order board. Members post orders with gold put aside; specialists with Work Orders or
// Supply Contracts in that profession's charter fill them by parcel and are paid.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';

export interface GuildOrder {
  id: number; poster: string; poster_name: string; prof: string;
  kind: 'item' | 'resource' | 'consumable' | 'dish'; what: string; what_name: string; tier: number;
  qty: number; filled: number; gold: number; post: string; post_name: string | null; created_at: string;
  /** How many the viewer could hand over now (0 without the perk). */
  have: number;
}
export interface OrdersState {
  guild: boolean;
  me?: string;
  at_post?: boolean;
  /** Professions whose orders the viewer may fill, with the perk's rank. */
  can_fill?: Record<string, number>;
  orders?: GuildOrder[];
}
export interface OrderChoice { kind: string; what: string; name: string; tier: number }

export const ORDER_PROFS = ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'alchemy', 'gemcutting', 'enchanting', 'cooking',
  'mining', 'woodcutting', 'herbalism', 'skinning', 'fishing'];

export const orders = $state<{ state: OrdersState | null }>({ state: null });

export async function loadOrders() {
  const { data, error } = await supabase.rpc('orders_state');
  if (!error) orders.state = data as OrdersState;
}
export async function orderCatalog(prof: string): Promise<OrderChoice[]> {
  const { data, error } = await supabase.rpc('order_catalog_for', { p_prof: prof });
  return error ? [] : ((data ?? []) as OrderChoice[]);
}
async function run(fn: string, args: Record<string, unknown>, done: string) {
  const s = await act<OrdersState>(fn, args, true);
  if (s) {
    orders.state = s;
    toast(done);
  }
  return !!s;
}
export const postOrder = (prof: string, what: string, qty: number, gold: number) =>
  run('order_post', { p_prof: prof, p_what: what, p_qty: qty, p_gold: gold }, 'Order posted. The gold is put aside for it.');
export const fillOrder = (id: number, qty: number) =>
  run('order_fill', { p_id: id, p_qty: qty }, 'Sent by parcel. You are paid.');
export const cancelOrder = (id: number) =>
  run('order_cancel', { p_id: id }, 'Order called off. The gold left over is back.');
