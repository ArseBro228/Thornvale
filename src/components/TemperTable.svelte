<script lang="ts">
  // v0.36.4: all natures in the guide, read from the same table the workshops use. The numbers are those of the biggest piece of the last tier.
  import { __t } from '../lib/i18n/index.svelte';
  import { matColor, matName, natureName, TEMPERS, temperText, type TemperFamily } from '../lib/temper';
  import { describeBonus, TIER_POW } from '../lib/types';
  const FAM: { id: TemperFamily; title: string; weapon: string | null; armor: string | null; tool?: string; bag?: string }[] = [
    { id: 'ingot', title: 'Metals', weapon: __t('Weapon'), armor: 'Armor and shield' }, { id: 'plank', title: 'Woods', weapon: __t('Weapon'), armor: null, tool: 'Handle of a tool' },
    { id: 'leather', title: 'Leathers', weapon: __t('Grimoire'), armor: __t('Armor'), bag: 'Belt or backpack' },
    { id: 'cloth', title: 'Cloths', weapon: null, armor: __t('Robes') }, { id: 'cutgem', title: 'Second stones', weapon: null, armor: 'Necklace or artifact' },
  ];
  /** The numbers of a nature reach from the first tier to Heartstone; the last tier lies a third further. */
  const LAST = (TIER_POW[17] - 1) / 9;
  const TOOL = { slot: 'tool', wtype: null, armor_type: null, min_level: 1, tool_tier: 18 } as const;
  const text = (l: [Parameters<typeof describeBonus>[0], number, number] | undefined, k = 1) => (l ? describeBonus(l[0], (l[1] + (l[2] - l[1]) * LAST) * k).replace(/\s*\([^()]*\)$/, '') : '');
</script>

<p class="small muted">What a two-handed weapon, a chest, a shield, a necklace, an artifact, a tool or a belt of the last tier gets. A Copper piece gets about a third of it.</p>
{#each FAM as f (f.id)}
  <div class="scroll">
    <table>
      <thead><tr><th>{f.title}</th><th>Nature</th>{#if f.weapon}<th>{f.weapon}</th>{/if}{#if f.armor}<th>{f.armor}</th>{/if}{#if f.tool}<th>{f.tool}</th>{/if}{#if f.bag}<th>{f.bag}</th>{/if}</tr></thead>
      <tbody>
        {#each TEMPERS.filter((t) => t.family === f.id) as t (t.id)}
          <tr><th><i style:background={matColor(t.family, t.tier)}></i>{matName(t.family, t.tier)}</th><td>{natureName(t.word)}</td>{#if f.weapon}<td>{text(t.w)}</td>{/if}{#if f.armor}<td>{text(t.a, f.id === 'cutgem' ? 0.6 : 1)}{#if t.s}; <span class="muted">on a shield:</span> {text(t.s)}{/if}</td>{/if}{#if f.tool}<td>{temperText(t, TOOL, {})}</td>{/if}{#if f.bag}<td>{text(t.a, 0.35)}</td>{/if}</tr>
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
