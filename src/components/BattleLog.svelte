<script lang="ts">
  import type { BattleLine } from '../lib/types';

  let { lines, live = false }: { lines: BattleLine[]; live?: boolean } = $props();
  let box: HTMLOListElement | undefined = $state();

  // Keep the newest line in view while fighting.
  $effect(() => {
    void lines.length;
    if (live && box) box.scrollTop = box.scrollHeight;
  });
</script>

<ol class="blog" bind:this={box}>
  {#each lines as l, i (i)}
    {#if i === 0 || lines[i - 1].t !== l.t}<li class="turn">{l.t === 0 ? 'Ambush' : `Turn ${l.t}`}</li>{/if}
    <li class={l.w}>{l.x}</li>
  {/each}
</ol>

<style>
  .blog { list-style: none; margin: 0; padding: 0.4rem 0.6rem; max-height: 32vh; overflow: auto; background: var(--bg); border-radius: 8px; font-size: 0.9rem; }
  .blog li { padding: 0.12rem 0; }
  .turn { color: var(--muted); font-size: 0.75rem; text-transform: uppercase; letter-spacing: 0.08em; margin-top: 0.3rem; }
  .hero { color: var(--text); }
  .monster { color: #e0a090; }
  .pet { color: var(--good); }
  .info { color: var(--accent); }
</style>
