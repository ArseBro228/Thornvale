<script lang="ts">
  // v0.34.2: "what now?" for a new hero. One card with the next thing to do in the story and one button that does it or
  // leads the way there (lib/nextstep.svelte.ts). It took the place of the First steps list, which only described the way.
  // `strip`: one line for the other tabs. `after`: inside the result of a fight.
  import { store } from '../lib/store';
  import { keepCourt } from '../lib/court.svelte';
  import { game, heroHp, serverNow, stopAuto } from '../lib/game.svelte';
  import { city, loadMounts } from '../lib/city.svelte';
  import { screen } from '../lib/screen.svelte';
  import { sky } from '../lib/clime.svelte';
  import { heldBy } from '../lib/held';
  import { atTarget, bleeding, goTo, hearthTarget, leaveTrail, loadMet, nextStep, noteResult, placeName, roadNote, secondsTo, stepAfterFight, trail, unspent } from '../lib/nextstep.svelte';
  import { fmtDur, plural } from '../lib/i18n/index.svelte';
  import { POST_LEVEL } from '../lib/types';
  import EmberSign from './EmberSign.svelte';
  import OneLine from './OneLine.svelte';

  let { strip = false, after = false, tab = '', brief = false }: { strip?: boolean; after?: boolean; /** the open tab, for the strip */ tab?: string; /** what is under it matters more (a building, monsters, another tab): a step that leads elsewhere takes one line */ brief?: boolean } = $props();

  const c = $derived(game.me!.character);
  $effect.pre(() => { void c.id; loadMet(); });
  $effect(() => noteResult(game.lastBattle));
  const s = $derived(after ? stepAfterFight() : nextStep());
  const there = $derived(!s?.target || atTarget(s.target));
  /** Already on the tab the button would open. */
  const onTab = $derived(!!tab && there && s?.act?.tab === tab);
  const secs = $derived(s?.target && !there ? secondsTo(s.target) : null);
  const moving = $derived(c.action === 'travel' || c.action === 'walk');
  const stuck = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  /** v0.42.1: why the button is off (on the move and Auto-Battle have their own words here). */
  const why = $derived(moving || c.auto_monster ? null : heldBy());

  // A hurt hero is told to rest first: most early defeats were a second fight begun half dead.
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  const hp = $derived(heroHp(now));
  // v0.40.9: whether wounds close here at all is asked of the sky: at night, beyond the hearth-light, they do not. Before a fight a hero
  // rests where that works, in town also before the way there; where it does not, the way leads back to a hearth.
  const care = $derived.by(() => {
    if (!s?.act?.fight || game.me?.battle || trail.to || moving) return null;
    const r = bleeding(now);
    // By day a long road heals as well as a rest.
    return r?.kind === 'rest' && !there && !sky()?.night && (secs ?? 0) >= r.secs ? null : r;
  });
  const minutes = $derived(care?.kind === 'rest' ? Math.max(1, Math.round(care.secs / 60)) : 0);
  const hearth = $derived(care?.kind === 'dark' ? hearthTarget() : undefined);
  const home = $derived(hearth && !atTarget(hearth) ? hearth : undefined);
  const homeSecs = $derived(home ? secondsTo(home) : null);
  const bandages = $derived(city.state?.pouch?.bandage ?? 0);

  // v0.40.0: past the story the card also knows the tasks of the court. Asked for once, and again when their day is over.
  // v0.40.9: from the first day in a kingdom, for the time while the steward waits for a level.
  const deed = $derived(`${c.location}|${game.me?.log[0]?.id ?? 0}`);
  $effect(() => { void deed; if (c.side) keepCourt(c.side); });

  const points = $derived(unspent());

  let folded = $state(store.get('tv-next-fold') === '1');
  // v0.41.0: on a phone among monsters a step that leads elsewhere would take the place of their Fight buttons; a tap opens it.
  // The same in every building and above the other tabs. A hurt hero reads that first where monsters are.
  let opened = $state('');
  const beasts = $derived(game.monsters.some((m) => m.zone_id === c.location));
  // What is done on another page counts too, but not on the isle: a castaway sees every button of the story.
  const page = $derived(!!s?.act?.tab && s.act.tab !== (tab || 'adventure') && (strip || s.act.tab !== 'city'));
  const elsewhere = $derived(strip ? !!s?.target || page : (!there || (page && !!c.side)) && !trail.to && (!care || (care.kind === 'rest' && !beasts)));
  // v0.42.1: on a PC as well, with its button in the line. A fight right here is one line too: the monster under it has the gold button. Below level 5 the
  // card stays: it is how a new hero learns to fight.
  const below = $derived(!screen.phone && there && !!s?.act?.fight && beasts && !care && !trail.to && c.level >= 5);
  // On a phone a castaway reads the whole sentence (one line cuts it there, and it is the story); only beside monsters does it fold for them too.
  const short = $derived(brief && (screen.phone || !strip) && ((elsewhere && (!!c.side || beasts || !screen.phone)) || below) && opened !== s?.key);
  // On foot over the long roads: the post up to its last level, then the price of a horse.
  $effect(() => { if (c.side && !game.me?.mount && c.level >= POST_LEVEL - 2) void loadMounts(); });
  const note = $derived(!there && !trail.to && !strip && !after ? roadNote(s?.target?.zone) : '');
  function fold(v: boolean) {
    opened = v ? '' : (s?.key ?? '');
    folded = v;
    store.set('tv-next-fold', v ? '1' : '0');
  }
