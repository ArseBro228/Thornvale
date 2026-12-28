<script lang="ts">
  /**
   * One resource bar (HP, mana, XP, enemy HP). The fill moves at once; a pale "trail"
   * follows a moment later so you can see how much a hit took, and a small number
   * floats up for each change.
   */
  import { trObj } from '../lib/i18n/index.svelte';

  type Kind = 'hp' | 'enemy' | 'mana' | 'xp' | 'ally';
  const SAYS: Record<Kind, string> = trObj({ hp: 'HP', enemy: 'Enemy', mana: 'Mana', xp: 'XP', ally: 'Ally' });
  let {
    value,
    max,
    kind = 'hp',
    size = 'md',
    label = '',
    shield = 0,
    text = true,
    floaters = true,
  }: {
    value: number;
    max: number;
    kind?: Kind;
    size?: 'lg' | 'md' | 'sm' | 'xs';
    label?: string;
    shield?: number;
    text?: boolean;
    floaters?: boolean;
  } = $props();

  const safeMax = $derived(Math.max(1, max || 1));
  const pct = $derived(Math.max(0, Math.min(100, (value / safeMax) * 100)));
  const shieldPct = $derived(Math.max(0, Math.min(100 - pct, (shield / safeMax) * 100)));
  const low = $derived((kind === 'hp' || kind === 'ally') && value > 0 && pct <= 25);
  const fmt = (n: number) => (n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e4 ? `${Math.round(n / 1e3)}k` : String(Math.round(n)));

  // Floating numbers for changes.
  let prev: number | null = null;
  let seq = 0;
  let pops = $state<{ id: number; d: number }[]>([]);
  $effect(() => {
    const v = value;
    if (prev !== null && v !== prev && floaters && kind !== 'xp') {
      const id = ++seq;
      pops = [...pops.slice(-3), { id, d: v - prev }];
      setTimeout(() => (pops = pops.filter((p) => p.id !== id)), 1100);
    }
    prev = v;
  });
</script>

