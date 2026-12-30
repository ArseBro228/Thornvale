// A stand-in for lib/game.svelte.ts: one made-up hero, and the rules of learn_perk and refund_perk (the server's own are in SQL).
import type { Perk } from '../src/lib/types';

type Me = { character: Record<string, any>; perks: Record<string, number>; perk_points: number; branch_points: number; [k: string]: unknown };
/** Kept raw, like in the game: thousands of nodes behind proxies would make every look at them slow. */
class Game {
  me = $state.raw<any>(null); perks = $state.raw<Perk[]>([]); subclasses = $state.raw<any[]>([]); roles = $state.raw<any[]>([]);
  skills: any[] = []; sigils: any[] = []; masteries: any[] = []; itemBrief: any = {}; busy = false;
  perksView = $state('perks'); note = $state('');
}
export const game = new Game();
let all: Perk[] = $state.raw([]);
const by = new Map<string, Perk>(), near = new Map<string, string[]>();
export const serverNow = () => Date.now();
const total = (l: number) => l + Math.floor(l / 5);
const branchTotal = (l: number) => (l < 10 ? 0 : 1 + 2 * Math.floor((l - 10) / 5));
const KEEP = 'tv-tryout';

export async function start() {
  const r = await fetch(`${import.meta.env.BASE_URL}nodes.json`), d = await r.json();
  all = d.perks.map((p: Perk, i: number) => ({ links: [], tags: [], req_level: 1, max_rank: 1, sort: i, flavor: null, branch: null, ring: null, ring_n: null, ring_fx: null, fork: null, gate: null, grow: null, rule: null, start_class: null,
    req_start: null, req_role: null, req_subclass: null, subclass_id: null, mastery: null, sigil: null, ...p }));
  for (const p of all) { by.set(p.id, p); near.set(p.id, []); }
  for (const p of all) for (const l of p.links) if (by.has(l)) { near.get(p.id)!.push(l); near.get(l)!.push(p.id); }
  Object.assign(game, { perks: all, subclasses: d.subclasses, roles: d.roles });
  let kept: any = null;
  try { kept = JSON.parse(localStorage.getItem(KEEP) ?? 'null'); } catch { /* a new hero then */ }
  become(kept?.class ?? 'warden', kept?.level ?? 70, kept?.role, kept?.subclass, kept?.perks);
}
/** Another hero, or the same one with other choices. What they own stays as long as it fits. */
export function become(cls: string, level: number, role?: string | null, subclass?: string | null, perks: Record<string, number> = {}) {
  const roles = game.roles.filter((r) => r.class === cls);
  role = level < 10 ? null : roles.some((r) => r.id === role) ? role : roles[0].id;
  const specs = game.subclasses.filter((s) => s.role === role);
  subclass = level < 20 ? null : specs.some((s) => s.id === subclass) ? subclass : specs[0]?.id;
  const own = Object.fromEntries(Object.entries(perks).filter(([id]) => { const p = by.get(id); return p && (p.class === 'web' ? !p.req_start || p.req_start === cls : p.req_role === role && (!p.req_subclass || p.req_subclass === subclass)); }));
  settle({ character: { class: cls, level, role, subclass, gold: 0, action: null, secrets: [] }, web_start: `w_start_${cls}`, role_level: 10, spec_level: 20, node_refund_cost: 0, free_respec_until: null,
    deeds: { wins: level * 20, night: level * 5, boss: level * 2, party: level * 2, blows: level * 30, combos: level * 12, crits: level * 30, breaks: level * 3, long: level * 2, close: level, clean: level }, perks: own, perk_points: 0, branch_points: 0 });
  for (const tree of ['web', 'branch'] as const) if (game.me[tree === 'web' ? 'perk_points' : 'branch_points'] < 0 || cut(game.me.perks, tree)) forget(tree);
}
const spent = (perks: Record<string, number>, tree: string) => Object.entries(perks).reduce((s, [id, n]) => s + (by.get(id)?.class === tree ? n : 0), 0);
function settle(me: Me) {
  me.perk_points = total(me.character.level) - spent(me.perks, 'web');
  me.branch_points = me.character.role ? branchTotal(me.character.level) - spent(me.perks, 'branch') : 0;
  game.me = me;
  const { class: c, level, role, subclass } = me.character;
  try { localStorage.setItem(KEEP, JSON.stringify({ class: c, level, role, subclass, perks: me.perks })); } catch { /* not kept */ }
}
const startOf = (tree: string) => (tree === 'web' ? game.me.web_start : all.find((p) => p.class === 'branch' && p.kind === 'start' && p.req_role === game.me.character.role)?.id);
/** True when something owned no longer hangs on the start. */
function cut(perks: Record<string, number>, tree: string): boolean {
  const st = startOf(tree);
  if (!st) return false;
  const seen = new Set([st]), line = [st];
  for (const id of line) for (const o of near.get(id) ?? []) if (perks[o] && !seen.has(o)) { seen.add(o); line.push(o); }
  const graft = all.find((p) => p.kind === 'graft' && perks[p.id]);
  return Object.keys(perks).some((id) => { const p = by.get(id)!; return p.class === tree && !seen.has(id) && !(graft && p.req_subclass && p.req_subclass !== game.me.character.subclass); });
}
export function forget(tree?: 'web' | 'branch') { settle({ ...game.me, perks: Object.fromEntries(Object.entries(game.me.perks as Record<string, number>).filter(([id]) => tree && by.get(id)?.class !== tree)) }); }
export async function learnPerk(id: string) { learn(id); return null; }
export async function learnRoute(ids: string[]) { for (const id of ids) if (!learn(id)) break; }
function learn(id: string): boolean {
  const p = by.get(id), me = game.me as Me;
  if (!p || me.perks[id]) return false;
  const price = p.kind === 'gate' ? 3 : 1, left = p.class === 'web' ? me.perk_points : me.branch_points;
  if (left < price) { game.note = 'No points left.'; return false; }
  settle({ ...me, perks: { ...me.perks, [id]: p.kind === 'gate' ? 2 : 1, ...(p.gate ? { [p.gate]: 1 } : {}) } });
  game.note = '';
  return true;
}
export async function refundPerk(id: string) {
  const p = by.get(id)!, perks = { ...game.me.perks };
  delete perks[id];
  if (p.gate) delete perks[p.gate];
  if (cut(perks, p.class)) { game.note = `Giving back ${p.name} would cut off other nodes. Give back the ones beyond it first.`; return; }
  game.note = '';
  settle({ ...game.me, perks });
}
export async function takeCrest() { /* not on this page */ }
export async function chooseRole(id: string) { const c = game.me.character; become(c.class, c.level, id, null, game.me.perks); }
export async function chooseSubclass(id: string) { const c = game.me.character; become(c.class, c.level, c.role, id, game.me.perks); }
