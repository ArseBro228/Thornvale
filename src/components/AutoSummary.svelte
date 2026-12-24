<script lang="ts">
  // v0.13.0: the summary of an Auto-Battle run. v0.40.0: the same window also tells what happened while the player was away.
  import Window from './Window.svelte';
  import { fmtDur, trData } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { ago } from '../lib/ago';
  import { autoS, closeSummary } from '../lib/auto.svelte';
  import AutoReport from './AutoReport.svelte';
  import Fold from './Fold.svelte';

  const s = $derived(autoS.showing);
  const a = $derived(autoS.away);
  const live = $derived(!!s && !s.ended_at);
  const FIRST = 6;
  let all = $state(false);
  const ICON: Record<string, string> = { trade: '🪙', work: '🔨', debt: '🏦', level: '⭐', pvp: '⚔', boss: '👑', quest: '📜', loss: '🌙' };
  const to = (tab: string) => { game.wantTab = tab; closeSummary(); };
</script>

<Window title={a ? 'While you were away' : live ? 'Auto-Battle so far' : 'Auto-Battle summary'} onclose={closeSummary} width={560} z={60}>
    {#if a}
      <p class="small muted">You were gone for {fmtDur(Math.round((new Date(a.back).getTime() - new Date(a.since).getTime()) / 1000))}.</p>
      {#if a.loan}<p class="note" class:bad={a.loan.late}>🏦 {#if a.loan.late}Your loan is overdue: you owe {a.loan.owed.toLocaleString()} gold.{:else}Your loan of {a.loan.owed.toLocaleString()} gold is due soon.{/if}</p>{/if}
      {#each a.sieges as g (g.land + g.starts_at)}<p class="note">🏰 {#if g.mine}Your guild attacks {trData(g.land)}: {new Date(g.starts_at).toLocaleString()}{:else}Your guild's land {trData(g.land)} will be attacked: {new Date(g.starts_at).toLocaleString()}{/if}</p>{/each}
      {#if a.news.length}
        <ul class="news">
          {#each all ? a.news : a.news.slice(0, FIRST) as n (n.id)}<li><span aria-hidden="true">{ICON[n.kind] ?? '•'}</span><span>{n.body}</span><span class="muted small t">{ago(n.created_at)}</span></li>{/each}
        </ul>
        {#if a.news.length > FIRST}<button class="link small" onclick={() => (all = !all)}>{all ? 'Show less' : `Show all ${a.news.length}`}</button>{/if}
      {/if}
      {#if a.guild.length}
        <h3>Your guild</h3>
        <ul class="news">{#each a.guild as n (n.id)}<li><span aria-hidden="true">🛡</span><span>{n.body}</span><span class="muted small t">{ago(n.created_at)}</span></li>{/each}</ul>
      {/if}
      {#if a.letters || a.quests}
        <div class="row">
          {#if a.letters}<button class="small" onclick={() => to('friends')}>✉ New letters: {a.letters}</button>{/if}
          {#if a.quests}<button class="small" onclick={() => to('quests')}>📜 Quests to hand in: {a.quests}</button>{/if}
        </div>
      {/if}
    {/if}
    {#if s && a}
      <Fold id="away-auto" plain start title="⟳ Auto-Battle"><AutoReport {s} /></Fold>
    {:else if s}
      <AutoReport {s} />
    {/if}
  {#snippet foot()}<button class="primary" onclick={closeSummary}>{live ? 'Back to the map' : 'Done'}</button>{/snippet}
</Window>

<style>
  h3 { margin: 0.4rem 0 0; font-size: 0.95rem; }
  .note { margin: 0; padding: 0.4rem 0.55rem; border-radius: 8px; border: 1px solid var(--line); font-size: 0.9rem; }
  .note.bad { border-color: var(--bad); }
  .news { list-style: none; margin: 0; padding: 0; }
  .news li { display: grid; grid-template-columns: 1.3rem minmax(0, 1fr) auto; gap: 0.4rem; padding: 0.3rem 0; border-bottom: 1px solid rgba(255, 255, 255, 0.05); font-size: 0.9rem; overflow-wrap: anywhere; }
  .t { white-space: nowrap; }
</style>
