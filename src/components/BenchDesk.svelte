<script lang="ts">
  /**
   * v0.42.1: the frame of every workbench on a PC. The desk holds the piece, what it takes, the odds and the one gold button, and stays in sight. Beside it stand the choices, a line for each:
   * its number, its name and what is picked. One is open at a time. Where the panel is narrow (under 600 px) the piece comes first, then the choices, and what it takes stays at the lower edge.
   * Phones have a way of their own (PhoneSheet, PickRow, PhoneBar).
   */
  import { tick, type Snippet } from 'svelte';
  import type { BenchStep } from '../lib/benchsteps';
  import NavIcon from './NavIcon.svelte';
  let { steps, open = $bindable(null), color = '#4a4038', light = color, art, about, cost, odds, make, body, children }: {
    steps: BenchStep[]; /** the choice whose list is shown */ open?: string | null;
    /** what the piece is made of, and what shines on it */ color?: string; light?: string;
    /** the drawing */ art: Snippet; /** its name and numbers */ about: Snippet; /** what it takes */ cost?: Snippet; /** how often it fails, how good it comes out */ odds?: Snippet; /** the button, and why it is off */ make: Snippet;
    /** the list of one choice */ body: Snippet<[string]>; /** under the choices */ children?: Snippet;
  } = $props();
  const uid = $props.id();
  let root = $state<HTMLElement>();
  let high = $state(0), takes = $state(0);

  // The list with the keyboard's place in it goes away when the next choice opens: its place moves to the line of that choice.
  // svelte-ignore state_referenced_locally
  let was = open;
  $effect.pre(() => {
    const now = open, before = was;
    if (now === before) return;
    was = now;
    if (!root?.querySelector('.in')?.contains(document.activeElement)) return;
    void tick().then(() => root?.querySelector<HTMLElement>(`[data-step="${now ?? before}"]`)?.focus());
  });
</script>

