<script lang="ts">
  /**
   * v0.35.9: an Unwritten in a fight: the sentence and its Words on a strip of paper, what lies on the foe and which skill reads it, the buttons that write
   * something else over it, and what the subclass has: the rhyme and the Refrain, or the Corrections and the red line. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { openStates, stateLook, type ComboState, type OpenStates } from '../lib/combos';
  import { STATE_TEXT } from '../lib/combotext';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { DMG_INFO, type DmgType, type Skill } from '../lib/types';
  import { greatPct, isBlank, isPage, isProofreader, isRefrain, isRhymester, isStrike, readsOf, redPct, redTop, reds, refrainPct, rewriteIn, rewriteRefuse, rewrites, rhymeOf, rhymePct, softPct, strikePct, wordPct, words, wordTop } from '../lib/verses';
  import Info from './Info.svelte';

  let { cm, turn, cs, mine, kit, why, ready, busy = false, live = true, seed = 0, ondo, onrewrite }: {
    cm: ClassMech; /** the turn (the round in the ring) */ turn: number; /** what lies on the foe */ cs: OpenStates | null | undefined; /** the skills in their slots */ mine: Skill[]; /** the Refrain or Strike It Out, in no slot */ kit: Skill[];
    /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string; /** can this written skill be used this turn? */ ready: (s: Skill) => boolean;
    busy?: boolean; /** is it your turn? */ live?: boolean; /** picks the sentence on the paper */ seed?: number; ondo: (s: Skill) => void; onrewrite: (to: ComboState) => void;
  } = $props();

  const n = $derived(words(cm)), top = $derived(wordTop(cm));
  const LINES = [__t('Nobody misses the foe much, to be honest.'), __t('Here the foe stood briefly, in the rain.'), __t('The foe had one job, and was late.'), __t('All dragons have a mother somewhere, even you.')];
  const line = $derived(LINES[Math.abs(seed) % LINES.length].split(' '));
  const whole = $derived(n >= top);
  const said = $derived(line.slice(0, n).map((w, i, a) => (i === a.length - 1 ? w.replace(/[,.]$/, '') : w)));

  const on = $derived(openStates(cs, turn)[0] ?? null);
  const left = $derived(on?.left ?? 0);
  const pages = $derived(mine.filter((s) => isPage(s) && !isBlank(s)));
  const readers = $derived(on ? pages.filter((s) => readsOf(s) === on.id || readsOf(s) === '*') : []);
  const wait = $derived(rewriteIn(cm, turn));
  const over = $derived(rewrites(cs, turn, pages, ready));
  const act = $derived(kit.find((s) => isRefrain(s) || isStrike(s)));
  const last = $derived(cm.us ? mine.find((s) => s.id === cm.us) : undefined);
  const um = $derived(reds(cm)), rh = $derived(rhymeOf(cm));
  const elem = (t: string) => DMG_INFO[t as DmgType];
</script>

