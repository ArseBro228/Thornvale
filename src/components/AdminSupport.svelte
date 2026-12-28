<script lang="ts">
  // v0.41.1 admin: the private lines of the players. The list beside the open one; on a narrow screen one of the two at a time.
  import { untrack } from 'svelte';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import TalkLines from './TalkLines.svelte';
  import { adminCall, game } from '../lib/game.svelte';
  import { dateLocale } from '../lib/i18n/index.svelte';
  import { joinLines, support, type SupportMessage } from '../lib/support.svelte';

  let { onhero }: { /** opens the hero in the tab Heroes */ onhero: (id: string) => void } = $props();

  type Row = { hero: string; name: string; level: number; waiting: boolean; closed: boolean; last_at: string; banned: boolean; muted: boolean; online: boolean; body: string; by: string | null };
  type Line = { hero: string; name: string; level: number; banned: boolean; muted: boolean; online: boolean; waiting: boolean; closed: boolean; closed_by: string | null; seen: number; messages: SupportMessage[]; more: boolean };
  type Found = { id: string; name: string; level: number };

  let view = $state<'waiting' | 'open' | 'closed'>('waiting');
  let query = $state('');
  let rows = $state<Row[] | null>(null);
  let found = $state<Found[] | null>(null);
  let line = $state<Line | null>(null);
  let drafts = $state<Record<string, string>>({});

  async function loadList() {
    const q = query.trim(), v = view;
    const r = await adminCall<{ waiting: number; lines: Row[] }>('admin_support_list', { p_filter: q ? 'all' : v, p_query: q });
    if (!r || q !== query.trim() || v !== view) return;
    rows = r.lines;
    support.waiting = r.waiting;
  }
  async function loadLine(id: string) {
    const r = await adminCall<Line>('admin_support_line', { p_char: id });
    if (!r || (line && line.hero !== id)) return;
    const had = line?.messages ?? [];
    const messages = joinLines(had, r.messages);
    line = { ...r, messages, more: messages.length > r.messages.length ? line!.more : r.more };
  }
  function openLine(id: string) { line = null; found = null; drafts[id] ??= ''; void loadLine(id); }
  // At the start, and when somebody wrote or answered (also in another admin's window). Only the news may start it again.
  $effect(() => { void support.news; untrack(() => { void loadList(); if (line) void loadLine(line.hero); }); });
  function pick(v: string) { view = v as typeof view; query = ''; found = null; rows = null; void loadList(); }

  /** Lines first; a hero who never wrote can be written to as well. */
  async function search(e: SubmitEvent) {
    e.preventDefault();
    found = null;
    await loadList();
    if (!query.trim()) return;
    const all = (await adminCall<Found[]>('admin_find2', { p_query: query.trim(), p_filter: '' })) ?? [];
    found = all.filter((f) => !rows?.some((r) => r.hero === f.id)).slice(0, 10);
  }
  async function earlier() {
    if (!line) return;
    const r = await adminCall<Line>('admin_support_line', { p_char: line.hero, p_before: line.messages[0]?.id });
    if (r && line?.hero === r.hero) line = { ...line, messages: [...r.messages, ...line.messages], more: r.more };
  }
  async function send(text: string) {
    const id = line!.hero;
    if ((await adminCall('admin_support_say', { p_char: id, p_body: text })) === null) return false;
    await Promise.all([loadLine(id), loadList()]);
    return true;
  }
  async function close(closed: boolean) {
    const id = line!.hero;
    if ((await adminCall('admin_support_close', { p_char: id, p_closed: closed }, closed ? 'Closed. It opens again when somebody writes.' : 'Open again.')) !== null) await Promise.all([loadLine(id), loadList()]);
  }
  const when = (iso: string) => new Date(iso).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' });
</script>

