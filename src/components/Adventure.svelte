<script lang="ts">
  import { tick } from 'svelte';
  import { adrift, holdFocus } from '../lib/modal';
  import { visit } from '../lib/store';
  import { lazy } from '../lib/lazy';
  import { screen } from '../lib/screen.svelte';
  import { __t, fmtDur, i18n } from '../lib/i18n/index.svelte';
  import { cancelTravel, continueRoute, stopRoute, game, loadBattles, serverNow, stopAuto } from '../lib/game.svelte';
  import { PARTY_MAX, type Battle } from '../lib/types';
  import { callForHelp } from '../lib/social.svelte';
  import { autoCurrent, autoS, loadAutoSessions, showLatestUnseen, welcomeBack } from '../lib/auto.svelte';
  import AutoDrops from './AutoDrops.svelte';
  const Fight = lazy('Fight');
  import BattleLog from './BattleLog.svelte';
  import WorldMap from './WorldMap.svelte';
  import RunBar from './RunBar.svelte';

  /** Shows how the level gap changes XP, e.g. " · 40% XP" or " · +16% XP". */

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const here = $derived(game.zones.find((z) => z.id === c.location));

  // v0.11.6: when a fight ends, go back to the top of the page (the result sits there) instead of
  // staying at the bottom where the fight buttons were.
  const fighting = $derived(!!me.battle && me.battle.status === 'active');
  let wasFighting = false;
  $effect(() => {
    const f = fighting;
    if (wasFighting && !f) {
      requestAnimationFrame(() => {
        document.querySelector('main')?.scrollTo({ top: 0 });
        window.scrollTo({ top: 0 });
      });
    }
    wasFighting = f;
  });
  const zoneName = (id: string | null) => game.zones.find((z) => z.id === id)?.name ?? '???';

  // --- Timers (travel and auto search) --------------------------------------
  const startedAt = $derived(c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  const endsAt = $derived(
    (c.action === 'hunt' || c.action === 'travel' || c.action === 'gather') && c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0,
  );
  const left = $derived(Math.max(0, Math.ceil((endsAt - now) / 1000)));

  // v0.13.1: timers that run out are resolved by the global ticker (lib/ticker.svelte.ts) on every tab.

  // --- Map ------------------------------------------------------------------
  // --- Two scales (v0.4.1): the land you are in, and the world map above it ---
  const land = $derived(game.regions.find((r) => r.id === here?.region));
  const journeyTo = $derived(
    c.action === 'travel' && land ? game.regions.find((r) => r.id === game.zones.find((z) => z.id === c.action_zone)?.region && r.id !== land.id) : undefined,
  );

  // --- Auto-combat ----------------------------------------------------------
  const autoMonster = $derived(game.monsters.find((m) => m.id === c.auto_monster));
  let lastAuto = $state<Battle | null>(null);
  let showAutoLog = $state(false);
  // v0.31.1: keyed on the values (see App.svelte): once per new fight, not once per sync.
  const autoKey = $derived(c.auto_monster ? `${c.auto_monster}|${c.action_started_at}` : null);
  const autoAsk = $derived(me.tally ? null : autoKey);      // v0.41.6: the tally comes with the hero (an older server has to be asked)
  $effect(() => { if (autoAsk) void loadAutoSessions(); });
  // v0.41.6: the last fight itself, line by line, only while somebody reads it (it came with every fight).
  $effect(() => {
    if (autoKey && showAutoLog) void loadBattles(1).then((b) => (lastAuto = b[0]?.mode === 'auto' ? b[0] : null));
  });
  // v0.13.0: when a session ends (here or while away), show what it brought in.
  let wasAuto: string | null | undefined = undefined;
  const autoNow = $derived(c.auto_monster);
  $effect(() => {
    const now = autoNow;
    if (wasAuto === undefined || (wasAuto && now !== wasAuto)) void (wasAuto === undefined ? welcomeBack() : loadAutoSessions().then(() => showLatestUnseen()));
    wasAuto = now;
  });
  const autoTally = $derived.by(() => {
    const s = autoCurrent();
    return s ? { fights: s.fights, won: s.won, xp: s.xp, gold: s.gold, items: s.items } : { fights: 0, won: 0, xp: 0, gold: 0, items: [] };
  });

  // --- History --------------------------------------------------------------
  const fmtSecs = (s: number) => fmtDur(s);
  // v0.12.6: the fight window can be tucked away to look at the map; a new fight always opens it.
  let fightHidden = $state(false);
  $effect(() => {
    void me.battle?.id;
    void game.fightShow; // v0.18.2: the status line brings the fight back
    fightHidden = false;
  });
  /** Escape and Back: the fight waits behind its button on the map, the result is put away. */
  let pill = $state<HTMLButtonElement>();
  const away = () => {
    if (!me.battle) { game.lastBattle = null; return; }
    fightHidden = true;
    void tick().then(() => { if (adrift()) pill?.focus({ preventScroll: true }); });   // the button that opened the fight is off while it lasts
  };
  // v0.12.8: Call for help (once per fight; others in the area can join from "Here now").
  let helpAsked = $state<number | null>(Number(visit.get('tv-help')) || null);   // v0.40.3: also after a reload
  const canCall = $derived(
    !!me.battle && me.battle.status === 'active' && me.battle.mode === 'manual' && helpAsked !== me.battle.id &&
      (game.party?.fight?.heroes.length ?? 1) < PARTY_MAX &&
      !(me.battle as { settlement_id?: number | null }).settlement_id && !c.location.startsWith('sea_') && !(me.battle.ambush && !!(me.character as { road_from?: string | null }).road_from),
  );
  const brief = $derived(screen.phone && i18n.lang !== 'en');   // a longer language takes shorter words on a phone
  async function askHelp() {
    const id = me.battle?.id ?? null;
    if (await callForHelp()) { helpAsked = id; visit.set('tv-help', String(id)); }
  }
</script>

<!-- v0.12.6: the unified map is the whole Adventure screen. Fights open in a window over it. -->
<div class="adventure">
  <WorldMap>
    {#snippet overlay()}
      {#if screen.phone && (c.action === 'travel' || autoMonster)}
        <!-- v0.22.17: on phones the status line of the hero bar shows this and opens the same controls. -->
      {:else if c.action === 'travel'}
        <!-- v0.13.0: one slim strip instead of two cards, so the map stays visible on a phone. -->
        <div class="panel float strip">
          <div class="srow">
            <span class="ico">{journeyTo ? '🧭' : '🚶'}</span>
            <span class="ttl">{#if journeyTo}{journeyTo.name}{:else}{zoneName(c.action_zone)}{/if}</span>
            <span class="tm">{fmtSecs(left)}</span>
            <button class="link small" disabled={game.busy} onclick={cancelTravel} title="Turn back">↩ Back</button>
          </div>
          <RunBar from={startedAt} to={endsAt} high={4} />
          {#if c.route?.length}
            <div class="srow tiny">
              <span class="ttl muted">then {c.route.map((id) => game.regions.find((r) => r.id === id)?.name ?? id).join(' → ')}</span>
              <button class="link small" disabled={game.busy} onclick={stopRoute}>Stop there</button>
            </div>
          {/if}
        </div>
      {:else if !c.action && !c.auto_monster && c.route?.length}
        <div class="panel float strip">
          <div class="srow">
            <span class="ttl small">Route interrupted: {c.route.map((id) => game.regions.find((r) => r.id === id)?.name ?? id).join(' → ')}</span>
          </div>
          <div class="srow">
            <button class="primary small" disabled={game.busy} onclick={continueRoute}>Continue</button>
            <button class="small" disabled={game.busy} onclick={stopRoute}>Forget it</button>
          </div>
        </div>
      {/if}
      {#if autoMonster && !screen.phone}
        <div class="panel float strip">
          <div class="srow">
            <span class="ico">⟳</span>
            <span class="ttl"><strong class="good">Auto</strong> vs {autoMonster.name}</span>
            {#if c.action === 'hunt'}<span class="tm" title="Next fight in">{fmtSecs(left)}</span>{/if}
            <button class="small" disabled={game.busy} onclick={stopAuto}>■ Stop</button>
          </div>
          {#if c.action === 'hunt'}<RunBar from={startedAt} to={endsAt} high={4} />{/if}
          {#if autoTally.fights}
            <div class="srow tiny">
              <span class="ttl muted">{autoTally.won}/{autoTally.fights} won · +{autoTally.xp.toLocaleString()} XP · +{autoTally.gold.toLocaleString()} gold{autoTally.items.length ? ` · ${autoTally.items.length} drops` : ''}</span>
              <button class="link small" onclick={() => (autoS.showing = autoCurrent())}>summary</button>
              <button class="link small" onclick={() => (showAutoLog = !showAutoLog)}>{__t(showAutoLog ? 'hide log' : 'log')}</button>
            </div>
          {/if}
          {#if autoTally.items.length}<div class="srow drops"><AutoDrops items={autoTally.items} /></div>{/if}
          {#if showAutoLog && lastAuto}<BattleLog lines={lastAuto.log} foe={lastAuto.monster_name} />{/if}
        </div>
      {/if}
    {/snippet}
  </WorldMap>
</div>

<!-- The bar over the fight on a phone, beside the turn on a PC. -->
{#snippet tools()}{#if canCall}<button class="small" disabled={game.busy} onclick={askHelp} title="Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.">{brief ? __t('📣 Get help') : __t('📣 Call for help')}</button>{:else if helpAsked === me.battle?.id}<span class="small muted">{screen.phone ? __t('📣 Help called') : __t('📣 Help called: heroes here can join')}</span>{/if}<button class="small" onclick={() => (fightHidden = true)} title="Look at the map; the fight waits for you">{brief ? __t('▁ Map') : __t('▁ Hide to map')}</button>{/snippet}

{#if (me.battle || (game.lastBattle && game.lastBattle.mode === 'manual')) && !fightHidden}
  <div class="fight-backdrop" role="presentation">
    <div class="fight-window" role="dialog" aria-label="Fight" tabindex="-1" {@attach holdFocus}>
      {#if me.battle && screen.phone}<div class="fight-bar">{@render tools()}</div>{/if}
      {#if me.battle}<Fight battle={me.battle} onaway={away} tools={screen.phone ? undefined : tools} />{:else if game.lastBattle}<Fight battle={game.lastBattle} onaway={away} />{/if}
    </div>
  </div>
{/if}
{#if me.battle && fightHidden}
  <button class="fight-pill" bind:this={pill} onclick={() => (fightHidden = false)}>⚔ Back to the fight: {me.battle.monster_name}</button>
{/if}

<style>
  .adventure { height: 100%; min-height: 0; }
  .strip { display: flex; flex-direction: column; gap: 0.25rem; padding: 0.4rem 0.6rem; }
  .srow { display: flex; align-items: center; gap: 0.45rem; min-width: 0; }
  .srow .ttl { flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; font-size: 0.88rem; }
  .srow .tm { flex: none; font-variant-numeric: tabular-nums; font-size: 0.85rem; }
  .srow.tiny .ttl { font-size: max(0.76rem, var(--fs-min)); }
  .srow button { flex: none; min-height: 0; }
  .drops { gap: 0.25rem; flex-wrap: wrap; }
  .fight-backdrop { position: fixed; inset: 0; z-index: 24; background: rgba(8, 7, 5, 0.62); display: grid; place-items: center; padding: 1rem; }
  .fight-window { width: min(800px, 100%); max-height: calc(100dvh - 2rem); overflow-y: auto; position: relative; }
  .fight-window :global(.fight) { box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }
  @media (min-width: 1100px) { .fight-window { width: min(1280px, 94vw); } }   /* v0.40.8: the log stands beside the fight */
  .fight-pill { position: fixed; left: 50%; transform: translateX(-50%); bottom: 1rem; z-index: 22; border-color: var(--accent); color: var(--accent);
    background: var(--panel-2); border-radius: 999px; padding: 0.5rem 1rem; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.55); }
  /* v0.22.17: on phones the fight is the whole screen: its bar on top, the foe, the log in the middle (it takes the room
     that is left and scrolls by itself) and your bars and buttons at the bottom, always in reach. */
  @media (max-width: 860px) {
    .fight-pill { bottom: calc(4.6rem + env(safe-area-inset-bottom)); }   /* above the tab bar, as the one of the sea battle */
    .fight-backdrop { padding: 0; place-items: stretch; background: var(--bg); }
    .fight-window { width: 100%; height: 100dvh; max-height: none; display: flex; flex-direction: column; overflow: hidden; padding-inline: var(--notch-l) var(--notch-r); }
    .fight-bar { display: flex; justify-content: flex-end; align-items: center; gap: 0.5rem; padding: calc(0.35rem + env(safe-area-inset-top)) 0.6rem 0.35rem; background: var(--panel); border-bottom: 1px solid var(--line); min-height: calc(2.9rem / var(--fs-scale)); }
    .fight-bar button { min-height: calc(2.2rem / var(--fs-scale)); padding-block: 0.3rem; font-size: calc(1rem / var(--fs-scale)); }
    .fight-window :global(.fight) { flex: 1; min-height: 0; overflow-y: auto; border: 0; border-radius: 0; box-shadow: none; padding: 0.7rem 0.75rem calc(0.7rem + env(safe-area-inset-bottom)); }
  }
</style>
