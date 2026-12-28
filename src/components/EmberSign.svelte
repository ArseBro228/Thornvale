<script lang="ts">
  // The ember of the day, small, on the "Next step" card: how far it is. A tap opens the Quests tab, where the deeds are. `flat`: inside another button.
  import Flame from './Flame.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { emberView } from '../lib/embers';
  import { __t } from '../lib/i18n/index.svelte';
  let { flat = false }: { flat?: boolean } = $props();
  const v = $derived(game.me?.embers ? emberView(game.me.embers, serverNow()) : null);
  const says = $derived(v ? (v.lit ? __t("The Day's Ember is lit") : __t("The Day's Ember: {0} of {1} deeds", [v.n, v.need])) : '');
</script>

{#snippet sign()}{#if v}<Flame lit={v.lit} size={15} />{#if !v.lit}<span>{v.n}/{v.need}</span>{/if}{/if}{/snippet}
{#if v && flat}<span class="es" title={says}>{@render sign()}</span>
{:else if v}<button class="link es" title={says} aria-label={says} onclick={() => (game.wantTab = 'quests')}>{@render sign()}</button>{/if}

<style>
  .es { flex: none; display: inline-flex; align-items: center; gap: var(--s-1); color: var(--muted); font-size: var(--fs-2); font-variant-numeric: tabular-nums; }
  button.es { float: right; min-height: 0; margin: calc(-1 * var(--s-2)) calc(-1 * var(--s-1)) calc(-1 * var(--s-2)) var(--s-1); padding: var(--s-2) var(--s-1); }   /* the words of the card flow around it; for a finger it is bigger than it looks */
  button.es:hover { color: var(--accent); }
</style>
