// v0.42.1: what the other side of a trade changed since you last looked at their offer: pieces put in or taken back, goods, gold. The window
// (TradeWindow.svelte) says it in words, so that nobody accepts an offer that is not the one they saw. Plain data, no words, no state.
export interface OfferLook { id: number; gold: number; items: [id: number, name: string][]; goods: [key: string, name: string, qty: number][] }
export type OfferChange =
  | { k: 'in'; name: string }
  | { k: 'out'; name: string }
  | { k: 'gold'; from: number; to: number }
  | { k: 'qty'; name: string; from: number; to: number };   // from 0: put in, to 0: taken back

/** Whether an offer has nothing in it. */
export const emptyOffer = (o: OfferLook): boolean => !o.gold && !o.items.length && !o.goods.length;
export function offerChanges(was: OfferLook, now: OfferLook): OfferChange[] {
  if (was.id !== now.id) return [];
  const out: OfferChange[] = [];
  for (const [id, name] of now.items) if (!was.items.some(([i]) => i === id)) out.push({ k: 'in', name });
  for (const [id, name] of was.items) if (!now.items.some(([i]) => i === id)) out.push({ k: 'out', name });
  if (now.gold !== was.gold) out.push({ k: 'gold', from: was.gold, to: now.gold });
  const keys = [...new Set([...was.goods, ...now.goods].map(([k]) => k))];
  for (const k of keys) {
    const a = was.goods.find(([i]) => i === k), b = now.goods.find(([i]) => i === k);
    if ((a?.[2] ?? 0) !== (b?.[2] ?? 0)) out.push({ k: 'qty', name: (b ?? a)![1], from: a?.[2] ?? 0, to: b?.[2] ?? 0 });
  }
  return out;
}
