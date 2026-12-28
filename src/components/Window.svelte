<script lang="ts">
  // v0.41.0: the one frame of a window: name and ✕ on top, then the tabs, a middle that scrolls, and a foot if there is one. The
  // head, the tabs and the foot never scroll away. v0.42.0: every window hangs at the same height, near the top. One that changes
  // (tabs, filters: `steady`) has a least size too, so what is under the tabs does not jump.
  // It hangs on the page itself (like PhoneSheet): a panel that scrolls or has its own colours cannot cut it off or see through it.
  // What it lies over (`z`): --z-win (25) is over everything of the page, also over a fight (24): settings, guide. A window that belongs to a place says z={23}, so that a fight covers it.
  // For a choice or a workbench on a phone there is PhoneSheet; for a question AskWindow. Escape, Back and a tap beside it close it.
  import { holdFocus } from '../lib/modal';
  import type { Snippet } from 'svelte';
  let { title, onclose, width = 560, steady = false, book = false, at = '', z = 'var(--z-win)', head, info, side, tabs, foot, children }: {
    title: string; onclose: () => void; /** at most, in px */ width?: number; steady?: boolean; /** fills its height; the content scrolls by itself */ book?: boolean;
    /** which view is open: a new one begins at its top */ at?: string; z?: number | string;
    /** instead of the name: a picture beside it, a line under it */ head?: Snippet; /** ⓘ after the name */ info?: Snippet; /** beside the name: a search */ side?: Snippet;
    tabs?: Snippet; /** stays in sight under the middle */ foot?: Snippet; children: Snippet } = $props();
  let box = $state<HTMLElement>(), mid = $state<HTMLElement>();
  function hang(node: HTMLElement) {
    document.body.append(node);
    const back = box && holdFocus(box);
    return () => { node.remove(); back?.(); };
  }
  $effect(() => { void at; mid?.scrollTo(0, 0); });
</script>

<div class="wback" class:steady={steady || !!tabs} class:book style:z-index={z} role="presentation" {@attach hang} onclick={(e) => { if (e.target === e.currentTarget) onclose(); }}>
  <div class="win" bind:this={box} style:--w="{width}px" role="dialog" aria-label={title} tabindex="-1" onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <header>
      {#if head}<div class="hd">{@render head()}</div>{:else}<h2>{title}{@render info?.()}</h2>{/if}
      {@render side?.()}
      <button class="wx" onclick={onclose} aria-label="Close">✕</button>
    </header>
    {#if tabs}<div class="wtabs">{@render tabs()}</div>{/if}
    <div class="mid" class:stack={!book} bind:this={mid}>{@render children()}</div>
    {#if foot}<footer>{@render foot()}</footer>{/if}
  </div>
</div>

<style>
  .wback { position: fixed; inset: 0; display: grid; justify-items: center; align-items: start; padding: 7vh max(var(--s-4), var(--notch-r)) 0 max(var(--s-4), var(--notch-l)); background: rgb(0 0 0 / 0.66); }
  .win { display: flex; flex-direction: column; width: 100%; max-width: var(--w); max-height: 88vh; max-height: 88dvh; overflow: hidden; background: var(--panel); border-radius: var(--r-3);
    border: 1px solid color-mix(in srgb, var(--accent) 35%, var(--line)); box-shadow: 0 18px 60px rgb(0 0 0 / 0.55); }
  header { flex: none; display: flex; align-items: center; gap: 0.6rem; padding: 0.35rem 0.4rem 0.35rem 1rem; border-bottom: 1px solid var(--line);
    background: linear-gradient(to bottom, color-mix(in srgb, var(--accent) 9%, var(--panel)), var(--panel)); }
  header:has(+ .wtabs) { border-bottom: 0; }
  h2 { flex: 1; min-width: 0; margin: 0; color: var(--accent); overflow-wrap: anywhere; }
  .hd { flex: 1; min-width: 0; }
  .wx { flex: none; width: 2.75rem; height: 2.75rem; min-height: var(--h-4); padding: 0; background: none; border: 0; font-size: 1.1rem; color: var(--muted); }
  .wx:hover { color: var(--text); }
  .wtabs { flex: none; padding: 0 0.5rem; }
  .mid { flex: 1 1 auto; min-height: 0; overflow: hidden auto; overscroll-behavior: contain; padding: 0.9rem 1rem 1.1rem; }
  footer { flex: none; display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; padding: 0.6rem 1rem; border-top: 1px solid var(--line); background: var(--panel-2); }
  .steady .win { min-height: min(70vh, 38rem); }
  .book .win { height: min(88vh, 980px); max-height: none; }
  .book .mid { display: flex; flex-direction: column; overflow: hidden; padding: 0; }
  @media (max-width: 860px) {
    .wback { padding: calc(4vh + env(safe-area-inset-top)) max(0.6rem, var(--notch-r)) 0 max(0.6rem, var(--notch-l)); }
    .win { max-height: calc(94vh - env(safe-area-inset-top) - env(safe-area-inset-bottom)); max-height: calc(94dvh - env(safe-area-inset-top) - env(safe-area-inset-bottom)); }
    .steady .win { min-height: 70vh; min-height: 70dvh; }
  }
  @media (max-width: 760px) {
    .book { padding: 0; }
    .book .win { height: 100vh; height: 100dvh; max-height: none; border: 0; border-radius: 0; padding-top: env(safe-area-inset-top); }
    .book header { flex-wrap: wrap; }
  }
</style>
