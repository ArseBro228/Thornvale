<script lang="ts">
  // v0.42.0: a button that is off says why, in words under it. The reason is tied to the button for a screen reader:
  //   <Why text={full ? 'All places are taken: send one back first.' : null}>
  //     {#snippet children(by)}<button disabled={full} aria-describedby={by} onclick={…}>Hire</button>{/snippet}
  //   </Why>
  // Say what is missing and what helps ("Needs 2 skill points, you have 1."), not only "not possible". No text: only the button.
  import type { Snippet } from 'svelte';
  let { text, end = false, children }: { text?: string | null | false; /** the button stands at the right edge */ end?: boolean; children?: Snippet<[string | undefined]> } = $props();
  const id = $props.id();
</script>

<div class="why" class:end>{@render children?.(text ? id : undefined)}{#if text}<span class="t" {id}>{text}</span>{/if}</div>

<style>
  .why { display: inline-flex; flex-direction: column; align-items: flex-start; gap: var(--s-1); min-width: 0; max-width: 100%; }
  .end { align-items: flex-end; text-align: right; }
  .t { font-size: var(--fs-2); line-height: 1.3; color: var(--bad-text); }
</style>
