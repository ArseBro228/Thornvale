<script lang="ts">
  // The Day's Embers: the first thing on the Quests tab. How far the day is, the quickest deeds that are left, and the chest of the week.
  // It stays calm: three deeds and no more until somebody asks for all of them, none when the ember burns, and nothing is gold but the button
  // of a full chest. v0.43.0: one line (the flames, the nearest deed, its button), so that the quests begin right under it. A tap opens the panel, and
  // it stays as it was left; until somebody opened it for the first time, the line says what the embers are.
  import { untrack } from 'svelte';
  import Flame from './Flame.svelte';
  import Info from './Info.svelte';
  import OneLine from './OneLine.svelte';
  import { store } from '../lib/store';
  import { city } from '../lib/city.svelte';
  import { DEEDS, laterOn } from '../lib/deeds';
  import { emberView } from '../lib/embers';
  import { openChest, waysOpen, type ChestFind, type Way } from '../lib/embers.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, dateLocale, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { atTarget, goTo, placeName } from '../lib/nextstep.svelte';
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import { MAX_LEVEL } from '../lib/types';

  const me = $derived(game.me!), c = $derived(me.character), e = $derived(me.embers!);
  const now = $derived(serverNow());     // it moves with every minute
  const v = $derived(emberView(e, now));

  // The ways are worked out again when the hero stands somewhere else or has done something, not with every answer of the server.
  const key = $derived(v.lit ? '' : [v.done, c.location, c.city_spot, c.action, c.level, me.perk_points > 0, city.spots.length, city.state?.quests.length].join('|'));
  const ways = $derived.by(() => (key ? untrack(() => waysOpen(v.done)) : []));
  const KEY = 'tv-embers';
  let open = $state(store.get(KEY) === '1');
  const fresh = store.get(KEY) === null;
  function fold(v: boolean) { open = v; store.set(KEY, v ? '1' : '0'); }
  let all = $state(false);
  const did = $derived(DEEDS.filter((d) => v.done & d.bit));
  const stuck = $derived(game.busy || !!c.action || !!c.auto_monster || !!me.battle);
  const here = (w: Way) => !!w.target && atTarget(w.target);
  /** "Bounty board, Hearthmoor · 4m" */
  const where = (w: Way) => {
    if (!w.target) return '';
    if (here(w)) return __t('you are here');
    const place = placeName(w.target), town = w.target.spot && w.target.zone !== c.location ? `, ${placeName({ zone: w.target.zone })}` : '';
    return `${place}${town}${Number.isFinite(w.secs) ? ` · ${fmtDur(w.secs >= 60 ? Math.round(w.secs / 60) * 60 : w.secs)}` : ''}`;
  };
  const go = (w: Way) => { if (w.open) w.open(); else if (here(w)) game.wantTab = 'adventure'; else if (w.target) goTo(w.target); };

  let found = $state.raw<ChestFind | null>(null);
  async function unlock() { found = (await openChest()) ?? found; if (found) open = true; }

  const inside = (x: ChestFind) => [__t('{0} gold', [num(x.gold)]), __t('{0} XP', [num(x.xp)]), x.item, x.cipher > 0 && __t('a Guild Cipher')].filter(Boolean).join(', ');
  const pay = $derived(__t('{0} gold and {1} XP', [num(e.pay[0]), num(e.pay[1])]));
  const chest = $derived(__t('{0} gold, {1} XP, a piece for your level and a Guild Cipher', [num(e.chest[0]), num(e.chest[1])]));
  // Monday to Sunday as the player's language writes them; 1 January 2024 was a Monday.
  const names = Array.from({ length: 7 }, (_, i) => new Date(Date.UTC(2024, 0, 1 + i)).toLocaleDateString(dateLocale(), { weekday: 'short', timeZone: 'UTC' }));
  const hour = (at: number, day = false) => new Date(at).toLocaleString(dateLocale(), { ...(day ? { weekday: 'long' } : {}), hour: 'numeric', minute: '2-digit' });
  const night = $derived(city.state?.king ? Date.parse(city.state.king.starts_at) : undefined);
  const later = $derived(laterOn(now, { day: v.lit ? Date.parse(e.day_ends) : undefined, night, sea: c.level >= MAX_LEVEL }).map((x) =>
    x.what === 'deeds' ? __t('new deeds in {0}', [fmtDur(Math.ceil((x.at - now) / 60_000) * 60)])
    : x.what === 'king' ? __t("the King's Night, {0}", [hour(x.at, x.at - now > 72_000_000)]) : __t('the Leviathan, {0}', [hour(x.at)])));
</script>

