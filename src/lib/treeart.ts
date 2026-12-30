// v0.34.7: how the skill tree is drawn. Everything that does not change while you play (vines, circles, node art, names, fog) is
// one string of SVG, made once for a tree; TreeCanvas then only switches classes on the nodes (own, open, sel ...) and redraws
// the thin layer of gold vines. The look comes from the drawing Arsen picked: bronze vines, set gems, painted crests.
// v0.34.9: a subclass branch is a real tree; its wood and leaves are painted by crowns.ts on a canvas under this picture.
import { CLASS_COLORS, WEB_TAGS, perkFx, type ClassId, type Perk, type PerkEffect } from './types';
import { isWhen } from './whenfx';
import { CROWNS, bough, crownColor, part, woodBox, type Curve, type Pt, type Wood } from './crowns';
import { HIDDEN_CLASSES } from './classinfo';
import { WIDE, placeNames, spread, type Places, type Spot } from './treespace';

const f = (v: number) => String(Math.round(v * 10) / 10);
const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!);
const polar = (a: number, r: number, x = 0, y = 0): [number, number] => [x + Math.cos((a * Math.PI) / 180) * r, y + Math.sin((a * Math.PI) / 180) * r];

/** Line icons on a 24 x 24 box. */
const ICON = {
  flame: 'M12 3c1 4 5 6 5 11a5 5 0 0 1-10 0c0-2 1-3 2-4 .5 2 1.3 2.5 2 2.5C12 9 10 7 12 3z',
  frost: 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5l-15.6 9M9.8 4.6L12 6.8l2.2-2.2M9.8 19.4L12 17.2l2.2 2.2',
  bolt: 'M13 2L5 14h6l-1 8 9-13h-6z',
  skull: 'M5 11a7 7 0 1 1 14 0c0 2.5-1.5 4-3 4.8V19H8v-3.2C6.5 15 5 13.5 5 11zM9.3 11.4v.6M14.7 11.4v.6M12 16v3',
  shield: 'M12 3l7 2.5V11c0 5-3 8-7 10-4-2-7-5-7-10V5.5z',
  sword: 'M20 3l-1.5 5-8 8-2.5-2.5 8-8zM6.5 11.5l6 6M9 15l-5 5',
  heart: 'M12 20s-7-4.5-7-10a4 4 0 0 1 7-2.5A4 4 0 0 1 19 10c0 5.5-7 10-7 10z',
  drop: 'M12 3c3 4.5 6 7.5 6 11a6 6 0 0 1-12 0c0-3.5 3-6.5 6-11z',
  eye: 'M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z',
  lute: 'M9 18V6l9-2v12M9 18a2.4 2.4 0 1 1-4.8 0A2.4 2.4 0 0 1 9 18zM18 16a2.4 2.4 0 1 1-4.8 0A2.4 2.4 0 0 1 18 16z',
  arrow: 'M4 20L19 5M12 4.5h7.5V12M4 20v-4M4 20h4',
  wind: 'M3 9h11a3 3 0 1 0-3-3M3 14h15a3 3 0 1 1-3 3M3 19h7',
  coin: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8.5l3.5 3.5-3.5 3.5L8.5 12z',
  leaf: 'M5 19C5 9 11 4 20 4c0 9-5 15-15 15zM5 19l8-8',
  star: 'M12 3l2.6 6 6.4.6-4.8 4.3 1.4 6.3L12 17l-5.6 3.2 1.4-6.3L3 9.6 9.4 9z',
  rune: 'M8 3v18M8 4l8 5-8 5M8 14l8 7',
  gear: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.2 2.2M16.2 16.2l2.2 2.2M18.4 5.6l-2.2 2.2M7.8 16.2l-2.2 2.2',
  glass: 'M7 3h10M7 21h10M8 3c0 6 4 6 4 9s-4 3-4 9M16 3c0 6-4 6-4 9s4 3 4 9',
  flag: 'M6 21V3M6 4h13l-3 4.5 3 4.5H6',
  mask: 'M4 6c5 2 11 2 16 0 0 8-3 12-8 15C7 18 4 14 4 6zM8 11l2.5 1M16 11l-2.5 1M9 16c2 1 4 1 6 0',
  moon: 'M19 14.5A8 8 0 1 1 10 4a6.5 6.5 0 0 0 9 10.5z',
  links: 'M10 8a4.5 4.5 0 1 0 0 8 4.5 4.5 0 0 0 0-8zM15 8a4.5 4.5 0 1 0 0 8 4.5 4.5 0 0 0 0-8z',
  sprout: 'M12 21v-9M12 13c0-5-3-7-7-7 0 5 3 7 7 7zM12 11c0-4 2-6 7-6 0 5-3 7-7 6',
  paw: 'M12 12c3 0 5.5 2.5 5.5 5 0 2-1.5 3-3 3-1 0-1.5-.5-2.5-.5s-1.5.5-2.5.5c-1.5 0-3-1-3-3 0-2.5 2.5-5 5.5-5zM5 9.5a1.7 2.2 0 1 0 .01 0zM19 9.5a1.7 2.2 0 1 0 .01 0zM9.3 4.5a1.7 2.4 0 1 0 .01 0zM14.7 4.5a1.7 2.4 0 1 0 .01 0z',
  bone: 'M7.5 13.5l6-6a2.6 2.6 0 1 1 4-2.5 2.6 2.6 0 1 1-1.5 4.5l-6 6a2.6 2.6 0 1 1-4 2.5 2.6 2.6 0 1 1 1.5-4.5z',
  thorn: 'M3 19c5-1 13-4 18-14M8 17l-1.5-6 5 4M13.5 12.5L12.5 6l4.5 3.5',
  wave: 'M2 15c3 0 4-6 8-6 5 0 4 7 0 6M10 9c3-4 9-3 11 1M2 19c4 0 5-1.5 7.5-1.5S13 19 16 19s4-1.5 6-1.5',
  shell: 'M12 4c-5 0-8.500 4.500-8.500 9L9 18l-1 2.500h8L15 18l5.500-5C20.500 8.500 17 4 12 4zM12 4.500V18M7.500 6.500L10.500 18M16.500 6.500L13.500 18',
  quill: 'M20 3C12 4 8 8 7 15l-3 6M7 15c6 0 11-4 13-12M7 15l6-6',
  pencil: 'M4 20l1.500-5.500L16 4l4 4L9.500 18.500zM13.500 6.500l4 4M5.500 14.500l4 4',
  graft: 'M12 21v-9M12 12L6.5 4M12 12l5.5-8M8.5 14h7M8.5 17h7',
  palm: 'M8 12V6M11 11V4M14 11V5M17 12V8M8 12l-2-2-1.5 1.5L8 18c1 2 3 3 5 3 3 0 4-2 4-5v-4',
};
type Icon = keyof typeof ICON;

