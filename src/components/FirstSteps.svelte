<script lang="ts">
  // v0.15.1: a short list of what to do first, for heroes who have just walked through the gate.
  // It reads the hero's own progress, ticks itself off and goes away when done (or when dismissed).
  import { game } from '../lib/game.svelte';
  import { city } from '../lib/city.svelte';
  import { screen } from '../lib/screen.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const key = $derived(`tv-first-steps-${c.id}`);
  let hidden = $state(false);
  $effect(() => { hidden = localStorage.getItem(key) === 'off'; });

  const quests = $derived(city.state?.quests ?? []);
  const done = (id: string) => !!city.state?.story_done?.includes(id) || quests.some((q) => q.id === id && (q.status === 'claimed' || q.times_done > 0));
  // v0.20.9: the steps follow the story start on Hearthmoor Isle, then the first days under a banner.
  // Heroes who already have a side skipped the isle, so its steps count as done for them.
  const sided = $derived(!!c.side);
  // The city answer only lists the quests of the city you stand in, so remember the Steward once seen.
  let stewardSeen = $state(false);
  $effect(() => { stewardSeen = localStorage.getItem(`tv-steward-${c.id}`) === '1'; });
  $effect(() => {
    if (!stewardSeen && quests.some((q) => q.id.startsWith('first_') && (q.status !== null || q.times_done > 0))) {
      localStorage.setItem(`tv-steward-${c.id}`, '1');
      stewardSeen = true;
    }
  });
  const steps = $derived([
    {
      done: c.kills > 0,
      title: 'Win a fight at the wreck',
      how: 'You woke at the Wreck of the Gull, on the shore of Hearthmoor Isle. Pick a Thornrat or a Shingle Crab there and press Fight. Attack each turn; Defend when a monster gathers itself for a heavy blow.',
    },
    {
      done: sided || done('story_wreck'),
      title: 'Report to Captain Brannoc',
      how: 'After two wins at the wreck, walk up to Hearthmoor on the map and find the Watch house in the Central Square. Hand in "The wreck of the Gull" and take his next quest: every story quest teaches one thing and pays gold and experience. Open the People tab of any place to see who has work for you (❗) or a quest to take back (?).',
    },
    {
      done: c.level >= 2 && c.stat_points === 0,
      title: 'Reach level 2 and spend your attribute points',
      how: 'Every level gives 5 attribute points. Spend them on the Hero tab: Strength for a classless start, Vitality if fights leave you too wounded. Story quests also give keepsakes: use them on the Hero tab for more points.',
    },
    {
      done: !!c.class,
      title: 'Join a class',
      how: 'In the Class Masters district of Hearthmoor the class trainers take recruits from level 1. Take the initiation quest of the one you like, finish it and you get the class, its weapon and its first skills.',
    },
    {
      done: sided,
      title: 'Sail from the harbour at level 6',
      how: 'Finish the Hearth Moot story, then walk to the Harbour and talk to Osric Harrow, the Harbourmaster. Choose one of the six kingdoms or the Free City of Ashcross: the ship takes you to its capital at once, and there is no way back to the isle. The guide\'s Kingdoms & races tab compares them.',
    },
    {
      done: stewardSeen,
      title: 'Report to the Steward',
      how: 'In your capital, walk to the Steward\'s hall and choose Talk. The Steward\'s three quests show you the war board, the mailbox and the first threat at home.',
    },
  ]);
  const doneCount = $derived(steps.filter((s) => s.done).length);
  const next = $derived(steps.findIndex((s) => !s.done));
  const show = $derived(!hidden && c.level <= 12 && doneCount < steps.length);

  // v0.22.17: on phones the list is one line (how far you are and the next step) until you tap it.
  let open = $state(false);
  const folded = $derived(screen.phone && !open);

  function dismiss() {
    localStorage.setItem(key, 'off');
    hidden = true;
  }
</script>

{#if show && folded}
  <button class="first line" onclick={() => (open = true)} aria-expanded="false">
    <span class="mark" aria-hidden="true">{next + 1}</span>
    <span class="lt"><span class="muted">First steps {doneCount}/{steps.length}</span> · {steps[next]?.title ?? ''}</span>
    <span class="chev" aria-hidden="true">▾</span>
  </button>
{:else if show}
  <div class="first">
    <div class="spread">
      <strong>First steps <span class="muted small">{doneCount}/{steps.length}</span></strong>
      <span class="row">
        <button class="link small" onclick={() => (game.guideOpen = true)}>Open the guide</button>
        <button class="link small" onclick={dismiss} title="Hide this list for good">Hide</button>
        {#if screen.phone}<button class="link fold" onclick={() => (open = false)} aria-label="Hide the list">▴</button>{/if}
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
  .mark { width: 1.4rem; height: 1.4rem; border-radius: 50%; border: 1px solid var(--line); display: grid; place-items: center; font-size: max(0.75rem, var(--fs-min)); }
  li.done .mark { color: var(--good); border-color: var(--good); }
  li.next .mark { color: var(--accent); border-color: var(--accent); }
  .t { display: block; }
  .how { display: block; color: var(--muted); margin-top: 0.1rem; }
  .first.line { display: flex; align-items: center; gap: 0.5rem; width: 100%; text-align: left; min-height: 2.6rem; padding: 0.35rem 0.6rem; color: var(--text); }
  .first.line .mark { flex: none; color: var(--accent); border-color: var(--accent); }
  .first.line .lt { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.9rem; }
  .chev { flex: none; color: var(--accent); }
  .fold { padding: 0 0.4rem; font-size: 1rem; }
</style>
