// v0.16.1: notices at the top of the screen when something you started ends on its own: a crafting
// job, a gathering run, a road, Auto-Battle, a level. Worked out from the difference between two
// states, so it works whatever tab is open and after coming back to the game.
import { PROF_LABEL, profLevel, type MyState } from './types';
import { cookResultText, dishName } from './cooking.svelte';
import { oathStars } from './oath';
import { __t } from './i18n/index.svelte';
import { num } from './num';

export interface Notice { id: number; icon: string; text: string; kind: 'ok' | 'warn' | 'bad' }
export const notices = $state<{ list: Notice[] }>({ list: [] });
let seq = 0;

export function notify(icon: string, text: string, kind: Notice['kind'] = 'ok', ms = 8000): number {
  const id = ++seq;
  notices.list = [...notices.list.slice(-3), { id, icon, text, kind }];
  setTimeout(() => dismiss(id), ms);
  return id;
}
export function dismiss(id: number) {
  notices.list = notices.list.filter((n) => n.id !== id);
}

const resUsed = (s: MyState) => Object.values(s.resources ?? {}).reduce((a, b) => a + b, 0);

/** Compares the state before and after a refresh and tells the player what ended meanwhile. */
export function noticeChanges(
  prev: MyState | null,
  next: MyState | null,
  names: { zone: (id: string | null) => string; resource: (id: string) => string; skill?: (id: string) => string; hide?: (id: string) => string; oath?: (id: string) => string },
  /** The refresh follows something the player just pressed (Stop and the like need no notice). */
  byUser = false,
) {
  if (!prev || !next || prev.character.id !== next.character.id || next.catching_up || prev.catching_up) return;
  const a = prev.character, b = next.character;

  // Crafting job over.
  const cl = b.craft_last;
  if (cl && cl.at !== a.craft_last?.at) {
    if (cl.error) notify('⚒', `${cl.name}: the work came to nothing. ${cl.error}`, 'bad');
    else if (cl.cook) notify('🍲', cookResultText(dishName(cl), cl.cook), cl.cook.made ? 'ok' : 'bad');  // v0.31.9
    else {
      const parts = [`${cl.ok ?? 0} of ${cl.n} made`];
      if (cl.up) parts.push(`◆ ${cl.up} rarer than the aim`);
      if (cl.exc) parts.push(`★ ${cl.exc} exceptional`);
      if (cl.failed) parts.push(`${cl.failed} failed`);
      if (cl.saved) parts.push(`materials kept for ${cl.saved}`);
      if (cl.waiting) parts.push(`${cl.waiting} waiting for room`);
      notify('⚒', `${cl.name}: ${parts.join(', ')}.`, (cl.ok ?? 0) === 0 && (cl.failed ?? 0) > 0 ? 'bad' : cl.failed ? 'warn' : 'ok');
    }
  }

  // v0.43.1: something did not fit and was put by.
  const held = (s: MyState) => (s.bag?.waiting ?? []).reduce((n, w) => n + w.qty, 0);
  if (held(next) > held(prev)) notify('📦', __t('Not everything fitted. The rest waits and arrives by itself when you have room.'), 'warn');

  // Gathering run over (your own Stop needs no notice).
  const run = b.gather_run;
  if (a.action === 'gather' && b.action !== 'gather' && run?.ended && run.why !== 'stop') {
    const haul = Object.entries(run.res ?? {}).map(([id, n]) => `${n.toLocaleString()} × ${names.resource(id)}`).join(', ');
const end = run.why === 'full' ? __t('Your Resource Bag is full: gathering stopped.') : run.why === 'dark' ? __t('The dark took the last of your strength: gathering stopped.') : __t('Gathering finished.');
    notify('⛏', end + ' ' + (haul ? __t('Haul: {0}.', [haul]) : __t('Nothing found.')), run.why === 'full' || run.why === 'dark' ? 'warn' : 'ok');
  }

  // Arrived (a walk across town is too small to announce).
  if (a.action === 'travel' && b.location !== a.location && b.action !== 'travel') {
    notify('🧭', `You arrived at ${names.zone(b.location) || __t('your destination')}.`);
  }

  // Auto-Battle ended without you stopping it.
  if (!byUser && a.auto_monster && !b.auto_monster && next.battle?.status !== 'active') {
    notify('⟳', 'Auto-Battle has stopped.', 'warn');
  }

  // Group Auto-Battle ended without you stopping it.
  if (!byUser && a.action === 'group' && b.action !== 'group') {
    notify('👥', 'Group Auto-Battle has ended. The Here now tab shows why and what everyone got.', 'warn');
  }

  // The third deed of the day lit the ember, whatever it was and wherever.
  const was = prev.embers, is = next.embers;
  if (was && is && was.week_ends === is.week_ends && is.days & ~was.days)
    notify('🔥', is.waits && !was.waits ? __t('Ember lit, and the hearth chest is full. Open it on the Quests tab.') : __t('Ember lit: {0} gold and {1} XP. Tomorrow brings a new one.', was.pay.map(num)));

  if (b.level > a.level) notify('⬆', `Level ${b.level}! You have ${b.stat_points} attribute ${b.stat_points === 1 ? 'point' : 'points'} to spend.`);

  for (const [prof, xp] of Object.entries(next.profs ?? {})) {
    const was = profLevel(prev.profs?.[prof]), now = profLevel(xp);
    if (now > was) notify('🎓', `${PROF_LABEL[prof] ?? prof} reached level ${now}.`);
  }

  // v0.35.0: what a Mimic took away from its last fights.
  if (prev.my_skills && next.my_skills) {
    const got = Object.keys(next.my_skills).filter((id) => id.startsWith('ec_') && prev.my_skills![id] === undefined);
    if (got.length) notify('👥', __t('New in your Echo book: {0}.', [got.map((id) => names.skill?.(id) ?? id).join(', ')]), 'ok', 12000);
    const hides = Object.keys(next.hides ?? {}).filter((id) => prev.hides?.[id] === undefined);
    if (hides.length) notify('🐾', __t('New hides: {0}.', [hides.map((id) => names.hide?.(id) ?? id).join(', ')]), 'ok', 12000);
  }

  // v0.35.1: mixtures a Flaskmaster threw in a fight they won.
  const pages = b.mixes?.filter((m) => !a.mixes?.includes(m)) ?? [];
  if (a.mixes && pages.length) notify('⚗', __t('New in your recipe book: {0}.', [pages.map((m) => names.skill?.(`mix_${m}`) ?? m).join(', ')]), 'ok', 12000);

  // v0.35.2: a star in the oath book.
  for (const id of a.oath_book ? Object.keys(b.oath_book ?? {}) : []) {
    const was = oathStars(a.oath_book, id), now = oathStars(b.oath_book, id);
    if (now > was) notify('📜', __t('{0}: star {1} of 3 in your oath book.', [names.oath?.(id) ?? id, now]), 'ok', 12000);
  }

  const cap = next.res_cap ?? 0;
  if (cap > 0 && resUsed(next) >= cap && resUsed(prev) < (prev.res_cap ?? cap) && !(run?.why === 'full' && a.action === 'gather')) {
    notify('📦', 'Your Resource Bag is full.', 'warn');
  }
  if (next.bag && prev.bag && next.bag.used >= next.bag.capacity && prev.bag.used < prev.bag.capacity) {
    notify('🎒', 'Your bag is full. New drops will be left behind or dismantled.', 'warn');
  }
}
