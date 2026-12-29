<script lang="ts">
  // v0.43.9: the classes side by side in the guide, without sliding sideways. It opens the same window as the story card's
  // "Compare the classes" (ClassChooser), on the class that was tapped. Without a hero there is no window: the name leads to
  // the class's own page further down.
  import { game } from '../lib/game.svelte';
  import { story } from '../lib/city.svelte';
  import { knownClasses } from '../lib/secrets.svelte';
  import { ATTR, CLASS_INFO, CLASS_ORDER, CLASS_START } from '../lib/classinfo';
  import { CLASS_HALF, pointDamage } from '../lib/classdmg';
  import { CLASSES, type ClassId } from '../lib/types';
  import { __t } from '../lib/i18n/index.svelte';

  let { onread }: { onread: (cls: ClassId) => void } = $props();

  type Key = 'hit' | 'hp' | 'mana';
  /** Null: the usual order. */
  let by = $state<Key | null>(null);
  const worth: Record<Key, (cls: ClassId) => number> = {
    hit: pointDamage,
    hp: (cls) => CLASS_INFO[cls].tough[0] + 20 * CLASS_INFO[cls].tough[1],
    mana: (cls) => CLASS_INFO[cls].mana,
  };
  const rows = $derived.by(() => {
    const list = [...knownClasses()];
    const k = by;
    return k ? list.sort((a, b) => worth[k](b) - worth[k](a)) : list;
  });
  const sorts = (k: Key) => (by = by === k ? null : k);
  const opens = (cls: ClassId) => !!game.me && CLASS_ORDER.includes(cls);
  const look = (cls: ClassId) => { if (opens(cls)) story.classes = cls; else onread(cls); };
</script>

{#snippet head(k: Key, label: string)}
  <th class="n" aria-sort={by === k ? 'descending' : undefined}><button class="sort" class:on={by === k} onclick={() => sorts(k)}>{label}<span aria-hidden="true">{by === k ? '\u00a0▾' : '\u00a0↕'}</span></button></th>
{/snippet}

{#if game.me}
  <p class="open"><button class="primary" onclick={() => (story.classes = true)}>🎭 Compare the classes</button></p>
  <p class="small">Tap a class to see it with your own hero in its gear. Tap a column to sort by it.</p>
{:else}
  <p class="small">Tap a class to read about it. Tap a column to sort by it.</p>
{/if}
<table>
  <thead>
    <tr>
      <th>Class</th>
      {@render head('hit', __t('+10 to main stat'))}
      {@render head('hp', __t('HP'))}
      {@render head('mana', __t('Mana'))}
      <th class="wide">Weapons and armor</th>
      <th class="wide">Starts with</th>
    </tr>
  </thead>
  <tbody>
    {#each rows as cls (cls)}
      {@const k = CLASSES[cls]}
      {@const half = CLASS_HALF[cls]}
      <tr class:mine={game.me?.character.class === cls}>
        <th scope="row"><button class="name" onclick={() => look(cls)}><span class="ic" aria-hidden="true">{CLASS_INFO[cls].icon}</span> {k.name}</button></th>
        <td class="n">
          <strong>+{Math.round(10 * pointDamage(cls)).toLocaleString()}</strong>
          <span class="muted">{cls === 'priest' ? __t('spell dmg') : __t('dmg')}</span>
          <span class="stat">{ATTR[k.primary]}{#if half}, ½ {ATTR[half]}{/if}</span>
        </td>
        <td class="n">{CLASS_INFO[cls].hp}</td>
        <td class="n">{CLASS_INFO[cls].mana ? `+${CLASS_INFO[cls].mana}` : '-'}</td>
        <td class="wide">{CLASS_INFO[cls].gear}</td>
        <td class="wide">{game.itemBrief[CLASS_START[cls]]?.name ?? ''}</td>
      </tr>
    {/each}
  </tbody>
</table>
<p class="small muted">The first number is what 10 more points of the class's main stat add: before the monster's armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed. ½ marks a second stat that adds half as much.</p>
<p class="small muted">Extra HP and mana come on top of everyone's 40 + 8 per level + 10 per Vitality HP and 30 + 2 per level + 4 per Spirit mana.</p>

<style>
  .open { margin: 0 0 0.3rem; }
  table { width: 100%; border-collapse: collapse; font-size: 0.88rem; }
  th, td { padding: 0.35rem 0.4rem; text-align: left; vertical-align: middle; border-bottom: 1px solid var(--line); }
  thead th { color: var(--muted); font-weight: 400; font-size: max(0.8rem, var(--fs-min)); vertical-align: bottom; }
  .n { text-align: right; }
  tbody tr:nth-child(even) { background: color-mix(in srgb, var(--text) 3%, transparent); }
  tr.mine { background: var(--chosen); }
  .sort { min-height: 0; padding: 0.2rem 0; border: 0; background: none; font: inherit; color: inherit; text-align: right; }
  .sort.on { color: var(--accent); }
  .name { min-height: var(--h-4); padding: 0.2rem 0; border: 0; background: none; font: inherit; font-weight: 600; color: var(--accent); text-align: left; white-space: nowrap; }
  .name:hover { text-decoration: underline; }
  td strong { font-size: 1.05rem; font-variant-numeric: tabular-nums; }
  .stat { display: block; color: var(--muted); font-size: max(0.78rem, var(--fs-min)); }
  @media (max-width: 760px) {
    table { font-size: 0.82rem; }
    th, td { padding: 0.3rem 0.2rem; }
    .wide { display: none; }
    thead th { font-size: max(0.74rem, var(--fs-min)); }
    td strong { font-size: 0.98rem; }
    .ic { display: none; }
  }
</style>
