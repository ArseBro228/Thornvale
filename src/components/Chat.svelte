<script lang="ts">
  import { dateLocale } from '../lib/i18n/index.svelte';
  import { tick } from 'svelte';
  import { game, sendChat } from '../lib/game.svelte';
  import { guild, guildSay } from '../lib/guild.svelte';

  let body = $state('');
  let list: HTMLUListElement | undefined = $state();
  let showOnline = $state(false);

  const g = $derived(guild.mine?.guild ?? null);
  const view = $derived(g ? guild.chatView : 'world');
  const msgs = $derived(view === 'guild' ? guild.chat : game.chat);
  function show(v: 'world' | 'guild') {
    guild.chatView = v;
    if (v === 'guild') guild.unread = 0;
  }

  $effect(() => {
    void msgs.length;
    void tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    const text = body.trim();
    if (!text) return;
    body = '';
    if (!(await (view === 'guild' ? guildSay(text) : sendChat(text)))) body = text;
  }

  const time = (iso: string) => new Date(iso).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
</script>

<div class="chat panel">
  <div class="spread">
    {#if g}
      <div class="tabs">
        <button class:active={view === 'world'} onclick={() => show('world')}>World</button>
        <button class:active={view === 'guild'} onclick={() => show('guild')}>Guild{#if guild.unread > 0 && view !== 'guild'} <span class="unread">{guild.unread}</span>{/if}</button>
      </div>
    {:else}
      <h3>World chat</h3>
    {/if}
    <button class="link small" onclick={() => (showOnline = !showOnline)}>{game.online.length} online</button>
  </div>
  {#if showOnline}
    <p class="small muted">{game.online.join(', ')}</p>
  {/if}
  <ul bind:this={list}>
    {#each msgs as m (m.id)}
      <li class={m.kind}>
        <span class="muted small">{time(m.created_at)}</span>
        {#if m.kind === 'player'}<strong>{m.author}:</strong>{/if}
        {m.body}
      </li>
    {/each}
  </ul>
  <form class="row" onsubmit={submit}>
    <input bind:value={body} maxlength="280" placeholder={view === 'guild' ? `Say to ${g?.tag ?? 'your guild'}…` : 'Say something…'} style="flex:1" />
    <button type="submit">Send</button>
  </form>
</div>

<style>
  .chat { display: flex; flex-direction: column; height: 100%; min-height: 0; }
  ul { list-style: none; margin: 0 0 0.6rem; padding: 0; overflow-y: auto; flex: 1; min-height: 0; word-wrap: break-word; }
  li { padding: 0.2rem 0; }
  li.system { color: var(--accent); font-style: italic; }
  .tabs { display: flex; gap: 0.3rem; }
  .tabs button { min-height: 32px; padding: 0.25rem 0.7rem; font-size: 0.85rem; text-transform: uppercase; letter-spacing: 0.06em; }
  .tabs button.active { border-color: var(--accent); color: var(--accent); }
  .unread { background: var(--accent); color: #1a1408; border-radius: 8px; padding: 0 0.35rem; font-size: 0.75rem; }
</style>
