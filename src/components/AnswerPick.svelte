<script lang="ts">
  // v0.34.6: the answer slot on the Skills page: three answers of your class, one of them ready.
  import Info from './Info.svelte';
  import { game, setAnswer } from '../lib/game.svelte';
  import { answerWhen, answerRest, TRIGGER_ICON } from '../lib/answers';
  import { DMG_INFO } from '../lib/types';
  const c = $derived(game.me!.character);
  const list = $derived(game.answers.filter((a) => a.class === c.class));
  const ready = $derived(game.me!.answer ?? null);
  const fighting = $derived(c.action === 'fight');
</script>

{#if list.length}
  <div class="panel ans">
    <h3>Answer<Info label="How answers work">An answer fires <strong>by itself on the enemy's turn</strong> when its moment comes, then rests for a few turns. It costs no mana and no turn. You keep one ready, and the first is yours from level 12. Many leave a state on the foe, so your next skill can cash it in as a combo. If you Defend by hand against an announced blow, the answer is saved for later. Some answers also help a party member. Changing it is free outside a fight. In the ring answers are weaker, and nobody sees which one you have ready.</Info></h3>
    <div class="cards" role="radiogroup" aria-label="Your answer">
      {#each list as a (a.id)}
        {@const on = ready === a.id}
        {@const locked = c.level < a.min_level}
        <button class="card" class:on class:locked role="radio" aria-checked={on} style="--c:{DMG_INFO[a.dtype].color}"
          disabled={locked || game.busy || fighting} title={fighting && !on && !locked ? 'Finish your fight first' : undefined} onclick={() => { if (!on) void setAnswer(a.id); }}>
          <span class="top"><strong>{TRIGGER_ICON[a.trig[0]] ?? '⚡'} {a.name}</strong><span class="small {on ? 'good' : 'muted'}">{locked ? `🔒 level ${a.min_level}` : on ? 'ready' : 'tap to ready'}</span></span>
          <span class="small when">{answerWhen(a)}</span>
          <span class="small">{a.what}</span>
          <span class="small muted">{answerRest(a)}{a.ally ? ' · 👥 also for your party' : ''}</span>
        </button>
      {/each}
    </div>
  </div>
{/if}

<style>
  .ans h3 { margin: 0 0 0.45rem; }
  .cards { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.5rem; }
  .card { display: flex; flex-direction: column; gap: 0.2rem; align-items: stretch; text-align: left; min-width: 0; overflow-wrap: anywhere; padding: 0.5rem 0.6rem; border-radius: 10px;
    border: 1px solid var(--line); border-left: 4px solid var(--c); background: var(--panel-2); color: var(--text); font-weight: 400; line-height: 1.35; }
  .card.on { outline: 2px solid var(--accent); outline-offset: 1px; }
  .card.locked { border-style: dashed; background: none; }
  .card.locked strong, .card.locked .when { color: var(--muted); }
  .top { display: flex; justify-content: space-between; gap: 0.5rem; align-items: baseline; flex-wrap: wrap; }
  .when { color: var(--accent); }
  @media (max-width: 860px) { .cards { grid-template-columns: minmax(0, 1fr); } }
</style>
