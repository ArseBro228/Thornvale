<script lang="ts">
  import { untrack } from 'svelte';
  // v0342: the row over the figure of "Gear & bag": your saved sets as chips. A tap puts one on; the one you wear is marked. "Before" is what you wore until the last change.
  // The window behind the last button shows every set as a dressed figure: put on, save over, rename, delete.
  import { confirm, prompt } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { outfit } from '../lib/gearslots';
  import { dropSet, gearsets, isOn, loadSets, lost, MORE_SETS_AT, nameSet, same, saveSet, setName, SETS_FROM, wearSet, type GearSet } from '../lib/gearsets.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import HScroll from './HScroll.svelte';
  import Info from './Info.svelte';
  import Mannequin from './Mannequin.svelte';
  import NavIcon from './NavIcon.svelte';
  import OneLine from './OneLine.svelte';
  import Window from './Window.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const id = $derived(c.id);
  /** The first levels have nothing to change into: no row, and nothing is asked. */
  const early = $derived(c.level < SETS_FROM);
  $effect(() => { void id; if (!early) untrack(() => void loadSets()); });
  let open = $state(false);
  const mine = $derived(gearsets.sets.filter((s) => s.no > 0));
  const on = $derived(new Set(gearsets.sets.filter((s) => isOn(s, me.inventory, me.my_skills, me.skill_sigils)).map((s) => s.no)));
  /** What was worn before is worth a chip only when it is not what is on now, nor one of the saved ones. */
  const before = $derived(gearsets.sets.find((s) => s.no === 0 && !on.has(0) && !mine.some((m) => same(m, s))));
  const fighting = $derived(['fight', 'pvp'].includes(c.action ?? ''));
  const why = $derived(fighting ? __t('Not in the middle of a fight') : null);
  const places = $derived(Array.from({ length: gearsets.max }, (_, i) => mine.find((s) => s.no === i + 1) ?? null));
  const next = $derived(places.findIndex((s) => !s) + 1);
  const what = (s: GearSet) => [plural(Object.keys(s.gear).length, 'piece of gear', 'pieces of gear'), plural(s.skills.length, 'skill', 'skills')].join(' · ');
  /** The figure as it looks in that set, with the pieces that are still there. */
  const look = (s: GearSet) => outfit(Object.fromEntries(Object.entries(s.gear).map(([p, g]) => [p, me.inventory.find((e) => e.id === g.id)]).filter(([, e]) => e)));
  async function over(s: GearSet) {
    if (await confirm(__t('Save what you wear now as {0}? What was saved there is gone.', [setName(s)]), { yes: __t('Save') })) await saveSet(s.no);
  }
  async function rename(s: GearSet) {
    const w = await prompt(__t('A name for this set (up to 16 letters)'), s.tag ?? '');
    if (w !== null) await nameSet(s.no, w);
  }
  async function drop(s: GearSet) {
    if (await confirm(__t('Forget the set {0}? Your gear stays with you.', [setName(s)]), { yes: __t('Forget'), danger: true })) await dropSet(s.no);
  }
  const wear = (s: GearSet) => { open = false; void wearSet(s); };
</script>

