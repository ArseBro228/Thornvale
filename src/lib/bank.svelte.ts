// v0.37.5: the bank: an account, a vault that opens in every city, deposits and loans. Everything comes in one answer, bank_state().
import { supabase } from './supabase';
import { act, serverNow } from './game.svelte';
import { dateLocale } from './i18n/index.svelte';
import type { InventoryEntry } from './types';

export interface BankTerm { days: number; /** the interest a deposit earns, null = not offered */ deposit: number | null; /** what a loan costs */ loan: number | null }
export interface BankVault { grade: number; name: string; gold: number; items: number; goods: number }
export interface BankCredit { credit: number; name: string; /** what this hero may borrow at their level */ limit: number }
export interface BankDeposit { id: number; amount: number; days: number; rate: number; until: string }
export interface BankLoan {
  amount: number; rate: number; days: number; at: string; due: string; paid: number; /** what it takes to pay it back now */ owed: number;
  /** not paid in time: `owed` stands still, and the bank keeps a part of all gold */ late: boolean; /** the houses stand behind it */ backed: boolean;
}
export interface BankState {
  gold: number; terms: BankTerm[]; deposits: BankDeposit[]; deposit_cap: number; deposit_max: number;
  vaults: BankVault[]; /** 0 = none yet */ vault: number; items: InventoryEntry[]; goods: Record<string, number>;
  credits: BankCredit[]; credit: number; /** what the hero's houses would bring */ house: number; loan: BankLoan | null;
  rules: { level: number; fee: number; keep: number; days: number; part: number };
}

let raw = $state.raw<BankState | null>(null);
export const bank = {
  get state(): BankState | null { return raw; },
};
export async function loadBank() {
  const { data, error } = await supabase.rpc('bank_state');
  raw = error ? null : ((data ?? null) as BankState | null);
}
/** An act at the counter, then a fresh look at the books. */
async function run<T>(fn: string, args?: Record<string, unknown>): Promise<T | null> {
  const r = await act<T>(fn, args);
  await loadBank();
  return r;
}
/** Null: everything. */
export const putGold = (gold: number | null) => run<number>('bank_put', { p_gold: gold });
export const takeGold = (gold: number | null) => run<number>('bank_take', { p_gold: gold });
export const openDeposit = (gold: number, days: number) => run<number>('bank_lock', { p_gold: gold, p_days: days });
export const closeDeposit = (id: number) => run<number>('bank_unlock', { p_id: id });
export const borrow = (gold: number, days: number) => run<number>('bank_borrow', { p_gold: gold, p_days: days });
export const repay = (gold: number | null) => run<number>('bank_repay', { p_gold: gold });
export const buyVault = () => run<number>('bank_vault_buy');
export const storeVault = (items: number[], goods: Record<string, number> = {}) => run<{ items: number; goods: number }>('bank_store', { p_items: items, p_goods: goods });
export const takeVault = (items: number[], goods: Record<string, number> = {}) => run<{ items: number; goods: number }>('bank_fetch', { p_items: items, p_goods: goods });

/** Mirrors bank_owed(): what a loan costs when it is paid back after so many days. */
export const costAfter = (gold: number, t: { days: number; rate: number }, days: number) => gold + Math.ceil((gold * t.rate * Math.min(t.days, Math.max(1, Math.ceil(days)))) / t.days - 1e-9);
/** "30 Dec", or "30 Dec, 14:20" when the hour matters. */
export const bankDay = (iso: string | number, hour = false) => new Date(iso).toLocaleString(dateLocale(), { day: 'numeric', month: 'short', ...(hour ? { hour: '2-digit', minute: '2-digit' } : {}) });
export const dayIn = (days: number) => serverNow() + days * 86400000;
/** 0.03 as "3%". */
export const rate = (x: number) => `${Math.round(x * 1000) / 10}%`;
