<script lang="ts">
  import { game, liveHp, liveMana } from '../lib/game.svelte';
  import { className } from '../lib/types';
  import DualMeter from './DualMeter.svelte';
  import Meter from './Meter.svelte';

  let { adminActive = false }: { adminActive?: boolean } = $props();

  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const hp = $derived(liveHp(now));
  // In a fight: that fight's mana. Outside: what the last fight left, slowly refilling.
  const fight = $derived(me.battle && me.battle.status === 'active' ? me.battle : null);
  const maxMana = $derived(fight ? (fight.max_mana ?? 0) : (me.max_mana ?? 0));
  const mana = $derived(fight ? (fight.mana ?? 0) : liveMana(now));
</script>

<div class="bar-wrap">
  <div class="spread">
    <strong>{me.character.name}</strong>
    <span class="muted small">Lv {me.character.level} {className(me.character.class)}</span>
    <span class="right">
      <span class="gold">{me.character.gold} gold</span>
      {#if game.isAdmin}<button class="guide admin-btn" class:active={adminActive} onclick={() => (game.wantTab = 'admin')} title="Admin panel">⚙ Admin</button>{/if}
      <button class="guide" onclick={() => (game.guideOpen = true)}>? Guide</button>
    </span>
  </div>
  <div class="meters">
    <DualMeter hp={hp} maxHp={me.stats.max_hp} {mana} {maxMana} label="HP" floaters={false} />
    <Meter value={me.character.xp} max={me.xp_to_next} kind="xp" label="XP" />
  </div>
</div>

<style>
  .bar-wrap { padding: 0.6rem 1rem; background: var(--panel); border-bottom: 1px solid var(--line); }
  .meters { display: grid; grid-template-columns: 3fr 2fr; gap: 0.75rem; margin-top: 0.35rem; }
  @media (max-width: 480px) { .meters { grid-template-columns: 1fr; gap: 0.4rem; } }
  .gold { color: var(--accent); }
  .right { display: flex; align-items: center; gap: 0.6rem; }
  .guide { min-height: 30px; padding: 0 0.6rem; font-size: 0.85rem; }
  .admin-btn { display: none; }
  .admin-btn.active { border-color: var(--accent); color: var(--accent); }
  @media (max-width: 860px) { .admin-btn { display: inline-block; } }
  @media (max-width: 400px) { .right { gap: 0.35rem; } .gold { font-size: 0.85rem; } }
</style>
