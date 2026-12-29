<!-- i18n:rich -->
<script lang="ts">
  // v0.43.2: "strikes with Strength" says nothing about how much. This says it in damage, the number a player can see in a fight.
  import { CLASS_HALF, pointDamage } from '../lib/classdmg';
  import { ATTR } from '../lib/classinfo';
  import { CLASSES, type ClassId } from '../lib/types';

  let { cls, note = false }: { cls: ClassId; /** also say what the number leaves out */ note?: boolean } = $props();
  const main = $derived(ATTR[CLASSES[cls].primary]);
  const half = $derived(CLASS_HALF[cls]);
  const one = $derived(pointDamage(cls).toLocaleString(undefined, { maximumFractionDigits: 1 }));
  const ten = $derived(Math.round(10 * pointDamage(cls)).toLocaleString());
</script>

<span class="cd">
  <span>
    {#if cls === 'priest'}
      Each point of {main} adds <strong>{one}</strong> damage to a spell ({ten} for 10 points).
    {:else}
      Each point of {main} adds <strong>{one}</strong> damage to a hit ({ten} for 10 points).
    {/if}
  </span>
  {#if cls === 'priest'}
    <span>The mace you start with strikes with {ATTR.str} instead.</span>
  {:else if half}
    <span>A point of {ATTR[half]} adds half as much.</span>
  {/if}
  {#if note}
    <span class="small muted">Before the monster's armor and your bonuses. Above 20 + 4 per level a point counts half. Classes also differ in skills and speed.</span>
  {/if}
</span>

<style>
  .cd { display: grid; gap: 0.2rem; }
</style>
