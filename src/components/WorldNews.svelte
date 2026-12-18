<script lang="ts">
  import ArtSlot from './ArtSlot.svelte';
  // v0.26.7: the World news: what is happening to trade across the world, and every crown's price levels.
  import { onMount } from 'svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { endsIn, loadNews, news } from '../lib/news.svelte';
  import { effectLine, TRADE_GROUP, type TradeEvent } from '../lib/trade';

  let { modal = false }: { modal?: boolean } = $props();
  let view = $state<'events' | 'crowns'>('events');
  onMount(() => void loadNews(true));

  const d = $derived(news.data);
  const myRegion = $derived(game.zones.find((z) => z.id === game.me?.character.location)?.region ?? null);
  const sections = $derived(d ? [
    { id: 'nation', label: 'Across a kingdom', list: d.events.filter((e) => e.scope === 'nation') },
    { id: 'land', label: 'In a land', list: d.events.filter((e) => e.scope === 'land') },
    { id: 'post', label: 'At one trade post', list: d.events.filter((e) => e.scope === 'post') },
  ].filter((s) => s.list.length) : []);
  const sideLabel = (id: string | null) => (!id || id === 'free' ? '🏳 Lands under no crown' : `${sideOf(id)?.crest ?? ''} ${trData(sideOf(id)?.name ?? id)}`);
  const landName = (id: string | null) => (id ? trData(game.regions.find((r) => r.id === id)?.name ?? '') : '');
  function where(e: TradeEvent): string {
    if (e.scope === 'nation') return sideLabel(e.side);
    if (e.scope === 'land') return trData(e.place);
    return `${trData(e.place)} · ${landName(e.region)}`;
  }
  // Each crown: its dearest and cheapest goods right now, and how far they moved from the usual.
  const crowns = $derived(d ? [...new Set(d.nation.map((n) => n.side))].map((side) => {
    const rows = d.nation.filter((n) => n.side === side).sort((a, b) => b.mult - a.mult);
    return { side, dear: rows.slice(0, 3), cheap: rows.slice(-3).reverse() };
  }) : []);
  const pct = (m: number) => `${m >= 1 ? '+' : '−'}${Math.round(Math.abs(m - 1) * 100)}%`;
  function close() { news.open = false; }
</script>

{#snippet body()}
  <ArtSlot slot="scene-world-news" />
  {#if modal}
    <div class="spread"><h2>📰 World news</h2><button class="x" onclick={close} aria-label="Close">✕</button></div>
  {/if}
  <div class="tabs small">
    <button class:on={view === 'events'} onclick={() => (view = 'events')}>Events</button>
    <button class:on={view === 'crowns'} onclick={() => (view = 'crowns')}>Kingdom prices</button>
  </div>
  {#if !d}
    <p class="muted small">Loading…</p>
  {:else if view === 'events'}
    <p class="small muted tuck">Droughts, plagues, festivals and royal decrees move prices at the trade posts they touch, for some hours or a few days. A trader who hears the news first sells where goods are dear and buys where they are cheap.</p>
    {#each sections as s (s.id)}
      <div class="small muted head">{s.label}</div>
      {#each s.list as e (e.id)}
        <div class="ev" class:here={!!myRegion && e.region === myRegion}>
          <span class="icon" aria-hidden="true">{e.icon}</span>
          <div class="grow">
            <div class="spread"><strong>{trData(e.name)}</strong><span class="small muted">{where(e)}</span></div>
            <div class="small">{#each effectLine(e.effects) as l, i (i)}<span class="eff" class:up={l.includes('+')}>{l}</span>{/each}</div>
            <div class="small muted">{trData(e.blurb)} Ends in {endsIn(e.ends_at)}.</div>
          </div>
        </div>
      {/each}
    {:else}
      <p class="small muted">All quiet on the roads.</p>
    {/each}
    {#if d.past.length}
      <div class="small muted head">Just over</div>
      {#each d.past as e (e.id)}
        <div class="small muted">{e.icon} {trData(e.name)} · {where(e)}</div>
      {/each}
    {/if}
  {:else}
    <p class="small muted tuck">Every crown has its own price level for each kind of goods. It drifts a little every 6 hours and is always pulled back towards the usual. Shown: the dearest and cheapest goods in each realm, against the middle price.</p>
    {#each crowns as c (c.side)}
      <div class="crown">
        <strong class="small">{sideLabel(c.side)}</strong>
        <div class="small"><span class="muted">dear:</span> {#each c.dear as n, i (n.grp)}{i ? ', ' : ''}{TRADE_GROUP[n.grp] ?? n.grp} <span class="eff up">{pct(n.mult)}</span>{/each}</div>
        <div class="small"><span class="muted">cheap:</span> {#each c.cheap as n, i (n.grp)}{i ? ', ' : ''}{TRADE_GROUP[n.grp] ?? n.grp} <span class="eff">{pct(n.mult)}</span>{/each}</div>
      </div>
    {/each}
  {/if}
{/snippet}

{#if modal}
  <div class="backdrop" role="presentation" onclick={close}>
    <div class="panel stack modal" role="dialog" aria-label="World news" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
      {@render body()}
    </div>
  </div>
{:else}
  <div class="stack">{@render body()}</div>
{/if}

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 620px; width: 100%; max-height: 88vh; overflow: auto; }
  .x { background: transparent; border: none; font-size: 1.1rem; }
  .tabs { display: flex; gap: 0.25rem; }
  .tabs button { white-space: nowrap; }
  .tabs button.on { border-color: var(--gold, #c9a14a); }
  .head { margin-top: 0.5rem; text-transform: uppercase; letter-spacing: 0.04em; font-size: 0.72rem; }
  .ev { display: flex; gap: 0.55rem; align-items: flex-start; padding: 0.4rem 0.45rem; border-radius: 8px; background: rgba(255, 255, 255, 0.03); }
  .ev.here { outline: 1px solid rgba(201, 162, 39, 0.55); }
  .icon { font-size: 1.3rem; line-height: 1.2; }
  .grow { flex: 1; min-width: 0; display: grid; gap: 0.15rem; }
  .eff { color: #8fc27a; white-space: nowrap; }
  .ev .eff { display: inline-block; margin-right: 0.45rem; }
  h2 { margin: 0; }
  .eff.up { color: #e0906a; }
  .crown { display: grid; gap: 0.1rem; padding: 0.35rem 0; border-bottom: 1px solid rgba(255, 255, 255, 0.05); }
</style>
