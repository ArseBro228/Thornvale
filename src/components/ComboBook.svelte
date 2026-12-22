<script lang="ts" module>
  export interface ComboPage { id: string; state: ComboState; by: DmgType; name: string; at: string; first?: string | null }
  export interface GrandPage {
    n: number; riddle: string; steps: number; first?: string; first_at?: string;
    /** Only once this hero has landed it: */
    id?: string; name?: string; blurb?: string; recipe?: ComboState[]; dtype?: DmgType; m?: number; fx?: GrandFx;
  }
  interface GrandFx { heal?: number; shield?: number; mana?: number; weak?: [number, number]; splash?: number; cds?: number; swings?: number; crack?: number }
  export interface Book { combos: ComboPage[]; total: number; grand: GrandPage[]; mastery: number }
  import type { ComboState } from '../lib/combos';
  import type { DmgType } from '../lib/types';
  let kept: Book | null = null;   // the last book, shown at once while a fresh one loads
</script>

<script lang="ts">
  // v0.34.5: the Combo book. A page for every combo this hero has landed; the rest stay blank, and the grand combos
  // are riddles until somebody solves them. The server sends only what the hero has found.
  import Info from './Info.svelte';
  import Meter from './Meter.svelte';
  import { supabase } from '../lib/supabase';
  import { errText } from '../lib/logtext.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { STATES, TYPES, stateLook } from '../lib/combos';
  import { STATE_TEXT, TWIST_TEXT } from '../lib/combotext';
  import { DMG_INFO } from '../lib/types';

  let book = $state<Book | null>(kept);
  let err = $state('');
  let picked = $state<string | null>(null);
  $effect(() => {
    void supabase.rpc('combo_book').then(({ data, error }) => {
      if (error) err = errText(error);
      else if (data) kept = book = data as Book;
    });
  });
  const found = $derived(new Map((book?.combos ?? []).map((c) => [`${c.state}_${c.by}`, c])));
  const grandFound = $derived((book?.grand ?? []).filter((g) => g.name).length);
  const pc = (x: number) => Math.round(x * 1000) / 10;
  function fxWords(g: GrandPage): string {
    const f = g.fx ?? {}, out = [__t('{0}% of your attack as {1} damage', [Math.round((g.m ?? 0) * 100), __t(DMG_INFO[g.dtype ?? 'physical'].name.toLowerCase())])];
    if (f.splash) out.push(__t('{0}% of it hits every other foe', [pc(f.splash)]));
    if (f.heal) out.push(__t('your side recovers {0}% health', [pc(f.heal)]));
    if (f.shield) out.push(__t('a shield worth {0}% of your health for your side', [pc(f.shield)]));
    if (f.mana) out.push(__t('your side recovers {0}% mana', [pc(f.mana)]));
    if (f.weak) out.push(__t('the foe hits {0}% weaker for {1} turns', [pc(f.weak[0]), f.weak[1]]));
    if (f.cds) out.push(__t('every skill is ready {0} turns sooner', [f.cds]));
    if (f.swings) out.push(__t('{0} more attacks this turn', [f.swings]));
    if (f.crack) out.push(__t('its Poise breaks'));
    return out.join(', ');
  }
</script>

