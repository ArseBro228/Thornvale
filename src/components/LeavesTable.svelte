<script lang="ts">
  // v0.37.4: what each kind of monster leaves, read from the table the server rolls with (kin_spoils).
  import SlotIcon from './SlotIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { game } from '../lib/game.svelte';
  import { KIN_MANY } from '../lib/spoils';
  import { __t } from '../lib/i18n/index.svelte';
  import { PROF_LABEL, RESOURCE_KIND, type KinSpoil } from '../lib/types';
  const KINS: KinSpoil['kin'][] = ['beast', 'folk', 'undead', 'spirit', 'horror', 'stone', 'plant', 'magic'];
  const WHO: Partial<Record<KinSpoil['kin'], string>> = $derived({
    beast: __t('wolves, boars, spiders, dragons'), folk: __t('bandits, soldiers, witches, giants'), undead: __t('skeletons, zombies, wights'), spirit: __t('ghosts, wisps, imps'),
    horror: __t('what lives in the deep'), stone: __t('golems, living flame, ice and storm'), plant: __t('treants, fungi, slimes'),
  });
  const often = (s: KinSpoil) => (Number(s.base) >= 1 ? __t('always') : `${Math.round(Number(s.base) * 100)}%`);
</script>

<div class="scroll">
  <table>
    <thead><tr><th>What it is</th><th>What it leaves, and the skill that helps</th></tr></thead>
    <tbody>
      {#each KINS as k (k)}{@const rows = game.kinSpoils.filter((s) => s.kin === k)}
        {#if rows.length}
          <tr><th>{KIN_MANY[k]}{#if WHO[k]}<span class="small muted">{WHO[k]}</span>{/if}</th>
            <td>{#each rows as s (s.ord)}<span class="l"><i style:color={RESOURCE_TINT[s.res_kind]}><SlotIcon kind={RESOURCE_GLYPH[s.res_kind]} size={16} /></i>{RESOURCE_KIND[s.res_kind]} <b>{often(s)}</b>{#if s.prof}<span class="small muted">{PROF_LABEL[s.prof]}</span>{/if}</span>{/each}</td></tr>
        {/if}
      {/each}
    </tbody>
  </table>
</div>

<style>
  .scroll { overflow-x: auto; margin: 0.5rem 0 0.8rem; }
  table { border-collapse: collapse; width: 100%; }
  th, td { text-align: left; vertical-align: top; padding: 0.35rem 0.6rem 0.35rem 0; }
  thead th { font-size: 0.8em; color: var(--muted); font-weight: 600; }
  tbody tr { border-top: 1px solid var(--line); }
  tbody th { font-weight: 600; width: 50%; }
  tbody th span { display: block; font-weight: 400; }
  .l { display: flex; align-items: center; flex-wrap: wrap; gap: 0 0.35rem; }
  i { display: grid; }
</style>
