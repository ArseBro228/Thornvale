<script lang="ts">
  // v0.42.0: words that only tell a story: two lines of them, and "more" for the rest. "more" is a real button (it takes the
  // keyboard and says whether it is open) and stands only where something is cut; a click on the words does the same.
  // Never for a rule, a goal or a price: those are read whole.
  import type { Snippet } from 'svelte';
  import { __t } from '../lib/i18n/index.svelte';
  let { small = false, children }: { small?: boolean; children: Snippet } = $props();
  let el = $state<HTMLElement>();
  let open = $state(false), cut = $state(false), wide = $state(0);
  $effect(() => {
    if (!el || open) return;
    const node = el;
    const look = () => (cut = node.scrollHeight > node.clientHeight + 2);
    const ro = new ResizeObserver(look), mo = new MutationObserver(look);
    ro.observe(node);
    mo.observe(node, { childList: true, subtree: true, characterData: true });
    look();
    return () => { ro.disconnect(); mo.disconnect(); };
  });
  function flip() { if ((cut || open) && !getSelection()?.toString()) open = !open; }
</script>

<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
<p class="tale" class:small class:open class:cut style:--more="{wide}px" onclick={flip}><span class="tx" bind:this={el}>{@render children()}</span>{#if cut || open}<button type="button" class="link inline" bind:offsetWidth={wide} aria-expanded={open} onclick={(e) => { e.stopPropagation(); open = !open; }}>{open ? __t('less') : __t('more')}</button>{/if}</p>

<style>
  .tale { --l: 1.45; position: relative; line-height: var(--l); color: var(--muted); font-style: italic; }
  .tx { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; overflow: hidden; }
  .cut, .open { cursor: pointer; }
  /* The end of the second line makes room for the button, whatever colour lies under it. */
  .cut:not(.open) .tx { -webkit-mask: linear-gradient(#000 0 0) top / 100% calc(100% - var(--l) * 1em) no-repeat, linear-gradient(to left, transparent var(--more), #000 calc(var(--more) + 1.2em)) bottom / 100% calc(var(--l) * 1em) no-repeat;
    mask: linear-gradient(#000 0 0) top / 100% calc(100% - var(--l) * 1em) no-repeat, linear-gradient(to left, transparent var(--more), #000 calc(var(--more) + 1.2em)) bottom / 100% calc(var(--l) * 1em) no-repeat; }
  .open .tx { display: inline; }
  button { font-style: normal; line-height: inherit; outline-offset: 2px; }
  .cut:not(.open) button { position: absolute; right: 0; bottom: 0; }
  .open button { margin-left: 0.4em; }
  @media (max-width: 860px) { .tale { --l: 1.4; } }
</style>
