<script lang="ts">
  import { DMG_INFO, type BattleLine, type DmgType } from '../lib/types';
  import { partyLine } from '../lib/logtext.svelte';
  import { num } from '../lib/num';
  import { __t } from '../lib/i18n/index.svelte';
  import { FIGURES, cutAt, lineStyle, marked, sideOf, sums, turns, withoutName, type Side, type Tone } from '../lib/battlelog';
  import NavIcon, { type NavIconName } from './NavIcon.svelte';

  let {
    lines,
    live = false,
    names = {},
    me = '',
    foe = '',
  }: { lines: BattleLine[]; live?: boolean; names?: Record<string, string>; me?: string; /** the monster in front: names what it does */ foe?: string } = $props();
  let box: HTMLElement | undefined = $state();

  // Keep the newest line in view, also when the log opens with the fight already over (v0.40.3: it stood at turn 1 again).
  $effect(() => {
    void lines.length;
    if (box) box.scrollTop = box.scrollHeight;
  });

  const ICON: Record<Side, NavIconName> = { hero: 'swords', pet: 'paw', foe: 'skull', info: 'flag' };
  interface Amount { text: string; tone: Tone; color: string; crit: boolean }
  interface Row { i: number; before: string; after: string; amount: Amount | null; style: string }
  interface Group { i: number; side: Side; who: string; cap: string; rows: Row[] }

  function row(l: BattleLine, i: number): Row & { cap: string } {
    const plain = partyLine(l, names, me);
    const fig = l.k ? FIGURES[l.k] : undefined;
    const m = marked(l);
    const value = Number(fig ? l.p?.[fig.i] : 0);
    const cut = m ? cutAt(partyLine(m, names, me), plain, value) : null;
    let before = cut ? cut[0] : plain, after = cut ? cut[1] : '', cap = '';
    const short = withoutName(l.k, before, foe);
    if (short !== null) { before = short; cap = foe; }
    let amount: Amount | null = null;
    if (cut && fig) {
      const el = fig.el === undefined ? '' : String(l.p?.[fig.el] ?? '').trim();
      amount = {
        text: num(value), tone: fig.tone,
        color: fig.tone === 'dealt' && el && el !== 'physical' ? (DMG_INFO[el as DmgType]?.color ?? '') : '',
        crit: fig.crit === true || (fig.crit !== undefined && !!l.p?.[fig.crit]),
      };
    }
    return { i, before, after, amount, style: lineStyle(l.k), cap };
  }

  /** The lines of one turn that follow each other and are about the same side stand together. */
  function groups(ls: BattleLine[], from: number): Group[] {
    const out: Group[] = [];
    ls.forEach((l, j) => {
      const side = sideOf(l);
      const who = l.n && l.n !== me && side !== 'foe' ? (names[l.n] ?? '') : '';
      const r = row(l, from + j);
      let g = out[out.length - 1];
      if (!g || g.side !== side || g.who !== who) out.push((g = { i: from + j, side, who, cap: '', rows: [] }));
      if (r.cap) g.cap = r.cap;
      // Another hero of a party heads their lines, unless every one of them says the name anyway.
      if (who && !(r.before + r.after).includes(who)) g.cap = who;
      g.rows.push(r);
    });
    return out;
  }

  const blocks = $derived(turns(lines).map((t) => ({ t: t.t, from: t.from, sum: sums(t.lines, me), groups: groups(t.lines, t.from) })));
</script>

