<script lang="ts">
  import { __t, U, fmtDur } from '../lib/i18n/index.svelte';
  import { game, heroHp, liveMana } from '../lib/game.svelte';
  import { className } from '../lib/types';
  import DualMeter from './DualMeter.svelte';
  import Meter from './Meter.svelte';

  let { adminActive = false, onsettings }: { adminActive?: boolean; onsettings?: () => void } = $props();

  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const hpNow = $derived(heroHp(now));
  // In a fight: that fight's mana. Outside: what the last fight left, slowly refilling.
  const fight = $derived(me.battle && me.battle.status === 'active' ? me.battle : null);
  const maxMana = $derived(fight ? (fight.max_mana ?? 0) : (me.max_mana ?? 0));
  const mana = $derived(fight ? (fight.mana ?? 0) : liveMana(now));
  // v0.6.5: what you are doing, visible from every tab.
  const c = $derived(me.character);
  const left = $derived(c.action_ends_at ? Math.max(0, Math.ceil((new Date(c.action_ends_at).getTime() - now) / 1000)) : 0);
  const fmt = (s: number) => fmtDur(s);
  const zoneName = (id: string | null) => game.zones.find((z) => z.id === id)?.name ?? '';
  // v0.13.0: the place you head for (a long road names the land), with the time left and a progress fill.
  const destName = $derived.by(() => {
    const z = game.zones.find((x) => x.id === c.action_zone);
    const here = game.zones.find((x) => x.id === c.location);
    if (z && here && z.region !== here.region) return game.regions.find((r) => r.id === z.region)?.name ?? z.name;
    return z?.name ?? '';
  });
  const pct = $derived.by(() => {
    if (!c.action_ends_at || !c.action_started_at) return 0;
    const a = new Date(c.action_started_at).getTime(), b = new Date(c.action_ends_at).getTime();
    return Math.max(0, Math.min(100, ((now - a) / Math.max(1, b - a)) * 100));
  });
  const status = $derived(
    me.battle?.status === 'active' ? { icon: '⚔', text: `Fighting ${me.battle.monster_name}`, time: '' }
    : c.action === 'travel' ? { icon: '🧭', text: left > 0 ? `To ${destName}` : `Arriving at ${destName}…`, time: left > 0 ? fmt(left) : '' }
    : c.action === 'gather' ? (c.gather_auto ? { icon: '⛏', text: 'Auto-gathering', time: '' } : { icon: '⛏', text: `Gathering${c.gather_left ? ` (+${c.gather_left})` : ''}`, time: fmt(left) })
    : c.action === 'walk' ? { icon: '🚶', text: 'Walking', time: U(left, 's') }
    : c.auto_monster ? { icon: '⟳', text: c.action === 'hunt' ? (left > 0 ? 'Auto-combat · resting' : 'Auto-combat · next fight…') : 'Auto-combat', time: c.action === 'hunt' && left > 0 ? fmt(left) : '' }
    : null,
  );
  // v0.14.9: offline auto-combat still being replayed in the background.
  const replayPct = $derived(game.catchup ? Math.max(1, Math.min(99, Math.round((1 - game.catchup.behind / Math.max(1, game.catchup.total)) * 100))) : 0);
  const replayLeft = $derived(game.catchup ? fmtDur(Math.ceil(game.catchup.behind / 60000) * 60) : '');
  /** 1,234 below 100k, then 123k and 1.2M, so a rich purse fits a phone. */
  const goldText = $derived(
    c.gold < 100_000 ? c.gold.toLocaleString() : c.gold < 1_000_000 ? `${Math.floor(c.gold / 1000)}k` : `${(c.gold / 1_000_000).toFixed(1)}M`,
  );
</script>

