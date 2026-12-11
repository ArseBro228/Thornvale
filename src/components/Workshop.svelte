<script lang="ts">
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // v0.10.7: four workshops, each with its own trade (Arsen's update 6, point 12).
  // Enchanting and runes moved to the Enhancement Center (the old Smithy).
  // v0.15.3: jewelry has a workshop of its own, and alchemy is done at the Herb Garden.
  import { craft, game } from '../lib/game.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { itemCat } from '../lib/itemsort';
  import { PROF_LABEL, profLevel, TIER_LEVELS, type Recipe, type Station } from '../lib/types';

  let { npc = 'tilda', station: at = null }: { npc?: string | null; station?: Station | null } = $props();

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Kind = Recipe['kind'];
  const KIND_LABEL: Record<Kind, string> = { material: 'Materials', tool: 'Tools', medicine: '⚗ Alchemy', weapon: 'Weapons', armor: 'Armor', ammo: 'Arrows', gear: 'Gear', jewelry: 'Jewelry' };
  const KIND_BLURB: Record<string, string> = {
    'general:material': 'Smelt ore into ingots, saw logs into planks, tan hides into leather, cut gems.',
    'general:gear': 'Backpacks and belts, made by Leatherworking. Crafted pieces roll quality and rarity, so a good pack carries more.',
    'general:tool': 'Pickaxes for mines, woodaxes for timber, sickles for herbs. Better tools, better hauls.',
    'alchemy:material': 'Transmute three herbs of a tier into one of the next.',
    'alchemy:medicine': 'Every salve, draught, mana potion, oil, charm and flask, plus brews no shop sells. Herbalism and Alchemy give a chance of extra brews.',
    'melee:weapon': 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles and spiked gauntlets. Crafted pieces roll quality and rarity, so they can beat the shop.',
    'melee:armor': 'Heavy and medium armor and every shield, spiked ones too, with a rolled quality and rarity.',
    'ranged:weapon': 'Bows of every tier, with a rolled quality and rarity.',
    'ranged:armor': 'Light armor for archers and skirmishers.',
    'ranged:ammo': 'Arrows, from planks and a little metal for the heads. They go straight to your quiver.',
    'arcane:weapon': 'Staves, wands and grimoires, with a rolled quality and rarity.',
    'arcane:armor': 'Robes and the rest of a caster\'s wardrobe.',
    'jewelry:jewelry': 'Rings and pendants (Gemcutting) and artifacts (Enchanting), with a rolled quality and rarity.',
    'arcane:material': 'Fuse three essences into one of the next tier, or split one into two of the tier below.',
  };
  const STATIONS: Record<Station, { name: string; who: string; quote: string; kinds: Kind[] }> = {
    general: { name: 'General Workshop', who: 'Tilda Brandt', kinds: ['material', 'tool', 'gear'],
      quote: 'Bring me the stuff, pay for the coal, and use my benches. Peaceful work only: weapons are next door.' },
    melee: { name: 'Melee Workshop', who: 'Brann Ironhand', kinds: ['weapon', 'armor'],
      quote: 'Steel for people who like to stand close. Ingots in, edges out.' },
    ranged: { name: 'Ranged Workshop', who: 'Ysolde Quill', kinds: ['weapon', 'ammo', 'armor'],
      quote: 'A good bow is light, a good arrow is straight, and a good archer is somewhere else when the swinging starts.' },
    arcane: { name: 'Arcane Workshop', who: 'Orrin Vael', kinds: ['weapon', 'armor', 'material'],
      quote: 'Mind the essence. It remembers who spilled it.' },
    jewelry: { name: 'Jewelry Workshop', who: 'Linnea Goldwright', kinds: ['jewelry'],
      quote: 'Small work, steady hands. Bring ingots and cut gems, and do not breathe on the bench.' },
    alchemy: { name: 'Herb Garden', who: 'Alchemy bench', kinds: ['medicine', 'material'],
      quote: 'Pick it, dry it, boil it, bottle it. Mind the kettle, and do not step on the beds.' },
  };
  const NPC_STATION: Record<string, Station> = { tilda: 'general', brann: 'melee', ysolde: 'ranged', orrin: 'arcane', linnea: 'jewelry', herbalist: 'alchemy' };
  const station = $derived<Station>(at ?? NPC_STATION[npc ?? 'tilda'] ?? 'general');
  const S = $derived(STATIONS[station]);
  const mine = $derived(game.recipes.filter((r) => (r.station ?? 'general') === station));
  const kinds = $derived(S.kinds.filter((k) => mine.some((r) => r.kind === k)));

  let picked = $state<Kind | null>(null);
  const tab = $derived<Kind>(picked && kinds.includes(picked) ? picked : (kinds[0] ?? 'material'));
  $effect(() => {
    const saved = localStorage.getItem(`tv-workshop-${station}`) as Kind | null;
    picked = saved;
  });
  function pick(k: Kind) { picked = k; localStorage.setItem(`tv-workshop-${station}`, k); }

  // v0.15.4: what a recipe makes, in full, under its row.
  let openRecipe = $state<string | null>(null);
  let tier = $state<number | 0>(0);
  let group = $state('');
  const extraPct = $derived(Math.min(60, 0.5 * profLevel(me.profs?.herbalism) + 0.25 * profLevel(me.profs?.alchemy)).toFixed(1).replace(/\.0$/, ''));
  let onlyCan = $state(false);

  /** How many times the recipe can be made from the Resource Bag and purse. */
  const lacks = (r: Recipe) => !!r.prof && profLevel(me.profs?.[r.prof]) < (r.prof_level ?? 0);
  function canMake(r: Recipe) {
    if (lacks(r)) return 0;
    let n = Infinity;
    for (const [k, v] of Object.entries(r.inputs)) n = Math.min(n, Math.floor(have(k) / v));
    if (r.gold > 0) n = Math.min(n, Math.floor(me.character.gold / r.gold));
    return Number.isFinite(n) ? n : 0;
  }
  const SLOT_ORDER = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
  const SLOT_NAME: Record<string, string> = { head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', legs: 'Legs', feet: 'Feet' };
  /** Group of a recipe inside its tab: weapon type, armor category + slot, resource kind, or tier. */
  function groupOf(r: Recipe): { key: string; label: string; order: number } {
    if (r.out_kind === 'item') {
      const t = game.itemBrief[r.out_id];
      if (t && r.kind !== 'ammo' && r.kind !== 'tool') {
        const c = itemCat(t, game.weaponTypes);
        if (c.cat === 'armor' && SLOT_NAME[t.slot]) {
          return { key: `${c.sub}:${t.slot}`, label: `${c.subLabel} · ${SLOT_NAME[t.slot]}`, order: c.catOrder * 1000 + c.subOrder * 20 + SLOT_ORDER.indexOf(t.slot) };
        }
        return { key: c.sub, label: c.subLabel, order: c.catOrder * 1000 + c.subOrder * 20 };
      }
      if (t && r.kind === 'tool') { const c = itemCat(t, game.weaponTypes); return { key: c.sub, label: c.subLabel, order: c.subOrder }; }
    }
    if (r.out_kind === 'resource') {
      const res = game.resources[r.out_id];
      const k = res?.kind ?? 'other';
      const label = r.id.includes('_down_') ? 'Split essence' : r.id.includes('_up_') ? 'Fuse essence' : (({ ingot: 'Ingots', plank: 'Planks', leather: 'Leather', cutgem: 'Cut gems' } as Record<string, string>)[k] ?? k);
      return { key: label, label, order: ['Ingots', 'Planks', 'Leather', 'Cut gems', 'Fuse essence', 'Split essence'].indexOf(label) };
    }
    return { key: `t${r.tier}`, label: `Tier ${r.tier} (lv ${TIER_LEVELS[r.tier - 1] ?? 1})`, order: r.tier };
  }
  const inTab = $derived(mine.filter((r) => r.kind === tab));
  const groupsAll = $derived.by(() => {
    const m = new Map<string, { key: string; label: string; order: number; n: number }>();
    for (const r of inTab) { const g = groupOf(r); const e = m.get(g.key); if (e) e.n++; else m.set(g.key, { ...g, n: 1 }); }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  const groups = $derived.by(() => {
    const list = inTab.filter((r) => (!tier || r.tier === tier) && (!onlyCan || canMake(r) > 0) && (!group || groupOf(r).key === group));
    const m = new Map<string, { key: string; label: string; order: number; items: Recipe[] }>();
    for (const r of list) { const g = groupOf(r); const e = m.get(g.key); if (e) e.items.push(r); else m.set(g.key, { ...g, items: [r] }); }
    const out = [...m.values()].sort((a, b) => a.order - b.order);
    for (const g of out) g.items.sort((a, b) => a.tier - b.tier || a.sort - b.sort);
    return out;
  });
  const shownCount = $derived(groups.reduce((a, g) => a + g.items.length, 0));
  const rName = (r: Recipe) => (r.out_kind === 'consumable' ? trData(r.name, 'Consumable') : r.name);
  const outName = (r: Recipe) => (r.out_qty > 1 ? `${r.out_qty} × ${rName(r)}` : rName(r));
  function outIcon(r: { kind: string; out_kind: string; out_id: string }): { kind: string; tint?: string } {
    if (r.out_kind === 'resource') {
      const k = game.resources[r.out_id]?.kind ?? 'ore';
      return { kind: RESOURCE_GLYPH[k] ?? 'ore', tint: RESOURCE_TINT[k] };
    }
    const t = game.itemBrief[r.out_id];
    if (t && r.kind === 'armor') return { kind: t.slot === 'shield' ? 'shield' : t.slot };
    if (t && (r.kind === 'gear' || r.kind === 'jewelry')) return { kind: t.slot };
    const m: Record<string, string> = { tool: 'tool', medicine: 'bandage', weapon: 'weapon', armor: 'chest', ammo: 'arrows' };
    return { kind: m[r.kind] ?? 'scroll' };
  }
</script>

<div class="panel stack">
  <h2>{station === 'alchemy' ? '⚗ Alchemy' : S.name} <span class="muted small">· {station === 'alchemy' && npc === 'mag' ? 'Old Mag\'s bench' : S.who}</span></h2>
  <p class="small muted"><em>"{S.quote}"</em>
    Resource Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}.</p>
  <p class="small muted">Other benches: {#each Object.entries(STATIONS).filter(([id]) => id !== station) as [id, o], i (id)}{i ? ' · ' : ''}<strong>{o.name}</strong> ({o.kinds.map((k) => KIND_LABEL[k].replace('⚗ ', '').toLowerCase()).join(', ')}){/each}. Enchanting, runes and upgrades are at the Enhancement Center.</p>
  {#if kinds.length > 1}
  <div class="subnav">
    {#each kinds as k (k)}
      <button class:active={tab === k} onclick={() => { pick(k); group = ''; }}>{KIND_LABEL[k]} <span class="muted">{mine.filter((r) => r.kind === k).length}</span></button>
    {/each}
  </div>
  {/if}
  <p class="small muted">{KIND_BLURB[`${station}:${tab}`] ?? ''} Tap a recipe's name to see everything about what it makes: tier, stats and what you need to wear it.</p>
  {#if tab === 'medicine'}
    <p class="small">Extra brew chance: <strong>{extraPct}%</strong> <span class="muted">(Herbalism {profLevel(me.profs?.herbalism)} × 0.5% + Alchemy {profLevel(me.profs?.alchemy)} × 0.25%, max 60%)</span></p>
  {/if}
  <div class="row small filters">
    {#if groupsAll.length > 1}
    <label>Type
      <select bind:value={group}>
        <option value="">All ({inTab.length})</option>
        {#each groupsAll as g (g.key)}<option value={g.key}>{g.label} ({g.n})</option>{/each}
      </select>
    </label>
    {/if}
    <label>Tier
      <select bind:value={tier}>
        <option value={0}>All</option>
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{i + 1} (lv {lv})</option>{/each}
      </select>
    </label>
    <label><input type="checkbox" bind:checked={onlyCan} /> Only what I can make</label>
  </div>

  {#if !shownCount}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
  {#each groups as g (g.key)}
  {#if groups.length > 1 || !group}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
  {#each g.items as r (r.id)}
    {@const n = canMake(r)}
    {@const oi = outIcon(r)}
    <div class="recipe">
      <ItemIcon kind={oi.kind} tint={oi.tint} size={32} />
      <div class="grow">
        <button class="link name" title="Show all details" aria-expanded={openRecipe === r.id} onclick={() => (openRecipe = openRecipe === r.id ? null : r.id)}><strong>{outName(r)}</strong> <span class="muted">{openRecipe === r.id ? '▴' : '▾'}</span></button>
        <span class="small tier" title="Tier {r.tier}: level {TIER_LEVELS[r.tier - 1] ?? '30+'}">Tier {r.tier}</span>{#if r.out_kind === 'item' && (game.itemBrief[r.out_id]?.min_level ?? 1) > 1}<span class="small muted">{' '}· lv {game.itemBrief[r.out_id].min_level}</span>{/if}
        <div class="small inputs">
          {#each Object.entries(r.inputs) as [k, v] (k)}
            <span class:bad={have(k) < v} class:good={have(k) >= v}>{v} × {resName(k)} <span class="muted">({have(k)})</span></span>
          {/each}
          {#if r.gold}<span class:bad={me.character.gold < r.gold}>{r.gold.toLocaleString()} gold</span>{/if}
          {#if r.prof}<span class:bad={lacks(r)} class:muted={!lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${profLevel(me.profs?.[r.prof])})` : ''}</span>{/if}
        </div>
      </div>
      <div class="acts">
        <button class="primary" disabled={game.busy || n < 1} onclick={() => craft(r.id, 1)}>Make</button>
        {#if n > 1}<button disabled={game.busy} onclick={() => craft(r.id, Math.min(20, n))}>×{Math.min(20, n)}</button>{/if}
      </div>
      {#if openRecipe === r.id}
        <div class="full">
          {#if r.out_kind === 'item'}<ItemDetails itemId={r.out_id} head={false} />
          {:else if r.out_kind === 'resource'}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />
          {:else if r.out_kind === 'consumable'}<ItemDetails consumable={r.out_id} qty={r.out_qty} head={false} />{/if}
        </div>
      {/if}
    </div>
  {/each}
  {/each}
</div>

<style>
  .subnav { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  @media (max-width: 600px) {
    .subnav { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; margin: 0 -0.25rem; padding: 0 0.25rem 0.2rem; }
    .subnav button { flex: 0 0 auto; }
  }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .filters { gap: 1rem; align-items: center; }
  .recipe { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .inputs { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; margin-top: 0.15rem; }
  .acts { display: flex; gap: 0.4rem; }
  .name { text-decoration: none; color: var(--text); text-align: left; padding: 0; min-height: 0; }
  .tier { color: var(--accent); }
  .full { flex-basis: 100%; }
</style>
