<script lang="ts">
  // v0.30.5: how many to buy or sell: type any number, or tap a quick amount.
  let { value, max = 100000, label = 'How many', onchange }: { value: number; max?: number; label?: string; onchange: (n: number) => void } = $props();
  const clamp = (n: number) => Math.max(1, Math.min(Math.floor(Number.isFinite(n) ? n : 1), Math.max(1, max)));
</script>

<span class="qty">
  <input type="number" min="1" max={Math.max(1, max)} inputmode="numeric" aria-label={label} {value}
    oninput={(e) => onchange(clamp(Number(e.currentTarget.value)))} />
  {#each [1, 10, 100] as o (o)}<button type="button" class="link small" onclick={() => onchange(clamp(o))}>{o}</button>{/each}
</span>

<style>
  .qty { display: inline-flex; align-items: center; gap: 0.15rem; }
  .qty input { width: 4.2rem; padding: 0.2rem 0.3rem; }
  .qty button { padding: 0 0.2rem; min-width: 0; }
  @media (pointer: coarse) { .qty button { min-width: 1.8rem; } }   /* "1" is a narrow thing to hit */
</style>
