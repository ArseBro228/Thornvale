<script lang="ts">
  // v0.34.2: "what now?" for a new hero. One card with the next thing to do in the story and one button that does it or
  // leads the way there (lib/nextstep.svelte.ts). It took the place of the First steps list, which only described the way.
  // `strip`: one line for the other tabs.
  // v0.43.5 `foot`: it stands at the bottom of a panel or a screen, never between a player and the things they came to tap.
  import { store } from '../lib/store';
  import { keepCourt } from '../lib/court.svelte';
  import { game, heroHp, serverNow, stopAuto, withMe } from '../lib/game.svelte';
  import { city, loadMounts, questsFor } from '../lib/city.svelte';
  import { screen } from '../lib/screen.svelte';
  import { sky } from '../lib/clime.svelte';
  import { isReady } from '../lib/fightend';
  import { heldBy } from '../lib/held';
  import { atTarget, bleeding, goTo, hearthTarget, leaveTrail, loadMet, nextStep, noteResult, placeName, roadNote, secondsTo, trail, unspent } from '../lib/nextstep.svelte';
  import { fmtDur, plural } from '../lib/i18n/index.svelte';
  import { POST_LEVEL } from '../lib/types';
  import EmberSign from './EmberSign.svelte';
  import OneLine from './OneLine.svelte';

  let { strip = false, tab = '', brief = false, foot = false, quiet = false }: { strip?: boolean; /** the open tab, for the strip */ tab?: string; /** what is beside it matters more (a building, monsters, another tab): a step that leads elsewhere takes one line */ brief?: boolean; /** at the bottom: on a phone one line until somebody opens it, unless a hurt hero must read something */ foot?: boolean; /** no gold button: another place is looked at, and its "Walk here" is the one to see */ quiet?: boolean } = $props();

  const c = $derived(game.me!.character);
  $effect.pre(() => { void c.id; loadMet(); });
  $effect(() => noteResult(game.lastBattle));
  const s = $derived(nextStep());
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

  const points = $derived(s?.key === 'points' ? [] : unspent(s?.key));

  let folded = $state(store.get('tv-next-fold') === '1');
  // v0.41.0: in every building, among monsters and above the other tabs a step that leads elsewhere takes one line; ▾ opens it. A hurt hero reads that first
  // where monsters are. A castaway on a phone keeps the whole card, it is the story: it scrolls with the place (AreaPanel).
  let opened = $state('');
  const here = $derived(game.monsters.filter((m) => m.zone_id === c.location));
  // What is done on another page counts too, but not on the isle: a castaway sees every button of the story.
  const page = $derived(!!s?.act?.tab && s.act.tab !== (tab || 'adventure') && (strip || s.act.tab !== 'city'));
  const elsewhere = $derived(strip ? !!s?.target || page : (!there || (page && !!c.side)) && !trail.to && (!care || (care.kind === 'rest' && !here.length)));
  // v0.42.1: a fight right here is one line too: the monster under it has the gold button. Below level 5 the card stays: it is how a new hero learns to fight.
  const below = $derived(!strip && there && !!s?.act?.fight && here.length > 0 && !care && !trail.to && c.level >= 5);
  /** v0.42.5: on a phone the list with the button needs the room: one line says what to do in it. */
  const listed = $derived(!strip && screen.phone && there && !!s?.inList);
  const pinned = $derived(foot && screen.phone && !(care && !quiet));
  const short = $derived((pinned || (brief && (screen.phone || !strip) && ((elsewhere && (!!c.side || !screen.phone)) || below || listed))) && opened !== s?.key);
  /** Gold is the story, and there is one gold button on a screen: the one in this line, unless a quest asks for a monster that stands here, the party stands here with its leader, or the building has its own (app.css, `.step-of-place`). */
  const lead = $derived(!strip && !quiet && (!c.side || isReady(s?.key) || (here.length > 0 && !withMe() && !here.some((m) => questsFor(m).length))));
  // On foot over the long roads: the post up to its last level, then the price of a horse.
  $effect(() => { if (c.side && !game.me?.mount && c.level >= POST_LEVEL - 2) void loadMounts(); });
  const note = $derived(!there && !trail.to && !strip ? roadNote(s?.target?.zone) : '');
  function fold(v: boolean) {
    opened = v ? '' : (s?.key ?? '');
    folded = v;
    store.set('tv-next-fold', v ? '1' : '0');
  }
</script>

