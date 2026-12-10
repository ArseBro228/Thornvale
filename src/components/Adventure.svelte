<script lang="ts">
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
    xpGap,
    type Battle,
    type Monster,
  } from '../lib/types';
  import { questsFor, questZones } from '../lib/city.svelte';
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
    return g < 1 ? __t(' · only {0}% XP', [Math.round(g * 100)]) : __t(' · +{0}% XP', [Math.round((g - 1) * 100)]);
  }

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 250);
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

  // When a timer runs out, ask the server to resolve it.
  let lastAsked = 0;
  $effect(() => {
    if (endsAt && now >= endsAt + 300 && lastAsked !== endsAt && !game.busy) {
      lastAsked = endsAt;
      void catchUp();
    }
  });

  // --- Map ------------------------------------------------------------------
  const exits = $derived(
    game.paths
      .filter((p) => p.a === c.location || p.b === c.location)
      .map((p) => ({ zone: game.zones.find((z) => z.id === (p.a === c.location ? p.b : p.a))!, seconds: p.seconds }))
      .filter((e) => e.zone && sameLand(e.zone.id))
      .sort((x, y) => x.zone.sort - y.zone.sort),
  );
  const travelMul = $derived((1 - Math.min(0.4, me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount));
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
  $effect(() => {
    void c.action_started_at;
    if (c.auto_monster) void loadBattles(1).then((b) => (lastAuto = b[0]?.mode === 'auto' ? b[0] : null));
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
</script>

<div class="stack">
  {#if me.battle}
    <Fight battle={me.battle} />
  {:else if game.lastBattle && game.lastBattle.mode === 'manual'}
    <Fight battle={game.lastBattle} />
  {/if}

  {#if !me.battle}<Party />{/if}
  {#if !me.battle && c.action !== 'travel'}<HeroesHere /><Ground />{/if}

  {#if c.action === 'travel'}
    <div class="panel stack">
      <div class="spread">
        <h2>{#if journeyTo}On the long road to {journeyTo.name}{:else}On the road to {zoneName(c.action_zone)}{/if}</h2>
        <span>{fmtSecs(left)}</span>
      </div>
      <div class="bar"><div style="width:{progress * 100}%; background: var(--accent)"></div></div>
      <p class="muted small">
        {#if journeyTo}You will arrive at {zoneName(c.action_zone)}.{/if}
        {#if c.route?.length}Then on along your route: {c.route.map((id) => game.regions.find((r) => r.id === id)?.name ?? id).join(' → ')}.{/if}
        You can close the game; you will be there when you come back. Something may be waiting.
      </p>
      <div class="row">
        <button disabled={game.busy} onclick={cancelTravel}>Turn back</button>
        {#if c.route?.length}<button disabled={game.busy} onclick={stopRoute} title="Finish this road, then stay">Stop at {journeyTo?.name ?? 'the next land'}</button>{/if}
      </div>
    </div>
  {:else if !c.action && !c.auto_monster && c.route?.length}
    <div class="panel stack">
      <p class="small">Your route was interrupted. Still ahead: {c.route.map((id) => game.regions.find((r) => r.id === id)?.name ?? id).join(' → ')}.</p>
      <div class="row">
        <button class="primary" disabled={game.busy} onclick={continueRoute}>Continue the route</button>
        <button disabled={game.busy} onclick={stopRoute}>Forget it</button>
      </div>
    </div>
  {/if}

  {#if autoMonster}
    <div class="panel stack">
      <div class="spread">
        <span><strong class="good">Auto-combat</strong> vs {autoMonster.name}</span>
        <button disabled={game.busy} onclick={stopAuto}>Stop</button>
      </div>
      {#if c.action === 'hunt'}
        <div class="spread small"><span class="muted">Resting and searching…</span><span>next fight in {fmtSecs(left)}</span></div>
        <div class="bar"><div style="width:{progress * 100}%; background: var(--accent)"></div></div>
      {/if}
      <p class="muted small">
        Style: {autoStyle.skill ? 'use skills' : 'no skills'} · bandage below {autoStyle.heal_below || '—'}% · flee below
        {autoStyle.flee_below || '—'}% · rest to {autoStyle.rest_at}% · {autoStyle.keep_going ? 'keeps going after a defeat' : 'stops after a defeat'}.
        Keeps fighting while you are away, for up to {OFFLINE_HOURS} hours.
      </p>
      {#if lastAuto}
        <div class="small">
          Last fight: <span class={lastAuto.status === 'won' ? 'good' : lastAuto.status === 'lost' ? 'bad' : 'muted'}>
            {__t(lastAuto.status === 'won' ? 'won' : lastAuto.status === 'lost' ? 'lost' : 'ended')}
          </span>
          vs {lastAuto.monster_name}{lastAuto.ambush ? ' (ambush!)' : ''} in {lastAuto.turn} turns
          {#if lastAuto.status === 'won'}· +{lastAuto.xp} XP, +{lastAuto.gold} gold{/if}
          · <button class="link small" onclick={() => (showAutoLog = !showAutoLog)}>{__t(showAutoLog ? 'hide log' : 'log')}</button>
        </div>
        {#if showAutoLog}<BattleLog lines={lastAuto.log} />{/if}
      {/if}
    </div>
  {/if}

  {#if !me.battle && here}
    <div class="panel where">
      <span class="crumbs">
        {#if land}<button class="link" onclick={() => (game.mapOpen = true)} title="Open the world map">{land.name}</button><span class="muted">&nbsp;›&nbsp;</span>{/if}<strong>{here.name}</strong>
      </span>
      <button class:active={game.mapOpen} onclick={() => (game.mapOpen = !game.mapOpen)}>🗺 {game.mapOpen ? 'Close map' : 'World map'}</button>
    </div>
  {/if}

  {#if !me.battle && land && !game.mapOpen && activeSiege(land.id)}
    <SiegePanel {land} compact />
  {/if}
  {#if !me.battle && land && !game.mapOpen && !here?.city && settlementsIn(land.id).length}
    <SettlementsPanel {land} compact />
  {/if}

  {#if !me.battle && here && game.mapOpen}
    <WorldMap onclose={() => (game.mapOpen = false)} />
  {:else if !me.battle && here}
    {#if here.city}
      <City />
      {#if land && settlementsIn(land.id).length}<SettlementsPanel {land} compact />{/if}
    {:else}
    <div class="panel stack">
      <div class="spread">
        <h2>{here.name}</h2>
        <span class="muted small">Lv {here.min_level}+</span>
      </div>
      <p class="muted small">{here.description}</p>
      {#if danger}<p class="small bad">⚠ This place is meant for level {here.min_level}+, and you are level {c.level}. You may stay and fight, at your own risk.</p>{/if}
      {#if here.gather}
        {@const gi = GATHER_INFO[here.gather]}
        {@const g = me.gather}
        {@const tier = here.gather_tier ?? 1}
        <div class="gather">
          <div class="spread">
            <strong>{gi.icon} {gi.name} · tier {tier}</strong>
            <span class="small muted">Resource Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}</span>
          </div>
          <p class="small muted">
            Gives {gi.gives} of tier {tier} (lands of level {TIER_LEVELS[tier - 1]}). A {gi.tool} of tier {tier} or better gives a fair chance; any tool, or none, may still be tried.
          </p>
          {#if g}
            <p class="small">
              With <strong>{g.tool.name}</strong>{g.tool.tier > 0 && !g.tool.right ? ' (the wrong tool)' : ''}:
              <strong class:bad={g.chance < 0.3} class:good={g.chance >= 0.6}>{Math.round(g.chance * 100)}%</strong> a try, {g.secs} s each.
              <span class="muted">{PROF_LABEL[GATHER_PROF[here.gather]]} {profLevel(me.profs?.[GATHER_PROF[here.gather]])}.</span>
            </p>
          {/if}
          {#if c.action === 'gather'}
            <div class="spread"><span class="small">Gathering{c.gather_left ? `, ${c.gather_left} more after this` : ''}…</span><span>{fmtSecs(left)}</span></div>
            <div class="bar"><div style="width:{progress * 100}%; background: var(--accent)"></div></div>
            <div class="row"><button disabled={game.busy} onclick={gatherStop}>Stop</button></div>
          {:else}
            <div class="row">
              <button class="primary" disabled={busy} onclick={() => gather(1)}>Gather</button>
              <button disabled={busy} onclick={() => gather(10)}>×10</button>
              <button disabled={busy} onclick={() => gather(50)} title="Keeps going while you are away">×50</button>
            </div>
          {/if}
        </div>
      {/if}

      {#each normals as m (m.id)}
        {@const r = me.records[m.id]}
        {@const kills = r?.kills ?? 0}
        {@const qs = questsFor(m)}
        <div class="monster" class:quest={qs.length > 0}>
          <div class="grow">
            <strong>{#if qs.length}<span class="qm" title="Counts toward a quest">📜</span>{" "}{/if}{m.name}</strong> <span class="muted small">lv {m.level} · {m.hp} HP · {m.atk} attack{xpTag(m.level)}</span>
            {@render dmgLine(m)}
            {@render questLine(qs)}
            <div class="muted small">
              {#if r && r.fights}Won {r.kills} · Lost {r.deaths}{r.fled ? ` · Fled ${r.fled}` : ''} · Best hit {r.best_hit}{:else}Never fought{/if}
            </div>
          </div>
          <div class="row">
            <button class="primary" disabled={tooLow || busy || liveHp() < 1} onclick={() => startFight(m.id)}>Fight</button>
            {#if leadsParty}
              <button class="together" disabled={tooLow || busy || liveHp() < 1 || alliesHere === 0} onclick={() => partyFight(m.id)}
                title={alliesHere === 0 ? 'Nobody in your party is here and free' : `You and ${alliesHere} more`}>Fight together</button>
            {/if}
            <button disabled={tooLow || busy} onclick={() => (setup = m)} title="Auto-combat settings for this monster">
              {kills >= AUTO_COMBAT_KILLS ? 'Auto' : `Auto ${kills}/${AUTO_COMBAT_KILLS}`}
            </button>
          </div>
        </div>
      {/each}

      {#each bosses as m (m.id)}
        {@const wait = bossWait(m)}
        {@const r = me.records[m.id]}
        {@const qs = questsFor(m)}
        <div class="monster boss" class:quest={qs.length > 0}>
          <div class="grow">
            <strong class="epic">☠ {#if qs.length}<span class="qm" title="Counts toward a quest">📜</span>{" "}{/if}{m.name}</strong> <span class="muted small">boss · lv {m.level} · {m.hp} HP · {m.atk} attack{xpTag(m.level)}</span>
            {#if m.flavor}<div class="muted small"><em>{m.flavor}</em></div>{/if}
            {@render dmgLine(m)}
            {@render questLine(qs)}
            <div class="muted small">
              Every {m.heavy_every}rd turn a crushing blow (Guard!). Always drops an item. Manual only.
              {#if r?.kills}Defeated {r.kills}×.{/if}
            </div>
          </div>
          <div class="row">
            <button class="primary" disabled={tooLow || busy || wait > 0 || liveHp() < 1} onclick={() => startFight(m.id)}>
              {wait > 0 ? __t('Back in {0}', [U(wait, 'm')]) : 'Challenge'}
            </button>
            {#if leadsParty}
              <button class="together" disabled={tooLow || busy || wait > 0 || liveHp() < 1 || alliesHere === 0} onclick={() => partyFight(m.id)}
                title={alliesHere === 0 ? 'Nobody in your party is here and free' : `You and ${alliesHere} more`}>Challenge together</button>
            {/if}
          </div>
        </div>
      {/each}

      {#each lurkers as m (m.id)}
        <div class="monster lurker">
          <div class="grow">
            <strong class="bad">⚠ {m.name}</strong> <span class="muted small">rare · lv {m.level} · {m.hp} HP · {m.atk} attack</span>
            {#if m.flavor}<div class="muted small"><em>{m.flavor}</em></div>{/if}
            {@render dmgLine(m)}
            <div class="muted small">You can't hunt it. It ambushes heroes, most often the weak and the wounded.</div>
          </div>
        </div>
      {/each}
      {#if liveHp() < 1}<p class="bad small">You are too wounded to fight. Your wounds close in a minute or two.</p>{/if}
    </div>
    {/if}

    <div class="panel stack">
      <h3>Paths from here{#if land}{' '}<span class="muted small">&nbsp;· inside {land.name}</span>{/if}</h3>
      {#each exits as e (e.zone.id)}
        {@const new_ = !c.discovered.includes(e.zone.id)}
        {@const risky = e.zone.min_level > c.level + 2}
        <div class="monster">
          <div class="grow">
            <strong>{e.zone.name}</strong>
            {#if new_}<span class="good small"> · unexplored</span>{/if}
            {#if questZoneSet.has(e.zone.id)}<span class="qz small" title="An active quest can be done there"> · 📜 quest</span>{/if}
            <div class="muted small">{e.zone.city ? 'City' : `Lv ${e.zone.min_level}+`} · {fmtSecs(Math.max(10, Math.round(e.seconds * travelMul)))} {me.mount ? 'on horseback' : 'on foot'}</div>
          </div>
          <button disabled={busy} class:risky onclick={() => travel(e.zone.id)} title={risky ? 'Monsters there are well above your level' : ''}>
            {risky ? '⚠ Travel' : 'Travel'}
          </button>
        </div>
      {/each}
      <p class="muted small">
        Known places{#if land}{' '}in {land.name}{/if}: {known.map((z) => z.name).join(', ')}.
        {#if unexplored > 0}{unexplored} more {unexplored === 1 ? 'place lies' : 'places lie'} somewhere beyond.{/if}
      </p>
      {#if longRoads.length}
        <div class="long">
          <span class="small">
            <strong>Long roads</strong> lead from {land?.name} to
            {#each longRoads as x, i (x.r.id)}{i > 0 ? (i === longRoads.length - 1 ? ' and ' : ', ') : ''}<span class:muted={!x.r.open}>{x.r.name}{x.r.open ? '' : ' (sealed)'}</span>{/each}.
          </span>
          <button onclick={() => (game.mapOpen = true)}>🗺 World map</button>
        </div>
      {/if}
    </div>
  {/if}

  <div class="panel">
    <div class="spread">
      <h3>Battle history</h3>
      <button class="link small" onclick={toggleHistory}>{historyOpen ? 'Hide' : 'Show'}</button>
    </div>
    {#if historyOpen}
      {#if history.length === 0}<p class="muted small">No fights yet.</p>{/if}
      {#each history as b (b.id)}
        <div class="hist">
          <button class="link" onclick={() => (openId = openId === b.id ? null : b.id)}>
            <span class={b.status === 'won' ? 'good' : b.status === 'lost' ? 'bad' : 'muted'}>
              {b.status === 'won' ? 'Won' : b.status === 'lost' ? 'Lost' : 'Ended'}
            </span>
            vs {b.monster_name} · {b.turn} turns{b.mode === 'auto' ? ' · auto' : ''}{b.ambush ? ' · ambush' : ''}
            <span class="muted small">· {b.ended_at ? ago(b.ended_at) : ''}</span>
          </button>
          {#if openId === b.id}
            <p class="muted small">
              Dealt {b.dmg_dealt} · Taken {b.dmg_taken} · Best hit {b.best_hit} · Crits {b.crits} · Your attack {b.hero.atk},
              armor {b.hero.def}, speed {Number(b.hero.speed).toFixed(2)}
            </p>
            <BattleLog lines={b.log} />
          {/if}
        </div>
      {/each}
    {/if}
  </div>

  <div class="panel">
    <h3>Journal</h3>
    <ul class="log">
      {#each me.log as l (l.id)}
        <li class={l.kind}>{l.body}</li>
      {/each}
    </ul>
  </div>
</div>

{#snippet questLine(qs: ReturnType<typeof questsFor>)}
  {#each qs as q (q.id)}
    <div class="qline small">📜 {q.title} · {q.progress}/{q.need}{q.kind === 'zone' ? ' (any win here counts)' : ''}</div>
  {/each}
{/snippet}

{#snippet dmgLine(m: Monster)}
  {#if m.dmg_type}
    {@const t = DMG_INFO[m.dmg_type]}
    <div class="dmg small">
      <span style="color:{t.color}">{t.icon} {t.name}</span>
      {#each resistList(m.resist) as r (r.type)}
        <span class={r.v < 0 ? 'wk' : 'rs'} title={r.v < 0 ? 'Weak to' : 'Resists'}>
          {__t(r.v < 0 ? 'weak' : 'resists')} {DMG_INFO[r.type].icon}{Math.round(Math.abs(r.v) * 100)}%
        </span>
      {/each}
    </div>
  {/if}
{/snippet}

{#if setup}
  <AutoSetup monster={setup} onclose={() => (setup = null)} />
{/if}

<style>
  .where { display: flex; align-items: center; justify-content: space-between; gap: 0.6rem; padding: 0.5rem 0.9rem; flex-wrap: wrap; }
  .where .crumbs .link { color: var(--accent); font-weight: 600; padding: 0; }
  .where button.active { border-color: var(--accent); color: var(--accent); }
  .long { display: flex; gap: 0.6rem; align-items: center; justify-content: space-between; flex-wrap: wrap; border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .gather { border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .gather > * + * { margin-top: 0.35rem; }
  .risky { border-color: var(--bad, #c55); }
  .monster { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .monster.boss { background: rgba(176, 124, 216, 0.06); }
  .monster.quest { box-shadow: inset 3px 0 0 var(--accent); padding-left: 0.6rem; }
  .qm { font-size: 0.9em; }
  .qline { color: var(--accent); }
  .qz { color: var(--accent); }
  .monster.lurker { background: rgba(208, 100, 79, 0.06); }
  .grow { flex: 1; min-width: 12rem; }
  .together { border-color: rgba(91, 155, 213, 0.6); color: #a9cdf0; }
  .dmg { display: flex; flex-wrap: wrap; gap: 0.15rem 0.6rem; color: var(--muted); }
  .dmg .wk { color: var(--good); }
  .dmg .rs { color: var(--muted); }
  .hist { padding: 0.35rem 0; border-bottom: 1px solid var(--line); }
  .hist .link { color: var(--text); text-align: left; }
  .log { list-style: none; margin: 0; padding: 0; max-height: 40vh; overflow: auto; }
  .log li { padding: 0.3rem 0; border-bottom: 1px solid var(--line); font-size: 0.92rem; }
  .log li.win { color: var(--text); }
  .log li.loss { color: var(--bad); }
  .log li.loot { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
</style>
