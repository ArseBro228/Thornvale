<script lang="ts" generics="T extends Choice">
  // The one frame of the choices that make a hero: the people, the side, the class. Names at the left, the one you look at on the right,
  // and a foot that never scrolls: what happens to a choice later, and the one button. On a phone the names come first and each of them
  // opens as a page of its own; ‹, Back and Escape lead to the names again. Arrows walk along the names.
  // It hangs on the page itself (as Window does), so no panel can cut it off. The parts of a detail are written by whoever uses it and
  // drawn here: .top (picture, .say with the h3, .pm with what it .gives and .costs), .facts, .lore.
  import { tick, type Snippet } from 'svelte';
  import { holdFocus } from '../lib/modal';
  import { screen } from '../lib/screen.svelte';
  import type { Choice } from '../lib/choice';
  import NavIcon from './NavIcon.svelte';

  let { title, sub = '', kind, rows, pick = $bindable(null), yes, note = '', busy = false, onyes, onclose, z = 'var(--z-gate)', heading, intro, detail, tools }: {
    title: string; /** one sentence: beside the title, on a phone above the names */ sub?: string; /** the class of a row, for the journeys: button.race */ kind: string;
    rows: T[]; pick?: string | null; /** what the button says, also while nothing is chosen (then it is off) */ yes: string; /** beside the button: can it be changed later? */ note?: string;
    busy?: boolean; onyes: () => void; /** without it the window stays until something is chosen */ onclose?: () => void; z?: number | string;
    /** above a row: the title of a group */ heading?: Snippet<[T]>; /** on a PC, while nothing is chosen */ intro?: Snippet; /** about the chosen one */ detail: Snippet; /** in the head, before ✕ */ tools?: Snippet } = $props();

  let box = $state<HTMLElement>(), list = $state<HTMLElement>(), page = $state<HTMLElement>();
  /** On a phone: the page of the chosen one lies over the names. Whoever comes with one chosen sees its page at once. */
  // svelte-ignore state_referenced_locally
  let open = $state(!!pick);
  const chosen = $derived(rows.find((r) => r.id === pick));
  const paged = $derived(screen.phone && open && !!chosen);
  const stop = $derived(chosen && !chosen.off ? chosen.id : rows.find((r) => !r.off)?.id);
  $effect(() => { void pick; page?.scrollTo(0, 0); });

  function hang(node: HTMLElement) {
    document.body.append(node);
    const back = box && holdFocus(box);
    return () => { node.remove(); back?.(); };
  }
  const row = (id: string | null | undefined) => list?.querySelector<HTMLElement>(`[data-id="${id}"]`);
  async function look(id: string) {
    pick = id;
    if (!screen.phone) return;
    open = true;
    await tick();
    box?.querySelector<HTMLElement>('.hb')?.focus({ preventScroll: true });
  }
  async function names() {
    open = false;
    await tick();
    row(pick)?.focus({ preventScroll: true });
  }
  function key(e: KeyboardEvent) {
    if (e.key === 'Escape') { if (paged) void names(); else onclose?.(); return; }
    const can = rows.filter((r) => !r.off), at = can.findIndex((r) => r.id === pick), n = can.length;
    const to = e.key === 'ArrowDown' || e.key === 'ArrowRight' ? (at + 1) % n : e.key === 'ArrowUp' || e.key === 'ArrowLeft' ? (at < 1 ? n : at) - 1 : e.key === 'Home' ? 0 : e.key === 'End' ? n - 1 : -1;
    if (to < 0 || !n || paged || (e.target !== box && !list?.contains(e.target as Node))) return;
    e.preventDefault();
    pick = can[to].id;
    row(pick)?.focus();
  }
</script>