<div class="stack">
  <div class="panel">
    <h2>Combo book<Info label="How combos work"><p>A skill that leaves something behind (a stun, a wound, a fire, a curse...) <strong>opens</strong> a state on the foe for 3 turns. A skill that only hits <strong>cashes it in</strong>. The state decides what you win, and the damage type of the second skill adds its own twist: seven states and seven damage types make 49 combos.</p><p>A page is written the first time you land a combo. Every page makes all your combos 0.5% stronger, a grand combo 2%. In a party you can cash in what a friend has opened: a <strong>duet</strong> hits harder, gives mana to both of you, and both of you get the page.</p></Info></h2>
    {#if err}<p class="bad small">{err}</p>{/if}
    {#if book}
      <Meter value={book.combos.length} max={book.total} kind="xp" label="Combos found" />
      <p class="small muted">{grandFound} of {book.grand.length} grand combos found · all your combos are {pc(book.mastery)}% stronger</p>
    {:else if !err}<p class="muted small">Opening the book…</p>{/if}
  </div>

  {#if book}
    <div class="states">
      {#each STATES as s (s.id)}
        <div class="panel st" style="--c:{s.color}">
          <h3><span aria-hidden="true">{s.icon}</span> {STATE_TEXT[s.id].name}</h3>
          <p class="small muted">Opened by: {STATE_TEXT[s.id].blurb}.</p>
          <p class="small">{STATE_TEXT[s.id].text}</p>
          <div class="cells">
            {#each TYPES as t (t)}
              {@const key = `${s.id}_${t}`}
              {@const c = found.get(key)}
              <button class="cell" class:got={!!c} class:sel={picked === key} aria-expanded={picked === key} onclick={() => (picked = picked === key ? null : key)}>
                <span style="color:{DMG_INFO[t].color}" aria-hidden="true">{DMG_INFO[t].icon}</span>
                <span class="nm">{c ? trData(c.name) : '???'}</span>
              </button>
              {#if picked === key}
                <p class="small twist"><strong>{DMG_INFO[t].name}</strong>: {TWIST_TEXT[t].text}{#if t === 'fire' && s.id === 'burning'}{' '}<span class="muted">(not when it is Burning you cash in)</span>{/if}.{#if c?.first}{' '}<span class="muted">First landed by {c.first}.</span>{:else if !c}{' '}<span class="muted">Land it once to learn its name.</span>{/if}</p>
              {/if}
            {/each}
          </div>
        </div>
      {/each}
    </div>

    <div class="panel">
      <h3>Grand combos<Info label="What is a grand combo?">Cash in the right states in the right order, each within 4 turns of the last, and something much bigger happens. Nobody will tell you the order: the book only has an old riddle for each. A whole party can work on one together, and the first hero of Thornvale to land one is named here forever.</Info></h3>
      <div class="grands">
        {#each book.grand as g (g.n)}
          <div class="grand" class:got={!!g.name}>
            <div class="spread"><strong>{g.name ? trData(g.name) : __t('Grand combo {0}', [g.n])}</strong>
              <span class="rec" title={g.recipe ? 'The order' : `${g.steps} states in a row`}>{#if g.recipe}{#each g.recipe as r, i (i)}<span title={STATE_TEXT[r].name}>{stateLook(r).icon}</span>{/each}{:else}{#each { length: g.steps } as _, i (i)}<span class="q">?</span>{/each}{/if}</span></div>
            {#if g.name}
              <p class="small">{trData(g.blurb ?? '')}</p>
              <p class="small muted">{fxWords(g)}.</p>
            {:else}<p class="small riddle">{trData(g.riddle)}</p>{/if}
            <p class="small muted">{#if g.first}First landed by <strong>{g.first}</strong>{:else}Nobody has landed it yet{/if}</p>
          </div>
        {/each}
      </div>
    </div>
  {/if}
</div>

<style>
  h2, h3 { margin: 0 0 0.35rem; }
  p { margin: 0.2rem 0; }
  .states { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 19rem), 1fr)); gap: 0.7rem; }
  .st { border-top: 3px solid var(--c); min-width: 0; }
  .st h3 { color: var(--c); }
  .cells { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.3rem; margin-top: 0.5rem; }
  .cell { display: flex; align-items: center; gap: 0.4rem; min-width: 0; min-height: 2.4rem; padding: 0.2rem 0.5rem; text-align: left; border-style: dashed; background: transparent; color: var(--muted); }
  .cell.got { border-style: solid; border-color: color-mix(in srgb, var(--c) 55%, var(--line)); background: color-mix(in srgb, var(--c) 10%, var(--panel-2)); color: var(--text); font-weight: 600; }
  .cell.sel { outline: 2px solid var(--accent); }
  .cell .nm { min-width: 0; overflow-wrap: anywhere; line-height: 1.15; }
  .twist { grid-column: 1 / -1; }
  .grands { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 19rem), 1fr)); gap: 0.6rem; margin-top: 0.4rem; }
  .grand { min-width: 0; border: 1px dashed var(--line); border-radius: 10px; padding: 0.55rem 0.7rem; background: var(--panel-2); }
  .grand.got { border: 1px solid #f0c860; box-shadow: inset 0 0 24px rgba(240, 200, 96, 0.08); }
  .grand.got strong { color: #f0c860; }
  .rec { display: inline-flex; gap: 0.25rem; flex: none; }
  .q { color: var(--muted); border: 1px dashed var(--line); border-radius: 50%; width: 1.35rem; height: 1.35rem; display: inline-grid; place-items: center; font-size: 0.8rem; }
  .riddle { font-style: italic; }
</style>
