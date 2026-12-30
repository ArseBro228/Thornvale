// v0.13.1: trading between two heroes standing in the same place (see 0085).
import { supabase } from './supabase';
import { errText } from './logtext.svelte';
import { errorCode } from './textcodes';
import { ownLine } from './chat.svelte';
import { __t } from './i18n/index.svelte';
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
  /** v0.39.6: names the whole offer as it lies there now; "accept" says which one the player saw. */
  stamp?: string;
  /** v0.39.6: trade_accept did not count, and why (the offer had changed) */
  refused?: { message: string; details: string };
  updated_at: string;
  expires_at: string;
}
/** v0.32.7: a stack of goods in a trade; key is the resource id or 'dish:<id>' (as in a mail parcel). */
export interface TradeGood {
  key: string; kind: 'res' | 'dish' | 'ammo'; id: string | number; name: string; tier: number; qty: number;
  rkind?: string; value?: number; name_parts?: { adj: string; ing: string; noun: string }; drink?: boolean; quality?: number;
}
export interface TradeOffer { id: number; from: string; level: number; created_at: string }

export const trade = $state({
  current: null as Trade | null,
  offers: [] as TradeOffer[],
  /** v0.42.0: offers whose card went by without an answer. They stand on the server for a while longer: see passTrade. */
  passed: [] as number[],
  open: false,
  /** v0.18.0: the last refusal (e.g. a full bag), shown inside the trade window where it can't be missed. */
  error: null as string | null,
  /** v0.40.3: that refusal is about a full bag (by its code: the words are in the player's language). */
  bagFull: false,
  /** v0.39.6: Accept rests until this moment (ms): their offer has just changed, and a thumb may already be on its way. */
  restUntil: 0,
});
const REST = 2000;

/** What the other side offers, as one text (their gold, pieces and goods). */
const theirs = (t: Trade) => JSON.stringify([t.id, t.their_gold, t.their_items, t.their_goods ?? []]);
/** Every new state of the trade goes through here: a changed offer of the other side lets Accept rest for a moment. */
function show(t: Trade | null) {
  const was = trade.current;
  if (t && (!was || theirs(was) !== theirs(t))) trade.restUntil = Date.now() + REST;
  trade.current = t;
}

function refuse(e: unknown) {
  trade.error = errText(e);
  trade.bagFull = errorCode(e) === 'e_bag_too_full';
}

let lastDone = 0;

export async function loadTrade() {
  if (!game.me) return;
  const { data, error } = await supabase.rpc('trade_state');
  if (error || !data) return;
  const before = trade.current;
  show(data.trade as Trade | null);
  // Any change to the offer makes an old refusal stale. It also brings back a window that was put away: until then it stays away (v0.42.5).
  if (before?.updated_at !== trade.current?.updated_at || before?.joined !== trade.current?.joined) { trade.error = null; trade.open = !!trade.current; }
  trade.offers = (data.offers ?? []) as TradeOffer[];
  const r = data.recent as { id: number; status: string; other: string } | null;
  if (r && r.id !== lastDone && before && before.id === r.id) {
    lastDone = r.id;
    toast(r.status === 'done' ? `Trade with ${r.other} done.` : `The trade with ${r.other} was called off.`);
    if (r.status === 'done') await refresh();
  }
}

async function call(fn: string, args: Record<string, unknown>): Promise<Trade | null | undefined> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      // The trade window covers the screen, so the reason also shows inside it.
      if (trade.current && trade.open) refuse(error);
      else toast(errText(error), 'error');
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
    show(t);
    trade.open = true;
    if (!t.joined) toast(`Trade request sent to ${name}. The window opens for both of you once they accept.`);
  }
}
/** Nobody answered the card of an offer: it goes, and a line in the chat says how to answer it still (trade_open joins their trade). */
export function passTrade(o: TradeOffer) {
  trade.passed = [...trade.passed, o.id];
  ownLine(__t('{0} asked you to trade. To answer, find them under Here now and choose Trade.', [o.from]));
}
export async function answerTrade(id: number, yes: boolean) {
  const t = await call('trade_answer', { p_trade: id, p_yes: yes });
  if (t !== undefined) {
    trade.offers = trade.offers.filter((o) => o.id !== id);
    if (t) {
      show(t);
      trade.open = true;
    }
  }
}
export async function setOffer(items: number[], gold: number) {
  if (!trade.current) return;
  const t = await call('trade_set', { p_trade: trade.current.id, p_items: items, p_gold: Math.max(0, Math.floor(gold || 0)) });
  if (t) show(t);
}
export async function setGoods(goods: Record<string, number>) {
  if (!trade.current) return;
  const t = await call('trade_set_goods', { p_trade: trade.current.id, p_goods: goods });
  if (t) show(t);
}
export async function acceptTrade() {
  if (!trade.current || Date.now() < trade.restUntil) return;
  const { id, stamp } = trade.current;
  // An older server does not know stamps (and has no such argument): it gets the call it knows.
  const t = await call('trade_accept', stamp ? { p_trade: id, p_seen: stamp } : { p_trade: id });
  if (t === undefined) { const why = trade.error; await loadTrade(); trade.error ??= why; }
  if (t) {
    show(t.status === 'open' ? t : null);
    if (t.refused) refuse(t.refused);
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
