<script lang="ts">
  // v0.19.6: every hero picks a race once. New heroes see this right after naming their hero,
  // heroes from before the races see it on their next login.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { races, loadRaces, chooseRace } from '../lib/races.svelte';
  import { heroArt } from '../lib/art';
  import { ATTR, CLASS_INFO } from '../lib/classinfo';
  import { CLASSES, type ClassId } from '../lib/types';
  import { __t, trData, trObj } from '../lib/i18n/index.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import Chooser from './Chooser.svelte';
  import Fold from './Fold.svelte';

  let pick = $state<string | null>(null);
  const chosen = $derived(races.list.find((r) => r.id === pick) ?? null);
  const veteran = $derived((game.me?.character.level ?? 1) > 1);

  onMount(() => void loadRaces());

  /** The classes that strike with what a race brings (its points, armor, dodge), the best first; the portrait of the row is the first one with this look. */
  const FITS: Record<string, { cls: ClassId[]; look: 'm' | 'f' }> = {
    human: { cls: ['warden', 'ranger', 'arcanist', 'priest'], look: 'f' },
    sylvan: { cls: ['ranger', 'monk', 'bard'], look: 'f' },
    stonekin: { cls: ['warden', 'oathsworn', 'marshal'], look: 'm' },
    hrim: { cls: ['warden', 'marshal'], look: 'm' },
    pell: { cls: ['ranger', 'monk', 'mimic'], look: 'm' },
    thornblood: { cls: ['necromancer', 'arcanist', 'hourkeeper'], look: 'f' },
  };
  const LINE: Record<string, string> = trObj({
    human: 'Any class. Levels up a little faster.',
    sylvan: 'Archers, monks and bards.',
    stonekin: 'Heavy fighters who take the blows.',
    hrim: 'Heavy fighters who strike hard.',
    pell: 'Quick fighters who dodge the blows.',
    thornblood: 'Mages and necromancers.',
  });
  const rows = $derived(races.list.map((r) => ({
    id: r.id, name: trData(r.name), line: LINE[r.id] ?? trData(r.blurb), art: heroArt(r.id, FITS[r.id]?.cls[0], FITS[r.id]?.look), sign: '👤',
  })));

  // v0.22.8: a short stats guide right where the race bonuses are read (Arsen's ask).
  const STATS = [
    { name: 'Strength', does: 'Attack with swords, axes, maces, hammers, polearms and banner spears. Some armor, armor piercing and shield block.', who: 'Warden, Marshal' },
    { name: 'Dexterity', does: 'Attack with bows, crossbows, guns, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.', who: 'Ranger, Monk, Bard, Artificer' },
    { name: 'Agility', does: 'Dodge, attack speed and double strikes. A chain blade and a trident also strike with it.', who: 'Mimic, Ranger, Monk' },
    { name: 'Intellect', does: 'Spell attack: magic skills, staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper is faster with it.', who: 'Arcanist, Priest, Necromancer, Druid, Hourkeeper' },
    { name: 'Spirit', does: 'Max mana, mana back each turn in a fight, and stronger heals and shields. Attack with a twinblade or a deck of cards.', who: 'Priest, Bard, Twinsoul, Augur, casters' },
    { name: 'Vitality', does: '+10 max HP a point, some armor, a little healing each turn and poison resistance. Attack with a grave spade.', who: __t('everyone') },
    { name: 'Resolve', does: 'Resistance to fire, frost, lightning, shadow and arcane, and shaking off bleeds, burns, seals and dazes. Attack with a vowblade.', who: 'Oathsworn; everyone else a little, more against bosses' },
  ];
</script>

