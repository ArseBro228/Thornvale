<script lang="ts">
  /**
   * v0.35.2: the oath of an Oathsworn in a fight: the sheet it is written on, what breaks it, the Weight on it, and the seals. With no
   * oath on it the sheet is empty and the readied oaths lie beside it. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { WEIGHT_TOP, isSnap, isSworn, isWord, oathBlow, oathCalm, oathDamage, oathLeft, oathPain, oathRefuse, type Oath } from '../lib/oath';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';

  let { cm, oaths, kit, why, busy = false, live = true, ondo, onswear }: {
    cm: ClassMech; /** every oath of the class, for the words */ oaths: Oath[]; /** By My Word or Break It, in no slot */ kit: Skill[];
    /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string; busy?: boolean; /** is it your turn? */ live?: boolean;
    ondo: (s: Skill) => void; onswear: (id: string) => void;
  } = $props();

  const n = $derived(cm.n ?? 0);
  const on = $derived((cm.o ?? []).map((id) => oaths.find((o) => o.id === id)).filter((o): o is Oath => !!o));
  const sworn = $derived(isSworn(cm));
  const word = $derived((cm.sw ?? 0) > 0);
  const shame = $derived(cm.sh ?? 0);
  const left = $derived(oathLeft(cm));
  const room = $derived((cm.o?.length ?? 0) < 1 + (cm.x?.['oath:two'] ?? 0));
  /** The oaths you brought and can still turn to. */
  const others = $derived((cm.kn ?? []).filter((k) => !cm.o?.includes(k.i)).map((k) => ({ o: oaths.find((x) => x.id === k.i), no: oathRefuse(cm, k.i) })).filter((x): x is { o: Oath; no: ReturnType<typeof oathRefuse> } => !!x.o));
  const act = $derived(kit.find((s) => isSnap(s) || isWord(s)));
  const NO: Record<string, string> = { shame: 'nobody believes you yet', broken: 'broken in this fight', one: 'one oath at a time', on: 'sworn already', none: '' };
  function under(s: Skill): string {
    return why(s) || (isSnap(s) ? __t('{0}% shadow damage', [oathBlow(cm, Number(s.fx?.breaks ?? 0))]) : __t('takes no turn'));
  }
</script>

