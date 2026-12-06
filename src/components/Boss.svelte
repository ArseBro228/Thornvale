<script lang="ts">
  import { attackBoss, game, serverNow } from '../lib/game.svelte';

  const COOLDOWN_MS = 30_000;
  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 500);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const boss = $derived(game.boss);
  const last = $derived(me.character.last_boss_hit ? new Date(me.character.last_boss_hit).getTime() : 0);
  const wait = $derived(Math.max(0, Math.ceil((last + COOLDOWN_MS - now) / 1000)));
  const tooLow = $derived(me.character.level < 3);
</script>

<div class="stack">
  {#if boss}
    <div class="panel stack">
      <div class="spread">
        <h2>The {boss.name}</h2>
        <span class="muted small">Awakening #{boss.generation}</span>
      </div>
      <p class="muted small">
        The heart of the thorns. Every hero in Thornvale strikes the same king. When it falls, everyone who drew blood
        shares the spoils, and it regrows stronger.
      </p>
      <div class="bar big"><div style="width:{(boss.hp / boss.max_hp) * 100}%; background: var(--bad)"></div></div>
      <p class="small">{boss.hp.toLocaleString()} / {boss.max_hp.toLocaleString()} HP</p>
      <button class="primary" disabled={tooLow || wait > 0 || game.busy} onclick={attackBoss}>
        {tooLow ? 'Reach level 3 to fight' : wait > 0 ? `Catch your breath (${wait}s)` : 'Strike the king'}
      </button>
    </div>
  {/if}

  <div class="panel">
    <h3>Damage this awakening</h3>
    {#if game.board.length === 0}<p class="muted small">No one has struck yet. Be the first.</p>{/if}
    <ol class="board">
      {#each game.board as b (b.character_id)}
        <li class:me={b.character_id === me.character.id}>
          <span>{b.name}</span><span class="muted small">{b.hits} hits</span><strong>{b.damage.toLocaleString()}</strong>
        </li>
      {/each}
    </ol>
  </div>
</div>

<style>
  .bar.big { height: 18px; }
  .board { margin: 0; padding-left: 1.4rem; }
  .board li { padding: 0.25rem 0; }
  .board li > * + * { margin-left: 0.6rem; }
  .board li.me { color: var(--accent); }
</style>
