<script lang="ts">
  // v0.33.9: the Cooking & camp window (🍲 in the top bar, key K). Cook: the pot, the Larder, Hunger and Thirst and
  // auto-eat. Camp: CampPanel. Arsen asked to set up camp "via the icon related to cooking".
  import { game } from '../lib/game.svelte';
  import { campTab, loadCampInfo, setFoodAuto } from '../lib/clime.svelte';
  import CampPanel from './CampPanel.svelte';
  import Kitchen from './Kitchen.svelte';

  let { onclose }: { onclose: () => void } = $props();
  const inCity = $derived(game.zones.some((z) => z.city && z.id === game.me?.character.location));
  $effect(() => { if (!campTab.info) void loadCampInfo(); });
  const auto = $derived(campTab.info?.food_auto ?? false);
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel stack modal" role="dialog" aria-label="Cooking and camp" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="spread">
      <h2>🍲 Cooking &amp; camp</h2>
      <button class="x" onclick={onclose} aria-label="Close">✕</button>
    </div>
    <div class="tabs" role="tablist">
      <button role="tab" aria-selected={game.cookTab === 'cook'} class:on={game.cookTab === 'cook'} onclick={() => (game.cookTab = 'cook')}>🍲 Cook &amp; eat</button>
      <button role="tab" aria-selected={game.cookTab === 'camp'} class:on={game.cookTab === 'camp'} onclick={() => (game.cookTab = 'camp')}>⛺ Camp</button>
    </div>
    {#if game.cookTab === 'cook'}
      <label class="row small auto"><input type="checkbox" checked={auto} disabled={game.busy} onchange={(e) => setFoodAuto((e.currentTarget as HTMLInputElement).checked)} />
        <span><strong>Auto-eat</strong> <span class="muted">When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.</span></span></label>
      <Kitchen campfire={!inCity} />
    {:else}
      <CampPanel />
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 560px; width: 100%; max-height: 88vh; overflow: auto; }
  h2 { margin: 0; }
  .x { min-width: 38px; }
  .tabs { display: flex; gap: 0.4rem; }
  .tabs button { flex: 1; border-radius: 999px; }
  .tabs button.on { background: var(--accent); color: var(--bg, #111); border-color: var(--accent); font-weight: 600; }
  .auto { align-items: flex-start; gap: 0.5rem; flex-wrap: nowrap; }
  .auto input { margin-top: 0.2rem; }
</style>
