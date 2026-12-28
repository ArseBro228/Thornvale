<script lang="ts">
  import { blockHero, isBlockedName } from '../lib/friends.svelte';
  import { tabKeys } from '../lib/tabkeys';
  // v0.9.1: one chat panel with six channels (Global, Guild, Party, System, Admin, Admin System),
  // each with its own colour and unread count. On wide screens it can be folded away.
  import { __t, dateLocale, trData, trServer } from '../lib/i18n/index.svelte';
  import { tick } from 'svelte';
  import { game, sendChat, serverNow } from '../lib/game.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { guild, guildSay } from '../lib/guild.svelte';
  import ReportLine from './ReportLine.svelte';
  import { openShown, show, wordsOf } from '../lib/showpiece.svelte';
  import { support } from '../lib/support.svelte';
  import { CHANNELS, MOD_CHANNEL, adminSay, chat, modDelete, modSanction, noticesSeen, openChannel, partySay, placeSay, watchAdmin, watchParty, watchPlace, type Channel } from '../lib/chat.svelte';
  import type { ChatMessage } from '../lib/types';

  let { visible = true, onhide }: { visible?: boolean; onhide?: () => void } = $props();

  let body = $state('');
  let list: HTMLUListElement | undefined = $state();
  let showOnline = $state(false);

  const g = $derived(guild.mine?.guild ?? null);
  const partyId = $derived(game.party?.party?.id ?? null);
  $effect(() => void watchParty(partyId));
  $effect(() => void watchAdmin(game.isAdmin));
  // v0.31.6: Location chat follows the hero from place to place.
  const zoneId = $derived(game.me?.character.location ?? null);
  const zoneName = $derived(trData(game.zones.find((z) => z.id === zoneId)?.name ?? ''));
  $effect(() => void watchPlace(zoneId));

  const shown = $derived(CHANNELS.filter((c) => !c.admin || game.isAdmin));
  const ch = $derived<Channel>(shown.some((c) => c.id === chat.channel) ? chat.channel : 'global');
  const info = $derived(CHANNELS.find((c) => c.id === ch)!);
  // v0.34.0: where people talk is one row; the read-only news channels and the admins' wait behind "News".
  const TALK: Channel[] = ['global', 'place', 'guild', 'party'];
  const talk = $derived(shown.filter((c) => TALK.includes(c.id)));
  const rest = $derived(shown.filter((c) => !TALK.includes(c.id)));
  let restOpen = $state(false);
  const restShown = $derived(restOpen || !TALK.includes(ch));

  function msgsOf(c: Channel): ChatMessage[] {
    switch (c) {
      case 'global': return game.chat.filter((m) => m.kind === 'player');
      case 'system': return game.chat.filter((m) => m.kind === 'system');
      case 'guild': return guild.chat.filter((m) => m.kind !== 'system');
      case 'guildsys': return guild.chat.filter((m) => m.kind === 'system');
      case 'party': return chat.party;
      case 'place': return chat.place;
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
  // A new place is a new room: what was said there before you came is not "unread", what is said from now on is.
  $effect(() => {
    void zoneId;
    seen.place = undefined;
  });
  $effect(() => {
    if (chat.placeReady && seen.place === undefined) seen.place = lastId(chat.place);
  });
  $effect(() => {
    const id = lastId(msgs);
    if (visible && id && seen[ch] !== id) seen[ch] = id;
  });
  const unread = (c: Channel) => {
    const s = seen[c];
    return s === undefined ? 0 : msgsOf(c).filter((m) => m.id > s).length;
  };
  const restUnread = $derived(rest.filter((c) => c.id === 'admin').reduce((a, c) => a + unread(c.id), 0));
  $effect(() => {
    chat.unreadTotal = shown.filter((c) => c.id !== 'system' && c.id !== 'adminsys' && c.id !== 'guildsys').reduce((a, c) => a + unread(c.id), 0);
  });

  // v0.39.8: a new line moves the list only when you stand at its end; reading further up is not interrupted.
  let atEnd = true, view = '';
  const scrolled = () => { if (list) atEnd = list.scrollHeight - list.scrollTop - list.clientHeight < 60; };
  $effect(() => {
    void lastId(msgs);
    const v = `${ch}|${visible}`;
    if (v !== view) { view = v; atEnd = true; }
    if (atEnd) void tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });

  const blocked = $derived(
    ch === 'guildsys' ? (g ? 'Read-only: joins, ranks, sieges, settlements, raids and other news of your guild.' : 'Join a guild to see its news here.')
    : ch === 'system' || ch === 'adminsys' ? 'This channel is read-only: news from the world.'
    : ch === 'guild' && !g ? 'Join a guild to talk here: ask one on the Guild page.'
    : ch === 'party' && !partyId ? 'Form or join a party to talk here.'
    : null,
  );
  const placeholder = $derived(
    ch === 'guild' ? `Say to ${g?.tag ? `[${g.tag}]` : 'your guild'}…`
    : ch === 'party' ? 'Say to your party…'
    : ch === 'place' ? 'Say to those in this place…'
    : ch === 'admin' ? 'Say to the other admins…'
    : 'Say something to everyone…',
  );

  // v0.20.1: tap a player's line to report or block them; admins also get moderation buttons.
  let picked = $state<ChatMessage | null>(null);
  let modReason = $state('');
  const pickable = (m: ChatMessage) => m.kind === 'player' && !!MOD_CHANNEL[ch] && !!m.character_id;
  const mine = (m: ChatMessage) => m.character_id === game.me?.character.id;
  function pick(m: ChatMessage) {
    if (!pickable(m)) return;
    picked = picked?.id === m.id ? null : m;
    modReason = '';
  }
  $effect(() => {
    void ch;
    picked = null;
  });
  async function block() {
    if (!picked) return;
    await blockHero(picked.author);
    picked = null;
  }
  async function del() {
    if (!picked) return;
    const r = await modDelete(MOD_CHANNEL[ch]!, picked.id);
    if (r.ok) picked = null;
  }
  async function sanction(kind: 'warn' | 'mute' | 'ban', minutes: number | null, purge = false) {
    if (!picked?.character_id) return;
    const r = await modSanction(picked.character_id, picked.author, kind, minutes, modReason.trim(), purge);
    if (r.ok) picked = null;
  }

  const muted = $derived(game.chatStatus?.muted_until && new Date(game.chatStatus.muted_until).getTime() > serverNow() ? game.chatStatus : null);
  const mutedText = $derived(
    !muted ? '' : new Date(muted.muted_until!).getFullYear() > 9000 ? __t('You are muted.')
    : __t('You are muted until {0}.', [new Date(muted.muted_until!).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' })]),
  );
  const mutable = $derived(ch === 'global' || ch === 'guild' || ch === 'party' || ch === 'place');
  /** v0.42.3: a piece of your own that goes with the next line (0340). The admins' channel takes words alone. */
  const piece = $derived(MOD_CHANNEL[ch] ? show.waiting : null);
  const untilText = (iso: string | null) =>
    !iso ? '' : new Date(iso).getFullYear() > 9000 ? __t('for good') : __t('until {0}', [new Date(iso).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' })]);

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    const text = body.trim(), it = piece;
    if ((!text && !it) || blocked || (muted && mutable)) return;
    body = '';
    if (it) show.waiting = null;     // both at once: a second press has nothing left to send
    const send = ch === 'guild' ? guildSay : ch === 'party' ? partySay : ch === 'place' ? placeSay : ch === 'admin' ? adminSay : sendChat;
    atEnd = true;
    if (await send(text, it?.id)) return;
    if (!body) body = text;     // what you typed meanwhile stays
    show.waiting ??= it;
  }

  const time = (iso: string) => new Date(iso).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
</script>

{#snippet chan(c: (typeof CHANNELS)[number])}
  {@const n = unread(c.id)}
  {@const off = (c.id === 'guild' && !g) || (c.id === 'party' && !partyId)}
  <button role="tab" aria-selected={ch === c.id} class="chan" class:on={ch === c.id} class:off style="--c:{c.color}"
    title={c.label} onclick={() => openChannel(c.id)}>
    <span class="cl">{c.short}</span>
    {#if n > 0 && ch !== c.id}<span class="unread">{n > 99 ? '99+' : n}</span>{/if}
  </button>
{/snippet}

<div class="chat panel" style="--cc:{info.color}">
  <div class="top">
    <h3>Chat</h3>
    <div class="right">
      <button class="chan more" class:on={restShown} aria-expanded={restShown} title="News channels: System, your guild's news"
        onclick={() => { if (restShown) { restOpen = false; if (!TALK.includes(ch)) openChannel('global'); } else restOpen = true; }}>
        <span class="cl">News</span> <span aria-hidden="true">{restShown ? '▴' : '▾'}</span>{#if !restShown && restUnread > 0}<span class="unread">{restUnread > 99 ? '99+' : restUnread}</span>{/if}
      </button>
      <button class="link small" onclick={() => (showOnline = !showOnline)}>{game.online.length} online</button>
      {#if onhide}<button class="hide" title="Hide the chat (the game gets the whole width)" aria-label="Hide chat" onclick={onhide}>⟩</button>{/if}
    </div>
  </div>
  <div class="channels">
    <!-- v0.40.3: only the channels are tabs; "News" (v0.42.3: beside the title, so that they fit in one row) opens a second row of them. -->
    <div class="list" role="tablist" aria-label="Chat channels" use:tabKeys>{#each talk as c (c.id)}{@render chan(c)}{/each}</div>
  </div>
  {#if restShown}
    <div class="channels" role="tablist" aria-label="News channels" use:tabKeys>{#each rest as c (c.id)}{@render chan(c)}{/each}</div>
  {/if}
  {#if showOnline}
    <p class="small muted">{game.online.join(', ')}</p>
  {/if}
  {#if ch === 'place' && zoneName}
    <p class="small muted here">📍 {zoneName}</p>
  {/if}
  {#if game.chatStatus?.notices.length}
    <div class="notice" role="alert">
      {#each game.chatStatus.notices as n (n.id)}
        <p class="small">
          {#if n.kind === 'warn'}<strong>⚠ An admin warned you:</strong> {n.reason}
          {:else}<strong>🔇 An admin muted you {untilText(n.until)}.</strong>{#if n.reason}{' ' + __t('Reason: {0}', [n.reason])}{/if}{/if}
        </p>
      {/each}
      <button class="small" onclick={() => void noticesSeen()}>OK</button>
    </div>
  {/if}
  <ul bind:this={list} class="msgs" onscroll={scrolled}>
    {#if msgs.length === 0}
      <li class="empty muted small">{blocked && ch !== 'system' && ch !== 'adminsys' ? blocked : ch === 'place' ? 'Nobody has spoken in this place lately. Only heroes who stand here hear what you say.' : 'Nothing here yet.'}</li>
    {/if}
    {#each msgs as m (m.id)}
      <li class={m.kind} class:pick={pickable(m)} class:picked={picked?.id === m.id} class:has={!!m.shown}>
        {#if pickable(m)}
          <button class="line" title="Report, block or moderate" onclick={() => pick(m)}>
            <span class="t">{time(m.created_at)}</span>
            <strong class="who">{m.author}:</strong>
            {wordsOf(m)}
          </button>
        {:else}
          <span class="t">{time(m.created_at)}</span>
          {#if m.kind === 'player'}<strong class="who">{m.author}:</strong>{/if}
          {m.kind === 'system' ? trServer(m.body) : wordsOf(m)}
        {/if}
        {#if m.shown}<button class="piece {m.shown.r}" aria-busy={show.busy === m.id} title="See this piece" onclick={() => void openShown(ch, m)}>{trServer(m.shown.n)}</button>{/if}
      </li>
    {/each}
  </ul>
  {#if picked}
    <div class="acts">
      <div class="spread">
        <strong class="small">{picked.author}</strong>
        <span class="row">
          {#if picked.author}<button class="link small" onclick={() => lookAt(picked!.author!)}>👤 See the hero</button>{/if}
          {#if !mine(picked)}<button class="link small" onclick={() => void block()}>🚫 Block</button>{/if}
          <button class="link small" onclick={() => (picked = null)}>Close</button>
        </span>
      </div>
      {#if !mine(picked)}
        {#key picked.id}<ReportLine channel={MOD_CHANNEL[ch]!} id={picked.id} ondone={() => (picked = null)} />{/key}
      {/if}
      {#if game.isAdmin}
        <div class="mod stack">
          <span class="small muted">🔑 Moderate</span>
          <input class="small" bind:value={modReason} maxlength="300" placeholder="Reason (the player sees it)" aria-label="Reason" />
          <div class="row wrap">
            <button class="chip" onclick={() => void del()}>🗑 Delete</button>
            <button class="chip" disabled={!modReason.trim()} onclick={() => void sanction('warn', null)}>⚠ Warn</button>
            <button class="chip" onclick={() => void sanction('mute', 15)}>🔇 15m</button>
            <button class="chip" onclick={() => void sanction('mute', 60)}>🔇 1h</button>
            <button class="chip" onclick={() => void sanction('mute', 1440)}>🔇 1d</button>
            <button class="chip" onclick={() => void sanction('mute', 1440, true)} title="Mute for a day and delete their lines from the last 24 hours">🔇 1d + clear</button>
            <button class="chip danger" disabled={!modReason.trim()} onclick={() => void sanction('ban', 1440)} title="Ban for a day">⛔ 1d</button>
            <button class="chip danger" disabled={!modReason.trim()} onclick={() => void sanction('ban', null)} title="Ban for good">⛔ For good</button>
          </div>
          <span class="small muted">Warn and ban need a reason. More in Admin → Moderation.</span>
        </div>
      {/if}
    </div>
  {/if}
  {#if blocked}
    <p class="ro small muted">{blocked}</p>
  {:else if muted && mutable}
    <p class="ro small muted">🔇 {mutedText}{#if muted.mute_reason}{' ' + __t('Reason: {0}', [muted.mute_reason])}{/if}{' '}<button class="link small" onclick={() => (support.open = true)}>Write to support</button></p>
  {:else}
    {#if piece}
      <div class="waits small"><span class="muted">You show</span> <strong class={piece.rarity}>{piece.name}</strong><button class="link" title="Do not show it" aria-label="Do not show it" onclick={() => (show.waiting = null)}>✕</button></div>
    {/if}
    <form class="row" onsubmit={submit}>
      <span class="tag" aria-hidden="true">{info.icon}</span>
      <input bind:value={body} maxlength={ch === 'admin' ? 500 : 280} placeholder={piece ? 'Add a word, if you like' : placeholder} aria-label="Message to {info.label}" style="flex:1;min-width:0" />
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
  .channels .list { display: contents; }
  .here { margin: 0; }
  .chan { --c: var(--text); position: relative; display: inline-flex; align-items: center; gap: 0.25rem; min-height: 30px; padding: 0.15rem 0.42rem;
    font-size: 0.8rem; border-radius: 999px; border-color: color-mix(in srgb, var(--c) 25%, var(--line)); }
  .chan.on { color: var(--c); background: color-mix(in srgb, var(--c) 14%, var(--panel-2)); border-color: var(--c); font-weight: 600; }
  .chan.off:not(.on) { opacity: 0.72; }
  .chan.more { color: var(--muted); }
  .chan.more.on { background: none; color: var(--text); border-color: var(--line); font-weight: 400; }
  /* v0.42.3: under a finger a line is as high as a button (a tap opens its menu), and so are the channels. */
  @media (pointer: coarse) {
    .chan, .piece { min-height: 40px; }
    li.pick { padding: 0; }
    li.pick .line { min-height: 24px; padding: 8px 0; }
  }
  .unread { background: var(--c); color: #16130e; border-radius: 8px; padding: 0 0.35rem; font-size: max(0.7rem, var(--fs-min)); font-weight: 700; }
  .msgs { list-style: none; margin: 0; padding: 0.3rem 0.5rem; overflow-y: auto; flex: 1; min-height: 0; word-wrap: break-word;
    border-left: 3px solid var(--cc); background: color-mix(in srgb, var(--cc) 4%, transparent); border-radius: 0 6px 6px 0; }
  li { padding: 0.2rem 0; }
  li.system { color: var(--cc); font-style: italic; }
  .who { color: var(--cc); }
  .t { color: var(--muted); font-size: max(0.75rem, var(--fs-min)); margin-right: 0.25rem; }
  .empty { padding: 1rem 0; text-align: center; font-style: normal; }
  .ro { margin: 0; text-align: center; }
  .tag { display: grid; place-items: center; width: 2rem; }
  .line { all: unset; cursor: pointer; display: block; width: 100%; border-radius: 4px; }
  .line:hover, .line:focus-visible { background: color-mix(in srgb, var(--cc) 10%, transparent); outline: none; }
  li.picked .line { background: color-mix(in srgb, var(--cc) 18%, transparent); }
  /* A piece somebody shows: its name in the colour of its rarity, a button of its own behind the words. */
  li.has { display: flex; flex-wrap: wrap; align-items: center; column-gap: 0.35rem; }
  li.has .line { width: auto; }
  .piece { min-height: 28px; max-width: 100%; padding: 0 var(--s-2); background: var(--panel); border-color: color-mix(in srgb, currentColor 45%, var(--line)); border-radius: var(--r-1);
    overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: var(--fs-1); font-weight: 600; }
  .waits { display: flex; align-items: center; gap: 0.35rem; }
  .waits .muted { flex: none; }
  .waits strong { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .waits .link { min-width: var(--h-1); min-height: var(--h-1); text-decoration: none; }
  .acts { display: flex; flex-direction: column; gap: 0.3rem; padding: 0.4rem 0.5rem; border: 1px solid var(--line); border-radius: 6px;
    flex-shrink: 0; max-height: 55%; overflow-y: auto; }
  .acts .row { gap: 0.25rem; }
  .msgs { min-height: 5rem; }
  .wrap { flex-wrap: wrap; }
  .mod { gap: 0.3rem; padding-top: 0.35rem; border-top: 1px dashed var(--line); }
  .danger { border-color: #a33; color: #ef5a5a; }
  .notice { display: flex; flex-direction: column; gap: 0.3rem; padding: 0.5rem; border: 1px solid #c9a14a; border-radius: 6px; background: color-mix(in srgb, #c9a14a 10%, transparent); }
  .notice p { margin: 0; }
  /* v0.40.3: on a phone the hint in the box has room (the lit tab says where you talk); on a narrow one the channels and "News" share one row. */
  form input { text-overflow: ellipsis; }
  @media (max-width: 860px) { .tag { display: none; } }
  @media (max-width: 380px) {
    .channels { gap: 0.15rem; }
    .chan { padding: 0.15rem 0.34rem; font-size: max(0.72rem, var(--fs-min)); }
  }
</style>
