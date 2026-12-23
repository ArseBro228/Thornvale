<script lang="ts">
  // v0.38.0: every shape of the workshops to look at, for the guide.
  import { pictureOf } from '../lib/forgeart';
  import { __t } from '../lib/i18n/index.svelte';
  import { PLAIN, shapeLines, shapeName } from '../lib/shapes';
  import { SHAPES } from '../lib/shapesdata';
  import { matColor } from '../lib/temper';
  import ForgeArt from './ForgeArt.svelte';
  const FAMILIES = Object.keys(PLAIN);
  let family = $state('slash1');
  const piece = $derived({ id: '', slot: family === 'shield' || family === 'spiked' ? 'shield' : 'weapon', wtype: family, spikes: family === 'spiked' ? 1 : 0 } as const);
  const MAT: Record<string, 'ingot' | 'plank' | 'leather'> = { metal: 'ingot', wood: 'plank', hide: 'leather' };
  const list = $derived(SHAPES.filter((s) => s.family === family));
</script>

<div class="book">
  <label class="small">What <select bind:value={family}>{#each FAMILIES as f (f)}<option value={f}>{PLAIN[f]}</option>{/each}</select></label>
  <div class="all">
    <figure><ForgeArt picture={pictureOf(piece)} body={matColor(MAT[list[0].mat], 3)} temper={matColor('ingot', 1)} wood={matColor('plank', 1)} size={96} anvil={false} /><figcaption><strong>{PLAIN[family]}</strong><span class="small muted">The plain shape</span></figcaption></figure>
    {#each list as s (s.id)}{@const x = shapeLines(s, piece)}
      <figure><ForgeArt picture={pictureOf({ ...piece, id: `~${s.id}` })} body={matColor(MAT[s.mat], 3)} temper={matColor('ingot', 1)} wood={matColor('plank', 1)} size={96} anvil={false} />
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
