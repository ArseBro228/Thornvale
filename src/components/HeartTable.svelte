<script lang="ts">
  // v0.37.6: the six hearts in the guide, read from the same table the forge uses. The numbers are those of the biggest pieces of the first and the last tier.
  import MatMark from './MatMark.svelte';
  import { HEART_LANDS, HEART_WEATHER, HEARTS, heartName } from '../lib/hearts';
  import { DMG_INFO } from '../lib/types';
</script>

<div class="scroll">
  <table>
    <thead><tr><th>Heart</th><th>Where you find it</th><th>What doubles it</th></tr></thead>
    <tbody>
      {#each HEARTS as h (h.id)}
        <tr><th><MatMark r={{ id: h.id, tier: 1 }} /> {heartName(h)} <span class="small" style:color={DMG_INFO[h.element].color}>{DMG_INFO[h.element].icon} {DMG_INFO[h.element].name}</span></th><td>{HEART_LANDS[h.element]}</td><td>{HEART_WEATHER[h.element]}</td></tr>
      {/each}
    </tbody>
  </table>
</div>

<style>
  .scroll { overflow-x: auto; margin: 0.5rem 0 0.8rem; }
  th, td { text-align: left; vertical-align: top; }
  tbody th { font-weight: 600; }
  tbody th span.small { font-weight: 400; margin-left: 0.3em; white-space: nowrap; }
</style>
