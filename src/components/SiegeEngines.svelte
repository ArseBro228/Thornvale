<script lang="ts">
  // v0.25.5: siege engines for the guild armoury, built at the Woodworking Master (rams, ballistae, trebuchets)
  // and the Alchemy Master (fire pots) by specialists who have the perk.
  import Info from './Info.svelte';
  import { game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import {
    buildEngine, ENGINE_BLURB, ENGINE_ICON, ENGINE_LABEL, ENGINES, engines, loadEngines, type EngineKind,
  } from '../lib/charters.svelte';

  let { prof }: { prof: string } = $props();

  $effect(() => {
    void game.me?.character.city_spot;
    void loadEngines();
  });

  const s = $derived(engines.state);
  const mine = $derived(s ? ENGINES.filter((k) => s.costs[k]?.prof === prof) : []);
  let qty = $state<Record<string, number>>({});
  const gold = $derived(game.me?.character.gold ?? 0);
  const ok = (k: EngineKind, n: number) => {
    const c = s?.costs[k];
    return !!c && c.can && gold >= c.gold * n && c.mats.every((m) => m.have >= m.n * n);
  };
</script>

{#if s && mine.length}
  <div class="engines stack">
    <div class="spread"><h3>⚙ Siege engines<Info>Engines you build go to your guild's armoury. Any member can take a ram or a fire pot into an assault; ballistae join the battle for the land by themselves.</Info></h3>
      <span class="muted small">{__t('Guild armoury')}: {ENGINES.map((k) => `${ENGINE_ICON[k]} ${s.armoury[k] ?? 0}`).join(' · ')}</span></div>
    {#if !s.guild}
      <p class="muted small">Siege engines go to a guild armoury. Join a guild first.</p>
    {:else}
      {#each mine as k (k)}
        {@const c = s.costs[k]}
        {@const n = Math.max(1, Math.min(20, qty[k] || 1))}
        <div class="eng">
          <div class="spread"><strong>{ENGINE_ICON[k]} {__t(ENGINE_LABEL[k])}</strong><span class="small muted">{__t('In the armoury')}: {s.armoury[k] ?? 0}</span></div>
          <div class="small muted">{__t(ENGINE_BLURB[k])}</div>
          <div class="small">
            💰 <span class:bad={gold < c.gold * n}>{(c.gold * n).toLocaleString()}</span>
            {#each c.mats as m (m.label)}{' · '}<span class:bad={m.have < m.n * n}>{m.n * n} × {__t(m.label)}</span> <span class="muted">({m.have})</span>{/each}
          </div>
          {#if c.can}
            <div class="row">
              <input type="number" min="1" max="20" bind:value={qty[k]} placeholder="1" aria-label="How many" />
              <button class="primary small" disabled={game.busy || !ok(k, n)} onclick={() => buildEngine(k, n)}>Build</button>
            </div>
          {:else}
            <p class="small muted">{__t('Needs its perk in your charter.')}</p>
          {/if}
        </div>
      {/each}
    {/if}
  </div>
{/if}

<style>
  .eng { border: 1px solid var(--line); border-radius: 8px; padding: 0.45rem 0.55rem; background: rgba(0, 0, 0, 0.15); }
  .eng > * + * { margin-top: 0.25rem; }
  .eng input { width: 4.5rem; }
  .bad { color: var(--bad, #e66); }
  button.small { min-height: 32px; padding: 0.3rem 0.6rem; font-size: 0.85rem; }
</style>
