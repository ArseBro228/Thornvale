// v0.26.7: the World news: live world events and kingdom prices, loaded at most every few minutes.
import { plural } from './i18n/index.svelte';
import { serverNow } from './game.svelte';
import { supabase } from './supabase';
import type { TradeEvent, TradeNews } from './trade';

export const news = $state<{ open: boolean; data: TradeNews | null; at: number }>({ open: false, data: null, at: 0 });

export async function loadNews(force = false) {
  if (!force && news.data && Date.now() - news.at < 5 * 60_000) return;
  news.at = Date.now();
  const { data, error } = await supabase.rpc('trade_news');
  if (!error && data) news.data = data as TradeNews;
}

/** Live events on a land: its own and those on its trade posts (crown-wide ones are left to the board). */
export function eventsIn(region: string): TradeEvent[] {
  return (news.data?.events ?? []).filter((e) => e.scope !== 'nation' && e.region === region);
}

export function endsIn(iso: string): string {
  const h = Math.max(0, (new Date(iso).getTime() - serverNow()) / 3_600_000);
  return h < 1 ? 'less than an hour' : h < 48 ? `${Math.round(h)} h` : plural(Math.round(h / 24), 'day', 'days');
}
