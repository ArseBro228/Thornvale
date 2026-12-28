<script lang="ts" module>
  import type { NavIconName } from './NavIcon.svelte';
  export interface TabItem {
    id: string;
    label: string;
    /** A line icon before the label. */
    icon?: NavIconName;
    /** A small number after the label (0 is shown when it is a number, nothing when undefined). */
    count?: number | string;
    /** The count in red: something is full. */
    full?: boolean;
    /** A green number: points to spend, letters to read. */
    points?: number;
    dot?: boolean;
    /** A red dot: something is wrong or can be lost. */
    alert?: boolean;
    title?: string;
    disabled?: boolean;
  }
</script>

<script lang="ts">
  // v0.34.0: the one look for "views of this screen", everywhere: words on a line, the open one underlined. The main
  // screens are in the menu (left on wide screens, bottom on phones), views are these, filters are round chips.
  import NavIcon from './NavIcon.svelte';
  import HScroll from './HScroll.svelte';
  let { tabs, value, onpick, label, fill = false }: { tabs: TabItem[]; value: string; onpick: (id: string) => void; label?: string; fill?: boolean } = $props();
</script>

<div class="vt" class:fill>
  <HScroll role="tablist" {label}>
    {#each tabs as t (t.id)}
      <button role="tab" aria-selected={value === t.id} class:on={value === t.id} title={t.title} disabled={t.disabled} onclick={() => onpick(t.id)}>
        {#if t.icon}<NavIcon name={t.icon} size={18} />{/if}<span>{t.label}</span>{#if t.count !== undefined}<span class="n" class:full={t.full}>{t.count}</span>{/if}{#if t.points}<span class="pts">{t.points}</span>{:else if t.dot || t.alert}<span class="d" class:alert={t.alert}></span>{/if}
      </button>
    {/each}
  </HScroll>
</div>

<style>
  .vt { --hs-gap: 0.15rem; border-bottom: 1px solid var(--line); min-width: 0; }
  button { display: inline-flex; align-items: center; justify-content: center; gap: 0.4rem; flex: none; min-height: 2.6rem; padding: 0.4rem 0.75rem; white-space: nowrap;
    background: none; border: 0; border-bottom: 2px solid transparent; border-radius: 0; color: var(--muted); }
  button:hover:not(:disabled) { color: var(--text); border-color: transparent; }
  button.on, button.on:hover:not(:disabled) { color: var(--accent); border-bottom-color: var(--accent); }
  .fill button { flex: 1 0 auto; }
  .n { font-size: max(0.8rem, var(--fs-min)); color: var(--muted); font-variant-numeric: tabular-nums; }
  .n.full { color: var(--bad-text); font-weight: 600; }
  .pts { min-width: 1.25rem; padding: 0 0.35rem; border-radius: 999px; background: var(--good); color: #10200a; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; line-height: 1.25rem; text-align: center; }
  .d { width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .d.alert { background: var(--bad); }
  @media (max-width: 860px) { button { padding: 0.4rem 0.6rem; } }
</style>
