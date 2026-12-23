<script lang="ts">
  // v0.36.4: the temper of a piece on its card: the color of the material, the nature and what it gives. v0.37.6: and its heart.
  import { temperOn } from '../lib/temper';
  import { heartOn } from '../lib/hearts';
  import type { InventoryEntry } from '../lib/types';
  let { e }: { e: Pick<InventoryEntry, 'temper' | 'temper_bonus' | 'heart' | 'heart_bonus'> } = $props();
  const t = $derived(temperOn(e));
  const h = $derived(heartOn(e));
</script>

{#if t}<span class="tm" style:--c={t.color}><i aria-hidden="true"></i><strong>{t.name}</strong>{#if t.text}<span>{t.text}</span>{/if}</span>{/if}
{#if h}<span class="tm" style:--c={h.color}><i class="h" aria-hidden="true"></i><strong>{h.name}</strong>{#if h.text}<span>{h.text}</span>{/if}</span>{/if}

<style>
  .tm { display: inline-flex; flex-wrap: wrap; align-items: baseline; gap: 0 0.4em; color: color-mix(in srgb, var(--c) 40%, #fff); }
  .tm + .tm { margin-left: 0.7em; }
  i { width: 0.62em; height: 0.62em; flex: none; align-self: center; transform: rotate(45deg); background: linear-gradient(135deg, color-mix(in srgb, var(--c) 45%, #fff), var(--c) 50%, color-mix(in srgb, var(--c) 65%, #000)); box-shadow: 0 0 0 1px rgb(255 255 255 / 0.22); }
  i.h { border-radius: 50%; background: radial-gradient(circle at 40% 35%, #fff, var(--c) 45%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0.5em 0.1em color-mix(in srgb, var(--c) 70%, transparent); }
  span { color: var(--text); }
</style>
