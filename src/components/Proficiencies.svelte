<script lang="ts">
  // Proficiencies (v0.6.3): passive skills that grow with use and gate better gear, tools and patterns.
  import { game } from '../lib/game.svelte';
  import { profLevel, profXpFor, type ProfKind } from '../lib/types';

  const me = $derived(game.me!);
  const KINDS: { id: ProfKind; label: string; how: string }[] = [
    { id: 'weapon', label: 'Weapons', how: 'Win fights holding them.' },
    { id: 'armor', label: 'Armor', how: 'Win fights wearing it.' },
    { id: 'gathering', label: 'Gathering', how: 'Gather, or skin what you kill.' },
    { id: 'crafting', label: 'Crafting', how: 'Make things at the Workshop.' },
  ];
  let open = $state(false);
  const xp = (id: string) => me.profs?.[id] ?? 0;
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Proficiencies</h3>
    <button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Show'}</button>
  </div>
  {#if !open}
    {@const top = game.proficiencies.filter((p) => xp(p.id) > 0).sort((a, b) => xp(b.id) - xp(a.id)).slice(0, 4)}
    <p class="small muted">
      {#if top.length}{top.map((p) => `${p.name} ${profLevel(xp(p.id))}`).join(' · ')}{:else}Nothing practised yet.{/if}
      Better weapons, armor, tools and Workshop patterns need them (tier 2: 5, tier 3: 10, then +10 a tier).
    </p>
  {:else}
    {#each KINDS as k (k.id)}
      <div class="kind">
        <div class="spread"><strong class="small">{k.label}</strong><span class="small muted">{k.how}</span></div>
        {#each game.proficiencies.filter((p) => p.kind === k.id) as p (p.id)}
          {@const lv = profLevel(xp(p.id))}
          {@const from = profXpFor(lv)}
          {@const to = profXpFor(Math.min(100, lv + 1))}
          <div class="prof" title={p.blurb}>
            <span class="name small">{p.name}</span>
            <span class="lv">{lv}</span>
            <div class="meter"><div style="width:{lv >= 100 ? 100 : ((xp(p.id) - from) / Math.max(1, to - from)) * 100}%"></div></div>
            <span class="small muted xp">{lv >= 100 ? 'max' : `${xp(p.id) - from}/${to - from}`}</span>
          </div>
        {/each}
      </div>
    {/each}
  {/if}
</div>

<style>
  .kind { border-top: 1px solid var(--line); padding-top: 0.35rem; }
  .prof { display: grid; grid-template-columns: 8.5rem 2rem 1fr 5.5rem; gap: 0.5rem; align-items: center; margin: 0.2rem 0; }
  .lv { font-weight: 700; text-align: right; }
  .meter { height: 6px; background: var(--panel-2, #2a241c); border-radius: 3px; overflow: hidden; }
  .meter div { height: 100%; background: var(--accent); }
  .xp { text-align: right; }
  @media (max-width: 420px) { .prof { grid-template-columns: 7rem 1.8rem 1fr; } .xp { display: none; } }
</style>