const TAG_ICON: Record<string, Icon> = {
  Melee: 'sword', Ranged: 'arrow', Spell: 'star', Summon: 'skull', Song: 'lute', Physical: 'sword', Fire: 'flame', Frost: 'frost', Lightning: 'bolt',
  Poison: 'drop', Shadow: 'moon', Arcane: 'star', Life: 'heart', Armor: 'shield', Dodge: 'wind', Block: 'shield', Resist: 'rune', Recovery: 'leaf',
  Mana: 'drop', Crit: 'eye', Party: 'flag', Wealth: 'coin',
};
/** Which tag an effect belongs to, for nodes that have no tag of their own. */
const FX_TAG: Record<string, string> = {
  atk_pct: 'Physical', def_pct: 'Armor', hp_pct: 'Life', crit: 'Crit', crit_dmg: 'Crit', dodge: 'Dodge', lifesteal: 'Life', first_strike: 'Crit', double_strike: 'Melee',
  thorns: 'Block', weaken: 'Armor', pet: 'Summon', xp_pct: 'Wealth', gold_pct: 'Wealth', loot_pct: 'Wealth', boss_pct: 'Crit', hunt_speed: 'Dodge', skill_pct: 'Spell',
  spell_pct: 'Spell', res_all: 'Resist', heal_power: 'Recovery', unarmed: 'Melee', staff: 'Melee', block: 'Block', tenacity: 'Resist', acc: 'Ranged', pen: 'Physical',
  spen: 'Arcane', regen: 'Recovery', mregen: 'Mana', mana_pct: 'Mana', melee_pct: 'Melee', ranged_pct: 'Ranged', ally_dmg: 'Party', ally_hp: 'Party',
  summon_scale: 'Summon', summon_dmg: 'Summon', summon_hp: 'Summon', summon_def: 'Summon', summon_leech: 'Summon', summon_taunt: 'Summon',
  dmg_physical: 'Physical', dmg_fire: 'Fire', dmg_frost: 'Frost', dmg_lightning: 'Lightning', dmg_poison: 'Poison', dmg_shadow: 'Shadow', dmg_arcane: 'Arcane',
};
/** The same for "condition:effect" keys, by their first half. */
const WHEN: Record<string, [Icon, string]> = {
  combo: ['links', '#f0b45c'], plain: ['links', '#f0b45c'], ans: ['shield', '#9fc0e8'], night: ['moon', '#8f9cf0'], day: ['star', '#f0d461'],
  start: ['shield', '#a9bdd6'], kill: ['skull', '#e06b7a'], broke: ['skull', '#d8a27f'], hi: ['sword', '#f2a65a'], lo: ['skull', '#e06b7a'], solo: ['eye', '#c3b8e8'],
  stun: ['bolt', '#f0d461'], pet: ['paw', '#a9d08a'], summon: ['paw', '#a9d08a'], bless: ['star', '#f3e2a0'], buff: ['flag', '#f3e2a0'], song: ['lute', '#f0a8d8'], ramp: ['glass', '#dcb77f'],
  swing: ['sword', '#d8a27f'], evade: ['wind', '#a8dce8'], crit: ['eye', '#ff9a7a'], low: ['heart', '#e06b7a'], turn: ['shield', '#a9bdd6'], dot: ['drop', '#9fd06a'], weak: ['skull', '#b79bff'],
  skill: ['rune', '#8fc8f0'], cost: ['drop', '#6fb0ec'], long: ['glass', '#dcb77f'], short: ['bolt', '#f0d461'], multi: ['sword', '#ffb27a'], single: ['arrow', '#ffb27a'], exec: ['skull', '#ff6a55'],
  heal: ['leaf', '#7fc98f'], shield: ['shield', '#a9bdd6'], drain: ['drop', '#e06b7a'], state: ['links', '#f0b45c'], far: ['arrow', '#a9d08a'], near: ['sword', '#ff9a7a'], first: ['shield', '#9fc0e8'], save: ['heart', '#fff0b8'], fifth: ['star', '#f0b45c'],
  soul: ['moon', '#93a4f5'],
  sure: ['eye', '#4fc3c9'], omen: ['moon', '#7fd6d0'], hand: ['palm', '#9fd8c8'], deck: ['rune', '#9fd8c8'], row: ['links', '#e2bd4a'], dice: ['star', '#e8d9a8'], toss: ['coin', '#e2bd4a'],
  words: ['quill', '#e9dfc6'], read: ['eye', '#e9dfc6'], blank: ['quill', '#a9b8c9'], rewrite: ['pencil', '#c9d8a8'], great: ['star', '#f0c860'], rhyme: ['lute', '#f2a0c4'], refrain: ['lute', '#f2a0c4'], red: ['pencil', '#ef6a5e'], strike: ['pencil', '#ef6a5e'],
  tide: ['wave', '#6ec3dd'], swell: ['drop', '#6ec3dd'], wave: ['wave', '#9be3dc'], ebb: ['drop', '#9be3dc'], beach: ['shell', '#e2c892'], pocket: ['shell', '#e2c892'], moon: ['moon', '#dfe6f7'],
  ghost: ['flame', '#ffd48a'], breath: ['wind', '#cfe3c4'], scar: ['heart', '#c96f6f'], tear: ['bolt', '#b7c9a2'], coin: ['coin', '#e0b93f'],
  sand: ['glass', '#dcb77f'], back: ['moon', '#b9a58a'], debt: ['thorn', '#e0884f'], later: ['wind', '#dcb77f'],
  order: ['flag', '#e08a92'], banner: ['flag', '#d24a56'], plan: ['rune', '#d9cda4'], crew: ['sword', '#e08a92'],
  oath: ['rune', '#d5dbe6'], forbid: ['eye', '#d9c07a'],
  vial: ['drop', '#8fd6c2'], mix: ['drop', '#a6d85a'],
  echo: ['mask', '#d66aa8'], clash: ['bolt', '#d66aa8'],
  ally: ['flag', '#f0b4d0'], early: ['bolt', '#f0d461'], late: ['glass', '#dcb77f'], any: ['sword', '#ff6a55'], hurt: ['heart', '#e06b7a'], full: ['shield', '#7fc98f'],
};
const MECH = new Set(['words', 'read', 'blank', 'rewrite', 'great', 'rhyme', 'refrain', 'red', 'strike', 'grit', 'momentum', 'react', 'hex', 'aim', 'opening', 'grace', 'zeal', 'chi', 'harmony', 'bone', 'blight', 'shape', 'tree', 'trick', 'hunger', 'likeness', 'press', 'mach', 'oath', 'forbid', 'soul', 'order', 'banner', 'plan', 'crew', 'sand', 'back', 'debt', 'later', 'sure', 'omen', 'hand', 'deck', 'row', 'dice', 'toss', 'tide', 'swell', 'wave', 'ebb', 'beach', 'pocket', 'moon', 'ghost', 'breath', 'scar', 'tear', 'coin']);
function lookOf(p: Perk): [Icon, string] {
  const crown = p.class === 'branch' ? CROWNS[p.subclass_id ?? ''] : null;
  if (p.kind === 'graft') return ['graft', '#9fe07f'];
  if (crown && p.kind === 'keystone') return [crown[2] as Icon, crown[0]];
  const k = perkFx(p)[0]?.[0] as PerkEffect | undefined;
  const t = p.tags?.[0] ?? (k ? FX_TAG[k] : undefined);
  if (t && TAG_ICON[t]) return [TAG_ICON[t], WEB_TAGS[t]?.color ?? '#c9a14a'];
  if (k && MECH.has(k.split(':')[0])) return ['gear', '#c9a14a'];
  if (k && isWhen(k)) return WHEN[k.split(':')[0]] ?? ['star', '#c9a14a'];
  return ['star', '#c9a14a'];
}

