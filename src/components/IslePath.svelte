<script lang="ts">
  // v0.22.15: the beginner's path of Hearthmoor Isle, chapter by chapter: what is done, what can be taken, what comes later.
  // v0.43.0: a page of its own in the quest log.
  import { city } from '../lib/city.svelte';
  import { game } from '../lib/game.svelte';
  import { CHAPTERS, STORY } from '../lib/storyline';

  const done = $derived(new Set(city.state?.story_done ?? []));
  const ids = Object.keys(STORY);
  const state = (id: string) => {
    if (done.has(id)) return 'done';
    const q = city.state?.quests.find((x) => x.id === id);
    if (q?.status === 'ready') return 'ready';
    if (q?.status === 'active') return 'active';
    return q && q.min_level <= game.me!.character.level ? 'open' : 'later';
  };
  const SIGN: Record<string, string> = { done: '✓', ready: '?', active: '…', open: '!' };
</script>

<div class="path">
  <p>Story quests (gold) carry the tale of the isle; errands (green) are a first try of one thing each. Do as many as you like before you sail: whatever you try here, you will know how to do over the water.</p>
  <p class="small muted">✓ done · ! ready to take · … in progress · ? hand it in · faded: later</p>
  {#each CHAPTERS as ch (ch.n)}
    {@const list = ids.filter((id) => STORY[id].chapter === ch.n)}
    <div class="chap">
      <div class="small"><strong>{ch.n}. {ch.name}</strong> <span class="muted">{list.filter((id) => done.has(id)).length}/{list.length}</span></div>
      <div class="steps">
        {#each list as id (id)}
          {@const st = state(id)}
          <span class="step {st}" class:main={STORY[id].main} title={STORY[id].tip}><span class="si">{SIGN[st] ?? STORY[id].icon}</span>{STORY[id].learn}</span>
        {/each}
      </div>
    </div>
  {/each}
</div>

<style>
  .path { display: grid; gap: var(--s-3); }
  p { margin: 0; }
  .chap { display: grid; gap: var(--s-1); }
  .steps { display: flex; flex-wrap: wrap; gap: var(--s-1); }
  .step { display: inline-flex; align-items: center; gap: var(--s-1); padding: 0.15rem 0.5rem 0.15rem 0.2rem; border-radius: 999px; font-size: var(--fs-2); border: 1px solid color-mix(in srgb, var(--good) 45%, var(--line)); color: var(--text); }
  .step.main { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  .si { width: 1.2rem; height: 1.2rem; border-radius: 50%; display: inline-grid; place-items: center; font-size: var(--fs-1); font-weight: 800; background: var(--panel-2); }
  .step.done { background: color-mix(in srgb, var(--good) 16%, transparent); }
  .step.done .si, .step.ready .si { background: var(--good); color: #10200a; }
  .step.open .si { background: var(--accent); color: #1a1408; }
  .step.later, .step.later.main { color: var(--muted); border-color: var(--line); }
  .step.later .si { opacity: 0.6; }
</style>
