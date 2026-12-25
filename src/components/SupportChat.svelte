<script lang="ts">
  // v0.41.1: the player's own line to the administration. In the Support window, and on the page of a banned hero.
  import TalkLines from './TalkLines.svelte';
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { earlierSupport, loadSupport, seenSupport, support, writeSupport } from '../lib/support.svelte';

  onMount(() => {
    void loadSupport();
    // Answers come with a nudge (pulse.ts). A banned hero has no heartbeat, so this page asks by itself.
    const t = setInterval(() => { if (!document.hidden) void loadSupport(); }, game.me ? 60_000 : 20_000);
    return () => clearInterval(t);
  });
  $effect(() => { if (support.new && support.messages.length) void seenSupport(); });
</script>

{#if !support.loaded}
  <p class="muted wait">Loading…</p>
{:else}
  <TalkLines lines={support.messages} more={support.more} bind:draft={support.draft} placeholder="Your message to the administration" onmore={earlierSupport} onsend={writeSupport}>
    {#snippet empty()}
      <p>Something does not work, somebody treats you badly, or you have a question? Write it here.</p>
      <p class="small">Only you and the administration can read this. The answer comes here, also when you are away.</p>
    {/snippet}
  </TalkLines>
{/if}

<style>
  .wait { margin: auto; }
</style>
