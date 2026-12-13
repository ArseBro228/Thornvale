<script lang="ts">
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import {
    TRAINERS,
    abandonQuest,
    city,
    loadCity,
    myQuests,
    questGiver,
    questGoal,
    questRewards,
    questWhere,
    questPlace,
    questHere,
    type Quest,
    type TrainerNpc,
  } from '../lib/city.svelte';
  import { CLASSES } from '../lib/types';
  import { sides, loadSides } from '../lib/sides.svelte';
  import { trData } from '../lib/i18n/index.svelte';

  onMount(() => {
    void loadCity();
    void loadSides();
  });

  const cs = $derived(city.state);
  const quests = $derived(cs ? myQuests() : []);
  const max = $derived(cs?.quest_max_active ?? 6);
  const ready = $derived(quests.filter((q) => q.status === 'ready'));
  const active = $derived(quests.filter((q) => q.status === 'active'));
  const c = $derived(game.me!.character);
  const here = $derived(game.zones.find((z) => z.id === c.location));
  const capitalName = $derived(trData(sides.list.find((s) => s.id === c.side)?.capital ?? 'your capital'));

  const isInitiation = (q: Quest) => q.npc in TRAINERS;
  const handInAt = (q: Quest) => {
    const s = city.spots.find((x) => x.npc === q.npc);
    return !s ? null : s.area === 'class_hall' ? 'the class hall' : `the ${s.name.toLowerCase()}`;
  };
  const rewardText = (q: Quest) =>
    questRewards(q, isInitiation(q) ? `a ${CLASSES[q.npc as TrainerNpc].name}` : undefined);
  const hereToo = (q: Quest) => questHere(q, here?.id);

  function abandon(q: Quest) {
    const msg = q.repeatable && !isInitiation(q)
      ? `Abandon ${q.title}? Your progress is lost.`
      : `Abandon ${q.title}? Your progress is lost, but you can take it again from ${questGiver(q.npc)}.`;
    if (confirm(msg)) void abandonQuest(q.id);
  }
</script>

<div class="stack">
  <div class="panel stack">
    <div class="spread">
      <h2>Quest log</h2>
      <span class="small" class:bad={quests.length >= max}>{quests.length}/{max} quests</span>
    </div>
    <div class="slots" aria-hidden="true">
      {#each Array(max) as _, i (i)}
        <span class:used={i < quests.length} class:done={i < ready.length}></span>
      {/each}
    </div>
    <p class="muted small">
      You can carry up to {max} quests at once, class initiations included. Finished quests keep their slot until you hand them in.
      Quest givers live in Hearthmoor; monsters that count toward a quest are marked with <span class="qmark">📜</span> on the
      Adventure tab.
      {#if quests.length >= max}<span class="bad">Your log is full. Hand in or abandon a quest to take a new one.</span>{/if}
    </p>
  </div>

  {#if !cs}
    <div class="panel"><p class="muted">Reading your notes…</p></div>
  {:else if quests.length === 0}
    <div class="panel stack">
      <p class="small">You have no quests. The people of Hearthmoor always need something done: Captain Brannoc at the Watch house,
        Old Mag in her Herb Garden, Sister Wren on the chapel steps, and the bounty board by the gate.</p>
      <div class="row"><button class="primary" onclick={() => (game.wantTab = 'city')}>Go to the city</button></div>
    </div>
  {/if}

  {#if ready.length}
    <h3 class="sect good">Ready to hand in</h3>
    {#each ready as q (q.id)}{@render questCard(q)}{/each}
  {/if}
  {#if active.length}
    <h3 class="sect">In progress</h3>
    {#each active as q (q.id)}{@render questCard(q)}{/each}
  {/if}
</div>

{#snippet questCard(q: Quest)}
  {@const where = questPlace(q)}
  {@const spot = handInAt(q)}
  <div class="panel quest" class:ready={q.status === 'ready'}>
    <div class="spread">
      <strong>{isInitiation(q) ? 'Initiation: ' : ''}{q.title}</strong>
      <span class="muted small">{questGiver(q.npc)}</span>
    </div>
    <p class="small muted"><em>“{q.intro}”</em></p>
    <div class="small">
      {questGoal(q)}{#if where && q.kind !== 'land'}<span class="muted">{' '}· {q.kind === 'kill' ? 'at' : 'in'} {where}</span>{/if}
      {#if q.status === 'active' && hereToo(q)}<span class="good">{' '}· you are here</span>{/if}
    </div>
    <div class="track"><div style="width:{(q.progress / q.need) * 100}%"></div></div>
    <div class="spread small">
      <span class="muted">{q.progress}/{q.need}</span>
      <span class="muted">Reward: {rewardText(q)}</span>
    </div>
    {#if q.status === 'ready'}
      <p class="small good">Done. Hand it in to {questGiver(q.npc)}{q.npc === 'steward' ? ` at the Steward's hall in ${capitalName}` : spot ? ` at ${spot} in Hearthmoor` : ''}.</p>
    {/if}
    <div class="row">
      {#if q.status === 'ready'}
        <button class="primary" onclick={() => (game.wantTab = 'city')}>Go to the city</button>
      {:else}
        <button class="small" disabled={game.busy} onclick={() => abandon(q)}>Abandon</button>
      {/if}
    </div>
  </div>
{/snippet}

<style>
  .slots { display: flex; gap: 0.3rem; }
  .slots span { flex: 1; height: 6px; border-radius: 3px; background: var(--line); }
  .slots span.used { background: var(--accent); }
  .slots span.done { background: var(--good); }
  .sect { margin: 0.4rem 0 -0.2rem; }
  .quest { display: flex; flex-direction: column; gap: 0.35rem; border-left: 3px solid var(--accent); }
  .quest.ready { border-left-color: var(--good); }
  .quest p { margin: 0; }
  .track { height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .track div { height: 100%; background: var(--good); }
  .qmark { font-size: 0.85em; }
</style>