export const GATE_COLORS = ['#ff9e6b', '#7fe0a6', '#b79bff', '#74c8ff'];
const gateNo = (p: Perk) => (Number(p.id.replace(/\D/g, '')) || 0) % 4;

/** The colour of a node. A node of a crown has the colour of its crown. */
export function nodeColor(p: Perk, cls: string): string {
  switch (p.kind) {
    case 'start': return CLASS_COLORS[p.start_class ?? cls] ?? '#c9a14a';
    case 'travel': return '#cdbb93';
    case 'sigil': return '#7fd1c7';
    case 'gate': return GATE_COLORS[gateNo(p)];
    case 'curse': return '#ff6a55';
    case 'graft': return '#9fe07f';
  }
  if (p.class === 'branch') return crownColor(p.subclass_id, CLASS_COLORS[cls] ?? '#c9a14a');
  return p.kind === 'keystone' ? '#f0c45c' : lookOf(p)[1];
}

/** How far a node reaches from its middle. */
export const RADIUS: Record<Perk['kind'], number> = {
  travel: 9, minor: 19, root: 36, notable: 36, keystone: 54, fork: 29, grow: 46, curse: 50, combo: 42, gate: 92, start: 88, sigil: 26, graft: 36,
};

// ------------------------------------------------------------------ where things stand

export interface TreeEdge { a: string; b: string; d: string; thorn: string; sec: number }
export interface TreeCircle { id: string; x: number; y: number; r: number; color: string; ids: string[]; need: number; sec: number }
export interface TreeMap {
  view: 'web' | 'branch';
  nodes: Perk[];
  /** Where each node is drawn. */
  at: Places;
  edges: TreeEdge[];
  circles: TreeCircle[];
  /** Far nodes: which of the sixteen places they lie behind (-1 = never in the fog). */
  sec: Record<string, number>;
  /** Places that have fog behind them. */
  fog: number[];
  /** Which of them open when a hero owns this node. */
  opens: Record<string, number[]>;
  box: { x: number; y: number; w: number; h: number };
  /** How far the shared tree reaches from its middle, in the server's units. */
  edge: number;
  /** How far from the middle the class starts stand, in the same units. */
  ring: number;
  /** A subclass tree: where its crowns stand (in the order of its specializations), and how far their small crowns stand over them. */
  crowns: Pt[]; up: number;
}

const PLACES = 16;
/** v0.45.0: the shared tree has grown; the web before that ends at 2,351. Beyond this its land lies in the fog. */
const fogFrom = (edge: number) => (edge > 3000 ? edge - 620 : 1850);
const placeOf = (x: number, y: number) => ((Math.round(((Math.atan2(y, x) * 180) / Math.PI + 90) / 22.5) % PLACES) + PLACES) % PLACES;

function thornAt(x: number, y: number, ux: number, uy: number, s: number) {
  return `M${f(x - ux * 5)} ${f(y - uy * 5)}L${f(x - uy * s + ux * 6)} ${f(y + ux * s + uy * 6)}L${f(x + ux * 5)} ${f(y + uy * 5)}Z`;
}

/** How a vine runs on a subclass tree: up a bough, or in a slack bow to what hangs beside the trunk. */
function branchRoad(a: Perk, b: Perk, specs: string[], at: Pt[]): Curve | null {
  if (a.kind === 'travel' || b.kind === 'travel') return null;   // its beads lie on the bow already
  const step = (p: Perk) => (p.fork && p.subclass_id ? 0.48 : p.id === `${p.subclass_id}_n0` ? 0.77 : p.subclass_id && p.ring && Math.abs(p.y - (at[specs.indexOf(p.subclass_id)]?.[1] ?? 1e9) - 150) < 2 ? 1 : p.id === `b_${p.req_role}_fork` ? 0 : -1);
  let [s, e] = [step(a), step(b)];
  if (s >= 0 && e >= 0 && (a.subclass_id || b.subclass_id)) {
    const i = specs.indexOf((a.subclass_id ?? b.subclass_id)!);
    if (i < 0) return null;
    const turned = s > e;
    if (turned) [s, e] = [e, s];
    const c = part(bough(i, at), s || 0.08, e);
    if (!s) c[0] = [0, 335];
    return turned ? [c[3], c[2], c[1], c[0]] : c;
  }
  if (a.subclass_id || b.subclass_id || Math.abs(a.x - b.x) < 60) return null;
  const [p, q] = Math.abs(a.x) < Math.abs(b.x) ? [a, b] : [b, a], y = p.y + (q.y - p.y) * 0.18, x = p.x + (q.x - p.x) * 0.5;
  const c: Curve = [[p.x, p.y], [p.x + (x - p.x) * 0.7, y], [x + (q.x - x) * 0.3, y], [q.x, q.y]];
  return p === a ? c : [c[3], c[2], c[1], c[0]];
}
/** What crowns.ts paints under the nodes of a subclass tree. `mine` = the hero's own specialization: the other crowns are darker. */
export function woodOf(m: TreeMap, specs: string[], mine: string | null): Wood {
  const by = new Map(m.nodes.map((p) => [p.id, p]));
  const twigs = m.nodes.filter((p) => !p.subclass_id && p.kind !== 'travel' && p.y < 800 && Math.abs(p.x) > 200).flatMap((p) => {
    let q = by.get(p.links[0]);
    while (q?.kind === 'travel') q = by.get(q.links[0]);   // the twig begins at the trunk, whatever lies on it
    const c = q && branchRoad(q, p, specs, m.crowns);
    return c ? [part(c, 0.12, 1)] : [];
  });
  return { crowns: specs.map((id, i) => ({ c: crownColor(id), leaf: CROWNS[id]?.[1] ?? 'leaf', dim: !!mine && id !== mine, at: m.crowns[i] })), up: m.up, twigs };
}

