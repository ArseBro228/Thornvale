<script lang="ts">
  // v0.34.5: what a skill does in combos: "opens ❄ Chilled" or "cashes in". Pass the skill as your fights see it (effSkill).
  // v0.35.9: a skill of the Unwritten reads one state and leaves another. `read`: it is reading now, so only what it leaves is said.
  import { cashes, opens, reads, stateLook, type ComboSkill } from '../lib/combos';
  import { STATE_TEXT } from '../lib/combotext';
  let { skill, short = false, read = false }: { skill: ComboSkill; short?: boolean; read?: boolean } = $props();
  const op = $derived(opens(skill)), rd = $derived(reads(skill));
  const look = $derived(op ? stateLook(op) : null), from = $derived(rd && rd !== '*' ? stateLook(rd) : null);
</script>

{#if rd}
  {#if short}<span class="ct" title="What it reads on the foe, and what it leaves there"><span style="color:{from?.color}">{from?.icon ?? '🔗'}</span>→<span style="color:{look?.color}">{look?.icon ?? '∅'}</span></span>
  {:else}<span class="both">
    {#if !read}<span class="ct" style="--c:{from?.color ?? 'var(--accent)'}" title="It cashes this state in, and your sentence grows.">{#if from && rd !== '*'}reads {from.icon} {STATE_TEXT[rd].name}{:else}reads 🔗 anything{/if}</span>{' '}{/if}
    {#if op && look}<span class="ct" style="--c:{look.color}" title="Leaves the foe {STATE_TEXT[op].name} for 3 turns.">leaves {look.icon} {STATE_TEXT[op].name}</span>{:else if !read}<span class="ct">leaves nothing</span>{/if}</span>
  {/if}
{:else if op && look}
  <span class="ct" style="--c:{look.color}" title="Leaves the foe {STATE_TEXT[op].name} for 3 turns: a skill that only hits can cash that in.">{#if short}{look.icon}{:else}opens {look.icon} {STATE_TEXT[op].name}{/if}</span>
{:else if cashes(skill)}
  <span class="ct cash" title="Cashes in whatever state is open on the foe.">{#if short}🔗{:else}🔗 cashes in{/if}</span>
{/if}

<style>
  .both { display: inline-block; }
  .ct { --c: var(--accent); display: inline-block; white-space: nowrap; color: var(--c); font-size: max(0.75rem, var(--fs-min)); font-weight: 600; }
</style>
