<script lang="ts">
  import { pvp } from '../lib/pvp.svelte';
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
  const left = $derived(c.action_ends_at ? Math.max(0, Math.ceil((new Date(c.action_ends_at).getTime() - now - game.clockSkewMs) / 1000)) : 0);
  const fmt = (s: number) => fmtDur(s);
  const zoneName = (id: string | null) => game.zones.find((z) => z.id === id)?.name ?? '';
  // v0.13.0: the place you head for (a long road names the land), with the time left and a progress fill.
  const destName = $derived.by(() => {
    const z = game.zones.find((x) => x.id === c.action_zone);
    const here = game.zones.find((x) => x.id === c.location);
    if (z && here && z.region !== here.region) return game.regions.find((r) => r.id === z.region)?.name ?? z.name;
    return z?.name ?? '';
  });
  // v0.16.1: one status line for every activity, on its own row so it never gets squeezed out:
  // what you do, a detail, the time left and a progress fill. Tap it to go to the Adventure tab.
  const snow = $derived(now + game.clockSkewMs);
  const aStart = $derived(c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  const aEnd = $derived(c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const span = $derived(Math.max(1000, aEnd - aStart));
  const pctOf = (from: number, to: number) => Math.max(0, Math.min(100, ((snow - from) / Math.max(1, to - from)) * 100));
  type Status = { icon: string; text: string; detail?: string; time?: string; pct?: number };
  const status = $derived.by<Status | null>(() => {
    if (me.battle?.status === 'active') return { icon: '⚔', text: `Fighting ${me.battle.monster_name}`, detail: `turn ${me.battle.turn}` };
    if (c.action === 'pvp') return pvp.fight?.siege ? { icon: '⚔', text: `The battle for ${pvp.fight.siege.land}`, detail: `round ${Math.min(pvp.fight.round, pvp.fight.max_rounds)}` } : { icon: '⚔', text: 'In the ring', detail: 'a live duel is running' };
    if (c.action === 'travel') {
      const more = c.route?.length ?? 0;
      return left > 0
        ? { icon: '🧭', text: `Travelling to ${destName}`, detail: more ? `then ${more} more ${more === 1 ? 'land' : 'lands'}` : undefined, time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { icon: '🧭', text: `Arriving at ${destName}…`, pct: 100 };
    }
    if (c.action === 'gather') {
      const run = c.gather_run;
      const found = run && !run.ended ? Object.values(run.res ?? {}).reduce((x, y) => x + y, 0) : 0;
      const place = zoneName(c.location);
      // Between syncs an Auto-Gather run keeps cycling, so the countdown loops with it.
      const loops = !!(c.gather_auto || c.gather_left);
      const l = !aEnd ? 0 : snow <= aEnd || !loops ? Math.max(0, Math.ceil((aEnd - snow) / 1000)) : Math.ceil((span - ((snow - aEnd) % span)) / 1000);
      return {
        icon: '⛏', text: `${c.gather_auto ? 'Auto-gathering' : 'Gathering'}${place ? ` at ${place}` : ''}`,
        detail: [c.gather_auto ? '' : c.gather_left ? `${c.gather_left} more after this` : '', found ? `${found.toLocaleString()} found` : ''].filter(Boolean).join(' · ') || undefined,
        time: fmt(l), pct: Math.max(0, Math.min(100, 100 - ((l * 1000) / span) * 100)),
      };
    }
    if (c.action === 'craft') {
      const j = c.craft_job;
      const done = j ? Math.min(j.n, Math.floor((snow - aStart) / 1000 / Math.max(1, j.secs))) : 0;
      return { icon: '⚒', text: `Crafting ${j?.name ?? ''}`.trim(), detail: j ? `piece ${Math.min(j.n, done + 1)} of ${j.n}` : undefined, time: left > 0 ? fmt(left) : 'finishing…', pct: pctOf(aStart, aEnd) };
    }
    if (c.action === 'walk') return { icon: '🚶', text: 'Walking across town', time: U(left, 's'), pct: pctOf(aStart, aEnd) };
    if (c.action === 'group') {
      const run = game.party?.auto?.run;
      const m = run?.monster_name;
      return left > 0
        ? { icon: '👥', text: `Group Auto-Battle${m ? ` · ${m}` : ''}`, detail: run ? `${run.won}/${run.fights} won` : undefined, time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { icon: '👥', text: `Group Auto-Battle${m ? ` · ${m}` : ''}`, detail: 'next fight…' };
    }
    if (c.auto_monster) {
      const m = game.monsters.find((x) => x.id === c.auto_monster)?.name;
      return c.action === 'hunt' && left > 0
        ? { icon: '⟳', text: 'Auto-Battle · resting', detail: m ? `next: ${m}` : undefined, time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { icon: '⟳', text: `Auto-Battle${m ? ` · ${m}` : ''}`, detail: c.action === 'hunt' ? 'next fight…' : undefined };
    }
    return null;
  });
  // Things that quietly block you, as small warnings beside your name.
  const resUsed = $derived(Object.values(me.resources ?? {}).reduce((x, y) => x + y, 0));
  const warns = $derived([
    ...(me.bag && me.bag.used >= me.bag.capacity ? [{ icon: '🎒', text: 'Bag full', title: 'Your bag is full: sell, dismantle or store something' }] : []),
    ...(me.res_cap && resUsed >= me.res_cap ? [{ icon: '📦', text: 'Resources full', title: 'Your Resource Bag is full: gathering stops until you craft, sell or carry more' }] : []),
  ]);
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
      {#each warns as w (w.text)}<span class="warn small" title={w.title}>{w.icon} {w.text}</span>{/each}
    </span>
    <span class="right">
      <span class="gold" title="{c.gold.toLocaleString()} gold">{goldText} gold</span>
      {#if game.isAdmin}<button class="guide admin-btn" class:active={adminActive} onclick={() => (game.wantTab = 'admin')} title="Admin panel" aria-label="Admin panel">🛡<span class="lbl">Admin</span></button>{/if}
      <button class="guide" onclick={() => (game.pouchOpen = true)} title="Consumables you carry (key P)" aria-label="Consumables">🧪<span class="lbl">Pouch</span></button>
      <button class="guide" onclick={() => (game.guideOpen = true)} aria-label="Guide">?<span class="lbl">Guide</span></button>
      <button class="guide gear" onclick={() => onsettings?.()} title="Settings: account, password, display" aria-label="Settings">⚙</button>
    </span>
  </div>
  {#if status}
    <button class="status small" class:timed={status.pct != null} style="--p:{status.pct ?? 0}%" onclick={() => (game.wantTab = 'adventure')} title="Go to the Adventure tab" aria-live="off">
      <span>{status.icon}</span><span class="st"><strong>{status.text}</strong>{#if status.detail}<span class="muted"> · {status.detail}</span>{/if}</span>{#if status.time}<span class="tm">{status.time}</span>{/if}
    </button>
  {/if}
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
  /* v0.16.1: the status line has a row of its own, the same for every activity. */
  .status { display: flex; align-items: center; gap: 0.45rem; width: 100%; min-height: 0; margin-top: 0.3rem; padding: 0.2rem 0.65rem; border-radius: 8px; font-size: 0.8rem; text-align: left;
    border-color: color-mix(in srgb, var(--accent) 50%, var(--line)); background: var(--panel-2); color: var(--text); }
  .status.timed { background: linear-gradient(to right, color-mix(in srgb, var(--accent) 30%, var(--panel-2)) var(--p), var(--panel-2) var(--p)); }
  .status .st { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .status .st strong { color: var(--accent); font-weight: 600; }
  .status .tm { flex: none; font-variant-numeric: tabular-nums; color: var(--text); }
  .warn { color: var(--bad); border: 1px solid color-mix(in srgb, var(--bad) 55%, var(--line)); border-radius: 999px; padding: 0 0.45rem; white-space: nowrap; }
  @media (max-width: 480px) { .who { gap: 0.1rem 0.4rem; } }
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
