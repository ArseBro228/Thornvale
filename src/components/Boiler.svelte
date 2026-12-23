<script lang="ts">
  /**
   * v0.35.1: the Artificer's instruments in a fight: the dial of the boiler with its valve, and the belt of a Flaskmaster with
   * four reagents (tap two and throw) and the recipes found so far. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { REAGENTS, isVent, mixKey, mixOf, mixReady, pressTop, pressZone, reagent, vialTop } from '../lib/boiler';
  import { __t } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';

  let { cm, kit, known = [], why, busy = false, live = true, ondo }: {
    cm: ClassMech; /** the skills in no slot: the vent, and the mixtures of a Flaskmaster */ kit: Skill[]; known?: string[];
    /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string; busy?: boolean; /** is it your turn? */ live?: boolean; ondo: (s: Skill) => void;
  } = $props();

  const n = $derived(cm.n ?? 0);
  const top = $derived(pressTop(cm));
  const zone = $derived(pressZone(cm));
  const vent = $derived(kit.find(isVent));
  const mixes = $derived(kit.filter((s) => mixOf(s)));
  const word = $derived(zone === 'burst' ? __t('It bursts when your next turn begins. Let the steam out, or defend.')
    : n + 2 >= top ? __t('One more skill and it bursts.')
    : zone === 'hot' ? __t('The needle is in the red.')
    : zone === 'warm' ? __t('The steam is up.') : __t('Still cold.'));

  // The dial: 200 degrees of it, from the left over the top to the right.
  const at = (v: number, r: number) => { const a = (Math.PI / 180) * (170 + (200 * v) / top); return [60 + r * Math.cos(a), 58 + r * Math.sin(a)]; };
  const arc = (a: number, b: number, r: number) => { const [x, y] = at(a, r), [z, w] = at(b, r); return `M${x.toFixed(1)} ${y.toFixed(1)}A${r} ${r} 0 ${(200 * (b - a)) / top > 180 ? 1 : 0} 1 ${z.toFixed(1)} ${w.toFixed(1)}`; };
  const tick = (v: number) => { const [x, y] = at(v, 47), [z, w] = at(v, v % 5 === 0 || v === top ? 38 : 42); return `M${x.toFixed(1)} ${y.toFixed(1)}L${z.toFixed(1)} ${w.toFixed(1)}`; };

  let pick = $state<string[]>([]);
  const both = $derived(pick.length === 2 ? mixKey(pick[0], pick[1]) : null);
  const mix = $derived(both ? mixes.find((s) => mixOf(s) === both) : undefined);
  const isKnown = (s: Skill) => known.includes(mixOf(s)!) || !!cm.mx?.includes(mixOf(s)!);
  const book = $derived(mixes.filter(isKnown));
  const have = (id: string) => cm.v?.[id as 'e'] ?? 0;
  /** How many of this one are left once the ones already in hand are taken. */
  const spare = (id: string) => have(id) - pick.filter((x) => x === id).length;
  function take(id: string) {
    if (pick.length === 2) pick = [id];
    else if (spare(id) > 0) pick = [...pick, id];
    else pick = pick.filter((x) => x !== id);
  }
  function go(s: Skill) { pick = []; ondo(s); }
</script>