{#if s && (folded || short)}
  <div class="one" class:strip class:foot>
    <OneLine tone="accent">
      {#if screen.phone}<span aria-hidden="true">{s.icon}{' '}</span><span class="sr">Next step:</span>{:else}<span class="muted">Next</span>{/if}{' '}<strong>{listed ? s.inList : s.title}</strong>{#if s.progress}{' '}<span class="pr">{s.progress.n}/{s.progress.of}</span>{/if}{#if points.length && !screen.phone}{' '}<span class="muted">· {points[0].label}</span>{/if}
      {#snippet act()}
        {#if trail.to}<button class="link small" onclick={leaveTrail} title="You finish this leg and stop there">Stop there</button>
        {:else if moving || c.action || c.auto_monster || game.me?.battle || care?.kind === 'dark'}
          <!-- On the way, at work or in a fight there is nothing to press; the open card says more. -->
        {:else if !there && s.target && secs !== null}<button class:primary={lead} disabled={game.busy} onclick={() => goTo(s.target!)} title="Take me there: {placeName(s.target)}">🚶 Go{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {:else if there && s.act && (strip || !s.act.fight) && !onTab}<button class="cut" class:primary={lead} disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run} aria-label={s.act.label}>{s.act.tab ? 'Open' : s.act.label}</button>{/if}
        <button class="more" onclick={() => fold(false)} aria-expanded="false" aria-label="Show the whole step" title="Show the whole step">▾</button>
      {/snippet}
    </OneLine>
  </div>
{:else if s}
  <section class="next" class:strip class:foot aria-label="Next step">
    <div class="what">
      <span class="ic" aria-hidden="true">{s.icon}</span>
      <div class="tx">{#if !strip}<EmberSign />{/if}
        <div class="t"><strong>{s.title}</strong>{#if s.progress}{' '}<span class="pr">{s.progress.n}/{s.progress.of}</span>{/if}</div>
        {#if !strip || onTab}<div class="small muted">{s.text}{s.inList ? ` ${s.inList}` : ''}</div>
          {#if s.tips?.length}<ul class="tips small">{#each s.tips as t}<li>{t}</li>{/each}</ul>{/if}{/if}
      </div>
      <button class="link chev" onclick={() => fold(true)} aria-label="Fold the next step" title="Fold">▴</button>
    </div>
    <div class="row do" class:none={onTab}>
      {#if trail.to}
        <span class="small good">🚶 On the way to {placeName(trail.to)}…</span>
        <button class="link small" onclick={leaveTrail} title="You finish this leg and stop there">Stop there</button>
      {:else if c.auto_monster && !(there && !s.act?.fight)}
        <span class="small muted">Auto-Battle is running.</span>
        <button class="small" disabled={game.busy} onclick={() => void stopAuto()}>Stop it</button>
      {:else if care?.kind === 'dark'}
        <!-- v0.40.9: "rest a minute" at night, out in the dark, was the way to die. -->
        <span class="small warn wide">You are hurt ({Math.round((100 * hp.hp) / hp.max)}% HP), and the dark lets no wound close here. {#if bandages}Use a bandage or go back to town.{:else}Go back to town.{/if}</span>
        {#if bandages}<button class:primary={!quiet} disabled={stuck} onclick={() => (game.pouchOpen = true)}>🩹 Use a bandage</button>{/if}
        {#if home}<button class:primary={!bandages && !quiet} disabled={stuck} onclick={() => goTo(home)}>🏘 Back to {placeName(home)}{homeSecs ? ` · ${fmtDur(homeSecs)}` : ''}</button>{/if}
      {:else if care?.kind === 'rest'}
        <span class="small warn wide">You are hurt ({Math.round((100 * hp.hp) / hp.max)}% HP). Rest here, about {plural(minutes, 'minute', 'minutes')}: wounds close by themselves.</span>
        <button class="small" class:primary={bandages > 0 && !quiet} onclick={() => (game.pouchOpen = true)}>🩹 Tend wounds</button>
        {#if !there && s.target}<button class="small" disabled={stuck} onclick={() => goTo(s.target!)}>Go anyway{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {:else if s.act && !onTab}<button class="small" disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>{/if}
      {:else if !there && s.target && secs === null && !moving}
        <span class="small muted">{placeName(s.target)}: no road leads there from here.</span>
      {:else if !there && s.target}
        <button class:primary={!quiet} disabled={stuck} onclick={() => goTo(s.target!)}>🚶 Take me there{secs ? ` · ${fmtDur(secs)}` : ''}</button>
        {#if moving}<span class="small muted">You are on the move.</span>{:else if why}<span class="small muted">{why}</span>{:else if strip || !s.target.talk}<span class="small muted">{placeName(s.target)}</span>{/if}
      {:else if s.act && !onTab}
        <button class:primary={!quiet} disabled={s.act.disabled || hp.hp < 1} onclick={s.act.run}>{s.act.label}</button>
        {#if why && s.act.disabled}<span class="small muted">{why}</span>{/if}
      {/if}
      {#if !strip && !trail.to && !care}
        {#each s.alts ?? [] as a, i (i)}<button class="small" disabled={a.disabled} onclick={a.run}>{a.label}</button>{/each}
      {/if}
    </div>
    {#if note}<div class="small muted">{note}</div>{/if}
    {#if !strip && points.length}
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
  /* v0.43.5 fix: the buttons' side takes half at most. As `auto` a hurt hero's long warning took it all, and the title wrapped letter by letter. */
  .next.strip { grid-template-columns: minmax(0, 1fr) fit-content(50%); align-items: center; margin: 0 0 0.75rem; }
  .one { margin: 0.4rem 0 0.2rem; }
  .one.strip { margin: 0 0 0.75rem; }
  .next.foot, .one.foot { margin: 0; }
  .one:not(.strip) :global(.ol p) { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; white-space: normal; }   /* the panel of a place is narrow on a PC too: two lines, or the step has no name */
  .one .more { color: var(--accent); min-width: 32px; padding: 0; }
  .one .cut { max-width: 12rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  @media (max-width: 860px) {
    .next.strip { grid-template-columns: minmax(0, 1fr); }
    .do > button.primary { flex: 1 1 auto; }
    .one .cut { max-width: 9rem; }
    .one .more { min-width: 40px; }
  }
</style>
