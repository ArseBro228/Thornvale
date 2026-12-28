<script lang="ts">
  // v0.19.8: the Social tab: friends and the block list, and mail.
  import Tabs from './Tabs.svelte';
  import Friends from './Friends.svelte';
  import Mail from './Mail.svelte';
  import { friends } from '../lib/friends.svelte';
  import { mail } from '../lib/mail.svelte';
  import { showLadder } from '../lib/ladders.svelte';
</script>

<div class="stack">
  <Tabs label="Social" value={mail.social} onpick={(v) => (mail.social = v as typeof mail.social)}
    tabs={[{ id: 'friends', label: 'Friends', points: friends.incoming.length || undefined }, { id: 'mail', label: 'Mail', dot: !!mail.unread }]} />
  {#if mail.social === 'mail'}<Mail />{:else}<Friends />{/if}
  <button class="link small" onclick={() => showLadder('week')}>🏆 The Hall of Names: who stands first this week</button>
</div>

