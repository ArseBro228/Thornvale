<script lang="ts">
  // v0.19.8: the Social tab: friends and the block list, and mail.
  import Friends from './Friends.svelte';
  import Mail from './Mail.svelte';
  import { friends } from '../lib/friends.svelte';
  import { mail } from '../lib/mail.svelte';
</script>

<div class="panel stack">
  <div class="seg" role="tablist">
    <button role="tab" aria-selected={mail.social === 'friends'} class:on={mail.social === 'friends'} onclick={() => (mail.social = 'friends')}>
      👥 Friends{#if friends.incoming.length}<span class="dot"></span>{/if}
    </button>
    <button role="tab" aria-selected={mail.social === 'mail'} class:on={mail.social === 'mail'} onclick={() => (mail.social = 'mail')}>
      ✉ Mail{#if mail.unread}<span class="dot"></span>{/if}
    </button>
  </div>
  {#if mail.social === 'mail'}<Mail />{:else}<Friends />{/if}
</div>

<style>
  .seg { display: flex; gap: 0.4rem; }
  .seg button { position: relative; flex: 1; }
  .seg button.on { border-color: var(--accent); color: var(--accent); }
  .dot { position: absolute; top: 4px; right: 6px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
</style>
