// v0.42.3: wanted goods (migration 0343). Heroes, and the quartermasters of the capitals, ask for materials: how many, and the gold for one. The gold of an
// order is set aside when it is posted; whoever sells into it is paid at once, and the goods go by cart to the city of the order.
// The list is asked for when its page opens and after a deal, never on a timer.
import { act } from './game.svelte';
import { __t } from './i18n/index.svelte';
import { loadInto, trouble } from './loading.svelte';
import { num } from './num';
import { supabase } from './supabase';
import { matMarket, searchFor, type AhScope } from './city.svelte';

export interface WantOrder {
  id: number;
  resource_id: string;
  name: string;
  kind: string;
  tier: number;
  /** What the Junk Dealer pays for one. */
  value: number;
  qty: number;
  filled: number;
  /** Still missing. */
  left: number;
  /** Gold for one. */
  price: number;
  /** Your own order: the gold that still lies with it. */
  kept: number;
  /** Your own order: how much of `kept` is for the city's tax. */
  tax?: number;
  /** The hero who asks; null for a quartermaster. */
  buyer_name: string | null;
  /** The side whose quartermaster asks. */
  crown: string | null;
  mine: boolean;
  city: string;
  city_name: string;
  scope: AhScope;
  status: 'open' | 'done' | 'cancelled' | 'expired';
  expires_at: string;
  closed_at: string | null;
}
export interface WantQuery { search: string; kind: string; tier: number; sort: string; page: number }

export const wanted = $state({ orders: [] as WantOrder[], mine: [] as WantOrder[], max: 5, days: 7, asking: false, ready: false });
/** Orders that take one of the five places: open ones, and those with gold in them that no longer fitted into the purse. Until the list has been asked
 *  for, the number comes with your own stacks of materials. */
export const wantOpen = () => (wanted.ready ? wanted.mine.filter((o) => o.status === 'open' || o.kept > 0).length : matMarket.wants.open);
/** Orders that are over and still hold gold for you. */
export const wantWaits = () => (wanted.ready ? wanted.mine.filter((o) => o.status !== 'open' && o.kept > 0).length : matMarket.wants.waits);

let last: WantQuery = { search: '', kind: '', tier: 0, sort: 'have', page: 0 }, asked = 0;
export async function loadWanted(q: WantQuery = last) {
  last = q;
  const my = ++asked;            // answers can cross; only the newest question's is shown
  const done = () => { if (my === asked) wanted.asking = false; };
  wanted.asking = true;
  trouble.want_list = null;
  await loadInto<{ orders: WantOrder[]; mine: WantOrder[]; max: number; days: number }>('want_list', (d) => {
    if (my === asked) Object.assign(wanted, { orders: d.orders ?? [], mine: d.mine ?? [], max: d.max, days: d.days, ready: true });
    done();
  }, { refused: done, args: { p_search: searchFor(q.search), p_kind: q.kind || null, p_tier: q.tier || null, p_sort: q.sort, p_page: q.page } });
}

/** Who asks for one material (the Item database): asked once in five minutes for each. */
const looks = new Map<string, { at: number; list: Promise<WantOrder[]> }>();
export function wantedOf(res: string): Promise<WantOrder[]> {
  const old = looks.get(res);
  if (old && Date.now() - old.at < 300_000) return old.list;
  const list = Promise.resolve(supabase.rpc('want_list', { p_res: res, p_sort: 'dear' })).then(({ data }) => ((data as { orders?: WantOrder[] } | null)?.orders ?? []), () => []);
  looks.set(res, { at: Date.now(), list });
  return list;
}

const deal = <T>(fn: string, args: Record<string, unknown>, ok: (r: T) => string) => {
  looks.clear();
  return act<T>(fn, args, true, { ok, also: [() => loadWanted(), 'want_list'] });
};
export const postWanted = (res: string, qty: number, price: number, scope: AhScope) =>
  deal<{ kept: number; fee: number }>('want_post', { p_res: res, p_qty: qty, p_price: price, p_scope: scope }, (r) => __t('Set aside: {0} gold. The goods will come to you by post.', [num(r.kept)]));
export const sellWanted = (o: WantOrder, qty: number) =>
  deal<WantOrder & { sold: number; paid: number }>('want_sell', { p_order: o.id, p_qty: qty }, (r) => (r.crown
    ? __t('Sold {0} × {1} for {2} gold.', [num(r.sold), r.name, num(r.paid)])
    : __t('Sold {0} × {1} for {2} gold. It goes by cart to {3}.', [num(r.sold), r.name, num(r.paid), r.city_name])));
export const cancelWanted = (o: WantOrder) =>
  deal<{ back: number }>('want_cancel', { p_order: o.id }, (r) => __t('{0} gold is back in your purse.', [num(r.back)]));