<div class="meter {kind} {size}" class:low class:empty={value <= 0}>
  {#if label && (size === 'sm' || !text)}<div class="label"><span>{label}</span></div>{/if}
  <div class="track" role="meter" aria-valuenow={value} aria-valuemin={0} aria-valuemax={safeMax} aria-label={label || SAYS[kind]}>
    <div class="trail" style:--p="{pct}%"></div>
    <div class="fill" style:--p="{pct}%"></div>
    {#if shieldPct > 0}<div class="shield" style="left:{pct}%; width:{shieldPct}%"></div>{/if}
    <div class="ticks"></div>
    {#if text}
      <div class="txt">
        {#if label}<span class="name">{label}</span>{/if}
        <span class="num">{fmt(value)}<span class="of">{' / '}{fmt(max)}</span>{#if shield > 0}<span class="sh">{' '}+{fmt(shield)}</span>{/if}</span>
      </div>
    {/if}
  </div>
  {#each pops as p (p.id)}
    <span class="pop" class:up={p.d > 0}>{p.d > 0 ? '+' : '−'}{fmt(Math.abs(p.d))}</span>
  {/each}
</div>

<style>
  /* v0.40.3: as DualMeter: no number under 11 pixels. */
  .meter { --h: calc(4px + 12px * var(--fs-scale)); --c1: #6aa858; --c2: #9bd07f; --trail: rgba(255, 236, 200, 0.55); position: relative; }
  .meter.lg { --h: 22px; }
  .meter.sm { --h: 8px; }
  .meter.xs { --h: calc(4px + 12px * var(--fs-scale)); }
  .meter.enemy { --c1: #9e3b2c; --c2: #dd6a52; }
  .meter.mana { --c1: #2f6db0; --c2: #6fb0ef; --trail: rgba(190, 220, 255, 0.45); }
  .meter.xp { --c1: #9c7a2c; --c2: #e0b95a; }
  .meter.ally { --c1: #5d9a4e; --c2: #8cc777; }
  .meter.low { --c1: #a8452f; --c2: #e07b4f; }

  .label { display: flex; justify-content: space-between; font-size: max(0.75rem, var(--fs-min)); color: var(--muted); margin-bottom: 2px; }
  .track {
    position: relative;
    height: var(--h);
    border-radius: calc(var(--h) / 2);
    background: linear-gradient(#0d0c0a, #1a1814);
    box-shadow: inset 0 1px 3px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(255, 255, 255, 0.06);
    overflow: hidden;
  }
  .fill, .trail, .shield { position: absolute; top: 0; bottom: 0; left: 0; border-radius: inherit; }
  /* Moved, not resized: health that grows back every second would lay the page out again 50 times a second. */
  .fill, .trail { right: 0; transform: translateX(calc(var(--p) - 100%)); }
  .trail { background: var(--trail); transition: transform 0.55s ease-in 0.35s; }
  .fill {
    background: linear-gradient(180deg, var(--c2), var(--c1));
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.35), inset 0 -2px 3px rgba(0, 0, 0, 0.25);
    transition: transform 0.22s ease-out;
  }
  .shield {
    border-radius: 0 calc(var(--h) / 2) calc(var(--h) / 2) 0;
    background: repeating-linear-gradient(135deg, rgba(200, 230, 255, 0.85) 0 4px, rgba(140, 190, 240, 0.7) 4px 8px);
    transition: left 0.22s ease-out, width 0.22s ease-out;
  }
  .ticks {
    position: absolute;
    inset: 0;
    background: linear-gradient(90deg, transparent calc(25% - 1px), rgba(0, 0, 0, 0.35) 25%, transparent calc(25% + 1px),
      transparent calc(50% - 1px), rgba(0, 0, 0, 0.35) 50%, transparent calc(50% + 1px),
      transparent calc(75% - 1px), rgba(0, 0, 0, 0.35) 75%, transparent calc(75% + 1px));
    pointer-events: none;
  }
  .sm .ticks { display: none; }
  .txt {
    position: absolute;
    inset: 0;
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 0 0.55em;
    font-size: calc(var(--h) * 0.62);
    line-height: 1;
    color: #fff;
    text-shadow: 0 1px 2px rgba(0, 0, 0, 0.9);
    font-variant-numeric: tabular-nums;
    pointer-events: none;
  }
  .txt .num { margin-left: auto; font-weight: 600; }
  .txt .of { opacity: 0.9; font-weight: 400; } /* v0.41.0: 4.5 to 1 on the bright end of a bar too */
  .txt .sh { color: #cfe6ff; }
  .txt .name { font-weight: 600; letter-spacing: 0.02em; }
  .md .txt { font-size: calc(12px * var(--fs-scale)); }
  .xs .txt { font-size: calc(12px * var(--fs-scale)); padding: 0 0.6em; }
  .txt { gap: 0.45em; }
  .txt .name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .sm .txt { display: none; }
  .low .track { animation: pulse 1.2s ease-in-out infinite; }
  .empty .track { opacity: 0.55; }
  @keyframes pulse {
    0%, 100% { box-shadow: inset 0 1px 3px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(255, 255, 255, 0.06); }
    50% { box-shadow: inset 0 1px 3px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(224, 110, 80, 0.8), 0 0 8px rgba(224, 110, 80, 0.5); }
  }
  .pop {
    position: absolute;
    right: 0.4em;
    bottom: calc(var(--h) - 4px);
    font-size: 12px;
    font-weight: 700;
    color: #ffb4a0;
    text-shadow: 0 1px 2px #000;
    pointer-events: none;
    animation: rise 1.1s ease-out forwards;
  }
  .pop.up { color: #b8f0a0; }
  .mana .pop { color: #a8d0ff; }
  .sm .pop { display: none; }
  @keyframes rise {
    from { transform: translateY(0); opacity: 1; }
    to { transform: translateY(-14px); opacity: 0; }
  }
  @media (prefers-reduced-motion: reduce) {
    .fill, .trail, .shield { transition: none; }
    .low .track, .pop { animation: none; }
  }
</style>