{#if gearsets.ready && !early}
  <div class="sets">
    {#if mine.length}
      <div class="slide"><HScroll role="group" label={__t('Saved sets')}>
        {#each mine as s (s.no)}
          <button class="chip" class:on={on.has(s.no)} aria-pressed={on.has(s.no)} disabled={game.busy || fighting} title={why ?? `${__t('Put on: {0}', [setName(s)])} (${what(s)})`} onclick={() => wear(s)}><span class="nm">{setName(s)}</span></button>
        {/each}
        {#if before}<button class="chip" disabled={game.busy || fighting} title={why ?? 'What you wore before the last change'} onclick={() => wear(before!)}><NavIcon name="left" size={14} />{' '}{setName(before)}</button>{/if}
      </HScroll></div>
      <button class="chip more" onclick={() => (open = true)}>Sets</button>
    {:else}
      <p class="small muted">Keep what you wear as a set.</p>
      <button class="chip more" disabled={game.busy} onclick={() => (open = true)}>Saved sets</button>
    {/if}
  </div>
  {#if gearsets.left}<div class="left"><OneLine tone="bad" role="status" title={__t('Not put on:')} sub={gearsets.left} onclose={() => (gearsets.left = null)} /></div>{/if}
{/if}

{#if open}
  <Window title="Saved sets" onclose={() => (open = false)} width={760}>
    {#snippet info()}<Info><p>A set is all that you wear (gear and tools), your skills with their Sigils, and what is on your belt.</p><p>Putting it on never fails for one piece: what is missing is named, and the rest goes on. What you wore until then stays as "Before", so a tap loses nothing.</p><p>Not in a fight, while a trade or your own challenge is open, or in a battle at sea.</p></Info>{/snippet}
    <div class="cards">
      {#each places as s, i (i)}
        {#if s}
          {@const gone = lost(s, me.inventory)}
          <section class="card" class:on={on.has(s.no)}>
            <div class="fig"><Mannequin who={{ race: c.race, look: c.portrait }} worn={look(s)} label={setName(s)} /></div>
            <div class="tx">
              <h4>{setName(s)}{#if on.has(s.no)}{' '}<span class="good small">worn now</span>{/if}</h4>
              <p class="small muted">{what(s)}</p>
              {#if gone.length}<p class="small bad">{__t('No longer in your bag: {0}', [gone.join(', ')])}</p>{/if}
              <div class="acts">
                <button disabled={game.busy || fighting || on.has(s.no)} title={why ?? undefined} onclick={() => wear(s)}>Put on</button>
                {#if !on.has(s.no)}<button class="link small" disabled={game.busy} onclick={() => over(s)}>Save over</button>{/if}
                <button class="link small" disabled={game.busy} onclick={() => rename(s)}>Rename</button>
                <button class="link small" disabled={game.busy} onclick={() => drop(s)}>Forget</button>
              </div>
            </div>
          </section>
        {:else}
          <section class="card free">
            <div class="tx">
              <h4>{setName({ no: i + 1 })}</h4>
              <p class="small muted">Nothing is saved here yet.</p>
              <div class="acts"><button class:primary={i + 1 === next} disabled={game.busy} onclick={() => saveSet(i + 1)}>Save what I wear</button></div>
            </div>
          </section>
        {/if}
      {/each}
    </div>
    {#if c.level < MORE_SETS_AT}<p class="small muted">{__t('From level {0} you can keep five sets.', [MORE_SETS_AT])}</p>{/if}
  </Window>
{/if}

<style>
  .sets { display: flex; align-items: center; gap: var(--s-2); min-height: var(--h-2); margin-bottom: var(--s-2); }
  @media (max-width: 860px) { .sets { margin-bottom: var(--s-1); } }
  .sets > p { flex: 1; min-width: 0; margin: 0; }
  .slide { flex: 1; min-width: 0; }
  .chip { flex: none; }
  .nm { max-width: 9rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .more { border-style: dashed; }
  .left { margin-bottom: var(--s-2); }
  /* every piece is named, however many lines that takes */
  .left :global(p) { display: block; overflow: visible; white-space: normal; font-size: var(--fs-2); overflow-wrap: anywhere; }
  .cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 320px), 1fr)); gap: var(--s-3); }
  .card { display: flex; gap: var(--s-3); align-items: center; min-width: 0; padding: var(--s-3); border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); }
  .card.on { border-color: var(--good); }
  .card.free { border-style: dashed; background: none; }
  .fig { flex: none; width: 104px; }
  .tx { flex: 1; min-width: 0; }
  .tx p { margin: 0.15rem 0; overflow-wrap: anywhere; }
  h4 { margin: 0; overflow-wrap: anywhere; }
  .acts { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-1) var(--s-3); margin-top: var(--s-2); }
  .acts .link { min-height: var(--h-2); }
  @media (max-width: 860px) { .acts { gap: var(--s-1) var(--s-2); } .acts button { min-height: var(--h-3); } .acts .link { padding: 0; } .fig { width: 88px; } }
</style>
