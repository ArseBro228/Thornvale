<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import AutoDrops from './AutoDrops.svelte';
  // v0.18.2: tap the status line and this window opens on what your hero is doing right now: the journey
  // road by road, the gathering run and its haul, the crafting job, Auto-Battle with its tally, the Group
  // Auto-Battle run, or the replay of the fights from while you were away. Each shows its live progress,
  // what you can do about it (Stop, Turn back...) and a way to the place on the map.
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { act, cancelTravel, game, gatherStop, loadBattles, serverNow, stopAuto, stopRoute, stopWalk } from '../lib/game.svelte';
  import { GATHER_INFO, GATHER_PROF, rarityName, type Battle } from '../lib/types';
  import { city } from '../lib/city.svelte';
  import { autoCurrent, autoS, loadAutoSessions } from '../lib/auto.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import BattleLog from './BattleLog.svelte';
  import GroupAuto from './GroupAuto.svelte';
  import { clock, loadTurnClock } from '../lib/turnclock.svelte';
  import { dishName } from '../lib/cooking.svelte';

  type ActivityKind = 'travel' | 'walk' | 'gather' | 'craft' | 'group' | 'auto' | 'catchup';
  interface ActivityHead { kind: string; icon: string; text: string; detail?: string; time?: string; pct?: number }
  interface ActivitySeg { name: string; secs: number; left: number; state: 'done' | 'now' | 'next' }

  let {
    kind,
    head,
    segs = null,
    tripLeft = 0,
    replay = null,
    onclose,
  }: {
    kind: ActivityKind;
    /** The status line as it is now; null once the activity has ended. */
    head: ActivityHead | null;
    segs?: ActivitySeg[] | null;
    tripLeft?: number;
    replay?: { pct: number; left: string } | null;
    onclose: () => void;
  } = $props();

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 500);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const zone = (id: string | null | undefined) => game.zones.find((z) => z.id === id);
  const zoneName = (id: string | null | undefined) => zone(id)?.name ?? '';
  const regionName = (id: string | null | undefined) => game.regions.find((r) => r.id === id)?.name ?? '';
  const resName = (id: string) => game.resources[id]?.name ?? id;
  const ended = $derived(kind === 'catchup' ? !game.catchup : !head);
  const TITLE: Record<ActivityKind, string> = {
    travel: 'On the road', walk: 'Walking across town', gather: 'Gathering', craft: 'Crafting',
    group: 'Group Auto-Battle', auto: 'Auto-Battle', catchup: 'Catching up',
  };

  /** Leave the window for the map, opened on the land and area you stand in. */
  function showOnMap() {
    game.wantTab = 'adventure';
    game.mapHere = 1;
    onclose();
  }

  // --- Walking inside a land: the stops ahead ---
  const stops = $derived(kind === 'travel' && !segs ? [c.action_zone, ...(c.walk_route ?? [])].filter((x): x is string => !!x) : []);
  // v0.27.2: the time to each stop (the leg under way from the server, the ones after from the path lengths,
  // scaled like the leg under way).
  const pathSecs = (a: string | null, b: string | null) => game.paths.find((x) => (x.a === a && x.b === b) || (x.b === a && x.a === b))?.seconds ?? 0;
  const stopSecs = $derived.by(() => {
    if (stops.length < 2) return [];
    const st = c.action_started_at ? new Date(c.action_started_at).getTime() : 0;
    const en = c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0;
    const base = pathSecs(c.location, stops[0]);
    const ratio = base > 0 && en > st ? Math.max(0.2, Math.min(3, (en - st) / 1000 / base)) : 1;
    return stops.map((z, i) => (i === 0 ? Math.max(0, Math.ceil((en - now) / 1000)) : Math.max(10, Math.round(pathSecs(stops[i - 1], z) * ratio))));
  });
  const walkLeftAll = $derived(stopSecs.reduce((x, y) => x + y, 0));
  const isJourney = $derived(kind === 'travel' && (!!segs || zone(c.action_zone)?.region !== zone(c.location)?.region));

  // --- Walking in town: the building you head for ---
  const walkSpot = $derived(kind === 'walk' ? city.spots.find((s) => s.id === c.walk_to) ?? null : null);

  // --- Gathering ---
  const gz = $derived(kind === 'gather' ? zone(c.location) : undefined);
  const gi = $derived(gz?.gather ? GATHER_INFO[gz.gather] : null);
  const run = $derived(kind === 'gather' && c.gather_run && !c.gather_run.ended ? c.gather_run : null);
  const haul = $derived(run ? Object.entries(run.res ?? {}).sort((a, b) => b[1] - a[1]) : []);

  // --- Crafting ---
  const job = $derived(kind === 'craft' && c.action === 'craft' ? c.craft_job ?? null : null);
  const jobStart = $derived(c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  const jobDone = $derived(job ? Math.min(job.n, Math.floor((now - jobStart) / 1000 / Math.max(1, job.secs))) : 0);
  const craftSpot = $derived(job?.spot ? city.spots.find((s) => s.id === job.spot) ?? null : null);

  // --- Auto-Battle ---
  const autoMon = $derived(kind === 'auto' ? game.monsters.find((m) => m.id === c.auto_monster) ?? null : null);
  const tally = $derived(kind === 'auto' ? autoCurrent() : null);
  let lastFight = $state<Battle | null>(null);
  let showLog = $state(false);
  const autoKey = $derived(kind === 'auto' ? `${c.auto_monster}|${c.action_started_at}` : null);
  $effect(() => {
    if (!autoKey) return;
    void loadAutoSessions();
    void loadBattles(1).then((b) => (lastFight = b[0]?.mode === 'auto' ? b[0] : null));
  });
  // v0.22.24: an Auto-Battle fight takes 2 s a turn; while it lasts, its log is shown as it is played.
  const liveFight = $derived(lastFight && lastFight.ended_at && new Date(lastFight.ended_at).getTime() > now ? lastFight : null);
  const liveTurn = $derived(liveFight ? Math.max(1, Math.min(liveFight.turn, 1 + Math.floor((now - new Date(liveFight.started_at).getTime()) / 1000 / clock.auto))) : 0);
  const liveLines = $derived(liveFight ? liveFight.log.filter((l) => Number(l.t ?? 0) <= liveTurn) : []);
  $effect(() => { if (kind === 'auto') void loadTurnClock(); });
  // v0.22.25: the fight being replayed is already counted on the server; leave it out until its replay ends,
  // so the tally does not give away how it goes.
  const shown = $derived.by(() => {
    if (!tally) return null;
    const lf = liveFight;
    const one = (st: string) => (lf && lf.status === st ? 1 : 0);
    return { fights: Math.max(0, tally.fights - (lf ? 1 : 0)), won: Math.max(0, tally.won - one('won')),
             lost: Math.max(0, tally.lost - one('lost')), fled: Math.max(0, tally.fled - one('fled')) };
  });
  function fullSummary() {
    const s = autoCurrent();
    if (!s) return;
    game.wantTab = 'adventure';
    autoS.showing = s;
    onclose();
  }

  function onKey(e: KeyboardEvent) {
    if (e.key === 'Escape') { e.stopPropagation(); onclose(); }
  }
  const fmt = (s: number) => fmtDur(Math.max(0, Math.round(s)));
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel win" role="dialog" aria-modal="true" aria-label={TITLE[kind]} tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={onKey}>
    <div class="top">
      <span class="kicker small">{TITLE[kind]}</span>
      <button class="x" onclick={onclose} aria-label="Close">✕</button>
    </div>

    {#if ended}
      <div class="done">
        <p><strong>{kind === 'catchup' ? 'All caught up.' : 'This has finished.'}</strong></p>
        <p class="muted small">{kind === 'catchup' ? 'Every fight from while you were away has been played. The Journal on the map lists them.' : 'Nothing of this kind is running any more. A notice at the top of the screen told you how it ended, and the Journal on the map keeps the details.'}</p>
        <div class="row"><button class="primary" onclick={showOnMap}>🗺 Go to the map</button><button onclick={onclose}>Close</button></div>
      </div>
    {:else}
      {#if kind === 'catchup' && replay}
        <div class="hero">
          <span class="ico">⏳</span>
          <div class="ht"><strong>Replaying the fights from while you were away</strong><span class="muted small">{replay.pct}% done · about {replay.left} left</span></div>
        </div>
        <div class="prog"><i style:transform="scaleX({replay.pct / 100})"></i></div>
        <p class="small">Your hero kept fighting on Auto-Battle while the game was closed. The server plays those fights back now, a little at a time, so the game stays quick for everyone. You can play on meanwhile: what the fights brought in arrives as they are played.</p>
      {:else if head}
        <div class="hero">
          <span class="ico">{head.icon}</span>
          <div class="ht">
            <strong>{head.text}</strong>
            {#if head.detail}<span class="muted small">{head.detail}</span>{/if}
          </div>
          {#if head.time}<span class="tm">{head.time}</span>{/if}
        </div>
        {#if head.pct != null}<div class="prog"><i style:transform="scaleX({head.pct / 100})"></i></div>{/if}
      {/if}

      {#if kind === 'travel'}
        {#if segs}
          <h3 class="small">The journey, road by road · {fmt(tripLeft)} in all<Info>On a long road something may jump you; the fight waits for you if you are away. Your horse and its Barding training make the roads faster and safer.</Info></h3>
          <ol class="legs">
            {#each segs as g, i (i)}
              <li class={g.state}>
                <span class="dot" aria-hidden="true">{g.state === 'done' ? '✓' : g.state === 'now' ? '➜' : i + 1}</span>
                <span class="ln">{g.name}</span>
                <span class="lt">{g.state === 'done' ? 'behind you' : g.state === 'now' ? `${fmt(g.left)} left` : `about ${fmt(g.secs)}`}</span>
              </li>
            {/each}
          </ol>
        {:else if stops.length > 1}
          <h3 class="small">Your walk, stop by stop · {fmt(walkLeftAll)} in all</h3>
          <ol class="legs">
            <li class="done"><span class="dot">✓</span><span class="ln">{zoneName(c.location)}</span><span class="lt">you set out here</span></li>
            {#each stops as z, i (i)}
              <li class={i === 0 ? 'now' : 'next'}><span class="dot">{i === 0 ? '➜' : i + 1}</span><span class="ln">{zoneName(z)}</span><span class="lt">{i === 0 ? `${fmt(stopSecs[0] ?? 0)} left` : `about ${fmt(stopSecs[i] ?? 0)}`}</span></li>
            {/each}
          </ol>
        {:else}
          <p class="small muted">From {zoneName(c.location) || regionName(zone(c.location)?.region)} to {zoneName(c.action_zone)}{isJourney ? `, in ${regionName(zone(c.action_zone)?.region)}` : ''}. You arrive even if you close the game.</p>
        {/if}
        <div class="row">
          <button disabled={game.busy} onclick={cancelTravel} title="Go back to where you set out from">↩ Turn back</button>
          {#if c.route?.length}<button disabled={game.busy} onclick={stopRoute}>Stop at {regionName(zone(c.action_zone)?.region) || 'the next land'}</button>{/if}
          {#if c.walk_route?.length}<button disabled={game.busy} onclick={stopWalk}>Stop at the next place</button>{/if}
          <button class="primary" onclick={showOnMap}>🗺 Show on the map</button>
        </div>
      {:else if kind === 'walk'}
        <p class="small">{walkSpot ? `On your way to ${walkSpot.name}.` : 'On your way across town.'} {walkSpot?.blurb ?? ''}</p>
        <div class="row"><button class="primary" onclick={showOnMap}>🏰 Show the city</button></div>
      {:else if kind === 'gather'}
        <dl class="facts">
          <dt>Place</dt><dd>{gi?.icon ?? '⛏'} {gz?.name ?? '?'}{#if gz?.gather_tier}{' '}<Metal t={gz.gather_tier} />{/if}</dd>
          <dt>Mode</dt><dd>{c.gather_auto ? '∞ Auto-Gather: until you stop or the Resource Bag is full, offline too' : c.gather_left ? `${c.gather_left} more tries after this one` : 'Last try'}</dd>
          {#if run}<dt>This run</dt><dd>{run.tries.toLocaleString()} tries, {run.hits.toLocaleString()} found something</dd>{/if}
          {#if me.res_cap}<dt>Resource Bag</dt><dd>{Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()} / {me.res_cap.toLocaleString()} units</dd>{/if}
        </dl>
        {#if haul.length}
          <h3 class="small">Haul so far</h3>
          <ul class="haul">{#each haul as [id, n] (id)}<li><span>{resName(id)}</span><strong>{n.toLocaleString()}</strong></li>{/each}</ul>
        {:else}<p class="small muted">Nothing found yet on this run.</p>{/if}
        {#if gz?.gather}<ProfProgress prof={GATHER_PROF[gz.gather]} gained={run?.xp ?? 0} />{/if}
        <div class="row">
          <button disabled={game.busy} onclick={gatherStop} title="Every finished try is kept; only the one in progress is lost">■ Stop</button>
          <button class="primary" onclick={showOnMap}>{gi?.icon ?? '⛏'} Show the place</button>
        </div>
      {:else if kind === 'craft' && job}
        <dl class="facts">
          {#if job.cook}
          <dt>Cooking</dt><dd>{dishName(job)}{job.cook.kitchen ? ' · in a Kitchen' : ''}</dd>
          <dt>Pots</dt><dd>{Math.min(job.n, jobDone)} of {job.n} done · {fmt(job.secs)} each</dd>
          {:else}
          <dt>Making<Info>Materials are used and every piece is rolled when the job ends, also while you are away. Stop makes the pieces already finished and costs nothing for the rest.</Info></dt><dd>{job.name}{job.aim ? ` · aiming for ${rarityName(job.aim)}` : ''}</dd>
          <dt>Pieces</dt><dd>{Math.min(job.n, jobDone)} of {job.n} done · {fmt(job.secs)} each</dd>
          {/if}
          {#if craftSpot}<dt>Bench</dt><dd>{craftSpot.name}</dd>{/if}
        </dl>
        <div class="pieces" aria-hidden="true">
          {#each Array.from({ length: Math.min(job.n, 40) }) as _, i (i)}<i class:on={i < Math.floor((jobDone / job.n) * Math.min(job.n, 40))}></i>{/each}
        </div>
        {#if job.prof}<ProfProgress prof={job.prof} />{/if}
        <div class="row">
          <button disabled={game.busy} onclick={() => void act('craft_stop')}>■ Stop</button>
          <button class="primary" onclick={showOnMap}>⚒ Open the workshop</button>
        </div>
      {:else if kind === 'group'}
        <GroupAuto />
        <div class="row"><button class="primary" onclick={showOnMap}>🗺 Show on the map</button></div>
      {:else if kind === 'auto'}
        <dl class="facts">
          <dt>Monster</dt><dd>{autoMon?.name ?? '?'}{autoMon ? ` · level ${autoMon.level}` : ''}{zoneName(c.location) ? ` · ${zoneName(c.location)}` : ''}</dd>
          {#if tally}
            <dt>This session</dt><dd>{shown?.won} won of {shown?.fights}{shown?.lost ? `, ${shown.lost} lost` : ''}{shown?.fled ? `, ${shown.fled} fled` : ''}{#if liveFight}<span class="muted uw">(+1 under way)</span>{/if}</dd>
            <dt>Earned</dt><dd>+{tally.xp.toLocaleString()} XP · +{tally.gold.toLocaleString()} gold{tally.gold_lost ? ` (−${tally.gold_lost.toLocaleString()} lost)` : ''}</dd>
          {/if}
        </dl>
        {#if tally?.items.length}
          <h3 class="small">Latest drops</h3>
          <AutoDrops items={tally.items} max={12} size={28} />
        {/if}
        {#if liveFight}
          <h3 class="small">⚔ Fighting {liveFight.monster_name} · turn {liveTurn} of {liveFight.turn}</h3>
          <div class="log"><BattleLog lines={liveLines} live /></div>
        {:else if lastFight}
          <button class="link small" onclick={() => (showLog = !showLog)}>{showLog ? 'Hide the last fight' : 'Read the last fight'}</button>
          {#if showLog}<div class="log"><BattleLog lines={lastFight.log} /></div>{/if}
        {/if}
        <div class="row">
          <button disabled={game.busy} onclick={stopAuto}>■ Stop</button>
          {#if tally}<button onclick={fullSummary}>Full summary</button>{/if}
          <button class="primary" onclick={showOnMap}>🗺 Show on the map</button>
        </div>
      {/if}
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.55); z-index: 70; display: flex; align-items: center; justify-content: center; padding: 1rem; }
  .win { width: min(480px, 100%); max-height: 88vh; overflow-y: auto; margin: 0; display: flex; flex-direction: column; gap: 0.6rem; }
  .top { display: flex; justify-content: space-between; align-items: center; }
  .kicker { text-transform: uppercase; letter-spacing: 0.08em; color: var(--muted); }
  .x { min-height: 30px; padding: 0 0.6rem; }
  .hero { display: flex; align-items: center; gap: 0.7rem; }
  .hero .ico { font-size: 1.7rem; line-height: 1; }
  .hero .ht { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .hero .ht strong { color: var(--accent); font-size: 1.05rem; }
  .hero .tm { font-variant-numeric: tabular-nums; font-size: 1.1rem; }
  .prog { height: 8px; border-radius: 4px; background: var(--panel-2); overflow: hidden; border: 1px solid var(--line); }
  .prog i { display: block; height: 100%; background: var(--accent); transform-origin: left; transition: transform 0.5s linear; will-change: transform; } /* see TurnClock */
  h3 { margin: 0.2rem 0 0; color: var(--muted); font-weight: 600; }
  .legs { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.25rem; }
  .legs li { display: flex; align-items: center; gap: 0.55rem; padding: 0.3rem 0.5rem; border: 1px solid var(--line); border-radius: 8px; font-size: 0.9rem; }
  .legs .dot { flex: none; width: 1.5rem; height: 1.5rem; border-radius: 50%; display: grid; place-items: center; background: var(--panel-2); font-size: max(0.75rem, var(--fs-min)); }
  .legs .ln { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .legs .lt { flex: none; color: var(--muted); font-size: 0.8rem; font-variant-numeric: tabular-nums; }
  .legs li.done { opacity: 0.6; }
  .legs li.done .dot { color: var(--good, #6a6); }
  .legs li.now { border-color: var(--accent); }
  .legs li.now .dot { background: var(--accent); color: var(--bg, #111); }
  .legs li.now .lt { color: var(--text); }
  .facts { display: grid; grid-template-columns: auto 1fr; gap: 0.25rem 0.8rem; margin: 0; font-size: 0.9rem; }
  .facts dt { color: var(--muted); }
  .facts .uw { margin-left: 0.35em; }
  .facts dd { margin: 0; }
  .haul { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(12rem, 1fr)); gap: 0.2rem 0.8rem; font-size: 0.88rem; }
  .haul li { display: flex; justify-content: space-between; border-bottom: 1px dashed var(--line); padding: 0.1rem 0; }
  .pieces { display: flex; flex-wrap: wrap; gap: 3px; }
  .pieces i { width: 10px; height: 10px; border-radius: 2px; background: var(--panel-2); border: 1px solid var(--line); }
  .pieces i.on { background: var(--accent); border-color: var(--accent); }
  .drops { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .log { max-height: 14rem; overflow-y: auto; }
  .row { display: flex; flex-wrap: wrap; gap: 0.4rem; margin-top: 0.2rem; }
  .row .primary { margin-left: auto; }
  .done p { margin: 0.2rem 0; }
  @media (max-width: 480px) { .backdrop { align-items: flex-end; padding: 0.4rem; } .win { max-height: 92dvh; } .row .primary { margin-left: 0; } }
</style>
