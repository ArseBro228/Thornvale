<script lang="ts">
  /** v0.35.3: the sun of the Day or the moon of the Night, small beside a skill, large on the card of a Twinsoul. */
  import { __t } from '../lib/i18n/index.svelte';
  let { soul, size = 16, dim = false }: { soul: 'd' | 'n'; size?: number; dim?: boolean } = $props();
</script>

<svg viewBox="0 0 48 48" width={size} height={size} class:dim class={soul} role="img" aria-label={soul === 'd' ? __t('the Day') : __t('the Night')}>
  {#if soul === 'd'}
    {#each { length: 8 } as _, i}<path d="M24 1.500l3.600 9.500h-7.200z" transform="rotate({i * 45} 24 24)" class="ray" />{/each}
    {#each { length: 8 } as _, i}<path d="M24 5.500l2.200 6h-4.400z" transform="rotate({i * 45 + 22.5} 24 24)" class="ray thin" />{/each}
    <circle cx="24" cy="24" r="11.500" class="disc" />
    <circle cx="24" cy="24" r="8.200" class="ring" />
  {:else}
    <path d="M30.500 5.500A19.500 19.500 0 1 0 42.500 30 15.500 15.500 0 0 1 30.500 5.500z" class="disc" />
    <path d="M36 9l1.300 3.200 3.200 1.300-3.200 1.300L36 18l-1.300-3.200-3.200-1.300 3.200-1.300zM42 20l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z" class="ray" />
  {/if}
</svg>

<style>
  svg { flex: none; vertical-align: -0.2em; overflow: visible; }
  .d { --s: #f2bd4d; --e: #a86a12; }
  .n { --s: #a9c3f2; --e: #4b6299; }
  .disc { fill: var(--s); stroke: var(--e); stroke-width: 1.2; }
  .ring { fill: none; stroke: color-mix(in srgb, var(--e) 55%, transparent); stroke-width: 1.4; }
  .ray { fill: var(--s); }
  .thin { opacity: 0.7; }
  .dim { opacity: 0.45; }
</style>
