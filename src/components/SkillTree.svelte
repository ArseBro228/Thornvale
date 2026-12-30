<script module lang="ts">
  import type { TreeMap, TreePicture } from '../lib/treeart';
  /** v0.42.3: working out a picture (where 1,100 nodes and their names go) takes longer than drawing it, and it is the same until the class, the
      nodes or the language change: the last one of each tree is kept for the next visit. */
  const drawn = new Map<string, { of: unknown[]; map: TreeMap; picture: TreePicture }>();
</script>

<script lang="ts">
  import { num } from '../lib/num';
  import { tick, untrack } from 'svelte';
  import { screen } from '../lib/screen.svelte';
  import { holdFocus } from '../lib/modal';
  import NavIcon from './NavIcon.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import TreeCanvas from './TreeCanvas.svelte';
  import { __t, dateLocale, i18n, plural, trObj } from '../lib/i18n/index.svelte';
  // v0.18.6: the Thornweb. One shared passive tree for every class (each starts at its own crest) and a small subclass
  // branch. v0.34.7: the wide web, with gates, forks, full circles, growing, cursed and combo nodes, drawn as a painting
  // (treeart.ts, TreeCanvas.svelte). This file knows the rules: what you can learn, the cheapest road, what it all adds up to.
  import { game, learnPerk, learnRoute, refundPerk, takeCrest, serverNow } from '../lib/game.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { crest, isSecret } from '../lib/secrets.svelte';
  import CrestSeal from './CrestSeal.svelte';
  import SpecChooser from './SpecChooser.svelte';
  import { artUrl } from '../lib/art';
  import { mapTree, nodeColor, openFog, paintTree, woodOf } from '../lib/treeart';
  import {
    COMING_CLASSES, EFFECT_GROUPS, GATE_COST, WEB_TAGS, effectBad, effectGlyph, tagName, className, describeEffect, perkFx, roleEffects,
    type Perk, type PerkEffect,
  } from '../lib/types';
  import { isWhen } from '../lib/whenfx';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const cls = $derived(c.class ?? 'wanderer');
  const mine = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const myRole = $derived(game.roles.find((r) => r.id === c.role));
  const atTrainer = $derived(!!c.class);

  let view = $state<'web' | 'branch'>('web');
  // v0.30.7: painted backdrops. The Thornweb has one shared picture (tree-web); the subclass branch shows its
  // subclass's own picture (tree-<subclass id>), else the shared one.
  const backdrop = $derived(view === 'branch' ? (artUrl(`tree-${c.role}`) ?? artUrl('tree-web')) : artUrl('tree-web'));
  const web = $derived(game.perks.filter((p) => p.class === 'web'));
  const branch = $derived(game.perks.filter((p) => p.class === 'branch' && p.req_role === c.role));
  const nodes = $derived(view === 'web' ? web : branch);
  const byId = $derived(Object.fromEntries(nodes.map((p) => [p.id, p])));
  const graft = $derived(nodes.find((p) => p.kind === 'graft') ?? null);
  /** v0.34.9: a named node on the circle of a crown that is not the hero's own. */
  const graftable = (p: Perk) => p.class === 'branch' && p.kind === 'notable' && !!p.ring && !!p.req_subclass && !hasSpec(p.req_subclass);
  const grafted = $derived(nodes.find((p) => graftable(p) && (me.perks[p.id] ?? 0) > 0) ?? null);
  const neighbours = $derived.by(() => {
    const n: Record<string, string[]> = {};
    for (const p of nodes) n[p.id] ??= [];
    for (const p of nodes)
      for (const l of p.links) {
        if (!byId[l]) continue;
        n[p.id].push(l);
        n[l].push(p.id);
      }
    // The graft holds on to one named node of any crown.
    if (graft && (me.perks[graft.id] ?? 0) > 0) for (const p of nodes) if (graftable(p)) { n[graft.id].push(p.id); n[p.id].push(graft.id); }
    return n;
  });

  const webStart = $derived(me.web_start ?? null);
  const branchStart = $derived(branch.find((p) => p.kind === 'start')?.id ?? null);
  const myStart = $derived(view === 'web' ? webStart : branchStart);
  const points = $derived(view === 'web' ? me.perk_points : (me.branch_points ?? 0));
  const owns = (p: Perk) => p.id === myStart || (me.perks[p.id] ?? 0) > 0;
  const hasSpec = (id: string | null) => !!id && c.subclass === id;
  const myGate = $derived(nodes.find((p) => p.kind === 'gate' && (me.perks[p.id] ?? 0) > 0) ?? null);
  const otherHalf = (p: Perk) => (p.fork ? nodes.find((q) => q.fork === p.fork && q.id !== p.id) ?? null : null);
  const cost = (p: Perk) => (p.kind === 'gate' ? GATE_COST : 1);

  /** Why the hero can never take this node right now, apart from connection and points. */
  function hardBlock(p: Perk): string | null {
    if (p.kind === 'start') return p.id === myStart ? __t('Your starting point') : isSecret(p.start_class) ? __t('A crest that is on no list') : __t('Another starting point');
    if (p.req_start && p.req_start !== cls) return p.req_start === 'wanderer' ? __t("Only for heroes on the Wanderer's Path") : __t('Only for those who began here');
    if (c.level < p.req_level) return __t('Needs level {0}', [p.req_level]);
    if (p.req_subclass && !hasSpec(p.req_subclass)) {
      const name = game.subclasses.find((s) => s.id === p.req_subclass)?.name ?? '';
      if (!graftable(p) || !graft) return __t('Needs the {0} specialization', [name]);
      if (!owns(graft)) return __t('Needs the {0} specialization, or the Graft', [name]);
      if (grafted && grafted.id !== p.id) return __t('Your graft already holds {0}', [grafted.name]);
    }
    const o = otherHalf(p);
    if (o && owns(o)) return __t('You chose the other half: {0}', [o.name]);
    if (p.kind === 'gate' && myGate && !owns(p)) return __t('You already keep a pair of gates open');
    return null;
  }
  const touches = (p: Perk) => (neighbours[p.id] ?? []).some((id) => byId[id] && owns(byId[id]));
  function blocker(p: Perk): string | null {
    if (owns(p)) return p.kind === 'start' ? __t('Your starting point') : __t('Owned');
    const h = hardBlock(p);
    if (h) return h;
    if (!myStart) return view === 'web' ? __t('Join a class first') : __t('Take a subclass first');
    if (!touches(p)) return __t('Connect it to your path first');
    if (points <= 0) return view === 'web' ? __t('No passive points left') : __t('No subclass points left');
    if (points < cost(p)) return __t('Needs {0} passive points', [cost(p)]);
    return null;
  }

  // ------------------------------------------------------------------ roads
  /** The cheapest way from what you own to every node: price and the node before it. Gates cost 3 to open, then you step
   *  through. Of two ways that cost the same, the one without a curse or a fork wins (hundredths of a point). */
  const ways = $derived.by(() => {
    const at = new Map<string, { d: number; from: string | null }>();
    const line: string[][] = [[]];
    for (const p of nodes) if (owns(p)) { at.set(p.id, { d: 0, from: null }); line[0].push(p.id); }
    if (!myStart) return at;
    for (let d = 0; d < line.length; d++)
      for (let i = 0; i < (line[d]?.length ?? 0); i++) {
        const id = line[d][i];
        if (at.get(id)!.d < d) continue;
        for (const nb of neighbours[id]) {
          const o = byId[nb];
          if (owns(o) || hardBlock(o)) continue;
          const nd = d + (o.gate === id ? 0 : cost(o) * 100 + (o.kind === 'curse' ? 5 : o.kind === 'fork' || o.kind === 'gate' ? 1 : 0)), old = at.get(nb);
          if (old && old.d <= nd) continue;
          at.set(nb, { d: nd, from: id });
          (line[nd] ??= []).push(nb);
        }
      }
    return at;
  });
  const priceOf = (id: string) => { const w = ways.get(id); return w ? Math.floor(w.d / 100) : null; };
  interface Road { all: string[]; learn: Perk[]; price: number }
  function road(p: Perk): Road | null {
    const w = ways.get(p.id);
    if (!w || owns(p)) return null;
    const all: string[] = [];
    for (let id: string | null = p.id; id && !owns(byId[id]); id = ways.get(id)!.from) all.unshift(id);
    // Opening one gate opens its pair: only the first of the two is learned.
    return { all, learn: all.filter((id, i) => !(i > 0 && byId[id].gate === all[i - 1])).map((id) => byId[id]), price: priceOf(p.id)! };
  }

  let selected = $state<string | null>(null);
  // v0.35.7: the crest of a class that is on no list. The hero walks to a node beside it and may take the class there.
  const sealed = (p: Perk) => view === 'web' && p.kind === 'start' && p.id !== myStart && isSecret(p.start_class);
  /** The cheapest node beside a crest, and its price; 0 when the hero stands there already. */
  function doorTo(p: Perk): { id: string; name: string; price: number } | null {
    let best: { id: string; name: string; price: number } | null = null;
    for (const id of neighbours[p.id] ?? []) {
      const q = byId[id], price = !q || q.req_start ? null : owns(q) ? 0 : priceOf(id);
      if (price !== null && (!best || price < best.price)) best = { id, name: nameOf(q), price };
    }
    return best;
  }
  async function take(p: Perk) {
    const name = startName(p);
    if (!(await confirm(__t('Leave your class and become {0}? Your class skills are forgotten and their skill points come back. All your attribute points and passive points come back too, and your tree begins again at this crest. Level, gear and gold stay. It costs nothing, and a trainer will take you back for the usual price.', [name]), { yes: 'Change class', danger: true }))) return;
    await takeCrest(p.id, p.start_class!, name);
  }
  // The window that tells of a new crest sends the hero here.
  $effect(() => {
    const p = crest.show ? game.perks.find((x) => x.class === 'web' && x.start_class === crest.show) : null;
    if (!p || !canvas) return;
    crest.show = null;
    view = 'web';
    void tick().then(() => go(p.id));
  });
  const sel = $derived(selected ? byId[selected] ?? null : null);
  const selRoad = $derived(sel ? road(sel) : null);
  /** Nodes with a name of their own on the way, so that nobody buys a curse by surprise. */
  const passes = $derived((selRoad?.learn ?? []).filter((p) => p.id !== sel?.id && !['travel', 'minor'].includes(p.kind)));

  // ------------------------------------------------------------------ the picture
  /** The five crowns from left to right. */
  const specs = $derived(branch.filter((p) => p.ring_n).sort((a, b) => a.x - b.x).map((p) => ({ id: p.subclass_id ?? '', name: game.subclasses.find((s) => s.id === p.subclass_id)?.name ?? '' })));
  const specIds = $derived(specs.map((s) => s.id));
  const startName = (p: Perk) => (view === 'branch' ? p.name : p.start_class === 'wanderer' ? __t('Wanderer') : COMING_CLASSES[p.start_class ?? ''] ?? className(p.start_class as never));
  const nameOf = (p: Perk) => (p.kind === 'start' ? startName(p) : p.name);
  const color = (p: Perk) => nodeColor(p, cls);
  const closed = (p: Perk) => p.kind === 'start' && !!COMING_CLASSES[p.start_class ?? ''];
  const drawing = $derived.by(() => {
    const of = [game.perks, cls, c.role, JSON.stringify(specs), i18n.lang, i18n.rev], had = drawn.get(view);
    if (had?.of.every((x, i) => x === of[i])) return had;
    const map = mapTree(view, nodes, specIds, cls), now = { of, map, picture: paintTree(map, { cls, specs, name: nameOf, closed }) };
    drawn.set(view, now);
    return now;
  });
  const map = $derived(drawing.map);
  const picture = $derived(drawing.picture);
  const wood = $derived(view === 'branch' && nodes.length ? woodOf(map, specIds, c.subclass ?? null) : null);

  const own = $derived(new Set(nodes.filter((p) => (me.perks[p.id] ?? 0) > 0).map((p) => p.id)));
  const open = $derived(new Set(nodes.filter((p) => !owns(p) && !blocker(p)).map((p) => p.id)));
  const off = $derived(new Set(nodes.filter((p) => !owns(p) && ((p.fork && owns(otherHalf(p) ?? p)) || (p.kind === 'gate' && myGate))).map((p) => p.id)));
  const deed = (p: Perk) => me.deeds?.[p.grow?.deed ?? ''] ?? 0;
  /** How far a growing node is grown, in whole steps (as the server counts). */
  const grownPart = (p: Perk) => (p.grow ? Math.floor(Math.min(1, deed(p) / p.grow.goal) * p.grow.steps + 1e-9) / p.grow.steps : 1);
  const grown = $derived(Object.fromEntries(nodes.filter((p) => p.grow).map((p) => [p.id, Math.min(1, deed(p) / p.grow!.goal)])));

  // ------------------------------------------------------------------ search and filters
  /** The families of WEB_TAGS in the order they are shown: the key is compared, the value is read. */
  const FAMILY = trObj({ Style: 'Style', Element: 'Element', Defence: 'Defence', Utility: 'Utility' });
  const KINDS: { kind: Perk['kind']; name: string }[] = [
    { kind: 'keystone', name: __t('Keystones') }, { kind: 'gate', name: __t('Gates') }, { kind: 'fork', name: __t('Forks') }, { kind: 'grow', name: __t('Growing') },
    { kind: 'curse', name: __t('Cursed') }, { kind: 'combo', name: __t('Combo and answer') }, { kind: 'sigil', name: __t('Sigils') }, { kind: 'graft', name: __t('Graft') },
  ];
  let query = $state('');
  let tagOn = $state<Set<string>>(new Set());
  let kindOn = $state<Set<string>>(new Set());
  let hl = $state<PerkEffect | null>(null);
  const filtering = $derived(!!query.trim() || tagOn.size > 0 || kindOn.size > 0 || !!hl);
  const fxOf = (p: Perk) => [...perkFx(p), ...(p.ring_fx ? (Object.entries(p.ring_fx) as [PerkEffect, number][]) : [])];
  function hit(p: Perk) {
    const qq = query.trim().toLowerCase();
    if (qq && !(nameOf(p) + ' ' + fxOf(p).map(([k, v]) => describeEffect(k, v, c.class)).join(' ') + ' ' + (p.branch ?? '') + ' ' + (p.rule ?? '')).toLowerCase().includes(qq)) return false;
    if (tagOn.size && !(p.tags ?? []).some((t) => tagOn.has(t))) return false;
    if (kindOn.size && !kindOn.has(p.kind)) return false;
    if (hl && !fxOf(p).some(([k]) => k === hl)) return false;
    return true;
  }
  const lit = $derived(filtering ? new Set(nodes.filter(hit).map((p) => p.id)) : null);
  const fogOpen = $derived(openFog(map, myStart ? [myStart, ...own] : own));
  const seen = (p: Perk) => (map.sec[p.id] ?? -1) < 0 || fogOpen.has(map.sec[p.id]);
  const hits = $derived(!lit ? [] : nodes.filter((p) => lit.has(p.id) && !['travel', 'minor', 'start'].includes(p.kind) && seen(p))
    .map((p) => ({ p, price: owns(p) ? 0 : priceOf(p.id) })).sort((a, b) => (a.price ?? 999) - (b.price ?? 999)));
  const inFog = $derived(!lit ? 0 : nodes.filter((p) => lit.has(p.id) && !seen(p)).length);
  const flip = (set: Set<string>, t: string) => { const n = new Set(set); if (n.has(t)) n.delete(t); else n.add(t); return n; };

  // ------------------------------------------------------------------ circles and totals
  /** The circle a node stands in (or is the middle of): its middle, and how much of it you own. */
  function circleOf(p: Perk) {
    const m = p.ring_n ? p : p.ring ? byId[p.ring] : null;
    if (!m?.ring_n || !m.ring_fx) return null;
    return { m, n: nodes.filter((q) => q.ring === m.id && owns(q)).length, need: m.ring_n };
  }
  const ownedAll = $derived(game.perks.filter((p) => (p.class === 'web' || p.class === 'branch') && (me.perks[p.id] ?? 0) > 0));
  const totals = $derived.by(() => {
    const t = new Map<PerkEffect, { v: number; n: number }>();
    const add = (k: PerkEffect, v: number) => { const cur = t.get(k) ?? { v: 0, n: 0 }; t.set(k, { v: cur.v + v, n: cur.n + 1 }); };
    const rings = new Map<string, number>();
    for (const p of ownedAll) {
      const part = grownPart(p);
      if (part > 0) for (const [k, v] of perkFx(p)) add(k, v * part);
      if (p.ring) rings.set(p.ring, (rings.get(p.ring) ?? 0) + 1);
    }
    for (const p of [...web, ...branch]) if (p.ring_n && p.ring_fx && (rings.get(p.id) ?? 0) >= p.ring_n)
      for (const [k, v] of Object.entries(p.ring_fx) as [PerkEffect, number][]) add(k, v);
    return t;
  });
  const grouped = $derived(EFFECT_GROUPS.map((g) => ({
    title: g.title,
    rows: g.keys.filter((k) => Math.abs(totals.get(k)?.v ?? 0) > 1e-9).map((k) => [k, totals.get(k)!] as const),
  })).concat([
    { title: 'At the right moment', rows: [...totals.entries()].filter(([k, t]) => Math.abs(t.v) > 1e-9 && isWhen(k)) },
    { title: 'Other', rows: [...totals.entries()].filter(([k, t]) => Math.abs(t.v) > 1e-9 && !isWhen(k) && !EFFECT_GROUPS.some((g) => g.keys.includes(k))) },
  ]).filter((g) => g.rows.length));
  /** The rules you live by (keystones with a rule of their own). */
  const rules = $derived(ownedAll.filter((p) => p.rule && p.kind !== 'sigil'));
  const webSpent = $derived(ownedAll.filter((p) => p.class === 'web').length + (web.some((p) => p.kind === 'gate' && (me.perks[p.id] ?? 0) > 0) ? GATE_COST - 2 : 0));
  const branchSpent = $derived(ownedAll.filter((p) => p.class === 'branch').length);

  // ------------------------------------------------------------------ words
  function deedText(p: Perk): string {
    const n = p.grow!.goal;
    switch (p.grow!.deed) {
      case 'night': return __t('Win {0} fights at night', [n]);
      case 'boss': return __t('Defeat {0} bosses', [n]);
      case 'party': return __t('Win {0} fights beside a party', [n]);
      case 'blows': return __t('Take {0} blows', [n]);
      case 'combos': return __t('Land {0} combos', [n]);
      case 'crits': return __t('Land {0} critical hits', [n]);
      case 'breaks': return __t('Break the Poise of {0} foes', [n]);
      case 'long': return __t('Win {0} fights that last 10 turns or more', [n]);
      case 'close': return __t('Win {0} fights with less than a quarter of your health left', [n]);
      case 'clean': return __t('Win {0} fights without losing any health', [n]);
      default: return __t('Win {0} fights', [n]);
    }
  }
  /** Which lands a gate stands between. */
  function landsAt(id: string): string {
    const g = byId[id];
    if (!g) return '';
    return nodes.filter((p) => p.kind === 'start' && p.start_class !== 'wanderer').map((p) => ({ p, d: Math.hypot(p.x - g.x, p.y - g.y) })).filter((x) => x.d < 460)
      .sort((a, b) => a.d - b.d).slice(0, 2).map((x) => startName(x.p)).join(', ');
  }
  function kindName(p: Perk): string {
    switch (p.kind) {
      case 'start': return view === 'web' ? (sealed(p) ? __t('A class that is on no list') : closed(p) ? __t('Class still to come') : __t('Starting point')) : __t('Subclass root');
      case 'travel': return __t('Path node');
      case 'minor': return __t('Small node');
      case 'notable': return p.mastery ? __t('Mastery (works while you own it; Class Masters can strengthen it)') : __t('Named node');
      case 'keystone': return view === 'web' ? __t('Keystone, a big gain with a cost') : p.ring_n ? __t('Heart of the crown') : __t('Top of the crown');
      case 'sigil': return __t('Sigil node');
      case 'gate': return __t('Gate to the other side of the tree');
      case 'fork': return __t('Fork, you can own one of the two');
      case 'grow': return __t('Growing node');
      case 'curse': return __t('Cursed node, big power with a price');
      case 'combo': return __t('Combo and answer node');
      case 'graft': return __t('Graft, a place for a node of another crown');
      default: return __t('Root');
    }
  }

  let openFx = $state(true);
  let openFind = $state(false);
  let big = $state(false);
  let canvas = $state<ReturnType<typeof TreeCanvas>>();
  let field = $state<HTMLElement>();
  async function go(id: string) {
    selected = id;
    if (hand) { findOpen = false; await tick(); settle(); }   // the card is there first: then the node is put in what it leaves free
    canvas?.centreOn(id, view === 'web' ? 0.5 : 0.7);
    field?.scrollIntoView({ block: 'nearest' });
  }

  // ------------------------------------------------------------------ the phone
  // v0.43.5: on a phone the tree was a small window in a long page, and the text of a chosen node pushed it away. Now the tree is the
  // whole screen: a row on top (back, which tree), the chosen node in a card at the bottom, find and effects in a sheet.
  const hand = $derived(screen.hand && !!webStart);
  let card = $state<HTMLElement>(), cardH = $state(0), cardW = $state(0), findOpen = $state(false);
  let chooser = $state<ReturnType<typeof SpecChooser>>();
  const found = $derived(lit?.size ?? 0);
  function settle() {
    const el = card?.isConnected ? card : null;
    canvas?.cover(el && !screen.flat ? el.offsetHeight : 0, el && screen.flat ? el.offsetWidth : 0, selected);   // on its side the card stands at the right
  }
  $effect(() => { if (hand) { void [selected, card, cardH, cardW, screen.flat, canvas]; void tick().then(settle); } });
  const clearFind = () => { query = ''; tagOn = new Set(); kindOn = new Set(); hl = null; };
  const leave = () => { game.perksView = 'skills'; };
  /** Escape, and the phone's Back button: first the card, then the tree. */
  function onBackKey(e: KeyboardEvent) {
    if (e.key !== 'Escape' || e.defaultPrevented) return;
    e.preventDefault(); e.stopPropagation();
    if (selected) selected = null; else leave();
  }
  // v0.18.8: the subclass (level 10) and specialization (level 20) pickers sit on top of the tree until both are chosen.
  const specChoice = $derived(!!c.class && !mine);
  /** A subclass or a specialization can be chosen now and is not yet. */
  const pathNow = $derived(specChoice && c.level >= ((c.role ? me.spec_level : me.role_level) ?? 10));
  /** Settled when the page opens: the tree does not jump down with the last point. */
  const toSpend = untrack(() => me.perk_points > 0);
  const freeWeek = $derived(!!me.free_respec_until && new Date(me.free_respec_until).getTime() > serverNow());
  const learnText = (p: Perk) => (p.kind === 'gate' ? __t('Open the gates ({0} points)', [GATE_COST]) : __t('Learn (1 point)'));
