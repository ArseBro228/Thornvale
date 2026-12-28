<script lang="ts">
  // v0.22.20: a row that slides sideways when it does not fit, and says so: the edge that hides more
  // fades out under an arrow you can tap. The chosen tab (aria-selected) is always brought into view.
  import type { Snippet } from 'svelte';
  import { tabKeys } from '../lib/tabkeys';
  import NavIcon from './NavIcon.svelte';
  let { children, role, label }: { children: Snippet; role?: 'tablist' | 'group' | 'toolbar'; label?: string } = $props();
  let el = $state<HTMLDivElement>();
  let left = $state(false);
  let right = $state(false);
  function measure() {
    if (!el) return;
    left = el.scrollLeft > 4;
    right = el.scrollLeft + el.clientWidth < el.scrollWidth - 4;
  }
  function showChosen() {
    const t = el?.querySelector<HTMLElement>('[aria-selected="true"], [aria-pressed="true"]');
    if (!el || !t) return;
    const a = t.offsetLeft - 44, b = t.offsetLeft + t.offsetWidth + 44;   // the arrow is 30 wide, with a rim
    if (a < el.scrollLeft) el.scrollLeft = Math.max(0, a);
    else if (b > el.scrollLeft + el.clientWidth) el.scrollLeft = b - el.clientWidth;
  }
  $effect(() => {
    if (!el) return;
    const node = el;
    const again = () => { showChosen(); measure(); };
    again();
    const ro = new ResizeObserver(again);
    ro.observe(node);
    const mo = new MutationObserver(again);
    mo.observe(node, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['aria-selected', 'aria-pressed'] });
    return () => { ro.disconnect(); mo.disconnect(); };
  });
  const nudge = (d: number) => el?.scrollBy({ left: d * el.clientWidth * 0.7, behavior: 'smooth' });
</script>

<div class="hs" class:more-l={left} class:more-r={right}>
  <div class="hs-in" bind:this={el} onscroll={measure} {role} aria-label={label} use:tabKeys={role === 'tablist'}>{@render children()}</div>
  {#if left}<button class="hs-b hs-l" aria-label="Show what is to the left" onclick={() => nudge(-1)}><NavIcon name="left" size={18} /></button>{/if}
  {#if right}<button class="hs-b hs-r" aria-label="Show what is to the right" onclick={() => nudge(1)}><NavIcon name="right" size={18} /></button>{/if}
</div>

<style>
  .hs { position: relative; min-width: 0; }
  .hs-in { display: flex; gap: var(--hs-gap, 0.4rem); overflow-x: auto; scrollbar-width: none; overscroll-behavior-x: contain; scroll-behavior: smooth; scroll-padding-inline: 44px; }   /* v0.42.0: what the keyboard reaches does not stop under an arrow */
  .hs-in::-webkit-scrollbar { display: none; }
  /* The hidden side fades out, so a cut-off button never looks like the end of the row. */
  .hs.more-r .hs-in { -webkit-mask-image: linear-gradient(to left, transparent 0, #000 3.2rem); mask-image: linear-gradient(to left, transparent 0, #000 3.2rem); }
  .hs.more-l .hs-in { -webkit-mask-image: linear-gradient(to right, transparent 0, #000 3.2rem); mask-image: linear-gradient(to right, transparent 0, #000 3.2rem); }
  .hs.more-l.more-r .hs-in { -webkit-mask-image: linear-gradient(to right, transparent 0, #000 3.2rem, #000 calc(100% - 3.2rem), transparent 100%); mask-image: linear-gradient(to right, transparent 0, #000 3.2rem, #000 calc(100% - 3.2rem), transparent 100%); }
  .hs-b { position: absolute; top: 50%; transform: translateY(-50%); width: var(--h-1); height: var(--h-1); min-height: 0; padding: 0; display: grid; place-items: center;
    border-radius: 50%; background: var(--panel-2); border-color: var(--line); color: var(--text); box-shadow: 0 0 0 3px var(--bg); }   /* v0.42.0: filled gold is the one action of a screen; this only slides a row */
  .hs-l { left: 0; }
  .hs-r { right: 0; animation: hs-nudge 1.6s ease-in-out 2; }
  @keyframes hs-nudge { 0%, 100% { transform: translate(0, -50%); } 50% { transform: translate(-5px, -50%); } }
  /* v0.34.0: fingers swipe the row; the arrows only covered the words there. */
  @media (pointer: coarse) { .hs-b { display: none; } }
  @media (prefers-reduced-motion: reduce) { .hs-r { animation: none; } .hs-in { scroll-behavior: auto; } }
</style>
