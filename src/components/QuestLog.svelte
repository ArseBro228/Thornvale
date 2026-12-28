<script lang="ts">
  // The quest log. v0.42.2: a list and one quest. What can be handed in stands first, then the story, then whatever lies nearest; the court, the orders
  // of the towns and the path of the isle are rows of the same list. On a PC the chosen one is read beside the list, on a phone it opens over it.
  import { onMount, untrack } from 'svelte';
  import Embers from './Embers.svelte';
  import Info from './Info.svelte';
  import IslePath from './IslePath.svelte';
  import LoadLine from './LoadLine.svelte';
  import NextStep from './NextStep.svelte';
  import OrderCard from './OrderCard.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import QuestActs from './QuestActs.svelte';
  import QuestView from './QuestView.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import { city, loadCity, myQuests, questAt, questGiver, questGoal, TRAINERS, type Quest } from '../lib/city.svelte';
  import { court, loadCourt } from '../lib/court.svelte';
  import { game } from '../lib/game.svelte';
  import { SHOP_KINDS } from '../lib/homes.svelte';
  import { __t, fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import { lazy } from '../lib/lazy';
  import { atTarget, courtTarget, giverTarget, goTo, nearestBoard, nextStep, secondsTo, stepFor, storyStep, type Target } from '../lib/nextstep.svelte';
  import { inStory, questOrder, stepRow } from '../lib/questrows';
  import { screen } from '../lib/screen.svelte';
  import { loadSides, sides } from '../lib/sides.svelte';
  import { STORY } from '../lib/storyline';
  import { loadTownOrders, orderName, townOrders, type TownOrder } from '../lib/townorders.svelte';

  const RoyalCourt = lazy('RoyalCourt');

  onMount(() => {
    void loadCity();
    void loadSides();
    void loadTownOrders();
    if (game.me?.character.side) void loadCourt();
  });

  const c = $derived(game.me!.character);
  const cs = $derived(city.state);
  const quests = $derived(cs ? myQuests() : []);
  const max = $derived(cs?.quest_max_active ?? 6);
  const ready = $derived(quests.filter((q) => q.status === 'ready').length);
  const capitalName = $derived(trData(sides.list.find((s) => s.id === c.side)?.capital) || __t('your capital'));
  const wayBlocked = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  /** The next part of the story, while it waits at its giver. */
  const tale = $derived.by(() => { const s = storyStep(); return s?.target && s.key.startsWith('new:') ? s : null; });
  const offer = $derived(tale ? cs?.quests.find((q) => q.id === tale.key.slice(4) && !q.status) : undefined);

  interface Row { key: string; title: string; sub: string; right: string; ready?: boolean; story?: boolean; pct?: number; q?: Quest; o?: TownOrder; page?: 'court' | 'path' }
  const way = (t: Target | undefined) => { if (!t) return ''; if (atTarget(t)) return __t('you are here'); const s = secondsTo(t); return s ? fmtDur(s >= 60 ? Math.round(s / 60) * 60 : s) : ''; };
  const line = (...bits: (string | undefined)[]) => bits.filter(Boolean).join(' · ');
  const goesOn = (q: Quest): Target | undefined => (q.status === 'ready' ? (q.afar ? undefined : giverTarget(q)) : q === offer ? tale?.target : stepFor(q)?.target);

  function questRow(q: Quest): Row {
    const done = q.status === 'ready', t = goesOn(q);
    return {
      key: `q:${q.id}`, q, ready: done, story: inStory(q.id, STORY), title: `${q.npc in TRAINERS ? __t('Initiation: ') : ''}${q.title}`, pct: q.status === 'active' ? q.progress / q.need : 0,
      sub: done ? (q.afar ? __t('Hand it in from where you stand') : line(q.npc === 'board' ? __t('Hand it in at any Bounty board') : __t('Hand it in to: {0}', [questGiver(q.npc)]), way(t)))
        : !q.status ? line(__t('From: {0}', [questGiver(q.npc)]), way(t)) : line(questGoal(q) + questAt(q), way(t)),
      right: done ? __t('Ready') : !q.status ? __t('New quest') : `${q.progress}/${q.need}`,
    };
  }
  // The ways are worked out again when the hero stands somewhere else or a quest has moved, not with every answer of the server.
  const key = $derived([c.location, c.city_spot, c.action, c.level, c.side, city.spots.length, game.roads.length, game.monsters.length, offer?.id, quests.map((q) => `${q.id}${q.status}${q.progress}`).join()].join('|'));
  const mine = $derived.by(() => { void key; return untrack(() => questOrder(offer ? [...quests, offer] : quests, (q) => {
    const t = goesOn(q);
    return { ready: q.status === 'ready', story: inStory(q.id, STORY), secs: !t || atTarget(t) ? 0 : secondsTo(t), level: q.min_level };
  }).map(questRow)); });

  // v0.25.2: tasks of the court that are taken; v0.40.0: all of today's can be read anywhere.
  const tasks = $derived((court.state?.tasks ?? []).filter((t) => t.status === 'active' || t.status === 'ready'));
  const untaken = $derived((court.state?.tasks ?? []).filter((t) => !t.status).length);
  const courtAt = $derived(court.state?.side ? courtTarget() : undefined);
  const taskRows = $derived(tasks.map((t): Row => ({ key: `c:${t.id}`, page: 'court', title: t.title, sub: t.status === 'ready' ? line(__t('Hand it in at the court'), way(courtAt)) : t.intro, ready: t.status === 'ready', pct: t.progress / t.need, right: t.status === 'ready' ? __t('Ready') : `${t.progress}/${t.need}` })));

  // v0.37.1: what the craftsmen of the towns still wait for: the ones in the bag first, then this city, then the one that ends first.
  const orders = $derived([...(townOrders.state?.orders ?? [])].filter((o) => !o.done).sort((a, b) =>
    +(b.have >= b.qty) - +(a.have >= a.qty) || +(b.city === c.location) - +(a.city === c.location) || a.until.localeCompare(b.until) || a.id - b.id));
  let allOrders = $state(false);
  const shopOf = (o: TownOrder) => `${SHOP_KINDS[o.station].name} · ${trData(game.zones.find((z) => z.id === o.city)?.name ?? o.city)}`;
  const orderAt = (o: TownOrder): Target => ({ zone: o.city, spot: o.spot ?? undefined });
  const orderRows = $derived(orders.map((o): Row => ({ key: `o:${o.id}`, o, title: `${o.qty} × ${orderName(o)}`, sub: line(shopOf(o), way(orderAt(o))), ready: o.have >= o.qty, pct: Math.min(1, o.have / o.qty), right: o.have >= o.qty ? __t('Ready') : `${o.have}/${o.qty}` })));

  const steps = Object.keys(STORY).length;
  const walked = $derived((cs?.story_done ?? []).filter((id) => id in STORY).length);

  const path = $derived<Row[]>(cs && !c.side ? [{ key: 'path', page: 'path', title: __t("The beginner's path"), sub: __t('What there is to try before you sail'), right: `${walked}/${steps}`, pct: walked / steps }] : []);

  interface Sect { id: string; title: string; rows: Row[]; n?: string }
  const sects = $derived.by((): Sect[] => {
    const done = [...mine, ...taskRows, ...orderRows].filter((r) => r.ready), going = mine.filter((r) => !r.ready), open = orderRows.filter((r) => !r.ready);
    const court_ = taskRows.filter((r) => !r.ready);
    if (court.state?.side && court.state.tasks.length) court_.push({ key: 'court', page: 'court', title: __t('All tasks of the court'), sub: courtAt ? line(trData(game.zones.find((z) => z.id === courtAt.zone)?.name ?? ''), way(courtAt)) : '', right: untaken ? __t('{0} to take', [untaken]) : '' });
    return [
      { id: 'ready', title: __t('Ready to hand in'), rows: done, n: String(done.length) },
      { id: 'going', title: __t('In progress'), rows: going, n: String(going.filter((r) => r.q?.status).length || '') },
      { id: 'court', title: court.state?.side === 'ashcross' ? __t('Free Council') : __t('Royal Court'), rows: court_ },
      { id: 'orders', title: __t('Orders of the towns'), rows: allOrders ? open : open.slice(0, 4), n: String(open.length) },
      { id: 'isle', title: __t('Hearthmoor Isle'), rows: path },
    ].filter((s) => s.rows.length);
  });
  const rows = $derived(sects.flatMap((s) => s.rows));

  // Beside the list, or over it: the box decides, not the window.
  let w = $state(screen.phone ? 360 : 900);
  const two = $derived(w >= 640);
  let sel = $state('');
  const shown = $derived(rows.find((r) => r.key === sel) ?? (two ? rows[0] : undefined));
  let mainBtn = $state<HTMLButtonElement>();
  /** One gold button on the screen: a full hearth chest goes first. */
  const gold = $derived(!game.me?.embers?.waits);
  function keys(e: KeyboardEvent, r: Row) {
    const all = [...((e.currentTarget as HTMLElement).closest('.list')?.querySelectorAll<HTMLButtonElement>('button.qr') ?? [])];
    const to = stepRow(e.key, all.indexOf(e.currentTarget as HTMLButtonElement), all.length);
    if (to !== null) { e.preventDefault(); all[to].focus(); if (two) sel = all[to].dataset.key ?? ''; }
    else if (e.key === 'Enter' && two && shown?.key === r.key && mainBtn && !mainBtn.disabled) { e.preventDefault(); mainBtn.click(); }
  }
  // Nothing in the log: the card "Next step" stands here and says how it goes on; without one the way leads to a bounty board.
  const step = $derived(cs && !mine.length ? nextStep() : null);
  const boardAt = $derived(c.side && !mine.length ? nearestBoard() : undefined);
</script>

<div class="stack">
  <ScreenHead title="Quest log" art="scene-quest-log">
    {#snippet info()}<Info>You can carry up to {max} quests at once, class initiations included. Finished quests keep their slot until you hand them in. {#if c.side}The steward of {capitalName} has the story of your banner, and every city and village has a Bounty board{:else}Quest givers live in Hearthmoor{/if}; monsters that count toward a quest are marked with <span class="qmark">📜</span> on the Adventure tab.</Info>{/snippet}
    {#snippet right()}<strong class:bad={quests.length >= max}>{quests.length}/{max}</strong>{/snippet}
    {#snippet sub()}{line(ready ? plural(ready, 'quest ready to hand in', 'quests ready to hand in') : '', quests.length > ready || !ready ? plural(quests.length - ready, 'quest in progress', 'quests in progress') : '')}{#if quests.length >= max}<div class="bad">Your log is full. Hand in or abandon a quest to take a new one.</div>{/if}{/snippet}
  </ScreenHead>
  {#if game.me?.embers}<Embers />{/if}

  {#if !cs}
    <div class="panel"><LoadLine of="get_city_state" again={loadCity}>Reading your notes…</LoadLine></div>
  {:else if !mine.length}
    {#if step}<NextStep strip tab="quests" />{/if}
    <div class="panel stack">
      <h3>Nothing to do yet</h3>
      {#if c.side}
        <p>You have no quests. The steward in {capitalName} has the story of your banner, and the Bounty board of any city or village pays for wins in the lands around it.</p>
      {:else}
        <p>You have no quests. The people of Hearthmoor always need something done: Captain Brannoc at the Watch house, Old Mag in her Herb Garden, Sister Wren on the chapel steps, and the bounty board by the gate.</p>
      {/if}
      <div class="row">
        {#if boardAt && !atTarget(boardAt)}<button class:primary={!step && gold} disabled={wayBlocked} onclick={() => goTo(boardAt)}>📌 To the Bounty board{secondsTo(boardAt) ? ` · ${fmtDur(secondsTo(boardAt) ?? 0)}` : ''}</button>
        {:else}<button class:primary={!step && gold} onclick={() => (game.wantTab = 'city')}>{boardAt ? '📌 To the Bounty board' : 'Go to the city'}</button>{/if}
      </div>
    </div>
  {/if}

  <div class="qw" class:two bind:clientWidth={w}>
    <div class="list">
      {#each sects as s (s.id)}
        <section aria-label={s.title}>
          <h3 class:good={s.id === 'ready'}>{s.title}{#if s.n}{' '}<span class="muted">{s.n}</span>{/if}{#if s.id === 'court'}<Info>Hand them in at the {court.state?.side === 'ashcross' ? 'Free Council' : 'Royal Court'} in {court.state?.city_name ?? capitalName}, or over the sea in any Envoys' hall. Unfinished tasks run out with their day or week.</Info>{:else if s.id === 'orders'}<Info>Craftsmen in city workshops asked you for these. Make the pieces and hand them in at the workshop that asked. You can fill {townOrders.state?.limit} a day, and today you filled {townOrders.state?.today}. An order waits until the end of the day after it was given.</Info>{/if}</h3>
          {#each s.rows as r (r.key)}
            <button class="qr" class:ready={r.ready} class:tale={r.story} class:on={two && shown?.key === r.key} aria-current={two && shown?.key === r.key ? 'true' : undefined} data-key={r.key}
              onclick={() => (sel = r.key)} onkeydown={(e) => keys(e, r)}>
              <span class="t">{r.title}</span>
              <span class="p" class:new={r.q && !r.q.status}>{r.right}</span>
              <span class="s">{#if r.story}<span class="tag">Your story</span>{' '}{/if}{r.sub}</span>
              {#if r.pct && !r.ready}<i class="pr" style:width="{r.pct * 100}%"></i>{/if}
            </button>
          {/each}
          {#if s.id === 'orders' && orderRows.filter((r) => !r.ready).length > 4}<button class="link small" onclick={() => (allOrders = !allOrders)}>{allOrders ? 'Show fewer orders' : __t('Show all {0} orders', [s.n ?? ''])}</button>{/if}
        </section>
      {/each}
    </div>
    {#if two && shown}<aside class="panel read" aria-label="The chosen quest">{@render body(shown, true)}{@render acts(shown)}</aside>{/if}
  </div>
</div>

{#if !two && shown}
  {@const r = shown}
  <PhoneSheet title={r.page === 'court' ? __t('Tasks of the court') : r.title} onclose={() => (sel = '')} at={r.key}>
    {@render body(r, false)}
    {#snippet foot()}{@render acts(r)}{/snippet}
  </PhoneSheet>
{/if}

{#snippet body(r: Row, title: boolean)}
  {#if r.q}<QuestView q={r.q} {title} />
  {:else if r.o}<OrderCard o={r.o} where={shopOf(r.o)} />
  {:else if r.page === 'path'}{#if title}<h2>{r.title}</h2>{/if}<IslePath />
  {:else}{#if title}<h2>Tasks of the court</h2>{/if}<RoyalCourt />{/if}
{/snippet}

{#snippet acts(r: Row)}
  {#if r.q}<QuestActs q={r.q} offer={r.q.status ? null : tale} {gold} bind:mainBtn />
  {:else if r.o || r.page === 'court'}
    {@const t = r.o ? orderAt(r.o) : courtAt}
    {#if t}
      <div class="row">
        {#if !atTarget(t)}<button class:primary={gold && !!r.ready} disabled={wayBlocked} bind:this={mainBtn} onclick={() => goTo(t)}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
        {:else}<button class:primary={gold && !!r.ready} bind:this={mainBtn} onclick={() => (game.wantTab = 'city')}>{r.o ? 'Go to the workshop' : 'Go to the court'}</button>{/if}
      </div>
    {/if}
  {/if}
{/snippet}

<style>
  .qw { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-4); align-items: start; }
  .two { grid-template-columns: minmax(17rem, 2fr) minmax(0, 3fr); }
  .list, section { display: grid; gap: var(--s-2); min-width: 0; }
  .list { gap: var(--s-4); }
  h3, h2, p { margin: 0; }
  h3 .muted { font-weight: 400; }
  .qr { position: relative; display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 1px var(--s-3); align-items: baseline; width: 100%; min-height: 54px; padding: 0.45rem var(--s-3); overflow: hidden; text-align: left;
    border-left: 3px solid var(--line); border-radius: var(--r-2); font-size: var(--fs-3); line-height: 1.3; font-weight: 400; }
  .tale { border-left-color: var(--accent); }
  .ready { border-left-color: var(--good); }
  .on, .on:hover:not(:disabled) { border-color: var(--accent); background: var(--chosen); }
  .t { font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .p { font-size: var(--fs-2); font-variant-numeric: tabular-nums; color: var(--muted); }
  .ready .p { color: var(--good); }
  .p.new, .tag { color: var(--accent); }
  .s { grid-column: 1 / -1; font-size: var(--fs-2); color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .pr { position: absolute; left: 0; bottom: 0; height: 2px; background: var(--good); }
  .read { position: sticky; top: 0; display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-4); min-width: 0; padding: var(--s-4); }
  section > .link { justify-self: start; }
  .qmark { font-size: 0.85em; }
  @media (max-width: 860px) {
    .t { white-space: normal; }
    .s { white-space: normal; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; }
  }
</style>
