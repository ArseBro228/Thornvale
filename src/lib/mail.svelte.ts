// v0.19.8: mail. Letters (read anywhere) and parcels (collected at the post the sender picked).
// Everything is decided on the server (mail_*); this keeps the last answer and a cheap unread count.
import { supabase } from './supabase';
import { game, toast, refresh } from './game.svelte';
import { errText } from './logtext.svelte';
import { __t } from './i18n/index.svelte';
import type { InventoryEntry } from './types';

export interface Post { id: string; name: string; region: string; region_name: string }
export interface Letter {
  id: number;
  from: string;
  from_id: string | null;
  to: string;
  to_id: string;
  subject: string;
  body: string;
  gold: number;
  parcel: boolean;
  items: InventoryEntry[];
  res: { id: string; name: string; tier: number; qty: number; quality?: number | null; name_parts?: { adj: string; ing: string; noun: string } | null }[];
  post: string | null;
  post_name: string | null;
  sent_at: string;
  arrives_at: string;
  arrived: boolean;
  read: boolean;
  collected: boolean;
  returned: boolean;
  expires_at: string | null;
  mine: boolean;
}

export const mail = $state({
  loaded: false,
  here: null as { id: string; name: string } | null,
  posts: [] as Post[],
  inbox: [] as Letter[],
  sent: [] as Letter[],
  sentToday: 0,
  dailyMax: 30,
  maxStacks: 6,
  letterFee: 5,
  stackFee: 2,
  parcelBaseFee: 10,
  keepDays: 14,
  unread: 0,
  /** Who the compose form should open for (set from the Friends list). */
  composeTo: '' as string,
  /** Open on an empty letter (the next step card asks for one). */
  write: false,
  /** Which half of the Social tab is showing. */
  social: 'friends' as 'friends' | 'mail',
});

export async function loadMail() {
  if (!game.me) return;
  const { data, error } = await supabase.rpc('mail_state');
  if (error || !data) return;
  mail.here = data.here ?? null;
  mail.posts = data.posts ?? [];
  mail.inbox = data.inbox ?? [];
  mail.sent = data.sent ?? [];
  mail.sentToday = data.sent_today ?? 0;
  mail.dailyMax = data.daily_max ?? 30;
  mail.maxStacks = data.max_stacks ?? 6;
  mail.letterFee = data.letter_fee ?? 5;
  mail.stackFee = data.stack_fee ?? 2;
  mail.parcelBaseFee = data.parcel_base_fee ?? 10;
  mail.keepDays = data.keep_days ?? 14;
  mail.unread = mail.inbox.filter(needsLook).length;
  mail.loaded = true;
}

/** Cheap poll for the tab dot. */
export async function countMail() {
  if (!game.me) return;
  const { data, error } = await supabase.rpc('mail_count');
  if (error) return false;
  if (typeof data === 'number') mail.unread = data;
}

export const needsLook = (m: Letter) => !m.read || (m.parcel && !m.collected);

async function call(fn: string, args: Record<string, unknown>, ok?: string, reloadHero = false): Promise<boolean> {
  game.busy = true;
  try {
    const { error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return false;
    }
    if (ok) toast(ok);
    if (reloadHero) await refresh();
    await loadMail();
    return true;
  } finally {
    game.busy = false;
  }
}

export interface Outgoing {
  to: string;
  subject: string;
  body: string;
  post: string | null;
  items: number[];
  res: Record<string, number>;
  gold: number;
}

export function postage(o: Pick<Outgoing, 'items' | 'res' | 'gold'>): { parcel: boolean; stacks: number; fee: number } {
  const stacks = o.items.length + Object.values(o.res).filter((n) => n > 0).length;
  const parcel = stacks > 0 || o.gold > 0;
  return { parcel, stacks, fee: parcel ? mail.parcelBaseFee + mail.stackFee * stacks : mail.letterFee };
}

export function sendMail(o: Outgoing) {
  const { parcel } = postage(o);
  return call('mail_send', {
    p_to: o.to.trim(), p_subject: o.subject, p_body: o.body, p_post: parcel ? o.post : null,
    p_items: o.items, p_res: Object.fromEntries(Object.entries(o.res).filter(([, n]) => n > 0)), p_gold: o.gold,
  }, parcel ? __t('Parcel sent to {0}.', [o.to.trim()]) : __t('Letter sent to {0}.', [o.to.trim()]), true);
}

export async function readMail(m: Letter) {
  if (m.read || !m.mine) return;
  m.read = true;
  await supabase.rpc('mail_read', { p_id: m.id });
  mail.unread = mail.inbox.filter(needsLook).length;
}
export const collectMail = (m: Letter) => call('mail_collect', { p_id: m.id }, __t('Parcel collected.'), true);
export const returnMail = (m: Letter) => call('mail_return', { p_id: m.id }, __t('The parcel is on its way back to {0}.', [m.from]));
export const deleteMail = (m: Letter) => call('mail_delete', { p_id: m.id });
