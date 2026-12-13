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
