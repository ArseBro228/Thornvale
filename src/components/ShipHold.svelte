<script lang="ts">
  // v0.37.2: the hold of a ship: materials in from the Resource Bag and out again, in the harbour, on the beach where it lies, or aboard. Friends can bring, only the captain takes.
  import MatMark from './MatMark.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { game, toast } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { partMoved } from '../lib/homes.svelte';
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { loadHold, unloadHold, type Ship } from '../lib/ships.svelte';
  import { RESOURCE_KIND } from '../lib/types';

  let { ship }: { ship: Ship } = $props();
  const me = $derived(game.me!);
  const used = $derived(ship.spec.hold - ship.room);
  const bagUsed = $derived(Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0)), bagRoom = $derived((me.res_cap ?? 0) - bagUsed);
  let kind = $state('all'), amount = $state(0);
  const rows = $derived([...new Set([...Object.keys(me.resources ?? {}), ...Object.keys(ship.goods ?? {})])]
    .map((id) => ({ id, r: game.resources[id], bag: me.resources?.[id] ?? 0, hold: ship.goods?.[id] ?? 0 }))
    .filter((x) => x.r && (x.r.kind as string) !== 'cargo' && x.bag + x.hold > 0)
    .sort((a, b) => a.r.sort - b.r.sort || a.r.name.localeCompare(b.r.name)));
  const kinds = $derived([...new Set(rows.map((x) => x.r.kind))]);
  const shown = $derived(rows.filter((x) => kind === 'all' || x.r.kind === kind));
  const part = (n: number) => (amount ? Math.min(amount, n) : n);
  /** v0.40.5: nobody reaches the hold while the guns fire. */
  const shut = $derived(ship.state === 'battle');
  async function move(list: typeof rows, into: boolean) {
    const g = Object.fromEntries(list.filter((x) => (into ? x.bag : x.hold) > 0).map((x) => [x.id, part(into ? x.bag : x.hold)]));
    const r = await (into ? loadHold : unloadHold)(ship.id, g);
    const t = r ? partMoved(Object.values(g).reduce((a, b) => a + b, 0), r.moved) : null;
    if (t) toast(t);
  }
</script>

<div class="stack hold">
  {#if !rows.length}
    <p class="small muted">Nothing in the hold, and no materials in your Resource Bag.</p>
  {:else}
    <div class="row small">
      <select bind:value={kind} aria-label="Material kind"><option value="all">Every kind</option>{#each kinds as k (k)}<option value={k}>{RESOURCE_KIND[k] ?? k}</option>{/each}</select>
      <label>Move <select bind:value={amount}><option value={0}>all of it</option>{#each [10, 50, 100, 500, 1000] as n (n)}<option value={n}>{n.toLocaleString()}</option>{/each}</select></label>
    </div>
    {#if shut}<p class="small warn">The hold stays shut until the battle is over.</p>{/if}
    {#if !ship.mine}<p class="small warn">{ship.guild ? __t('What you load belongs to the guild. You cannot take it back.') : __t('What you load belongs to {0}. You cannot take it back.', [ship.owner])}</p>{/if}
    <div class="row small">
      <button disabled={shut || game.busy || ship.room < 1 || !shown.some((x) => x.bag)} onclick={() => void move(shown, true)}>Load all shown</button>
      {#if ship.mine}<button disabled={shut || game.busy || bagRoom < 1 || !shown.some((x) => x.hold)} onclick={() => void move(shown, false)}>Unload all shown</button>{/if}
      <span class="muted">Hold {used.toLocaleString()}/{ship.spec.hold.toLocaleString()}{#if ship.rations}{' '}({ship.rations.toLocaleString()} rations){/if}, Resource Bag {bagUsed.toLocaleString()}/{(me.res_cap ?? 0).toLocaleString()}</span>
    </div>
    <div class="list">
      {#each shown as x (x.id)}
        <div class="line">
          <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={24} />
          <span class="ln">{x.r.name} <MatMark r={x.r} /></span>
          <span class="small nums"><span class="muted">bag</span> {x.bag.toLocaleString()} · <span class="muted">hold</span> <strong>{x.hold.toLocaleString()}</strong></span>
          <span class="acts"><button class="small" disabled={shut || game.busy || !x.bag || ship.room < 1} onclick={() => void move([x], true)}>Load</button>
          {#if ship.mine}<button class="small" disabled={shut || game.busy || !x.hold || bagRoom < 1} onclick={() => void move([x], false)}>Unload</button>{/if}</span>
        </div>
      {/each}
    </div>
  {/if}
</div>

<style>
  .hold { container-type: inline-size; }
  .list { max-height: 20rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 8px; }
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); flex-wrap: wrap; row-gap: 0.1rem; }
  .line:last-child { border-bottom: none; }
  .ln { flex: 1 1 9rem; min-width: 0; overflow-wrap: anywhere; }
  .acts { display: flex; gap: 0.35rem; margin-left: auto; }
  .line button { min-height: 32px; padding: 0 0.7rem; }
  .nums { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .hold p { margin: 0; }
</style>
