// The Briar King, for whoever looks at him: his page asks boss_now() once, hears of strikes on the topic tv:boss as long as it is open, and asks
// again with every heartbeat. Nobody else hears of him. The rules are on the server (migrations 0308 and 0327).
import { untrack } from 'svelte';
import { city } from './city.svelte';
import { act, game, refresh, serverNow } from './game.svelte';
import { __t, trData } from './i18n/index.svelte';
import { loadInto } from './loading.svelte';
import { onBeat } from './pulse';
import { listen, unlisten } from './realtime';

export interface KingRow { character_id: string; name: string; damage: number; hits: number }
/** The King's Night that is on or comes next, and what its chest would hold for this hero now. */
export interface KingNight { starts_at: string; ends_at: string; falls: number; /** this hero's strikes */ hits: number; /** so many earn the chest */ need: number;
  gold: number; xp: number; /** chance of a rare piece, 0 to 1 */ piece: number; cipher: boolean; /** from so many falls on */ cipher_from: number }
export interface KingPast { ends_at: string; falls: number; hits: number; chest: { gold: number; xp: number; item: string | null; cipher: number } | null }
export interface KingNow {
  name: string; level: number; hp: number; max_hp: number; generation: number; spawned_at: string;
  /** The twenty who hurt him most since he woke, and what everybody did together. */
  board: KingRow[]; all: number;
  /** Gold and XP of a fall for one strike, and for all the damage alone. */
  least: [number, number]; most: [number, number];
  /** What this hero did, and what his fall would pay them now. */
  mine: { damage: number; hits: number; xp: number; gold: number } | null;
  night: KingNight | null;
  /** The last night, for some days. */
  past: KingPast | null;
}
interface Told { hp: number; max_hp: number; generation: number; falls: number | null; all: number; rows: KingRow[] }

export const king = $state<{ now: KingNow | null }>({ now: null });
export const loadKing = () => loadInto<KingNow>('boss_now', (d) => { king.now = d; });

/** News of his strikes. One that was sent before the last answer and comes after it changes nothing: wounds only grow. */
function told(m: Told) {
  const k = king.now;
  if (!k || m.generation < k.generation) return;
  if (m.generation > k.generation) { void loadKing(); void refresh(); return; }   // he fell: whoever wounded him has something in the journal
  const rows = new Map(k.board.map((r) => [r.character_id, r]));
  for (const r of m.rows) if (r.damage > (rows.get(r.character_id)?.damage ?? 0)) rows.set(r.character_id, r);
  king.now = {
    ...k, max_hp: m.max_hp, hp: m.max_hp === k.max_hp ? Math.min(k.hp, m.hp) : m.hp, all: Math.max(k.all, m.all),
    board: [...rows.values()].sort((a, b) => b.damage - a.damage).slice(0, 20), night: k.night && m.falls !== null ? { ...k.night, falls: Math.max(k.night.falls, m.falls) } : k.night,
  };
}

/** Looks at him from now on. Returns the way to look away. */
export function watchKing(): () => void {
  const ch = listen('tv:boss', { boss: (m) => told(m as unknown as Told) }, () => void loadKing());
  const off = onBeat(() => void loadKing());
  void loadKing();
  return () => { off(); unlisten(ch); };
}

/** From this level on a hero may strike him (attack_boss() on the server). */
export const KING_LEVEL = 3;
/** It is the hour of the King's Night. serverNow() moves with every minute, and the night begins with one. */
const hour = $derived.by(() => { const n = city.state?.king, t = serverNow(); return !!n && t >= Date.parse(n.starts_at) && t < Date.parse(n.ends_at); });
/** What this hero did in the night that is on. Null: not asked yet (a page that stays open for a week still has the last one). */
export const kingsTally = (): KingNight | null => (king.now?.night?.starts_at === city.state?.king?.starts_at ? king.now?.night ?? null : null);
/** It is his hour, and this hero has not earned the chest of the night yet: for the "Next step" card and the dot on his tab. */
export function kingWaits(): boolean {
  const t = kingsTally();
  return hour && (game.me?.character.level ?? 0) >= KING_LEVEL && !(t && t.hits >= t.need);
}
let calm = false;
/** Whoever opens the game during his hour may have struck him before: that is asked once. When it begins nobody has, so nobody asks. */
export function kingsHour() {
  if (hour && !calm) void untrack(loadKing);
  calm = !!city.state;
}

export interface KingAnswer {
  now?: KingNow; damage: number; crit: boolean; taken: number; killed: boolean;
  skill?: string | null; hits?: number; healed?: number; stunned?: boolean; shielded?: boolean;
}
/** One strike. The answer brings the king as he is now, so the bar, the board and the strikes of the night move at once; what it says stands on the button (kingSays). */
export async function strikeKing(skill?: string) {
  const r = await act<KingAnswer>('attack_boss', skill ? { p_skill: skill } : undefined);
  if (r?.now) king.now = r.now;
  return r;
}
/** The two halves of the answer: what the strike did, and what the king did. */
export function kingSays(r: KingAnswer): [string, string] {
  const dmg = r.damage.toLocaleString();
  const how = r.skill ? __t('{0} hits for {1}{2}', [trData(r.skill), dmg, (r.hits ?? 1) > 1 ? __t(' in {0} hits', [r.hits]) : '']) : __t('You hit for {0}', [dmg]);
  if (r.killed) return [__t('Final blow! {0}.', [how]), ''];
  return [`${how}${r.crit ? __t(' (critical!)') : ''}.${r.healed ? __t(' You recover {0} HP.', [r.healed.toLocaleString()]) : ''}`,
    r.stunned ? __t('The king reels and cannot answer.') : r.taken > 0 ? __t('The king lashes you for {0}{1}.', [r.taken.toLocaleString(), r.shielded ? __t(' through your shield') : '']) : r.shielded ? __t("Your shield takes the king's answer.") : __t("You slip the king's answer.")];
}
