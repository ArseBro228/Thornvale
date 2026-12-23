<script lang="ts">
  import { screen } from '../lib/screen.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  import { __t, U, fmtDur } from '../lib/i18n/index.svelte';
  import {
    cancelTravel,
    gather,
    gatherStop,
    continueRoute,
    stopRoute,
    catchUp,
    game,
    liveHp,
    loadBattles,
    partyFight,
    serverNow,
    startFight,
    stopAuto,
    travel,
  } from '../lib/game.svelte';
  import {
    AUTO_COMBAT_KILLS,
    BOSS_COOLDOWN_MIN,
    DEFAULT_AUTO_STYLE,
    DMG_INFO,
    GATHER_INFO,
    GATHER_PROF,
    PROF_LABEL,
    profLevel,
    TIER_LEVELS,
    mountMul,
    OFFLINE_HOURS,
    resistList,
    PARTY_MAX,
    xpGap,
    type Battle,
    type Monster,
  } from '../lib/types';
  import { questsFor, questZones } from '../lib/city.svelte';
  import { callForHelp } from '../lib/social.svelte';
  import { autoCurrent, autoS, loadAutoSessions, showLatestUnseen } from '../lib/auto.svelte';
  import AutoSummary from './AutoSummary.svelte';
  import AutoDrops from './AutoDrops.svelte';
  import Fight from './Fight.svelte';
  import AutoSetup from './AutoSetup.svelte';
  import BattleLog from './BattleLog.svelte';
  import Party from './Party.svelte';
  import HeroesHere from './HeroesHere.svelte';
  import Ground from './Ground.svelte';
  import City from './City.svelte';
  import WorldMap from './WorldMap.svelte';
  import SiegePanel from './SiegePanel.svelte';
  import SettlementsPanel from './SettlementsPanel.svelte';
  import { settlementsIn } from '../lib/settlement.svelte';
  import { activeSiege } from '../lib/siege.svelte';

  /** Shows how the level gap changes XP, e.g. " · 40% XP" or " · +16% XP". */
  function xpTag(monsterLevel: number): string {
    const g = xpGap(game.me?.character.level ?? 1, monsterLevel);
    if (g === 1) return '';
    return g < 1 ? __t(' · only {0}% XP and gold', [g < 0.1 ? (g * 100).toFixed(1) : Math.round(g * 100)]) : __t(' · +{0}% XP and gold', [Math.round((g - 1) * 100)]);
  }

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
  const progress = $derived(endsAt && startedAt ? Math.min(1, (now - startedAt) / Math.max(1, endsAt - startedAt)) : 0);

  // v0.13.1: timers that run out are resolved by the global ticker (lib/ticker.svelte.ts) on every tab.

  // --- Map ------------------------------------------------------------------
  const exits = $derived(
    game.paths
      .filter((p) => p.a === c.location || p.b === c.location)
      .map((p) => ({ zone: game.zones.find((z) => z.id === (p.a === c.location ? p.b : p.a))!, seconds: p.seconds }))
      .filter((e) => e.zone && sameLand(e.zone.id))
      .sort((x, y) => x.zone.sort - y.zone.sort),
  );
  const travelMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount));
  // --- Two scales (v0.4.1): the land you are in, and the world map above it ---
  const land = $derived(game.regions.find((r) => r.id === here?.region));
  const sameLand = (zoneId: string) => !land || game.zones.find((z) => z.id === zoneId)?.region === land.id;
  const landZones = $derived(game.zones.filter((z) => sameLand(z.id) && !z.settlement));
  const known = $derived(landZones.filter((z) => c.discovered.includes(z.id)));
  const unexplored = $derived(landZones.length - known.length);
  const longRoads = $derived(
    land
      ? game.roads
          .filter((x) => x.a === land.id || x.b === land.id)
          .map((x) => ({ r: game.regions.find((r) => r.id === (x.a === land.id ? x.b : x.a))!, seconds: x.seconds }))
          .filter((x) => x.r)
          .sort((x, y) => x.r.sort - y.r.sort)
      : [],
  );
  const journeyTo = $derived(
    c.action === 'travel' && land ? game.regions.find((r) => r.id === game.zones.find((z) => z.id === c.action_zone)?.region && r.id !== land.id) : undefined,
  );

  // --- Monsters here --------------------------------------------------------
  const here_monsters = $derived(game.monsters.filter((m) => m.zone_id === c.location));
  const normals = $derived(here_monsters.filter((m) => m.kind === 'normal'));
  const bosses = $derived(here_monsters.filter((m) => m.kind === 'boss'));
  const lurkers = $derived(here_monsters.filter((m) => m.kind === 'aggressive'));
  const questZoneSet = $derived(questZones(game.monsters));
  // v0.6.0: no level locks. A place far above you is only a warning (freedom, at your own risk).
  const tooLow = false;
  const danger = $derived(!!here && here.min_level > c.level + 2);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  let setup = $state<Monster | null>(null);

  // --- Party ----------------------------------------------------------------
  const pty = $derived(game.party?.party ?? null);
  const leadsParty = $derived(!!pty && pty.leader_id === c.id);
  const alliesHere = $derived(
    (pty?.members ?? []).filter((m) => m.id !== c.id && m.location === c.location && !m.action && !m.auto && m.hp > 0).length,
  );

  function bossWait(m: Monster): number {
    const last = me.records[m.id]?.last_win_at;
    if (!last) return 0;
    return Math.max(0, Math.ceil((new Date(last).getTime() + BOSS_COOLDOWN_MIN * 60_000 - now) / 60_000));
  }

  // --- Auto-combat ----------------------------------------------------------
  const autoMonster = $derived(game.monsters.find((m) => m.id === c.auto_monster));
  const autoStyle = $derived({ ...DEFAULT_AUTO_STYLE, ...(c.auto_monster ? me.records[c.auto_monster]?.auto_style : {}) });
  let lastAuto = $state<Battle | null>(null);
  let showAutoLog = $state(false);
  // v0.31.1: keyed on the values (see App.svelte): once per new fight, not once per sync.
  const autoKey = $derived(c.auto_monster ? `${c.auto_monster}|${c.action_started_at}` : null);
  $effect(() => {
    if (autoKey) {
      void loadBattles(1).then((b) => (lastAuto = b[0]?.mode === 'auto' ? b[0] : null));
      void loadAutoSessions();
    }
  });
  // v0.13.0: when a session ends (here or while away), show what it brought in.
  let wasAuto: string | null | undefined = undefined;
  const autoNow = $derived(c.auto_monster);
  $effect(() => {
    const now = autoNow;
    if (wasAuto === undefined || (wasAuto && now !== wasAuto)) void loadAutoSessions().then(() => showLatestUnseen());
    wasAuto = now;
  });
  const autoTally = $derived.by(() => {
    const s = autoCurrent();
    return s ? { fights: s.fights, won: s.won, xp: s.xp, gold: s.gold, items: s.items } : { fights: 0, won: 0, xp: 0, gold: 0, items: [] };
  });

  // --- History --------------------------------------------------------------
  let historyOpen = $state(false);
  let history = $state<Battle[]>([]);
  let openId = $state<number | null>(null);
  async function toggleHistory() {
    historyOpen = !historyOpen;
    if (historyOpen) history = await loadBattles();
  }
  const ago = (iso: string) => {
    const s = Math.max(0, Math.round((now - new Date(iso).getTime()) / 1000));
    return __t('{0} ago', [s < 60 ? U(s, 's') : s < 3600 ? U(Math.round(s / 60), 'm') : U(Math.round(s / 3600), 'h')]);
  };
  const fmtSecs = (s: number) => fmtDur(s);
  // v0.12.6: the fight window can be tucked away to look at the map; a new fight always opens it.
  let fightHidden = $state(false);
  $effect(() => {
    void me.battle?.id;
    void game.fightShow; // v0.18.2: the status line brings the fight back
    fightHidden = false;
  });
  // v0.12.8: Call for help (once per fight; others in the area can join from "Here now").
  let helpAsked = $state<number | null>(null);
  const canCall = $derived(
    !!me.battle && me.battle.status === 'active' && me.battle.mode === 'manual' && helpAsked !== me.battle.id &&
      (game.party?.fight?.heroes.length ?? 1) < PARTY_MAX &&
      !(me.battle as { settlement_id?: number | null }).settlement_id && !c.location.startsWith('sea_') && !(me.battle.ambush && !!(me.character as { road_from?: string | null }).road_from),
  );
  async function askHelp() {
    const id = me.battle?.id ?? null;
    if (await callForHelp()) helpAsked = id;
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
          <div class="bar thin"><div style="width:{progress * 100}%; background: var(--accent)"></div></div>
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
          {#if c.action === 'hunt'}<div class="bar thin"><div style="width:{progress * 100}%; background: var(--accent)"></div></div>{/if}
          {#if autoTally.fights}
            <div class="srow tiny">
              <span class="ttl muted">{autoTally.won}/{autoTally.fights} won · +{autoTally.xp.toLocaleString()} XP · +{autoTally.gold.toLocaleString()} gold{autoTally.items.length ? ` · ${autoTally.items.length} drops` : ''}</span>
              <button class="link small" onclick={() => (autoS.showing = autoCurrent())}>summary</button>
              {#if lastAuto}<button class="link small" onclick={() => (showAutoLog = !showAutoLog)}>{__t(showAutoLog ? 'hide log' : 'log')}</button>{/if}
            </div>
          {/if}
          {#if autoTally.items.length}<div class="srow drops"><AutoDrops items={autoTally.items} /></div>{/if}
          {#if showAutoLog && lastAuto}<BattleLog lines={lastAuto.log} />{/if}
        </div>
      {/if}
      {#if land && activeSiege(land.id)}<SiegePanel {land} compact />{/if}
    {/snippet}
  </WorldMap>
</div>

{#if (me.battle || (game.lastBattle && game.lastBattle.mode === 'manual')) && !fightHidden}
  <div class="fight-backdrop" role="presentation">
    <div class="fight-window" role="dialog" aria-label="Fight" tabindex="-1">
      {#if me.battle}<div class="fight-bar">{#if canCall}<button class="small" disabled={game.busy} onclick={askHelp} title="Heroes standing in this area can join you. The monster grows with each hero; everyone gets full XP and 75% gold, a little less with more than four heroes.">📣 Call for help</button>{:else if helpAsked === me.battle.id}<span class="small muted">📣 Help called: heroes here can join</span>{/if}<button class="small" onclick={() => (fightHidden = true)} title="Look at the map; the fight waits for you">▁ Hide to map</button></div>{/if}
      {#if me.battle}<Fight battle={me.battle} />{:else if game.lastBattle}<Fight battle={game.lastBattle} />{/if}
    </div>
  </div>
{/if}
{#if autoS.showing}<AutoSummary />{/if}
{#if me.battle && fightHidden}
  <button class="fight-pill" onclick={() => (fightHidden = false)}>⚔ Back to the fight: {me.battle.monster_name}</button>
{/if}

<style>
  .adventure { height: 100%; min-height: 0; }
  .strip { display: flex; flex-direction: column; gap: 0.25rem; padding: 0.4rem 0.6rem; }
  .srow { display: flex; align-items: center; gap: 0.45rem; min-width: 0; }
  .srow .ttl { flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; font-size: 0.88rem; }
  .srow .tm { flex: none; font-variant-numeric: tabular-nums; font-size: 0.85rem; }
  .srow.tiny .ttl { font-size: max(0.76rem, var(--fs-min)); }
  .srow button { flex: none; min-height: 0; }
  .bar.thin { height: 4px; }
  .drops { gap: 0.25rem; flex-wrap: wrap; }
  .fight-backdrop { position: fixed; inset: 0; z-index: 24; background: rgba(8, 7, 5, 0.62); display: grid; place-items: center; padding: 1rem; }
  .fight-window { width: min(800px, 100%); max-height: calc(100dvh - 2rem); overflow-y: auto; position: relative; }
  .fight-window :global(.fight) { box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }
  .fight-bar { display: flex; justify-content: flex-end; align-items: center; gap: 0.5rem; margin-bottom: 0.3rem; }
  .fight-pill { position: fixed; left: 50%; transform: translateX(-50%); bottom: 1rem; z-index: 22; border-color: var(--accent); color: var(--accent);
    background: var(--panel-2); border-radius: 999px; padding: 0.5rem 1rem; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.55); }
  /* v0.22.17: on phones the fight is the whole screen: its bar on top, the foe, the log in the middle (it takes the room
     that is left and scrolls by itself) and your bars and buttons at the bottom, always in reach. */
  @media (max-width: 860px) {
    .fight-backdrop { padding: 0; place-items: stretch; background: var(--bg); }
    .fight-window { width: 100%; height: 100dvh; max-height: none; display: flex; flex-direction: column; overflow: hidden; }
    .fight-bar { margin: 0; padding: calc(0.35rem + env(safe-area-inset-top)) 0.6rem 0.35rem; background: var(--panel); border-bottom: 1px solid var(--line); min-height: 2.9rem; }
    .fight-bar button { min-height: 2.2rem; }
    .fight-window :global(.fight) { flex: 1; min-height: 0; overflow-y: auto; border: 0; border-radius: 0; box-shadow: none; padding: 0.7rem 0.75rem calc(0.7rem + env(safe-area-inset-bottom)); }
  }
</style>
