<script lang="ts">
  /**
   * v0.35.6: the table of an Augur in a fight. Above: the Certainty (an open eye for each) and the deck. On the cloth: the omens that wait, face down,
   * and for a Fatebinder the row of three. Below: the hand, the only skills an Augur can use this turn. Every card can be played, or laid down as an omen:
   * then you say when and what the foe will do. Used by the fight screen and by the ring; `notes` adds what the screen knows about a card (combos and so on).
   */
  import type { Snippet } from 'svelte';
  import type { ClassMech } from '../lib/classmech';
  import {
    FAR_LEVEL, GUESSES, OMEN_LEVEL, deckLeft, isDoom, isLuck, isRedeal, isToss, isWritten, omenFar, omenOf, omenPays, omenRefuse, omenTop, rowPay, rowWith, suitOf, surePct, sureTop, tossMult, tossOdds,
    type Guess, type Suit,
  } from '../lib/omens';
  import { __t } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import SuitMark from './SuitMark.svelte';

  let { cm, turn, level, mana, foe, meant = null, ring = false, hand, all, kit, cd, why, notes, busy = false, live = true, onplay, onact }: {
    cm: ClassMech; /** the turn (the round in the ring) */ turn: number; level: number; mana: number; /** who the omens are about */ foe: string;
    /** what the foe is about to do in this turn, as far as everybody can see */ meant?: Guess | null; ring?: boolean;
    /** the cards in the hand, in their order */ hand: Skill[]; /** every card of the deck, to name the ones on the table */ all: Skill[];
    /** the skills that are no cards */ kit: Skill[]; cd: (id: string) => number; /** why a card cannot be played now ('' when it can) */ why: (s: Skill) => string;
    notes?: Snippet<[Skill]>; busy?: boolean; /** is it your turn? */ live?: boolean; onplay: (s: Skill) => void; onact: (a: `omen:${string}` | `skill:${string}`) => void;
  } = $props();

  const KEYS = ['C', 'X', 'F', 'T', 'Y'];
  const n = $derived(cm.n ?? 0);
  const top = $derived(sureTop(cm));
  const doom = $derived(isDoom(cm)), luck = $derived(isLuck(cm));
  const nameOf = (id?: string) => { const s = all.find((x) => x.id === id); return s ? __t(s.name) : ''; };

  // --- The omens --------------------------------------------------------------------------------
  let laying = $state<string | null>(null);
  const card = $derived(hand.find((s) => s.id === laying) ?? null);
  // The card is gone, or no omen fits any more: close the question.
  $effect(() => { if (laying && (!card || !live || omenRefuse(cm, card, turn, level, mana))) laying = null; });
  const room = $derived(omenTop(cm, level));
  const waiting = $derived(cm.aw ?? []);
  const WHEN = ['this turn', 'next turn', 'in 2 turns'];
  const SIGN: Record<Guess, string> = { a: '⚔', s: '✸', n: '○' };
  const what = (w: Guess) => (ring ? { a: __t('attacks'), s: __t('uses a skill'), n: __t('does neither') } : { a: __t('strikes'), s: __t('special move'), n: __t('does nothing') })[w];
  function pays(p: { dmg: number; heal: number; shield: number; mana: number }): string {
    const out: string[] = [];
    if (p.dmg) out.push(__t('{0}% damage', [p.dmg]));
    if (p.heal) out.push(__t('+{0}% HP', [p.heal]));
    if (p.shield) out.push(__t('shield {0}%', [p.shield]));
    if (p.mana) out.push(__t('+{0}% mana', [p.mana]));
    return out.join(', ');
  }
  function because(s: Skill): string {
    const r = omenRefuse(cm, s, turn, level, mana);
    return r === 'level' ? __t('from level {0}', [OMEN_LEVEL]) : r === 'mute' ? __t('says nothing') : r === 'once' ? __t('one a turn') : r === 'full' ? __t('the table is full') : r === 'mana' ? __t('not enough mana') : '';
  }
  const lay = (k: number, w: Guess) => { if (card) { const id = card.id; laying = null; onact(`omen:${id}:${k}:${w}`); } };

  // --- The row and the coin ----------------------------------------------------------------------
  const row = $derived((cm.rw ?? '').split('') as Suit[]);
  const rowText = $derived.by(() => {
    const two = cm.rw ?? '';
    if (two.length < 2) return __t('Pair +{0}%, three suits +{1}%, one suit +{2}%.', [rowPay(cm, 'ccb')!.pct, rowPay(cm, 'cbs')!.pct, rowPay(cm, 'ccc')!.pct]);
    return two[0] === two[1] ? __t('The same suit again: +{0}%. Any other: +{1}%.', [rowPay(cm, two + two[0])!.pct, rowPay(cm, two + (two[0] === 'c' ? 'b' : 'c'))!.pct])
      : __t('A third suit: +{0}% and a card more. One of these two: +{1}%.', [rowPay(cm, two + (['c', 'b', 's', 'm'].find((x) => !two.includes(x)) ?? 'c'))!.pct, rowPay(cm, two + two[0])!.pct]);
  });
  const written = $derived(kit.find(isWritten)), toss = $derived(kit.find(isToss)), redeal = $derived(kit.find(isRedeal));
  const wait = (s: Skill) => (cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : '');
  const readOut = $derived(waiting.reduce((a, o) => a + omenPays(o, true).dmg, 0));

  function onKey(e: KeyboardEvent) {
    const t = e.target as HTMLElement | null;
    if (!live || busy || e.ctrlKey || e.metaKey || e.altKey || (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA'))) return;
    const k = e.key.toUpperCase(), i = KEYS.indexOf(k), s = hand[i];
    if (k === 'ESCAPE') { laying = null; return; }
    if (i >= 0) { if (s && !because(s)) { e.preventDefault(); laying = laying === s.id ? null : s.id; } return; }
    const go = k === 'V' ? (written && !wait(written) && waiting.length ? written : toss && !wait(toss) ? toss : null) : k === 'G' && redeal && !wait(redeal) ? redeal : null;
    if (go) { e.preventDefault(); onact(`skill:${go.id}`); }
  }
</script>

<svelte:window onkeydown={onKey} />

{#snippet eye(open: boolean)}<svg viewBox="0 0 32 20" width="27" height="17" class="eye" class:open aria-hidden="true">{#if open}<path d="M2 10Q16-5 30 10 16 25 2 10z" /><circle cx="16" cy="10" r="4.600" /><circle cx="16" cy="10" r="1.700" class="dot" />{:else}<path d="M3 8q13 10 26 0M8 12l-2 3.500M16 13.500V18M24 12l2 3.500" />{/if}</svg>{/snippet}
{#snippet back(size: number)}<svg viewBox="0 0 40 56" width={size} height={size * 1.4} class="back" aria-hidden="true"><rect x="1" y="1" width="38" height="54" rx="4.500" class="b0" /><rect x="4" y="4" width="32" height="48" rx="2.500" class="b1" /><path d="M4 16L20 4l16 12M4 40l16 12 16-12M4 28L20 14l16 14-16 14z" class="b2" /><path d="M11 28q9-9 18 0-9 9-18 0z" class="b3" /><circle cx="20" cy="28" r="2.600" class="b4" /></svg>{/snippet}

<div class="omens" class:luck>
  <div class="top">
    <div class="sure">
      <span class="eyes" role="img" aria-label={__t('Certainty {0} of {1}', [n, top])}>{#each { length: top } as _, i}{@render eye(i < n)}{/each}</span>
      <span class="say"><strong>{__t('Certainty')}</strong> <span class="num">{n}/{top}</span>{' '}<span class="small muted">{n > 0 ? __t('+{0}% damage', [surePct(cm)]) : __t('+{0}% damage for each', [surePct(cm, 1)])}</span><Info label="The hand and the omens"><p>Your equipped skills are a deck. You hold three of them, and at the start of every turn your hand is full again. A card you play stays away for 2 turns at least.</p><p><strong>An omen</strong>: lay a card face down and say what the foe is going to do, and when. It costs the mana of the card and no turn. If you are right, the card strikes by itself, just before the foe does, and you gain 1 Certainty. If you are wrong, nothing happens{luck ? ' and the card comes back into your hand' : ' and you lose 1 Certainty'}.</p><p>The further ahead and the bolder the guess, the harder it strikes. If you stun the foe after you have said that it will do nothing, that counts too.</p></Info></span>
    </div>
    <span class="piles small muted" title={__t('In the deck, and played cards that come back later')}>{@render back(17)} {deckLeft(cm)}<span class="gone">{@render back(17)}</span> {cm.dc?.length ?? 0}</span>
  </div>

  {#if room > 0 || luck}
    <div class="cloth">
      {#if room > 0}
        <div class="table" role="group" aria-label={__t('Omens that wait')}>
          {#each waiting as o, i (`${o.s}-${i}`)}
            <div class="omen" class:due={o.l <= 1}>
              {@render back(34)}
              <span class="ot"><strong>{nameOf(o.s)}</strong><span class="small">{o.w ? `${SIGN[o.w]} ${what(o.w)}` : ''}, <b>{__t(WHEN[o.l - 1] ?? '')}</b></span><span class="small muted">{pays(omenPays(o))}</span></span>
            </div>
          {/each}
          {#each { length: Math.max(0, room - waiting.length) } as _}<div class="omen free small muted"><span class="hole"></span>{__t('room for an omen')}</div>{/each}
        </div>
      {/if}
      {#if luck}
        <div class="row3" title={__t('Every card you play joins the row. The third one closes it.')}>
          <span class="slots" role="img" aria-label={__t('The row')}>{#each { length: 3 } as _, i}<span class="slot" class:full={!!row[i]} class:next={i === row.length}>{#if row[i]}<SuitMark suit={row[i]} size={20} />{/if}</span>{/each}</span>
          <span class="small">{rowText}{#if cm.rf}{' '}<strong class="paid">{__t('Your next blow: +{0}%.', [Math.round(100 * cm.rf)])}</strong>{/if}</span>
        </div>
      {/if}
    </div>
  {/if}

  {#if card}
    <div class="ask" role="group" aria-label={__t('What will {0} do?', [foe])}>
      <div class="q"><strong>{__t('What will {0} do?', [foe])}</strong> <span class="small muted">{__t(card.name)} · {card.mana ? __t('{0} mana', [card.mana]) : __t('no mana')}</span><button class="link small" onclick={() => (laying = null)}>{__t('Take it back')}</button></div>
      <div class="grid">
        <span></span>
        {#each GUESSES as w (w)}<span class="small hd"><span class="sign" aria-hidden="true">{SIGN[w]}</span> {what(w)}</span>{/each}
        {#each WHEN as t, i (t)}
          <span class="small wh">{__t(t)}</span>
          {#each GUESSES as w (w)}
            {@const g = omenOf(cm, card, i + 1, w, ring)}
            <button class="g" class:known={i === 0 && meant === w} disabled={busy || i + 1 > omenFar(level)} onclick={() => lay(i + 1, w)}>
              {#if i + 1 > omenFar(level)}<span class="small">{__t('level {0}', [FAR_LEVEL])}</span>{:else if g}<strong>{pays(g)}</strong>{/if}
              {#if i === 0 && meant === w && !ring}<span class="small">{__t('looks like it')}</span>{/if}
            </button>
          {/each}
        {/each}
      </div>
    </div>
  {/if}

  <div class="hand" role="group" aria-label={__t('Your hand')} style="--k:{Math.max(3, hand.length)}">
    {#each hand as s, i (s.id)}
      {@const no = why(s)}{@const mute = because(s)}{@const suit = suitOf(s)}{@const pay = rowWith(cm, suit)}
      <div class="card" class:up={laying === s.id} class:off={!!no} data-suit={suit}>
        <button class="face" disabled={busy || !live || !!no} onclick={() => onplay(s)} title={__t(s.description)}>
          <span class="ix"><b>{i + 1}</b><SuitMark {suit} size={16} /></span>
          <span class="pic"><SkillIcon skill={s} size={46} dim={!!no} /></span>
          <span class="tx">
            <strong>{__t(s.name)}</strong>
            <span class="small muted">{no || (s.mana ? __t('{0} mana', [s.mana]) : __t('no mana'))}</span>
            {#if pay}<span class="small pay" class:big={pay.k === 'same'}>❖ {__t('closes the row: +{0}%', [pay.pct])}</span>{/if}
            {@render notes?.(s)}
            <SkillFacts skill={s} compact />
          </span>
        </button>
        {#if live}<button class="lay small" disabled={busy || !!mute} aria-expanded={laying === s.id} onclick={() => (laying = laying === s.id ? null : s.id)} title={KEYS[i] ? __t('Lay it face down and say what the foe will do (key {0}). Takes no turn.', [KEYS[i]]) : undefined}><span class="mo" aria-hidden="true">☽</span> {mute || __t('Foretell')}</button>{/if}
      </div>
    {:else}<p class="small muted">{__t('Your hand is empty. A new one comes with the next turn.')}</p>{/each}
  </div>

  {#if live && (written || toss)}
    <div class="btns">
      {#if written}
        <button class="do" class:hot={!wait(written) && waiting.length > 0} disabled={busy || !!wait(written) || !waiting.length} onclick={() => onact(`skill:${written!.id}`)} title={__t(written.description)}>
          <strong>{__t(written.name)}</strong><span class="small">{wait(written) || (waiting.length ? (readOut ? __t('all of it happens now: {0}% of attack', [readOut]) : __t('all of it happens now')) : __t('nothing foretold yet'))}</span>
        </button>
      {/if}
      {#if toss}
        <button class="do coin" class:hot={!wait(toss) && tossOdds(cm) >= 70} disabled={busy || !!wait(toss)} onclick={() => onact(`skill:${toss!.id}`)} title={__t(toss.description)}>
          <strong>{__t(toss.name)}</strong><span class="small">{wait(toss) || __t('{0}% to win: blows ×{1} this turn', [tossOdds(cm), tossMult(cm)])}</span>
        </button>
      {/if}
      {#if redeal}
        <button class="do" disabled={busy || !!wait(redeal)} onclick={() => onact(`skill:${redeal!.id}`)} title={__t(redeal.description)}>
          <strong>{__t(redeal.name)}</strong><span class="small">{wait(redeal) || __t('a new hand')}</span>
        </button>
      {/if}
      {#if cm.fl !== undefined}<span class="small fell" class:lost={!cm.fl}>{cm.fl ? __t('Heads: every blow of this turn ×{0}.', [cm.fl]) : __t('Tails: no blow of this turn is worth anything.')}</span>{/if}
    </div>
  {/if}
</div>

<style>
  .omens { --a: #4fc3c9; --g: #e2bd4a; display: grid; gap: 0.5rem; padding: 0.55rem 0.6rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--a) 42%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, var(--a) 13%, var(--panel-2)), var(--panel-2) 60%); min-width: 0; }
  .omens.luck { --a: #57c4a4; }
  .top { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0.3rem 0.7rem; min-width: 0; }
  .sure { display: flex; flex-wrap: wrap; align-items: center; gap: 0.25rem 0.55rem; min-width: 0; }
  .eyes { display: inline-flex; gap: 2px; }
  .eye { fill: none; stroke: color-mix(in srgb, var(--a) 45%, var(--muted)); stroke-width: 1.700; stroke-linecap: round; }
  .eye.open { stroke: #eafcfb; }
  .eye.open path { fill: color-mix(in srgb, var(--a) 40%, #0d1a1c); }
  .eye.open circle { fill: var(--a); stroke: none; }
  .eye.open .dot { fill: #06181a; }
  .num { font-weight: 700; font-variant-numeric: tabular-nums; color: var(--a); }
  .piles { display: inline-flex; align-items: center; gap: 0.3rem; font-variant-numeric: tabular-nums; }
  .piles .gone { display: inline-flex; margin-left: 0.45rem; opacity: 0.45; }
  .back { flex: none; }
  .b0 { fill: #efe7d3; } .b1 { fill: color-mix(in srgb, var(--a) 52%, #10262b); } .b2 { fill: none; stroke: color-mix(in srgb, #fff 34%, transparent); stroke-width: 1; }
  .b3 { fill: #efe7d3; } .b4 { fill: #143136; }
  /* The cloth: omens on the left, the row on the right. */
  .cloth { display: flex; flex-wrap: wrap; gap: 0.5rem 0.8rem; align-items: center; padding: 0.45rem 0.55rem; border-radius: 8px; background: radial-gradient(120% 160% at 20% 0, color-mix(in srgb, var(--a) 26%, #0f1d1e), #101715 75%); border: 1px solid color-mix(in srgb, var(--a) 26%, #000); min-width: 0; }
  .table { flex: 3 1 17rem; display: grid; grid-template-columns: repeat(auto-fit, minmax(10.5rem, 1fr)); gap: 0.45rem; min-width: 0; }
  .omen { display: flex; align-items: center; gap: 0.5rem; min-width: 0; min-height: 48px; }
  .omen .back { filter: drop-shadow(0 2px 3px #000a); }
  .omen.due .back { transform: rotate(-4deg) translateY(-1px); }
  .omen.due b { color: var(--g); }
  .ot { display: grid; line-height: 1.25; min-width: 0; overflow-wrap: anywhere; }
  .hole { flex: none; width: 34px; height: 47.600px; border-radius: 4px; border: 1.500px dashed color-mix(in srgb, var(--a) 42%, transparent); }
  .row3 { flex: 2 1 13rem; display: flex; align-items: center; gap: 0.55rem; min-width: 0; }
  .slots { display: inline-flex; gap: 4px; flex: none; }
  .slot { width: 27px; height: 38px; display: grid; place-items: center; border-radius: 4px; border: 1.500px dashed color-mix(in srgb, var(--g) 40%, transparent); }
  .slot.full { border-style: solid; border-color: #efe7d3; background: #221d17; }
  .slot.next { border-color: var(--g); }
  .paid { color: var(--g); }
  /* The question: when, and what. */
  .ask { display: grid; gap: 0.4rem; padding: 0.5rem 0.55rem; border-radius: 8px; border: 1px solid var(--a); background: color-mix(in srgb, var(--a) 12%, var(--panel)); min-width: 0; }
  .q { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.2rem 0.6rem; }
  .q .link { margin-left: auto; }
  .grid { display: grid; grid-template-columns: minmax(3.6rem, max-content) repeat(3, minmax(0, 1fr)); gap: 0.35rem; align-items: stretch; min-width: 0; }
  .hd { text-align: center; line-height: 1.2; overflow-wrap: anywhere; }
  .hd .sign { display: block; font-size: 1.1rem; color: var(--a); }
  .wh { align-self: center; color: var(--muted); }
  .g { display: grid; justify-items: center; align-content: center; gap: 0.05rem; padding: 0.4rem 0.25rem; min-height: 44px; min-width: 0; line-height: 1.2; overflow-wrap: anywhere; text-align: center; }
  .g.known { border-color: var(--g); background: color-mix(in srgb, var(--g) 15%, var(--panel-2)); }
  .g .small { font-weight: 400; color: var(--muted); }
  /* The hand. */
  .hand { display: grid; grid-template-columns: repeat(var(--k), minmax(0, 1fr)); gap: 0.5rem; min-width: 0; align-items: stretch; }
  .card { display: grid; grid-template-rows: 1fr auto; min-width: 0; border-radius: 10px; overflow: hidden; border: 1.500px solid color-mix(in srgb, var(--s) 55%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, var(--s) 17%, #1b1a20), #17161a 55%); box-shadow: inset 0 0 0 3px #17161a, inset 0 0 0 4px color-mix(in srgb, var(--s) 24%, transparent); transition: transform 0.12s ease-out; }
  .card[data-suit='c'] { --s: #7cc7ea; } .card[data-suit='b'] { --s: #d9d4c7; } .card[data-suit='s'] { --s: #f2a34c; } .card[data-suit='m'] { --s: #b9a0ff; }
  .card.up { transform: translateY(-5px); border-color: var(--a); }
  .card.off { filter: saturate(0.6); }
  @media (prefers-reduced-motion: reduce) { .card { transition: none; } }
  .face { position: relative; display: grid; justify-items: center; align-content: start; gap: 0.35rem; padding: 0.6rem 0.55rem 0.5rem; background: none; border: 0; border-radius: 0; text-align: center; min-width: 0; }
  .face:hover:not(:disabled) { background: color-mix(in srgb, var(--s) 14%, transparent); }
  .ix { position: absolute; left: 0.5rem; top: 0.45rem; display: grid; justify-items: center; gap: 1px; line-height: 1; color: var(--s); }
  .tx { display: grid; grid-template-columns: minmax(0, 1fr); justify-items: center; gap: 0.15rem; min-width: 0; line-height: 1.25; overflow-wrap: anywhere; }
  .tx :global(.facts) { justify-content: center; font-weight: 400; }
  .tx :global(.ct) { white-space: normal; }
  .pay { color: var(--g); font-weight: 600; }
  .pay.big { text-shadow: 0 0 8px color-mix(in srgb, var(--g) 60%, transparent); }
  .lay { border-width: 1px 0 0; border-radius: 0; border-color: color-mix(in srgb, var(--s) 28%, var(--line)); background: color-mix(in srgb, var(--a) 10%, #17161a); color: color-mix(in srgb, var(--a) 70%, var(--text)); padding: 0.4rem 0.3rem; min-width: 0; overflow-wrap: anywhere; }
  .lay:hover:not(:disabled) { background: color-mix(in srgb, var(--a) 24%, #17161a); }
  .lay:disabled { color: var(--muted); }
  .btns { display: flex; flex-wrap: wrap; align-items: stretch; gap: 0.4rem; min-width: 0; }
  .do { flex: 1 1 11rem; display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do .small { font-weight: 400; }
  .do.hot { border-color: var(--a); background: color-mix(in srgb, var(--a) 22%, var(--panel-2)); }
  .do.coin.hot { border-color: var(--g); background: color-mix(in srgb, var(--g) 20%, var(--panel-2)); }
  .fell { flex: 1 1 100%; color: var(--g); font-weight: 600; }
  .fell.lost { color: var(--bad); }
  @media (max-width: 620px) {
    .hand { grid-template-columns: minmax(0, 1fr); gap: 0.4rem; }
    .card { grid-template-rows: none; grid-template-columns: minmax(0, 1fr) 4.9rem; }
    .card.up { transform: none; }
    .face { grid-template-columns: 1.1rem auto minmax(0, 1fr); justify-items: start; align-items: start; text-align: left; gap: 0.45rem; padding: 0.5rem 0.45rem; }
    .ix { position: static; }
    .pic :global(svg) { width: 38px; height: 38px; }
    .tx { justify-items: start; }
    .tx :global(.facts) { justify-content: flex-start; }
    .lay { border-width: 0 0 0 1px; display: grid; justify-items: center; align-content: center; gap: 0.1rem; line-height: 1.2; }
    .mo { font-size: 1.35rem; }
    .cloth, .table, .row3 { flex: none; }
    .cloth { flex-direction: column; align-items: stretch; }
    .btns { display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr)); }
    .fell { grid-column: 1 / -1; }
    .grid { grid-template-columns: minmax(2.9rem, 3.6rem) repeat(3, minmax(0, 1fr)); gap: 0.25rem; }
  }
</style>