export function mapTree(view: 'web' | 'branch', nodes: Perk[], specs: string[], cls: string): TreeMap {
  const by: Record<string, Perk> = Object.fromEntries(nodes.map((p) => [p.id, p]));
  const at: TreeMap['at'] = view === 'web' ? spread(nodes) : Object.fromEntries(nodes.map((p) => [p.id, { x: p.x, y: p.y }]));
  const sec: TreeMap['sec'] = {};
  const near: Record<string, string[]> = {};
  const edge = view === 'web' ? Math.max(1000, ...nodes.map((p) => Math.hypot(p.x, p.y))) : 0, far = fogFrom(edge);
  const ring = Math.round(Math.max(0, ...nodes.filter((p) => p.kind === 'start' && !HIDDEN_CLASSES.includes(p.start_class as ClassId)).map((p) => Math.hypot(p.x, p.y))));
  // The crowns of a subclass tree: the middle of each circle, and the named node over it.
  const caps = specs.map((id) => (view === 'branch' ? nodes.find((p) => p.ring_n && p.subclass_id === id) : null));
  const crowns = caps.map((p): Pt => [p?.x ?? 0, p?.y ?? 0]), first = caps[0], high = first && nodes.find((p) => p.subclass_id === first.subclass_id && p.kind === 'notable' && !p.ring);
  const up = first && high ? first.y - high.y : 268;
  for (const p of nodes) {
    sec[p.id] = view === 'web' && Math.hypot(p.x, p.y) > far ? placeOf(p.x, p.y) : -1;
    for (const l of p.links) if (by[l]) { (near[p.id] ??= []).push(l); (near[l] ??= []).push(p.id); }
  }
  // A fork is one setting with two stones: vines run to the middle of it.
  const mid: TreeMap['at'] = { ...at };
  for (const p of nodes) {
    const o = p.fork ? nodes.find((q) => q.fork === p.fork && q.id !== p.id) : null;
    if (o) mid[p.id] = { x: (at[p.id].x + at[o.id].x) / 2, y: (at[p.id].y + at[o.id].y) / 2 };
  }
  /** Along a road the vine bends through its beads. */
  const bend = (id: string) => {
    const n = near[id];
    if (by[id].kind !== 'travel' || n?.length !== 2) return null;
    const [a, b] = [mid[n[0]], mid[n[1]]];
    return { x: (b.x - a.x) / 6, y: (b.y - a.y) / 6, from: n[0] };
  };
  /** The short cut past a fork runs under the fork itself. */
  const skips = (a: Perk, b: Perk) => !a.fork && !b.fork && nodes.some((x) => x.fork && (near[x.id] ?? []).includes(a.id) && (near[x.id] ?? []).includes(b.id));
  const edges: TreeEdge[] = [];
  let flip = 1;
  for (const p of nodes)
    for (const l of p.links) {
      const q = by[l];
      if (!q || p.gate === l || (p.fork && p.fork === q.fork)) continue;
      const a = mid[l], b = mid[p.id], len = Math.hypot(b.x - a.x, b.y - a.y) || 1;
      const road = view === 'branch' ? branchRoad(q, p, specs, crowns) : null;
      let ux = (b.x - a.x) / len, uy = (b.y - a.y) / len, mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, d: string;
      const c = p.ring && p.ring === q.ring ? at[p.ring] : null;
      if (c) {   // a piece of the circle
        const r = Math.hypot(a.x - c.x, a.y - c.y), turn = (a.x - c.x) * (b.y - c.y) - (a.y - c.y) * (b.x - c.x) > 0 ? 1 : 0;
        const h = Math.hypot(mx - c.x, my - c.y) || 1;
        d = `M${f(a.x)} ${f(a.y)}A${f(r)} ${f(r)} 0 0 ${turn} ${f(b.x)} ${f(b.y)}`;
        mx = c.x + ((mx - c.x) / h) * r; my = c.y + ((my - c.y) / h) * r;
      } else if (road) {
        const [r0, r1, r2, r3] = road;
        d = `M${f(r0[0])} ${f(r0[1])}C${f(r1[0])} ${f(r1[1])} ${f(r2[0])} ${f(r2[1])} ${f(r3[0])} ${f(r3[1])}`;
        mx = (r0[0] + 3 * r1[0] + 3 * r2[0] + r3[0]) / 8; my = (r0[1] + 3 * r1[1] + 3 * r2[1] + r3[1]) / 8;
        const tx = r2[0] + r3[0] - r0[0] - r1[0], ty = r2[1] + r3[1] - r0[1] - r1[1], tl = Math.hypot(tx, ty) || 1;
        ux = tx / tl; uy = ty / tl;
      } else {
        const s = bend(l), e = bend(p.id);
        const c1 = s ? (s.from === p.id ? { x: a.x - s.x, y: a.y - s.y } : { x: a.x + s.x, y: a.y + s.y }) : { x: a.x + (b.x - a.x) / 3, y: a.y + (b.y - a.y) / 3 };
        const c2 = e ? (e.from === l ? { x: b.x - e.x, y: b.y - e.y } : { x: b.x + e.x, y: b.y + e.y }) : { x: b.x - (b.x - a.x) / 3, y: b.y - (b.y - a.y) / 3 };
        d = s || e ? `M${f(a.x)} ${f(a.y)}C${f(c1.x)} ${f(c1.y)} ${f(c2.x)} ${f(c2.y)} ${f(b.x)} ${f(b.y)}` : `M${f(a.x)} ${f(a.y)}L${f(b.x)} ${f(b.y)}`;
        mx = (a.x + 3 * c1.x + 3 * c2.x + b.x) / 8; my = (a.y + 3 * c1.y + 3 * c2.y + b.y) / 8;
      }
      flip = -flip;
      const free = len - RADIUS[p.kind] - RADIUS[q.kind];
      edges.push({ a: l, b: p.id, d, thorn: free > 12 && !(view === 'branch' && skips(q, p)) ? thornAt(mx, my, ux, uy, flip * 13) : '', sec: Math.max(sec[l], sec[p.id]) });
    }
  const circles: TreeCircle[] = [];
  for (const p of nodes) {
    if (!p.ring_n) continue;
    const ids = nodes.filter((q) => q.ring === p.id).map((q) => q.id);
    if (!ids.length) continue;
    const c = at[p.id];
    circles.push({ id: p.id, x: c.x, y: c.y, r: Math.hypot(at[ids[0]].x - c.x, at[ids[0]].y - c.y), color: nodeColor(p, cls), ids, need: p.ring_n, sec: sec[p.id] });
  }
  const fog = view === 'web' ? Array.from({ length: PLACES }, (_, i) => i) : [];
  // The fog over a land opens for a node near it, and for the crest that lies before it.
  const lands = fog.map((i) => polar(i * 22.5 - 90, edge - 341)), sight = edge > 3000 ? edge * 0.163 : 720, opens: TreeMap['opens'] = {};
  if (fog.length) for (const p of nodes) opens[p.id] = fog.filter((i) => Math.hypot(p.x - lands[i][0], p.y - lands[i][1]) < sight || (p.kind === 'start' && Math.hypot(p.x, p.y) > 900 && placeOf(p.x, p.y) === i));
  const [w, h] = [(edge + 130) * WIDE, (edge + 90) * WIDE];
  return { view, nodes, at, edges, circles, sec, fog, opens, edge, ring, crowns, up, box: view === 'web' ? { x: -w, y: -h, w: w * 2, h: h * 2 } : woodBox(crowns, up) };
}

