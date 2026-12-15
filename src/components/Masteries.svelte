<script lang="ts">
  // v0.8.8: Masteries. Very strong perks, several big bonuses each (some with a drawback).
  // A hero wears up to 3 at once: slots open at levels 10, 25 and 40. Swap freely outside fights.
  import { game, setMastery, treeClass } from '../lib/game.svelte';
  import { EFFECT_GLYPH, SPEC_COLORS, className, describeEffect, type Mastery, type PerkEffect } from '../lib/types';

  // v0.14.3: `embedded` is the short form shown inside the Skill tree's side panel.
  let { embedded = false }: { embedded?: boolean } = $props();
  let showAll = $state(false);
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const slots = $derived(me.mastery_slots ?? 0);
  const wornIds = $derived(me.masteries ?? []);
  const specs = $derived(game.subclasses.filter((s) => s.class === c.class));
  // v0.9.3: classless heroes of level 25+ wear the Wanderer's masteries.
  const tc = $derived(treeClass());
  const wanderer = $derived(tc === 'wanderer');
  const list = $derived(game.masteries.filter((m) => m.class === tc));
  const worn = $derived(wornIds.map((id) => list.find((m) => m.id === id)).filter((m): m is Mastery => !!m));
  const SLOT_LEVELS = [10, 25, 40];
  const fighting = $derived(c.action === 'fight');
  const hasSpec = (id: string | null) => !id || c.subclass === id || c.subclass2 === id;
  const colorOf = (m: Mastery) => (m.subclass ? SPEC_COLORS[Math.max(0, specs.findIndex((s) => s.id === m.subclass)) % SPEC_COLORS.length] : '#c9a14a');
  const groups = $derived([
    wanderer
      ? { id: null as string | null, title: "Wanderer's masteries", note: 'Found on the road, worn by nobody with a master.' }
      : { id: null as string | null, title: `${className(c.class)} masteries`, note: `Open to every ${className(c.class)}.` },
    ...specs.map((s) => ({ id: s.id as string | null, title: `${s.name} masteries`, note: hasSpec(s.id) ? 'Your specialization.' : `Needs the ${s.name} specialization.` })),
  ].sort((a, b) => Number(hasSpec(b.id)) - Number(hasSpec(a.id))));
  const effects = (m: Mastery) => Object.entries(m.effects) as [PerkEffect, number][];

  function why(m: Mastery): string | null {
    if (wornIds.includes(m.id)) return null;
    if (!hasSpec(m.subclass)) return `Needs the ${specs.find((s) => s.id === m.subclass)?.name ?? ''} specialization`;
    if (slots === 0) return 'Your first mastery slot opens at level 10';
    if (wornIds.length >= slots) return slots < 3 ? `All slots in use. The next opens at level ${SLOT_LEVELS[slots]}` : 'All 3 slots in use. Take one off first';
    if (fighting) return 'Finish your fight first';
    return null;
  }
</script>

