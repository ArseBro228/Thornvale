<script lang="ts">
  // v0.41.0: one row of a shop, the same at every counter: picture | name and facts | how many or the price, and the buttons.
  // v0.42.1: one line per thing. In a narrow panel (beside the map, on a phone) the price and its button stand at the end of the row, and
  // only a row with an amount or four buttons keeps a foot of its own; from 600 px on what it does stands beside the name.
  import type { Snippet } from 'svelte';
  import Price from './Price.svelte';
  let { pic, name, sub, children, left, price, act, why = '', mine = false, two = false }: {
    pic?: Snippet; /** the name and nothing else */ name: Snippet; /** tier, level, what it is, how many you have */ sub?: Snippet; /** what it does, better or worse than yours; requirements as chips, once */ children?: Snippet;
    /** the amount */ left?: Snippet; /** gold for one press of the button; shown when there is no amount */ price?: number; act: Snippet;
    /** why nothing can be bought here now */ why?: string; mine?: boolean; /** the buttons stand two and two */ two?: boolean } = $props();
  const below = $derived(!!left || two);
</script>

<div class="box"><div class="tr" class:mine class:nopic={!pic} class:below>
  {#if pic}<span class="pic">{@render pic()}</span>{/if}
  <div class="tx">
    <strong class="nm">{@render name()}</strong>
    {#if sub}<div class="sub small muted">{@render sub()}</div>{/if}
    {#if children || why}<div class="small more">{@render children?.()}{#if why}<div class="why muted">{why}</div>{/if}</div>{/if}
  </div>
  <div class="foot">
    <div class="line">
      {#if left}{@render left()}{:else if price}<strong class="pr"><Price n={price} /></strong>{/if}
      <div class="act" class:two>{@render act()}</div>
    </div>
  </div>
</div></div>

<style>
  /* It asks its own width, not the window's: beside the map the panel is as narrow as a phone. */
  .box { container-type: inline-size; border-bottom: 1px solid var(--line); }
  .box:last-child { border-bottom: 0; }
  .tr { display: grid; grid-template-columns: 40px minmax(0, 1fr) auto; align-items: center; gap: 0.35rem 0.7rem; padding: 0.45rem 0; }
  .tr.nopic { grid-template-columns: minmax(0, 1fr) auto; }
  .pic { align-self: start; line-height: 0; padding-top: 0.15rem; }
  .tx { min-width: 0; display: grid; gap: 0.1rem; }
  .nm { overflow-wrap: anywhere; line-height: 1.25; }
  .sub { line-height: 1.35; }
  .mine .nm { color: var(--good); }
  .more { display: grid; gap: 0.1rem; line-height: 1.35; }
  .foot { min-width: 0; justify-self: end; }
  .line { display: flex; flex-direction: column; align-items: flex-end; gap: 0.2rem; }
  .pr { white-space: nowrap; }
  .act { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: 0.35rem; }
  .act.two { grid-auto-flow: row; grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .act :global(button) { min-width: 4.5rem; min-height: var(--h-2); font-size: 0.875rem; padding: 0.3rem 0.4rem; line-height: 1.15; }
  /* an amount, or four buttons: a foot of its own under the text, the amount left, the buttons as wide as each other */
  .below .foot { grid-column: 1 / -1; justify-self: stretch; }
  .below .line { flex-flow: row wrap; align-items: center; justify-content: space-between; gap: 0.35rem 0.7rem; }   /* with the Biggest text the buttons get a line of their own */
  .below .act { flex: 1 1 8rem; min-width: 0; max-width: 13rem; margin-left: auto; }
  .below .act :global(button) { min-width: 0; padding: 0.3rem 0.25rem; }
  @container (min-width: 600px) {
    .tr { grid-template-columns: 40px minmax(0, 1.15fr) minmax(0, 1fr) auto; gap: 0 0.9rem; }
    .tr.nopic { grid-template-columns: minmax(0, 1.15fr) minmax(0, 1fr) auto; }
    .tx { display: contents; }
    .pic { grid-row: 1 / 3; align-self: center; padding: 0; }
    .nm { grid-area: 1 / 2; align-self: end; } .nopic .nm { grid-area: 1 / 1; }
    .sub { grid-area: 2 / 2; align-self: start; } .nopic .sub { grid-area: 2 / 1; }
    .tr:not(:has(.sub)) .nm { grid-row: 1 / 3; align-self: center; }
    .more { grid-area: 1 / 3 / 3 / 4; align-self: center; } .nopic .more { grid-area: 1 / 2 / 3 / 3; }
    .foot, .below .foot { grid-area: 1 / 4 / 3 / 5; justify-self: end; } .nopic .foot { grid-area: 1 / 3 / 3 / 4; }
    .pr { min-width: 5.2rem; text-align: right; }   /* the facts of all rows start at the same place */
    .line, .below .line { flex-flow: row nowrap; align-items: center; justify-content: flex-end; gap: 0.7rem; }
    .below .act { flex: none; width: 13rem; margin: 0; }
  }
  @media (max-width: 860px) { .act :global(button) { min-height: var(--h-3); } }
  /* the Biggest text on a small phone: the price and the button get a line of their own, or they would stand on the words */
  @container (max-width: 18rem) { .foot { grid-column: 1 / -1; justify-self: stretch; } .tr:not(.below) .line { flex-flow: row wrap; align-items: center; justify-content: flex-end; gap: 0.35rem 0.7rem; } }
</style>
