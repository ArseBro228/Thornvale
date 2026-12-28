<script lang="ts">
  // v0.39.3: a window for phones. `full` fills the screen (the workbench); without it the window comes up from the bottom (one choice at the bench). Its name and its foot stay in place,
  // only the middle scrolls. It hangs on the page itself, so a panel that scrolls or measures itself cannot cut it off. ✕, Back, Escape, a tap beside it or a pull on its top close it.
  import { holdFocus } from '../lib/modal';
  import type { Snippet } from 'svelte';
  import { asks } from '../lib/ask.svelte';
  let { title, onclose, full = false, at = '', z, info, head, foot, children }:
    { title: string; onclose: () => void; full?: boolean; /** what the window shows now: when it changes, it begins at the top */ at?: string; /** its layer, for a sheet that comes up over a fight */ z?: string; /** after the name */ info?: Snippet; /** stays above the part that scrolls */ head?: Snippet; /** stays below it */ foot?: Snippet; children: Snippet } = $props();
  let box = $state<HTMLElement>(), mid = $state<HTMLElement>();
  $effect(() => { void at; mid?.scrollTo(0, 0); });

  function hang(node: HTMLElement) {
    document.body.append(node);
    const back = box && holdFocus(box);
    return () => { node.remove(); back?.(); if (tap) calm(tap); };
  }
  /** Where it was touched last. It closes under the finger, and the second of two quick taps would land on what lay behind it: there it does nothing. */
  let tap: PointerEvent | undefined;
  function calm(at: PointerEvent) {
    const stop = (e: MouseEvent) => { if (Math.hypot(e.clientX - at.clientX, e.clientY - at.clientY) < 40) { e.preventDefault(); e.stopPropagation(); } };
    addEventListener('click', stop, true);
    setTimeout(() => removeEventListener('click', stop, true), 450);
  }
  function key(e: KeyboardEvent) {
    if (e.key !== 'Escape') return;
    e.preventDefault(); e.stopPropagation();
    // A question of the game lies above this window: Back answers that one first.
    const ask = asks.list.at(-1);
    if (ask) ask.done(ask.kind === 'confirm' ? false : null); else onclose();
  }
  let y = 0;
  const down = (e: PointerEvent) => { y = e.clientY; };
  const up = (e: PointerEvent) => { if (!full && e.clientY - y > 40) onclose(); };
</script>

<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
<div class="back" class:full style:z-index={z} {@attach hang} onpointerdowncapture={(e) => { tap = e; }} onclick={(e) => { if (e.target === e.currentTarget) onclose(); }}>
  <div class="sheet" role="dialog" aria-modal="true" aria-label={title} tabindex="-1" bind:this={box} onkeydown={key}>
    <header onpointerdown={down} onpointerup={up}>
      {#if !full}<i class="grab" aria-hidden="true"></i>{/if}
      <h2>{title}{@render info?.()}</h2>
      <button class="x" aria-label="Close" onclick={onclose}>✕</button>
    </header>
    {#if head}<div class="head">{@render head()}</div>{/if}
    <div class="mid" bind:this={mid}>{@render children()}</div>
    {#if foot}<footer>{@render foot()}</footer>{/if}
  </div>
</div>

<style>
  .back { position: fixed; inset: 0; z-index: 23; display: flex; align-items: flex-end; background: rgb(0 0 0 / 0.6); animation: fade 0.15s ease-out; }
  .sheet { display: flex; flex-direction: column; width: 100%; padding-inline: var(--notch-l) var(--notch-r); max-height: 88dvh; background: var(--panel); border-top: 2px solid color-mix(in srgb, var(--accent) 55%, var(--line)); border-radius: 16px 16px 0 0; outline: none; animation: up 0.18s ease-out; }
  @media (min-width: 861px) { .back:not(.full) .sheet { max-width: 46rem; margin-inline: auto; } }
  .full .sheet { height: 100%; max-height: none; border: 0; border-radius: 0; padding-top: env(safe-area-inset-top); }
  header { position: relative; flex: none; display: flex; align-items: center; gap: 0.5rem; padding: 0.55rem 0.4rem 0.3rem 0.9rem; touch-action: none; }
  .full header { padding-top: 0.3rem; border-bottom: 1px solid var(--line); }
  .grab { position: absolute; left: 50%; top: 0.35rem; width: 44px; height: 5px; margin-left: -22px; border-radius: 3px; background: #4a4236; }
  h2 { flex: 1; min-width: 0; margin: 0; font-size: 1.15rem; overflow-wrap: anywhere; }
  .x { flex: none; width: 2.9rem; height: 2.9rem; min-height: 0; padding: 0; background: none; border: 0; font-size: 1.15rem; color: var(--muted); }
  .head { flex: none; padding: 0 0.9rem 0.6rem; border-bottom: 1px solid var(--line); }
  .head:empty { display: none; }
  .full .head { padding: 0 0.6rem; border: 0; }
  .mid { position: relative; flex: 1; min-height: 0; overflow: hidden auto; overscroll-behavior: contain; padding: 0.8rem 0.9rem 1rem; }
  .mid:has(:global(.phone-bar)) { padding-bottom: 0; }   /* that bar is the foot itself */
  footer:empty { display: none; }
  footer { flex: none; padding: 0.6rem 0.9rem calc(0.6rem + env(safe-area-inset-bottom)); border-top: 1px solid var(--line); background: var(--panel-2); }
  @keyframes fade { from { opacity: 0; } }
  @keyframes up { from { transform: translateY(25%); } }
  @media (prefers-reduced-motion: reduce) { .back, .sheet { animation: none; } }
</style>
