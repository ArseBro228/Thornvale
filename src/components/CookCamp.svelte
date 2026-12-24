<script lang="ts">
  // v0.33.9: the Cooking & camp window (🍲 in the top bar, key K). Cook: the pot. Eat & drink: the Larder, Hunger and
  // Thirst and auto-eat. Camp: CampPanel. Arsen asked to set up camp "via the icon related to cooking".
  import Window from './Window.svelte';
  import { lazy } from '../lib/lazy';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import { game } from '../lib/game.svelte';
  import { campTab, loadCampInfo, setFoodAuto } from '../lib/clime.svelte';
  import CampPanel from './CampPanel.svelte';
  const Kitchen = lazy('Kitchen');

  let { onclose }: { onclose: () => void } = $props();
  const inCity = $derived(game.zones.some((z) => z.city && z.id === game.me?.character.location));
  $effect(() => { if (!campTab.info) void loadCampInfo(); });
  const auto = $derived(campTab.info?.food_auto ?? false);
</script>

<Window title="Cooking &amp; camp" {onclose} at={game.cookTab}>
  {#snippet tabs()}<Tabs fill label="Cooking and camp" value={game.cookTab} onpick={(v) => (game.cookTab = v as typeof game.cookTab)}
      tabs={[{ id: 'cook', label: 'Cook' }, { id: 'eat', label: 'Eat & drink' }, { id: 'camp', label: 'Camp' }]} />{/snippet}
  <div class="stack cc">
    {#if game.cookTab === 'cook'}
      <Kitchen campfire={!inCity} part="pot" />
    {:else if game.cookTab === 'eat'}
      <Kitchen campfire={!inCity} part="larder" />
      <label class="row small auto"><input type="checkbox" checked={auto} disabled={game.busy} onchange={(e) => setFoodAuto((e.currentTarget as HTMLInputElement).checked)} />
        <strong>Auto-eat</strong><Info>When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.</Info></label>
    {:else}
      <CampPanel />
    {/if}
  </div>
</Window>

<style>
  .cc > :global(.panel) { padding: 0; border: 0; background: none; box-shadow: none; }
  .auto { gap: 0.5rem; }
</style>
