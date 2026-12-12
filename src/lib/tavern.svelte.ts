import { trObj } from './i18n/index.svelte';
import { errText } from './logtext.svelte';
// v0.8.1: companions hired at taverns. They fight beside the hero as separate units (battles.pets).
import { supabase } from './supabase';
import { game, refresh, toast } from './game.svelte';

export type MercRole = 'fighter' | 'archer' | 'mage' | 'healer' | 'guardian';
export interface Merc {
  id: string;
  name: string;
  icon: string;
  role: MercRole;
  dmg_type: string;
  hp_share: number;
  atk_share: number;
  def_share: number;
  heal_pct: number;
  taunt: boolean;
  min_level: number;
  blurb: string;
  cost: number;
}
export interface Companion {
  id: number;
  merc_id: string;
  name: string;
  title: string;
  icon: string;
  role: MercRole;
  dmg_type: string;
  level: number;
  active: boolean;
  wins: number;
  factor: number;
  hp_share: number;
  atk_share: number;
  def_share: number;
  heal_pct: number;
  taunt: boolean;
  train_cost: number;
}
export interface TavernState {
  roster_max: number;
  active_max: number;
  mercs: Merc[];
  mine: Companion[];
}

export const ROLE_NAMES: Record<MercRole, string> = trObj({
  fighter: 'Fighter',
  archer: 'Archer',
  mage: 'Mage',
  healer: 'Healer',
  guardian: 'Guardian',
});

export const tavern = $state<{ state: TavernState | null }>({ state: null });

export async function loadTavern() {
  const { data, error } = await supabase.rpc('tavern_state');
  tavern.state = error ? null : (data as TavernState);
}

async function call(fn: string, args: Record<string, unknown>, ok: string) {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    toast(typeof data === 'string' ? ok.replace('{}', data) : ok);
    await Promise.all([refresh(), loadTavern()]);
    return data ?? true;
  } finally {
    game.busy = false;
  }
}

export const hire = (id: string) => call('tavern_hire', { p_merc: id }, '{} joins you.');
export const trainCompanion = (c: Companion) => call('companion_train', { p_id: c.id }, `${c.name} trained.`);
export const setActive = (c: Companion, on: boolean) =>
  call('companion_set_active', { p_id: c.id, p_active: on }, on ? `${c.name} fights beside you.` : `${c.name} waits at the tavern.`);
export const dismiss = (c: Companion) => call('companion_dismiss', { p_id: c.id }, `${c.name} leaves.`);

/** Share of the hero's stat this companion has now, as a whole percent. */
export const share = (v: number, factor = 1) => Math.round(Number(v) * Number(factor) * 100);
