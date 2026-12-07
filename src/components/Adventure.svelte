<script lang="ts">
  import {
    autoContinue,
    finishHunt,
    game,
    liveHp,
    loadBattles,
    serverNow,
    startFight,
    stopAuto,
  } from '../lib/game.svelte';
  import { AUTO_COMBAT_KILLS, DEFAULT_AUTO_STYLE, type Battle, type Monster } from '../lib/types';
  import Fight from './Fight.svelte';
  import AutoSetup from './AutoSetup.svelte';
  import BattleLog from './BattleLog.svelte';

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 250);
    return () => clearInterval(t);
  });

  const me = $derived(game.me!);
  const c = $derived(me.character);

  // --- Auto-combat --------------------------------------------------------
  const autoMonster = $derived(game.monsters.find((m) => m.id === c.auto_monster));
  const autoStyle = $derived({ ...DEFAULT_AUTO_STYLE, ...(c.auto_monster ? me.records[c.auto_monster]?.auto_style : {}) });
  const needHp = $derived(Math.max(1, Math.ceil((me.stats.max_hp * autoStyle.rest_at) / 100)));
  const endsAt = $derived(c.action === 'hunt' && c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const left = $derived(Math.max(0, Math.ceil((endsAt - now) / 1000)));
  const searchZone = $derived(game.zones.find((z) => z.id === c.action_zone));
  const searchMs = $derived(
    searchZone ? Math.max(3000, searchZone.hunt_seconds * 1000 * (1 - Math.min(0.4, me.perk_effects?.hunt_speed ?? 0))) : 1,
  );
  const progress = $derived(endsAt ? 1 - (endsAt - now) / searchMs : 0);

  // Resolve the auto fight when the search timer runs out.
  let finishing = false;
  $effect(() => {
    if (c.action === 'hunt' && endsAt && now >= endsAt + 300 && !finishing) {
      finishing = true;
      void finishHunt().finally(() => (finishing = false));
    }
  });
  // After resting, start the next search ourselves once HP is high enough.
  let restarting = false;
  $effect(() => {
    if (c.auto_monster && !c.action && !game.busy && !restarting && liveHp(now - game.clockSkewMs) >= needHp) {
      restarting = true;
      void autoContinue().finally(() => (restarting = false));
    }
  });

  // --- Map ----------------------------------------------------------------
  const monstersIn = (zone: string) => game.monsters.filter((m) => m.zone_id === zone);
  let setup = $state<Monster | null>(null);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);

  // --- History ------------------------------------------------------------
  let historyOpen = $state(false);
  let history = $state<Battle[]>([]);
  let openId = $state<number | null>(null);
  async function toggleHistory() {
    historyOpen = !historyOpen;
    if (historyOpen) history = await loadBattles();
  }
  const ago = (iso: string) => {
    const s = Math.max(0, Math.round((now - new Date(iso).getTime()) / 1000));
    return s < 60 ? `${s}s ago` : s < 3600 ? `${Math.round(s / 60)}m ago` : `${Math.round(s / 3600)}h ago`;
  };
</script>

<div class="stack">
  {#if me.battle}
    <Fight battle={me.battle} />
  {:else if game.lastBattle && game.lastBattle.mode === 'manual'}
    <Fight battle={game.lastBattle} />
  {/if}

  {#if autoMonster}
    <div class="panel stack">
      <div class="spread">
        <span><strong class="good">Auto-combat</strong> vs {autoMonster.name}</span>
        <button disabled={game.busy} onclick={stopAuto}>Stop</button>
      </div>
      {#if c.action === 'hunt'}
        <div class="spread small"><span class="muted">Searching…</span><span>{left}s</span></div>
        <div class="bar"><div style="width:{Math.min(100, progress * 100)}%; background: var(--accent)"></div></div>
      {:else}
        <p class="muted small">Resting until {needHp} HP ({autoStyle.rest_at}%).</p>
      {/if}
      <p class="muted small">
        Style: {autoStyle.skill ? 'use skill' : 'no skill'} · bandage below {autoStyle.heal_below || '—'}% · flee below
        {autoStyle.flee_below || '—'}%. Runs while the game is open.
      </p>
      {#if game.lastBattle && game.lastBattle.mode === 'auto'}
        <Fight battle={game.lastBattle} />
      {/if}
    </div>
  {/if}

  {#if !me.battle}
    {#each game.zones as z (z.id)}
      {@const locked = c.level < z.min_level}
      <div class="panel zone" class:locked>
        <div class="spread">
          <h2>{z.name}</h2>
          <span class="muted small">Lv {z.min_level}+</span>
        </div>
        <p class="muted small">{z.description}</p>
        {#each monstersIn(z.id) as m (m.id)}
          {@const r = me.records[m.id]}
          {@const kills = r?.kills ?? 0}
          <div class="monster">
            <div class="grow">
              <strong>{m.name}</strong> <span class="muted small">lv {m.level} · {m.hp} HP · {m.atk} attack</span>
              <div class="muted small">
                {#if r}Won {r.kills} · Lost {r.deaths}{r.fled ? ` · Fled ${r.fled}` : ''} · Best hit {r.best_hit}{:else}Never fought{/if}
              </div>
            </div>
            <div class="row">
              <button class="primary" disabled={locked || busy || liveHp() < 1} onclick={() => startFight(m.id)}>Fight</button>
              <button disabled={locked || busy} onclick={() => (setup = m)} title="Auto-combat settings for this monster">
                {kills >= AUTO_COMBAT_KILLS ? 'Auto' : `Auto ${kills}/${AUTO_COMBAT_KILLS}`}
              </button>
            </div>
          </div>
        {/each}
        {#if locked}<p class="small muted">Reach level {z.min_level} to fight here.</p>{/if}
      </div>
    {/each}
    {#if liveHp() < 1}<p class="bad small">You are too wounded to fight. Your wounds close in a minute or two.</p>{/if}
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
            vs {b.monster_name} · {b.turn} turns{b.mode === 'auto' ? ' · auto' : ''}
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

{#if setup}
  <AutoSetup monster={setup} onclose={() => (setup = null)} />
{/if}

<style>
  .zone.locked { opacity: 0.55; }
  .monster { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .hist { padding: 0.35rem 0; border-bottom: 1px solid var(--line); }
  .hist .link { color: var(--text); text-align: left; }
  .log { list-style: none; margin: 0; padding: 0; max-height: 40vh; overflow: auto; }
  .log li { padding: 0.3rem 0; border-bottom: 1px solid var(--line); font-size: 0.92rem; }
  .log li.win { color: var(--text); }
  .log li.loss { color: var(--bad); }
  .log li.loot { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
</style>
