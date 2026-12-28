<script lang="ts">
  // v0.43.0: what you can do about one quest: a single gold button (the way there, the hand-in, the talk), the map, and giving it up.
  // It stands under the words of the quest on a PC and in the foot of its sheet on a phone.
  import Why from './Why.svelte';
  import { game } from '../lib/game.svelte';
  import { askAbandon, claimQuest, dialogue, TRAINERS, type Quest } from '../lib/city.svelte';
  import { heldBy } from '../lib/held';
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { atTarget, giverTarget, goTo, leaveTrail, placeName, secondsTo, stepFor, trail, type Step } from '../lib/nextstep.svelte';
  import { TOWNSFOLK } from '../lib/townsfolk.svelte';

  let { q, offer, gold = true, mainBtn = $bindable() }: { q: Quest; /** a quest that waits to be taken: the step that leads to its giver */ offer?: Step | null;
    /** false: something else on the screen has the gold button */ gold?: boolean; mainBtn?: HTMLButtonElement } = $props();

  const step = $derived(q.status ? stepFor(q) : (offer ?? null));
  const teller = $derived(TOWNSFOLK.find((p) => (p.gives ?? []).includes(q.npc)));
  /** Where the next thing about it is done; undefined: here, or anywhere. */
  const way = $derived.by(() => {
    const t = q.status === 'ready' ? (q.afar ? undefined : giverTarget(q)) : step?.target;
    return t && !atTarget(t) ? t : undefined;
  });
  const secs = $derived(way ? secondsTo(way) : null);
  const stuck = $derived(game.busy || !!game.me!.character.action || !!game.me!.character.auto_monster || !!game.me!.battle);
  const land = $derived.by(() => {
    if (q.status === 'ready' || q.kind === 'do') return null;
    if (q.kind === 'land') return q.target;
    const zone = q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id;
    return game.zones.find((z) => z.id === zone)?.region ?? null;
  });
  const act = $derived.by((): { label: string; run: () => void; off?: boolean } | null => {
    if (q.status === 'ready') {
      if (!q.afar && teller) return { label: `💬 Talk to ${teller.name}`, run: () => (dialogue.with = teller.id) };
      if (q.afar || (!(q.npc in TRAINERS) && giverTarget(q))) return { label: 'Hand in', run: () => void claimQuest(q.id), off: game.busy };
      return { label: 'Go to the city', run: () => (game.wantTab = 'city') };
    }
    const a = step?.act;
    if (!a || a.tab === 'quests') return null;
    // A fight begins where the monsters are, not out of a list: there the wounds are looked after first.
    return a.fight ? { label: 'To the hunting ground', run: () => (game.wantTab = 'adventure') } : { label: a.label, run: a.run, off: a.disabled };
  });
  function map() { game.mapLand = land; game.mapOpen = true; game.wantTab = 'adventure'; }
</script>

<div class="acts">
  {#if trail.to}
    <p class="small good on">🚶 On the way to {placeName(trail.to)}…</p>
    <button class="link small" onclick={leaveTrail} title="You finish this leg and stop there">Stop there</button>
  {:else if way && secs === null}
    <p class="small muted on">{placeName(way)}: no road leads there from here.</p>
  {:else if way}
    <Why text={heldBy()}>{#snippet children(by)}<button class:primary={gold} class="main" disabled={stuck} aria-describedby={by} bind:this={mainBtn} onclick={() => goTo(way!)}>🚶 Take me there{secs ? ` · ${fmtDur(secs)}` : ''}</button>{/snippet}</Why>
  {:else if act}
    <Why text={act.off ? heldBy() : null}>{#snippet children(by)}<button class:primary={gold} class="main" disabled={act!.off} aria-describedby={by} bind:this={mainBtn} onclick={act!.run}>{act!.label}</button>{/snippet}</Why>
  {/if}
  {#if land}<button onclick={map}>Show on the map</button>{/if}
  <!-- v0.40.0: a finished one too, or a quest whose giver is out of reach would hold its place forever. -->
  {#if q.status}<button class="link small ab" disabled={game.busy} onclick={() => askAbandon(q)}>Abandon</button>{/if}
</div>

<style>
  .acts { display: flex; flex-wrap: wrap; align-items: flex-start; gap: var(--s-2); }
  .on { flex: 1 1 12rem; margin: 0; align-self: center; }
  .ab { margin-left: auto; min-height: var(--h-3); }
</style>
