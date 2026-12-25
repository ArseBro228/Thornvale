<script lang="ts">
  // v0.41.1: the window of the private line to the administration (menu entry Support). Without onclose it is the line alone, for the page of a banned hero.
  import Window from './Window.svelte';
  import Info from './Info.svelte';
  import SupportChat from './SupportChat.svelte';
  let { onclose }: { onclose?: () => void } = $props();
</script>

{#if onclose}
  <Window title="Support" {onclose} width={620} book>
    {#snippet info()}<Info>Your private line to the administration. Say what happened, where, and what you expected. Nobody here will ever ask for your password.</Info>{/snippet}
    <SupportChat />
  </Window>
{:else}
  <SupportChat />
{/if}