<div class="back" style:z-index={z} role="presentation" {@attach hang} onclick={(e) => { if (e.target === e.currentTarget) onclose?.(); }}>
  <div class="chooser" bind:this={box} role="dialog" aria-modal="true" aria-label={title} tabindex="-1" data-stays={onclose || paged ? undefined : true} onkeydown={key}>
    <header>
      {#if paged}<button class="hb" onclick={names} aria-label="Back"><NavIcon name="left" size={22} /></button>{/if}
      <h2>{paged ? chosen?.name : title}</h2>
      {#if sub && !screen.phone}<p class="small muted">{sub}</p>{/if}
      {@render tools?.()}
      {#if onclose}<button class="x" onclick={onclose} aria-label="Close">✕</button>{/if}
    </header>
    <div class="body">
      <div class="names" inert={paged}>
        {#if sub && screen.phone}<p class="small muted">{sub}</p>{/if}
        <div class="list" role="radiogroup" aria-label={title} bind:this={list}>
          {#each rows as r (r.id)}
            {@render heading?.(r)}
            <button class="opt {kind}" class:on={r.id === pick} data-id={r.id} role="radio" aria-checked={r.id === pick} tabindex={r.id === stop ? 0 : -1} disabled={r.off} style:--c={r.color} onclick={() => look(r.id)}>
              {#if r.art}<img src={r.art} alt="" width="48" height="48" loading="lazy" decoding="async" />{:else}<span class="sign" aria-hidden="true">{r.sign}</span>{/if}
              <span class="b"><strong>{r.name}</strong>{#if r.tag}<span class="tag">{r.tag}</span>{/if}<span class="line">{r.line}</span></span>
              {#if r.count}<span class="count" title={r.count.say}><NavIcon name="social" size={15} /><span aria-hidden="true">{r.count.n}</span><span class="sr">{r.count.say}</span></span>{/if}
            </button>
          {/each}
        </div>
      </div>
      {#if chosen ? paged || !screen.phone : !screen.phone}
        <div class="detail" bind:this={page}>{#if chosen}{@render detail()}{:else}{@render intro?.()}{/if}</div>
      {/if}
    </div>
    <footer>
      {#if note}<p class="small muted">{note}</p>{/if}
      <button class="primary go" disabled={!chosen || chosen.off || busy} onclick={onyes}>{yes}</button>
    </footer>
  </div>
</div>

<style>
  .back { position: fixed; inset: 0; display: grid; place-items: center; padding: 0 max(var(--s-4), var(--notch-r)) 0 max(var(--s-4), var(--notch-l)); background: rgb(0 0 0 / 0.66); }
  .chooser { display: flex; flex-direction: column; width: 100%; max-width: 1060px; height: min(720px, 92vh); height: min(720px, 92dvh); overflow: hidden; outline: none; background: var(--panel); border-radius: var(--r-3);
    border: 1px solid color-mix(in srgb, var(--accent) 35%, var(--line)); box-shadow: 0 18px 60px rgb(0 0 0 / 0.55); }
  header { flex: none; display: flex; align-items: center; gap: var(--s-1) var(--s-4); min-height: 3.4rem; padding: var(--s-1) var(--s-2) var(--s-1) 1.2rem; border-bottom: 1px solid var(--line);
    background: linear-gradient(to bottom, color-mix(in srgb, var(--accent) 9%, var(--panel)), var(--panel)); }
  h2 { flex: none; margin: 0; color: var(--accent); overflow-wrap: anywhere; }
  header p { flex: 1; min-width: 0; margin: 0; }
  .hb, .x { flex: none; display: grid; place-items: center; width: 2.75rem; height: 2.75rem; min-height: var(--h-4); padding: 0; background: none; border: 0; font-size: 1.1rem; color: var(--muted); }
  .hb { margin-left: -0.6rem; color: var(--accent); }
  .hb:hover, .x:hover { color: var(--text); }

  .body { position: relative; flex: 1; min-height: 0; display: grid; grid-template: minmax(0, 1fr) / 20rem minmax(0, 1fr); }
  .names, .detail { min-width: 0; overflow: hidden auto; overscroll-behavior: contain; }
  .names { padding: 0.7rem; border-right: 1px solid var(--line); }
  .names > p { margin: 0 0 var(--s-3); }
  .list { display: grid; gap: 0.35rem; }
  .opt { display: grid; grid-template-columns: 48px minmax(0, 1fr) auto; gap: 0 0.75rem; align-items: center; min-height: 64px; padding: 0.4rem 0.6rem 0.4rem 0.45rem; text-align: left; font-weight: normal; line-height: 1.25;
    color: inherit; background: var(--panel-2); border: 1px solid var(--line); border-left: 4px solid var(--c, var(--line)); border-radius: var(--r-2); }
  .opt.on { border-color: var(--accent); border-left-color: var(--c, var(--accent)); background: var(--chosen); }
  .opt img, .sign { width: 48px; height: 48px; border-radius: var(--r-2); object-fit: cover; }
  .sign { display: grid; place-items: center; font-size: 1.5rem; background: color-mix(in srgb, var(--c, var(--line)) 24%, transparent); }
  .b { min-width: 0; overflow-wrap: anywhere; }
  .tag { display: inline-block; margin-left: 0.4rem; padding: 0 0.45rem; border: 1px solid var(--good); border-radius: 999px; font-size: var(--fs-1); color: var(--good); }
  .line { display: block; margin-top: 0.1rem; font-size: var(--fs-2); color: var(--muted); }
  .count { display: flex; align-items: center; gap: 0.25rem; font-size: var(--fs-2); color: var(--muted); font-variant-numeric: tabular-nums; }

  .detail { padding: 1rem 1.2rem; display: grid; gap: 0.9rem; align-content: start; }
  .detail :global(p) { margin: 0; }
  .detail :global(.top) { display: grid; grid-template: auto 1fr / 200px minmax(0, 1fr); gap: 0.6rem 1.1rem; align-items: start; }
  .detail :global(.top.wide) { grid-template-columns: 300px minmax(0, 1fr); }
  .detail :global(.top > img) { grid-row: 1 / 3; display: block; width: 100%; height: auto; border-radius: var(--r-3); border: 1px solid color-mix(in srgb, var(--accent) 30%, transparent); }
  .detail :global(.top.bare) { grid-template-columns: minmax(0, 1fr); }
  .detail :global(.say) { display: grid; gap: 0.4rem; }
  .detail :global(h3) { margin: 0; font-size: 1.5rem; text-transform: none; letter-spacing: 0; color: var(--text); }
  .detail :global(.pm) { display: grid; grid-template-columns: max-content minmax(0, 1fr); gap: 0.35rem 0.9rem; margin: 0; }
  .detail :global(.pm dt) { color: var(--muted); }
  .detail :global(.pm dd) { grid-column: 2; margin: 0; }
  .detail :global(.gives) { color: var(--good); }
  .detail :global(.costs) { color: var(--bad-text); }
  .detail :global(.facts) { display: grid; grid-template-columns: max-content minmax(0, 1fr); gap: 0.4rem 1rem; margin: 0; padding: 0.75rem 0.9rem; border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); font-size: var(--fs-3); }
  .detail :global(.facts dt) { color: var(--muted); }
  .detail :global(.facts dd) { margin: 0; }
  .detail :global(.lore) { font-style: italic; color: var(--muted); }

  footer { flex: none; display: flex; align-items: center; gap: var(--s-2) var(--s-4); padding: 0.7rem 1.2rem; border-top: 1px solid var(--line); background: var(--panel-2); }
  footer p { flex: 1; margin: 0; }
  .go { min-width: 15rem; min-height: var(--h-4); margin-left: auto; }
  .go:disabled { opacity: 1; background: transparent; color: var(--muted); border-color: var(--line); }

  @media (max-width: 860px) {
    .back { padding: 0; }
    .chooser { max-width: none; height: 100vh; height: 100dvh; padding: env(safe-area-inset-top) var(--notch-r) 0 var(--notch-l); border: 0; border-radius: 0; }
    header { padding-left: 0.9rem; }
    h2 { flex: 1; min-width: 0; }
    .body { grid-template-columns: minmax(0, 1fr); }
    .names { border: 0; padding: 0.7rem 0.75rem 1rem; }
    .detail { position: absolute; inset: 0; padding: 0.9rem 0.9rem 1.2rem; background: var(--panel); }
    .detail :global(h3) { display: none; }   /* the head of the page says the name */
    .detail :global(.top) { grid-template: auto auto / 112px minmax(0, 1fr); gap: 0.8rem 0.9rem; }
    .detail :global(.top.wide) { grid-template: auto auto auto / minmax(0, 1fr); }
    .detail :global(.top > img) { grid-row: 1; }
    .detail :global(.pm) { grid-column: 1 / -1; }
    .detail :global(.facts) { grid-template-columns: minmax(0, 1fr); gap: 0; }
    .detail :global(.facts dd) { margin-bottom: 0.5rem; }
    .detail :global(.facts dd:last-child) { margin-bottom: 0; }
    footer { flex-direction: column; align-items: stretch; padding: 0.6rem 0.9rem calc(0.6rem + env(safe-area-inset-bottom)); }
    footer p { flex: none; }
    .go { min-width: 0; margin: 0; }
  }
</style>
