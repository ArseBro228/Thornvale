<script lang="ts">
  // v0.43.5: the ammunition slot beside the other places of the hero. It shows what is loaded (or, without a weapon that shoots,
  // the strongest held) and how many; a tap opens the list.
  import { dressed, gearUrl, isDrawn } from '../lib/gearlook';
  import { game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import SlotIcon from './SlotIcon.svelte';

  let { open, onpick }: { open: boolean; onpick: () => void } = $props();
  const me = $derived(game.me!);
  const used = $derived(me.gear?.ammo_kind ?? null);
  const shown = $derived.by(() => {
    const held = (me.quiver ?? []).filter((a) => a.qty > 0 && game.arrowTypes[a.id]);
    if (used) return held.find((a) => a.id === me.gear?.arrow_id);
    return [...held].sort((a, b) => game.arrowTypes[b.id].atk - game.arrowTypes[a.id].atk)[0];
  });
  const t = $derived(shown ? game.arrowTypes[shown.id] : null);
  const src = $derived(t && isDrawn(t) ? gearUrl(dressed({ item: t }), true) : '');
  const says = $derived(shown && t ? __t('Ammunition: {0}', [`${t.name}, ${num(shown.qty)}`]) : __t('Ammunition: {0}', [__t('empty')]));
</script>

<button class="at" class:active={open} class:none={!shown} class:out={!!used && !shown} title={says} aria-label={says} aria-expanded={open} onclick={onpick}>
  {#if src}<img {src} alt="" draggable="false" />{:else}<span class="gl"><SlotIcon kind="arrows" size={22} /></span>{/if}
  {#if shown}<span class="n">{shown.qty >= 10000 ? `${Math.floor(shown.qty / 1000)}k` : shown.qty}</span>{/if}
</button>

<style>
  .at { position: relative; width: 100%; aspect-ratio: 1; min-width: 0; min-height: 0; padding: 0; display: grid; place-items: center; border-radius: 8px; overflow: hidden;
    border: 1.5px solid color-mix(in srgb, #a99f8a 75%, #14100c); background: radial-gradient(circle at 50% 38%, #4b4232, #15110d 82%); box-shadow: inset 0 0 0 1px #0006; }
  img { width: 100%; height: 100%; padding: 5%; box-sizing: border-box; display: block; pointer-events: none; }
  .gl { color: #d8ceb8; display: grid; }
  .none { border-style: dashed; border-width: 1px; background: #17130fcc; }
  .none .gl { color: #6f6553; }
  .out { border-color: var(--bad); } .out .gl { color: var(--bad-text); }
  .active, .active:hover { border-color: var(--accent); box-shadow: 0 0 0 2px var(--accent); }
  .n { position: absolute; right: 3px; bottom: 3px; font-size: 0.7rem; line-height: 1; font-variant-numeric: tabular-nums; color: #e9dcc0; text-shadow: 0 0 3px #000, 0 1px 2px #000, 0 0 2px #000; pointer-events: none; }
</style>
