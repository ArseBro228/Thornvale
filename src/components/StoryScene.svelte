<script lang="ts">
  // v0.20.8: a story quest opens as a short scene: the quest giver tells it, a few lines at a time.
  import { holdFocus } from '../lib/modal';
  import { NPCS, story, type QuestNpc } from '../lib/city.svelte';

  const sc = $derived(story.scene);
  const who = $derived(sc && sc.npc ? (NPCS[sc.npc as QuestNpc]?.name ?? sc.npc) : '');
  // Split the intro into sentences and show them in small groups.
  const parts = $derived.by(() => {
    if (!sc) return [] as string[];
    const s = sc.intro.match(/[^.!?]+[.!?]+["”'»]?\s*/g) ?? [sc.intro];
    // Two sentences a page, but never cut a quoted speech in half.
    const open = (t: string) => ((t.match(/"/g)?.length ?? 0) % 2 === 1) || (t.match(/“/g)?.length ?? 0) > (t.match(/”/g)?.length ?? 0) || (t.match(/«/g)?.length ?? 0) > (t.match(/»/g)?.length ?? 0);
    const out: string[] = [];
    let cur = '';
    let n = 0;
    for (const x of s) {
      cur += x;
      n++;
      if (n >= 2 && !open(cur)) { out.push(cur.trim()); cur = ''; n = 0; }
    }
    if (cur.trim()) out.push(cur.trim());
    return out;
  });
  let step = $state(0);
  $effect(() => {
    void sc;
    step = 0;
  });
  // v0.40.9: on a phone the window is lower than the whole prologue: the new part comes into view, and the buttons stay at the foot.
  let box = $state<HTMLDivElement | null>(null);
  $effect(() => {
    if (step > 0) box?.querySelector('.fresh')?.scrollIntoView({ block: 'nearest' });
  });
  function next() {
    if (step < parts.length - 1) step++;
    else story.scene = null;
  }
</script>

{#if sc}
  <div class="backdrop" role="presentation" onclick={next}>
    <div class="panel stack scene" role="dialog" aria-label={sc.title} tabindex="-1" bind:this={box} {@attach holdFocus}
      onclick={(e) => { e.stopPropagation(); next(); }} onkeydown={(e) => { if (e.key === 'Escape') story.scene = null; else if (e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); next(); } }}>
      {#if who}<p class="muted small who">📜 {who}</p>{/if}
      <h2>{sc.title}</h2>
      {#each parts.slice(0, step + 1) as p, i (i)}<p class:fresh={i === step}>{p}</p>{/each}
      <div class="row end">
        <button class="link small" onclick={(e) => { e.stopPropagation(); story.scene = null; }}>Skip</button>
        <button class="primary" onclick={(e) => { e.stopPropagation(); next(); }}>{step < parts.length - 1 ? 'Continue' : sc.end ? 'Close' : 'Begin'}</button>
      </div>
    </div>
  </div>
{/if}

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.72); display: grid; place-items: center; z-index: 30; padding: 1rem; }
  .scene { max-width: 560px; width: 100%; max-height: 86vh; overflow: auto; cursor: pointer; }
  .scene h2 { margin: 0; }
  .who { margin: 0; letter-spacing: 0.04em; }
  .scene p { margin: 0.2rem 0; line-height: 1.5; }
  .fresh { animation: fade 0.5s ease; scroll-margin-bottom: 5rem; }
  .row.end { display: flex; justify-content: flex-end; gap: 0.6rem; align-items: center; position: sticky; bottom: -1rem; margin-bottom: -1rem; padding: 0.6rem 0 1rem; background: var(--panel); }
  @keyframes fade { from { opacity: 0; transform: translateY(4px); } to { opacity: 1; transform: none; } }
</style>
