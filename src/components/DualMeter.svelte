<script lang="ts">
  /**
   * One bar for health and mana. HP holds the left half and mana the right half; both are
   * anchored at the middle, so lost HP empties from the left edge inward (left to right)
   * and spent mana empties from the right edge inward (right to left).
   * Heroes without mana get a plain full-width HP bar.
   * A pale trail follows each change, numbers float up, shields sit beside the HP fill,
   * and the HP half glows when it is low.
   */
  let {
    hp,
    maxHp,
    mana = 0,
    maxMana = 0,
    shield = 0,
    ally = false,
    size = 'md',
    label = '',
    floaters = true,
    hits = true,
    labels = true,
  }: {
    hp: number;
    maxHp: number;
    mana?: number;
    maxMana?: number;
    shield?: number;
    ally?: boolean;
    size?: 'lg' | 'md' | 'sm' | 'xs';
    label?: string;
    floaters?: boolean;
    /** false = the changes of health are shown somewhere else (the battle scene) */ hits?: boolean;
    labels?: boolean;
  } = $props();

  const clamp = (n: number) => Math.max(0, Math.min(100, n));
  const hasMana = $derived((maxMana ?? 0) > 0);
  const hpMax = $derived(Math.max(1, maxHp || 1));
  const mpMax = $derived(Math.max(1, maxMana || 1));
  const hpPct = $derived(clamp((hp / hpMax) * 100));
  const mpPct = $derived(hasMana ? clamp((mana / mpMax) * 100) : 0);
  const shieldPct = $derived(Math.max(0, Math.min(100 - hpPct, ((shield ?? 0) / hpMax) * 100)));
  const low = $derived(hp > 0 && hpPct <= 25);
  const fmt = (n: number) => (n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e4 ? `${Math.round(n / 1e3)}k` : String(Math.round(n)));

  // Floating numbers, one stream per side.
  type Pop = { id: number; d: number; side: 'hp' | 'mp' };
  let seq = 0;
  let pops = $state<Pop[]>([]);
  function pop(side: Pop['side'], d: number) {
    const id = ++seq;
    pops = [...pops.slice(-3), { id, d, side }];
    setTimeout(() => (pops = pops.filter((p) => p.id !== id)), 1100);
  }
  let prevHp: number | null = null;
  let prevMp: number | null = null;
  $effect(() => {
    const v = hp;
    if (prevHp !== null && v !== prevHp && floaters && hits) pop('hp', v - prevHp);
    prevHp = v;
  });
  $effect(() => {
    const v = mana;
    if (prevMp !== null && v !== prevMp && floaters && hasMana) pop('mp', v - prevMp);
    prevMp = v;
  });
</script>

