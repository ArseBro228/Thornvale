<script lang="ts">
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // The Resource Bag (v0.6.2): raw and worked materials, apart from the item bag. Sold at the Arcane curios.
  import { game, sellResource } from '../lib/game.svelte';
  import { RESOURCE_KIND, type ResourceKind } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const held = $derived(
    Object.entries(me.resources ?? {})
      .filter(([, n]) => n > 0)
      .map(([id, n]) => ({ r: game.resources[id], id, n }))
      .filter((x) => x.r)
      .sort((a, b) => a.r.sort - b.r.sort),
  );
  const used = $derived(held.reduce((a, x) => a + x.n, 0));
  const kinds = $derived([...new Set(held.map((x) => x.r.kind))] as ResourceKind[]);
  const atCurios = $derived(!!c.city_spot?.endsWith('_curios') && !!game.zones.find((z) => z.id === c.location)?.city && !c.action);
  let open = $state(true);
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Resource Bag <span class="muted small">· {used.toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}</span></h3>
    <button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Show'}</button>
  </div>
  {#if open}
    {#if !held.length}
      <p class="small muted">Empty. Gather at mines, timberwoods and herb glades (marked on the World map), or take hides and gems from monsters.</p>
    {/if}
    {#each kinds as k (k)}
      <div class="kind">
        <span class="small muted label">{RESOURCE_KIND[k]}</span>
        <div class="items">
          {#each held.filter((x) => x.r.kind === k) as x (x.id)}
            <span class="res" title="Tier {x.r.tier} · {x.r.value} gold each">
              <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={RESOURCE_TINT[x.r.kind]} size={22} />
              {x.r.name} <strong>{x.n}</strong>
              {#if atCurios}
                <button class="link small" disabled={game.busy} onclick={() => sellResource(x.id, 1)}>sell 1</button>
                {#if x.n > 1}<button class="link small" disabled={game.busy} onclick={() => { if (confirm(`Sell ${x.n} × ${x.r.name} for ${(x.n * x.r.value).toLocaleString()} gold?`)) void sellResource(x.id, x.n); }}>all ({(x.n * x.r.value).toLocaleString()}g)</button>{/if}
              {/if}
            </span>
          {/each}
        </div>
      </div>
    {/each}
    {#if held.length && !atCurios}<p class="small muted">Old Ysolde at the Arcane curios in Hearthmoor buys materials. Tilda's Workshop turns them into tools, medicine and gear.</p>{/if}
  {/if}
</div>

<style>
  .kind { display: flex; gap: 0.6rem; align-items: baseline; border-top: 1px solid var(--line); padding-top: 0.3rem; flex-wrap: wrap; }
  .label { min-width: 5rem; }
  .items { display: flex; flex-wrap: wrap; gap: 0.2rem 1rem; flex: 1; }
  .res { font-size: 0.92rem; display: inline-flex; align-items: center; gap: 0.35rem; }
</style>
