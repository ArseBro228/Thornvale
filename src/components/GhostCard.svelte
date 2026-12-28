<script lang="ts">
  /**
   * v0.35.7: a Deathless in a fight: the candles, the body (standing with its hero in it, waiting, or lying down), and the ghost beside it. Under them
   * the door between the two, and what the subclass collects: Breath and scars, or Coins. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { COINS_LIGHT, RISES, bodyDown, bodyHp, breathPct, candleTop, candles, coinPct, coinTop, isCross, isFerryman, isRevenant, isTear, outPct, outside, relightIn, riseHp, risesLeft, scarPct, scars, stepRefuse, tearPct, toll, turnsOut } from '../lib/ghosts';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';

  let { cm, hp, max, turn, kit, why, busy = false, live = true, ondo, onswap }: {
    cm: ClassMech; /** health on the bar of the hero, and the most there can be */ hp: number; max: number; /** the turn (the round in the ring) */ turn: number;
    /** Tear Loose or The Crossing, in no slot */ kit: Skill[]; /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string;
    busy?: boolean; /** is it your turn? */ live?: boolean; ondo: (s: Skill) => void; onswap: () => void;
  } = $props();

  const out = $derived(outside(cm)), down = $derived(bodyDown(cm)), ring = $derived(!!cm.rg);
  const wk = $derived(candles(cm)), wm = $derived(candleTop(cm)), left = $derived(turnsOut(cm)), light = $derived(relightIn(cm));
  const life = $derived(Math.max(0, Math.round(bodyHp(cm, hp)))), share = $derived(Math.max(0, Math.min(100, (100 * life) / Math.max(1, max))));
  const n = $derived(cm.n ?? 0), rev = $derived(isRevenant(cm)), fer = $derived(isFerryman(cm));
  const no = $derived(stepRefuse(cm, turn));
  const act = $derived(kit.find((s) => isTear(s) || isCross(s)));
  const sc = $derived(scars(cm)), get = $derived(toll(cm)), rise = $derived(riseHp(cm));
  /** What going through the door would do now. */
  const gain = $derived.by(() => {
    if (no === 'done') return __t('you have been through that door this turn');
    if (no === 'down') return __t('it lies down, there is nothing to step into');
    if (no === 'dark') return __t('no candle burns');
    if (!out) return __t('+{0}% damage, for {1}', [outPct(cm), plural(wk, 'turn', 'turns')]);
    if (!fer) return __t('you can be hit and healed again');
    return n > 0 ? __t('Coins: {0}% of attack and +{1}% HP', [get.dmg, get.heal]) + (n >= COINS_LIGHT && wk < wm && !ring ? ' · ' + __t('lights a candle') : '') : __t('no Coins to collect yet');
  });
  const say = $derived.by(() => {
    if (down) return ring ? __t('Nobody can hurt you now. When the last candle goes out, you fall.') : __t('Nobody can hurt you now. A kill gets your body up with {0}% HP. When the last candle goes out, you fall.', [rise.kill]);
    if (out) return ring ? __t('+{0}% damage, and only half of a blow finds you. No Defend, no belt.', [outPct(cm)]) : __t('+{0}% damage, and blows go right through you. No Defend, no belt.', [outPct(cm)]);
    if (light !== null) return __t('The next candle lights in {0}.', [plural(light, 'turn', 'turns')]);
    return wk > 0 ? __t('If you fall while a candle burns, only your body falls.') : __t('No candle burns. If you fall now, you fall.');
  });
</script>

