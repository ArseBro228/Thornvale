<script lang="ts">
  // v0.34.2: "what now?" for a new hero. One card with the next thing to do in the story and one button that does it or
  // leads the way there (lib/nextstep.svelte.ts). It took the place of the First steps list, which only described the way.
  // `strip`: one line for the other tabs. `after`: inside the result of a fight.
  import { untrack } from 'svelte';
  import { store } from '../lib/store';
  import { court, loadCourt } from '../lib/court.svelte';
  import { game, heroHp, serverNow } from '../lib/game.svelte';
  import { atTarget, goTo, leaveTrail, loadMet, nextStep, placeName, secondsTo, stepAfterFight, trail, unspent } from '../lib/nextstep.svelte';
  import { fmtDur } from '../lib/i18n/index.svelte';

  let { strip = false, after = false, tab = '' }: { strip?: boolean; after?: boolean; /** the open tab, for the strip */ tab?: string } = $props();

  const c = $derived(game.me!.character);
  $effect.pre(() => { void c.id; loadMet(); });
  const s = $derived(after ? stepAfterFight() : nextStep());
  const there = $derived(!s?.target || atTarget(s.target));
  /** Already on the tab the button would open. */
  const onTab = $derived(!!tab && there && s?.act?.tab === tab);
  const secs = $derived(s?.target && !there ? secondsTo(s.target) : null);
  const moving = $derived(c.action === 'travel' || c.action === 'walk');
  const stuck = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);

  // A hurt hero is told to rest first: most early defeats were a second fight begun half dead.
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  const hp = $derived(heroHp(now));
  const hurt = $derived(!!s?.act?.fight && there && !game.me?.battle && hp.hp < hp.max * 0.6);

  // v0.40.0: past the story the card also knows the tasks of the court. Asked for once, and again when their day is over.
  const farOn = $derived(!!c.side && c.level >= 30);
  $effect(() => {
    void c.location;
    if (farOn && untrack(() => !court.state || court.state.side !== c.side || serverNow() > new Date(court.state.day_ends).getTime())) void loadCourt();
  });

  const points = $derived(unspent());

  let folded = $state(store.get('tv-next-fold') === '1');
  function fold(v: boolean) {
    folded = v;
    store.set('tv-next-fold', v ? '1' : '0');
  }
</script>

{#if s && folded && !after}
  <button class="next line" onclick={() => fold(false)} aria-expanded="false">
    <span aria-hidden="true">{s.icon}</span><span class="lt"><span class="muted">Next step:</span> {s.title}</span><span class="chev" aria-hidden="true">▾</span>
  </button>
{:else if s}
  <section class="next" class:strip aria-label="Next step">
    <div class="what">
      <span class="ic" aria-hidden="true">{s.icon}</span>
      <div class="tx">
        <div class="t"><strong>{s.title}</strong>{#if s.progress}{' '}<span class="pr">{s.progress.n}/{s.progress.of}</span>{/if}</div>
        {#if (!strip && !after) || onTab}<div class="small muted">{s.text}</div>{/if}
      </div>
      {#if !after}<button class="link chev" onclick={() => fold(true)} aria-label="Fold the next step" title="Fold">▴</button>{/if}
    </div>
    <div class="row do" class:none={onTab}>
      {#if trail.to && after}
        <!-- An ambush on the way: the trail waits for this. -->
        <button class="primary" onclick={() => (game.lastBattle = null)}>🚶 Go on to {placeName(trail.to)}</button>
      {:else if trail.to}
        <span class="small good">🚶 On the way to {placeName(trail.to)}…</span>
        <button class="link small" onclick={leaveTrail} title="You finish this leg and stop there">Stop there</button>
      {:else if !there && s.target}
        <button class="primary" disabled={stuck} onclick={() => goTo(s.target!)}>🚶 Take me there{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {#if moving}<span class="small muted">You are on the move.</span>{:else if strip || after || !s.target.talk}<span class="small muted">{placeName(s.target)}</span>{/if}
      {:else if s.act && !onTab}
        <button class:primary={!hurt} disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>
        {#if hurt}
          <button class="small" onclick={() => (game.pouchOpen = true)}>🩹 Tend wounds</button>
          <span class="small warn">You are hurt ({Math.round((100 * hp.hp) / hp.max)}% HP). Rest a minute first: wounds close by themselves.</span>
        {/if}
      {/if}
      {#if !strip && !after && !trail.to}
        {#each s.alts ?? [] as a (a.label)}<button class="small" disabled={a.disabled} onclick={a.run}>{a.label}</button>{/each}
      {/if}
    </div>
    {#if !strip && !after && points.length && s.key !== 'points'}
      <div class="row pts small"><span class="muted">To spend:</span>{#each points as a (a.label)}<button class="link small" onclick={a.run}>{a.label}</button>{/each}</div>
    {/if}
  </section>
{/if}

<style>
  .next { border: 1px solid color-mix(in srgb, var(--accent) 50%, transparent); border-left: 4px solid var(--accent); background: color-mix(in srgb, var(--accent) 8%, var(--panel));
    border-radius: 10px; padding: 0.5rem 0.65rem; margin-top: 0.4rem; display: grid; gap: 0.45rem; }
  .what { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 0.5rem; align-items: start; }
  .ic { font-size: 1.15rem; line-height: 1.35; }
  .t { overflow-wrap: anywhere; }
  .pr { color: var(--accent); font-variant-numeric: tabular-nums; }
  .chev { color: var(--accent); padding: 0 0.3rem; min-height: 0; }
  button.chev { min-width: 44px; min-height: 44px; margin: -0.6rem -0.55rem -0.6rem 0; }   /* v0.40.3: for a finger; it was 19 by 24 */
  .pts { gap: 0.2rem 0.6rem; }
  .pts button { min-height: 0; padding: 0.1rem 0; }
  .do.none { display: none; }
  .warn { color: var(--accent); }
  .do { align-items: center; flex-wrap: wrap; }
  .next.strip { grid-template-columns: minmax(0, 1fr) auto; align-items: center; margin: 0 0 0.75rem; }
  .next.line { display: flex; align-items: center; gap: 0.5rem; width: 100%; text-align: left; min-height: 2.3rem; padding: 0.25rem 0.6rem; color: var(--text); }
  .line .lt { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.9rem; }
  @media (max-width: 860px) {
    .next.strip { grid-template-columns: minmax(0, 1fr); }
    .do > button.primary { flex: 1 1 auto; }
  }
</style>
