<script lang="ts">
  // v0.13.0: the summary of an Auto-Battle run. v0.40.0: the same window also tells what happened while the player was away.
  import Window from './Window.svelte';
  import { __t, dateLocale, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { game, serverNow, startAuto } from '../lib/game.svelte';
  import { betterFinds, lostTime } from '../lib/autofinds';
  import { isBetter, wornOf } from '../lib/gearslots';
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
  const lost = $derived(s ? lostTime(s, autoS.gap) : 0);
  const secs = $derived(s ? Math.max(0, Math.round(((s.ended_at ? new Date(s.ended_at).getTime() : serverNow()) - new Date(s.started_at).getTime() - lost) / 1000)) : 0);
  /** What beats the gear that is worn now: it stands first in the report and gives the window its gold button. */
  const best = $derived.by(() => { const bag = game.me?.inventory ?? [], worn = wornOf(bag); return s ? betterFinds(s.items, bag, (p) => isBetter(worn, p)) : []; });
  const bag = () => { game.heroView = 'gear'; to('hero'); };
  /** The same run again: only where the hero still stands before that monster, with nothing else in hand. */
  const again = $derived(!!s?.ended_at && !s.group_run && !game.me?.battle && !game.me?.character.action && !game.me?.character.auto_monster
    && game.monsters.find((m) => m.id === s.monster_id)?.zone_id === game.me?.character.location);
  const fightOn = () => { const id = s!.monster_id; closeSummary(); void startAuto(id); };
</script>

{#snippet limit()}{#if lost}<p class="small muted">Only the last 12 hours of your time away count.</p>{/if}{/snippet}

<Window title={a ? 'While you were away' : live ? __t('Auto-Battle so far: {0}', [fmtDur(secs)]) : __t('Auto-Battle: {0}', [fmtDur(secs)])} onclose={closeSummary} width={560} z={60}>
    {#if a}
      <p class="small muted">You were gone for {fmtDur(Math.round((new Date(a.back).getTime() - new Date(a.since).getTime()) / 1000))}.</p>
      {#if a.loan}<p class="note" class:bad={a.loan.late}>🏦 {#if a.loan.late}Your loan is overdue: you owe {a.loan.owed.toLocaleString()} gold.{:else}Your loan of {a.loan.owed.toLocaleString()} gold is due soon.{/if}</p>{/if}
      {#each a.sieges as g (g.land + g.starts_at)}<p class="note">🏰 {#if g.mine}Your guild attacks {trData(g.land)}: {new Date(g.starts_at).toLocaleString(dateLocale())}{:else}Your guild's land {trData(g.land)} will be attacked: {new Date(g.starts_at).toLocaleString(dateLocale())}{/if}</p>{/each}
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
      <Fold id="away-auto" plain start title={__t('Auto-Battle: {0}', [fmtDur(secs)])}>{@render limit()}<AutoReport {s} {best} /></Fold>
    {:else if s}
      {@render limit()}<AutoReport {s} {best} />
    {/if}
  {#snippet foot()}
    {#if best.length}<button class="primary" onclick={bag}>Open the bag</button>{/if}
    {#if again}<button class:primary={!best.length && !a} disabled={game.busy} onclick={fightOn}>Fight on</button>{/if}
    <span class="gap"></span>
    <button class:primary={!best.length && (!again || !!a)} onclick={closeSummary}>{live ? 'Back to the map' : 'Done'}</button>
  {/snippet}
</Window>

<style>
  h3 { margin: 0.4rem 0 0; font-size: 0.95rem; }
  .note { margin: 0; padding: 0.4rem 0.55rem; border-radius: 8px; border: 1px solid var(--line); font-size: 0.9rem; }
  .note.bad { border-color: var(--bad); }
  .news { list-style: none; margin: 0; padding: 0; }
  .news li { display: grid; grid-template-columns: 1.3rem minmax(0, 1fr) auto; gap: 0.4rem; padding: 0.3rem 0; border-bottom: 1px solid rgba(255, 255, 255, 0.05); font-size: 0.9rem; overflow-wrap: anywhere; }
  .t { white-space: nowrap; }
  .gap { flex: 1; }
</style>
