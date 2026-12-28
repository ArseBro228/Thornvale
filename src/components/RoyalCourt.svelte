<script lang="ts">
  import ArtIcon from './ArtIcon.svelte';
  import LoadLine from './LoadLine.svelte';
  // v0.25.2: the Royal Court (in Ashcross the Free Council): tasks for the crown, Royal Reputation, charter relics.
  // v0.43.0: every task says for this hero what counts for it; cards stand side by side where there is room; one gold button.
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { num } from '../lib/num';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur, trData, U } from '../lib/i18n/index.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { claimTask, countsFor, court, COURT_FREE_FROM, dropTask, loadCourt, PERIOD_LABEL, splitIntro, takeTask, type CourtPeriod, type CourtTask } from '../lib/court.svelte';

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
    const bits = [__t('{0} gold', [num(r.gold)]), __t('{0} XP', [num(r.xp)]), __t('{0} reputation', [r.rep])];
    for (const [id, n] of Object.entries(r.relics ?? {})) bits.push(`${n} × ${relicName(id)}`);
    if (r.codex) bits.push(__t('{0} chance of {1}', [pct(r.codex), relicName('charter_3')]));
    bits.push(r.item >= 1 ? __t('an item for your level') : __t('{0} chance of an item', [pct(r.item)]));
    return bits.join(' · ');
  }
  /** Ready ones first, what is done last. */
  const RANK = { ready: 0, active: 1, open: 2, claimed: 3 };
  const groups = $derived(
    (['daily', 'hard', 'weekly'] as CourtPeriod[]).map((p) => ({ p, list: (s?.tasks.filter((t) => t.period === p) ?? []).sort((a, b) => RANK[a.status ?? 'open'] - RANK[b.status ?? 'open']) })),
  );
  /** What this task counts for this hero, in numbers: the levels that count today and the lands. */
  const counts = (t: CourtTask) => {
    const r = countsFor(t.act, game.me?.character.level ?? 1);
    if (!r) return null;
    if (!r.lands) return __t('Counts for you: from level {0} on.', [r.from]);
    const land = trData(side?.name ?? s?.side ?? '');
    return r.free ? __t('Counts for you: monsters from level {0} on, in the lands of {1} and in lands without a crown.', [r.from, land])
      : __t('Counts for you: monsters from level {0} on, in the lands of {1}.', [r.from, land]);
  };
  /** The first one that is ready has the gold button. */
  const first = $derived(s?.here ? groups.flatMap((g) => g.list).find((t) => t.status === 'ready')?.id : undefined);
  async function giveUp(t: CourtTask) {
    if (t.progress > 0 && !await confirm(__t('Give up "{0}"? What you did for it is lost.', [t.title]), { yes: __t('Give up'), danger: true })) return;
    void dropTask(t.id);
  }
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
        <span><strong>{num(s.rep)}</strong> Royal Reputation<Info>The Herald keeps the ledger of who has served the realm. Take a task here, do it anywhere, and hand it in here, or over the sea in any Envoys' hall. Kills count against monsters no more than 5 levels below you, in your kingdom's lands and from level {COURT_FREE_FROM} on in lands without a crown too. Royal Reputation is earned with the side you serve, and a Specialist Charter asks for it.</Info></span>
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
        <div class="tasks">
        {#each g.list as t (t.id)}
          {@const [tale, goal] = splitIntro(t.intro)}
          {@const rule = t.status === 'claimed' ? null : counts(t)}
          <div class="task" class:hard={t.period !== 'daily'} class:ready={t.status === 'ready'} class:done={t.status === 'claimed'}>
            <div class="spread">
              <strong class="nm">{t.title}</strong>
              {#if t.status === 'claimed'}<span class="good small">Done ✓</span>
              {:else if t.status}<span class="small n {t.status === 'ready' ? 'good' : 'muted'}">{t.progress}/{t.need}</span>{/if}
            </div>
            <!-- The goal and its rule are read whole; only the tale before it is quiet. -->
            <p class="goal">{goal}</p>
            {#if rule}<p class="small rule">{rule}</p>{/if}
            {#if t.status === 'active' || t.status === 'ready'}
              <div class="bar" aria-hidden="true"><span style:width="{Math.min(100, (t.progress / t.need) * 100)}%"></span></div>
            {/if}
            <p class="small muted reward">{rewardText(t)}</p>
            {#if tale && t.status !== 'claimed'}<p class="small muted tale"><em>{tale}</em></p>{/if}
            {#if s.here && t.status !== 'claimed'}
              <div class="acts">
                {#if !t.status}
                  <button disabled={game.busy} onclick={() => takeTask(t.id)}>Take the task</button>
                {:else if t.status === 'ready'}
                  <button class:primary={t.id === first} disabled={game.busy} onclick={() => claimTask(t.id)}>Hand in</button>
                {:else}
                  <button class="link small" disabled={game.busy} onclick={() => void giveUp(t)}>Give up</button>
                {/if}
              </div>
            {/if}
          </div>
        {/each}
        </div>
      </section>
    {/each}
    </div>
  {/if}
</div>

<style>
  .court { container-type: inline-size; min-width: 0; }
  .court, .list { gap: var(--s-3); }
  .list { scroll-margin-top: var(--s-2); }
  .head { display: flex; flex-wrap: wrap; gap: var(--s-2) var(--s-4); align-items: center; justify-content: space-between; padding: var(--s-2) var(--s-3); border-radius: var(--r-3); background: rgba(240, 201, 106, 0.08); border: 1px solid rgba(240, 201, 106, 0.3); }
  .rep { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-2); }
  .crown { font-size: var(--fs-6); }
  .relics { display: flex; flex-wrap: wrap; gap: var(--s-1); }
  .relic { padding: 0.1rem var(--s-2); border-radius: var(--r-1); background: rgba(255, 255, 255, 0.05); }
  .relic.none { color: var(--muted); background: none; }
  .note { padding: var(--s-2); border-radius: var(--r-2); background: rgba(255, 255, 255, 0.05); margin: 0; }
  .group { display: grid; gap: var(--s-2); }
  h3 { margin: var(--s-1) 0 0; }
  .tasks { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-2); }
  .task { display: flex; flex-direction: column; gap: var(--s-1); padding: var(--s-2) var(--s-3); border-radius: var(--r-2); border: 1px solid var(--line); background: var(--panel-2); min-width: 0; overflow-wrap: anywhere; }
  .task:only-child { grid-column: 1 / -1; }
  .task.hard { border-color: rgba(240, 201, 106, 0.35); }
  .task.ready { border-color: var(--good); }
  .task.done { border-style: dashed; background: none; }
  .done .nm, .done .goal { color: var(--muted); }
  .task p { margin: 0; }
  .goal { line-height: 1.35; }
  .rule { color: var(--accent); }
  .n { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .bar { height: 6px; border-radius: 999px; background: rgba(255, 255, 255, 0.08); overflow: hidden; }
  .bar span { display: block; height: 100%; background: var(--accent); }
  .ready .bar span { background: var(--good); }
  /* The buttons of cards side by side stand at one height. */
  .acts { display: flex; justify-content: flex-end; margin-top: auto; padding-top: var(--s-1); }
  .acts button { min-height: var(--h-2); }
  @container (min-width: 600px) { .tasks { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @media (max-width: 860px) { .acts button { min-height: var(--h-3); } }
</style>
