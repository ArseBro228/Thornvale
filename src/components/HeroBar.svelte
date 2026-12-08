<script lang="ts">
  import { game, liveHp } from '../lib/game.svelte';
  import { CLASSES } from '../lib/types';
  import Meter from './Meter.svelte';

  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const hp = $derived(liveHp(now));
</script>

<div class="bar-wrap">
  <div class="spread">
    <strong>{me.character.name}</strong>
    <span class="muted small">Lv {me.character.level} {CLASSES[me.character.class].name}</span>
    <span class="right">
      <span class="gold">{me.character.gold} gold</span>
      <button class="guide" onclick={() => (game.guideOpen = true)}>? Guide</button>
    </span>
  </div>
  <div class="meters">
    <Meter value={hp} max={me.stats.max_hp} kind="hp" label="HP" floaters={false} />
    <Meter value={me.character.xp} max={me.xp_to_next} kind="xp" label="XP" />
  </div>
</div>

<style>
  .bar-wrap { padding: 0.6rem 1rem; background: var(--panel); border-bottom: 1px solid var(--line); }
  .meters { display: grid; grid-template-columns: 1fr 1fr; gap: 0.75rem; margin-top: 0.35rem; }
  .gold { color: var(--accent); }
  .right { display: flex; align-items: center; gap: 0.6rem; }
  .guide { min-height: 30px; padding: 0 0.6rem; font-size: 0.85rem; }
</style>
