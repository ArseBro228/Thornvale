<script lang="ts">
  // v0.39.3: one choice at the workbench on a phone: what it is about, what is picked now, and what that gives. A tap opens the list (PhoneSheet.svelte).
  import type { Snippet } from 'svelte';
  let { label, value, sub = '', right = '', tone = '', onclick, icon }:
    { label: string; value: string; sub?: string; /** at the end of the line: how much of it you have */ right?: string; tone?: '' | 'good' | 'bad'; onclick: () => void; icon?: Snippet } = $props();
</script>

<button class="pr" {onclick} aria-haspopup="dialog">
  <span class="ic" aria-hidden="true">{@render icon?.()}</span>
  <span class="tx"><span class="lb">{label}</span><span class="v">{value}</span>{#if sub}<span class="s">{sub}</span>{/if}</span>
  {#if right}<span class="r {tone}">{right}</span>{/if}
  <span class="ch" aria-hidden="true">›</span>
</button>

<style>
  .pr { display: flex; align-items: center; gap: 0.65rem; width: 100%; min-height: 3rem; padding: 0.2rem 0.6rem 0.25rem 0.5rem; text-align: left; line-height: 1.2; white-space: normal; border-radius: 10px; }
  .ic { flex: none; display: grid; place-items: center; width: 2.3rem; height: 2.3rem; }
  .tx { flex: 1; min-width: 0; display: grid; overflow-wrap: anywhere; }
  .lb { font-size: 0.8rem; color: var(--muted); }
  .v { font-weight: 600; }
  .s { font-size: 0.85rem; color: color-mix(in srgb, var(--text) 80%, transparent); }
  .r { flex: none; max-width: 32%; font-size: 0.85rem; text-align: right; color: var(--muted); }
  .r.good { color: var(--good); } .r.bad { color: var(--bad-text); }
  .ch { flex: none; font-size: 1.35rem; line-height: 1; color: var(--accent); }
</style>
