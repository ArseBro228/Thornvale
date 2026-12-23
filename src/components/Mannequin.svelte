<script lang="ts">
  // v0.39.0: the hero, dressed in the real drawings of everything that is worn (lib/dollart.ts).
  import { figureArt, figureBox, type Figure, type Outfit } from '../lib/dollart';
  import type { EquipSlot } from '../lib/types';
  let { who, worn, active = null, onpick, label = '' }: { who: Figure; worn: Outfit; /** the place that is open: its piece shines */ active?: EquipSlot | null; onpick?: (s: EquipSlot) => void; label?: string } = $props();
  const uid = $props.id();
  const art = $derived(figureArt({ race: who.race, look: who.look }, worn, uid.replace(/\W/g, '')));
  let el = $state<SVGSVGElement | null>(null);
  $effect(() => {
    void art;
    for (const g of el?.querySelectorAll<SVGGElement>('[data-slot]') ?? []) g.classList.toggle('hl', g.dataset.slot === active);
  });
  function tap(ev: MouseEvent) {
    const s = (ev.target as Element).closest<SVGGElement>('[data-slot]')?.dataset.slot;
    if (s && onpick) onpick(s as EquipSlot);
  }
</script>

<!-- The places around the figure are buttons of their own, so the figure needs no keys. -->
<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
<svg bind:this={el} viewBox={figureBox(worn)} class="mq" class:live={!!onpick} role="img" aria-label={label} onclick={tap}>{@html art}</svg>

<style>
  .mq { display: block; width: 100%; height: auto; }
  .live :global([data-slot]) { cursor: pointer; }
  .live :global([data-slot]:hover) { filter: brightness(1.18); }
  .mq :global(.hl) { filter: drop-shadow(0 0 7px #f2cf7c) brightness(1.15); }
</style>