/** The places whose fog is open: this hero owns a node near the land behind them. */
export function openFog(m: TreeMap, owned: Iterable<string>): Set<number> {
  const open = new Set<number>();
  for (const id of owned) for (const sec of m.opens[id] ?? []) open.add(sec);
  return open;
}

/** The light between two gates of a pair: a wide bow that passes the middle of the tree. */
export function gateLink(a: { x: number; y: number }, b: { x: number; y: number }): string {
  const k = 0.16;
  return `M${f(a.x)} ${f(a.y)}Q${f((a.x + b.x) / 2 - (b.y - a.y) * k)} ${f((a.y + b.y) / 2 + (b.x - a.x) * k)} ${f(b.x)} ${f(b.y)}`;
}

// ------------------------------------------------------------------ art

const star = (n: number, r: number, q: number, o = 0) => Array.from({ length: n * 2 }, (_, i) => polar((i * 180) / n + o, i % 2 ? q : r).map(f).join()).join(' ');
const regular = (n: number, r: number, o = 0) => Array.from({ length: n }, (_, i) => polar((i * 360) / n + o, r).map(f).join()).join(' ');

/** Collects the soft lights a picture needs (one radial gradient a colour). */
class Lights {
  private used = new Map<string, string>();
  soft(c: string, wide = false): string {
    const id = `tl${wide ? 'w' : ''}${c.replace(/\W/g, '')}`;
    if (!this.used.has(id))
      this.used.set(id, `<radialGradient id="${id}">${(wide ? [[0, 0.6], [0.5, 0.27], [1, 0]] : [[0, 0.85], [0.5, 0.3], [1, 0]]).map(([o, a]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</radialGradient>`);
    return `url(#${id})`;
  }
  get defs() { return [...this.used.values()].join(''); }
}
const DEFS = `<linearGradient id="tr-bronze" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#cba873"/><stop offset=".45" stop-color="#7d6137"/><stop offset="1" stop-color="#43321c"/></linearGradient>
<linearGradient id="tr-gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff1bd"/><stop offset=".5" stop-color="#e5b24a"/><stop offset="1" stop-color="#96661d"/></linearGradient>
<radialGradient id="tr-fog"><stop offset="0" stop-color="#2b3344" stop-opacity=".95"/><stop offset=".55" stop-color="#222938" stop-opacity=".6"/><stop offset="1" stop-color="#1b2130" stop-opacity="0"/></radialGradient>
<radialGradient id="tr-mist"><stop offset="0" stop-color="#aebbd6" stop-opacity=".3"/><stop offset=".5" stop-color="#8b99b8" stop-opacity=".14"/><stop offset="1" stop-color="#8b99b8" stop-opacity="0"/></radialGradient>`;

const icon = (n: Icon, s: number, cls = '') => `<g transform="scale(${s}) translate(-12 -12)"><path class="gl ${cls}" d="${ICON[n]}"/></g>`;
const disc = (L: Lights, c: string, r: number, w: number) =>
  `<circle class="aura" fill="${L.soft(c)}" r="${f(r * 1.75)}"/><circle r="${r}" fill="#120f0c"/><circle class="face" r="${r}"/><circle class="rim" r="${r}" stroke-width="${w}"/><circle r="${f(r - w * 0.8)}" fill="none" stroke="#000" stroke-opacity=".55" stroke-width="1.5"/>`;
/** The growing ring: how much of it is lit is set by TreeCanvas (stroke-dasharray). */
export const GROW_RING = 2 * Math.PI * 43;

