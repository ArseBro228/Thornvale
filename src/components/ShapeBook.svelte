<script lang="ts">
  // v0.38.0: every shape of the workshops to look at, for the guide. v0.38.1: armor too. v0.38.3: jewelry.
  import { pictureOf } from '../lib/forgeart';
  import { __t } from '../lib/i18n/index.svelte';
  import { PLAIN, shapeLines, shapeName } from '../lib/shapes';
  import { SHAPES } from '../lib/shapesdata';
  import { matColor, type TemperFamily } from '../lib/temper';
  import type { Slot } from '../lib/types';
  import ForgeArt from './ForgeArt.svelte';
  const ARMOR = /^(heavy|medium|light|robe)_(\w+)$/;
  const JEWELRY: Record<string, Slot> = { might: 'ring', swift: 'ring', sage: 'ring', fang: 'necklace', ward: 'necklace', focus: 'necklace', idol: 'artifact', lens: 'artifact' };
  const all = Object.keys(PLAIN);
  const GROUPS = $derived([
    { label: __t('Weapons and shields'), list: all.filter((f) => !ARMOR.test(f) && !JEWELRY[f]) }, { label: __t('Heavy armor'), list: all.filter((f) => f.startsWith('heavy_')) }, { label: __t('Medium armor'), list: all.filter((f) => f.startsWith('medium_')) },
    { label: __t('Light armor'), list: all.filter((f) => f.startsWith('light_')) }, { label: __t('Robes'), list: all.filter((f) => f.startsWith('robe_')) }, { label: __t('Rings, necklaces and artifacts'), list: all.filter((f) => JEWELRY[f]) },
  ]);
  let family = $state('slash1');
  const piece = $derived.by(() => {
    const [, type, slot] = ARMOR.exec(family) ?? [];
    if (type) return { id: `shop_${family}_1`, slot: slot as Slot, armor_type: type };
    if (JEWELRY[family]) return { id: `craft_${family}_1`, slot: JEWELRY[family] };
    return { id: '', slot: (family === 'shield' || family === 'spiked' ? 'shield' : 'weapon') as Slot, wtype: family, spikes: family === 'spiked' ? 1 : 0 };
  });
  const MAT: Record<string, TemperFamily> = { metal: 'ingot', wood: 'plank', hide: 'leather', plate: 'ingot', scale: 'leather', cloth: 'cloth', gem: 'cutgem', carved: 'plank' };
  const list = $derived(SHAPES.filter((s) => s.family === family));
  const body = $derived(matColor(MAT[list[0].mat], 3));
  /** The rest of a piece is wood, that of jewelry metal. */
  const wood = $derived(matColor(JEWELRY[family] ? 'ingot' : 'plank', 1));
  const trim = $derived(matColor(JEWELRY[family] ? 'cutgem' : 'ingot', JEWELRY[family] ? 2 : 1));
</script>

<div class="book">
  <label class="small">What <select bind:value={family}>{#each GROUPS as g (g.label)}<optgroup label={g.label}>{#each g.list as f (f)}<option value={f}>{PLAIN[f]}</option>{/each}</optgroup>{/each}</select></label>
  <div class="all">
    <figure><ForgeArt picture={pictureOf(piece)} {body} temper={trim} {wood} size={96} anvil={false} /><figcaption><strong>{PLAIN[family]}</strong><span class="small muted">The plain shape</span></figcaption></figure>
    {#each list as s (s.id)}{@const x = shapeLines(s, piece)}
      <figure><ForgeArt picture={pictureOf({ ...piece, id: `${piece.id}~${s.id}` })} {body} temper={trim} {wood} size={96} anvil={false} />
        <figcaption><strong>{shapeName(s)}</strong>{#each x.plus as p (p)}<span class="small good">{p}</span>{/each}{#each x.minus as m (m)}<span class="small bad">{m}</span>{/each}<span class="small muted">{__t('skill {0}', [s.need])}</span></figcaption></figure>
    {/each}
  </div>
</div>

<style>
  .book { display: grid; gap: 0.6rem; margin: 0.6rem 0; }
  .all { display: grid; grid-template-columns: repeat(auto-fill, minmax(9.4rem, 1fr)); gap: 0.5rem; }
  figure { margin: 0; padding: 0.5rem 0.35rem; display: grid; justify-items: center; align-content: start; text-align: center; border: 1px solid var(--line); border-radius: 10px; background: linear-gradient(180deg, #1a1512, #100d0b); }
  figcaption { display: grid; line-height: 1.3; }
  .good { color: var(--good); } .bad { color: var(--bad); }
</style>
