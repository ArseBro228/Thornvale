<script lang="ts">
  // v0.35.2: a cracked seal on a button: pressing it breaks the oath you are under.
  import { __t } from '../lib/i18n/index.svelte';
</script>

<svg class="crack" viewBox="0 0 24 24" width="17" height="17" role="img" aria-label={__t('Breaks your oath')}><title>{__t('Breaks your oath')}</title><path d="M12 1.500c2.200-.4 3.200 1.500 5 2 2 .6 3.900 1.200 4.300 3.400.3 1.700 1.400 3 1.200 5-.2 1.800-1.500 2.800-2 4.500-.6 2-2 3.300-4 3.900-1.600.5-2.700 2-4.600 1.800-1.900-.1-3-1.500-4.700-2.200-1.900-.8-3.400-2-3.800-4-.3-1.700-1.600-2.900-1.400-4.700.2-1.900 1.800-2.900 2.500-4.600.8-1.900 2.200-3 4.200-3.300 1.300-.2 2-1.500 3.300-1.800z" /><path d="M13.500 1.500L10 7.500l4 3-3.500 4.500 2.500 2.500-1.500 5" class="line" /></svg>

<style>
  .crack { flex: none; margin-left: 0.35rem; vertical-align: -3px; fill: #b8372f; }
  .line { fill: none; stroke: var(--panel-2, #1d1a14); stroke-width: 2.200; stroke-linejoin: bevel; }
</style>
