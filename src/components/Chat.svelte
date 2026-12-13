<script lang="ts">
  import { isBlockedName } from '../lib/friends.svelte';
  // v0.9.1: one chat panel with six channels (Global, Guild, Party, System, Admin, Admin System),
  // each with its own colour and unread count. On wide screens it can be folded away.
  import { dateLocale, trServer } from '../lib/i18n/index.svelte';
  import { tick } from 'svelte';
  import { game, sendChat } from '../lib/game.svelte';
  import { guild, guildSay } from '../lib/guild.svelte';
  import { CHANNELS, adminSay, chat, openChannel, partySay, watchAdmin, watchParty, type Channel } from '../lib/chat.svelte';
  import type { ChatMessage } from '../lib/types';

  let { visible = true, onhide }: { visible?: boolean; onhide?: () => void } = $props();

  let body = $state('');
  let list: HTMLUListElement | undefined = $state();
  let showOnline = $state(false);

  const g = $derived(guild.mine?.guild ?? null);
  const partyId = $derived(game.party?.party?.id ?? null);
  $effect(() => void watchParty(partyId));
  $effect(() => void watchAdmin(game.isAdmin));

  const shown = $derived(CHANNELS.filter((c) => !c.admin || game.isAdmin));
  const ch = $derived<Channel>(shown.some((c) => c.id === chat.channel) ? chat.channel : 'global');
  const info = $derived(CHANNELS.find((c) => c.id === ch)!);

  function msgsOf(c: Channel): ChatMessage[] {
    switch (c) {
      case 'global': return game.chat.filter((m) => m.kind === 'player');
      case 'system': return game.chat.filter((m) => m.kind === 'system');
      case 'guild': return guild.chat.filter((m) => m.kind !== 'system');
      case 'guildsys': return guild.chat.filter((m) => m.kind === 'system');
      case 'party': return chat.party;
      case 'admin': return chat.admin;
      case 'adminsys': return chat.adminsys;
    }
  }
  // v0.19.7: blocked heroes' lines are hidden.
  const msgs = $derived(msgsOf(ch).filter((m) => m.kind !== 'player' || !isBlockedName(m.author)));

  // Unread: lines newer than the last one you saw in that channel. History you never saw on arrival
  // does not count, so logging in does not light up every tab.
  let seen = $state<Partial<Record<Channel, number>>>({});
  const lastId = (l: ChatMessage[]) => (l.length ? l[l.length - 1].id : 0);
  $effect(() => {
    for (const c of CHANNELS) {
      const l = msgsOf(c.id);
      if (seen[c.id] === undefined && l.length) seen[c.id] = lastId(l);
    }
  });
  $effect(() => {
    const id = lastId(msgs);
    if (visible && id && seen[ch] !== id) seen[ch] = id;
  });
  const unread = (c: Channel) => {
    const s = seen[c];
    return s === undefined ? 0 : msgsOf(c).filter((m) => m.id > s).length;
  };
  $effect(() => {
    chat.unreadTotal = shown.filter((c) => c.id !== 'system' && c.id !== 'adminsys' && c.id !== 'guildsys').reduce((a, c) => a + unread(c.id), 0);
  });

  $effect(() => {
    void msgs.length;
    void ch;
    void visible;
    void tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });

  const blocked = $derived(
    ch === 'guildsys' ? (g ? 'Read-only: joins, ranks, sieges, settlements, raids and other news of your guild.' : 'Join a guild to see its news here.')
    : ch === 'system' || ch === 'adminsys' ? 'This channel is read-only: news from the world.'
    : ch === 'guild' && !g ? 'Join a guild to talk here (Guild hall in Hearthmoor).'
    : ch === 'party' && !partyId ? 'Form or join a party to talk here.'
    : null,
  );
  const placeholder = $derived(
    ch === 'guild' ? `Say to ${g?.tag ? `[${g.tag}]` : 'your guild'}…`
    : ch === 'party' ? 'Say to your party…'
    : ch === 'admin' ? 'Say to the other admins…'
    : 'Say something to everyone…',
  );

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    const text = body.trim();
    if (!text || blocked) return;
    body = '';
    const send = ch === 'guild' ? guildSay : ch === 'party' ? partySay : ch === 'admin' ? adminSay : sendChat;
    if (!(await send(text))) body = text;
  }

  const time = (iso: string) => new Date(iso).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
