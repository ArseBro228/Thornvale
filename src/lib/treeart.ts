// v0.34.7: what the skill tree looks like: where its nodes stand, how its vines run, which colour and icon a node has. The look comes from the
// drawing Arsen picked: bronze vines, set gems, painted crests. treedraw.ts puts it on a canvas (v0.45.2).
// v0.34.9: a subclass branch is a real tree; crowns.ts paints its wood and leaves.
import { CLASS_COLORS, WEB_TAGS, perkFx, type ClassId, type Perk, type PerkEffect } from './types';
import { isWhen } from './whenfx';
import { CROWNS, bough, crownColor, part, woodBox, type Curve, type Pt, type Wood } from './crowns';
import { HIDDEN_CLASSES } from './classinfo';
import { PLACES, WIDE, fogOver, spread, type Places } from './treespace';

const f = (v: number) => String(Math.round(v * 10) / 10);
const polar = (a: number, r: number, x = 0, y = 0): [number, number] => [x + Math.cos((a * Math.PI) / 180) * r, y + Math.sin((a * Math.PI) / 180) * r];

/** Line icons on a 24 x 24 box. */
export const ICON = {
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
export type Icon = keyof typeof ICON;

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
/** The icon of a node and the colour that goes with it. */
export function lookOf(p: Perk): [Icon, string] {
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
  const near: Record<string, string[]> = {};
  const edge = view === 'web' ? Math.max(1000, ...nodes.map((p) => Math.hypot(p.x, p.y))) : 0;
  const { sec, opens } = fogOver(view === 'web' ? nodes : [], edge);
  const ring = Math.round(Math.max(0, ...nodes.filter((p) => p.kind === 'start' && !HIDDEN_CLASSES.includes(p.start_class as ClassId)).map((p) => Math.hypot(p.x, p.y))));
  // The crowns of a subclass tree: the middle of each circle, and the named node over it.
  const caps = specs.map((id) => (view === 'branch' ? nodes.find((p) => p.ring_n && p.subclass_id === id) : null));
  const crowns = caps.map((p): Pt => [p?.x ?? 0, p?.y ?? 0]), first = caps[0], high = first && nodes.find((p) => p.subclass_id === first.subclass_id && p.kind === 'notable' && !p.ring);
  const up = first && high ? first.y - high.y : 268;
  for (const p of nodes) {
    sec[p.id] ??= -1;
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

// ------------------------------------------------------------------ shapes, lights and fog

/** The points of a star with n rays (r, and q between them), and of a regular shape; `o`: turned by so many degrees. */
export const star = (n: number, r: number, q: number, o = 0) => Array.from({ length: n * 2 }, (_, i) => polar((i * 180) / n + o, i % 2 ? q : r));
export const regular = (n: number, r: number, o = 0) => Array.from({ length: n }, (_, i) => polar((i * 360) / n + o, r));

/** The crests on no list are smaller: they stand between circles that were there first. */
export const crestSize = (p: Perk): number => (p.start_class === 'wanderer' ? 0.7 : HIDDEN_CLASSES.includes(p.start_class as ClassId) ? 0.62 : 1);

/** How much room a node takes for the names around it (the thorns of a named node and the rays of a crest count too). */
export const reach = (p: Perk) => (p.kind === 'start' ? 104 * crestSize(p) : p.kind === 'notable' ? 46 : RADIUS[p.kind]);

/** The light of each class over its land, and the one in the middle. */
export function lights(m: TreeMap) {
  const out: { x: number; y: number; r: number; c: string; a: number }[] = [];
  for (const p of m.nodes) if (p.kind === 'start' && p.start_class !== 'wanderer') {
    const { x, y } = m.at[p.id], c = nodeColor(p, ''), put = (far: number, r: number, a: number) => { const k = (far * WIDE) / Math.hypot(x, y); out.push({ x: x * k, y: y * k, r: r * WIDE, c, a }); };
    put(m.ring + 170, 620, 0.85);
    // v0.45.2: the same light over the land far behind a crest, wider and paler.
    if (m.edge > 3000 && !HIDDEN_CLASSES.includes(p.start_class as ClassId)) put(m.ring + 2200, 1350, 0.5);
  }
  return [...out, { x: 0, y: 0, r: (m.ring - 290) * 1.04 * WIDE, c: '#b98a45', a: 0.6 }];
}

/** The puffs of fog over the far lands: where each lies, how wide and how high it is, and how it is turned. */
export function fogPuffs(m: TreeMap): { sec: number; pale: boolean; x: number; y: number; rx: number; ry: number; turn: number }[] {
  let seed = 23;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const e = m.edge, wide = e / 2351, high = 0.7 + 0.3 * wide;   // the ring of fog is as much longer as the tree is bigger, and only a little deeper
  const puff = (sec: number, pale: boolean, r0: number, r1: number, w: number, h: number) => {
    const a = sec * 22.5 - 90 + (rnd() - 0.5) * 24, r = r0 + Math.sqrt(rnd()) * (r1 - r0), [x, y] = polar(a, r * WIDE);
    return { sec, pale, x, y, rx: w * wide * WIDE * (0.7 + rnd() * 0.7), ry: h * high * WIDE * (0.7 + rnd() * 0.7), turn: ((a + 75 + rnd() * 30) * Math.PI) / 180 };
  };
  return m.fog.flatMap((sec) => [...Array.from({ length: 13 }, () => puff(sec, false, e - 221, e + 269, 400, 260)), ...Array.from({ length: 5 }, () => puff(sec, true, e - 311, e + 149, 420, 120))]);
}
