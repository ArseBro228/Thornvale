<script lang="ts">
  // v0.22.15: the ribbon on a beginner quest of Hearthmoor Isle: story or errand, its chapter, and what it teaches.
  import { STORY, chapterName } from '../lib/storyline';

  let { id, tip = false }: { id: string; tip?: boolean } = $props();
  const m = $derived(STORY[id]);
</script>

{#if m}
  <div class="tagrow">
    <span class="ribbon" class:main={m.main}>🌱 {m.main ? 'Beginner story' : 'Beginner errand'}</span>
    <span class="chap">Chapter {m.chapter} · {chapterName(m.chapter)}</span>
    <span class="learn" title="What this quest teaches">{m.icon} {m.learn}</span>
  </div>
  {#if tip}<p class="tip small">➜ {m.tip}</p>{/if}
{/if}

<style>
  .tagrow { display: flex; flex-wrap: wrap; gap: 0.3rem 0.4rem; align-items: center; font-size: max(0.75rem, var(--fs-min)); min-width: 0; }
  .ribbon { padding: 0.08rem 0.5rem; border-radius: 999px; background: color-mix(in srgb, var(--good) 22%, transparent); color: var(--good);
    border: 1px solid color-mix(in srgb, var(--good) 55%, transparent); font-weight: 600; letter-spacing: 0.02em; white-space: nowrap; }
  .ribbon.main { background: color-mix(in srgb, var(--accent) 22%, transparent); color: var(--accent); border-color: color-mix(in srgb, var(--accent) 55%, transparent); }
  .chap { color: var(--muted); overflow-wrap: anywhere; }
  .learn { padding: 0.08rem 0.45rem; border-radius: 6px; border: 1px dashed var(--line); color: var(--text); white-space: nowrap; }
  .tip { margin: 0.15rem 0 0; color: var(--muted); overflow-wrap: anywhere; }
</style>