</script>

{#snippet effects(list: [PerkEffect, number][], part = 1)}
  <ul class="fxl small">
    {#each list as [k, v] (k)}<li class:bad={effectBad(k, v)}><span class="g">{effectGlyph(k)}</span> <span>{describeEffect(k, v * part, c.class)}</span></li>{/each}
  </ul>
{/snippet}

{#snippet howTo()}
  <Info label="How it works">
    <p><strong>The Thornweb</strong> is one great tree for every class. You start at your class crest and grow outward: any node that touches one you own can be learned. You get 1 passive point a level and 1 more every 5 levels. Tap a far node to see the cheapest route and learn it in one go.</p>
    <p><strong>Circles.</strong> Own a whole circle and it wakes one more power.</p>
    <p><strong>Gates</strong> stand in pairs on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side. You can keep one pair open.</p>
    <p><strong>Forks</strong> give you one of two powers, never both. <strong>Growing</strong> nodes get stronger with what you do. <strong>Cursed</strong> nodes give a lot and take something. <strong>Combo and answer</strong> nodes change how those work.</p>
    <p><strong>Keystones</strong> change how you fight. No node asks for a level: the stronger it is, the further out it stands and the more points the road to it takes. Diamond nodes unlock Sigils. The far lands lie in fog until you own a node near them.</p>
    <p><strong>Your subclass branch</strong> is a tree of its own with points of its own: 1 at level 10, then 2 every 5 levels. The trunk is for everyone of your subclass, each crown belongs to one specialization, and the best nodes stand at the tips of the crowns and the roots. With the <strong>Graft</strong> you take one named node from another crown.</p>
    <p>Give back one node at your class trainer ({(me.node_refund_cost ?? 0) > 0 ? `${num(me.node_refund_cost)} gold` : 'free now'}), or reset everything there.</p>
  </Info>
{/snippet}

{#snippet summary()}
  <div class="small muted">
    {webSpent} on the web · {branchSpent} on the branch{#if mine}{' · ★ '}{mine.name}{/if}
  </div>
  {#if freeWeek}<p class="small good">Resets and single-node refunds are free until {new Date(me.free_respec_until!).toLocaleDateString(dateLocale())}.</p>{/if}
{/snippet}

{#snippet kindLine(p: Perk)}
  <div class="small muted">{kindName(p)}{(p.kind === 'minor' || p.kind === 'notable' || p.kind === 'sigil') && p.branch && p.branch !== p.name ? ` · ${p.branch}` : ''}{p.req_level > 1 ? ' · ' + __t('level {0}', [p.req_level]) : ''}</div>
{/snippet}

<!-- Everything a node says about itself, under its name. -->
{#snippet nodeText(p: Perk)}
  {@const half = otherHalf(p)}
  {@const circle = circleOf(p)}
  {#if p.tags?.length}
    <div class="tags">{#each p.tags as t (t)}<span class="tag" style="--t:{WEB_TAGS[t]?.color ?? 'var(--muted)'}">{tagName(t)}</span>{/each}</div>
  {/if}
  {#if perkFx(p).length}{@render effects(perkFx(p))}{/if}
  {#if p.rule}<p class="small rule">{p.rule}</p>{/if}
  {#if p.grow}
    {@const part = grownPart(p)}
    <div class="small growth">
      <div>{deedText(p)}: <strong>{Math.min(deed(p), p.grow.goal)} of {p.grow.goal}</strong></div>
      <div class="bar"><i style="width:{Math.min(100, (deed(p) / p.grow.goal) * 100)}%"></i></div>
      <div class="muted">{part >= 1 ? 'Full grown.' : part > 0 ? `Gives ${Math.round(part * 100)}% of this now and grows in ${p.grow.steps} steps.` : `Gives nothing yet and grows in ${p.grow.steps} steps.`} What you did before you learn it counts too.</div>
    </div>
  {/if}
  {#if half}
    <button class="half" style="--c:{color(half)}" onclick={() => (selected = half.id)}><span class="small muted">The other half</span><b>{half.name}</b>{@render effects(perkFx(half))}</button>
  {/if}
  {#if p.kind === 'gate' && p.gate}
    <p class="small">Opens a way to the far side of the tree: <strong>{landsAt(p.gate)}</strong>. Both gates count as one node, and each side is a place to grow from.</p>
  {/if}
  {#if circle && (p.ring_n || p.ring)}
    <div class="ringbox small" class:full={circle.n >= circle.need}>
      <b>{circle.n >= circle.need ? __t('The circle is full') : __t('Full circle: {0} of {1}', [circle.n, circle.need])}</b>
      {@render effects(Object.entries(circle.m.ring_fx!) as [PerkEffect, number][])}
    </div>
  {/if}
  {#if sealed(p)}<CrestSeal cls={p.start_class!} door={doorTo(p)} {points} busy={game.busy || !!c.action || me.battle?.status === 'active'} ongo={go} ontake={() => take(p)} />
  {:else if p.kind === 'start' && view === 'web'}<p class="small">{p.id === myStart ? 'Every node you learn grows from here.' : closed(p) ? 'This crest stays closed until the update that brings the class. Its land is open to everyone already.' : 'The start of another class. You can reach its land, but not walk through its crest.'}</p>{/if}
  {#if p.flavor}<p class="small muted"><em>{p.flavor}</em></p>{/if}
{/snippet}

<!-- What can be done with it. `brief`: the button says the price of a road already (the card of a phone). -->
{#snippet nodeDo(p: Perk, brief = false)}
  {@const why = blocker(p)}
  {@const far = !!why && !!selRoad && !owns(p) && selRoad.learn.length > 1}
  {#if why && !owns(p) && p.kind !== 'start' && !(brief && far)}<p class="small warn">{why}.</p>{/if}
  {#if !why}
    <button class="primary wide" disabled={game.busy} onclick={() => learnPerk(p.id)}>{learnText(p)}</button>
  {:else if far && selRoad}
    {#if !brief || selRoad.price > points}<p class="small">Cheapest route from your path: <strong>{plural(selRoad.price, 'point', 'points')}</strong>{selRoad.price > points ? ` (you have ${points})` : ''}.</p>{/if}
    {#if passes.length}<p class="small">On the way: {#each passes as q, i (q.id)}{i ? ', ' : ''}<span class:bad={q.kind === 'curse'}>{q.name}</span>{/each}.</p>{/if}
    <button class="primary wide" disabled={game.busy || selRoad.price > points} onclick={() => learnRoute(selRoad.learn.map((p) => p.id))}>
      Learn the route ({selRoad.price} points)
    </button>
  {:else if owns(p) && p.kind !== 'start'}
    <button class="wide" disabled={game.busy || !atTrainer} onclick={() => refundPerk(p.id)}
      title="At your class trainer in the class hall">{p.kind === 'gate' ? 'Close the gates' : 'Refund'} ({(me.node_refund_cost ?? 0) > 0 ? `${num(me.node_refund_cost)} gold` : 'free'}, at your trainer)</button>
  {/if}
{/snippet}

<!-- `brief` (a phone): while words are typed, what they find comes right under them, not under all the chips. -->
{#snippet findBody(brief = false)}
  <input class="find" type="search" placeholder="Search names and effects" bind:value={query} aria-label="Search nodes" />
  {#if !(brief && query.trim())}
    <div class="fx-g small muted">Kind of node</div>
    <div class="chips">
      {#each KINDS.filter((k) => nodes.some((p) => p.kind === k.kind)) as k (k.kind)}<button class="chip small" style="--t:#c9a14a" aria-pressed={kindOn.has(k.kind)} onclick={() => (kindOn = flip(kindOn, k.kind))}>{k.name}</button>{/each}
    </div>
  {#each Object.entries(FAMILY) as [fam, name] (fam)}
    <div class="fx-g small muted">{name}</div>
    <div class="chips">
      {#each Object.entries(WEB_TAGS).filter(([, t]) => t.family === fam) as [t, info] (t)}
        <button class="chip small" style="--t:{info.color}" aria-pressed={tagOn.has(t)} onclick={() => (tagOn = flip(tagOn, t))}><i></i>{tagName(t)}</button>
      {/each}
    </div>
  {/each}
  {/if}
  {#if filtering}
    <button class="link small" onclick={() => { query = ''; tagOn = new Set(); kindOn = new Set(); hl = null; }}>Clear filters</button>
    <ul class="hits small">
      {#each hits.slice(0, 14) as h (h.p.id)}
        <li><button class="fx" onclick={() => go(h.p.id)}><span class="dot" style="background:{color(h.p)}"></span><span class="grow">{h.p.name}</span><span class="src muted">{owns(h.p) ? 'owned' : h.price === null ? 'closed for you' : plural(h.price, 'point', 'points')}</span></button></li>
      {/each}
    </ul>
    {#if hits.length > 14}<p class="small muted">And {hits.length - 14} more, lit on the tree.</p>{/if}
    {#if inFog}<p class="small muted">{plural(inFog, 'match lies', 'matches lie')} in the fog.</p>{/if}
  {/if}
{/snippet}

{#snippet effectsBox()}
  <div class="sec">
    <button class="sec-h" onclick={() => (openFx = !openFx)} aria-expanded={openFx}>
      <span>Your effects</span><span class="small muted">{totals.size || 'none yet'} {openFx ? '▾' : '▸'}</span>
    </button>
    {#if openFx}
      {#if !totals.size}<p class="small muted">Everything your web and branch give you adds up here.</p>{/if}
      {#each grouped as g, i (i)}
        <div class="fx-g small muted">{g.title}</div>
        <ul class="totals small">
          {#each g.rows as [eff, t] (eff)}
            <li>
              <button class="fx" class:on={hl === eff} class:bad={effectBad(eff, t.v)} onclick={() => (hl = hl === eff ? null : eff)} title="Light these nodes in the tree">
                <span class="g">{effectGlyph(eff)}</span>
                <span class="grow">{describeEffect(eff, t.v, c.class)}</span>
                <span class="src muted">{t.n} node{t.n === 1 ? '' : 's'}</span>
              </button>
            </li>
          {/each}
        </ul>
      {/each}
      {#if rules.length}
        <div class="fx-g small muted">Rules you live by</div>
        <ul class="totals small plain">{#each rules as r (r.id)}<li><span class="g">✦</span> <span><b>{r.name}.</b> {r.rule}</span></li>{/each}</ul>
      {/if}
      {#if myRole}
        <div class="fx-g small muted">From your subclass ({myRole.name})</div>
        <ul class="totals small plain">
          {#each roleEffects(myRole) as e}<li class:bad={!e.good}><span class="g">◇</span> {e.text}</li>{/each}
        </ul>
      {/if}
    {/if}
  </div>
{/snippet}

{#snippet whichTree()}
  <Tabs label="Which tree" value={view} onpick={(v) => { view = v as typeof view; selected = null; }} tabs={[
    { id: 'web', label: __t('The Thornweb'), points: me.perk_points || undefined },
    { id: 'branch', label: hand ? __t(myRole?.name ?? 'Subclass') : myRole ? __t('{0} branch', [myRole.name]) : __t('Subclass branch'), points: me.branch_points || undefined }]} />
{/snippet}

{#snippet paint(phone: boolean)}
  <TreeCanvas bind:this={canvas} hand={phone} {map} {picture} {wood} graft={grafted ? [graft!.id, grafted.id] : null} {own} {open} {off} {lit} {grown} {backdrop} {selected} route={new Set(selRoad?.all ?? [])} startId={myStart} bind:big onpick={(id) => (selected = id)}>
    {#snippet tools()}
      <button class="ik" class:on={filtering} onclick={() => (findOpen = true)} aria-label="Find and filter" title="Find and filter" aria-haspopup="dialog"><NavIcon name="search" size={22} /></button>
    {/snippet}
  </TreeCanvas>
{/snippet}

{#if hand}
  <!-- v0.43.5: the whole screen. Above the tab bar, under the windows, fights and calls. -->
  <div class="hand" role="dialog" aria-label={__t('Skill tree')} tabindex="-1" {@attach holdFocus} onkeydown={onBackKey}>
    <div class="hbar">
      <button class="back" onclick={leave} aria-label="Back" title="Back"><NavIcon name="left" /></button>
      {@render whichTree()}
    </div>
    <div class="hbody">
      {#if view === 'branch' && !branchStart}
        <div class="hmsg">
          <p class="muted">Your subclass branch opens at level {me.role_level ?? 10}, when you choose a subclass at your class trainer.</p>
          <SpecChooser />
        </div>
      {:else}
        {@render paint(true)}
        <div class="chips-on">
          {#if pathNow}<button class="chip primary" onclick={() => chooser?.show()}>{c.role ? __t('Choose a specialization') : __t('Choose your subclass')}</button>{/if}
          {#if filtering}<button class="chip on" onclick={clearFind}>✕ {__t('Clear filters')} ({found})</button>{/if}
        </div>
        {#if sel}
          <div class="ncard" style="--c:{color(sel)}" bind:this={card} bind:offsetHeight={cardH} bind:offsetWidth={cardW}>
            <div class="nhead">
              <div class="grow"><strong class="name">{nameOf(sel)}</strong>{@render kindLine(sel)}</div>
              <button class="x" onclick={() => (selected = null)} aria-label="Close">✕</button>
            </div>
            {#key sel.id}<div class="nbody said">{@render nodeText(sel)}</div>{/key}
            <div class="nfoot said">{@render nodeDo(sel, true)}</div>
          </div>
        {/if}
      {/if}
    </div>
    {#if pathNow}<SpecChooser quiet bind:this={chooser} />{/if}
  </div>
  {#if findOpen}
    <PhoneSheet title={__t('Skill tree')} info={howTo} onclose={() => (findOpen = false)}>
      {@render summary()}
      {@render findBody(true)}
      <div class="in-sheet">{@render effectsBox()}</div>
      {#snippet foot()}{#if filtering}<button class="primary wide" onclick={() => (findOpen = false)}>{__t('Show on the tree')} ({found})</button>{/if}{/snippet}
    </PhoneSheet>
  {/if}
{:else}
<div class="tree-root">
  <!-- v0.40.9: whoever comes to spend points sees the tree at once; the choice of a path waits below it. -->
  {#if specChoice && !toSpend}<SpecChooser />{/if}

  <div class="ws panel" class:big>
    <div class="canvas" bind:this={field}>
      <div class="tb">
        {@render whichTree()}
        <!-- v0.22.20: the points you can still spend on the tree in front of you, big and always on screen. -->
        <span class="left" class:have={points > 0} role="status"><b>{points}</b> {plural(points, 'point to spend', 'points to spend').slice(String(points).length + 1)}</span>
      </div>
      {#if view === 'web' && !webStart}
        <p class="muted pad">Your place on the Thornweb appears once you join a class. Trainers stand in the class hall of Hearthmoor and in the cities of the mainland: pass the trial of one of them. Your passive points wait for you until then.</p>
      {:else if view === 'branch' && !branchStart}
        <p class="muted pad">Your subclass branch opens at level {me.role_level ?? 10}, when you choose a subclass at your class trainer.</p>
      {:else}
        {@render paint(false)}
      {/if}
    </div>

    <aside class="side">
      <div class="head">
        <h2>Skill tree{@render howTo()}</h2>
        {@render summary()}
      </div>

      {#if sel}
        <div class="detail said" style="--c:{color(sel)}">
          <strong class="name">{nameOf(sel)}</strong>
          {@render kindLine(sel)}
          {@render nodeText(sel)}
          {@render nodeDo(sel)}
        </div>
      {:else}
        <p class="small muted pad">Pick a node to read it, see its route and learn it here.</p>
      {/if}

      <div class="sec">
        <button class="sec-h" onclick={() => (openFind = !openFind)} aria-expanded={openFind}>
          <span>Find and filter</span><span class="small muted">{#if filtering}<span class="fon">{tagOn.size + kindOn.size + (query.trim() ? 1 : 0) + (hl ? 1 : 0)} on</span>{/if} {openFind ? '▾' : '▸'}</span>
        </button>
        {#if openFind}{@render findBody()}{/if}
      </div>

      {@render effectsBox()}
    </aside>
  </div>
  {#if specChoice && toSpend}<SpecChooser />{/if}
</div>
{/if}

<style>
  .tree-root { display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; }
  .ws { display: grid; grid-template-columns: minmax(0, 1fr) 24rem; gap: 0; padding: 0; flex: 1 1 0; min-height: 30rem; overflow: hidden; }
  .canvas { display: flex; flex-direction: column; min-width: 0; min-height: 0; padding: 0.5rem; background: radial-gradient(circle at 50% 50%, #231e16 0, #16130f 60%, #100e0b 100%); }
  .side { border-left: 1px solid var(--line); overflow-y: auto; padding: 0.75rem; display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; background: color-mix(in srgb, var(--panel-2) 45%, var(--panel)); }
  .side h2 { margin: 0; font-size: 1.05rem; }
  .side .head p { margin: 0.4rem 0 0; }
  .pad { padding: 0.75rem; }
  .good { color: var(--good); }
  .tb { display: flex; align-items: center; gap: 0.6rem; margin-bottom: 0.4rem; }
  .tb :global(.vt) { flex: 1; }
  .sec { border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .sec-h { display: flex; justify-content: space-between; align-items: baseline; width: 100%; background: none; border: 0; padding: 0.1rem 0; color: var(--text); font: inherit; font-weight: 600; cursor: pointer; text-align: left; min-height: 0; }
  .sec p { margin: 0.3rem 0; }
  .fx-g { margin-top: 0.5rem; text-transform: uppercase; letter-spacing: 0.05em; font-size: max(0.72rem, var(--fs-min)); }
  .fx { display: flex; gap: 0.35rem; align-items: baseline; width: 100%; min-height: 0; text-align: left; background: none; border: 1px solid transparent; border-radius: 6px; padding: 0.15rem 0.3rem; color: var(--text); cursor: pointer; font: inherit; line-height: 1.3; }
  .fx:hover { border-color: var(--line); }
  .fx.on { border-color: var(--accent); background: var(--chosen); }
  .fx.bad, .totals li.bad, .fxl li.bad { color: var(--bad-text); }
  .fx .src { font-size: max(0.72rem, var(--fs-min)); white-space: nowrap; }
  .grow { flex: 1; min-width: 0; }
  .find { width: 100%; margin: 0.35rem 0 0.1rem; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .chip { min-height: 28px; padding: 0 0.5rem; border-radius: 14px; display: inline-flex; gap: 0.3rem; align-items: center; }
  .chip i { width: 0.55rem; height: 0.55rem; border-radius: 50%; display: inline-block; background: var(--t); }
  /* v0.22.20: a filter that is on is filled with its own colour, so it cannot be mistaken for one that is off. */
  .chip[aria-pressed='true'] { border-color: #fff6d8; background: var(--t); color: #15110b; font-weight: 700; box-shadow: 0 0 0 2px color-mix(in srgb, var(--t) 45%, transparent), 0 0 12px color-mix(in srgb, var(--t) 55%, transparent); }
  .chip[aria-pressed='true'] i { background: #15110b; }
  .fon { color: #15110b; background: var(--accent); border-radius: 999px; padding: 0 0.45rem; font-weight: 700; }
  .left { margin-left: auto; align-self: center; display: inline-flex; align-items: center; gap: 0.4rem; padding: 0.15rem 0.7rem 0.15rem 0.2rem; border-radius: 999px; border: 1px solid var(--line); color: var(--muted); background: var(--panel-2); white-space: nowrap; }
  .left b { display: inline-grid; place-items: center; min-width: 1.7rem; height: 1.7rem; padding: 0 0.35rem; border-radius: 999px; border: 2px solid var(--line); font-family: var(--font-body); font-size: 1.05rem; font-variant-numeric: tabular-nums; }
  .left.have { border-color: var(--good); color: var(--good); background: color-mix(in srgb, var(--good) 16%, var(--panel)); font-weight: 600; }
  .left.have b { background: var(--good); border-color: var(--good); color: #10200c; }
  .ws.big { position: fixed; inset: 0.5rem; z-index: 60; height: auto; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }



  .detail { border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.6rem 0.7rem; background: var(--panel); }
  .said p { margin: 0.35rem 0; }
  .said .wide, .wide { width: 100%; margin-top: 0.3rem; }
  .said .rule { border-left: 2px solid var(--c); padding-left: 0.5rem; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .tags { display: flex; flex-wrap: wrap; gap: 0.25rem; margin: 0.35rem 0 0.1rem; }
  .tag { font-size: max(0.75rem, var(--fs-min)); padding: 0 0.45rem; border-radius: 10px; border: 1px solid var(--t); color: var(--t); }
  .fxl { list-style: none; padding: 0; margin: 0.35rem 0; }
  .fxl .g, .totals .g { color: var(--accent); display: inline-block; width: 1.3rem; flex: none; }
  .warn { color: var(--muted); }
  .fxl li, .totals.plain li { display: flex; gap: 0.15rem; align-items: baseline; }
  .bad { color: var(--bad-text); }
  /* v0.34.7: the other half of a fork, a circle, a growing node */
  .half { display: block; width: 100%; height: auto; text-align: left; margin: 0.5rem 0 0.2rem; padding: 0.45rem 0.6rem; border: 1px dashed color-mix(in srgb, var(--c) 60%, var(--line)); border-radius: 8px; background: var(--panel-2); color: var(--text); font: inherit; line-height: 1.35; white-space: normal; }
  .half b { display: block; color: var(--c); }
  .half :global(.fxl) { margin: 0.1rem 0 0; }
  .ringbox { margin: 0.5rem 0; padding: 0.4rem 0.6rem; border-radius: 8px; border: 1px solid color-mix(in srgb, var(--c) 45%, var(--line)); background: var(--panel-2); }
  .ringbox.full { border-color: #ffe39a; background: color-mix(in srgb, #ffe39a 12%, var(--panel-2)); }
  .ringbox.full b { color: #ffe39a; }
  .ringbox .fxl { margin: 0.15rem 0 0; }
  .growth { margin: 0.45rem 0; }
  .growth .bar { height: 7px; border-radius: 99px; background: #2c3524; margin: 0.3rem 0; overflow: hidden; }
  .growth .bar i { display: block; height: 100%; background: #9fe07f; }
  .hits { list-style: none; padding: 0; margin: 0.35rem 0 0; }
  .hits .fx { min-height: 2rem; align-items: center; }
  .hits .dot { width: 0.6rem; height: 0.6rem; border-radius: 50%; flex: none; }
  .totals { list-style: none; padding: 0; margin: 0.15rem 0 0; }
  .totals li { margin: 0.05rem 0; }
  .totals.plain li { padding: 0.1rem 0.3rem; }

  @media (pointer: coarse) { .sec-h, .fx, .chip { min-height: 40px; } .sec-h, .fx { align-items: center; } }
  @media (max-width: 860px) {
    .ws { display: flex; flex-direction: column; flex: none; min-height: 0; overflow: visible; }
    .ws.big { overflow-y: auto; }
    .canvas { height: 66dvh; min-height: 24rem; }
    .side { border-left: 0; border-top: 1px solid var(--line); overflow: visible; }
    /* The tabs carry the same number in their green badge. */
    .tb .left { display: none; }
  }

  /* v0.43.5: the tree on a phone. */
  .hand { position: fixed; inset: 0; z-index: var(--z-place); display: flex; flex-direction: column; background: #100e0b; outline: none;
    padding: env(safe-area-inset-top) var(--notch-r) 0 var(--notch-l); }
  .hbar { display: flex; align-items: center; gap: 0.15rem; padding: 0.2rem 0.4rem 0 0.15rem; background: var(--panel); border-bottom: 1px solid var(--line); }
  .hbar :global(.vt) { flex: 1; border-bottom: 0; }
  /* The two names stay side by side also with the largest text. */
  .hbar :global(.vt button) { padding-inline: 0.45rem; font-size: calc(0.95rem / var(--fs-scale) * min(var(--fs-scale), 1.1)); }
  .back { flex: none; display: grid; place-items: center; width: 2.9rem; height: 2.9rem; min-height: 0; padding: 0; background: none; border: 0; color: var(--text); }
  .hbody { position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; }
  .hmsg { overflow-y: auto; padding: 0.75rem 0.75rem calc(0.75rem + env(safe-area-inset-bottom)); }
  .chips-on { position: absolute; top: 0.5rem; left: 0.5rem; right: 0.5rem; display: flex; flex-wrap: wrap; gap: 0.4rem; pointer-events: none; }
  .chips-on button { pointer-events: auto; box-shadow: 0 4px 12px rgba(0, 0, 0, 0.5); }
  .chips-on .chip.on { background: var(--panel-2); }
  .ncard { position: absolute; left: 0; right: 0; bottom: 0; max-height: 55%; display: flex; flex-direction: column; background: var(--panel); border-top: 3px solid var(--c);
    border-radius: 14px 14px 0 0; box-shadow: 0 -8px 24px rgba(0, 0, 0, 0.55); padding-bottom: env(safe-area-inset-bottom); }
  .nhead { flex: none; display: flex; align-items: flex-start; gap: 0.5rem; padding: 0.45rem 0.2rem 0.25rem 0.75rem; }
  .nhead .name { display: block; font-size: 1.1rem; line-height: 1.25; color: var(--c); }
  .x { flex: none; width: 2.9rem; height: 2.6rem; min-height: 0; padding: 0; background: none; border: 0; font-size: 1.15rem; color: var(--muted); }
  /* A shade at the lower edge while there is more to read (it hides itself at the end). */
  .nbody { flex: 0 1 auto; min-height: 0; overflow-y: auto; overscroll-behavior: contain; padding: 0 0.75rem 0.4rem;
    background: linear-gradient(var(--panel), var(--panel)) bottom / 100% 1.4rem no-repeat local, linear-gradient(transparent, rgba(0, 0, 0, 0.6)) bottom / 100% 1.4rem no-repeat; }
  .nbody > :global(:first-child) { margin-top: 0; }
  .nfoot { flex: none; padding: 0.35rem 0.75rem 0.55rem; border-top: 1px solid var(--line); background: var(--panel-2); }
  .nfoot:not(:has(*)) { display: none; }
  .nfoot p { margin: 0.1rem 0 0.25rem; }
  .nfoot .wide { margin-top: 0; min-height: var(--h-4); }
  .in-sheet { margin-top: 0.75rem; }
  @media (orientation: landscape) and (max-height: 520px) {
    .ncard { left: auto; top: 0; width: min(22rem, 50%); max-height: none; border-top: 0; border-left: 3px solid var(--c); border-radius: 14px 0 0 14px; }
    .nbody { flex: 1; }
    .chips-on { right: min(22rem, 50%); }
  }
</style>
