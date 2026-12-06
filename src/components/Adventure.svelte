<script lang="ts">
  import { cancelHunt, finishHunt, game, liveHp, serverNow, setAutoBattle, startHunt } from '../lib/game.svelte';
  import { AUTO_BATTLE_KILLS, AUTO_BATTLE_MIN_HP } from '../lib/types';

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 250);
    return () => clearInterval(t);
  });

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const huntZone = $derived(game.zones.find((z) => z.id === c.action_zone));
  const endsAt = $derived(c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const left = $derived(Math.max(0, Math.ceil((endsAt - now) / 1000)));
  const huntMs = $derived(
    huntZone ? Math.max(3000, huntZone.hunt_seconds * 1000 * (1 - Math.min(0.4, me.perk_effects?.hunt_speed ?? 0))) : 1,
  );
  const progress = $derived(huntZone ? 1 - (endsAt - now) / huntMs : 0);

  // Collect automatically when the timer runs out.
  let finishing = false;
  $effect(() => {
    if (c.action === 'hunt' && endsAt && now >= endsAt + 300 && !finishing) {
      finishing = true;
      void finishHunt().finally(() => (finishing = false));
    }
  });

  // Auto-battle: the server chains hunts while HP is high enough; after a
  // rest we start the next one ourselves once HP is back above the threshold.
  const autoZone = $derived(game.zones.find((z) => z.id === c.auto_zone));
  const autoUnlocked = $derived(c.kills >= AUTO_BATTLE_KILLS);
  const needHp = $derived(Math.ceil(me.stats.max_hp * AUTO_BATTLE_MIN_HP));
  let autoPick = $state('');
  let restarting = false;
  $effect(() => {
    if (c.auto_zone && !c.action && !game.busy && !restarting && liveHp(now - game.clockSkewMs) >= needHp) {
      restarting = true;
      void startHunt(c.auto_zone).finally(() => (restarting = false));
    }
  });
  const unlockedZones = $derived(game.zones.filter((z) => z.min_level <= c.level));

  const monstersIn = (zone: string) => game.monsters.filter((m) => m.zone_id === zone);
</script>

<div class="stack">
  <div class="panel auto">
    {#if !autoUnlocked}
      <div class="spread">
        <span><strong>Auto-battle</strong> <span class="muted small">unlocks at {AUTO_BATTLE_KILLS} kills</span></span>
        <span class="small">{c.kills}/{AUTO_BATTLE_KILLS}</span>
      </div>
      <div class="bar"><div style="width:{(c.kills / AUTO_BATTLE_KILLS) * 100}%; background: var(--good)"></div></div>
    {:else if autoZone}
      <div class="spread">
        <span>
          <strong class="good">Auto-battle on</strong> in {autoZone.name}
          {#if !c.action}<span class="muted small"> · resting until {needHp} HP</span>{/if}
        </span>
        <button disabled={game.busy} onclick={() => setAutoBattle(null)}>Stop</button>
      </div>
      <p class="muted small">Keeps hunting while the game is open. Rests below {Math.round(AUTO_BATTLE_MIN_HP * 100)}% HP.</p>
    {:else}
      <div class="row">
        <strong>Auto-battle</strong>
        <select bind:value={autoPick} style="flex:1">
          <option value="" disabled>Pick a zone</option>
          {#each unlockedZones as z (z.id)}<option value={z.id}>{z.name}</option>{/each}
        </select>
        <button class="primary" disabled={!autoPick || game.busy} onclick={() => setAutoBattle(autoPick)}>Start</button>
      </div>
    {/if}
  </div>

  {#if c.action === 'hunt' && huntZone}
    <div class="panel stack">
      <div class="spread">
        <h2>Hunting in {huntZone.name}</h2>
        <span>{left}s</span>
      </div>
      <div class="bar"><div style="width:{Math.min(100, progress * 100)}%; background: var(--accent)"></div></div>
      <div class="row">
        <button onclick={cancelHunt} disabled={game.busy}>{c.auto_zone ? 'Give up and stop auto' : 'Give up'}</button>
      </div>
    </div>
  {:else}
    {#each game.zones as z (z.id)}
      {@const locked = c.level < z.min_level}
      <div class="panel zone" class:locked>
        <div class="spread">
          <h2>{z.name}</h2>
          <span class="muted small">Lv {z.min_level}+ · {z.hunt_seconds}s</span>
        </div>
        <p class="muted small">{z.description}</p>
        <p class="small">
          {#each monstersIn(z.id) as m, i (m.id)}{i ? ', ' : ''}{m.name} <span class="muted">({m.level})</span>{/each}
        </p>
        <button
          class="primary"
          disabled={locked || game.busy || liveHp() < 1}
          onclick={() => startHunt(z.id)}
        >
          {locked ? `Reach level ${z.min_level}` : 'Hunt'}
        </button>
      </div>
    {/each}
    {#if liveHp() < 1}<p class="bad small">You are too wounded to fight. Your wounds close in a minute or two.</p>{/if}
  {/if}

  <div class="panel">
    <h3>Journal</h3>
    <ul class="log">
      {#each me.log as l (l.id)}
        <li class={l.kind}>{l.body}</li>
      {/each}
    </ul>
  </div>
</div>

<style>
  .zone.locked { opacity: 0.55; }
  .auto .bar { margin-top: 0.4rem; }
  .auto p { margin: 0.3rem 0 0; }
  .log { list-style: none; margin: 0; padding: 0; max-height: 40vh; overflow: auto; }
  .log li { padding: 0.3rem 0; border-bottom: 1px solid var(--line); font-size: 0.92rem; }
  .log li.win { color: var(--text); }
  .log li.loss { color: var(--bad); }
  .log li.loot { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
</style>
