<script lang="ts">
  // v0.15.9: what one Master teaches. Class trainers and profession Masters share this panel.
  import { __t } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';
  import { act, game } from '../lib/game.svelte';
  import { PROF_LABEL, profLevel, trainingCost, trainingText, type Training } from '../lib/types';

  let { master, kind }: { master: string; kind: 'class' | 'prof' } = $props();
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const list = $derived(game.trainings.filter((t) => t.kind === kind && t.master === master));
  const groups = $derived(kind === 'prof' ? [{ id: 'prof', title: '', items: list }] : [
    { id: 'class', title: 'Class drills', items: list.filter((t) => !t.role && !t.mastery) },
    { id: 'subclass', title: 'Subclass', items: list.filter((t) => !!t.role) },
    { id: 'mastery', title: 'Mastery studies', items: list.filter((t) => !!t.mastery) },
  ].filter((g) => g.items.length));
  const rank = (t: Training) => me.trainings?.[t.id] ?? 0;
  const have = $derived(kind === 'class' ? c.level : profLevel(me.profs?.[master]));
  const need = (t: Training) => t.req_level + t.req_step * rank(t);
  const roleName = (id: string) => game.roles.find((r) => r.id === id)?.name ?? id;
  const blocked = (t: Training): string | null =>
    rank(t) >= t.max_rank ? null
    : kind === 'class' && c.class !== master ? 'not your class'
    : t.role && c.role !== t.role ? `${roleName(t.role)} only`
    : have < need(t) ? (kind === 'class' ? __t('needs level {0}', [need(t)]) : __t('needs {0} {1}', [PROF_LABEL[master] ?? master, need(t)]))
    : c.gold < trainingCost(t.cost, rank(t) + 1) ? 'not enough gold' : null;
  // v0.18.9: masteries are nodes on the subclass branch now; a study boosts the node once you own it.
  const masteryNode = (t: Training) => game.perks.find((p) => p.class === 'branch' && p.mastery === t.mastery && (!p.req_role || p.req_role === c.role))
    ?? game.perks.find((p) => p.class === 'branch' && p.mastery === t.mastery);
  const ownsMastery = (t: Training) => game.perks.some((p) => p.class === 'branch' && p.mastery === t.mastery && (me.perks[p.id] ?? 0) > 0);
  const spent = $derived(list.reduce((a, t) => a + rank(t), 0));
  const total = $derived(list.filter((t) => !t.role || t.role === c.role).reduce((a, t) => a + t.max_rank, 0));
</script>

{#if !game.trainings.length}
  <p class="small muted">Training opens with the next server update.</p>
{:else}
  <div class="tr stack">
    <div class="spread small"><h3>Training<Info>{#if kind === 'class'}Each rank is paid in gold and needs a hero level. What you learn here works while you are of this class{list.some((t) => t.role) ? ' (and of the subclass a lesson names)' : ''}; it waits for you if you switch away.
      {:else}Each rank is paid in gold and needs a level of {PROF_LABEL[master] ?? master} (you have <strong>{have}</strong>). The bonus is permanent.{/if}</Info></h3><span class="muted">{spent} of {total} ranks</span></div>
    {#each groups as g (g.id)}
      {#if g.title}<div class="gh small">{g.title}{#if g.id === 'mastery'}<Info>Masteries are no longer worn in slots: each one is a node on your subclass branch (Skills tab, Skill tree, the branch tab). Learn the node there and it works all the time; each study rank here makes it stronger.</Info>{/if}</div>{/if}
      <div class="many">
      {#each g.items as t (t.id)}
        {@const r = rank(t)}
        {@const why = blocked(t)}
        <div class="row t" class:done={r >= t.max_rank} class:off={!!t.role && c.role !== t.role}>
          <div class="grow">
            <div><strong>{t.name}</strong> <span class="pips" aria-label="Rank {r} of {t.max_rank}">{#each Array(t.max_rank) as _, i (i)}<i class:on={i < r}></i>{/each}</span></div>
            <div class="small muted">{t.blurb}</div>
            {#if t.mastery}
              {@const mn = masteryNode(t)}
              <div class="small" class:good={ownsMastery(t)} class:muted={!ownsMastery(t)}>
                {ownsMastery(t) ? `You have ${mn?.name ?? 'this mastery'} on your branch: the study counts.` : `Learn ${mn?.name ?? 'this mastery'} on your subclass branch${mn && mn.req_level > 1 ? ` (level ${mn.req_level})` : ''} for the study to count.`}
              </div>
            {/if}
            <div class="small">
              {#if r > 0}<span class="good">Now: {trainingText(t, r)}</span>{/if}
              {#if r < t.max_rank}{#if r > 0} ·{' '}{/if}<span>Next: {trainingText(t, r + 1)}</span>{/if}
            </div>
          </div>
          <div class="buy">
            {#if r >= t.max_rank}
              <span class="small good">Mastered</span>
            {:else}
              <button disabled={game.busy || !!why} aria-describedby="tr-{t.id}" onclick={() => void act('train', { p_id: t.id })}>
                Train · {trainingCost(t.cost, r + 1).toLocaleString()}g
              </button>
              <span class="small" id="tr-{t.id}" class:bad={!!why} class:muted={!why}>{why ?? (kind === 'class' ? `level ${need(t)}` : `${PROF_LABEL[master] ?? master} ${need(t)}`)}</span>
            {/if}
          </div>
        </div>
      {/each}
      </div>
    {/each}
  </div>
{/if}

<style>
  .gh { text-transform: uppercase; letter-spacing: 0.06em; color: var(--muted); margin-top: 0.4rem; }
  .tr { container-type: inline-size; }
  /* Two columns where the panel is wide (v0.42.1): a trainer teaches a dozen things. */
  .many { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0 var(--s-4); }
  @container (min-width: 700px) { .many { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  .t { align-items: center; gap: 0.6rem; padding: 0.45rem 0; margin: 0; border-top: 1px solid var(--line); flex-wrap: nowrap; }
  .t.off { border-top-style: dashed; }
  .t.off strong { color: var(--muted); }
  .bad { color: var(--bad-text); }
  .grow { flex: 1; min-width: 0; }
  .buy { display: flex; flex-direction: column; align-items: flex-end; gap: 0.15rem; min-width: 7.5rem; }
  .pips { display: inline-flex; gap: 3px; margin-left: 0.3rem; vertical-align: middle; }
  .pips i { width: 9px; height: 9px; border-radius: 50%; border: 1px solid var(--muted); display: inline-block; }
  .pips i.on { background: var(--accent, #c9a14a); border-color: var(--accent, #c9a14a); }
  @media (max-width: 720px) { .t { flex-wrap: nowrap; align-items: flex-start; } .buy { min-width: 0; flex: none; } }
</style>