<div class="bd" style:--c={color} style:--t={light}>
  <div class="bench" bind:this={root} style:--high="{high}px" style:--takes="{takes}px">
    <div class="desk">
      <section class="piece" bind:offsetHeight={high}><div class="pic">{@render art()}</div><div class="about">{@render about()}</div>{#if odds}<div class="odds">{@render odds()}</div>{/if}</section>
      <section class="make">
        {#if cost || odds}<div class="takes" bind:offsetHeight={takes}>{@render cost?.()}{#if odds}<div class="odds">{@render odds()}</div>{/if}</div>{/if}
        <div class="do">{@render make()}</div>
      </section>
    </div>
    <div class="steps">
      {#each steps as s, i (s.id)}
        <section class="step" class:open={open === s.id} class:quiet={s.quiet}>
          <button class="sh" data-step={s.id} aria-expanded={open === s.id} aria-controls={open === s.id ? `${uid}-${s.id}` : undefined} onclick={() => (open = open === s.id ? null : s.id)}>
            <span class="no" aria-hidden="true">{s.quiet ? '' : i + 1}</span><span class="lb">{s.label}</span>
            <span class="v" title={s.sub ? `${s.value} · ${s.sub}` : undefined}>{s.value}{#if s.sub}{' '}<span class="s">{s.sub}</span>{/if}</span>
            {#if s.right}<span class="r {s.tone ?? ''}">{s.right}</span>{/if}
            <NavIcon name={open === s.id ? 'up' : 'down'} size={16} />
          </button>
          {#if open === s.id}<div class="in" id="{uid}-{s.id}">{@render body(s.id)}</div>{/if}
        </section>
      {/each}
      {@render children?.()}
    </div>
  </div>
</div>

<style>
  .bd { container-type: inline-size; position: relative; }
  .bench { display: flex; flex-direction: column; gap: 0.6rem; }
  /* Narrow: the desk is no box, its two parts stand before and after the choices. */
  .desk { display: contents; }
  .piece {
    order: 1; display: grid; grid-template-columns: 5.4rem minmax(0, 1fr); align-items: center; gap: 0 0.7rem; padding: 0.4rem 0.7rem 0.4rem 0.45rem; border: 1px solid var(--line); border-radius: var(--r-3);
    background: linear-gradient(180deg, color-mix(in srgb, var(--c) 10%, #14100e), #0f0c0a);
  }
  /* The light lies behind the drawing only: words on a lit ground were too faint. */
  .pic { border-radius: var(--r-2); background: radial-gradient(circle closest-side, color-mix(in srgb, var(--t) 34%, transparent), transparent); }
  .pic :global(.fa) { display: block; width: 100%; height: auto; }
  .about { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.15rem; min-width: 0; justify-items: start; line-height: 1.3; }
  .about :global(h4) { margin: 0; font-size: var(--fs-5); line-height: 1.2; overflow-wrap: anywhere; }
  .about :global(.stats) { display: flex; flex-wrap: wrap; gap: 0 0.7rem; }
  .make {
    order: 3; position: sticky; bottom: 0; z-index: 3; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.4rem; padding: 0.5rem 0.65rem 0.6rem; border: 1px solid var(--line); border-radius: var(--r-3);
    background: var(--panel-2); box-shadow: 0 0.9rem 0 0 var(--panel), 0 -10px 16px -12px #000;
  }
  .takes, .do { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.4rem; }
  .make :global(p) { margin: 0; }
  /* The odds stand in two places and are seen in one: with the piece where it is narrow, so that the lower edge holds only the cost and the button. */
  .make .odds { display: none; }
  .piece .odds { grid-column: 1 / -1; padding: 0.2rem 0 0.1rem 0.3rem; }
  .steps { order: 2; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.35rem; min-width: 0; }
  .step { min-width: 0; border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); }
  .step.open { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); background: var(--panel); }
  .sh { display: flex; align-items: center; gap: 0.6rem; width: 100%; min-height: var(--h-4); padding: 0.25rem 0.7rem; border: 0; background: none; text-align: left; line-height: 1.25; }
  .no { flex: none; width: 0.8rem; color: var(--muted); font-variant-numeric: tabular-nums; }
  .quiet .no { display: none; }
  .lb { flex: none; width: 5.2rem; color: var(--muted); overflow-wrap: anywhere; white-space: normal; }
  .quiet .lb { width: auto; color: var(--text); }
  .v { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .s { font-size: var(--fs-2); color: var(--muted); }
  .r { flex: none; max-width: 40%; font-size: var(--fs-2); text-align: right; color: var(--muted); }
  .r.good { color: var(--good); } .r.bad { color: var(--bad-text); }
  .sh > :global(.ni) { flex: none; color: var(--muted); }
  .open .sh > :global(.ni) { color: var(--accent); }
  .in { padding: 0.1rem 0.7rem 0.7rem; }
  .in :global(.hint) { margin: 0 0 0.45rem; }
  @container (min-width: 600px) {
    .bench { display: grid; grid-template-columns: 16.5rem minmax(0, 1fr); gap: 0.9rem 1rem; }
    .desk { display: flex; flex-direction: column; min-width: 0; }
    .piece { grid-template-columns: 58px minmax(0, 1fr); padding: 0.1rem 0.6rem 0.1rem 0.35rem; position: sticky; top: 0; z-index: 1; box-shadow: 0 -0.7rem 0 0 var(--panel); }
    /* One box under the piece, in two parts. Where the window is too low for all, the button stands on the end of what it takes, and the piece is covered last: its name and numbers stay in sight. */
    .make { display: contents; }
    .takes, .do { order: 1; position: sticky; gap: 0.3rem; padding: 0.3rem 0.65rem 0.4rem; border: 1px solid var(--line); background: var(--panel-2); }
    .takes { top: calc(var(--high) + 0.35rem); margin-top: 0.35rem; border-bottom: 0; border-radius: var(--r-3) var(--r-3) 0 0; }
    .do { top: calc(var(--high) + 0.35rem + var(--takes)); bottom: -0.5rem; z-index: 3; border-radius: 0 0 var(--r-3) var(--r-3); box-shadow: 0 0.9rem 0 0 var(--panel), 0 -10px 16px -12px #000; }
    .do:first-child { margin-top: 0.35rem; border-radius: var(--r-3); }
    .make .odds { display: block; }
    .piece .odds { display: none; }
    .steps { align-self: start; }
  }
  @container (min-width: 600px) {
    @media (min-height: 901px) {
      .piece { grid-template-columns: minmax(0, 1fr); gap: 0.3rem; padding: 0.7rem; text-align: center; }
      .pic { width: 118px; justify-self: center; }
      .about { justify-items: center; }
      .about :global(.stats) { justify-content: center; }
    }
  }
</style>
