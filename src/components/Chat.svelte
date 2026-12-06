<script lang="ts">
  import { tick } from 'svelte';
  import { game, sendChat } from '../lib/game.svelte';

  let body = $state('');
  let list: HTMLUListElement | undefined = $state();
  let showOnline = $state(false);

  $effect(() => {
    void game.chat.length;
    void tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    const text = body.trim();
    if (!text) return;
    body = '';
    if (!(await sendChat(text))) body = text;
  }

  const time = (iso: string) => new Date(iso).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
</script>

<div class="chat panel">
  <div class="spread">
    <h3>World chat</h3>
    <button class="link small" onclick={() => (showOnline = !showOnline)}>{game.online.length} online</button>
  </div>
  {#if showOnline}
    <p class="small muted">{game.online.join(', ')}</p>
  {/if}
  <ul bind:this={list}>
    {#each game.chat as m (m.id)}
      <li class={m.kind}>
        <span class="muted small">{time(m.created_at)}</span>
        {#if m.kind === 'player'}<strong>{m.author}:</strong>{/if}
        {m.body}
      </li>
    {/each}
  </ul>
  <form class="row" onsubmit={submit}>
    <input bind:value={body} maxlength="280" placeholder="Say something…" style="flex:1" />
    <button type="submit">Send</button>
  </form>
</div>

<style>
  .chat { display: flex; flex-direction: column; height: 100%; min-height: 0; }
  ul { list-style: none; margin: 0 0 0.6rem; padding: 0; overflow-y: auto; flex: 1; min-height: 0; word-wrap: break-word; }
  li { padding: 0.2rem 0; }
  li.system { color: var(--accent); font-style: italic; }
</style>