function art(L: Lights, p: Perk, c: string): string {
  const [ic] = lookOf(p);
  switch (p.kind) {
    case 'travel': return '<rect class="bead" x="-6" y="-6" width="12" height="12" transform="rotate(45)"/>';
    case 'minor': return `<circle class="aura" fill="${L.soft(c)}" r="36"/><circle class="rim dark" r="17" stroke-width="4"/><polygon class="gem" points="${regular(6, 11.5, 30)}"/><path class="shine" d="M-5-7L4-8 0-1Z"/>`;
    case 'sigil': return `<circle class="aura" fill="${L.soft(c)}" r="50"/><path class="rim dark" d="M0-28L28 0 0 28-28 0Z" stroke-width="5"/><path class="gem" d="M0-19L19 0 0 19-19 0Z"/>${icon('rune', 0.95)}`;
    case 'keystone': return `<circle class="aura" fill="${L.soft(c)}" r="104"/><polygon class="setting" points="${star(8, 62, 47, 22.5)}"/><circle r="40" fill="#120f0c"/><circle class="face" r="40"/><circle r="40" fill="none" stroke="#120d08" stroke-width="3"/><circle r="34" fill="none" stroke="${c}" stroke-opacity=".8" stroke-width="1.8" stroke-dasharray="3 5"/>${icon(ic, 1.95, 'big')}`;
    case 'fork': return `<circle class="aura" fill="${L.soft(c)}" r="52"/><circle r="27" fill="#120f0c"/><circle class="face" r="27"/><circle class="rim" r="27" stroke-width="5"/>${icon(ic, 1.2)}`;
    case 'graft': return `${disc(L, c, 34, 6)}<circle r="26" fill="none" stroke="${c}" stroke-opacity=".55" stroke-width="2" stroke-dasharray="5 6"/>${icon('graft', 1.6)}`;
    case 'grow': return `${disc(L, c, 33, 5)}<circle r="43" fill="none" stroke="#120d08" stroke-width="9"/><circle r="43" fill="none" stroke="#3a4a30" stroke-width="5"/><circle class="grown" r="43" fill="none" stroke="#9fe07f" stroke-width="5.5" stroke-dasharray="0 ${f(GROW_RING)}" transform="rotate(-90)"/>${icon('sprout', 1.55)}`;
    case 'curse': return `<circle class="ember" r="78" fill="${L.soft('#ff3b2a')}"/><polygon points="${star(11, 56, 33, 8)}" fill="#160807" stroke="#e2442f" stroke-width="3"/><circle r="29" fill="#0b0404"/><circle class="blood" r="29"/>${icon(ic, 1.4)}`;
    case 'combo': return `<circle class="aura" fill="${L.soft(c)}" r="74"/><circle cx="-15" r="27" fill="#120f0c"/><circle cx="-15" class="face" r="27"/><circle cx="15" r="27" fill="#120f0c" fill-opacity=".2"/><circle cx="15" class="face" r="27"/><circle cx="-15" r="28" class="rim" stroke-width="5.5"/><circle cx="15" r="28" class="rim" stroke-width="5.5"/>${icon(ic === 'links' ? 'bolt' : ic, 1.1)}`;
    case 'gate':
      return `<circle class="light" r="170" fill="${L.soft(c)}"/><circle r="70" fill="#0a0812"/><g class="spin">${[0, 72, 144, 216, 288].map((a) => `<path class="arm" d="M0 0C10-30 42-34 46-8C49 14 60 26 66 6" transform="rotate(${a})" stroke="${c}"/>`).join('')}</g><circle class="core" fill="${c}"/>${
        Array.from({ length: 14 }, (_, i) => `<rect x="-15" y="-91" width="30" height="24" rx="4" transform="rotate(${f((i * 360) / 14)})" fill="${i % 2 ? '#6f6a63' : '#817b72'}" stroke="#14110e" stroke-width="3"/>`).join('')}`;
    case 'start': {
      const s = crestSize(p);
      return `<g class="cs"><g transform="scale(${s})"><circle class="light" r="165" fill="${L.soft(c)}"/>${Array.from({ length: 20 }, (_, i) => `<path class="spike" d="M-7-86L2-${i % 2 ? 108 : 116} 8-85Z" transform="rotate(${i * 18})"/>`).join('')}<circle r="86" fill="#15110c"/><circle class="face" r="86"/><circle class="rim" r="84" stroke-width="12"/><circle class="inner" r="70" fill="none" stroke="${c}" stroke-width="3"/><use href="#crest-${p.start_class ?? 'CLASS'}" x="-52" y="-52" width="104" height="104" class="crest"/></g></g>`;
    }
    default:   // notable, root
      return `${[0, 90, 180, 270].map((a) => `<path class="spike" d="M0-49L7-36H-7Z" transform="rotate(${a})"/>`).join('')}${disc(L, c, 34, 6)}${icon(ic, 1.55)}`;
  }
}

/** The crests on no list are smaller: they stand between circles that were there first. */
const crestSize = (p: Perk): number => (p.start_class === 'wanderer' ? 0.7 : HIDDEN_CLASSES.includes(p.start_class as ClassId) ? 0.62 : 1);

/** How much room a node takes for the names around it (the thorns of a named node and the rays of a crest count too). */
const reach = (p: Perk) => (p.kind === 'start' ? 104 * crestSize(p) : p.kind === 'notable' ? 46 : RADIUS[p.kind]);

