<script lang="ts">
  import { game } from '../lib/game.svelte';
  import {
    TOWNSFOLK,
    greetingFor,
    heard,
    loadHeard,
    markHeard,
    openTopics,
    type Topic,
    type Townsperson,
  } from '../lib/townsfolk.svelte';

  let { spot }: { spot: string } = $props();

  $effect.pre(() => {
    void game.me?.character.id;
    loadHeard();
  });

  const c = $derived(game.me!.character);
  const people = $derived(TOWNSFOLK.filter((p) => p.spot === spot));

  /** Who you are talking to, and what has been said in this conversation. */
  let withId = $state<string | null>(null);
  let lines = $state<{ who: 'you' | 'them'; text: string }[]>([]);
  const person = $derived(people.find((p) => p.id === withId) ?? null);
  const topics = $derived(person ? openTopics(person, c.level) : []);
  const fresh = $derived(person ? topics.filter((t) => !heard(person, t)) : []);
  const old = $derived(person ? topics.filter((t) => heard(person, t)) : []);
  const later = $derived(person ? person.topics.length - topics.length : 0);
  let box = $state<HTMLDivElement | null>(null);

  // Walking away ends the conversation.
  $effect(() => {
    void spot;
    withId = null;
  });

  function start(p: Townsperson) {
    withId = p.id;
    lines = [{ who: 'them', text: greetingFor(p, c.class) }];
  }
  function ask(t: Topic) {
    if (!person) return;
    lines = [...lines, { who: 'you', text: t.ask }, ...t.say.map((x) => ({ who: 'them' as const, text: x }))];
    markHeard(person, t);
    queueMicrotask(() => box?.scrollTo({ top: box.scrollHeight, behavior: 'smooth' }));
  }
  const newCount = (p: Townsperson) => openTopics(p, c.level).filter((t) => !heard(p, t)).length;
</script>

{#if people.length}
  <div class="panel stack talk">
    {#if !person}
      <h3>People here</h3>
      {#each people as p (p.id)}
        {@const n = newCount(p)}
        <div class="who">
          <div class="grow">
            <strong>{p.name}</strong> <span class="muted small">· {p.role}</span>
            <div class="muted small"><em>{p.look}</em></div>
          </div>
          <button onclick={() => start(p)}>
            Talk{#if n > 0}<span class="new" title="{n} new thing{n === 1 ? '' : 's'} to ask"></span>{/if}
          </button>
        </div>
      {/each}
    {:else}
      <div class="spread">
        <h3>{person.name} <span class="muted small">· {person.role}</span></h3>
        <button class="small" onclick={() => (withId = null)}>Goodbye</button>
      </div>
      <p class="muted small"><em>{person.look}</em></p>
      <div class="lines" bind:this={box}>
        {#each lines as l, i (i)}
          {#if l.who === 'you'}
            <p class="you small">› {l.text}</p>
          {:else}
            <p class="them">“{l.text}”</p>
          {/if}
        {/each}
      </div>
      <div class="asks">
        {#each fresh as t (t.id)}
          <button class="ask fresh" onclick={() => ask(t)}>{t.ask}</button>
        {/each}
        {#if old.length}
          <details>
            <summary class="muted small">Ask again ({old.length})</summary>
            {#each old as t (t.id)}
              <button class="ask" onclick={() => ask(t)}>{t.ask}</button>
            {/each}
          </details>
        {/if}
        {#if fresh.length === 0}
          <p class="muted small">
            {later > 0
              ? `${person.name.split(' ').at(-1)} has more to tell, once you have seen more of the valley.`
              : `You have heard everything ${person.name.split(' ').at(-1)} has to say, for now.`}
          </p>
        {/if}
      </div>
    {/if}
  </div>
{/if}

<style>
  .who { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .talk button { position: relative; }
  .new { position: absolute; top: 3px; right: 3px; width: 7px; height: 7px; border-radius: 50%; background: var(--good); }
  .lines { max-height: 46vh; overflow-y: auto; display: flex; flex-direction: column; gap: 0.45rem; padding: 0.2rem 0; }
  .lines p { margin: 0; line-height: 1.45; }
  .them { padding-left: 0.6rem; border-left: 2px solid var(--line); }
  .you { color: var(--accent); margin-top: 0.3rem !important; }
  .asks { display: flex; flex-direction: column; gap: 0.35rem; }
  .ask { text-align: left; font-size: 0.9rem; }
  .ask.fresh { border-color: var(--accent); }
  details .ask { display: block; width: 100%; margin-top: 0.35rem; }
  summary { cursor: pointer; }
</style>
