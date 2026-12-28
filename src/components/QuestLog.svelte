<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  import { store } from '../lib/store';
  import { said } from '../lib/said';
  import ScreenHead from './ScreenHead.svelte';
  import Story from './Story.svelte';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import {
    TRAINERS,
    askAbandon,
    city,
    claimQuest,
    loadCity,
    myQuests,
    questGiver,
    questGoal,
    questRewards,
    questAt,
    questHere,
    type Quest,
    type TrainerNpc,
  } from '../lib/city.svelte';
  import { CLASSES } from '../lib/types';
  import { atTarget, courtTarget, giverTarget, goTo, nearestBoard, secondsTo, stepFor } from '../lib/nextstep.svelte';
  import { sides, loadSides } from '../lib/sides.svelte';
  import { __t, fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import StoryTag from './StoryTag.svelte';
  import { CHAPTERS, STORY } from '../lib/storyline';
  import { TOWNSFOLK } from '../lib/townsfolk.svelte';
  import { dialogue } from '../lib/city.svelte';
  import { court, loadCourt } from '../lib/court.svelte';
  import OrderCard from './OrderCard.svelte';
  import Embers from './Embers.svelte';
  import Fold from './Fold.svelte';
  import { lazy } from '../lib/lazy';
  import { SHOP_KINDS } from '../lib/homes.svelte';
  import { loadTownOrders, townOrders } from '../lib/townorders.svelte';

  const RoyalCourt = lazy('RoyalCourt');

  onMount(() => {
    void loadCity();
    void loadSides();
    void loadTownOrders();
    if (game.me?.character.side) void loadCourt();
  });
  // v0.25.2: Royal Court tasks taken and not handed in yet.
  const royal = $derived((court.state?.tasks ?? []).filter((t) => t.status === 'active' || t.status === 'ready'));

  const offered = $derived((court.state?.tasks ?? []).filter((t) => !t.status).length);

  // v0.37.1: what the craftsmen of the towns still wait for: the ones in the bag first, then this city, then the one that ends first.
  const orders = $derived([...(townOrders.state?.orders ?? [])].filter((o) => !o.done).sort((a, b) =>
    +(b.have >= b.qty) - +(a.have >= a.qty) || +(b.city === c.location) - +(a.city === c.location) || a.until.localeCompare(b.until) || a.id - b.id));
  let allOrders = $state(false);

  const cs = $derived(city.state);
  const quests = $derived(cs ? myQuests() : []);
  const max = $derived(cs?.quest_max_active ?? 6);
  const ready = $derived(quests.filter((q) => q.status === 'ready'));
  const active = $derived(quests.filter((q) => q.status === 'active'));
  const c = $derived(game.me!.character);
  const here = $derived(game.zones.find((z) => z.id === c.location));
  const capitalName = $derived(trData(sides.list.find((s) => s.id === c.side)?.capital) || __t('your capital'));

  /** v0.34.2: "Take me there" needs a hero who stands still. */
  const wayBlocked = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);

  const isInitiation = (q: Quest) => q.npc in TRAINERS;
  // v0.22.15: the beginner's path of Hearthmoor Isle, chapter by chapter.
  const storyDone = $derived(new Set(cs?.story_done ?? []));
  const pathIds = Object.keys(STORY);
  const pathState = (id: string) => {
    if (storyDone.has(id)) return 'done';
    const q = cs?.quests.find((x) => x.id === id);
    if (q?.status === 'ready') return 'ready';
    if (q?.status === 'active') return 'active';
    if (q && q.min_level <= c.level) return 'open';
    return 'later';
  };
  const triedCount = $derived(pathIds.filter((id) => storyDone.has(id)).length);
  const showPath = $derived(!!cs && !c.side);
  let pathOpen = $state(store.get('tv-isle-path') !== 'closed');
  $effect(() => store.set('tv-isle-path', pathOpen ? 'open' : 'closed'));
  const teller = (q: Quest) => TOWNSFOLK.find((p) => (p.gives ?? []).includes(q.npc));
  const handInAt = (q: Quest) => {
    const s = city.spots.find((x) => x.npc === q.npc);
    return !s ? null : s.area === 'class_hall' ? 'the class hall' : `the ${s.name.toLowerCase()}`;
  };
  const rewardText = (q: Quest) =>
    questRewards(q, isInitiation(q) ? `a ${CLASSES[q.npc as TrainerNpc].name}` : undefined);
  const hereToo = (q: Quest) => questHere(q, here?.id);

  const courtAt = $derived(court.state?.side ? courtTarget() : undefined);
  const boardAt = $derived(c.side && !quests.length ? nearestBoard() : undefined);

