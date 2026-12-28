<script lang="ts">
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  /**
   * v0.22.26: one companion's own tree. Columns are branches (which ones depend on its rarity and class),
   * nodes run down each branch: a node opens once the one above it has a rank. Pick a node to read it, then
   * Learn spends one of the companion's points. Resets cost gold at a tavern.
   */
  import { game } from '../lib/game.svelte';
  import { learnNode, NODE_KIND, resetTree, treeOf, type CompNode, type Companion } from '../lib/tavern.svelte';

  let { comp, atTavern = false }: { comp: Companion; atTavern?: boolean } = $props();
  const cols = $derived(treeOf(comp));
  const rank = (n: CompNode) => comp.tree[n.id] ?? 0;
  const open = (n: CompNode, list: CompNode[]) => n.depth === 0 || (comp.tree[list.find((x) => x.depth === n.depth - 1)?.id ?? ''] ?? 0) > 0;
  let selId = $state<string | null>(null);
  const sel = $derived(cols.flatMap((c) => c.nodes).find((n) => n.id === selId) ?? null);
  const selOpen = $derived(sel ? open(sel, cols.find((c) => c.branch === sel.branch)?.nodes ?? []) : false);
  const spent = $derived(Object.values(comp.tree).reduce((a, b) => a + b, 0));
  const inFight = $derived(Boolean(game.me?.battle));
  let busy = $state(false);
  let colsW = $state(0);
  // Narrow panels (the tavern sheet, phones) cannot show every branch at once: say so, the row scrolls sideways.
  const hidden = $derived(colsW > 0 && cols.length * 96 + (cols.length - 1) * 6 > colsW);

  async function learn() {
    if (!sel || busy) return;
    busy = true;
    try {
      await learnNode(comp, sel.id);
    } finally {
      busy = false;
    }
  }
  async function doReset() {
    if (await confirm(`Free all of ${comp.name}'s points for ${comp.reset_cost.toLocaleString()} gold?`)) void resetTree(comp);
  }
</script>

<div class="ctree">
  <div class="spread head">
    <span class="small">Points left <strong class="pts">{comp.points}</strong> <span class="muted">· {spent} spent · 1 per level</span><Info>Pick a node to read it. Square nodes are notables, double rings are companion skills (used on their own every few turns), diamonds are keystones.</Info></span>
    {#if atTavern && spent > 0}
      <button class="small" disabled={game.busy || inFight} onclick={doReset}>Reset ({comp.reset_cost.toLocaleString()}g)</button>
    {/if}
  </div>
  {#if hidden}<p class="muted tiny swipe">Scroll sideways for all {cols.length} branches →</p>{/if}
  <div class="cols" style="--n: {cols.length}" bind:clientWidth={colsW}>
    {#each cols as col (col.branch)}
      <div class="col">
        <div class="ch"><strong>{col.title}</strong><span class="muted tiny">{col.note}</span></div>
        {#each col.nodes as n (n.id)}
          {@const r = rank(n)}
          {@const ok = open(n, col.nodes)}
          <button
            class="node {n.kind}"
            class:on={r > 0}
            class:full={r >= n.max_rank}
            class:locked={!ok && r === 0}
            class:sel={selId === n.id}
            aria-pressed={selId === n.id}
            title={`${n.name}: ${n.descr}`}
            onclick={() => (selId = n.id)}
          >
            <span class="nm">{n.name}</span>
            <span class="pips" aria-label="{r} of {n.max_rank}">{#each { length: n.max_rank } as _, i}<i class:f={i < r}></i>{/each}</span>
          </button>
        {/each}
      </div>
    {/each}
  </div>
  {#if sel}
    <div class="detail">
      <div class="spread">
        <strong>{sel.name}</strong>
        <span class="muted small">{NODE_KIND[sel.kind]} · rank {rank(sel)}/{sel.max_rank}</span>
      </div>
      <p class="small">{sel.descr}</p>
      <div class="row">
        <button class="primary" disabled={busy || inFight || !selOpen || comp.points <= 0 || rank(sel) >= sel.max_rank} onclick={learn}>Learn (1 point)</button>
        {#if !selOpen}<span class="small muted">Learn the node above it first.</span>
        {:else if rank(sel) >= sel.max_rank}<span class="small muted">Mastered.</span>
        {:else if comp.points <= 0}<span class="small muted">No points left. Points come with levels.</span>{/if}
      </div>
    </div>
  {/if}
</div>

<style>
  .ctree { display: grid; gap: 0.45rem; }
  .head { gap: 0.4rem; flex-wrap: wrap; }
  .pts { color: var(--accent); }
  .swipe { margin: 0; text-align: right; }
  .cols { display: grid; grid-template-columns: repeat(var(--n), minmax(96px, 1fr)); gap: 0.35rem; overflow-x: auto; scroll-snap-type: x proximity; padding-bottom: 0.2rem; }
  .col { display: grid; gap: 0.3rem; align-content: start; min-width: 0; scroll-snap-align: start; }
  .ch { display: grid; text-align: center; line-height: 1.15; min-height: 2.3em; }
  .tiny { font-size: max(0.68rem, var(--fs-min)); }
  .node { display: grid; gap: 0.15rem; justify-items: center; padding: 0.3rem 0.25rem; border-radius: 999px; border: 1px solid var(--line);
          background: var(--panel-2); color: var(--muted); min-height: 44px; min-width: 0; text-align: center; line-height: 1.1; }
  .node .nm { font-size: max(0.74rem, var(--fs-min)); overflow-wrap: anywhere; }
  .node.notable { border-radius: 8px; }
  .node.skill { border-style: double; border-width: 3px; }
  .node.key { border-radius: 2px; border-color: var(--legendary); }
  .node.on { color: var(--text); border-color: var(--good); background: rgba(122, 176, 98, 0.1); }
  .node.full { background: rgba(122, 176, 98, 0.2); }
  .node.locked { border-style: dashed; background: none; }
  .node.sel { outline: 2px solid var(--accent); outline-offset: 1px; }
  .pips { display: flex; gap: 3px; }
  .pips i { width: 7px; height: 7px; border-radius: 50%; border: 1px solid var(--muted); }
  .pips i.f { background: var(--good); border-color: var(--good); }
  .detail { border: 1px solid var(--line); border-radius: 8px; padding: 0.5rem 0.6rem; display: grid; gap: 0.3rem; }
  .detail p { margin: 0; }
  .row { display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; }
</style>