<div class="bar-wrap">
  <div class="spread">
    <span class="who">
      <strong>{c.name}</strong>
      <span class="muted small">Lv {c.level} {className(c.class)}</span>
      {#if status}
        <button class="status small" class:timed={!!status.time} style="--p:{pct}%" onclick={() => (game.wantTab = 'adventure')} title="Go to the Adventure tab"><span>{status.icon}</span><span class="st">{status.text}</span>{#if status.time}<span class="tm">{status.time}</span>{/if}</button>
      {/if}
    </span>
    <span class="right">
      <span class="gold" title="{c.gold.toLocaleString()} gold">{goldText} gold</span>
      {#if game.isAdmin}<button class="guide admin-btn" class:active={adminActive} onclick={() => (game.wantTab = 'admin')} title="Admin panel" aria-label="Admin panel">🛡<span class="lbl">Admin</span></button>{/if}
      <button class="guide" onclick={() => (game.pouchOpen = true)} title="Consumables you carry (key P)" aria-label="Consumables">🧪<span class="lbl">Pouch</span></button>
      <button class="guide" onclick={() => (game.guideOpen = true)} aria-label="Guide">?<span class="lbl">Guide</span></button>
      <button class="guide gear" onclick={() => onsettings?.()} title="Settings: account, password, display" aria-label="Settings">⚙</button>
    </span>
  </div>
  {#if game.catchup}
    <div class="replay small" style="--p:{replayPct}%" role="status">
      <span class="rt">⏳ Replaying the fights from while you were away</span>
      <span class="rp">{replayPct}% · {replayLeft} left</span>
    </div>
  {/if}
  <!-- v0.12.1: labels sit inside the bars; out of a fight the bars are slimmer (the fight has its own). -->
  <div class="meters" class:slim={!fight}>
    <DualMeter hp={hpNow.hp} maxHp={hpNow.max} {mana} {maxMana} label="HP" floaters={false} size={fight ? 'md' : 'xs'} />
    <Meter value={me.character.xp} max={me.xp_to_next} kind="xp" label="XP" size={fight ? 'md' : 'xs'} />
  </div>
</div>

<style>
  .bar-wrap { padding: 0.6rem 1rem; background: var(--panel); border-bottom: 1px solid var(--line); }
  .meters { display: grid; grid-template-columns: 3fr 2fr; gap: 0.75rem; margin-top: 0.35rem; }
  .meters.slim { margin-top: 0.25rem; gap: 0.5rem; }
  @media (max-width: 480px) { .meters { grid-template-columns: 1fr; gap: 0.3rem; } .meters.slim { grid-template-columns: 3fr 2fr; gap: 0.35rem; } }
  .gold { color: var(--accent); white-space: nowrap; }
  .who { display: flex; align-items: baseline; gap: 0.5rem; flex-wrap: wrap; min-width: 0; }
  .status { min-height: 0; padding: 0.05rem 0.55rem; border-radius: 999px; font-size: 0.78rem; border-color: color-mix(in srgb, var(--accent) 50%, var(--line));
    color: var(--accent); white-space: nowrap; max-width: 20rem; display: inline-flex; gap: 0.35rem; align-items: center; min-width: 0; }
  .status.timed { background: linear-gradient(to right, color-mix(in srgb, var(--accent) 28%, transparent) var(--p), transparent var(--p)); }
  .status .st { overflow: hidden; text-overflow: ellipsis; min-width: 0; }
  .status .tm { flex: none; font-variant-numeric: tabular-nums; color: var(--text); }
  @media (max-width: 480px) { .who { gap: 0.1rem 0.4rem; } .status { max-width: 100%; } .status.timed { flex-basis: 100%; justify-content: flex-start; } .status .tm { margin-left: auto; } }
  .right { display: flex; align-items: center; gap: 0.6rem; }
  .guide { min-height: 30px; padding: 0 0.6rem; font-size: 0.85rem; }
  .lbl { margin-left: 0.3em; }
  .admin-btn { display: none; }
  .admin-btn.active { border-color: var(--accent); color: var(--accent); }
  @media (max-width: 860px) { .admin-btn { display: inline-block; } }
  @media (max-width: 400px) { .right { gap: 0.35rem; } .gold { font-size: 0.85rem; } .lbl { display: none; } .guide { min-width: 34px; } }
  .right { flex: none; }
  .replay { display: flex; justify-content: space-between; gap: 0.6rem; margin-top: 0.3rem; padding: 0.15rem 0.6rem; border: 1px solid color-mix(in srgb, var(--accent) 50%, var(--line));
    border-radius: 999px; color: var(--accent); background: linear-gradient(to right, color-mix(in srgb, var(--accent) 28%, transparent) var(--p), transparent var(--p)); }
  .replay .rt { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .replay .rp { flex: none; color: var(--text); font-variant-numeric: tabular-nums; }
  .gear { min-width: 34px; font-size: 1rem; }
</style>