</script>

<div class="stack">
  <ScreenHead title="Quest log" art="scene-quest-log">
    {#snippet info()}<Info>You can carry up to {max} quests at once, class initiations included. Finished quests keep their slot until you hand them in. {#if c.side}The steward of {capitalName} has the story of your banner, and every city and village has a Bounty board{:else}Quest givers live in Hearthmoor{/if}; monsters that count toward a quest are marked with <span class="qmark">📜</span> on the Adventure tab.</Info>{/snippet}
    {#snippet right()}<strong class:bad={quests.length >= max}>{quests.length}/{max}</strong>{/snippet}
    {#snippet sub()}{#if quests.length >= max}<span class="bad">Your log is full. Hand in or abandon a quest to take a new one.</span>{:else}{ready.length ? plural(ready.length, 'quest ready to hand in', 'quests ready to hand in') : plural(active.length, 'quest in progress', 'quests in progress')}{/if}{/snippet}
  </ScreenHead>
  {#if game.me?.embers}<Embers />{/if}

  {#if showPath}
    <div class="panel stack path">
      <div class="spread">
        <h3>🌱 Hearthmoor Isle · the beginner's path<Info><p>Story quests (gold) carry the tale of the isle; errands (green) are a first try of one thing each. Do as many as you like before you sail: whatever you try here, you will know how to do over the water.</p><p>✓ done · ! ready to take · … in progress · ? hand it in · faded: later</p></Info></h3>
        <span class="row"><span class="small">{triedCount}/{pathIds.length} done</span>
          <button class="link small" onclick={() => (pathOpen = !pathOpen)}>{pathOpen ? 'Hide' : 'Show'}</button></span>
      </div>
      <div class="pbar" aria-hidden="true"><div style="width:{(triedCount / pathIds.length) * 100}%"></div></div>
      {#if pathOpen}
        {#each CHAPTERS as ch (ch.n)}
          {@const ids = pathIds.filter((id) => STORY[id].chapter === ch.n)}
          <div class="chap">
            <div class="cname small"><strong>{ch.n}. {ch.name}</strong> <span class="muted">{ids.filter((id) => storyDone.has(id)).length}/{ids.length}</span></div>
            <div class="steps">
              {#each ids as id (id)}
                {@const st = pathState(id)}
                <span class="step {st}" class:main={STORY[id].main} title={STORY[id].tip}>
                  <span class="si">{st === 'done' ? '✓' : st === 'ready' ? '?' : st === 'active' ? '…' : st === 'open' ? '!' : STORY[id].icon}</span>{STORY[id].learn}
                </span>
              {/each}
            </div>
          </div>
        {/each}
      {/if}
    </div>
  {/if}

  {#if !cs}
    <div class="panel"><LoadLine of="get_city_state" again={loadCity}>Reading your notes…</LoadLine></div>
  {:else if quests.length === 0}
    <div class="panel stack">
      {#if c.side}
        <p class="small">You have no quests. The steward in {capitalName} has the story of your banner, and the Bounty board of any city or village pays for wins in the lands around it.</p>
      {:else}
      <p class="small">You have no quests. The people of Hearthmoor always need something done: Captain Brannoc at the Watch house,
        Old Mag in her Herb Garden, Sister Wren on the chapel steps, and the bounty board by the gate.</p>
      {/if}
      <div class="row">
        {#if boardAt && !atTarget(boardAt)}<button class="primary" disabled={wayBlocked} onclick={() => goTo(boardAt)}>📌 To the Bounty board{secondsTo(boardAt) ? ` · ${fmtDur(secondsTo(boardAt) ?? 0)}` : ''}</button>
        {:else}<button class="primary" onclick={() => (game.wantTab = 'city')}>{boardAt ? '📌 To the Bounty board' : 'Go to the city'}</button>{/if}
      </div>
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
  {#if royal.length}
    <h3 class="sect">👑 Royal Court tasks<Info>Hand them in at the {court.state?.side === 'ashcross' ? 'Free Council' : 'Royal Court'} in {court.state?.city_name ?? capitalName}, or over the sea in any Envoys' hall. Unfinished tasks run out with their day or week.</Info></h3>
    <div class="panel stack">
      {#each royal as t (t.id)}
        <div class="spread small">
          <span><strong>{t.title}</strong></span>
          <span class={t.status === 'ready' ? 'good' : 'muted'}>{t.status === 'ready' ? 'Ready to hand in' : `${t.progress}/${t.need}`}</span>
        </div>
      {/each}
      {#if courtAt && !atTarget(courtAt) && royal.some((t) => t.status === 'ready')}
        <div class="row"><button class="primary" disabled={wayBlocked} onclick={() => goTo(courtAt)}>🚶 Take me there{secondsTo(courtAt) ? ` · ${fmtDur(secondsTo(courtAt) ?? 0)}` : ''}</button></div>
      {/if}
    </div>
  {/if}
  {#if court.state?.side && court.state.tasks.length}
    <!-- v0.40.0: today's tasks can be read anywhere, not only by whoever walks into the court. -->
    <Fold id="quest-court" title={__t('👑 Tasks of the court')} note={offered ? __t('{0} to take', [offered]) : ''}>
      {#if courtAt && !atTarget(courtAt)}<div class="row"><button disabled={wayBlocked} onclick={() => goTo(courtAt)}>🚶 Take me there{secondsTo(courtAt) ? ` · ${fmtDur(secondsTo(courtAt) ?? 0)}` : ''}</button></div>{/if}
      <RoyalCourt />
    </Fold>
  {/if}
  {#if orders.length}
    <h3 class="sect">📜 Orders of the towns<Info>Craftsmen in city workshops asked you for these. Make the pieces and hand them in at the workshop that asked. You can fill {townOrders.state?.limit} a day, and today you filled {townOrders.state?.today}. An order waits until the end of the day after it was given.</Info></h3>
    {#each allOrders ? orders : orders.slice(0, 5) as o (o.id)}
      {@const t = { zone: o.city, spot: o.spot ?? undefined }}
      <OrderCard {o} where={`${SHOP_KINDS[o.station].name} · ${trData(game.zones.find((z) => z.id === o.city)?.name ?? o.city)}`}>
        {#snippet acts()}
          {#if atTarget(t)}<button onclick={() => (game.wantTab = 'city')}>Go to the workshop</button>
          {:else}<button class:primary={o.have >= o.qty} disabled={wayBlocked} onclick={() => goTo(t)}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>{/if}
        {/snippet}
      </OrderCard>
    {/each}
    {#if orders.length > 5}<button class="link small" onclick={() => (allOrders = !allOrders)}>{allOrders ? 'Show the first 5' : `Show all ${orders.length} orders`}</button>{/if}
  {/if}
</div>

{#snippet questCard(q: Quest)}
  {@const spot = handInAt(q)}
  {@const tl = teller(q)}
  <div class="panel quest" class:ready={q.status === 'ready'} class:beginner={q.id in STORY}>
    <div class="spread">
      <strong>{isInitiation(q) ? 'Initiation: ' : ''}{q.title}</strong>
      <span class="muted small">{questGiver(q.npc)}</span>
    </div>
    <div class="small">
      {questGoal(q)}<span class="muted">{questAt(q)}</span>
      {#if q.status === 'active' && hereToo(q)}<span class="good">{' '}· you are here</span>{/if}
    </div>
    <div class="track"><div style="width:{(q.progress / q.need) * 100}%"></div></div>
    <div class="spread small">
      <span class="muted">{q.progress}/{q.need}</span>
      <span class="muted">Reward: {rewardText(q)}</span>
    </div>
    {#if q.afar && q.status === 'ready'}
      <p class="small good">{#if q.npc === 'steward'}Done. You hand this one in from where you stand: a letter goes to the steward.{:else}Done. You hand this one in from where you stand: {questGiver(q.npc)} gets a letter.{/if}</p>
    {:else if q.afar}
      <p class="small muted">When it is done, you hand it in right here, wherever you stand.</p>
    {:else if q.status === 'ready'}
      <p class="small good">{#if q.npc === 'board'}Done. Hand it in at any Bounty board, in a city or a village.{:else}Done. Hand it in to {questGiver(q.npc)}{q.npc === 'steward' ? ` at the Steward's hall in ${capitalName}` : c.side && isInitiation(q) ? ' in any city that has one' : spot ? ` at ${spot} in Hearthmoor` : ''}.{/if}</p>
    {/if}
    <StoryTag id={q.id} tip={q.status === 'active'} />
    <Story small>{said(q.intro)}</Story>
    <div class="row">
      {#if q.status === 'ready' && q.afar}
        <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
      {:else if q.status === 'ready' && tl}
        {@const t = giverTarget(q)}
        {#if t && !atTarget(t)}
          <button class="primary" disabled={wayBlocked} onclick={() => goTo(t)}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
          <button onclick={() => (dialogue.with = tl.id)}>💬 {tl.name}</button>
        {:else}
          <button class="primary" onclick={() => (dialogue.with = tl.id)}>💬 Talk to {tl.name}</button>
        {/if}
      {:else if q.status === 'ready' && giverTarget(q) && !atTarget(giverTarget(q)!)}
        {@const t = giverTarget(q)!}
        <button class="primary" disabled={wayBlocked} onclick={() => goTo(t)}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
      {:else if q.status === 'ready' && !isInitiation(q) && giverTarget(q)}
        <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
      {:else if q.status === 'ready'}
        <button class="primary" onclick={() => (game.wantTab = 'city')}>Go to the city</button>
      {:else}
        {@const s = stepFor(q)}
        {#if s?.target && !atTarget(s.target)}
          {@const t = s.target}
          <button disabled={wayBlocked} onclick={() => goTo(t)}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
        {/if}
      {/if}
      <!-- v0.40.0: a finished one too, or a quest whose giver is out of reach would hold its place forever. -->
      <button class="link small" disabled={game.busy} onclick={() => askAbandon(q)}>Abandon</button>
    </div>
  </div>
{/snippet}

<style>
  .slots { display: flex; gap: 0.3rem; }
  .slots span { flex: 1; height: 6px; border-radius: 3px; background: var(--line); }
  .sect { margin: 0.4rem 0 -0.2rem; }
  .quest { display: flex; flex-direction: column; gap: 0.35rem; border-left: 3px solid var(--accent); }
  .quest.ready { border-left-color: var(--good); }
  .quest.beginner { border-color: color-mix(in srgb, var(--good) 40%, var(--line)); border-left: 4px solid var(--good);
    background: linear-gradient(135deg, color-mix(in srgb, var(--good) 8%, var(--panel)), var(--panel) 55%); }
  .path { border-color: color-mix(in srgb, var(--good) 40%, var(--line)); }
  .path h3 { margin: 0; }
  .pbar { height: 8px; border-radius: 4px; background: var(--line); overflow: hidden; }
  .pbar div { height: 100%; background: linear-gradient(90deg, var(--good), var(--accent)); }
  .chap { display: grid; gap: 0.3rem; }
  .steps { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .step { display: inline-flex; align-items: center; gap: 0.3rem; padding: 0.15rem 0.5rem 0.15rem 0.2rem; border-radius: 999px; font-size: 0.8rem;
    border: 1px solid color-mix(in srgb, var(--good) 45%, var(--line)); color: var(--text); }
  .step.main { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  .si { width: 1.2rem; height: 1.2rem; border-radius: 50%; display: inline-grid; place-items: center; font-size: max(0.72rem, var(--fs-min)); font-weight: 800; background: var(--panel-2); }
  .step.done { background: color-mix(in srgb, var(--good) 16%, transparent); }
  .step.done .si { background: var(--good); color: #10200a; }
  .step.open .si { background: var(--accent); color: #1a1408; }
  .step.ready .si { background: var(--good); color: #10200a; }
  .step.later, .step.later.main { color: var(--muted); border-color: var(--line); }
  .step.later .si { opacity: 0.6; }
  .legend { margin: 0; }
  .quest p, .quest > :global(.tale) { margin: 0; }
  .track { height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .track div { height: 100%; background: var(--good); }
  .qmark { font-size: 0.85em; }
</style>
