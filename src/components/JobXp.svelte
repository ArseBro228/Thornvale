<script lang="ts">
  // v0.43.1: a trade's XP comes when the job ends; until then the bench says how much is on its way.
  import { __t } from '../lib/i18n/index.svelte';
  import { PROF_LABEL, type Character } from '../lib/types';
  let { job }: { job: NonNullable<Character['craft_job']> } = $props();
  const vars = $derived([(job.xp_due ?? 0).toLocaleString(), PROF_LABEL[job.prof ?? ''] ?? job.prof ?? '']);
</script>

{#if job.xp_due && job.prof}
  <span class="small xp">{job.xp_sure ? __t('When the job ends: +{0} XP in {1}', vars) : __t('When the job ends: about +{0} XP in {1}', vars)}</span>
{/if}

<style>
  .xp { display: block; color: var(--good); }
</style>