</script>

{#if s && (folded || short) && !after && !strip && !screen.phone}
  <div class="one">
    <OneLine tone="accent">
      <span class="muted">Next</span>{' '}<strong>{s.title}</strong>{#if s.progress}{' '}<span class="pr">{s.progress.n}/{s.progress.of}</span>{/if}{#if points.length && s.key !== 'points'}{' '}<span class="muted">· {points[0].label}</span>{/if}
      {#snippet act()}
        <EmberSign />
        {#if trail.to}<button class="link small" onclick={leaveTrail} title="You finish this leg and stop there">Stop there</button>
        {:else if moving || c.action || c.auto_monster || game.me?.battle || care?.kind === 'dark'}
          <!-- On the way, at work or in a fight there is nothing to press; the open card says more. -->
        {:else if !there && s.target && secs !== null}<button disabled={game.busy} onclick={() => goTo(s.target!)} title="Take me there: {placeName(s.target)}">🚶 Go{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {:else if there && s.act && !s.act.fight && !onTab}<button class="cut" disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>{/if}
        <button class="more" onclick={() => fold(false)} aria-expanded="false" aria-label="Show the whole step" title="Show the whole step">▾</button>
      {/snippet}
    </OneLine>
  </div>
{:else if s && (folded || short) && !after}
  <button class="next line" onclick={() => fold(false)} aria-expanded="false">
    <span aria-hidden="true">{s.icon}</span><span class="lt"><span class="muted">Next step:</span> {s.title}</span>{#if !strip}<EmberSign flat />{/if}<span class="chev" aria-hidden="true">▾</span>
  </button>
{:else if s}
  <section class="next" class:strip aria-label="Next step">
    <div class="what">
      <span class="ic" aria-hidden="true">{s.icon}</span>
      <div class="tx">{#if !strip && !after}<EmberSign />{/if}
        <div class="t"><strong>{s.title}</strong>{#if s.progress}{' '}<span class="pr">{s.progress.n}/{s.progress.of}</span>{/if}</div>
        {#if (!strip && !after) || onTab}<div class="small muted">{s.text}</div>
          {#if s.tips?.length}<ul class="tips small">{#each s.tips as t}<li>{t}</li>{/each}</ul>{/if}{/if}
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
      {:else if c.auto_monster && !(there && !s.act?.fight)}
        <span class="small muted">Auto-Battle is running.</span>
        <button class="small" disabled={game.busy} onclick={() => void stopAuto()}>Stop it</button>
      {:else if care?.kind === 'dark'}
        <!-- v0.40.9: "rest a minute" at night, out in the dark, was the way to die. -->
        <span class="small warn wide">You are hurt ({Math.round((100 * hp.hp) / hp.max)}% HP), and the dark lets no wound close here. {#if bandages}Use a bandage or go back to town.{:else}Go back to town.{/if}</span>
        {#if bandages}<button class="primary" disabled={stuck} onclick={() => (game.pouchOpen = true)}>🩹 Use a bandage</button>{/if}
        {#if home}<button class:primary={!bandages} disabled={stuck} onclick={() => goTo(home)}>🏘 Back to {placeName(home)}{homeSecs ? ` · ${fmtDur(homeSecs)}` : ''}</button>{/if}
      {:else if care?.kind === 'rest'}
        <span class="small warn wide">You are hurt ({Math.round((100 * hp.hp) / hp.max)}% HP). Rest here, about {plural(minutes, 'minute', 'minutes')}: wounds close by themselves.</span>
        <button class="small" onclick={() => (game.pouchOpen = true)}>🩹 Tend wounds</button>
        {#if !there && s.target}<button class="small" disabled={stuck} onclick={() => goTo(s.target!)}>Go anyway{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {:else if s.act && !onTab}<button class="small" disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>{/if}
      {:else if !there && s.target && secs === null && !moving}
        <span class="small muted">{placeName(s.target)}: no road leads there from here.</span>
      {:else if !there && s.target}
        <button class="primary" disabled={stuck} onclick={() => goTo(s.target!)}>🚶 Take me there{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {#if moving}<span class="small muted">You are on the move.</span>{:else if why}<span class="small muted">{why}</span>{:else if strip || after || !s.target.talk}<span class="small muted">{placeName(s.target)}</span>{/if}
      {:else if s.act && !onTab}
        <button class="primary" disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>
        {#if why && s.act.disabled}<span class="small muted">{why}</span>{/if}
      {/if}
      {#if !strip && !after && !trail.to && !care}
        {#each s.alts ?? [] as a, i (i)}<button class="small" disabled={a.disabled} onclick={a.run}>{a.label}</button>{/each}
      {/if}
    </div>
    {#if note}<div class="small muted">{note}</div>{/if}
    {#if !strip && !after && points.length && s.key !== 'points'}
      <div class="row pts small"><span class="muted">To spend:</span>{#each points as a}<button class="link small" onclick={a.run}>{a.label}</button>{/each}</div>
    {/if}
  </section>
{/if}

<style>
  .next { border: 1px solid color-mix(in srgb, var(--accent) 50%, transparent); border-left: 4px solid var(--accent); background: color-mix(in srgb, var(--accent) 8%, var(--panel));
    border-radius: 10px; padding: 0.5rem 0.65rem; margin: 0.4rem 0 0.75rem; display: grid; gap: 0.45rem; }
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
  .wide { flex: 1 1 100%; }
  .tips { margin: 0.2rem 0 0; padding-left: 1.1rem; }
  .do { align-items: center; flex-wrap: wrap; }
  .next.strip { grid-template-columns: minmax(0, 1fr) auto; align-items: center; margin: 0 0 0.75rem; }
  .one { margin: 0.4rem 0 0.2rem; }
  .one .more { color: var(--accent); min-width: 32px; padding: 0; }
  .one .cut { max-width: 12rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .next.line { display: flex; align-items: center; gap: 0.5rem; width: 100%; text-align: left; min-height: 2.3rem; padding: 0.25rem 0.6rem; color: var(--text); }
  .line .lt { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.9rem; }
  @media (max-width: 860px) {
    .next.strip { grid-template-columns: minmax(0, 1fr); }
    .do > button.primary { flex: 1 1 auto; }
  }
</style>
