<script lang="ts">
  // v0.42.5: a small hanger on a piece that stands in one of your saved sets. `words` writes their names beside it.
  import { inSets } from '../lib/gearsets.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  let { id, words = false }: { id: number; words?: boolean } = $props();
  const sets = $derived(inSets(id));
  const says = $derived(__t('Saved set: {0}', [sets]));
</script>

{#if sets}<span class="set" role={words ? undefined : 'img'} title={says} aria-label={words ? undefined : says}><svg viewBox="0 0 24 24" width="13" height="13" aria-hidden="true"><path d="M9.6 6.4a2.4 2.4 0 1 1 3.3 2.2c-.6.3-.9.7-.9 1.3v1.3l8.9 6c.9.6.5 1.8-.5 1.8H3.6c-1 0-1.4-1.2-.5-1.8l8.9-6" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg>{#if words}{' '}{says}{/if}</span>{/if}

<style>
  .set { color: var(--accent); }
  svg { vertical-align: -0.12em; }
</style>