{#snippet flames(size: number)}<span class="three" role="img" aria-label={__t('{0} of {1} deeds', [v.n, v.need])}>{#each { length: v.need }, i (i)}<Flame lit={i < v.n} {size} />{/each}</span>{/snippet}

{#if !open}
  <OneLine tone={v.waits ? 'good' : v.lit ? 'line' : 'accent'}>
    {@render flames(18)} <strong>The Day's Embers</strong>
    <span class="muted">{#if v.waits}The hearth chest is full.{:else if v.lit}Ember lit. Tomorrow brings a new one.{:else if fresh && !v.n}{#if screen.phone}{pay}{:else}Three deeds: {pay}.{/if}{:else if ways.length}{__t('Next: {0}', [ways[0].deed.name])}{#if where(ways[0])}{' '}· {where(ways[0])}{/if}{/if}</span>
    {#snippet act()}
      {#if v.waits}<button class="primary" disabled={game.busy} onclick={() => void unlock()}>Open the hearth chest</button>
      {:else if ways.length && (ways[0].open || ways[0].target)}<button disabled={!ways[0].open && !here(ways[0]) && stuck} onclick={() => go(ways[0])} aria-label={__t('Go: {0}', [ways[0].deed.name])}>Go</button>{/if}
      <button class="more" onclick={() => fold(true)} aria-expanded="false" aria-label="Show all of the Day's Embers" title="Show all of the Day's Embers">▾</button>
    {/snippet}
  </OneLine>
{:else}
<section class="panel em">
  <div class="hd">
    <h4>The Day's Embers<Info>There are ten kinds of deeds, and each counts once a day. Any three light the ember of the day: {pay}. Five embers in a week open the hearth chest: {chest}. A day you miss costs you nothing. A new day begins at {hour(Date.parse(e.day_ends))} on your clock, and every Monday a new week.</Info></h4>
    <span class="end">{@render flames(24)}<button class="link chev" onclick={() => fold(false)} aria-expanded="true" aria-label="Fold the Day's Embers" title="Fold">▴</button></span>
  </div>

  {#if v.lit}
    <p>Ember lit. Tomorrow brings a new one.</p>
  {:else if v.n}
    <p>{plural(v.need - v.n, 'more deed lights the ember', 'more deeds light the ember')}: {pay}.</p>
  {:else}
    <p>Three deeds light an ember: {pay}. Five embers in a week open the hearth chest.</p>
  {/if}
  {#if did.length}
    <ul class="did small muted" aria-label={__t('Done today')}>{#each did as d (d.id)}<li><i aria-hidden="true">✓</i> {d.name}</li>{/each}</ul>
  {/if}

  {#if v.waits}
    <div class="chest">
      <p><strong>The hearth chest is full.</strong> <span class="muted">{chest}.</span></p>
      <button class="primary" disabled={game.busy} onclick={() => void unlock()}>Open the hearth chest</button>
    </div>
  {:else if found}
    <p class="good">In the chest: {inside(found)}.</p>
  {/if}

  {#if ways.length}
    <ul class="ways">
      {#each all ? ways : ways.slice(0, 3) as w (w.deed.id)}
        <li>
          <span class="ic" aria-hidden="true">{w.deed.icon}</span>
          <span class="tx">
            <span>{w.deed.name}</span>
            {#if all || !w.target}<span class="small muted">{w.deed.hint}</span>{/if}
            {#if w.target}<span class="small" class:muted={!here(w)} class:good={here(w)}>{where(w)}</span>{/if}
          </span>
          {#if w.open || w.target}<button class="small" disabled={!w.open && !here(w) && stuck} onclick={() => go(w)} aria-label={__t('Go: {0}', [w.deed.name])}>Go</button>{/if}
        </li>
      {/each}
    </ul>
    {#if ways.length > 3}<button class="link small more" aria-expanded={all} onclick={() => (all = !all)}>{all ? 'Only the nearest' : __t('All {0} deeds that are left', [ways.length])}</button>{/if}
  {/if}

  <div class="week">
    <ol aria-label={__t('{0} of {1} embers this week', [v.burning, v.week])}>
      {#each v.days as d, i (i)}<li class={d}><span>{names[i]}</span><Flame lit={d === 'lit'} size={18} /></li>{/each}
    </ol>
    <span class="small muted">{#if v.opened && !v.waits}You opened the hearth chest of this week.{:else}{Math.min(v.burning, v.week)} of {v.week} embers for the hearth chest{/if}</span>
  </div>
  {#if later.length}<p class="small muted">Later: {later.join(' · ')}</p>{/if}
</section>
{/if}

<style>
  .em { display: grid; gap: var(--s-2); grid-template-columns: minmax(0, 1fr); padding: var(--s-3) var(--s-4); }
  p, h4 { margin: 0; }
  h4 { font-size: var(--fs-5); }
  .hd { display: flex; align-items: center; justify-content: space-between; gap: var(--s-2); }
  .three { flex: none; display: inline-flex; gap: var(--s-1); vertical-align: middle; }
  .end { flex: none; display: flex; align-items: center; gap: var(--s-2); }
  .chev { width: var(--h-3); min-height: var(--h-3); padding: 0; color: var(--muted); }
  .chest { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: var(--s-2) var(--s-4); padding: var(--s-2) var(--s-3); border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); border-radius: var(--r-2); background: var(--chosen); }
  .chest p { flex: 1 1 16rem; }
  .ways, .did { list-style: none; margin: 0; padding: 0; }
  .did { display: flex; flex-wrap: wrap; gap: 0 var(--s-3); }
  .did i { color: var(--good); font-style: normal; }
  .ways li { display: grid; grid-template-columns: 1.6rem minmax(0, 1fr) auto; align-items: center; gap: var(--s-2); padding: var(--s-2) 0; border-top: 1px solid var(--line); }
  .ic { text-align: center; }
  .tx { display: grid; min-width: 0; line-height: 1.35; overflow-wrap: anywhere; }
  .ways button { min-width: 4.2rem; }
  .more { justify-self: start; }
  .week { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-2) var(--s-4); padding-top: var(--s-2); border-top: 1px solid var(--line); }
  ol { list-style: none; margin: 0; padding: 0; display: flex; gap: var(--s-3); }
  ol li { display: grid; justify-items: center; font-size: var(--fs-1); color: var(--muted); }
  ol .lit span { color: var(--text); }
  ol .today span { color: var(--accent); font-weight: 600; }
  @media (max-width: 860px) { ol { flex: 1 1 100%; justify-content: space-between; gap: var(--s-1); } }
</style>
