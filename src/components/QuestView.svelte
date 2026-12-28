<script lang="ts">
  // v0.42.2: one quest, read whole: who asks and why, what to do and where, how far it is, what it pays. Its buttons are QuestActs.
  import StoryTag from './StoryTag.svelte';
  import { game } from '../lib/game.svelte';
  import { city, questAt, questGiver, questGoal, questHere, questRewards, TRAINERS, trialLevel, type Quest, type TrainerNpc } from '../lib/city.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { stepFor } from '../lib/nextstep.svelte';
  import { said } from '../lib/said';
  import { sides } from '../lib/sides.svelte';
  import { STORY } from '../lib/storyline';
  import { CLASSES } from '../lib/types';

  let { q, title = true }: { q: Quest; /** false: the frame around it shows the name */ title?: boolean } = $props();
  const c = $derived(game.me!.character);
  const first = $derived(q.npc in TRAINERS);
  const capital = $derived(trData(sides.list.find((s) => s.id === c.side)?.capital) || __t('your capital'));
  const at = $derived.by(() => {
    const s = city.spots.find((x) => x.npc === q.npc);
    return !s ? null : s.area === 'class_hall' ? 'the class hall' : `the ${s.name.toLowerCase()}`;
  });
  const pays = $derived(questRewards(q, first ? CLASSES[q.npc as TrainerNpc].name : undefined).split(' · '));
  /** What helps with it, or where to look; the quests of the isle bring their own (StoryTag). */
  const hint = $derived(q.status === 'active' && !(q.id in STORY) && (trialLevel(q) || !['zone', 'land'].includes(q.kind)) ? (stepFor(q)?.text ?? '') : '');
</script>

<article class="qv">
  <header>
    {#if title}<h2>{first ? 'Initiation: ' : ''}{q.title}</h2>{/if}
    <p class="small muted">From: {questGiver(q.npc)}</p>
  </header>
  <StoryTag id={q.id} tip={q.status === 'active'} />
  <p class="tale">{said(q.intro)}</p>
  <div class="ob" class:done={q.status === 'ready'}>
    <p><strong>{questGoal(q)}</strong>{#if questAt(q)}<span class="muted">{questAt(q)}</span>{/if}{#if q.status === 'active' && questHere(q, c.location)}<span class="good">{' '}· you are here</span>{/if}</p>
    {#if q.status}<div class="meter"><span class="track"><i style:width="{(q.progress / q.need) * 100}%"></i></span><span class="n">{q.progress}/{q.need}</span></div>{/if}
    {#if hint}<p class="small muted">{hint}</p>{/if}
  </div>
  <div class="get">
    <span class="small muted">You get</span>
    <ul>{#each pays as p}<li>{p}</li>{/each}</ul>
  </div>
  {#if q.afar && q.status === 'ready'}
    <p class="small good">{#if q.npc === 'steward'}Done. You hand this one in from where you stand: a letter goes to the steward.{:else}Done. You hand this one in from where you stand: {questGiver(q.npc)} gets a letter.{/if}</p>
  {:else if q.afar && q.status}
    <p class="small muted">When it is done, you hand it in right here, wherever you stand.</p>
  {:else if q.status === 'ready'}
    <p class="small good">{#if q.npc === 'board'}Done. Hand it in at any Bounty board, in a city or a village.{:else}Done. Hand it in to {questGiver(q.npc)}{q.npc === 'steward' ? ` at the Steward's hall in ${capital}` : c.side && first ? ' in any city that has one' : at ? ` at ${at} in Hearthmoor` : ''}.{/if}</p>
  {/if}
</article>

<style>
  .qv { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-3); }
  p, h2, ul { margin: 0; }
  h2 { font-size: var(--fs-6); overflow-wrap: anywhere; }
  .tale { max-width: 62ch; line-height: 1.5; font-style: italic; }
  .ob { display: grid; gap: var(--s-2); padding: var(--s-3); border: 1px solid var(--line); border-left: 3px solid var(--accent); border-radius: var(--r-2); background: var(--panel-2); }
  .ob.done { border-left-color: var(--good); }
  .meter { display: flex; align-items: center; gap: var(--s-2); }
  .track { flex: 1; height: 6px; border-radius: var(--r-1); background: var(--line); overflow: hidden; }
  .track i { display: block; height: 100%; background: var(--good); }
  .n { font-size: var(--fs-2); font-variant-numeric: tabular-nums; }
  .get { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-2); }
  .get ul { display: contents; list-style: none; }
  .get li { padding: 0.2rem 0.6rem; border: 1px solid var(--line); border-radius: 999px; font-size: var(--fs-2); }
</style>
