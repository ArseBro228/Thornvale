<script lang="ts">
  /**
   * v0.35.2: the oath book on the Skills page: which three oaths an Oathsworn brings into a fight and in what order, every other
   * oath they know, the great ones behind the keystones of their crowns, and the stars for fights won with each.
   */
  import { game, kitSkills, setOaths } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { OATHS_READY, nextStar, oathCount, oathKnown, oathStars, oathsReady, weightPct, type Oath } from '../lib/oath';
  import Info from './Info.svelte';
  import SkillIcon from './SkillIcon.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const book = $derived(c.oath_book);
  const mine = $derived(game.oaths.filter((o) => o.class === c.class));
  const ready = $derived(oathsReady(mine, c.level, me.perks, c.oaths));
  const isMine = (o: Oath) => !o.subclass || game.subclasses.find((s) => s.id === o.subclass)?.role === c.role;
  const rest = $derived(mine.filter((o) => !ready.includes(o) && isMine(o)));
  const known = (o: Oath) => oathKnown(o, c.level, me.perks);
  const kit = $derived(kitSkills()[0]);
  const fighting = $derived(c.action === 'fight');
  const PLACE = ['Sworn first', 'Sworn second', 'Sworn third'];
  let open = $state<string | null>(null);

  /** Puts an oath in a place; the one that was there takes its old place, or goes back into the book. */
  function place(o: Oath, at: number) {
    const ids = ready.map((x) => x.id), was = ids.indexOf(o.id);
    if (was >= 0) ids[was] = ids[at];
    ids[at] = o.id;
    open = null;
    void setOaths(ids.filter((x): x is string => !!x));
  }
  const lock = (o: Oath) => c.level < o.min_level ? __t('🔒 level {0}', [o.min_level]) : __t('🔒 the keystone of the {0} crown', [game.subclasses.find((s) => s.id === o.subclass)?.name ?? '']);
  const pct = (o: Oath) => Math.round(10 * weightPct(o.seals, oathStars(book, o.id), Number(me.tune?.['oath:pow'] ?? 0))) / 10;
</script>

