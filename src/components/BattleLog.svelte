<script lang="ts">
  import type { BattleLine } from '../lib/types';
  import { partyLine } from '../lib/logtext.svelte';

  let {
    lines,
    live = false,
    names = {},
    me = '',
  }: { lines: BattleLine[]; live?: boolean; names?: Record<string, string>; me?: string } = $props();
  let box: HTMLElement | undefined = $state();

  // Keep the newest line in view, also when the log opens with the fight already over (v0.40.3: it stood at turn 1 again).
  $effect(() => {
    void lines.length;
    if (box) box.scrollTop = box.scrollHeight;
  });

  /** In party fights, lines like "Firebolt hits for 40" get a tag saying whose it was. */
  function tag(l: BattleLine, text: string): string {
    if (!l.n || l.n === me || l.w === 'monster') return '';
    const n = names[l.n];
    return n && !text.includes(n) ? n : '';
  }
</script>

<!-- v0.40.3: what happens in a fight is read out; the box can be scrolled with the keyboard. -->
<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
<div class="blog" bind:this={box} tabindex="0" role={live ? 'log' : 'region'} aria-label="Fight log" aria-live={live ? 'polite' : 'off'} aria-relevant="additions">
<ol>
  {#each lines as l, i (i)}
    {#if i === 0 || lines[i - 1].t !== l.t}<li class="turn">{l.t === 0 ? 'Ambush' : `Turn ${l.t}`}</li>{/if}
    {@const text = partyLine(l, names, me)}
    {@const who = tag(l, text)}
    <li class={l.w} class:ally={!!l.n && l.n !== me && l.w === 'hero'}>{#if who}<span class="who">{who}</span>{/if}{text}</li>
  {/each}
</ol>
</div>

<style>
  ol { list-style: none; margin: 0; padding: 0; }
  .blog { padding: 0.4rem 0.6rem; max-height: 32vh; overflow: auto; background: var(--bg); border-radius: 8px; font-size: 0.9rem; }
  .blog li { padding: 0.12rem 0; }
  .turn { color: var(--muted); font-size: max(0.75rem, var(--fs-min)); text-transform: uppercase; letter-spacing: 0.08em; margin-top: 0.3rem; }
  .hero { color: var(--text); }
  .hero.ally { color: #c9d6e8; }
  .monster { color: #e0a090; }
  .pet { color: var(--good); }
  .info { color: var(--accent); }
  .who { display: inline-block; font-size: max(0.72rem, var(--fs-min)); padding: 0 0.4em; margin-right: 0.4em; border-radius: 4px; background: var(--panel-2); color: var(--muted); border: 1px solid var(--line); }
</style>
