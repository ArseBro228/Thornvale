<script lang="ts">
  /**
   * v0.40.8: the others of your party in a fight, 1 to 19 of them, as one kind of tile: the name in full, health with a thin line
   * of mana under it, and one sign for what they do. A tap aims your help at a hero, a second tap turns it back to you.
   * On a phone a party of more than seven shows the five worst off; the sixth tile opens everybody.
   */
  import { untrack } from 'svelte';
  import { onBack } from '../lib/modal';
  import { screen } from '../lib/screen.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { SHOWN, SIGN, columns, doing, hpPart, isLow, isReady, nameStep, shortList, wideColumns, worstFirst, type Doing } from '../lib/mates';
  import { className, type PartyHero } from '../lib/types';

  let { mates, turn, aim = null, canAim = false, total, standing, share = 1, onaim }: {
    mates: PartyHero[]; /** the short list is sorted anew when this changes */ turn: number; /** the hero who gets your help */ aim?: string | null;
    /** you have a skill that helps one hero */ canAim?: boolean; /** heroes in the fight, you too */ total: number; standing: number; /** what each gets of a win */ share?: number;
    onaim: (h: PartyHero | null) => void;
  } = $props();

  const says = (d: Doing) => ({ fallen: __t('fallen'), left: __t('left'), ghost: __t('outside their body'), away: __t('away: instinct plays'), guard: __t('defending'), ready: __t('ready'), thinking: __t('choosing…') })[d];
  const folded = $derived(screen.phone && mates.length > SHOWN);
  const order = $derived.by(() => { void turn; return untrack(() => worstFirst(mates)); });
  const shown = $derived(folded ? shortList(mates, order, aim) : mates);
  const cols = $derived(screen.phone ? columns(folded ? SHOWN : mates.length) : wideColumns(mates.length));
  const ready = $derived(mates.filter(isReady).length);
  let open = $state(false);
  $effect(() => { if (!folded) open = false; });

  function pick(h: PartyHero) {
    open = false;
    onaim(aim === h.character_id ? null : h);
  }
  /** It lies over the log and the buttons, down to the edge of the screen at most; Back and Escape fold it. */
  function sheet(node: HTMLElement) {
    node.style.maxHeight = `${Math.max(200, innerHeight - node.getBoundingClientRect().top - 8)}px`;
    node.focus({ preventScroll: true });
    return onBack(node);
  }
</script>

