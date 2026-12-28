<script lang="ts">
  // v0.20.1 in the chats, v0.37.3 for guest books too: why a player's line is reported, in one tap or in own words.
  import { reportLine } from '../lib/chat.svelte';
  import { trObj } from '../lib/i18n/index.svelte';
  let { channel, id, ondone }: { /** the server's name for where the line stands */ channel: string; id: number; ondone: () => void } = $props();
  let why = $state('');
  let otherOpen = $state(false);
  /** The administration gets the English word (the key), whatever language the button is in. */
  const REASONS = trObj({ Spam: 'Spam', Insults: 'Insults', 'Scam or cheating': 'Scam or cheating', 'Hate or threats': 'Hate or threats' });
  async function report(reason: string) {
    if (!reason.trim()) return;
    const r = await reportLine(channel, id, reason.trim());
    if (r.ok) ondone();
  }
</script>

<div class="row wrap">
  <span class="small muted">🚩 Report:</span>
  {#each Object.entries(REASONS) as [id, text] (id)}<button class="chip" onclick={() => void report(id)}>{text}</button>{/each}
  <button class="chip" class:on={otherOpen} onclick={() => (otherOpen = !otherOpen)}>Other…</button>
</div>
{#if otherOpen}
  <form class="row" onsubmit={(e) => { e.preventDefault(); void report(why); }}>
    <input class="small" bind:value={why} maxlength="200" placeholder="Why do you report it?" aria-label="Other reason" style="flex:1;min-width:0" />
    <button class="small" type="submit" disabled={!why.trim()}>Report</button>
  </form>
{/if}

<style>
  .wrap { flex-wrap: wrap; gap: 0.25rem; }
</style>