<div class="verses" class:whole>
  <div class="paper">
    <div class="ttl"><strong>{__t('Your sentence')}</strong><Info label="Your sentence"><p>A skill you wrote reads one state on the foe, cashes it in and leaves another one. When it finds what it reads, your sentence grows by a Word. Each Word adds {wordPct(cm)}% to the damage of the next skill you wrote, and {greatPct(cm)}% to a Great Work, which takes the whole sentence. A skill that finds nothing begins a new sentence.</p><p>Every few turns you can Rewrite (key C): the state on the foe becomes one that you can read. It takes no turn.</p></Info></div>
    <p class="line" role="img" aria-label={__t('Words: {0} of {1}', [n, top])}>{#if n < 1}<span class="none">{__t('The page is empty.')}</span>{:else}{#each said as w, i (i)}<span class="w">{w}</span>{' '}{/each}{whole ? '.' : '…'}{/if}</p>
    <div class="foot small"><span class="ink" aria-hidden="true">{#each { length: top } as _, i}<i class:on={i < n}></i>{/each}</span><span>{__t('Words: {0} of {1}', [n, top])}{#if n > 0}{' · '}{__t('+{0}% damage', [Math.round(10 * n * wordPct(cm)) / 10])}{/if}</span></div>
  </div>
  <div class="side">
    <div class="small">
      {#if on}<span>{__t('On the foe:')}</span> <b style="color:{stateLook(on.id).color}">{stateLook(on.id).icon} {STATE_TEXT[on.id].name}</b> <span class="muted">({plural(left, 'turn', 'turns')})</span>{' '}
        {#if readers.length}<span class="muted">· {__t('read by {0}', [readers.slice(0, 2).map((s) => `“${__t(s.name)}”`).join(', ')])}</span>{:else}<span class="muted">· {__t('none of your skills reads it')}</span>{/if}
      {:else}<span class="muted">{__t('Nothing lies on the foe yet. The first skill you write there begins the sentence.')}</span>{/if}
    </div>
    {#if isRhymester(cm)}<div class="small" class:hot={!!rh}>🎵 {#if rh}{__t('A rhyme is open: {0} again hits {1}% harder.', [`${elem(rh).icon} ${__t(elem(rh).name.toLowerCase())}`, rhymePct(cm)])}{:else}<span class="muted">{__t('The next skill you wrote opens a rhyme.')}</span>{/if}</div>{/if}
    {#if isProofreader(cm)}<div class="reds small"><span class="marks" role="img" aria-label={__t('Corrections: {0} of {1}', [um, redTop(cm)])}>{#each { length: redTop(cm) } as _, i}<i class:on={i < um}></i>{/each}</span><span>{__t('Corrections: {0} of {1}', [um, redTop(cm)])}{#if um > 0}{' · '}{__t('it takes {0}% more and hits {1}% softer', [redPct(cm), softPct(cm)])}{/if}</span></div>{/if}
    {#if live && (on || act)}
      <div class="btns">
        {#if on && over.length}
          <div class="over" role="group" aria-label={__t('Rewrite')}>
            <span class="small"><b>{__t('Rewrite')}</b> {wait > 0 ? __t('ready in {0}', [wait]) : __t('write over it, for no turn:')}</span>
            <div class="chips">
              {#each over as o, i (o.st)}
                <button class="chip small" class:dim={!o.ok} style="--c:{stateLook(o.st).color}" disabled={busy || !!rewriteRefuse(cm, cs, o.st, turn)} onclick={() => onrewrite(o.st)} title={__t('{0}: “{1}” reads it.', [STATE_TEXT[o.st].name, __t(o.s.name)]) + (i === 0 ? ' ' + __t('Key {0}', ['C']) : '')}>{stateLook(o.st).icon} {STATE_TEXT[o.st].name}</button>
              {/each}
            </div>
          </div>
        {/if}
        {#if act}<button class="do" class:hot={!why(act) && (!isStrike(act) || um >= redTop(cm))} disabled={busy || !!why(act)} onclick={() => ondo(act!)} title={__t(act.description)}>
          <strong>{__t(act.name)}</strong><span class="small">{why(act) || (isRefrain(act) ? __t('“{0}” again, at {1}%', [last ? __t(last.name) : '', refrainPct(cm)]) : __t('{0}% of attack, and it forgets its move', [strikePct(cm)]))}</span>
        </button>{/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .verses { --p: #e9dfc6; --k: #2c2a33; display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.25fr); gap: 0.5rem 0.9rem; align-items: stretch; padding: 0.55rem 0.6rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--p) 30%, var(--line)); background: linear-gradient(100deg, color-mix(in srgb, var(--p) 10%, var(--panel-2)), var(--panel-2) 70%); }
  .paper { min-width: 0; display: grid; align-content: space-between; gap: 0.3rem; padding: 0.5rem 0.75rem 0.45rem; border-radius: 3px 8px 5px 9px; color: var(--k);
    background: repeating-linear-gradient(transparent 0 1.55rem, rgb(70 90 140 / 0.2) 1.55rem calc(1.55rem + 1px)), linear-gradient(170deg, #f3ebd5, #dfd2b2); box-shadow: 0 2px 7px rgb(0 0 0 / 0.4); }
  .ttl { display: flex; align-items: center; gap: 0.3rem; }
  .ttl strong { color: #5c4f3a; font-size: max(0.82rem, var(--fs-min)); }
  .line { margin: 0; min-height: 2.6rem; font-family: Georgia, 'Times New Roman', serif; font-style: italic; font-size: 1.15rem; line-height: 1.3; overflow-wrap: anywhere; }
  .w { animation: write 0.45s ease-out; }
  @keyframes write { from { opacity: 0; letter-spacing: 0.25em; } }
  .none { color: #8d8064; }
  .whole .line { color: #7a2f1c; }
  .foot { display: flex; flex-wrap: wrap; align-items: center; gap: 0.2rem 0.5rem; color: #4b4334; }
  .ink { display: inline-flex; gap: 3px; }
  .ink i { width: 14px; height: 5px; border-radius: 3px; background: rgb(44 42 51 / 0.18); }
  .ink i.on { background: var(--k); }
  .side { min-width: 0; display: grid; align-content: center; gap: 0.35rem; overflow-wrap: anywhere; }
  .side .hot { color: #f2a0c4; font-weight: 600; }
  .reds { display: flex; flex-wrap: wrap; align-items: center; gap: 0.2rem 0.5rem; }
  .marks { display: inline-flex; gap: 4px; }
  .marks i { width: 11px; height: 15px; border: 1px solid color-mix(in srgb, #ef6a5e 55%, transparent); border-radius: 2px; position: relative; }
  .marks i.on::after { content: ''; position: absolute; inset: -2px 3px; background: #ef6a5e; border-radius: 2px; transform: rotate(32deg); }
  .btns { display: grid; grid-template-columns: minmax(0, 1.4fr) minmax(8rem, 1fr); gap: 0.5rem; align-items: center; }
  .btns > :only-child { grid-column: 1 / -1; }
  .over { min-width: 0; display: grid; gap: 0.25rem; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { border-color: color-mix(in srgb, var(--c) 60%, var(--line)); }
  .chip.dim:not(:disabled) { opacity: 0.65; }
  .do { display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do.hot { border-color: color-mix(in srgb, var(--p) 80%, transparent); background: linear-gradient(100deg, color-mix(in srgb, var(--p) 26%, var(--panel-2)), var(--panel-2)); color: var(--text); }
  @media (max-width: 760px) {
    .verses { grid-template-columns: minmax(0, 1fr); }
    .line { min-height: 1.5rem; }
  }
  @media (max-width: 420px) { .btns { grid-template-columns: minmax(0, 1fr); } }
  @media (prefers-reduced-motion: reduce) { .w { animation: none; } }
</style>
