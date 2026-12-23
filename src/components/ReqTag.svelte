<script lang="ts">
  // v0.22.20: what keeps you from wearing an item, as lock badges (level first, then attributes and
  // proficiencies) instead of a line of small print. Shows nothing for gear you can wear.
  import { game } from '../lib/game.svelte';
  import { missingReqs, wearLevel, type ItemTemplate } from '../lib/types';
  import NavIcon from './NavIcon.svelte';
  let { item, short = false }: { item: ItemTemplate; short?: boolean } = $props();
  const me = $derived(game.me);
  const need = $derived(wearLevel(item.min_level)); // v0.36.8: item level 75 and more asks for 70
  const low = $derived(!!me && need > me.character.level);
  const miss = $derived(me ? missingReqs(item, me.stats, me.profs) : []);
  // In a tight row one badge is enough: the level, or the first thing you lack.
  const list = $derived(short ? (low ? [] : miss.slice(0, 1)) : miss);
</script>

{#if low || miss.length}
  <span class="req" class:short>
    {#if low}<span class="rq" title="You can wear this from level {need}"><NavIcon name="lock" size={13} />{short ? `lv ${need}` : `Level ${need}`}</span>{/if}
    {#each list as m (m)}<span class="rq" title="You need {m} to wear this"><NavIcon name="lock" size={13} />{m}</span>{/each}
  </span>
{/if}

<style>
  .req { display: inline-flex; flex-wrap: wrap; gap: 0.25rem; vertical-align: middle; }
  .rq { display: inline-flex; align-items: center; gap: 0.25rem; padding: 0.05rem 0.5rem 0.05rem 0.4rem; border-radius: 999px; white-space: nowrap;
    font-family: var(--font-body); font-size: max(0.78rem, var(--fs-min)); font-weight: 700; line-height: 1.35; letter-spacing: 0.01em;
    color: #ffd9cf; background: color-mix(in srgb, var(--bad) 30%, #1a1410); border: 1px solid var(--bad); }
  .short .rq { padding: 0 0.4rem 0 0.3rem; }
</style>
