<script lang="ts">
  // v0.41.1: a conversation of two sides and the box to write in: the player's line to the administration, and the same line as admins see it.
  // It fills the height it is given: the lines scroll, the box stays.
  import { tick, type Snippet } from 'svelte';
  import type { SupportMessage } from '../lib/support.svelte';
  import { __t, dateLocale } from '../lib/i18n/index.svelte';

  let { lines, admin = false, more = false, seen = 0, longest = 1000, name = '', draft = $bindable(''), placeholder, empty, onmore, onsend }: {
    lines: SupportMessage[]; /** the admins' side is mine */ admin?: boolean; /** there are earlier ones */ more?: boolean; /** the last one the player has seen (admins) */ seen?: number;
    longest?: number; /** the player's (admins) */ name?: string; /** what is written and not sent yet */ draft?: string; placeholder: string; /** instead of lines */ empty: Snippet; onmore: () => Promise<unknown>; onsend: (text: string) => Promise<boolean> } = $props();

  let busy = $state(false);
  let list = $state<HTMLElement>();
  const mine = (m: SupportMessage) => m.admin === admin;
  const day = (m: SupportMessage) => new Date(m.at).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'long' });
  const time = (m: SupportMessage) => new Date(m.at).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
  const lastMine = $derived(admin ? lines.filter((m) => m.admin).pop()?.id : undefined);

  // A new line moves the list only when you stand at its end, as in the chat.
  let atEnd = true;
  const scrolled = () => { if (list) atEnd = list.scrollHeight - list.scrollTop - list.clientHeight < 60; };
  $effect(() => {
    void lines[lines.length - 1]?.id;
    if (atEnd) void tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });
  async function earlier() {
    if (!list || busy) return;
    busy = true;
    const from = list.scrollHeight - list.scrollTop;
    await onmore();
    await tick();
    list.scrollTop = list.scrollHeight - from;
    busy = false;
  }
  async function send() {
    const text = draft.trim();
    if (!text || busy) return;
    busy = true;
    atEnd = true;
    if (await onsend(text)) draft = '';
    busy = false;
  }
  function key(e: KeyboardEvent) {
    // On a phone Enter makes a new line, as its keyboard shows.
    if (e.key !== 'Enter' || e.shiftKey || e.isComposing || matchMedia('(pointer: coarse)').matches) return;
    e.preventDefault();
    void send();
  }
</script>

<div class="talk">
  <div class="lines" bind:this={list} onscroll={scrolled} role="log" aria-label="Conversation">
    {#if more}<button class="link small earlier" disabled={busy} onclick={() => void earlier()}>Show earlier messages</button>{/if}
    {#if !lines.length}<div class="empty">{@render empty()}</div>{/if}
    {#each lines as m, i (m.id)}
      {#if i === 0 || day(lines[i - 1]) !== day(m)}<p class="day">{day(m)}</p>{/if}
      <div class="b" class:mine={mine(m)}>
        <p class="who">{#if mine(m) && !admin}You{:else if !m.admin}<span data-noi18n>{name}</span>{:else if m.by}<span data-noi18n>{m.by}</span>{:else}Administration{/if} · {time(m)}</p>
        <p class="text" data-noi18n>{m.body}</p>
        {#if m.id === lastMine && m.id <= seen}<p class="who">Seen</p>{/if}
      </div>
    {/each}
  </div>
  <form onsubmit={(e) => { e.preventDefault(); void send(); }}>
    <textarea bind:value={draft} rows="2" maxlength={longest} {placeholder} aria-label={placeholder} onkeydown={key}></textarea>
    <button class="primary" type="submit" disabled={busy || !draft.trim()}>Send</button>
    {#if draft.length > longest * 0.8}<span class="small muted left">{__t('{0} of {1} characters', [draft.length, longest])}</span>{/if}
  </form>
</div>

<style>
  .talk { display: flex; flex-direction: column; flex: 1; min-height: 0; }
  .lines { flex: 1; min-height: 0; overflow: hidden auto; overscroll-behavior: contain; display: flex; flex-direction: column; gap: 0.5rem; padding: 0.8rem 1rem; }
  .empty { margin: auto; max-width: 26rem; text-align: center; color: var(--muted); }
  .earlier { align-self: center; }
  .day { align-self: center; margin: 0.3rem 0 0; color: var(--muted); font-size: max(0.78rem, var(--fs-min)); }
  .b { align-self: flex-start; max-width: min(85%, 34rem); padding: 0.45rem 0.75rem 0.55rem; border: 1px solid var(--line); border-radius: 12px 12px 12px 3px; background: var(--panel-2); }
  .b.mine { align-self: flex-end; border-radius: 12px 12px 3px 12px; border-color: color-mix(in srgb, var(--accent) 35%, var(--line)); background: color-mix(in srgb, var(--accent) 10%, var(--panel)); }
  .who { margin: 0; color: var(--muted); font-size: max(0.75rem, var(--fs-min)); }
  .text { margin: 0.1rem 0 0; white-space: pre-wrap; overflow-wrap: anywhere; }
  form { flex: none; display: flex; flex-wrap: wrap; align-items: flex-end; gap: 0.5rem; padding: 0.6rem 1rem; border-top: 1px solid var(--line); background: var(--panel-2); }
  textarea { flex: 1; min-width: 0; min-height: 3.2rem; max-height: 30vh; resize: none; field-sizing: content; font: inherit; }
  form button { min-height: 2.75rem; }
  .left { flex-basis: 100%; }
</style>
