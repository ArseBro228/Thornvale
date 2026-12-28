<script lang="ts">
  import ArtIcon from './ArtIcon.svelte';
  import LoadLine from './LoadLine.svelte';
  // v0.25.2: the Royal Court (in Ashcross the Free Council): tasks for the crown, Royal Reputation, charter relics.
  import Info from './Info.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur, trData, U } from '../lib/i18n/index.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { claimTask, court, COURT_FREE_FROM, dropTask, loadCourt, PERIOD_LABEL, takeTask, type CourtPeriod, type CourtTask } from '../lib/court.svelte';

  let { hall = false }: { /** the page of the building itself, not the one in the quest log */ hall?: boolean } = $props();
  let list = $state<HTMLElement>();
  $effect(() => { if (hall && court.look && list) { court.look = false; list.scrollIntoView({ block: 'start', behavior: 'smooth' }); } });

  // Progress made elsewhere shows when you come back: reload when the hero's state changes.
  $effect(() => {
    void game.me?.character.city_spot;
    void loadCourt();
  });

  const s = $derived(court.state);
  const side = $derived(s?.side ? sideOf(s.side) : null);
  const relicName = (id: string) => trData(game.resources[id]?.name ?? id);
  const left = (iso: string) => {
    const sec = Math.max(60, Math.round((new Date(iso).getTime() - serverNow()) / 60000) * 60);
    return sec >= 86400 ? `${U(Math.floor(sec / 86400), 'd')} ${U(Math.floor((sec % 86400) / 3600), 'h')}` : fmtDur(sec);
  };
  const pct = (x: number) => `${Math.round(x * 100)}%`;
  function rewardText(t: CourtTask): string {
    const r = t.reward;
    const bits = [__t('{0} gold', [r.gold.toLocaleString()]), __t('{0} XP', [r.xp.toLocaleString()]), __t('{0} reputation', [r.rep])];
    for (const [id, n] of Object.entries(r.relics ?? {})) bits.push(`${n} × ${relicName(id)}`);
    if (r.codex) bits.push(__t('{0} chance of {1}', [pct(r.codex), relicName('charter_3')]));
    bits.push(r.item >= 1 ? __t('an item for your level') : __t('{0} chance of an item', [pct(r.item)]));
    return bits.join(' · ');
  }
  const groups = $derived(
    (['daily', 'hard', 'weekly'] as CourtPeriod[]).map((p) => ({ p, list: s?.tasks.filter((t) => t.period === p) ?? [] })),
  );
  const relics = $derived(['charter_1', 'charter_2', 'charter_3'].map((id) => ({ id, n: s?.relics[id] ?? 0 })));
</script>

<div class="court stack">
  {#if !s}
    <LoadLine of="court_state" again={loadCourt} />
  {:else if !s.side}
    <p class="muted">The Herald serves the heroes sworn to a side. Choose your side first.</p>
  {:else}
    <div class="head">
      <div class="rep">
        <ArtIcon art={`crest-${s.side}`} size={48} round><span class="crown" aria-hidden="true">👑</span></ArtIcon>
        <span><strong>{s.rep.toLocaleString()}</strong> Royal Reputation<Info>The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here, or over the sea in any Envoys' hall. Kills count against monsters no more than 5 levels below you, in your kingdom's lands and from level {COURT_FREE_FROM} on in lands without a crown too. Royal Reputation is earned with the side you serve, and a Specialist Charter asks for it.</Info></span>
        <span class="muted small">with {side?.crest ?? ''} {trData(side?.name ?? s.side)}</span>
      </div>
      <div class="relics small">
        {#each relics as r (r.id)}<span class="relic" class:none={!r.n}>📜 {relicName(r.id)} <strong>{r.n}</strong></span>{/each}
      </div>
    </div>
    {#if !s.here}
      <p class="note small">{s.city_name ? `Your Court is in ${s.city_name}, and over the sea every Envoys' hall serves you as well. You can see your tasks from anywhere, but take and hand them in there.` : "Your crown has no Court of its own, but every Envoys' hall over the sea serves you."}</p>
    {/if}
    <div class="stack list" bind:this={list}>
    {#each groups as g (g.p)}
      <section class="group">
        <div class="spread">
          <h3>{__t(PERIOD_LABEL[g.p])}</h3>
          <span class="muted small">new in {left(g.p === 'weekly' ? s.week_ends : s.day_ends)}</span>
        </div>
        {#if !g.list.length}<p class="muted small">Nothing for your level yet.</p>{/if}
        {#each g.list as t (t.id)}
          {@const cut = t.intro.indexOf('. ') + 1}
          <div class="task" class:hard={t.period !== 'daily'} class:done={t.status === 'claimed'}>
            <div class="spread">
              <strong>{t.title}</strong>
              {#if t.status === 'claimed'}<span class="good small">Done ✓</span>
              {:else if t.status}<span class="small {t.status === 'ready' ? 'good' : 'muted'}">{t.progress}/{t.need}</span>{/if}
            </div>
            <p class="small intro"><em class="muted">{t.intro.slice(0, cut)}</em>{t.intro.slice(cut)}</p>
            {#if t.status === 'active' || t.status === 'ready'}
              <div class="bar" aria-hidden="true"><span style:width="{Math.min(100, (t.progress / t.need) * 100)}%"></span></div>
            {/if}
            <p class="small muted reward">{rewardText(t)}</p>
            {#if s.here && t.status !== 'claimed'}
              <div class="row">
                {#if !t.status}
                  <button class="small" disabled={game.busy} onclick={() => takeTask(t.id)}>Take the task</button>
                {:else if t.status === 'ready'}
                  <button class="small primary" disabled={game.busy} onclick={() => claimTask(t.id)}>Hand in</button>
                {:else}
                  <button class="small" disabled={game.busy} onclick={() => dropTask(t.id)}>Give up</button>
                {/if}
              </div>
            {/if}
          </div>
        {/each}
      </section>
    {/each}
    </div>
  {/if}
</div>

<style>
  .court, .list { gap: 0.6rem; }
  .list { scroll-margin-top: 0.5rem; }
  .head { display: flex; flex-wrap: wrap; gap: 0.5rem 1rem; align-items: center; justify-content: space-between; padding: 0.55rem 0.7rem; border-radius: 10px; background: rgba(240, 201, 106, 0.08); border: 1px solid rgba(240, 201, 106, 0.3); }
  .rep { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; }
  .crown { font-size: 1.3rem; }
  .relics { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .relic { padding: 0.1rem 0.45rem; border-radius: 6px; background: rgba(255, 255, 255, 0.05); }
  .relic.none { opacity: 0.55; }
  .note { padding: 0.45rem 0.55rem; border-radius: 8px; background: rgba(255, 255, 255, 0.05); margin: 0; }
  .group { display: grid; gap: 0.4rem; }
  h3 { margin: 0.3rem 0 0; }
  .task { display: grid; gap: 0.3rem; padding: 0.55rem 0.65rem; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); min-width: 0; }
  .task.hard { border-color: rgba(240, 201, 106, 0.35); }
  .task.done { opacity: 0.6; }
  .intro, .reward { margin: 0; overflow-wrap: anywhere; }
  .bar { height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.08); overflow: hidden; }
  .bar span { display: block; height: 100%; background: #f0c96a; }
  .row { display: flex; gap: 0.4rem; flex-wrap: wrap; }
</style>
