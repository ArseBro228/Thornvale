<script lang="ts">
  // v0.19.6: every hero picks a race once. New heroes see this right after naming their hero,
  // heroes from before the races see it on their next login.
  import { holdFocus } from '../lib/modal';
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { races, loadRaces, chooseRace } from '../lib/races.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import ArtSlot from './ArtSlot.svelte';

  let pick = $state<string | null>(null);
  const chosen = $derived(races.list.find((r) => r.id === pick) ?? null);
  const veteran = $derived((game.me?.character.level ?? 1) > 1);

  onMount(() => void loadRaces());

  // v0.22.8: a short stats guide right where the race bonuses are read (Arsen's ask).
  const STATS = [
    { name: 'Strength', does: 'Attack with swords, axes, maces, hammers, polearms and banner spears. Some armor, armor piercing and shield block.', who: 'Warden, Marshal' },
    { name: 'Dexterity', does: 'Attack with bows, crossbows, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.', who: 'Ranger, Monk, Bard, Artificer' },
    { name: 'Agility', does: 'Dodge, attack speed and double strikes. A chain blade and a trident also strike with it.', who: 'Mimic, Ranger, Monk' },
    { name: 'Intellect', does: 'Spell attack: magic skills, staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper is faster with it.', who: 'Arcanist, Priest, Necromancer, Druid, Hourkeeper' },
    { name: 'Spirit', does: 'Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade or a deck of cards.', who: 'Priest, Bard, Twinsoul, Augur, casters' },
    { name: 'Vitality', does: '+10 max HP a point, some armor, a little healing each turn and poison resistance. Attack with a grave spade.', who: 'everyone' },
    { name: 'Resolve', does: 'Resistance to fire, frost, lightning, shadow and arcane, and shaking off bleeds, burns, seals and dazes. Attack with a vowblade.', who: 'Oathsworn; everyone else a little, more against bosses' },
  ];
  let statsOpen = $state(false);
</script>

<div class="backdrop">
  <div class="panel sheet" role="dialog" aria-modal="true" aria-labelledby="race-title" data-stays {@attach holdFocus}>
    <ArtSlot slot="race-picker" />
    <h2 id="race-title">Choose your race</h2>
    {#if veteran}
      <p class="small">The world of Thornvale is growing: its peoples now differ. Choose the race of {game.me?.character.name}. You choose once, and it cannot be changed later.</p>
    {:else}
      <p class="small">Who are you? Each race has a few strengths and a few weaknesses. You choose once, and it cannot be changed later.</p>
    {/if}
    <div class="stats small">
      <button class="link small" onclick={() => (statsOpen = !statsOpen)} aria-expanded={statsOpen}>
        {statsOpen ? '▾' : '▸'} What do the stats mean?
      </button>
      {#if statsOpen}
        <p class="muted">Every level gives you 5 attribute points to spend on the Hero tab. A race adds a few points and a perk on top, so pick the one whose bonus helps the way you want to fight. Any race can take any class.</p>
        <table>
          <tbody>
            {#each STATS as st (st.name)}
              <tr><th>{st.name}</th><td>{st.does} <span class="muted">Best for: {st.who}.</span></td></tr>
            {/each}
          </tbody>
        </table>
        <p class="muted">Resistances (fire, frost, lightning, poison, shadow) cut damage of that type. Max HP, armor and dodge keep you alive; XP and gold bonuses speed up your growth. The guide's Hero &amp; build tab has the full numbers.</p>
      {/if}
    </div>
    {#if !races.loaded}
      <p class="muted">Loading…</p>
    {:else}
      <div class="grid">
        {#each races.list as r (r.id)}
          <button class="race" class:on={pick === r.id} onclick={() => (pick = r.id)} aria-pressed={pick === r.id}>
            <strong>{trData(r.name)}</strong>
            <span class="small">{trData(r.blurb)}</span>
            <span class="small good">＋ {trData(r.bonus)}</span>
            <span class="small bad">－ {trData(r.drawback)}</span>
          </button>
        {/each}
      </div>
      {#if chosen}
        <div class="lore small">
          <p>{trData(chosen.lore)}</p>
          {#if chosen.home}<p class="muted">Homeland: {trData(chosen.home)}</p>{/if}
        </div>
      {/if}
      <!-- v0.40.3: stays under the thumb: at the end of the list it was a screen and a half away. -->
      <button class="primary go" disabled={!chosen || game.busy} onclick={() => chosen && chooseRace(chosen.id)}>
        {#if chosen}Become {trData(chosen.name)}{:else}Pick a race{/if}
      </button>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: flex; align-items: flex-start; justify-content: center; z-index: 90; overflow-y: auto; padding: 4vh 0.75rem 0; }
  .sheet { width: min(860px, 100%); margin-bottom: 4vh; display: flex; flex-direction: column; gap: 0.75rem; }
  h2 { margin: 0; }
  .go { position: sticky; bottom: 0.75rem; z-index: 1; box-shadow: 0 0 0 0.75rem var(--panel); }
  .go:disabled { opacity: 1; background: var(--panel-2); color: var(--muted); }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 0.5rem; }
  .race { display: flex; flex-direction: column; gap: 0.3rem; text-align: left; padding: 0.6rem 0.75rem; border: 1px solid var(--line); border-radius: 8px; background: transparent; color: inherit; cursor: pointer; }
  .race.on { border-color: var(--accent, #c9a14a); box-shadow: 0 0 0 1px var(--accent, #c9a14a) inset; }
  .good { color: var(--good, #7fbf7f); }
  .bad { color: var(--bad, #d98a7a); }
  .stats { border: 1px solid var(--line); border-radius: 8px; padding: 0.4rem 0.75rem; }
  .stats table { width: 100%; border-collapse: collapse; margin: 0.3rem 0; }
  .stats th { text-align: left; vertical-align: top; padding: 0.2rem 0.6rem 0.2rem 0; white-space: nowrap; }
  .stats td { padding: 0.2rem 0; }
  .stats p { margin: 0.3rem 0; }
  .lore { border-left: 3px solid var(--line); padding-left: 0.75rem; }
  .lore p { margin: 0.2rem 0; }
</style>
