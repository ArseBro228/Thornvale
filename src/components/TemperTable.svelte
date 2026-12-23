<script lang="ts">
  // v0.36.4: all natures in the guide, read from the same table the workshops use. The numbers are those of the biggest piece of the last tier.
  import { matColor, matName, natureName, TEMPERS, type TemperFamily } from '../lib/temper';
  import { describeBonus } from '../lib/types';
  const FAM: { id: TemperFamily; title: string; weapon: string | null; armor: string | null }[] = [
    { id: 'ingot', title: 'Metals', weapon: 'Weapon', armor: 'Armor and shield' }, { id: 'plank', title: 'Woods', weapon: 'Weapon', armor: null }, { id: 'leather', title: 'Leathers', weapon: 'Grimoire', armor: 'Armor' },
    { id: 'cloth', title: 'Cloths', weapon: null, armor: 'Robes' },
  ];
  const text = (l?: [Parameters<typeof describeBonus>[0], number, number]) => (l ? describeBonus(l[0], l[2]).replace(/\s*\([^()]*\)$/, '') : '');
</script>

<p class="small muted">What a two-handed weapon, a chest or a shield of the last tier gets. A Copper piece gets about 40% of it.</p>
{#each FAM as f (f.id)}
  <div class="scroll">
    <table>
      <thead><tr><th>{f.title}</th><th>Nature</th>{#if f.weapon}<th>{f.weapon}</th>{/if}{#if f.armor}<th>{f.armor}</th>{/if}</tr></thead>
      <tbody>
        {#each TEMPERS.filter((t) => t.family === f.id) as t (t.id)}
          <tr><th><i style:background={matColor(t.family, t.tier)}></i>{matName(t.family, t.tier)}</th><td>{natureName(t.word)}</td>{#if f.weapon}<td>{text(t.w)}</td>{/if}{#if f.armor}<td>{text(t.a)}{#if t.s}; <span class="muted">on a shield:</span> {text(t.s)}{/if}</td>{/if}</tr>
        {/each}
      </tbody>
    </table>
  </div>
{/each}

<style>
  .scroll { overflow-x: auto; margin-bottom: 0.8rem; }
  i { display: inline-block; width: 0.75em; height: 0.75em; margin-right: 0.45em; border-radius: 2px; transform: rotate(45deg); }
  tbody th { white-space: nowrap; font-weight: 600; text-align: left; }
</style>
