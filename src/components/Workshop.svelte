<script lang="ts">
  import ItemIcon from './ItemIcon.svelte';
  import Enchanting from './Enchanting.svelte';
  import Runes from './Runes.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // The Workshop in Hearthmoor (v0.6.2): Tilda Brandt works materials and makes tools, medicine and gear.
  import { craft, game } from '../lib/game.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { PROF_LABEL, profLevel, TIER_LEVELS, type Recipe } from '../lib/types';

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Tab = Recipe['kind'] | 'enchant' | 'runes';
  const TABS: { id: Tab; label: string; blurb: string }[] = [
    { id: 'material', label: 'Materials', blurb: 'Smelt ore into ingots, saw logs into planks, tan hides into leather, cut gems, fuse or split magical essence.' },
    { id: 'tool', label: 'Tools', blurb: 'Pickaxes for mines, woodaxes for timber, sickles for herbs. Better tools, better hauls.' },
    { id: 'medicine', label: '⚗ Alchemy', blurb: 'Every salve, draught, mana potion, oil, charm and flask, plus brews no shop sells. Herbalism and Alchemy give a chance of extra brews.' },
    { id: 'weapon', label: 'Weapons', blurb: 'Every Market weapon. Crafted pieces roll quality and rarity, so they can beat the shop.' },
    { id: 'armor', label: 'Armor', blurb: 'Every Market armor piece and shield, with a rolled quality and rarity.' },
    { id: 'ammo', label: 'Arrows', blurb: 'Quivers, from planks and a little metal for the heads.' },
    { id: 'runes', label: 'ᚱ Runes', blurb: 'Inscribe runes, combine three into a stronger one, refine them and set them into your gear.' },
    { id: 'enchant', label: '✧ Enchanting', blurb: 'Put magic into gear with essence: cheap random enchants, or pick the stats yourself. Break unwanted gear into essence.' },
  ];
  let tab = $state<Tab>((localStorage.getItem('tv-workshop-tab') as Tab) || 'material');
  $effect(() => localStorage.setItem('tv-workshop-tab', tab));
  let tier = $state<number | 0>(0);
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
  const list = $derived(
    game.recipes.filter((r) => r.kind === tab && (!tier || r.tier === tier) && (!onlyCan || canMake(r) > 0)),
  );
  const rName = (r: Recipe) => (r.out_kind === 'consumable' ? trData(r.name, 'Consumable') : r.name);
  const outName = (r: Recipe) => (r.out_qty > 1 ? `${r.out_qty} × ${rName(r)}` : rName(r));
  function outIcon(r: { kind: string; out_kind: string; out_id: string }): { kind: string; tint?: string } {
    if (r.out_kind === 'resource') {
      const k = game.resources[r.out_id]?.kind ?? 'ore';
      return { kind: RESOURCE_GLYPH[k] ?? 'ore', tint: RESOURCE_TINT[k] };
    }
    const m: Record<string, string> = { tool: 'tool', medicine: 'bandage', weapon: 'weapon', armor: 'chest', ammo: 'arrows' };
    return { kind: m[r.kind] ?? 'scroll' };
  }
</script>

<div class="panel stack">
  <h2>Workshop <span class="muted small">· Tilda Brandt</span></h2>
  <p class="small muted"><em>"Bring me the stuff, pay for the coal, and use my benches. I won't do it for you, mind."</em>
    Resource Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}.</p>
  <div class="subnav">
    {#each TABS as t (t.id)}
      <button class:active={tab === t.id} onclick={() => (tab = t.id)}>{t.label}</button>
    {/each}
  </div>
  <p class="small muted">{TABS.find((t) => t.id === tab)?.blurb}</p>
  {#if tab === 'medicine'}
    <p class="small">Extra brew chance: <strong>{extraPct}%</strong> <span class="muted">(Herbalism {profLevel(me.profs?.herbalism)} × 0.5% + Alchemy {profLevel(me.profs?.alchemy)} × 0.25%, max 60%)</span></p>
  {/if}
  {#if tab === 'enchant'}
    <Enchanting />
  {:else if tab === 'runes'}
    <Runes />
  {:else}
  <div class="row small filters">
    <label>Tier
      <select bind:value={tier}>
        <option value={0}>All</option>
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{i + 1} (lv {lv})</option>{/each}
      </select>
    </label>
    <label><input type="checkbox" bind:checked={onlyCan} /> Only what I can make</label>
  </div>

  {#if !list.length}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
  {#each list as r (r.id)}
    {@const n = canMake(r)}
    {@const oi = outIcon(r)}
    <div class="recipe">
      <ItemIcon kind={oi.kind} tint={oi.tint} size={32} />
      <div class="grow">
        <strong>{outName(r)}</strong> <span class="small muted">tier {r.tier}</span>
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
    </div>
  {/each}
  {/if}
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
</style>