{#snippet marks(r: { online: boolean; banned: boolean; muted: boolean })}
  {#if r.online}<span class="on" title="Online"></span>{/if}{#if r.banned}<span class="tag bad">banned</span>{:else if r.muted}<span class="tag">muted</span>{/if}
{/snippet}

<div class="duo" class:open={!!line}>
  <div class="panel stack find">
    <div class="spread">
      <h3>Support<Info>Every player has one private line to you. Players see your answers as “Administration”; only admins see who wrote them. The longest wait stands on top. Muted and banned players can write here too.</Info></h3>
      <button class="link" onclick={() => void loadList()}>Refresh</button>
    </div>
    <form class="row" onsubmit={search}>
      <input bind:value={query} placeholder="Hero name" aria-label="Hero name" style="flex:1;min-width:0" />
      <button type="submit" disabled={game.busy}>Search</button>
    </form>
    <Tabs label="Support" value={view} onpick={pick} tabs={[
      { id: 'waiting', label: 'Waiting', points: support.waiting || undefined }, { id: 'open', label: 'All open' }, { id: 'closed', label: 'Closed' }]} />
    {#if !rows}
      <p class="muted small">Loading…</p>
    {:else if !rows.length && !found?.length}
      <p class="muted small">{query.trim() ? 'No heroes found.' : view === 'waiting' ? 'Nobody waits for an answer.' : 'Nothing here yet.'}</p>
    {/if}
    <ul>
      {#each rows ?? [] as r (r.hero)}
        <li><button class="r" class:active={line?.hero === r.hero} class:wait={r.waiting} onclick={() => openLine(r.hero)}>
          <span class="h"><strong data-noi18n>{r.name}</strong> <span class="muted small">Lv {r.level}</span>{@render marks(r)}<span class="muted small at">{when(r.last_at)}</span></span>
          <span class="small t">{#if r.by}<span class="muted"><span data-noi18n>{r.by}</span>:</span>{' '}{/if}<span data-noi18n>{r.body}</span></span>
        </button></li>
      {/each}
      {#each found ?? [] as f (f.id)}
        <li><button class="r" onclick={() => openLine(f.id)}><span class="h"><strong data-noi18n>{f.name}</strong> <span class="muted small">Lv {f.level} · has not written yet</span></span></button></li>
      {/each}
    </ul>
  </div>

  {#if line}
    <div class="panel one">
      <div class="top">
        <button class="small back" onclick={() => (line = null)}>← All</button>
        <span class="nm"><strong data-noi18n>{line.name}</strong> <span class="muted small">Lv {line.level}</span>{@render marks(line)}</span>
        <button class="small" onclick={() => onhero(line!.hero)}>Open hero</button>
        {#if line.closed}<button class="small" disabled={game.busy} onclick={() => void close(false)}>Reopen</button>
        {:else if line.messages.length}<button class="small" disabled={game.busy} onclick={() => void close(true)}>✔ Close</button>{/if}
      </div>
      {#if line.closed}<p class="small muted closed">{#if line.closed_by}Closed by {line.closed_by}. It opens again when somebody writes.{:else}Closed. It opens again when somebody writes.{/if}</p>{/if}
      {#key line.hero}
        <TalkLines admin lines={line.messages} more={line.more} seen={line.seen} name={line.name} longest={2000} bind:draft={drafts[line.hero]} placeholder="Your answer" onmore={earlier} onsend={send}>
          {#snippet empty()}<p>This player has not written yet. What you send opens their line.</p>{/snippet}
        </TalkLines>
      {/key}
    </div>
  {/if}
</div>

<style>
  h3 { margin: 0; }
  .duo { display: grid; grid-template-columns: minmax(0, 1fr); gap: 1rem; align-items: start; }
  .one { display: flex; flex-direction: column; padding: 0; overflow: hidden; height: calc(100dvh - 14rem); min-height: 24rem; }
  @media (min-width: 1100px) {
    .duo.open { grid-template-columns: minmax(16rem, 22rem) minmax(0, 1fr); }
    .duo.open .find { max-height: calc(100dvh - 14rem); overflow-y: auto; }
    .back { display: none; }
  }
  @media (max-width: 1099px) { .duo.open .find { display: none; } }
  .top { flex: none; display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; padding: 0.6rem 1rem; border-bottom: 1px solid var(--line); }
  .nm { flex: 1; min-width: 8rem; display: inline-flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; overflow-wrap: anywhere; }
  @media (max-width: 700px) {
    .one { height: calc(100dvh - 19rem); }  /* the box to write in stays above the bottom bar */
    .nm { order: -1; flex-basis: 100%; }
  }
  .closed { flex: none; margin: 0; padding: 0.4rem 1rem; border-bottom: 1px solid var(--line); }
  ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.35rem; }
  .r { width: 100%; display: flex; flex-direction: column; align-items: stretch; gap: 0.15rem; padding: 0.5rem 0.7rem; text-align: left; }
  .r.wait { border-left: 3px solid var(--good); }
  .r.active { border-color: var(--accent); }
  .h { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.4rem; min-width: 0; }
  .at { margin-left: auto; }
  .t { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .on { align-self: center; width: 0.55rem; height: 0.55rem; border-radius: 50%; background: #5fbf6a; }
  .tag { font-size: max(0.75rem, var(--fs-min)); border: 1px solid var(--line); border-radius: 6px; padding: 0 0.35rem; color: var(--muted); }
  .tag.bad { border-color: var(--bad); color: var(--bad-text); }
</style>
