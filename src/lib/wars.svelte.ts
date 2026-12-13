// v0.20.6: the endless kingdom wars: fronts, war meters and war contracts.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';
import { errText } from './logtext.svelte';

export interface WarLand { id: string; name: string; side: string; level: number }
export interface WarFront {
  id: string;
  a: string;
  b: string;
  name: string;
  why: string;
  /** -100..100: plus means side a is winning. At 100 a land flips. */
  meter: number;
  ticked_at: string | null;
  mine: boolean;
  /** v0.20.9: may take a contract here (own fronts; Ashcross: every front). Older servers: use mine. */
  can_take?: boolean;
  lands: WarLand[];
}
export interface WarFlip { front: string; region: string; name: string | null; from: string; to: string; at: string }
/** v0.21.9: kind 'supply' = food delivered to the front's lands (need is food), else monsters slain. */
export interface WarContract { front: string; need: number; done: number; reward: number; expires_at: string; kind?: 'kill' | 'supply' }
export interface WarBoard {
  side: string | null;
  at_capital: boolean;
  capital: string | null;
  need: number;
  /** v0.21.9: food a supply contract asks for. */
  supply_need?: number;
  reward: number;
  fronts: WarFront[];
  flips: WarFlip[];
  contract: WarContract | null;
  next_tick: string;
}

export const wars = $state<{ open: boolean; board: WarBoard | null }>({ open: false, board: null });

export async function loadWars() {
  const { data, error } = await supabase.rpc('war_board');
  if (error) {
    toast(errText(error), 'error');
    return;
  }
  wars.board = data as WarBoard;
}
export function openWars() {
  wars.open = true;
  void loadWars();
}
export async function takeContract(front: string, kind: 'kill' | 'supply' = 'kill') {
  if ((await act('war_take', { p_front: front, p_kind: kind }, false)) !== null) {
    toast(kind === 'supply'
      ? 'Supply contract taken. Deliver food in that front\'s lands within 24 hours.'
      : 'War contract taken. Defeat monsters in that front\'s lands within 24 hours.');
    await loadWars();
  }
}
export async function dropContract() {
  if ((await act('war_drop', {}, false)) !== null) await loadWars();
}