/** How far under the middle of a node its name begins. */
const NAME_Y: Partial<Record<Perk['kind'], number>> = { notable: 52, root: 52, keystone: 70, fork: 44, grow: 56, curse: 64, combo: 46, gate: 104, sigil: 34, graft: 50 };
function nameOf(m: TreeMap, p: Perk, c: string, name: string, closed: boolean, spot?: Spot): string {
  const { x, y } = m.at[p.id];
  const s = m.sec[p.id] >= 0 ? ` data-sec="${m.sec[p.id]}"` : '';
  if (p.kind === 'travel' || p.kind === 'minor') return '';
  if (p.kind === 'start')
    return `<g class="lg" data-n="${esc(p.id)}" transform="translate(${f(x)} ${f(y)})"><g style="transform:translateY(calc(var(--cs) * ${p.start_class === 'wanderer' ? 88 : 122 * crestSize(p)}px))"><text class="l crest" dy=".8em" fill="${closed ? '#a79c88' : c}">${esc(name)}</text></g></g>`;
  if (spot)
    return `<g class="lg" data-n="${esc(p.id)}"${s}><text class="l ${p.fork ? 'small' : p.kind}" x="${f(spot.x)}" y="${f(spot.y)}" dy="${spot.dy}em" style="text-anchor:${spot.anchor}">${esc(name)}</text></g>`;
  // From here on: a subclass tree.
  if (p.kind === 'keystone' && !p.ring_n)   // the top of a crown: the name stands over it
    return `<g class="lg" data-n="${esc(p.id)}"><text class="l keystone" x="${f(x)}" y="${f(y - 72)}">${esc(name)}</text></g>`;
  const inner = p.ring || p.ring_n ? ' in' : '';
  // The heart of a crown has its name right under it; the named node above the circle has it on its side.
  if (p.kind === 'notable' && p.subclass_id && !p.ring)
    return `<g class="lg" data-n="${esc(p.id)}"${s}><text class="l notable in" x="${f(x + RADIUS.notable + 12)}" y="${f(y)}" dy=".35em" style="text-anchor:start">${esc(name)}</text></g>`;
  if (p.fork) {
    // One name on each side of the setting, a little lower on the right so that long ones do not meet.
    const o = m.nodes.find((q) => q.fork === p.fork && q.id !== p.id);
    const right = !!o && (m.at[o.id].x < x || (m.at[o.id].x === x && m.at[o.id].y < y));
    return `<g class="lg" data-n="${esc(p.id)}"${s}><text class="l small" x="${f(o ? (x + m.at[o.id].x) / 2 : x)}" y="${f((o ? (y + m.at[o.id].y) / 2 : y) + NAME_Y.fork!)}" dy="${right ? '2.05em' : '.75em'}">${esc(name)}</text></g>`;
  }
  // Two that stand side by side: their names go outward too.
  const pair = !p.ring ? m.nodes.find((q) => q.id !== p.id && !q.fork && m.at[q.id].y === y && Math.abs(m.at[q.id].x - x) < 150) : null;
  const mid = p.ring ? m.at[p.ring] : pair ? { x: (x + m.at[pair.id].x) / 2, y } : null;
  if (mid) {
    // A named node on a circle: its name goes outward, so that it never lies on the middle.
    const dx = x - mid.x, dy = y - mid.y, r = RADIUS[p.kind] + 10;
    const side = Math.abs(dx) > Math.abs(dy) * 0.9;
    return `<g class="lg" data-n="${esc(p.id)}"${s}><text class="l ${p.kind}${inner}" x="${f(side ? x + Math.sign(dx) * r : x)}" y="${f(side ? y : y + Math.sign(dy) * r)}" dy="${side ? '.35em' : dy > 0 ? '.75em' : '0'}"${side ? ` style="text-anchor:${dx > 0 ? 'start' : 'end'}"` : ''}>${esc(name)}</text></g>`;
  }
  return `<g class="lg" data-n="${esc(p.id)}"${s}><text class="l ${p.kind}${inner}" x="${f(x)}" y="${f(y + (NAME_Y[p.kind] ?? 52))}" dy=".75em">${esc(name)}</text></g>`;
}

let seed = 23;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
function fogArt(m: TreeMap): string {
  seed = 23;
  const e = m.edge, wide = e / 2351, high = 0.7 + 0.3 * wide;   // the ring of fog is as much longer as the tree is bigger, and only a little deeper
  const puff = (sec: number, id: string, r0: number, r1: number, w: number, h: number) => {
    const a = sec * 22.5 - 90 + (rnd() - 0.5) * 24, r = r0 + Math.sqrt(rnd()) * (r1 - r0), [x, y] = polar(a, r * WIDE);
    return `<ellipse cx="${f(x)}" cy="${f(y)}" rx="${f(w * wide * WIDE * (0.7 + rnd() * 0.7))}" ry="${f(h * high * WIDE * (0.7 + rnd() * 0.7))}" fill="url(#${id})" transform="rotate(${f(a + 90 + rnd() * 30 - 15)} ${f(x)} ${f(y)})"/>`;
  };
  return m.fog.map((sec) => `<g class="fog" data-fog="${sec}">${Array.from({ length: 13 }, () => puff(sec, 'tr-fog', e - 221, e + 269, 400, 260)).join('')}${Array.from({ length: 5 }, () => puff(sec, 'tr-mist', e - 311, e + 149, 420, 120)).join('')}</g>`).join('');
}

export const vine = (d: string, thorns: string) =>
  `<g fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${d}" stroke="#0c0906" stroke-width="13"/><path d="${d}" stroke="#6b5434" stroke-width="7"/><path class="fine" d="${d}" stroke="#b18f5a" stroke-opacity=".7" stroke-width="1.8"/></g><path class="fine" d="${thorns}" fill="#7d6238"/>`;
export const goldVine = (d: string, thorns: string) =>
  `<g fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${d}" stroke="#ffb63d" stroke-opacity=".22" stroke-width="30"/><path d="${d}" stroke="#1a0f04" stroke-width="15"/><path d="${d}" stroke="#d6952f" stroke-width="9.5"/><path d="${d}" stroke="#fff0b8" stroke-width="3.5"/></g><path class="fine" d="${thorns}" fill="#e7b04a"/>`;

