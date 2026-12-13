<script lang="ts">
  // v0.19.6: every hero picks a race once. New heroes see this right after naming their hero,
  // heroes from before the races see it on their next login.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { races, loadRaces, chooseRace } from '../lib/races.svelte';
  import { trData } from '../lib/i18n/index.svelte';

  let pick = $state<string | null>(null);
  const chosen = $derived(races.list.find((r) => r.id === pick) ?? null);
  const veteran = $derived((game.me?.character.level ?? 1) > 1);

  onMount(() => void loadRaces());
</script>

<div class="backdrop">
  <div class="panel sheet" role="dialog" aria-modal="true" aria-labelledby="race-title">
    <h2 id="race-title">Choose your race</h2>
    {#if veteran}
      <p class="small">The world of Thornvale is growing: its peoples now differ. Choose the race of {game.me?.character.name}. You choose once, and it cannot be changed later.</p>
    {:else}
      <p class="small">Who are you? Each race has a few strengths and a few weaknesses. You choose once, and it cannot be changed later.</p>
    {/if}
    {#if !races.loaded}
      <p class="muted">Loading…</p>
    {:else}
      <div class="grid">
        {#each races.list as r (r.id)}
          <button class="race" class:on={pick === r.id} onclick={() => (pick = r.id)} aria-pressed={pick === r.id}>
            <strong>{trData(r.name)}</strong>
            <span class="small">{trData(r.blurb)}</span>
            <span class="small good">＋ {trData(r.bonus)}</span>
            <span class="small bad">－ {trData(r.drawback)}</span>
          </button>
        {/each}
      </div>
      {#if chosen}
        <div class="lore small">
          <p>{trData(chosen.lore)}</p>
          {#if chosen.home}<p class="muted">Homeland: {trData(chosen.home)}</p>{/if}
        </div>
      {/if}
      <button class="primary" disabled={!chosen || game.busy} onclick={() => chosen && chooseRace(chosen.id)}>
        {#if chosen}Become {trData(chosen.name)}{:else}Pick a race{/if}
      </button>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: flex; align-items: flex-start; justify-content: center; z-index: 90; overflow-y: auto; padding: 4vh 0.75rem; }
  .sheet { width: min(860px, 100%); display: flex; flex-direction: column; gap: 0.75rem; }
  h2 { margin: 0; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 0.5rem; }
  .race { display: flex; flex-direction: column; gap: 0.3rem; text-align: left; padding: 0.6rem 0.75rem; border: 1px solid var(--line); border-radius: 8px; background: transparent; color: inherit; cursor: pointer; }
  .race.on { border-color: var(--accent, #c9a14a); box-shadow: 0 0 0 1px var(--accent, #c9a14a) inset; }
  .good { color: var(--good, #7fbf7f); }
  .bad { color: var(--bad, #d98a7a); }
  .lore { border-left: 3px solid var(--line); padding-left: 0.75rem; }
  .lore p { margin: 0.2rem 0; }
</style>
