// v0.20.1: Realtime Broadcast. The database sends chat lines and world boss news as Broadcast messages on
// private topics (see migration 0138): tv:world, tv:guild:<id>, tv:party:<id>, tv:admin, tv:me:<hero>.
// Who may listen is checked by the server once, when the channel joins. Only the database can send.
import type { RealtimeChannel } from '@supabase/supabase-js';
import { supabase } from './supabase';

type Handlers = Record<string, (payload: Record<string, unknown>) => void>;

/**
 * Listens to a private topic. `onRejoin` runs when the channel joins again after a drop (sleep, lost
 * network), so the caller can reload what it may have missed in between.
 */
export function listen(topic: string, handlers: Handlers, onRejoin?: () => void): RealtimeChannel {
  const ch = supabase.channel(topic, { config: { private: true } });
  for (const [event, fn] of Object.entries(handlers)) {
    // The database wraps each message as {d: ...} (see rt_send in migration 0138).
    ch.on('broadcast', { event }, (m) => fn(((m.payload as { d?: unknown } | undefined)?.d ?? {}) as Record<string, unknown>));
  }
  let joined = false;
  const go = () =>
    ch.subscribe((status, err) => {
      // Not allowed (left the guild or party, no longer an admin): stop asking. A channel that keeps
      // retrying a refused join also stalls the player's other channels on the same connection.
      if (status === 'CHANNEL_ERROR' && /unauthori[sz]ed|permission/i.test(err?.message ?? '')) {
        void supabase.removeChannel(ch);
        return;
      }
      if (status !== 'SUBSCRIBED') return;
      if (joined) onRejoin?.();
      joined = true;
    });
  // Private topics need the player's token; make sure Realtime has the current one first.
  void supabase.realtime.setAuth().then(go, go);
  return ch;
}

export function unlisten(ch: RealtimeChannel | null) {
  if (ch) void supabase.removeChannel(ch);
}

/**
 * v0.39.8: runs `load` when rows of `table` change (once a second at most), and when changes may have been missed: the
 * connection came back, or the page was hidden for more than a minute. Returns the way to stop.
 */
export function watchTable(table: string, load: () => unknown): () => void {
  let soon: ReturnType<typeof setTimeout> | null = null, joined = false, hiddenAt = 0;
  const look = () => { soon ??= setTimeout(() => { soon = null; void load(); }, 1000); };
  const ch = supabase
    .channel(table)
    .on('postgres_changes', { event: '*', schema: 'public', table }, look)
    .subscribe((status) => {
      if (status !== 'SUBSCRIBED') return;
      if (joined) look();
      joined = true;
    });
  const vis = () => {
    if (document.hidden) hiddenAt = Date.now();
    else if (hiddenAt && Date.now() - hiddenAt > 60_000) look();
  };
  document.addEventListener('visibilitychange', vis);
  return () => {
    if (soon) clearTimeout(soon);
    document.removeEventListener('visibilitychange', vis);
    void supabase.removeChannel(ch);
  };
}