<div class="ghosts" class:out class:down>
  <div class="scene" aria-hidden="true">
    <svg viewBox="0 0 120 84">
      <ellipse class="ground" cx="60" cy="76" rx="54" ry="6" />
      {#if down}<g class="body"><path d="M22 70q2-9 14-9h30q12 0 17 5l13-1q5 1 4 5z" /><circle cx="16" cy="65" r="7.500" /><path class="arm" d="M44 62q10 8 20 2" /></g>
      {:else}<g class="body"><circle cx="44" cy="25" r="8" /><path d="M31 74q-2-34 13-38q15 4 13 38z" /><path class="arm" d="M35 48q9 7 18 0" /></g>{/if}
      <g class="ghost"><path d="M66 70V34q0-17 15-17t15 17v36l-5-5-5 5-5-5-5 5-5-5z" /><circle class="eye" cx="76" cy="33" r="2.300" /><circle class="eye" cx="86" cy="33" r="2.300" /></g>
    </svg>
  </div>
  <div class="mid">
    <div class="ttl"><strong>{down ? __t('Your body is down') : out ? __t('Out of your body') : __t('In your body')}</strong><Info label="Candles"><p>Once a turn, for no turn, you step out of your body or back into it. Outside you hit harder and blows go right through you (in the ring half of a blow still finds you). You have no hands there: no Defend and no belt. Skills that heal you reach your body.</p><p>Every turn that you end outside costs a candle. When the last one goes out, you are back in your body. In your body a candle lights again every few turns, but not in the ring.</p><p>A blow that would kill you only fells your body while a candle burns. You fight on as long as the candles last, and a kill gets your body up again.</p></Info></div>
    <div class="wicks" role="img" aria-label={__t('{0} of {1} candles burn', [wk, wm])}>
      {#each { length: wm } as _, i}<svg class="wick" class:on={i < wk} class:last={out && i === wk - 1} viewBox="0 0 18 40"><path class="wax" d="M4 18q5-3 10 0v18q-5 3-10 0z" /><path class="drip" d="M4 20q2 6 3 0" /><path class="thread" d="M9 17v-4" /><path class="flame" d="M9 2q5 6 3.500 9.500q-1.500 3-3.500 3t-3.500-3q-1-3.500 3.500-9.500z" /></svg>{/each}
      {#if out}<span class="small left" class:late={left <= 1}>{__t('{0} left', [plural(left, 'turn', 'turns')])}</span>{/if}
    </div>
    <div class="bar" role="img" aria-label={__t('{0} of {1} HP', [life.toLocaleString(), max.toLocaleString()])}><i style:width="{share}%" class:low={share < 30}></i><span>{__t('Body')} {life.toLocaleString()} / {max.toLocaleString()}</span></div>
    {#if rev}
      <div class="coll"><span class="small">{__t('Breath')}</span><span class="air" role="img" aria-label={__t('{0} of {1}', [n, 100])}><i style:width="{Math.min(100, n)}%"></i></span><b class="small">{n}</b></div>
      <div class="small muted">{#if n > 0}{__t('+{0}% damage', [breathPct(cm)])}{' · '}{/if}{risesLeft(cm) <= 0 ? __t('it will not lift your body again in this fight') : __t('at 100 your fallen body gets up with {0}% HP ({1} of {2})', [rise.breath, risesLeft(cm), RISES])}{#if sc}{' · '}<span class="scar">{plural(sc, 'scar', 'scars')}: {__t('+{0}% damage', [scarPct(cm)])}</span>{/if}</div>
    {:else if fer}
      <div class="coll"><span class="small">{__t('Coins')}</span><span class="pips" role="img" aria-label={__t('{0} of {1}', [n, coinTop(cm)])}>{#each { length: coinTop(cm) } as _, i}<i class:on={i < n}></i>{/each}</span></div>
      <div class="small muted">{down ? __t('A Coin pays for a turn when the last candle flickers.') : n > 0 ? __t('+{0}% damage while they lie on the foe', [coinPct(cm)]) : __t('Every turn that you end outside leaves one on the foe.')}</div>
    {/if}
  </div>
  <div class="end">
    <div class="small say">{say}</div>
    {#if live}
      <div class="btns">
        {#if !down}<button class="do" class:hot={!no && out && fer && n >= COINS_LIGHT} disabled={busy || !!no} onclick={onswap} title={__t('Key C. Takes no turn, once a turn.')}>
          <strong>{out ? __t('Step back in') : __t('Step out')}</strong><span class="small">{gain}</span>
        </button>{/if}
        {#if act}<button class="do" disabled={busy || !!why(act)} onclick={() => ondo(act!)} title={__t(act.description)}>
          <strong>{__t(act.name)}</strong><span class="small">{why(act) || (isTear(act) ? __t('{0}% of attack, takes no turn', [tearPct(cm, hp, max)]) : __t('2 Coins, and the foe does not strike'))}</span>
        </button>{/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .ghosts { --g: #b7c9a2; --f: #ffc766; display: grid; grid-template-columns: 132px minmax(0, 1fr) minmax(0, 1.1fr); gap: 0.4rem 0.8rem; align-items: center; padding: 0.55rem 0.6rem; border-radius: 10px;
    border: 1px solid var(--line); background: linear-gradient(100deg, color-mix(in srgb, var(--g) 13%, var(--panel-2)), var(--panel-2) 55%); transition: background 0.4s, border-color 0.4s; }
  .out { border-color: color-mix(in srgb, var(--g) 60%, transparent); background: linear-gradient(100deg, color-mix(in srgb, var(--g) 28%, var(--panel-2)), color-mix(in srgb, var(--g) 8%, var(--panel-2))); box-shadow: 0 0 14px color-mix(in srgb, var(--g) 26%, transparent); }
  .down { border-color: color-mix(in srgb, var(--bad) 60%, transparent); }
  .scene svg { display: block; width: 100%; }
  .ground { fill: color-mix(in srgb, #000 40%, transparent); }
  .body { fill: color-mix(in srgb, var(--g) 34%, #4a4338); stroke: color-mix(in srgb, var(--g) 60%, #000); stroke-width: 1.500; transition: opacity 0.4s; }
  .arm { fill: none; }
  .out .body { opacity: 0.55; }
  .down .body { opacity: 0.9; }
  .ghost { fill: color-mix(in srgb, #fff 70%, var(--g)); opacity: 0; translate: -36px 6px; transition: opacity 0.4s, translate 0.5s; }
  .eye { fill: #26301f; }
  .out .ghost { opacity: 0.85; translate: 0 0; animation: hover 3.200s ease-in-out infinite; }
  @keyframes hover { 0%, 100% { transform: none; } 50% { transform: translateY(-4px); } }
  .mid, .end { min-width: 0; display: grid; gap: 0.25rem; overflow-wrap: anywhere; }
  .ttl strong { color: color-mix(in srgb, var(--g) 80%, var(--text)); }
  .wicks { display: flex; align-items: flex-end; gap: 0.25rem; }
  .wick { width: 16px; height: 34px; overflow: visible; }
  .wax { fill: color-mix(in srgb, #e9dfc4 45%, #55503f); }
  .drip, .thread { fill: none; stroke: #8b8265; stroke-width: 1.200; stroke-linecap: round; }
  .flame { fill: transparent; transform-origin: 9px 14px; }
  .wick.on .wax { fill: #efe5c9; }
  .wick.on .flame { fill: var(--f); filter: drop-shadow(0 0 4px var(--f)); animation: burn 1.700s ease-in-out infinite; }
  .wick.on:nth-child(2) .flame { animation-delay: -0.6s; }
  .wick.on:nth-child(3) .flame { animation-delay: -1.1s; }
  .wick.last .flame { animation-duration: 0.7s; }
  @keyframes burn { 0%, 100% { transform: none; } 35% { transform: scale(0.92, 1.080) skewX(3deg); } 70% { transform: scale(1.050, 0.93) skewX(-3deg); } }
  .left { margin-left: 0.3rem; align-self: center; font-weight: 600; white-space: nowrap; }
  .late { color: var(--bad-text); }
  .bar { position: relative; height: 1.05rem; border-radius: 4px; overflow: hidden; background: color-mix(in srgb, var(--muted) 22%, transparent); }
  .bar i { position: absolute; inset: 0 auto 0 0; background: linear-gradient(180deg, #d99a86, #b1503f 45%, #74302a); transition: width 0.3s; }
  .out .bar i { filter: saturate(0.6) brightness(0.8); }
  .bar i.low { background: linear-gradient(180deg, #e98a7a, #c2453b 45%, #7d2722); }
  .bar span { position: relative; display: block; text-align: center; font-size: 0.78rem; line-height: 1.05rem; font-weight: 700; font-variant-numeric: tabular-nums; color: #fff; text-shadow: 0 0 3px #000, 0 1px 2px #000; white-space: nowrap; }
  .coll { display: flex; align-items: center; gap: 0.45rem; }
  .air { flex: 1 1 auto; height: 8px; border-radius: 4px; overflow: hidden; background: color-mix(in srgb, var(--muted) 22%, transparent); }
  .air i { display: block; height: 100%; background: linear-gradient(90deg, color-mix(in srgb, var(--g) 60%, #000), color-mix(in srgb, var(--g) 70%, #fff)); transition: width 0.3s; }
  .pips { display: inline-flex; gap: 4px; }
  .pips i { width: 13px; height: 13px; border-radius: 50%; border: 1px solid #e0b93f; }
  .pips i.on { background: radial-gradient(circle at 35% 30%, #fff1b8, #e0b93f 55%, #8d6c17); }
  .scar { color: #e2a08f; }
  .btns { display: grid; grid-template-columns: repeat(auto-fit, minmax(8rem, 1fr)); gap: 0.4rem; }
  .do { display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do.hot { border-color: #e0b93f; background: linear-gradient(100deg, color-mix(in srgb, #e0b93f 26%, var(--panel-2)), var(--panel-2)); }
  @media (max-width: 760px) {
    .ghosts { grid-template-columns: 96px minmax(0, 1fr); }
    .end { grid-column: 1 / -1; }
  }
  @media (prefers-reduced-motion: reduce) { .out .ghost, .wick.on .flame { animation: none; } }
</style>
