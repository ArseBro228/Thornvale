<script lang="ts">
  import { cancelHunt, finishHunt, game, liveHp, serverNow, startHunt } from '../lib/game.svelte';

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
  const progress = $derived(huntZone ? 1 - (endsAt - now) / (huntZone.hunt_seconds * 1000) : 0);

  // Collect automatically when the timer runs out.
  let finishing = false;
  $effect(() => {
    if (c.action === 'hunt' && endsAt && now >= endsAt + 300 && !finishing) {
      finishing = true;
      void finishHunt().finally(() => (finishing = false));
    }
  });

  const monstersIn = (zone: string) => game.monsters.filter((m) => m.zone_id === zone);
</script>

<div class="stack">
  {#if c.action === 'hunt' && huntZone}
    <div class="panel stack">
      <div class="spread">
        <h2>Hunting in {huntZone.name}</h2>
        <span>{left}s</span>
      </div>
      <div class="bar"><div style="width:{Math.min(100, progress * 100)}%; background: var(--accent)"></div></div>
      <div class="row">
        <button onclick={cancelHunt} disabled={game.busy}>Give up</button>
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
  .log { list-style: none; margin: 0; padding: 0; max-height: 40vh; overflow: auto; }
  .log li { padding: 0.3rem 0; border-bottom: 1px solid var(--line); font-size: 0.92rem; }
  .log li.win { color: var(--text); }
  .log li.loss { color: var(--bad); }
  .log li.loot { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
</style>
