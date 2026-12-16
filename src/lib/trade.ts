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
}
export interface TradeBoard {
  zone: string; name: string; size: string; land: string; side: string; makes: TradeGroup[]; needs: TradeGroup[];
  free: number; spread: number; goods: TradeGood[];
}
export interface TradeSeen { zone: string; name: string; region: string; seen_at: string; prices: Record<string, [number, number]> }