<div class="dm {size}" class:ally class:low class:solo={!hasMana} class:empty={hp <= 0}>
  <div class="dmbar">
  <div class="track">
    <div
      class="half hp"
      role="meter"
      aria-label="Health"
      aria-valuenow={Math.round(hp)}
      aria-valuemin={0}
      aria-valuemax={hpMax}
    >
      <div class="run" style:--p="{hpPct}%"><div class="trail"></div><div class="fill"></div></div>
      {#if shieldPct > 0}<div class="shield" style="{hasMana ? 'right' : 'left'}:{hpPct}%; width:{shieldPct}%"></div>{/if}
      <div class="ticks"></div>
      <div class="txt">
        {#if labels}<span class="name">{label || 'HP'}</span>{/if}
        <span class="num">{fmt(hp)}<span class="of">/{fmt(maxHp)}</span>{#if shield > 0}<span class="sh">{' '}+{fmt(shield)}</span>{/if}</span>
      </div>
    </div>
    {#if hasMana}
      <div class="gap" aria-hidden="true"></div>
      <div
        class="half mp"
        role="meter"
        aria-label="Mana"
        aria-valuenow={Math.round(mana)}
        aria-valuemin={0}
        aria-valuemax={mpMax}
      >
        <div class="run" style:--p="{mpPct}%"><div class="trail"></div><div class="fill"></div></div>
        <div class="ticks"></div>
        <div class="txt">
          <span class="num">{fmt(mana)}<span class="of">/{fmt(maxMana)}</span></span>
          {#if labels}<span class="name">Mana</span>{/if}
        </div>
      </div>
    {/if}
  </div>
  {#each pops as p (p.id)}
    <span class="pop {p.side}" class:up={p.d > 0}>{p.d > 0 ? '+' : '−'}{fmt(Math.abs(p.d))}</span>
  {/each}
  </div>
</div>

<style>
  /* v0.40.3: the numbers in the bars were 10 and 9 pixels; the bars grow with them. */
  .dm {
    --h: calc(6px + 12px * var(--fs-scale));
    --hp1: #5f9e4e; --hp2: #98cf7c;
    --mp1: #2c66a8; --mp2: #6aaeee;
    --trail-hp: rgba(255, 236, 200, 0.55);
    --trail-mp: rgba(190, 220, 255, 0.5);
    min-width: 0;
  }
  .dmbar { position: relative; container-type: inline-size; }
  /* Two halves on a small card: what there is, without "of how much". */
  @container (max-width: 8rem) { .half .of { display: none; } }
  .dm.lg { --h: 22px; }
  .dm.sm { --h: 10px; }
  .dm.xs { --h: calc(4px + 12px * var(--fs-scale)); }
  .dm.ally { --hp1: #55904a; --hp2: #86bf72; }
  .dm.low { --hp1: #a8452f; --hp2: #e07b4f; }

  .track {
    display: flex;
    height: var(--h);
    border-radius: calc(var(--h) / 2);
    background: linear-gradient(#0d0c0a, #1a1814);
    box-shadow: inset 0 1px 3px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(255, 255, 255, 0.06);
    overflow: hidden;
  }
  .half { position: relative; flex: 1 1 0; min-width: 0; }
  .gap { flex: 0 0 2px; background: #0a0908; box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.05); }

  /* HP is anchored at the middle (right edge of its half) and empties from the left. */
  .shield { position: absolute; top: 0; bottom: 0; }
  /* Moved, not resized: health that grows back every second would lay the page out again 50 times a second. */
  .run { position: absolute; inset: 0; overflow: hidden; }
  .fill, .trail { position: absolute; inset: 0; transform: translateX(calc(var(--p) - 100%)); }
  .dm:not(.solo) .hp .fill, .dm:not(.solo) .hp .trail { transform: translateX(calc(100% - var(--p))); }

  .fill { transition: transform 0.22s ease-out; box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.35), inset 0 -2px 3px rgba(0, 0, 0, 0.25); }
  .trail { transition: transform 0.55s ease-in 0.35s; }
  .hp .fill { background: linear-gradient(180deg, var(--hp2), var(--hp1)); }
  .mp .fill { background: linear-gradient(180deg, var(--mp2), var(--mp1)); }
  .hp .trail { background: var(--trail-hp); }
  .mp .trail { background: var(--trail-mp); }
  .shield {
    background: repeating-linear-gradient(135deg, rgba(200, 230, 255, 0.85) 0 4px, rgba(140, 190, 240, 0.7) 4px 8px);
    transition: left 0.22s ease-out, right 0.22s ease-out, width 0.22s ease-out;
  }

  .ticks {
    position: absolute;
    inset: 0;
    background: linear-gradient(90deg, transparent calc(50% - 1px), rgba(0, 0, 0, 0.35) 50%, transparent calc(50% + 1px));
    pointer-events: none;
  }
  .solo .ticks {
    background: linear-gradient(90deg, transparent calc(25% - 1px), rgba(0, 0, 0, 0.35) 25%, transparent calc(25% + 1px),
      transparent calc(50% - 1px), rgba(0, 0, 0, 0.35) 50%, transparent calc(50% + 1px),
      transparent calc(75% - 1px), rgba(0, 0, 0, 0.35) 75%, transparent calc(75% + 1px));
  }
  .sm .ticks { display: none; }

  .txt {
    position: absolute;
    inset: 0;
    display: flex;
    align-items: center;
    padding: 0 0.55em;
    font-size: calc(var(--h) * 0.62);
    line-height: 1;
    color: #fff;
    text-shadow: 0 1px 2px rgba(0, 0, 0, 0.9);
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
    pointer-events: none;
  }
  .txt { gap: 0.45em; }
  .hp .txt { justify-content: flex-start; }
  .mp .txt { justify-content: flex-end; }
  .solo .hp .txt { justify-content: space-between; }
  .md .txt { font-size: calc(12px * var(--fs-scale)); }
  .xs .txt { font-size: calc(12px * var(--fs-scale)); padding: 0 0.6em; }
  .name { font-weight: 600; letter-spacing: 0.03em; opacity: 0.9; overflow: hidden; text-overflow: ellipsis; min-width: 0; }
  .num { flex: none; }
  .sm .txt { display: none; }
  .num { font-weight: 600; }
  .of { opacity: 0.9; font-weight: 400; }
  .sh { color: #cfe6ff; }

  .low .hp { animation: pulse 1.2s ease-in-out infinite; }
  .empty .hp { opacity: 0.55; }
  @keyframes pulse {
    0%, 100% { box-shadow: none; }
    50% { box-shadow: inset 0 0 0 1px rgba(224, 110, 80, 0.85), inset 0 0 8px rgba(224, 110, 80, 0.55); }
  }

  .pop {
    position: absolute;
    bottom: calc(100% + 1px);
    font-size: 12px;
    font-weight: 700;
    color: #ffb4a0;
    text-shadow: 0 1px 2px #000;
    pointer-events: none;
    animation: rise 1.1s ease-out forwards;
  }
  /* Numbers rise near the middle, away from the labels at the ends. */
  .pop.hp { right: calc(50% + 0.4em); }
  .pop.mp { left: calc(50% + 0.4em); color: #a8d0ff; }
  .solo .pop.hp { right: 0.4em; }
  .pop.hp.up { color: #b8f0a0; }
  .sm .pop { display: none; }
  @keyframes rise {
    from { transform: translateY(0); opacity: 1; }
    to { transform: translateY(-14px); opacity: 0; }
  }
  @media (prefers-reduced-motion: reduce) {
    .fill, .trail, .shield { transition: none; }
    .low .hp, .pop { animation: none; }
  }
</style>