<!-- v0.40.3: what happens in a fight is read out; the box can be scrolled with the keyboard. -->
<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
<div class="blog" bind:this={box} tabindex="0" role={live ? 'log' : 'region'} aria-label="Fight log" aria-live={live ? 'polite' : 'off'} aria-relevant="additions">
<ol>
  {#each blocks as b, n (b.from)}
    <li class="turn" class:now={live && n === blocks.length - 1}>
      <div class="head">
        <span class="no">{b.t === 0 ? 'Ambush' : `Turn ${b.t}`}</span>
        <!-- The sums only repeat the lines: a screen reader has those. -->
        <span class="sums" aria-hidden="true">
          {#if b.sum.dealt}<span class="sum dealt" title="Damage dealt"><NavIcon name="swords" size={11} />{num(b.sum.dealt)}</span>{/if}
          {#if b.sum.taken}<span class="sum taken" title="Health you lost">−{num(b.sum.taken)} {__t('HP')}</span>{/if}
          {#if b.sum.healed}<span class="sum heal" title="Health you got back">+{num(b.sum.healed)} {__t('HP')}</span>{/if}
        </span>
      </div>
      {#each b.groups as g (g.i)}
        <div class="group {g.side}">
          <span class="ic" aria-hidden="true"><NavIcon name={ICON[g.side]} size={13} /></span>
          <div class="says">
            {#if g.cap}<span class="who">{g.cap}</span>{/if}
            {#each g.rows as r (r.i)}
              <p class={r.style}>{#if r.style === 'warn'}<span class="alarm" aria-hidden="true"><NavIcon name="warn" size={14} /></span>{/if}{r.before}{#if r.amount}<b class="amt {r.amount.tone}" class:crit={r.amount.crit} style={r.amount.color ? `--c:${r.amount.color}` : null}>{r.amount.text}</b>{/if}{r.after}</p>
            {/each}
          </div>
        </div>
      {/each}
    </li>
  {/each}
</ol>
</div>

<style>
  ol { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.4rem; }
  .blog { padding: 0.4rem; max-height: 32vh; overflow: auto; background: var(--bg); border-radius: var(--r-2); font-size: 0.9rem; }

  /* A turn is a card, and its number stays in sight while its lines are read. */
  .turn { background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-2); padding-bottom: 0.3rem; }
  .turn.now { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  .head { position: sticky; top: -0.4rem; z-index: 1; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0 0.4rem; padding: 0.15rem 0.5rem; background: var(--panel-2); border-radius: calc(var(--r-2) - 1px) calc(var(--r-2) - 1px) 0 0; }
  .no { color: var(--muted); font-size: max(0.75rem, var(--fs-min)); font-weight: 600; text-transform: uppercase; letter-spacing: 0.08em; }
  .now .no { color: var(--accent); }
  .sums { display: flex; flex-wrap: wrap; gap: 0 0.6rem; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; font-variant-numeric: tabular-nums; }
  .sum { display: inline-flex; align-items: center; gap: 0.2rem; white-space: nowrap; }
  .sum.dealt { color: var(--accent); }
  .sum.taken { color: var(--bad-text); }
  .sum.heal { color: var(--good); }

  /* Who it is about: a sign and a line down the side, in the colour of the side. The words stay plain. */
  .group { --side: var(--accent); display: grid; grid-template-columns: 20px minmax(0, 1fr); gap: 0.35rem; padding: 0.3rem 0.4rem 0 0.35rem; }
  .group.pet { --side: var(--good); }
  .group.foe { --side: var(--bad); }
  .group.info { --side: var(--muted); }
  .ic { display: grid; place-items: center; align-self: start; width: 20px; height: 20px; border-radius: 50%; color: var(--side); background: color-mix(in srgb, var(--side) 18%, transparent); }
  .says { min-width: 0; border-left: 2px solid color-mix(in srgb, var(--side) 45%, transparent); padding-left: 0.45rem; overflow-wrap: anywhere; }
  .who { display: block; font-size: max(0.72rem, var(--fs-min)); font-weight: 600; line-height: 1.3; color: var(--muted); }
  .foe .who { color: var(--bad-text); }
  p { margin: 0; padding: 0.08rem 0; line-height: 1.4; }
  .info p { color: var(--accent); }

  .amt { --c: var(--accent); display: inline-block; padding: 0 0.28em; border-radius: var(--r-1); text-align: center; font-weight: 700; font-variant-numeric: tabular-nums; line-height: 1.3; color: var(--c); background: color-mix(in srgb, var(--c) 17%, transparent); }
  .amt.taken, .amt.hurt, .amt.foeheal { --c: var(--bad-text); }
  .amt.heal, .amt.mend { --c: var(--good); }
  .amt.mana { --c: var(--rare); }
  .amt.guard { --c: var(--common); }
  .amt.crit { font-size: 1.15em; border: 1px solid var(--c); }

  /* What must not be missed. */
  p.combo { margin: 0.15rem 0; padding: 0.2rem 0.4rem; border-radius: var(--r-1); color: var(--accent); font-weight: 600; background: color-mix(in srgb, var(--accent) 13%, transparent); }
  p.warn { margin: 0.15rem 0; padding: 0.25rem 0.4rem; border-radius: var(--r-1); border: 1px solid color-mix(in srgb, var(--bad) 70%, transparent); color: var(--text); background: color-mix(in srgb, var(--bad) 16%, transparent); }
  .alarm { display: inline-block; vertical-align: -0.15em; margin-right: 0.3em; color: var(--bad-text); }
  p.fall { font-weight: 700; }

  /* A phone gives the log what the fight leaves over: every line of height counts. */
  @media (max-width: 860px) {
    .blog { padding: 0.25rem; }
    .head { top: -0.25rem; padding-block: 0.05rem; }
    .turn { padding-bottom: 0.15rem; }
    .group { padding-top: 0.15rem; }
    p { padding-block: 0.04rem; line-height: 1.3; }
    /* The foe's name stands over the fight already; its sign and colour say which lines are its. Still read out. */
    .says { position: relative; }
    .foe .who { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
  }
</style>
