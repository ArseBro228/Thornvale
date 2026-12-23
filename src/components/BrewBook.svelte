<script lang="ts">
  // v0.38.7: every form of a brew and every extra herb to look at, for the guide.
  import { brewLook, HERB_COLOR } from '../lib/brewart';
  import { FAMILIES, FAMILY_NAME, FORMS, formLines, formName, herbName, HERBS, herbText, type BrewFamily } from '../lib/brews';
  import { VIRTUE, VIRTUE_DOES } from '../lib/cooking.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { elWord } from '../lib/types';
  import ForgeArt from './ForgeArt.svelte';
  import Metal from './Metal.svelte';
  /** One plain brew of each family stands for all of them. */
  const PLAIN: Record<BrewFamily, string> = { salve: 'elder_salve', draught: 'healing_draught', vial: 'dewdrop_vial', oil: 'whetstone_oil', flask: 'frost_flask' };
  let family = $state<BrewFamily>('draught');
</script>

<div class="book">
  <label class="small">What <select bind:value={family}>{#each FAMILIES as f (f)}<option value={f}>{FAMILY_NAME(f)}</option>{/each}</select></label>
  <div class="all">
    <figure><ForgeArt {...brewLook(PLAIN[family])!} size={96} anvil={false} /><figcaption><strong>The plain brew</strong><span class="small muted">nothing more, nothing less</span></figcaption></figure>
    {#each FORMS.filter((f) => f.family === family) as f (f.id)}{@const x = formLines(f)}
      <figure><ForgeArt {...brewLook(`${PLAIN[family]}~${f.id}`)!} size={96} anvil={false} />
        <figcaption><strong>{formName(f)}</strong>{#each x.plus as p (p)}<span class="small good">{p}</span>{/each}{#each x.minus as m (m)}<span class="small bad">{m}</span>{/each}<span class="small muted">{__t('Alchemy {0}', [f.need])}</span></figcaption></figure>
    {/each}
  </div>
  <div class="scroll">
    <table class="grid wrapc">
      <thead><tr><th>Extra herb</th><th>Tier</th><th>In a brew</th><th>In a flask</th><th>In a meal</th><th>In a drink</th></tr></thead>
      <tbody>
        {#each HERBS as h (h.id)}
          <tr><th><i style:background={HERB_COLOR[h.id]}></i>{herbName(h)}</th><td><Metal t={h.tier} /></td><td>{herbText(h)}</td><td>{h.blast ? __t('{0} damage', [elWord(h.blast)]) : ''}</td><td>{VIRTUE[h.virtue]}: {VIRTUE_DOES[h.virtue]?.meal}</td><td>{VIRTUE_DOES[h.virtue]?.drink}</td></tr>
        {/each}
      </tbody>
    </table>
  </div>
</div>

<style>
  .book { display: grid; gap: 0.6rem; margin: 0.6rem 0; grid-template-columns: minmax(0, 1fr); }
  .all { display: grid; grid-template-columns: repeat(auto-fill, minmax(9.4rem, 1fr)); gap: 0.5rem; }
  figure { margin: 0; padding: 0.5rem 0.35rem; display: grid; justify-items: center; align-content: start; text-align: center; border: 1px solid var(--line); border-radius: 10px; background: linear-gradient(180deg, #14100e, #0f0c0a); }
  figcaption { display: grid; line-height: 1.3; }
  .good { color: var(--good); } .bad { color: var(--bad); }
  i { display: inline-block; width: 0.65em; height: 0.65em; border-radius: 50%; margin-right: 0.4em; }
</style>
