<script lang="ts">
  // v0.34.0: a part of a screen that most visits do not need: one line with its name and the main fact, opened by a
  // tap. What you opened or closed stays that way on this device.
  import type { Snippet } from 'svelte';
  let { id, title, note = '', start = false, plain = false, children, info }:
    { id: string; title: string; note?: string; /** open the first time */ start?: boolean; /** no panel around it */ plain?: boolean; children: Snippet; info?: Snippet } = $props();
  // svelte-ignore state_referenced_locally
  const key = `tv-fold-${id}`;
  function saved(): boolean {
    try { const v = localStorage.getItem(key); return v === null ? start : v === '1'; } catch { return start; }
  }
  let open = $state(saved());
  function toggle() {
    open = !open;
    try { localStorage.setItem(key, open ? '1' : '0'); } catch { /* private mode */ }
  }
</script>

<section class="fold" class:panel={!plain} class:plain class:open>
  <div class="fh">
    <button class="ft" aria-expanded={open} onclick={toggle}>
      <span class="car" aria-hidden="true">▸</span><span class="nm">{title}</span>{#if note}<span class="nt">{note}</span>{/if}
    </button>
    {#if info}{@render info()}{/if}
  </div>
  {#if open}<div class="fb stack">{@render children()}</div>{/if}
</section>

<style>
  .fold.panel { padding: 0; }
  .fh { display: flex; align-items: center; }
  .fold.panel .fh { padding: 0 1rem 0 0; }
  .ft { display: flex; align-items: center; gap: 0.5rem; flex: 1; min-width: 0; min-height: 2.8rem; padding: 0.4rem 0; background: none; border: 0; text-align: left; }
  .fold.panel .ft { padding: 0.4rem 0 0.4rem 1rem; }
  .car { flex: none; width: 0.9rem; color: var(--muted); transition: transform 0.15s; }
  .open .car { transform: rotate(90deg); color: var(--accent); }
  .nm { font-family: var(--font-title); font-weight: 600; }
  .ft:hover .nm { color: var(--accent); }
  .nt { margin-left: auto; padding-left: 0.6rem; color: var(--muted); font-size: 0.9rem; text-align: right; }
  .fb { padding: 0 0 0.4rem; }
  .fold.panel .fb { padding: 0 1rem 1rem; }
</style>
