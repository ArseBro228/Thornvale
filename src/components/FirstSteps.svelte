<script lang="ts">
  // v0.15.1: a short list of what to do first, for heroes who have just walked through the gate.
  // It reads the hero's own progress, ticks itself off and goes away when done (or when dismissed).
  import { game } from '../lib/game.svelte';
  import { city } from '../lib/city.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const key = $derived(`tv-first-steps-${c.id}`);
  let hidden = $state(false);
  $effect(() => { hidden = localStorage.getItem(key) === 'off'; });

  const quests = $derived(city.state?.quests ?? []);
  const steps = $derived([
    {
      done: quests.some((q) => q.status !== null || q.times_done > 0) || c.kills >= 6,
      title: 'Take your first quest',
      how: 'Walk to the Watch house in the Central Square and talk to Captain Brannoc. "Rats in the Grain" pays gold and experience for six Thornrats.',
    },
    {
      done: c.kills > 0,
      title: 'Win a fight',
      how: 'Open Hearthmoor Vale on the map, pick Mossy Hollow and walk there. Thornrats and Moss Beetles are level 1. Attack each turn; Defend when a monster gathers itself for a heavy blow.',
    },
    {
      done: c.level >= 2 && c.stat_points === 0,
      title: 'Reach level 2 and spend your attribute points',
      how: 'Every level gives 5 attribute points. Spend them on the Hero tab: Strength for a classless start, Vitality if fights leave you too wounded.',
    },
    {
      done: !!c.class,
      title: 'Join a class',
      how: 'In the Class Masters district of Hearthmoor the class trainers take recruits. Take the initiation quest of the one you like, finish it and you get the class, its weapon and its first skills.',
    },
  ]);
  const doneCount = $derived(steps.filter((s) => s.done).length);
  const next = $derived(steps.findIndex((s) => !s.done));
  const show = $derived(!hidden && c.level <= 8 && doneCount < steps.length);

  function dismiss() {
    localStorage.setItem(key, 'off');
    hidden = true;
  }
</script>

{#if show}
  <div class="first">
    <div class="spread">
      <strong>First steps <span class="muted small">{doneCount}/{steps.length}</span></strong>
      <span class="row">
        <button class="link small" onclick={() => (game.guideOpen = true)}>Open the guide</button>
        <button class="link small" onclick={dismiss} title="Hide this list for good">Hide</button>
      </span>
    </div>
    <ol>
      {#each steps as s, i (s.title)}
        <li class:done={s.done} class:next={i === next}>
          <span class="mark" aria-hidden="true">{s.done ? '✓' : i + 1}</span>
          <span>
            <span class="t">{s.title}</span>
            {#if i === next}<span class="how small">{s.how}</span>{/if}
          </span>
        </li>
      {/each}
    </ol>
  </div>
{/if}

<style>
  .first { border: 1px solid color-mix(in srgb, var(--accent) 45%, transparent); background: color-mix(in srgb, var(--accent) 7%, transparent); border-radius: 10px; padding: 0.55rem 0.7rem; display: grid; gap: 0.4rem; }
  ol { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.3rem; }
  li { display: grid; grid-template-columns: 1.5rem 1fr; gap: 0.45rem; align-items: start; color: var(--muted); }
  li.next { color: var(--text); }
  li.done .t { text-decoration: line-through; }
  .mark { width: 1.4rem; height: 1.4rem; border-radius: 50%; border: 1px solid var(--line); display: grid; place-items: center; font-size: 0.75rem; }
  li.done .mark { color: var(--good); border-color: var(--good); }
  li.next .mark { color: var(--accent); border-color: var(--accent); }
  .t { display: block; }
  .how { display: block; color: var(--muted); margin-top: 0.1rem; }
</style>