</script>

<div class="chat panel" style="--cc:{info.color}">
  <div class="top">
    <h3>Chat</h3>
    <div class="right">
      <button class="link small" onclick={() => (showOnline = !showOnline)}>{game.online.length} online</button>
      {#if onhide}<button class="hide" title="Hide the chat (the game gets the whole width)" aria-label="Hide chat" onclick={onhide}>⟩</button>{/if}
    </div>
  </div>
  <div class="channels" role="tablist" aria-label="Chat channels">
    {#each shown as c (c.id)}
      {@const n = unread(c.id)}
      {@const off = (c.id === 'guild' && !g) || (c.id === 'party' && !partyId)}
      <button role="tab" aria-selected={ch === c.id} class="chan" class:on={ch === c.id} class:off style="--c:{c.color}"
        title={c.label} onclick={() => openChannel(c.id)}>
        <span class="ci" aria-hidden="true">{c.icon}</span><span class="cl">{c.short}</span>
        {#if n > 0 && ch !== c.id}<span class="unread">{n > 99 ? '99+' : n}</span>{/if}
      </button>
    {/each}
  </div>
  {#if showOnline}
    <p class="small muted">{game.online.join(', ')}</p>
  {/if}
  <ul bind:this={list} class="msgs">
    {#if msgs.length === 0}
      <li class="empty muted small">{blocked && ch !== 'system' && ch !== 'adminsys' ? blocked : 'Nothing here yet.'}</li>
    {/if}
    {#each msgs as m (m.id)}
      <li class={m.kind}>
        <span class="t">{time(m.created_at)}</span>
        {#if m.kind === 'player'}<strong class="who">{m.author}:</strong>{/if}
        {m.kind === 'system' ? trServer(m.body) : m.body}
      </li>
    {/each}
  </ul>
  {#if blocked}
    <p class="ro small muted">{blocked}</p>
  {:else}
    <form class="row" onsubmit={submit}>
      <span class="tag" aria-hidden="true">{info.icon}</span>
      <input bind:value={body} maxlength={ch === 'admin' ? 500 : 280} {placeholder} aria-label="Message to {info.label}" style="flex:1;min-width:0" />
      <button type="submit">Send</button>
    </form>
  {/if}
</div>

<style>
  .chat { display: flex; flex-direction: column; height: 100%; min-height: 0; gap: 0.5rem; }
  .top { display: flex; align-items: center; justify-content: space-between; }
  .top h3 { margin: 0; }
  .right { display: flex; align-items: center; gap: 0.6rem; }
  .hide { min-height: 30px; padding: 0 0.6rem; font-size: 1rem; }
  .channels { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .chan { --c: var(--text); position: relative; display: inline-flex; align-items: center; gap: 0.25rem; min-height: 30px; padding: 0.15rem 0.55rem;
    font-size: 0.8rem; border-radius: 999px; border-color: color-mix(in srgb, var(--c) 25%, var(--line)); }
  .chan.on { color: #16130e; background: var(--c); border-color: var(--c); font-weight: 600; }
  .chan.off:not(.on) { opacity: 0.5; }
  .ci { font-size: 0.85rem; }
  .unread { background: var(--c); color: #16130e; border-radius: 8px; padding: 0 0.35rem; font-size: 0.7rem; font-weight: 700; }
  .msgs { list-style: none; margin: 0; padding: 0.3rem 0.5rem; overflow-y: auto; flex: 1; min-height: 0; word-wrap: break-word;
    border-left: 3px solid var(--cc); background: color-mix(in srgb, var(--cc) 4%, transparent); border-radius: 0 6px 6px 0; }
  li { padding: 0.2rem 0; }
  li.system { color: var(--cc); font-style: italic; }
  .who { color: var(--cc); }
  .t { color: var(--muted); font-size: 0.75rem; margin-right: 0.25rem; }
  .empty { padding: 1rem 0; text-align: center; font-style: normal; }
  .ro { margin: 0; text-align: center; }
  .tag { display: grid; place-items: center; width: 2rem; }
</style>
