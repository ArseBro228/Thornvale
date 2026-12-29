// v0.18.1: auto-dismantle settings, shared by the status strip on the bag, the settings sheet and
// the Auto-Battle summary. Everything in the sheet saves at once (with a short Undo), except a rule
// being edited, which goes live on "Save rule".
import { supabase } from './supabase';
import { errText } from './logtext.svelte';
import { game, patchMe, toast } from './game.svelte';
import { __t, i18n } from './i18n/index.svelte';
import { RARITY_LABEL, SLOT_LABEL, type AutoSalvage, type SalvageRule } from './types';
import { asSimple, JOIN, LADDER, rarityWords, ruleParts, ruleSentence as sentence, SIMPLE_BELOW } from './salvagerules';
export { ARMOR, asSimple, fromSimple, LADDER, QUALS, RARS, rarityWords, SIMPLE_BELOW, SLOTS, type SimpleCfg } from './salvagerules';

JOIN.or = (a, b) => __t('{0} or {1}', [a, b]);
JOIN.to = (a, b) => __t('{0} to {1}', [a, b]);
const slotName = (s: string) => SLOT_LABEL[s as keyof typeof SLOT_LABEL] ?? s;
/** A rule in words, with the game's names for slots. */
export const ruleSentence = (r: SalvageRule, wtypeName?: (id: string) => string) =>
  i18n.lang === 'en' ? sentence(r, wtypeName, slotName) : __t('Dismantle: {0}.', [ruleParts(r, wtypeName, slotName).join(' · ')]);
/** A short name for a rule that got none. */
export const ruleName = (r: SalvageRule, wtypeName?: (id: string) => string) =>
  (i18n.lang === 'en' ? sentence(r, wtypeName, slotName).replace(/^Dismantle /, '').replace(/\.$/, '') : ruleParts(r, wtypeName, slotName).join(' · ')).slice(0, 30);

export const DEFAULT_SALVAGE: AutoSalvage = { on: false, keep: { enchanted: true, min_rarity: 'epic', better: true }, rules: [] };
/** What the rules would do to one bag item: dismantled by a rule, or kept and why. */
export interface Verdict { id: number; rule?: string; keep?: string }
export const KEEP_WHY: Record<string, string> = {
  locked: __t('locked'), worn: __t('worn'), 'no rules': 'no rules yet', 'no rule matched': 'no rule matches',
  rarity: 'protected rarity', enchanted: __t('enchanted'), tempered: __t('tempered'), hearted: 'has a heart', better: 'possible upgrade', 'empty slot': 'fills an empty slot',
  'bonus lines': 'many bonus lines', 'bonus kind': 'has a bonus you keep', spikes: 'has Spikes', 'cannot be dismantled': "can't be dismantled", tool: __t('a tool'),
};

const clone = <T,>(x: T): T => JSON.parse(JSON.stringify(x));
export const salv = $state({
  open: false,
  cfg: clone(DEFAULT_SALVAGE) as AutoSalvage,
  verdicts: null as Verdict[] | null,
  /** The bag check failed (e.g. the server is older than the client). */
  failed: false,
  saving: false,
  /** The settings before the last save, for Undo, and what changed in the bag because of it. */
  undo: null as { cfg: AutoSalvage; note: string; at: number } | null,
});

/** Opens the sheet with the hero's saved settings. */
export function openSalvage() {
  salv.cfg = clone(game.me?.auto_salvage ?? DEFAULT_SALVAGE);
  salv.undo = null;
  salv.verdicts = null;
  salv.open = true;
  void explain();
}

let explainSeq = 0;
export async function explain(cfg?: AutoSalvage): Promise<Verdict[] | null> {
  const seq = ++explainSeq;
  const { data, error } = await supabase.rpc('auto_salvage_explain', { p_cfg: cfg ?? salv.cfg });
  if (error) {
    if (!cfg) salv.failed = true;
    return null;
  }
  if (!cfg) salv.failed = false;
  const v = data as Verdict[];
  if (!cfg && seq === explainSeq) salv.verdicts = v;
  return v;
}

const goes = (v: Verdict[] | null) => (v ?? []).filter((x) => x.rule).length;

let undoTimer: ReturnType<typeof setTimeout> | undefined;
/** Saves new settings at once. Returns false (and keeps the old ones) when the server refuses. */
export async function saveSalvage(next: AutoSalvage, what = __t('Saved')): Promise<boolean> {
  const before = clone(salv.cfg);
  const beforeGo = goes(salv.verdicts);
  salv.cfg = clone(next);
  salv.saving = true;
  const { error } = await supabase.rpc('set_auto_salvage', { p_cfg: next });
  salv.saving = false;
  if (error) {
    salv.cfg = before;
    toast(errText(error), 'error');
    return false;
  }
  patchMe({ auto_salvage: clone(next) });
  const v = await explain();
  const d = goes(v) - beforeGo;
  const note = d > 0 ? `${d} more bag item${d === 1 ? '' : 's'} would be dismantled` : d < 0 ? `${-d} fewer bag item${d === -1 ? '' : 's'} would be dismantled` : '';
  salv.undo = { cfg: before, note: [what, note].filter(Boolean).join(' · '), at: Date.now() };
  clearTimeout(undoTimer);
  undoTimer = setTimeout(() => (salv.undo = null), 6000);
  return true;
}
export async function undoSalvage() {
  const u = salv.undo;
  if (!u) return;
  salv.undo = null;
  await saveSalvage(u.cfg, __t('Undone'));
  salv.undo = null;
}

/** "Junk & Common · protects Epic+" for the status strip. */
export function stripText(c: AutoSalvage): string {
  const s = asSimple(c);
  const on = c.rules.filter((r) => r.on !== false).length;
  let what: string;
  if (!c.rules.length) what = 'no rules yet';
  else if (s?.upto) what = `${rarityWords(LADDER.slice(0, LADDER.indexOf(s.upto) + 1))}${s.plain ? ', plain' : ''}${s.low ? `, ${SIMPLE_BELOW}+ lv below` : ''}`;
  else what = `${on} rule${on === 1 ? '' : 's'}`;
  const prot = c.keep.min_rarity ? ` · protects ${RARITY_LABEL[c.keep.min_rarity]}+` : ' · no rarity protection';
  return what + prot;
}