<div class="oath" class:word class:shame={shame > 0} class:ripe={sworn && n >= WEIGHT_TOP}>
  <div class="sheet" class:empty={!sworn}>
    {#if sworn}
      {#each on as o (o.id)}
        <div class="one">
          <div class="txt">
            <div class="words">{__t('“{0}”', [o.words])}</div>
            <div class="rule"><strong>{o.name}</strong>{#if word}{' '}<span>{__t('Nothing can break it for {0}.', [plural(cm.sw ?? 0, 'turn', 'turns')])}</span>{:else}{' '}<span>{o.rule}</span>{/if}</div>
          </div>
          <div class="seals" role="img" aria-label={__t('{0} seals', [o.seals])}>
            {#each { length: o.seals } as _, i}<svg viewBox="0 0 24 24" width="21" height="21" style="rotate:{(i * 47) % 60 - 20}deg"><path d="M12 1.500c2.200-.4 3.200 1.500 5 2 2 .6 3.900 1.200 4.300 3.400.3 1.700 1.400 3 1.200 5-.2 1.800-1.500 2.800-2 4.500-.6 2-2 3.300-4 3.900-1.600.5-2.700 2-4.600 1.800-1.900-.1-3-1.500-4.700-2.200-1.900-.8-3.400-2-3.800-4-.3-1.700-1.600-2.900-1.400-4.700.2-1.900 1.800-2.900 2.500-4.600.8-1.900 2.200-3 4.200-3.300 1.300-.2 2-1.500 3.300-1.800z" class="wax" /><circle cx="12" cy="12" r="6.200" class="dent" /><path d="M12 8v8M9.500 10.200h5" class="mark" /></svg>{/each}
          </div>
        </div>
      {/each}
    {:else}
      <div class="one"><div class="txt">
        <div class="words">{shame > 0 ? __t('Nobody believes you yet.') : __t('Nothing is written here.')}</div>
        <div class="rule">{shame > 0 ? __t('Shame: you deal 20% less damage and cannot swear for {0}.', [plural(shame, 'turn', 'turns')]) : __t('Swear an oath: it takes no turn.')}</div>
      </div></div>
    {/if}
  </div>

  <div class="state">
    <div class="say">
      <div><strong>Weight</strong> <span class="num">{n}/{WEIGHT_TOP}</span><Info label="Weight"><p>Every turn you keep your oath adds 1 Weight. Each Weight means more damage, and more with every seal: 3% with one seal, 6% with four. As long as you keep it, a Weight also takes 1% off the blows against you (not for a Forsworn).</p><p>Break it by accident and all the Weight falls on you: 2.5% of your max HP for each, and 3 turns of Shame. A Forsworn gets half of that, gives half the blow to the foe and is ashamed for 1 turn.</p></Info></div>
      <div class="lead" role="img" aria-label={__t('Weight {0} of {1}', [n, WEIGHT_TOP])}>{#each { length: WEIGHT_TOP } as _, i}<i class:full={i < n}></i>{/each}</div>
      <div class="small muted">
        {#if sworn}{__t('+{0}% damage', [oathDamage(cm)])}{#if oathCalm(cm) > 0}{' · '}{__t('{0}% less taken', [oathCalm(cm)])}{/if}{#if left !== null && !word}{' · '}<span class:late={left <= 2}>{__t('{0} left', [plural(left, 'turn', 'turns')])}</span>{/if}{#if n > 0 && !word}{' · '}<span title={__t('What it costs you if it breaks by accident')}>{__t('−{0}% HP if it breaks', [oathPain(cm)])}</span>{/if}
        {:else}{__t('Weight comes with an oath.')}{/if}
      </div>
    </div>
    {#if act && live && sworn}
      <button class="do" class:hot={!why(act)} disabled={busy || !!why(act)} onclick={() => ondo(act!)} title={__t(act.description)}>
        <strong>{__t(act.name)}</strong>
        <span class="small">{under(act)}</span>
      </button>
    {/if}
  </div>

  {#if live && room && others.length && !(shame > 0)}
    <div class="more" role="group" aria-label={sworn ? __t('A second oath') : __t('Your oaths')}>
      {#each others as x (x.o.id)}
        <button class="pick" disabled={busy || !!x.no} onclick={() => onswear(x.o.id)} title={__t('“{0}”', [x.o.words])}>
          <span class="ph"><strong>{x.o.name}</strong><span class="dots" role="img" aria-label={__t('{0} seals', [x.o.seals])}>{#each { length: x.o.seals } as _}<i></i>{/each}</span></span>
          <span class="small muted">{x.no ? __t(NO[x.no]) : x.o.rule}</span>
        </button>
      {/each}
    </div>
  {/if}
</div>

<style>
  .oath { --w: #c9b27c; display: grid; gap: 0.5rem; padding: 0.5rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--w) 50%, var(--line)); background: var(--panel-2); }
  .oath.shame { --w: #a2564a; }
  .oath.ripe, .oath.word { --w: #f0d58a; }
  .sheet { display: grid; gap: 0.35rem; padding: 0.5rem 0.7rem 0.55rem; border-radius: 4px; color: #2c2114; background: linear-gradient(178deg, #efe3c8, #e2d0aa 70%, #d6c095); box-shadow: inset 0 0 0 1px #b99f6b, inset 0 0 18px rgba(120, 84, 30, 0.35); }
  .word .sheet { box-shadow: inset 0 0 0 2px #fff2c4, 0 0 14px rgba(240, 213, 138, 0.55); }
  .sheet.empty { background: linear-gradient(178deg, #d3c7ad, #c2b28f); }
  .one { display: flex; align-items: center; gap: 0.6rem; min-width: 0; }
  .one + .one { border-top: 1px dashed #a98d58; padding-top: 0.35rem; }
  .txt { flex: 1 1 auto; min-width: 0; }
  .words { font-family: var(--font-title, Georgia, 'Times New Roman', serif); font-style: italic; font-size: 1.08rem; line-height: 1.25; overflow-wrap: anywhere; }
  .rule { font-size: max(0.8rem, var(--fs-min)); line-height: 1.3; color: #57452a; }
  .rule strong { color: #7a2620; }
  .seals { flex: none; display: flex; flex-wrap: wrap; justify-content: center; gap: 1px; max-width: 48px; }
  .wax { fill: #a8322b; stroke: #6d1a17; stroke-width: 0.8; }
  .dent { fill: #8d2520; stroke: #c9544a; stroke-width: 0.7; }
  .mark { stroke: #e0887c; stroke-width: 1.3; fill: none; stroke-linecap: round; }
  .state { display: flex; align-items: center; gap: 0.7rem; min-width: 0; padding: 0 0.2rem; }
  .say { flex: 1 1 auto; min-width: 0; display: grid; gap: 0.2rem; }
  .num { font-variant-numeric: tabular-nums; font-weight: 700; color: var(--w); }
  .lead { display: flex; gap: 3px; }
  /* A lead weight, narrower at the top. */
  .lead i { flex: 0 1 17px; height: 13px; background: color-mix(in srgb, var(--muted) 26%, transparent); clip-path: polygon(24% 0, 76% 0, 100% 100%, 0 100%); }
  .lead i.full { background: linear-gradient(180deg, color-mix(in srgb, var(--w) 65%, #fff), var(--w) 45%, color-mix(in srgb, var(--w) 60%, #000)); }
  .late { color: var(--bad-text); font-weight: 600; }
  .do { flex: 0 1 auto; display: grid; gap: 0.1rem; justify-items: center; text-align: center; min-width: 0; border-color: color-mix(in srgb, var(--w) 60%, var(--line)); }
  .do.hot { background: color-mix(in srgb, var(--w) 24%, var(--panel-2)); border-color: var(--w); }
  .more { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .pick { display: grid; gap: 0.1rem; align-content: start; text-align: left; min-width: 0; overflow-wrap: anywhere; border-left: 3px solid #a8322b; line-height: 1.3; font-weight: 400; }
  .ph { display: flex; justify-content: space-between; align-items: baseline; gap: 0.4rem; }
  .dots { display: inline-flex; gap: 2px; flex: none; }
  .dots i { width: 7px; height: 7px; border-radius: 50%; background: #c2453b; }
  @media (max-width: 520px) {
    .state { flex-wrap: wrap; }
    .do { flex: 1 1 100%; grid-auto-flow: column; justify-content: center; gap: 0.5rem; align-items: baseline; }
    .more { grid-template-columns: minmax(0, 1fr); gap: 0.3rem; }
    .lead i { flex-basis: 24px; }
  }
</style>
