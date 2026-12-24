<script lang="ts">
  // v0.41.0: one row of a shop, the same at every counter: picture | name and facts | how many or the price, and the buttons.
  // In a narrow panel the last part is a foot of its own: `left` on the left, the buttons as wide as each other on the right, and under
  // them why a button is off. Two buttons to a line; four (a market) stand two by two.
  import type { Snippet } from 'svelte';
  let { pic, name, sub, children, left, price, act, why = '', mine = false, two = false }: {
    pic?: Snippet; /** the name and nothing else */ name: Snippet; /** tier, level, how many you have */ sub?: Snippet; /** what it does; requirements as chips, once */ children?: Snippet;
    /** the amount */ left?: Snippet; /** gold for one press of the button; shown when there is no amount */ price?: number; act: Snippet;
    /** why nothing can be bought here now */ why?: string; mine?: boolean; /** the buttons stand two and two */ two?: boolean } = $props();
</script>

<div class="box"><div class="tr" class:mine class:nopic={!pic}>
  {#if pic}<span class="pic">{@render pic()}</span>{/if}
  <div class="tx">
    <strong class="nm">{@render name()}</strong>
    {#if sub}<div class="sub small muted">{@render sub()}</div>{/if}
    {#if children}<div class="small more">{@render children()}</div>{/if}
  </div>
  <div class="foot">
    <div class="line">
      {#if left}{@render left()}{:else if price}<span class="price">◉ {price.toLocaleString()}</span>{/if}
      <div class="act" class:two>{@render act()}</div>
    </div>
    {#if why}<div class="why small muted">{why}</div>{/if}
  </div>
</div></div>

<style>
  /* It asks its own width, not the window's: beside the map the panel is as narrow as a phone. */
  .box { container-type: inline-size; border-bottom: 1px solid var(--line); }
  .box:last-child { border-bottom: 0; }
  .tr { display: grid; grid-template-columns: 40px minmax(0, 1fr); gap: 0.5rem 0.7rem; padding: 0.6rem 0; }
  .tr.nopic { grid-template-columns: minmax(0, 1fr); }
  .pic { align-self: start; line-height: 0; }
  .tx { min-width: 0; display: grid; gap: 0.15rem; }
  .nm { overflow-wrap: anywhere; line-height: 1.3; }
  .mine .nm { color: var(--good); }
  .more { display: grid; gap: 0.15rem; }
  .foot { grid-column: 1 / -1; display: grid; gap: 0.2rem; }
  .line { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0.35rem 0.7rem; }   /* with the Biggest text the buttons get a line of their own */
  .price { color: var(--accent); font-weight: 700; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .act { flex: 1 1 8rem; min-width: 0; max-width: 13rem; margin-left: auto; display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: 0.35rem; }
  .act.two { grid-auto-flow: row; grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .act :global(button) { font-size: 0.875rem; padding: 0.3rem 0.25rem; line-height: 1.15; }
  .act:not(.two) :global(button:only-child) { justify-self: end; min-width: 8rem; }
  .why { text-align: right; }
  @container (min-width: 600px) {
    .tr { grid-template-columns: 40px minmax(0, 1fr) auto; align-items: center; }
    .tr.nopic { grid-template-columns: minmax(0, 1fr) auto; }
    .foot { grid-column: auto; justify-items: end; }
    .act { flex: none; width: 13rem; }
  }
</style>
