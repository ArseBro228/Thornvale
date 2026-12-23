<script lang="ts">
  // v0.35.4: a small green flag beside a button of a Tactician: pressing it is the next step of the plan. The others have none.
  import { __t } from '../lib/i18n/index.svelte';
  let { fits }: { /** true: the next step; false: the plan falls apart; null: it does not count */ fits: boolean | null } = $props();
</script>

{#if fits}<svg viewBox="0 0 24 24" width="17" height="17" role="img" aria-label={__t('The next step of your plan')}><title>{__t('The next step of your plan')}</title><path d="M6 22V2.500" class="pole" /><path d="M6 3h14l-4 5 4 5H6z" /></svg>{/if}

<style>
  svg { flex: none; margin-left: 0.35rem; vertical-align: -3px; fill: #58b368; }
  .pole { stroke: #58b368; stroke-width: 2.400; stroke-linecap: round; }
  :global(button.primary) svg { fill: #1f5b2b; }
  :global(button.primary) .pole { stroke: #1f5b2b; }
</style>