<div class="boiler {zone}" class:flask={mixes.length > 0}>
  <div class="press">
    <svg viewBox="0 0 120 74" width="120" height="74" role="img" aria-label={__t('Pressure {0} of {1}', [n, top])}>
      <defs><clipPath id="dial"><rect x="0" y="0" width="120" height="71" /></clipPath></defs>
      <g clip-path="url(#dial)"><circle cx="60" cy="58" r="56" class="rim" /><circle cx="60" cy="58" r="51" class="face" /></g>
      <path d="M5.500 71H114.500" class="foot" />
      <path d={arc(0, 3, 47)} class="z cold" /><path d={arc(3, top - 3, 47)} class="z warm" /><path d={arc(top - 3, top, 47)} class="z red" />
      {#each { length: top + 1 } as _, i}<path d={tick(i)} class="tick" class:big={i % 5 === 0} />{/each}
      <g class="needle" style="transform: rotate({-100 + (200 * n) / top}deg)"><path d="M58.4 60L60 17L61.6 60Z" /></g>
      <circle cx="60" cy="58" r="5" class="pin" />
    </svg>
    <div class="say">
      <div><strong>Pressure</strong> <span class="num">{n}/{top}</span><Info label="Pressure"><p>Every turn adds 1 Pressure, and so does every skill. Each point makes your machines 8% stronger and your mixtures 5%.</p><p>When it reaches the top, the boiler bursts at the start of your turn: a hard blow to the foe, 18% of your own max HP, and dents in every machine. Defending lets 2 out. The valve lets out everything in one blow.</p></Info></div>
      <div class="small word">{word}</div>
      {#if n > 0}<div class="small muted">{cm.k === 'flask' ? __t('Mixtures +{0}%', [5 * n]) : __t('Machines +{0}%', [8 * n])}</div>{/if}
    </div>
    {#if vent && live}
      {@const no = why(vent)}
      <button class="vent" class:hot={!no && n + 2 >= top} disabled={busy || !!no} onclick={() => go(vent!)} title={__t(vent.description)}>
        <strong>{__t(vent.name)}</strong>
        <span class="small">{no || (n < 3 ? __t('needs 3 Pressure') : __t('{0}% fire damage', [Math.round(100 * (vent?.mult ?? 0) * n)]))}</span>
      </button>
    {/if}
  </div>

  {#if mixes.length && live}
    <div class="belt" role="group" aria-label="Your reagents">
      {#each REAGENTS as r (r.id)}
        {@const k = have(r.id)}
        {@const held = pick.filter((x) => x === r.id).length}
        <button class="vial" class:on={held > 0} style="--c:{r.color}" disabled={busy || (k < 1 && !held)} aria-pressed={held > 0} onclick={() => take(r.id)}>
          <svg viewBox="0 0 34 44" width="34" height="44" aria-hidden="true">
            <defs><clipPath id="v{r.id}"><path d="M13 5h8v11l8 18a5 5 0 0 1-5 7H10a5 5 0 0 1-5-7l8-18z" /></clipPath></defs>
            <g clip-path="url(#v{r.id})"><rect x="0" y="0" width="34" height="44" class="glass" /><rect x="0" y={41 - (29 * k) / vialTop(cm)} width="34" height="30" fill={r.color} class="fill" /></g>
            <path d="M13 5h8v11l8 18a5 5 0 0 1-5 7H10a5 5 0 0 1-5-7l8-18z" class="edge" /><rect x="11" y="2" width="12" height="4" rx="1.5" class="cork" />
          </svg>
          <span class="rn">{__t(r.name)}</span>
          <span class="small muted">{k}/{vialTop(cm)}{held === 2 ? ' ×2' : ''}</span>
        </button>
      {/each}
    </div>
    <div class="mix">
      {#if pick.length === 0}
        <span class="small muted">Tap two reagents, or the same one twice.{#if book.length < mixes.length}{' '}{__t('{0} of {1} mixtures found.', [book.length, mixes.length])}{/if}</span>
      {:else if !mix}
        <span class="small">{__t('{0} and…', [__t(reagent(pick[0]).name)])}</span><button class="small" onclick={() => (pick = [])}>Put it back</button>
      {:else}
        {@const no = why(mix)}
        <div class="what"><strong>{isKnown(mix) ? __t(mix.name) : __t('Never mixed before')}</strong>
          <span class="small muted">{isKnown(mix) ? __t(mix.description) : __t('Only one way to find out.')}</span>
          {#if isKnown(mix)}<SkillFacts skill={mix} compact />{/if}</div>
        <button class="primary" disabled={busy || !!no} onclick={() => go(mix!)}>{no || __t('Throw it')}</button>
      {/if}
    </div>
    {#if book.length}
      <div class="book" role="group" aria-label="Recipes you know">
        {#each book as s (s.id)}
          {@const m = mixOf(s)!}
          <button class="recipe small" disabled={busy || !mixReady(cm, m) || !!why(s)} onclick={() => go(s)} title={__t(s.description)}><i style="--c:{reagent(m[0]).color}"></i><i style="--c:{reagent(m[1]).color}"></i>{__t(s.name)}</button>
        {/each}
      </div>
    {/if}
  {/if}
</div>

<style>
  .boiler { --z: #b98b4e; display: grid; gap: 0.55rem; padding: 0.5rem 0.7rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--z) 55%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, #b98b4e 9%, var(--panel-2)), var(--panel-2)); }
  .boiler.hot { --z: #e8973a; }
  .boiler.burst { --z: #e0553c; }
  .press { display: flex; align-items: center; gap: 0.7rem; min-width: 0; }
  .press svg { flex: none; width: 108px; height: auto; }
  .rim { fill: #8a642f; stroke: #d2a764; stroke-width: 1.5; }
  .face { fill: #efe4cb; stroke: #5d421d; stroke-width: 1; }
  .z { fill: none; stroke-width: 5; }
  .z.cold { stroke: #9fb0b8; }
  .z.warm { stroke: #d9a441; }
  .z.red { stroke: #c23d2b; }
  .tick { stroke: #4b3819; stroke-width: 1; }
  .tick.big { stroke-width: 1.8; }
  .needle { transform-origin: 60px 58px; transition: transform 0.5s cubic-bezier(0.3, 1.5, 0.5, 1); }
  .needle path { fill: #2b2013; }
  .pin { fill: #d2a764; stroke: #4b3819; stroke-width: 1; }
  .foot { stroke: #d2a764; stroke-width: 3; stroke-linecap: round; }
  .burst .needle { animation: shake 0.18s linear infinite alternate; }
  @keyframes shake { from { translate: -0.6px 0; } to { translate: 0.6px 0; } }
  @media (hover: none), (prefers-reduced-motion: reduce) { .burst .needle { animation: none; } .needle { transition: none; } }
  .say { flex: 1 1 auto; min-width: 0; display: grid; gap: 0.1rem; }
  .num { font-variant-numeric: tabular-nums; font-weight: 700; color: var(--z); }
  .hot .word, .burst .word { color: var(--z); font-weight: 600; }
  .vent { flex: 0 1 auto; display: grid; gap: 0.1rem; justify-items: center; text-align: center; border-color: var(--z); min-width: 0; }
  .vent.hot { background: color-mix(in srgb, var(--z) 30%, var(--panel-2)); }
  .belt { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.4rem; }
  .vial { min-width: 0; display: grid; justify-items: center; gap: 0.05rem; padding: 0.35rem 0.05rem; border-color: color-mix(in srgb, var(--c) 45%, var(--line)); }
  .vial.on { background: color-mix(in srgb, var(--c) 26%, var(--panel-2)); border-color: var(--c); }
  .rn { overflow-wrap: anywhere; line-height: 1.15; letter-spacing: -0.02em; font-size: max(0.8rem, var(--fs-min)); }
  .glass { fill: rgba(255, 255, 255, 0.07); }
  .fill { transition: y 0.4s; }
  .edge { fill: none; stroke: #cfd6da; stroke-width: 1.6; opacity: 0.8; }
  .cork { fill: #a87b48; }
  .mix { display: flex; align-items: center; gap: 0.6rem; min-height: 2.2rem; }
  .mix .what { flex: 1; min-width: 0; display: grid; gap: 0.1rem; }
  .mix > button { margin-left: auto; flex: none; }
  .book { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .recipe { display: inline-flex; align-items: center; gap: 0.25rem; padding: 0.25rem 0.55rem; }
  .recipe i { width: 9px; height: 9px; border-radius: 50%; background: var(--c); }
  .recipe i + i { margin: 0 0.15rem 0 -5px; }
  @media (max-width: 520px) {
    .press { flex-wrap: wrap; }
    .press svg { width: 92px; }
    .vent { flex: 1 1 100%; grid-auto-flow: column; justify-content: center; gap: 0.5rem; align-items: baseline; }
  }
</style>
