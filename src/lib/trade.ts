// v0.26.6: trade posts and the price ledger (server: 0198_trade_posts.sql).
export type TradeGroup = 'farm' | 'beast' | 'sea' | 'mine' | 'timber' | 'herbal' | 'craft' | 'drink' | 'fuel' | 'luxury';
export const TRADE_GROUP: Record<string, string> = {
  farm: 'farm goods', beast: 'hides and meat', sea: 'fish and salt', mine: 'ore and metal', timber: 'timber',
  herbal: 'herbs and medicine', craft: 'crafted wares', drink: 'ale and wine', fuel: 'coal and oil', luxury: 'luxuries',
};
export const TRADE_SIZE: Record<string, string> = { hamlet: 'Hamlet', village: 'Village', town: 'Market town', city: 'City market' };
export interface TradeGood {
  id: string; name: string; kind: string; tier: number; grp: TradeGroup; rel: 'makes' | 'needs' | 'other';
  value: number; ask: number; bid: number; stock: number; have: number;
  /** v0.26.7: this kingdom's price level and the world events' factor for the good's group. */
  nat?: number; ev?: number;
}
export interface TradeBoard {
  zone: string; name: string; size: string; land: string; side: string; makes: TradeGroup[]; needs: TradeGroup[];
  free: number; spread: number; goods: TradeGood[];
  /** v0.26.7: events on this post, its land or its crown. */
  events?: TradeEvent[];
}
export interface TradeSeen { zone: string; name: string; region: string; seen_at: string; prices: Record<string, [number, number]> }

// v0.26.7: world events and kingdom prices (server: 0199_world_events.sql).
export interface TradeEvent {
  id: number; kind: string; name: string; icon: string; blurb: string; scope: 'post' | 'land' | 'nation'; natural: boolean;
  zone: string | null; region: string | null; side: string | null; place: string;
  /** Goods group -> price factor (at this event's strength). */
  effects: Record<string, number>; starts_at: string; ends_at: string;
}
export interface TradeNews {
  now: string; events: TradeEvent[]; past: TradeEvent[];
  nation: { side: string; grp: TradeGroup; mult: number; base: number }[]; moved_at: string | null;
}
/** "farm goods +80%", "fish and salt −45%". */
export function effectLine(effects: Record<string, number>): string[] {
  return Object.entries(effects)
    .sort((a, b) => Math.abs(b[1] - 1) - Math.abs(a[1] - 1))
    .map(([g, m]) => `${TRADE_GROUP[g] ?? g} ${m >= 1 ? '+' : '−'}${Math.round(Math.abs(m - 1) * 100)}%`);
}