{#snippet sheet(o: Oath, at: number)}
  {@const stars = oathStars(book, o.id)}
  {@const next = nextStar(book, o.id)}
  {@const no = !known(o)}
  <div class="sheet" class:ready={at >= 0} class:locked={no}>
    {#if at >= 0}<div class="tab">{__t(PLACE[at])}</div>{/if}
    <button class="face" disabled={no} aria-expanded={open === o.id} onclick={() => (open = open === o.id ? null : o.id)}>
      <span class="words">{__t('“{0}”', [o.words])}</span>
      <span class="nm"><strong>{o.name}</strong><span class="dots" role="img" aria-label={__t('{0} seals', [o.seals])}>{#each { length: o.seals } as _}<i></i>{/each}</span></span>
      <span class="rule">{o.rule}</span>
      <span class="foot">{#if no}<span>{lock(o)}</span>{:else}<span>{__t('+{0}% damage a turn', [pct(o)])}</span><span class="stars" title={next ? __t('{0} of {1} to the next star', [oathCount(book, o.id), next]) : __t('All three stars')}>{'★'.repeat(stars)}<span class="off">{'☆'.repeat(3 - stars)}</span>{#if next}{' '}<span class="cnt">{oathCount(book, o.id)}/{next}</span>{/if}</span>{/if}</span>
    </button>
    {#if open === o.id}
      <div class="put small" role="group" aria-label={__t('When to swear it')}>
        {#each { length: Math.min(OATHS_READY, Math.max(ready.length, 1)) } as _, i}
          {#if i !== at}<button class="small" disabled={game.busy || fighting} title={fighting ? __t('Finish your fight first') : undefined} onclick={() => place(o, i)}>{__t(PLACE[i])}</button>{/if}
        {/each}
      </div>
    {/if}
  </div>
{/snippet}

{#if mine.length}
  <div class="panel oaths">
    <h3>Oath book<Info label="Oath book"><p>You bring three oaths into a fight. The first is sworn before the first blow, and after a break you choose the next one: it takes no turn. In Auto-Battle they are sworn in this order.</p><p>The more seals an oath has, the more each Weight is worth. A fight won with an oath counts for its stars, and so does breaking it on purpose: at 10, 50 and 200 it gets a star, and its Weight is worth 5% more.</p><p>The great oaths have four seals. Each lies behind the keystone of one crown of your subclass tree.</p></Info></h3>
    <div class="grid">{#each ready as o, i (o.id)}{@render sheet(o, i)}{/each}</div>
    {#if kit}
      <div class="kit"><SkillIcon skill={kit} size={34} /><div class="kt"><strong>{__t(kit.name)}</strong>{' '}<span class="small muted">always with you, in no slot</span><div class="small">{__t(kit.description)}</div></div></div>
    {/if}
    {#if rest.length}
      <div class="small muted">Other oaths. Tap one you know to bring it along.</div>
      <div class="grid">{#each rest as o (o.id)}{@render sheet(o, -1)}{/each}</div>
    {/if}
  </div>
{/if}

<style>
  .oaths { display: grid; gap: 0.6rem; }
  h3 { margin: 0; }
  .grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.5rem; align-items: stretch; }
  .sheet { position: relative; display: flex; flex-direction: column; min-width: 0; border-radius: 4px; color: #2c2114; background: linear-gradient(178deg, #d6c9ac, #c4b48f); box-shadow: inset 0 0 0 1px #a08a5c; }
  .sheet.ready { background: linear-gradient(178deg, #efe3c8, #e2d0aa 70%, #d6c095); box-shadow: inset 0 0 0 1px #b99f6b, inset 0 0 18px rgba(120, 84, 30, 0.35); margin-top: 0.55rem; }
  .sheet.locked { background: linear-gradient(178deg, #b9b0a0, #a89f8d); box-shadow: none; outline: 1px dashed #8d8069; outline-offset: -1px; }
  .tab { position: absolute; top: -0.6rem; left: 0.6rem; padding: 0 0.5rem; border-radius: 3px; background: #a8322b; color: #fbeee0; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; line-height: 1.35; }
  .face { flex: 1; display: flex; flex-direction: column; gap: 0.25rem; align-items: stretch; text-align: left; min-width: 0; padding: 0.7rem 0.65rem 0.5rem; background: none; border: 0; color: inherit; font-weight: 400; line-height: 1.3; overflow-wrap: anywhere; }
  .face:disabled { opacity: 1; }
  .words { font-family: var(--font-title); font-style: italic; font-size: 1.05rem; line-height: 1.22; }
  .nm { display: flex; justify-content: space-between; align-items: baseline; gap: 0.4rem; color: #7a2620; }
  .dots { display: inline-flex; gap: 2px; flex: none; }
  .dots i { width: 8px; height: 8px; border-radius: 50%; background: #a8322b; box-shadow: inset 0 0 0 1px #6d1a17; }
  .rule { font-size: max(0.82rem, var(--fs-min)); color: #4a3a22; }
  .foot { margin-top: auto; display: flex; flex-wrap: wrap; justify-content: space-between; gap: 0 0.5rem; font-size: max(0.78rem, var(--fs-min)); color: #57452a; }
  .stars { color: #7d5410; white-space: nowrap; }
  .off { opacity: 0.5; }
  .cnt { font-variant-numeric: tabular-nums; }
  .put { display: flex; flex-wrap: wrap; gap: 0.35rem; padding: 0 0.65rem 0.6rem; }
  .kit { display: flex; gap: 0.7rem; align-items: flex-start; border-top: 1px solid var(--line); border-bottom: 1px solid var(--line); padding: 0.5rem 0; }
  .kt { min-width: 0; }
  @media (max-width: 860px) { .grid { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @media (max-width: 520px) { .grid { grid-template-columns: minmax(0, 1fr); } }
</style>