/** One node (or one name) of the picture and where it stands. `on`: which of the three layers it lies in, beads first, big ones on top. */
export interface Bit { id: string; x: number; y: number; on: number; html: string; /** its name, which lies over all of them */ sign: string }
/** v0.42.3: the nodes are apart, because the shared tree has 1,100 of them and a phone shows thirty: TreeCanvas draws those near its window. */
export interface TreePicture { defs: string; ground: string; bits: Bit[]; fog: string; /** v0.45.0: the small nodes as they look from far away */ dots: string }
/** v0.45.0: from far away 3,600 small nodes are specks: they are drawn as dots then, one path a colour. `wide`: how big the dot of a gem is. */
export function dotted(m: TreeMap, list: Perk[], color: (p: Perk) => string, wide = 46): string {
  const groups = new Map<string, string[]>();
  for (const p of list) if (p.kind === 'minor' || p.kind === 'travel') {
    const k = `${m.sec[p.id]}|${p.kind}|${color(p)}`, { x, y } = m.at[p.id], d = `M${f(x)} ${f(y)}h.1`, l = groups.get(k);
    if (l) l.push(d); else groups.set(k, [d]);
  }
  return [...groups].map(([k, l]) => { const [sec, kind, c] = k.split('|'); return `<path${+sec >= 0 ? ` data-sec="${sec}"` : ''} d="${l.join('')}" stroke="${c}" stroke-width="${kind === 'minor' ? wide : wide / 2}"/>`; }).join('');
}
/** Everything that stays the same: call it once for a tree (and again when the language or the class changes). */
export function paintTree(m: TreeMap, o: { cls: string; specs: { id: string; name: string }[]; name: (p: Perk) => string; closed: (p: Perk) => boolean }): TreePicture {
  const L = new Lights();
  const color = (p: Perk) => nodeColor(p, o.cls);
  let g = '';
  if (m.view === 'web') {
    for (const p of m.nodes) if (p.kind === 'start' && p.start_class !== 'wanderer') {
      const { x, y } = m.at[p.id], k = ((m.ring + 170) * WIDE) / Math.hypot(x, y);
      g += `<circle cx="${f(x * k)}" cy="${f(y * k)}" r="${f(620 * WIDE)}" fill="${L.soft(color(p), true)}" opacity=".85"/>`;
      // v0.45.0: the same light over the land far behind a crest, wider and paler.
      if (m.edge > 3000 && !HIDDEN_CLASSES.includes(p.start_class as ClassId)) { const q = ((m.ring + 2200) * WIDE) / Math.hypot(x, y); g += `<circle cx="${f(x * q)}" cy="${f(y * q)}" r="${f(1350 * WIDE)}" fill="${L.soft(color(p), true)}" opacity=".5"/>`; }
    }
    // The belts of the outer land.
    if (m.edge > 3000) for (const r of [690, 1540, 1970, 2830, 3290]) g += `<circle r="${f((m.ring + r) * WIDE)}" fill="none" stroke="#c9a14a" stroke-opacity=".09" stroke-width="6"/>`;
    g += `<circle r="${f(m.ring * WIDE)}" fill="none" stroke="#c9a14a" stroke-opacity=".16" stroke-width="5"/><circle r="${f(m.ring * WIDE + 14)}" fill="none" stroke="#c9a14a" stroke-opacity=".12" stroke-width="2" stroke-dasharray="4 16"/><circle r="${f((m.ring - 290) * 0.683 * WIDE)}" fill="none" stroke="#c9a14a" stroke-opacity=".12" stroke-width="3"/><circle r="${f((m.ring - 290) * 1.04 * WIDE)}" fill="${L.soft('#b98a45', true)}" opacity=".6"/>`;
  }
  const secs = [-1, ...m.fog];
  for (const s of secs) {
    const es = m.edges.filter((e) => e.sec === s), cs = m.circles.filter((c) => c.sec === s);
    if (!es.length && !cs.length) continue;
    g += `<g${s >= 0 ? ` data-sec="${s}"` : ''}>${cs.map((c) => `<circle cx="${f(c.x)}" cy="${f(c.y)}" r="${f(c.r)}" fill="${c.color}" fill-opacity=".07"/>`).join('')}${vine(es.map((e) => e.d).join(''), es.map((e) => e.thorn).join(''))}</g>`;
  }
  // The setting of each fork: one piece of bronze for two stones.
  for (const p of m.nodes) {
    const q = p.fork ? m.nodes.find((x) => x.fork === p.fork && x.sort > p.sort) : null;
    if (!q) continue;
    const a = m.at[p.id], b = m.at[q.id], w = Math.hypot(b.x - a.x, b.y - a.y);
    g += `<g class="cap" style="--x:${f((a.x + b.x) / 2)}px;--y:${f((a.y + b.y) / 2)}px;--r:${f((Math.atan2(b.y - a.y, b.x - a.x) * 180) / Math.PI)}deg"><rect x="${f(-w / 2 - 34)}" y="-35" width="${f(w + 68)}" height="70" rx="35" fill="#1b150e" stroke="url(#tr-bronze)" stroke-width="4"/></g>`;
  }
  const order: Partial<Record<Perk['kind'], number>> = { travel: 0, minor: 1 };
  // Seen from far away the nodes of the shared tree are drawn bigger (--ns, set by TreeCanvas); the halves of a fork then move apart too.
  const twin = (p: Perk) => (p.fork ? m.nodes.find((q) => q.fork === p.fork && q.id !== p.id) : null);
  const place = (p: Perk) => {
    const { x, y } = m.at[p.id], t = twin(p), o = t ? m.at[t.id] : null, one = (v: number, w: number) => (v === w ? `${f(v)}px` : `calc(${f((v + w) / 2)}px + ${f((v - w) / 2)}px * var(--ns))`);
    return `--x:${one(x, o?.x ?? x)};--y:${one(y, o?.y ?? y)}`;
  };
  const drawn = (p: Perk) => {
    const c = color(p), s = m.sec[p.id];
    return `<g class="n k-${p.kind}${o.closed(p) ? ' closed' : ''}" data-i="${esc(p.id)}"${s >= 0 ? ` data-sec="${s}"` : ''} style="--c:${c};${place(p)}"${p.kind === 'travel' ? '' : ' tabindex="0"'} role="button" aria-label="${esc(o.name(p))}"><circle class="hit" r="${f((p.kind === 'start' ? RADIUS.start * crestSize(p) : RADIUS[p.kind]) + 12)}"/>${art(L, p, c).replace('#crest-CLASS', `#crest-${o.cls}`)}</g>`;
  };
  const spots: Record<string, Spot> = m.view === 'web' ? placeNames(m.nodes, m.at, o.name, reach) : {};
  const bits: Bit[] = m.nodes.map((p) => ({ id: p.id, ...m.at[p.id], on: order[p.kind] ?? 2, html: drawn(p), sign: nameOf(m, p, color(p), o.name(p), o.closed(p), spots[p.id]) }));
  if (m.view === 'branch') o.specs.forEach((s, i) => { const [x, y] = m.crowns[i]; bits.push({ id: '', x, y: y + 268, on: 2, html: '',
    sign: `<g class="lg"><text class="l spec" x="${x}" y="${y + 268}" dy=".6em" fill="${crownColor(s.id)}">${esc(s.name)}</text></g>` }); });
  const fog = m.fog.length ? fogArt(m) : '';
  // The full circles light up in the colour of their middle: have those lights ready.
  for (const c of m.circles) L.soft(c.color);
  return { defs: DEFS + L.defs, ground: g, bits, fog, dots: m.view === 'web' ? dotted(m, m.nodes, color) : '' };
}
/** The light of a colour that is on the tree already. */
export const lightOf = (c: string) => `url(#tl${c.replace(/\W/g, '')})`;