{#snippet stats()}
  <Fold id="race-stats" title="What do the stats mean?" plain>
    <div class="stats small">
      <p class="muted">Every level gives you 5 attribute points to spend on the Hero tab. A race adds a few points and a perk on top, so pick the one whose bonus helps the way you want to fight. Any race can take any class.</p>
      <dl>
        {#each STATS as st}<dt>{st.name}</dt><dd>{st.does} <span class="muted">Best for: {st.who}.</span></dd>{/each}
      </dl>
      <p class="muted">Resistances (fire, frost, lightning, poison, shadow) cut damage of that type. Max HP, armor and dodge keep you alive; XP and gold bonuses speed up your growth. The guide's Hero &amp; build tab has the full numbers.</p>
    </div>
  </Fold>
{/snippet}

<Chooser kind="race" title="Choose your race" sub="Who are you? Any race can take any class." {rows} bind:pick busy={game.busy}
  yes={chosen ? __t('Become {0}', [trData(chosen.name)]) : __t('Choose a race')} note={__t('You choose once: your race cannot be changed later.')} onyes={() => chosen && chooseRace(chosen.id)}>
  {#snippet intro()}
    <ArtSlot slot="race-picker" />
    {#if veteran}<p>The world of Thornvale is growing: its peoples now differ. Choose the race of {game.me?.character.name}.</p>{/if}
    <p>Each race has a few strengths and a few weaknesses. Click one to see what it gives, what it costs and which classes it fits best.</p>
    {#if !races.loaded}<p class="muted">Loading…</p>{/if}
    {@render stats()}
  {/snippet}
  {#snippet detail()}
    {#if chosen}
      {@const fit = FITS[chosen.id]}
      <div class="top">
        <img src={heroArt(chosen.id, fit?.cls[0], fit?.look)} alt="" width="256" height="256" decoding="async" />
        <div class="say">
          <h3>{trData(chosen.name)}</h3>
          <p>{trData(chosen.blurb)}</p>
        </div>
        <dl class="pm">
          <dt>Gives</dt><dd class="gives">{trData(chosen.bonus)}</dd>
          <dt>Costs</dt><dd class="costs">{trData(chosen.drawback)}</dd>
        </dl>
      </div>
      {#if fit}
        <div class="fits">
          <p class="muted small">{chosen.id === 'human' ? 'Fits every class, for example:' : 'Fits these classes best:'}</p>
          <ul>
            {#each fit.cls as cls, i (cls)}
              {@const art = heroArt(chosen.id, cls, i % 2 ? (fit.look === 'm' ? 'f' : 'm') : fit.look)}
              <li>{#if art}<img src={art} alt="" width="56" height="56" loading="lazy" decoding="async" />{:else}<span class="ph" aria-hidden="true">{CLASS_INFO[cls].icon}</span>{/if}
                <span><strong>{CLASSES[cls].name}</strong><span class="small muted">{ATTR[CLASSES[cls].primary]}</span></span></li>
            {/each}
          </ul>
        </div>
      {/if}
      <p class="lore">{trData(chosen.lore)}</p>
      {#if chosen.home}<p class="small muted">Homeland: {trData(chosen.home)}</p>{/if}
      {@render stats()}
    {/if}
  {/snippet}
</Chooser>

<style>
  .fits { display: grid; gap: 0.4rem; }
  .fits p { margin: 0; }
  .fits ul { display: flex; flex-wrap: wrap; gap: 0.5rem; margin: 0; padding: 0; list-style: none; }
  .fits li { display: flex; align-items: center; gap: 0.6rem; min-width: 10.5rem; padding: 0.35rem 0.9rem 0.35rem 0.35rem; border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); }
  .fits img, .ph { flex: none; width: 56px; height: 56px; border-radius: 6px; object-fit: cover; }
  .ph { display: grid; place-items: center; font-size: 1.6rem; background: var(--panel); }
  .fits li > span:last-child { display: grid; line-height: 1.3; }
  .stats { display: grid; gap: 0.6rem; }
  .stats p { margin: 0; }
  .stats dl { display: grid; grid-template-columns: max-content minmax(0, 1fr); gap: 0.35rem 0.9rem; margin: 0; }
  .stats dt { font-weight: 600; }
  .stats dd { margin: 0; }
  @media (max-width: 860px) {
    .fits li { min-width: 0; flex: 1 1 8.5rem; padding-right: 0.5rem; }
    .fits img, .ph { width: 48px; height: 48px; }
    .stats dl { grid-template-columns: minmax(0, 1fr); gap: 0; }
    .stats dd { margin-bottom: 0.5rem; }
  }
</style>