{#snippet card(m: Mastery, compact = false)}
  {@const on = wornIds.includes(m.id)}
  {@const no = why(m)}
  <div class="m" class:on class:dim={!!no && !on} style="--c:{colorOf(m)}">
    <div class="spread">
      <strong class="nm">{m.name}</strong>
      {#if on}
        <button class="small" disabled={game.busy || fighting} onclick={() => setMastery(m.id, false)}>Take off</button>
      {:else if !compact}
        <button class="small primary" disabled={game.busy || !!no} onclick={() => setMastery(m.id, true)}>Wear</button>
      {/if}
    </div>
    <ul class="small">
      {#each effects(m) as [k, v] (k)}
        <li class:bad={v < 0}><span class="g">{EFFECT_GLYPH[k] ?? '•'}</span> {describeEffect(k, v, tc)}</li>
      {/each}
    </ul>
    {#if m.flavor && !compact}<p class="small muted"><em>{m.flavor}</em></p>{/if}
    {#if no && !on && !compact}<p class="small muted why">{no}.</p>{/if}
  </div>
{/snippet}

{#if embedded}
  <div class="emb">
    <p class="small muted tuck">
      The strongest perks in the game. Wear up to 3 (slots open at levels 10, 25 and 40) and swap them freely whenever you are not fighting.
    </p>
    <div class="slots one">
      {#each SLOT_LEVELS as lv, i (lv)}
        {@const m = worn[i]}
        <div class="slot" class:locked={i >= slots}>
          {#if m}
            {@render card(m, true)}
          {:else if i >= slots}
            <span class="muted small">🔒 Opens at level {lv}</span>
          {:else}
            <span class="muted small">Empty slot: wear a mastery below</span>
          {/if}
        </div>
      {/each}
    </div>
    {#each groups.filter((g) => showAll || hasSpec(g.id)) as g (g.title)}
      {@const ms = list.filter((m) => m.subclass === g.id && !wornIds.includes(m.id))}
      {#if ms.length}
        <div class="fx-g small muted">{g.title}</div>
        <div class="grid one">
          {#each ms as m (m.id)}{@render card(m)}{/each}
        </div>
      {/if}
    {/each}
    {#if !wanderer && specs.length}
      <button class="link small" onclick={() => (showAll = !showAll)}>{showAll ? 'Only the ones I can wear' : 'Show the masteries of other specializations'}</button>
    {/if}
  </div>
{:else}
<div class="stack">
  <div class="panel stack">
    <div class="spread">
      <h2>Masteries</h2>
      <span class="small">{worn.length} / {slots} worn</span>
    </div>
    <p class="small muted tuck">
      Masteries are the strongest perks in the game: each gives several big bonuses at once, and a few ask for something in
      return. You can wear <strong>up to 3</strong>: slots open at levels <strong>10</strong>, <strong>25</strong> and
      <strong>40</strong>. Put them on and take them off for free whenever you are not fighting, so you can try builds.
      Class masteries are open to everyone in your class; the others need that specialization.
    </p>
    {#if !tc}
      <p class="small muted">Join a class at a trainer in the Hearthmoor class hall first.</p>
    {:else}
      <div class="slots">
        {#each SLOT_LEVELS as lv, i (lv)}
          {@const m = worn[i]}
          <div class="slot" class:locked={i >= slots}>
            {#if m}
              {@render card(m, true)}
            {:else if i >= slots}
              <span class="muted small">🔒 Opens at level {lv}</span>
            {:else}
              <span class="muted small">Empty slot: wear a mastery below</span>
            {/if}
          </div>
        {/each}
      </div>
    {/if}
  </div>

  {#if tc}
    {#each groups as g (g.title)}
      {@const ms = list.filter((m) => m.subclass === g.id)}
      {#if ms.length}
        <div class="panel">
          <h3>{g.title}</h3>
          <p class="small muted">{g.note}</p>
          <div class="grid">
            {#each ms as m (m.id)}{@render card(m)}{/each}
          </div>
        </div>
      {/if}
    {/each}
  {/if}
</div>
{/if}

<style>
  .emb { display: flex; flex-direction: column; gap: 0.45rem; }
  .emb p { margin: 0; }
  .slots.one, .grid.one { grid-template-columns: 1fr; gap: 0.4rem; margin-top: 0; }
  .slots.one .slot { min-height: 2.6rem; }
  .fx-g { margin-top: 0.3rem; text-transform: uppercase; letter-spacing: 0.05em; font-size: max(0.72rem, var(--fs-min)); }
  .slots { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 0.6rem; }
  .slot { border: 1px dashed var(--line); border-radius: 10px; min-height: 5.5rem; display: grid; align-items: center; justify-items: center; padding: 0.2rem; }
  .slot:has(.m) { border-style: solid; border-color: transparent; padding: 0; justify-items: stretch; align-items: stretch; }
  .slot.locked { opacity: 0.6; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 0.6rem; margin-top: 0.4rem; }
  .m { border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.55rem 0.65rem; background: var(--panel-2);
    display: flex; flex-direction: column; gap: 0.3rem; }
  .m.on { border-color: var(--c); box-shadow: 0 0 12px color-mix(in srgb, var(--c) 35%, transparent); }
  .m.dim { opacity: 0.6; }
  .m .nm { color: var(--c); }
  .m ul { list-style: none; padding: 0; margin: 0; }
  .m li { margin: 0.1rem 0; }
  .m li.bad { color: var(--bad, #e07a6a); }
  .m .g { display: inline-block; width: 1.1rem; color: var(--c); }
  .m p { margin: 0; }
</style>
