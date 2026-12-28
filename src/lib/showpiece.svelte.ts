// v0.42.3: a piece of your own in the chat (0340). `waiting` lies beside the message box until the line is sent; `card` is the picture behind a line,
// fetched when somebody taps the name in it. The window is ShownPiece.svelte.
import { chat, MOD_CHANNEL, openChannel, type Channel } from './chat.svelte';
import { game, toast } from './game.svelte';
import { guild } from './guild.svelte';
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import type { ChatMessage, InventoryEntry } from './types';

export interface Shown { author: string; item: InventoryEntry }
export const show = $state<{ waiting: { id: number; name: string; rarity: string } | null; /** counts the taps on "Show in the chat": App opens the chat */ asked: number; card: Shown | null; busy: number | null }>({ waiting: null, asked: 0, card: null, busy: null });

/** Puts a piece of the hero's beside the message box. The channel that is open takes it, unless nobody could read it there. */
export function showPiece(e: InventoryEntry) {
  show.waiting = { id: e.id, name: e.name ?? e.item.name, rarity: e.rarity ?? e.item.rarity };
  const c = chat.channel;
  if (!MOD_CHANNEL[c] || (c === 'guild' && !guild.mine?.guild) || (c === 'party' && !game.party?.party)) openChannel('global');
  show.asked++;
}

/** The card of the piece in this line, as it was when the line was sent. */
export async function openShown(ch: Channel, m: ChatMessage) {
  if (show.busy !== null || !MOD_CHANNEL[ch]) return;
  show.busy = m.id;
  try {
    const { data, error } = await supabase.rpc('chat_item', { p_channel: MOD_CHANNEL[ch], p_line: m.id });
    if (error || !data) toast(errText(error), 'error');
    else show.card = { author: m.author, item: { ...(data as InventoryEntry), id: 0 } };
  } finally { show.busy = null; }
}

/** A line of nothing but the piece: old clients read its name in the text, here the chip says it. */
export const wordsOf = (m: ChatMessage): string => (m.shown && m.body === `[${m.shown.n}]` ? '' : m.body);
