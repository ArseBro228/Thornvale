// v0.13.1: trading between two heroes standing in the same place (see 0085).
import { supabase } from './supabase';
import { errText } from './logtext.svelte';
import { game, refresh, toast } from './game.svelte';
import type { InventoryEntry } from './types';

export interface Trade {
  id: number;
  status: 'open' | 'done' | 'cancelled';
  mine_is_a: boolean;
  joined: boolean;
  other: { id: string; name: string; level: number; class: string | null };
  my_gold: number;
  their_gold: number;
  my_ok: boolean;
  their_ok: boolean;
  my_items: InventoryEntry[];
  their_items: InventoryEntry[];
  /** v0.32.7: Resource Bag materials and Larder dishes, by stack */
  my_goods?: TradeGood[];
  their_goods?: TradeGood[];
  updated_at: string;
  expires_at: string;
}
/** v0.32.7: a stack of goods in a trade; key is the resource id or 'dish:<id>' (as in a mail parcel). */
export interface TradeGood {
  key: string; kind: 'res' | 'dish'; id: string | number; name: string; tier: number; qty: number;
  rkind?: string; value?: number; name_parts?: { adj: string; ing: string; noun: string }; drink?: boolean; quality?: number;
}
export interface TradeOffer { id: number; from: string; level: number; created_at: string }

export const trade = $state({
  current: null as Trade | null,
  offers: [] as TradeOffer[],
  open: false,
  /** v0.18.0: the last refusal (e.g. a full bag), shown inside the trade window where it can't be missed. */
  error: null as string | null,
});

let lastDone = 0;

export async function loadTrade() {
  if (!game.me) return;
  const { data, error } = await supabase.rpc('trade_state');
  if (error || !data) return;
  const before = trade.current;
  trade.current = data.trade as Trade | null;
  // Any change to the offer makes an old refusal stale.
  if (before?.updated_at !== trade.current?.updated_at) trade.error = null;
  trade.offers = (data.offers ?? []) as TradeOffer[];
  const r = data.recent as { id: number; status: string; other: string } | null;
  if (r && r.id !== lastDone && before && before.id === r.id) {
    lastDone = r.id;
    toast(r.status === 'done' ? `Trade with ${r.other} done.` : `The trade with ${r.other} was called off.`);
    if (r.status === 'done') await refresh();
  }
  if (trade.current) trade.open = true;
  else trade.error = null;
}

async function call(fn: string, args: Record<string, unknown>): Promise<Trade | null | undefined> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      const text = errText(error);
      // The trade window covers the screen, so the reason also shows inside it.
      if (trade.current && trade.open) trade.error = text;
      else toast(text, 'error');
      return undefined;
    }
    trade.error = null;
    return data as Trade | null;
  } finally {
    game.busy = false;
  }
}

export async function tradeWith(charId: string, name: string) {
  const t = await call('trade_open', { p_char: charId });
  if (t) {
    trade.current = t;
    trade.open = true;
    if (!t.joined) toast(`Trade request sent to ${name}. The window opens for both of you once they accept.`);
  }
}
export async function answerTrade(id: number, yes: boolean) {
  const t = await call('trade_answer', { p_trade: id, p_yes: yes });
  if (t !== undefined) {
    trade.offers = trade.offers.filter((o) => o.id !== id);
    if (t) {
      trade.current = t;
      trade.open = true;
    }
  }
}
export async function setOffer(items: number[], gold: number) {
  if (!trade.current) return;
  const t = await call('trade_set', { p_trade: trade.current.id, p_items: items, p_gold: Math.max(0, Math.floor(gold || 0)) });
  if (t) trade.current = t;
}
export async function setGoods(goods: Record<string, number>) {
  if (!trade.current) return;
  const t = await call('trade_set_goods', { p_trade: trade.current.id, p_goods: goods });
  if (t) trade.current = t;
}
export async function acceptTrade() {
  if (!trade.current) return;
  const t = await call('trade_accept', { p_trade: trade.current.id });
  if (t) {
    trade.current = t.status === 'open' ? t : null;
    if (t.status === 'done') {
      lastDone = t.id;
      toast(`Trade with ${t.other.name} done.`);
      trade.open = false;
      await refresh();
    }
  }
}
export async function cancelTrade() {
  if (!trade.current) return;
  const id = trade.current.id;
  if ((await call('trade_cancel', { p_trade: id })) !== undefined) {
    lastDone = id;
    trade.current = null;
    trade.open = false;
  }
}
