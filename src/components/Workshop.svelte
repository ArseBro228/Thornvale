<script lang="ts">
  import { tick } from 'svelte';
  import Metal from './Metal.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // v0.10.7: four workshops, each with its own trade (Arsen's update 6, point 12).
  // Enchanting and runes moved to the Enhancement Center (the old Smithy).
  // v0.15.3: jewelry has a workshop of its own, and alchemy is done at the Herb Garden.
  import { act, game, serverNow } from '../lib/game.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { itemCat } from '../lib/itemsort';
  import { above, aimChoices, aimCost, bench, canAim, canMake, dur, goldOf, have, lacks, loadQuality, needs } from '../lib/bench.svelte';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import Forge from './Forge.svelte';
  import ReforgeBench from './ReforgeBench.svelte';
  import TemperBench from './TemperBench.svelte';
  import TemperMark from './TemperMark.svelte';
  import TownOrders from './TownOrders.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { temperOf } from '../lib/temper';
  import { rarityName, PROF_LABEL, profLevel, TIER_LEVELS, type Recipe, type Station, tierName } from '../lib/types';

  let { npc = 'tilda', station: at = null, head = false }: { npc?: string | null; station?: Station | null; /** its own heading: it stands under something else */ head?: boolean } = $props();

  const me = $derived(game.me!);
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Kind = Recipe['kind'];
  const KIND_LABEL: Record<Kind, string> = { material: 'Materials', tool: 'Tools', medicine: '⚗ Alchemy', weapon: 'Weapons', armor: 'Armor', ammo: 'Arrows', gear: 'Gear', jewelry: 'Jewelry' };
  const KIND_BLURB: Record<string, string> = {
    'general:material': 'Smelt ore into ingots, saw logs into planks, tan hides into leather, cut gems.',
    'general:gear': 'Backpacks and belts, made by Leatherworking. Crafted pieces roll quality and rarity, so a good pack carries more.',
    'general:tool': 'Pickaxes for mines, woodaxes for timber, sickles for herbs, rods for fishing. Better tools, better hauls.',
    'alchemy:material': 'Transmute three herbs of a tier into one of the next.',
    'alchemy:medicine': 'Every salve, draught, mana potion, oil, charm and flask, plus brews no shop sells. Herbalism and Alchemy give a chance of extra brews.',
    'melee:weapon': 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents. Crafted pieces roll quality and rarity, so they can beat the shop.',
    'melee:armor': 'Heavy and medium armor and every shield, spiked ones too, with a rolled quality and rarity.',
    'ranged:weapon': 'Bows, crossbows and lutes of every tier, with a rolled quality and rarity.',
    'ranged:armor': 'Light armor for archers, skirmishers and bards, feathered hats included.',
    'ranged:ammo': 'Arrows, from planks and a little metal for the heads. They go straight to your quiver.',
    'arcane:weapon': 'Staves, wands, grimoires, scythes, totems, quills and decks of cards, with a rolled quality and rarity.',
    'arcane:armor': 'Robes and the rest of a caster\'s wardrobe, bone circlets included.',
    'jewelry:jewelry': 'Rings and pendants (Gemcutting) and artifacts (Enchanting), with a rolled quality and rarity.',
    'arcane:material': 'Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.',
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
  /** v0.36.5: the hero's own workshop: nobody's quote hangs there. */
  const own = $derived(ownAt(station));
  const mine = $derived(game.recipes.filter((r) => (r.station ?? 'general') === station));
  const kinds = $derived(S.kinds.filter((k) => mine.some((r) => r.kind === k)));

  // v0.36.4: weapons and armor are made in the forge window; the same three workshops temper gear you already have. v0.38.3: jewelry too, at its own workshop.
  const FORGED = ['weapon', 'armor', 'jewelry'];
  const gearShop = $derived(['melee', 'ranged', 'arcane'].includes(station));
  type View = Kind | 'temper' | 'reforge';
  let picked = $state<View | null>(null);
  /** v0.37.8: what else a workshop does with gear you already have. */
  const extra = $derived([...(gearShop ? [{ id: 'temper', label: 'Temper and heart' }] : []), ...(station === 'jewelry' ? [{ id: 'temper', label: 'Stone and heart' }] : []), ...(gearShop || station === 'jewelry' ? [{ id: 'reforge', label: 'Reforge' }] : [])]);
  const tab = $derived<View>(picked && (extra.some((x) => x.id === picked) || kinds.includes(picked as Kind)) ? picked : (kinds[0] ?? 'material'));
  $effect(() => {
    const saved = localStorage.getItem(`tv-workshop-${station}`) as View | null;
    picked = saved;
  });
  function pick(k: View) { picked = k; localStorage.setItem(`tv-workshop-${station}`, k); }

  // v0.15.4: what a recipe makes, in full, under its row.
  let openRecipe = $state<string | null>(null);
  let tier = $state<number | 0>(0);
  let group = $state('');
  const extraPct = $derived(Math.min(60, 0.5 * profLevel(me.profs?.herbalism) + 0.25 * profLevel(me.profs?.alchemy)).toFixed(1).replace(/\.0$/, ''));
  let onlyCan = $state(false);

  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 500); return () => clearInterval(t); });
  const job = $derived(me.character.action === 'craft' ? me.character.craft_job ?? null : null);
  const jobStart = $derived(job && me.character.action_started_at ? new Date(me.character.action_started_at).getTime() : 0);
  const jobEnd = $derived(job && me.character.action_ends_at ? new Date(me.character.action_ends_at).getTime() : 0);
  const jobDone = $derived(job ? Math.min(job.n, Math.floor((now - jobStart) / 1000 / Math.max(1, job.secs))) : 0);
  const jobLeft = $derived(Math.max(0, (jobEnd - now) / 1000));
  const last = $derived(me.character.craft_last ?? null);
  // v0.16.2: aim for a rarity above the pattern's own; each step up makes the piece less likely to come out (CraftActs has the picker).
  let aims = $state<Record<string, string>>({});
  const aimOf = (r: Recipe) => (canAim(r) && aimChoices(r).includes(aims[r.id]) ? aims[r.id] : '');
  $effect(loadQuality);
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
      const label = r.id.includes('_down_') ? 'Split essence' : r.id.includes('_up_') ? 'Fuse essence' : (({ ingot: 'Ingots', plank: 'Planks', leather: 'Leather', cloth: 'Cloth', cutgem: 'Cut gems' } as Record<string, string>)[k] ?? k);
      return { key: label, label, order: ['Ingots', 'Planks', 'Leather', 'Cut gems', 'Cloth', 'Fuse essence', 'Split essence'].indexOf(label) };
    }
    return { key: `t${r.tier}`, label: `${tierName(r.tier)} (lv ${TIER_LEVELS[r.tier - 1] ?? 1})`, order: r.tier };
  }
  const inTab = $derived(mine.filter((r) => r.kind === tab));
  // v0.37.1: "Make it" on a town order opens its pattern: the list shows only that group and tier; weapons and armor are set in Forge.svelte.
  let root = $state<HTMLElement>();
  $effect(() => () => { bench.order = null; });
  function toOrder(recipe: string) {
    const r = mine.find((x) => x.id === recipe);
    if (!r) return;
    pick(r.kind);
    if (!FORGED.includes(r.kind)) {
      group = groupOf(r).key; tier = r.tier; onlyCan = false;
      if (bench.order?.rarity) aims[r.id] = bench.order.rarity; else delete aims[r.id];
    }
    void tick().then(() => (root?.querySelector('.recipe.wanted') ?? root)?.scrollIntoView({ behavior: 'smooth', block: root?.querySelector('.recipe.wanted') ? 'center' : 'start' }));
  }
  const groupsAll = $derived.by(() => {
    const m = new Map<string, { key: string; label: string; order: number; n: number }>();
    for (const r of inTab) { const g = groupOf(r); const e = m.get(g.key); if (e) e.n++; else m.set(g.key, { ...g, n: 1 }); }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  const groups = $derived.by(() => {
    const list = inTab.filter((r) => (!tier || r.tier === tier) && (!onlyCan || canMake(r, aimOf(r)) > 0) && (!group || groupOf(r).key === group));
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

{#if npc && !own}<TownOrders {station} onmake={(o) => toOrder(o.recipe)} />{/if}
<div class="panel stack" bind:this={root}>
  {#if head}<h3>{station === 'alchemy' ? '⚗ Alchemy' : S.name}</h3>{/if}
  {#if job}
    <div class="job stack">
      <div class="spread"><strong>⚒ Making {job.name}{#if job.aim} <span class="aimed small">◆ aiming for {rarityName(job.aim)}</span>{/if}{#if temperOf(job.temper) || job.heart} <span class="small"><TemperMark e={{ temper: job.temper, heart: job.heart }} /></span>{/if}</strong><span>{jobLeft > 0 ? __t('{0} left', [dur(jobLeft)]) : 'finishing…'}</span></div>
      <div class="jbar"><i style:width="{jobEnd > jobStart ? Math.min(100, ((now - jobStart) / (jobEnd - jobStart)) * 100) : 100}%"></i></div>
      <div class="spread small"><span class="muted">Piece {Math.min(job.n, jobDone + 1)} of {job.n} · {dur(job.secs)} each. Materials are used and results rolled when the work ends.</span>
        <button disabled={game.busy} title="Finished pieces are made; the rest costs nothing" onclick={() => void act('craft_stop')}>Stop</button></div>
      {#if job.prof}<ProfProgress prof={job.prof} />{/if}
    </div>
  {:else if last}
    <div class="job stack" class:failed={!!last.error || ((last.ok ?? 0) === 0 && (last.failed ?? 0) > 0)}>
      {#if last.error}
        <div><strong>{last.name}</strong>: the work came to nothing. <span class="muted">{last.error}</span></div>
      {:else}
        <div><strong>{last.name}</strong>{#if last.aim} <span class="muted">(aimed for {rarityName(last.aim)})</span>{/if}{#if temperOf(last.temper) || last.heart} <span class="small"><TemperMark e={{ temper: last.temper, heart: last.heart }} /></span>{/if}: {last.ok} of {last.n} came out{#if last.up}, <span class="good">◆ {last.up} rarer than the aim</span>{/if}{#if last.exc}, <span class="good">★ {last.exc} exceptional</span>{/if}{#if last.failed}, <span class="bad">{last.failed} failed</span>{#if last.junk} <span class="muted">({last.junk} left as junk in your bag)</span>{/if}{/if}{#if last.saved}, <span class="good">materials kept for {last.saved}</span>{/if}.</div>
      {/if}
      {#if last.prof}<ProfProgress prof={last.prof} />{/if}
    </div>
  {/if}
  {#if kinds.length + extra.length > 1}
    <Tabs label="What to make" value={tab} onpick={(v) => { pick(v as typeof tab); group = ''; }} tabs={[...kinds.map((k) => ({ id: k as string, label: KIND_LABEL[k], count: FORGED.includes(k) ? undefined : mine.filter((r) => r.kind === k).length })), ...extra]} />
  {/if}
  {#if tab === 'temper'}
    <TemperBench {station} />
  {:else if tab === 'reforge'}
    <ReforgeBench {station} />
  {:else if tab === 'weapon' || tab === 'armor' || tab === 'jewelry'}
    {#key tab + station}<Forge {station} kind={tab} working={!!job} />{/key}
  {:else}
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
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}
      </select>
    </label>
    <label><input type="checkbox" bind:checked={onlyCan} /> Only what I can make</label>
    <Info>{#if !own}<p><em>"{S.quote}"</em> {station === 'alchemy' && npc === 'mag' ? 'Old Mag\'s bench' : S.who}</p>{/if}
      <p>{KIND_BLURB[`${station}:${tab}`] ?? ''} Tap a recipe's name to see everything about what it makes: tier, stats and what you need to wear it.</p>
      <p>Other benches: {#each Object.entries(STATIONS).filter(([id]) => id !== station) as [id, o], i (id)}{i ? ' · ' : ''}<strong>{o.name}</strong> ({o.kinds.map((k) => KIND_LABEL[k].replace('⚗ ', '').toLowerCase()).join(', ')}){/each}. Enchanting, runes and upgrades are at the Enhancement Center.</p></Info>
  </div>
  {#if tab === 'medicine'}
    <p class="small">Extra brew chance: <strong>{extraPct}%</strong><Info>(Herbalism {profLevel(me.profs?.herbalism)} × 0.5% + Alchemy {profLevel(me.profs?.alchemy)} × 0.25%, max 60%)</Info></p>
  {/if}

  {#if !shownCount}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
  {#each groups as g (g.key)}
  {#if groups.length > 1 || !group}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
  {#each g.items as r (r.id)}
    {@const oi = outIcon(r)}
    <div class="recipe" class:wanted={bench.order?.recipe === r.id}>
      <ItemIcon kind={oi.kind} tint={oi.tint} size={32} />
      <div class="grow">
        <button class="link name" title="Show all details" aria-expanded={openRecipe === r.id} onclick={() => (openRecipe = openRecipe === r.id ? null : r.id)}><strong>{outName(r)}</strong> <span class="muted">{openRecipe === r.id ? '▴' : '▾'}</span></button>
        <span class="small"><Metal t={r.tier} /></span>{#if r.out_kind === 'item' && (game.itemBrief[r.out_id]?.min_level ?? 1) > 1}<span class="small muted">{' '}· lv {game.itemBrief[r.out_id].min_level}</span>{/if}
        <div class="small inputs">
          {#each Object.entries(needs(r, aimOf(r))) as [k, v] (k)}
            <span class:bad={have(k) < v} class:good={have(k) >= v}>{v} × {resName(k)} <span class="muted">({have(k)})</span></span>
          {/each}
          {#if above(r)}<span class="bad">needs a better workshop</span>{/if}
          {#if goldOf(r, aimOf(r))}<span class:bad={me.character.gold < goldOf(r, aimOf(r))}>{goldOf(r, aimOf(r)).toLocaleString()} gold</span>{/if}
          {#if aimCost(r, aimOf(r)) > 1}<span class="aimed" title="Aiming for {rarityName(aimOf(r))} takes more materials and a higher fee for every piece">×{aimCost(r, aimOf(r))} cost</span>{/if}
          {#if r.prof}<span class:bad={lacks(r)} class:muted={!lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${profLevel(me.profs?.[r.prof])})` : ''}</span>{/if}
        </div>
        <CraftOdds {r} aim={aimOf(r)} />
      </div>
      <CraftActs {r} aim={aimOf(r)} onaim={(a) => (aims[r.id] = a)} working={!!job} />
      {#if openRecipe === r.id}
        <div class="full">
          {#if r.out_kind === 'item'}<ItemDetails itemId={r.out_id} head={false} rarity={aimOf(r) || null} />
          {:else if r.out_kind === 'resource'}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />
          {:else if r.out_kind === 'consumable'}<ItemDetails consumable={r.out_id} qty={r.out_qty} head={false} />{/if}
        </div>
      {/if}
    </div>
  {/each}
  {/each}
  {/if}
</div>

<style>
  .filters { gap: 0.5rem 1rem; align-items: center; }
  .filters label { display: inline-flex; gap: 0.4rem; align-items: center; }
  .filters select { max-width: 11rem; }
  @media (max-width: 860px) { .filters select { max-width: 7rem; } }
  .recipe { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .recipe.wanted { padding-left: 0.6rem; box-shadow: inset 3px 0 0 var(--accent); background: color-mix(in srgb, var(--accent) 7%, transparent); }
  .grow { flex: 1; min-width: 12rem; }
  .inputs { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; margin-top: 0.15rem; }
  .aimed { color: #b58cff; }
  .name { text-decoration: none; color: var(--text); text-align: left; padding: 0; min-height: 0; }
  .full { flex-basis: 100%; }
  .job { border: 1px solid var(--accent, #c9a14a); border-radius: 8px; padding: 0.55rem 0.7rem; background: var(--panel-2); }
  .job.failed { border-color: var(--danger, #c0564b); }
  .jbar { height: 9px; border-radius: 5px; background: var(--bg); border: 1px solid var(--border); overflow: hidden; }
  .jbar i { display: block; height: 100%; background: var(--good); transition: width 0.5s linear; }
</style>
