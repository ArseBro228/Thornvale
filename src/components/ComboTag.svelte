<script lang="ts">
  // v0.34.5: what a skill does in combos: "opens ❄ Chilled" or "cashes in". Pass the skill as your fights see it (effSkill).
  import { cashes, opens, stateLook, type ComboSkill } from '../lib/combos';
  import { STATE_TEXT } from '../lib/combotext';
  let { skill, short = false }: { skill: ComboSkill; short?: boolean } = $props();
  const op = $derived(opens(skill));
  const look = $derived(op ? stateLook(op) : null);
</script>

{#if op && look}
  <span class="ct" style="--c:{look.color}" title="Leaves the foe {STATE_TEXT[op].name} for 3 turns: a skill that only hits can cash that in.">{#if short}{look.icon}{:else}opens {look.icon} {STATE_TEXT[op].name}{/if}</span>
{:else if cashes(skill)}
  <span class="ct cash" title="Cashes in whatever state is open on the foe.">{#if short}🔗{:else}🔗 cashes in{/if}</span>
{/if}

<style>
  .ct { --c: var(--accent); display: inline-block; white-space: nowrap; color: var(--c); font-size: max(0.75rem, var(--fs-min)); font-weight: 600; }
</style>