{#snippet tile(h: PartyHero)}
  {@const d = doing(h)}
  {@const aimed = aim === h.character_id}
  <button class="mate s{nameStep(h.name)}" class:out={h.status !== 'active'} class:ready={d === 'ready' || d === 'guard'} class:low={isLow(h)} class:aimed disabled={h.status !== 'active' || !canAim}
    aria-pressed={canAim ? aimed : undefined} onclick={() => pick(h)}
    aria-label="{h.name}: {h.hp.toLocaleString()} / {h.max_hp.toLocaleString()}, {says(d)}"
    title="{h.name} · {className(h.class)} {h.level} · {h.hp.toLocaleString()} / {h.max_hp.toLocaleString()} · {says(d)}{canAim && h.status === 'active' ? ` · ${aimed ? __t('tap: help yourself again') : __t('tap: your heals and shields go here')}` : ''}">
    <span class="nm">{h.name}<span class="cl">{' '}{className(h.class)} {h.level}</span></span>
    <span class="bars">
      <span class="hp"><i style:transform="scaleX({hpPart(h)})"></i>{#if h.shield > 0 && h.status === 'active'}<b style:width="{Math.min(100, Math.round((h.shield / Math.max(1, h.max_hp)) * 100))}%"></b>{/if}</span>
      {#if h.max_mana > 0}<span class="mp"><i style:transform="scaleX({h.status === 'active' ? Math.min(1, h.mana / h.max_mana) : 0})"></i></span>{/if}
    </span>
    {#if h.pets?.length}
      <span class="pets" aria-hidden="true">{#each h.pets.slice(0, 2) as p, i (i)}<span class:down={!!p.max_hp && (p.hp ?? 0) <= 0} style:--p="{Math.round(Math.max(0, Math.min(1, (p.hp ?? 1) / Math.max(1, p.max_hp ?? 1))) * 100)}%">{p.icon}</span>{/each}</span>
    {/if}
    <span class="sign {d}" aria-hidden="true">{aimed && d !== 'away' ? '💚' : SIGN[d]}</span>
  </button>
{/snippet}

<div class="mates" class:folded class:many={mates.length > SHOWN} style:--cols={cols} role="group" aria-label={__t('Your party')}>
  {#each shown as h (h.character_id)}{@render tile(h)}{/each}
  {#if folded}
    <button class="mate all" aria-expanded={open} onclick={() => (open = true)}>
      <span class="nm">{__t('All {0}', [mates.length])}</span><span class="sign">▾</span>
      <span class="sum">{__t('{0} ready', [ready])}</span>
    </button>
  {/if}
  {#if open}
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div class="sheet" role="group" tabindex="-1" aria-label={__t('Everybody in the party')} {@attach sheet} onkeydown={(e) => { if (e.key === 'Escape') { e.stopPropagation(); open = false; } }}>
      <button class="head" onclick={() => (open = false)}>
        <span><strong>{__t('{0} of {1} heroes stand', [standing, total])}</strong> <span class="muted">· {__t('{0} ready', [ready])}</span></span><span aria-hidden="true">▴</span>
      </button>
      <div class="grid">{#each mates as h (h.character_id)}{@render tile(h)}{/each}</div>
      <p class="muted small">{#if canAim}{__t('Tap a hero: your heals and shields go there.')}{' '}{/if}{#if share < 1}{__t('Each gets {0}% of the usual share.', [Math.round(share * 100)])}{/if}</p>
    </div>
  {/if}
</div>
{#if !folded && mates.length > SHOWN}
  <p class="muted small line">{__t('{0} of {1} heroes stand', [standing, total])} · {__t('{0} ready', [ready])}{#if share < 1}{' '}· {__t('each gets {0}% of the usual share', [Math.round(share * 100)])}{/if}</p>
{/if}

<style>
  .mates { position: relative; display: grid; grid-template-columns: repeat(var(--cols), minmax(0, 1fr)); gap: 0.35rem; }
  .many { gap: 0.3rem; }
  .many .mate { padding: 0.24rem 0.4rem 0.32rem; }
  .many .s1 .nm { font-size: max(0.8rem, var(--fs-min)); }
  .many .s2 .nm { font-size: max(0.7rem, var(--fs-min)); letter-spacing: -0.03em; }
  .mate { min-width: 0; min-height: 0; display: grid; grid-template-columns: minmax(0, 1fr) auto auto; gap: 0.22rem 0.35rem; align-items: center; padding: 0.3rem 0.5rem 0.38rem; border-radius: 8px;
    background: var(--panel-2); border: 1px solid var(--line); color: var(--text); text-align: left; line-height: 1.2; font-weight: 400; }
  .mate:disabled { opacity: 1; cursor: default; }
  .nm { grid-column: 1 / -1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; font-size: max(0.86rem, var(--fs-min)); }
  .cl { color: var(--muted); font-size: 0.88em; }
  .many .cl { display: none; }
  .bars { display: grid; gap: 2px; min-width: 0; }
  .hp, .mp { position: relative; display: block; border-radius: 4px; overflow: hidden; background: rgba(0, 0, 0, 0.45); }
  .hp { height: 7px; }
  .mp { height: 2px; }
  .hp i, .mp i { position: absolute; inset: 0; transform-origin: left; background: var(--good); transition: transform 0.35s; }
  .mp i { background: #5a93d8; }
  .hp b { position: absolute; top: 0; left: 0; height: 2px; background: #cfe4ff; }
  .sign { min-width: 1.05em; text-align: center; font-size: 0.85rem; line-height: 1; color: var(--muted); }
  .sign.ready, .sign.guard { color: var(--good); }
  .sign.fallen { color: var(--bad-text); }
  .pets { display: flex; gap: 2px; }
  .pets span { display: grid; justify-items: center; font-size: 0.72rem; line-height: 1; }
  .pets span::after { content: ''; width: 100%; height: 2px; margin-top: 1px; border-radius: 1px; background: linear-gradient(to right, var(--good) var(--p), rgba(0, 0, 0, 0.5) 0); }
  .pets .down { opacity: 0.4; filter: grayscale(1); }
  .ready { border-color: color-mix(in srgb, var(--good) 40%, var(--line)); }
  .low { border-color: var(--bad); background: color-mix(in srgb, var(--bad) 9%, var(--panel-2)); }
  .low .hp i { background: var(--bad); }
  .aimed { border-color: var(--good); box-shadow: 0 0 0 1px var(--good); }
  .out, .out:disabled { opacity: 0.45; }
  .out .nm { text-decoration: line-through; text-decoration-thickness: 1px; }
  .all { background: transparent; border-style: dashed; color: var(--accent); grid-template-columns: minmax(0, 1fr) auto; }
  .all .nm { grid-column: 1; }
  .all .sign { color: inherit; }
  .sum { grid-column: 1 / -1; font-size: max(0.76rem, var(--fs-min)); color: var(--muted); line-height: 1; }
  .line { margin: 0.3rem 0 0; }
  .sheet { position: absolute; inset: -0.4rem -0.4rem auto; z-index: 9; overflow-y: auto; overscroll-behavior: contain; display: grid; gap: 0.4rem; padding: 0.4rem; border-radius: 12px; background: var(--panel); border: 1px solid var(--accent); box-shadow: 0 14px 36px rgba(0, 0, 0, 0.75); outline: none; }
  .sheet p { margin: 0; }
  .sheet p:empty { display: none; }
  .head { display: flex; justify-content: space-between; align-items: center; min-height: 2.3rem; padding: 0.2rem 0.4rem; border: 0; background: transparent; text-align: left; font-weight: 400; }
  .grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.3rem; }
  @media (max-width: 860px) {
    .mates { gap: 0.3rem; }
    .mate { padding: 0.24rem 0.4rem 0.32rem; gap: 0.2rem 0.3rem; }
    /* A name is never cut: three in a row leave 6rem for one, so the longest ones are set smaller. */
    .nm, .many .nm { font-size: calc(0.84rem / var(--fs-scale)); letter-spacing: -0.01em; line-height: 1.05rem; }
    .s1 .nm, .many .s1 .nm { font-size: calc(0.77rem / var(--fs-scale)); }
    .s2 .nm, .many .s2 .nm { font-size: calc(0.69rem / var(--fs-scale)); letter-spacing: -0.03em; }
    .cl { display: none; }
  }
  @media (max-width: 860px) and (max-height: 760px) { .mate { padding: 0.12rem 0.4rem 0.22rem; gap: 0.12rem 0.3rem; } .hp { height: 6px; } }
</style>
