<script lang="ts">
  /**
   * v0.35.5: the place of an Hourkeeper in a fight: the glass with the Sand, and a strip of time. To the left lie the turns that can be taken
   * back, with what each of them would bring and what it costs; to the right everything that is still to come: owed turns and blows on their way.
   * Below them the skills in no slot. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import {
    STOP_COST, backCost, backGives, backLevel, backRefuse, backTop, borrowRefuse, debtPct, debtPrice, debtTop, debtsLeft, isFuture, isLend, isRepay, isStop, onTheWay, owed, payRefuse,
    sandPct, sandTop, stopRefuse,
  } from '../lib/hours';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';

  let { cm, turn, level, hp, max, healPow = 0, omen = null, ring = false, kit, cd, busy = false, live = true, onact }: {
    cm: ClassMech; /** the turn (the round in the ring) */ turn: number; level: number; hp: number; max: number; healPow?: number;
    /** the blow the foe has announced for this turn */ omen?: string | null; ring?: boolean;
    /** the skills in no slot: the clock, or borrowing and paying */ kit: Skill[]; cd: (id: string) => number;
    busy?: boolean; /** is it your turn? */ live?: boolean; onact: (a: `back:${number}` | `skill:${string}`) => void;
  } = $props();

  const KEYS = ['C', 'X', 'F', 'T', 'Y'];
  const n = $derived(cm.n ?? 0);
  const top = $derived(sandTop(cm));
  const soon = $derived(n < top);

  // --- What has been --------------------------------------------------------------------------
  /** The furthest turn first, the last one next to now. */
  const past = $derived(Array.from({ length: backTop(cm) }, (_, i) => backTop(cm) - i).map((k) => ({ k, no: backRefuse(cm, k, level), g: backGives(cm, k, hp, max, healPow) })));
  /** The one worth most for its Sand; it lights up when it is worth the Sand at all. */
  const best = $derived.by(() => {
    let k = 0, v = 0.04;
    for (const p of past) if (!p.no && p.g) { const w = p.g.hp / Math.max(1, max) / backCost(p.k); if (w > v) { v = w; k = p.k; } }
    return k;
  });
  function because(k: number, no: 'level' | 'memory' | 'sand' | null): string {
    return no === 'level' ? __t('from level {0}', [backLevel(k)]) : no === 'memory' ? __t('no such turn yet') : no === 'sand' ? __t('needs {0} Sand', [backCost(k)]) : '';
  }

  // --- What is still to come --------------------------------------------------------------------
  const debts = $derived(debtsLeft(cm, turn, ring));
  const blows = $derived(onTheWay(cm));
  const cells = $derived(Array.from({ length: Math.min(6, Math.max(3, ...debts.map((d) => d.late), ...blows.map((b) => b.left)) + 1) }, (_, i) => ({
    i, owe: debts.filter((d) => d.late === i).length + (i === 0 && cm.du && !debts.some((d) => d.late === 0) ? 1 : 0), mine: blows.filter((b) => b.left === i),
  })));
  const ahead = $derived(isFuture(cm) || blows.length > 0);
  const due = $derived(!!cm.du);
  const debtText = $derived.by(() => {
    const d = debts[0];
    if (!d) return __t('You owe nobody anything.');
    if (due) return __t('It has come for its turn: it strikes once more when this turn ends.');
    if (ring) return __t('Your rival can take a turn back at any time, and hits harder the longer they wait. In {0} they do it by themselves.', [plural(d.late, 'round', 'rounds')]);
    return d.soon < d.late ? __t('The foe comes for the first one in {0}, and sooner if you fall under half of your health.', [plural(d.late, 'turn', 'turns')]) : __t('The foe comes for the first one in {0}.', [plural(d.late, 'turn', 'turns')]);
  });

  // --- The skills in no slot -----------------------------------------------------------------------
  const stop = $derived(kit.find(isStop)), lend = $derived(kit.find(isLend)), repay = $derived(kit.find(isRepay));
  const noStop = $derived(stop ? stopRefuse(cm, cd(stop.id)) : null), noLend = $derived(borrowRefuse(cm, turn)), noPay = $derived(payRefuse(cm));

  function onKey(e: KeyboardEvent) {
    const t = e.target as HTMLElement | null;
    if (!live || busy || e.ctrlKey || e.metaKey || e.altKey || (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA'))) return;
    const k = e.key.toUpperCase(), i = KEYS.indexOf(k) + 1;
    if (i > 0) { if (past.some((p) => p.k === i && !p.no)) { e.preventDefault(); onact(`back:${i}`); } return; }
    if (k === 'V') { const s = stop && !noStop ? stop : lend && !noLend ? lend : null; if (s) { e.preventDefault(); onact(`skill:${s.id}`); } }
    if (k === 'G' && repay && !noPay) { e.preventDefault(); onact(`skill:${repay.id}`); }
  }
</script>

<svelte:window onkeydown={onKey} />

{#snippet price(c: number, have: boolean)}<span class="price" class:have title={__t('{0} Sand', [c])}>{#each { length: c } as _}<i></i>{/each}</span>{/snippet}
{#snippet claw()}<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M5 3c1 6 1 11-1 18M12 2c1 7 1 13-1 20M19 3c1 6 0 12-2 18" /></svg>{/snippet}

<div class="hours">
  <div class="top">
    <svg class="glass" viewBox="0 0 48 64" width="46" height="61" role="img" aria-label={__t('Sand {0} of {1}', [n, top])}>
      <defs><clipPath id="hk-low"><path d="M11 58c0-14 11-17 12-26h2c1 9 12 12 12 26z" /></clipPath><clipPath id="hk-up"><path d="M11 6c0 14 11 17 12 26h2c1-9 12-12 12-26z" /></clipPath></defs>
      <path d="M11 6c0 14 11 17 12 26-1 9-12 12-12 26h26c0-14-11-17-12-26 1-9 12-12 12-26z" class="bulb" />
      <rect x="8" y={6 + (26 * n) / top} width="32" height="30" class="sand far" clip-path="url(#hk-up)" />
      <rect x="8" y={58 - (24 * n) / top} width="32" height="30" class="sand" clip-path="url(#hk-low)" />
      {#if soon}<path d="M24 31V57" class="run" />{/if}
      <path d="M7 5h34M7 59h34" class="frame" /><path d="M9 5v54M39 5v54" class="post" />
    </svg>
    <div class="say">
      <strong>{__t('Sand')}</strong> <span class="num">{n}/{top}</span><Info label="Sand"><p>You start a fight with 1 Sand and gain 1 every turn, 6 at most.</p><p><strong>Take a turn back</strong>: 1 turn for 2 Sand, from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since the start of that turn comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone, and a blow of yours that missed lands after all.</p><p>A turn that has been taken back is forgotten. You cannot take the same one back twice.</p></Info>
      <div class="small muted">{soon ? __t('+1 every turn.') : __t('The glass is full: spend some.')}{#if sandPct(cm) > 0}{' '}{__t('What you hold adds {0}% damage.', [sandPct(cm)])}{/if}</div>
      <div class="small">{past.some((p) => p.g) ? __t('Pick a turn to take back. It takes no turn.') : __t('Nothing has happened yet. You remember the turns from the next one on.')}</div>
    </div>
  </div>

  <div class="strip">
    <div class="past" role="group" aria-label={__t('Turns you can take back')} style="--k:{past.length}">
      {#each past as p (p.k)}
        {@const why = because(p.k, p.no)}
        <button class="turn" class:hot={best === p.k} disabled={busy || !live || !!p.no} onclick={() => onact(`back:${p.k}`)} title={__t('Key {0}. Takes no turn.', [KEYS[p.k - 1] ?? ''])}>
          <strong>{__t('{0} back', [plural(p.k, 'turn', 'turns')])}</strong>
          {#if p.g}
            <span class="bar" aria-hidden="true"><i style="width:{(100 * hp) / Math.max(1, max)}%"></i><i class="gain" style="width:{(100 * p.g.hp) / Math.max(1, max)}%"></i></span>
            <span class="small gives">{p.g.hp > 0 ? __t('+{0} HP', [p.g.hp.toLocaleString()]) : __t('no health lost')}</span>
            {#if p.g.echo > 0}<span class="small again">{__t('again: {0}', [p.g.echo.toLocaleString()])}</span>{/if}
            {#if p.g.land > 0}<span class="small again">{__t('a miss lands')}</span>{/if}
          {:else}<span class="bar none" aria-hidden="true"></span>{/if}
          {#if why}<span class="small why">{why}</span>{:else}{@render price(backCost(p.k), true)}{/if}
        </button>
      {/each}
    </div>
    {#if ahead}
      <div class="ahead" role="group" aria-label={__t('Still to come')} style="--k:{cells.length}">
        {#each cells as c (c.i)}
          <div class="cell" class:foe={c.owe > 0} class:mine={c.mine.length > 0 && !c.owe}>
            <span class="small when">{c.i === 0 ? __t('now') : __t('in {0}', [c.i])}</span>
            {#if c.owe}<span class="claw" title={__t('The foe strikes once more')}>{#each { length: c.owe } as _}{@render claw()}{/each}</span>{/if}
            {#each c.mine as b}<span class="small later" title={__t('A blow of yours lands')}>✦ {b.pct}%</span>{/each}
          </div>
        {/each}
      </div>
    {/if}
  </div>

  {#if ahead && isFuture(cm)}<div class="small" class:late={due}>{debtText}{#if owed(cm) > 0}{' '}{__t('While you owe: +{0}% damage.', [debtPct(cm)])}{/if}</div>{/if}

  {#if live && (stop || lend)}
    <div class="btns">
      {#if stop}
        <button class="do" class:hot={!noStop && !!omen} disabled={busy || !!noStop} onclick={() => onact(`skill:${stop!.id}`)} title={__t(stop.description)}>
          <strong>{__t(stop.name)}</strong>
          <span class="small">{noStop === 'cd' ? __t('ready in {0}', [cd(stop.id)]) : noStop ? __t('needs {0} Sand', [STOP_COST]) : ring ? __t('they hit softer for a turn') : omen ? __t('no {0}', [omen]) : __t('it drops its move')}</span>
          {#if !noStop}{@render price(STOP_COST, true)}{/if}
        </button>
      {/if}
      {#if lend}
        <button class="do" class:hot={!noLend} disabled={busy || !!noLend} onclick={() => onact(`skill:${lend!.id}`)} title={__t(lend.description)}>
          <strong>{__t(lend.name)}</strong>
          <span class="small">{noLend === 'once' ? __t('once a turn') : noLend ? __t('you owe {0} already', [owed(cm)]) : __t('one more action, and +{0}% damage', [debtPct(cm, owed(cm) + 1)])}</span>
        </button>
      {/if}
      {#if repay}
        <button class="do" class:hot={!noPay && due} disabled={busy || !!noPay} onclick={() => onact(`skill:${repay!.id}`)} title={__t(repay.description)}>
          <strong>{__t(repay.name)}</strong>
          <span class="small">{noPay === 'none' ? __t('nothing to pay') : noPay ? __t('needs {0} Sand', [debtPrice(cm)]) : __t('one owed turn less')}</span>
          {#if !noPay}{@render price(debtPrice(cm), true)}{/if}
        </button>
      {/if}
      {#if lend}<span class="small muted owes">{__t('Owed: {0} of {1}', [owed(cm), debtTop(cm)])}</span>{/if}
    </div>
  {/if}
</div>

<style>
  .hours { --s: #dcb77f; --d: #8a6a35; --f: #d0584c; display: grid; gap: 0.5rem; padding: 0.55rem 0.6rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--s) 42%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, var(--s) 13%, var(--panel-2)), var(--panel-2) 60%); }
  .top { display: flex; align-items: center; gap: 0.7rem; min-width: 0; }
  .glass { flex: none; }
  .bulb { fill: color-mix(in srgb, #bfe0ea 14%, transparent); stroke: color-mix(in srgb, #dff2f7 60%, transparent); stroke-width: 1.4; }
  .sand { fill: var(--s); }
  .sand.far { opacity: 0.55; }
  .run { stroke: var(--s); stroke-width: 1.6; stroke-dasharray: 2 2.500; animation: run 0.9s linear infinite; }
  @keyframes run { to { stroke-dashoffset: -4.500; } }
  @media (prefers-reduced-motion: reduce) { .run { animation: none; } }
  .frame { stroke: var(--d); stroke-width: 5; stroke-linecap: round; }
  .post { stroke: var(--d); stroke-width: 1.8; }
  .say { flex: 1 1 12rem; min-width: 0; overflow-wrap: anywhere; }
  .num { font-weight: 700; font-variant-numeric: tabular-nums; color: var(--s); }
  /* The strip of time: what has been, then what is still to come. */
  .strip { display: flex; gap: 0.5rem; min-width: 0; align-items: stretch; }
  .past { flex: 3 1 0; display: grid; grid-template-columns: repeat(var(--k), minmax(0, 1fr)); gap: 0.35rem; min-width: 0; }
  .turn { display: grid; gap: 0.15rem; justify-items: center; align-content: start; text-align: center; min-width: 0; padding: 0.4rem 0.35rem; line-height: 1.25; overflow-wrap: anywhere; }
  .turn.hot { border-color: var(--s); background: color-mix(in srgb, var(--s) 20%, var(--panel-2)); }
  .bar { width: 100%; height: 7px; border-radius: 4px; overflow: hidden; display: flex; background: color-mix(in srgb, var(--f) 34%, #14100c); }
  .bar i { display: block; height: 100%; background: #6f8f5e; }
  .bar .gain { background: #b4e08c; }
  .bar.none { background: repeating-linear-gradient(90deg, color-mix(in srgb, var(--muted) 30%, transparent) 0 4px, transparent 4px 8px); }
  .gives { font-weight: 600; color: var(--good); }
  .again { font-weight: 400; color: var(--s); }
  .turn:disabled .gives, .turn:disabled .again { color: inherit; }
  .why { font-weight: 400; }
  .price { display: inline-flex; gap: 3px; min-height: 0.7rem; align-items: center; }
  .price i { width: 7px; height: 7px; border-radius: 50%; background: var(--s); box-shadow: inset 0 0 0 1px var(--d); }
  .ahead { flex: 2 1 0; display: grid; grid-template-columns: repeat(var(--k), minmax(0, 1fr)); min-width: 0; border-radius: 8px; border: 1px solid var(--line); overflow: hidden; background: color-mix(in srgb, #000 16%, transparent); }
  .cell { display: grid; gap: 0.15rem; justify-items: center; align-content: start; padding: 0.35rem 0.1rem; min-width: 0; text-align: center; line-height: 1.2; }
  .cell + .cell { border-left: 1px dashed color-mix(in srgb, var(--s) 32%, var(--line)); }
  .cell.foe { background: color-mix(in srgb, var(--f) 26%, transparent); }
  .cell.mine { background: color-mix(in srgb, var(--s) 18%, transparent); }
  .when { color: var(--muted); }
  .claw { display: flex; }
  .claw svg { fill: none; stroke: #ff9a8c; stroke-width: 2.600; stroke-linecap: round; }
  .later { color: var(--s); font-weight: 600; white-space: nowrap; }
  .late { color: var(--bad-text); font-weight: 600; }
  .btns { display: flex; flex-wrap: wrap; align-items: stretch; gap: 0.4rem; min-width: 0; }
  .do { flex: 1 1 9rem; display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do .small { font-weight: 400; }
  .do.hot { border-color: var(--s); background: color-mix(in srgb, var(--s) 22%, var(--panel-2)); }
  .owes { align-self: center; }
  @media (max-width: 620px) {
    .strip { flex-direction: column; }
    .past, .ahead { flex: none; }
    .btns { display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr)); }
    .owes { grid-column: 1 / -1; }
  }
</style>
