<script lang="ts">
  import { num } from '../lib/num';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import OneLine from './OneLine.svelte';
  import ScreenHead from './ScreenHead.svelte';
  // v0.19.8: mail. Inbox, writing a letter or a parcel, and what is still on the road.
  import { onMount } from 'svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, trData, U } from '../lib/i18n/index.svelte';
  import { friends } from '../lib/friends.svelte';
  import { onBeat } from '../lib/pulse';
  import { rarityName } from '../lib/types';
  import { cooking, dishName, loadLarder, QUALITY } from '../lib/cooking.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ReportLine from './ReportLine.svelte';
  import {
    mail, loadMail, sendMail, readMail, collectMail, returnMail, deleteMail, postage, needsLook, type Letter,
  } from '../lib/mail.svelte';

  let view = $state<'inbox' | 'write' | 'road'>('inbox');
  let open = $state<number | null>(null);
  /** The letter whose reasons for a report are open. */
  let reporting = $state<number | null>(null);
  let now = $state(serverNow());

  // The letter being written.
  let to = $state('');
  let subject = $state('');
  let body = $state('');
  let gold = $state(0);
  /** Whole coins: a half one is refused by the server. */
  const coins = $derived(Math.max(0, Math.floor(Number(gold) || 0)));
  let post = $state<string | null>(null);
  let items = $state<Set<number>>(new Set());
  let res = $state<Record<string, number>>({});
  let withParcel = $state(false);

  onMount(() => {
    void loadMail();
    if (!cooking.larder) void loadLarder();
    const h = setInterval(() => (now = serverNow()), 1000);
    const off = onBeat(() => void loadMail());
    return () => { clearInterval(h); off(); };
  });

  // Opened from the Friends list with a name.
  $effect(() => {
    if (mail.composeTo) {
      to = mail.composeTo;
      mail.composeTo = '';
      view = 'write';
    }
  });
  $effect(() => {
    if (mail.write) { mail.write = false; view = 'write'; }
  });
  $effect(() => {
    if (!post && mail.posts.length) post = mail.here?.id ?? mail.posts[0].id;
  });
  // Anything that arrives while waiting on the road tab shows up in the inbox.
  // v0.39.8: by the server's clock, and once for each letter: a device whose clock is ahead asked without a pause.
  let asked = 0;
  $effect(() => {
    const due = Math.max(0, ...mail.sent.filter((m) => !m.arrived).map((m) => new Date(m.arrives_at).getTime()).filter((t) => t <= now));
    if (due > asked) { asked = due; setTimeout(() => void loadMail(), 1200); }
  });

  const bag = $derived((game.me?.inventory ?? []).filter((e) => !e.equipped && !e.locked));
  const mats = $derived(Object.entries(game.me?.resources ?? {}).filter(([, n]) => n > 0)
    .map(([id, n]) => ({ id, n, name: game.resources[id]?.name ?? id, tier: game.resources[id]?.tier ?? 0 }))
    .sort((a, b) => a.name.localeCompare(b.name)));
  // v0.32.1: dishes and drinks from the Larder travel as 'dish:<id>' stacks.
  const larderDishes = $derived((cooking.larder?.dishes ?? []).filter((d) => (d.qty ?? 0) > 0));
  const cost = $derived(postage({ items: [...items], res, gold: withParcel ? coins : 0 }));
  const stacksLeft = $derived(mail.maxStacks - cost.stacks);
  const canSend = $derived(!!mail.here && !!to.trim() && (cost.parcel || !!subject.trim() || !!body.trim())
    && cost.stacks <= mail.maxStacks && (!cost.parcel || !!post) && mail.sentToday < mail.dailyMax);

  function toggleItem(id: number) {
    const n = new Set(items);
    if (n.has(id)) n.delete(id);
    else if (stacksLeft > 0) n.add(id);
    items = n;
  }
  function setRes(id: string, v: number, max: number) {
    const q = Math.max(0, Math.min(max, Math.floor(v || 0)));
    if (q > 0 && !(res[id] > 0) && stacksLeft <= 0) return;
    res = { ...res, [id]: q };
  }
  async function send() {
    const ok = await sendMail({ to, subject, body, post, items: withParcel ? [...items] : [], res: withParcel ? res : {}, gold: withParcel ? coins : 0 });
    if (!ok) return;
    if (Object.keys(res).some((k) => k.startsWith('dish:'))) void loadLarder();
    subject = ''; body = ''; gold = 0; items = new Set(); res = {}; withParcel = false;
    view = 'road';
  }

  function left(at: string): string {
    const s = Math.max(0, (new Date(at).getTime() - now) / 1000);
    if (s < 60) return U(Math.ceil(s), 's');
    if (s < 3600) return U(Math.ceil(s / 60), 'm');
    if (s < 86400) return U(Math.round(s / 3600), 'h');
    return U(Math.round(s / 86400), 'd');
  }
  function ago(at: string): string {
    const s = Math.max(0, (now - new Date(at).getTime()) / 1000);
    if (s < 3600) return U(Math.max(1, Math.round(s / 60)), 'm');
    if (s < 86400) return U(Math.round(s / 3600), 'h');
    return U(Math.round(s / 86400), 'd');
  }
  function pick(m: Letter) {
    open = open === m.id ? null : m.id;
    reporting = null;
    if (open === m.id) void readMail(m);
  }
  const friendNames = $derived(friends.list.map((f) => f.name));
</script>

<div class="stack">
  <ScreenHead title="Mail" art="scene-mail">
    {#snippet info()}<Info>Letters can be read anywhere. To send mail or collect a parcel, go to a post: every city and every guild village or city has one.</Info>{/snippet}
    {#snippet sub()}{#if mail.here}<span class="here">📮 {__t('At the post in {0}', [trData(mail.here.name)])}</span>{' · '}{/if}sent today {mail.sentToday}/{mail.dailyMax}{/snippet}
  </ScreenHead>
  <Tabs label="Mail" value={view} onpick={(v) => (view = v as typeof view)} tabs={[
    { id: 'inbox', label: 'Inbox', points: mail.inbox.filter(needsLook).length || undefined }, { id: 'write', label: 'Write' },
    { id: 'road', label: 'On the road', count: mail.sent.length || undefined }]} />
  <div class="panel stack">

  {#if view === 'inbox'}
    {#if !mail.loaded}
      <p class="muted">Loading…</p>
    {:else if mail.inbox.length === 0}
      <OneLine whole title="No mail yet." sub="A letter costs a few coins and arrives in a minute.">{#snippet act()}<button onclick={() => (view = 'write')}>✉ Write a letter</button>{/snippet}</OneLine>
    {:else}
      <ul class="rows">
        {#each mail.inbox as m (m.id)}
          <li>
            <button class="letter" class:on={open === m.id} class:new={needsLook(m)} onclick={() => pick(m)} aria-expanded={open === m.id}>
              <span class="ico">{m.parcel ? '📦' : '✉'}</span>
              <span class="who"><strong>{m.from}</strong>{#if m.returned}{' '}<span class="muted small">(sent back)</span>{/if}</span>
              <span class="subj">{m.subject || (m.parcel ? 'Parcel' : '(no subject)')}</span>
              <span class="muted small when">
                {#if m.parcel && !m.collected}waits at {trData(m.post_name ?? '')} ·{' '}{/if}{ago(m.arrives_at)} ago
              </span>
            </button>
            {#if open === m.id}
              <div class="open">
                {#if m.body}<p class="body">{m.body}</p>{/if}
                {#if m.parcel}
                  <div class="parcel">
                    {#if m.gold}<div>💰 <strong class="gold">{m.gold.toLocaleString()} gold</strong></div>{/if}
                    {#each m.items as e (e.id)}
                      <div class="it"><ItemIcon e={e} size={24} />
                        <span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span>
                        <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)}</span></div>
                    {/each}
                    {#each m.res as r (r.id)}
                      {#if String(r.id).startsWith('dish:')}
                        <div class="it">🍲 {r.qty} × {dishName(r)}{#if r.quality}{" "}<span class="muted small">{QUALITY[r.quality]}</span>{/if} <span class="muted small">T{r.tier}</span></div>
                      {:else}
                        <div class="it">🪨 {r.qty} × {trData(r.name)}{#if !r.id?.startsWith('heart_')}{' '}<span class="muted small">T{r.tier}</span>{/if}</div>
                      {/if}
                    {/each}
                  </div>
                  {#if m.collected}
                    <p class="muted small">Collected.</p>
                  {:else}
                    <p class="muted small">Waits at {trData(m.post_name ?? '')}{#if m.expires_at}{" "}for {left(m.expires_at)} more, then goes back to {m.from}{/if}.</p>
                  {/if}
                {/if}
                <div class="acts">
                  {#if m.parcel && !m.collected}
                    <button class="primary" disabled={game.busy || mail.here?.id !== m.post}
                      title={mail.here?.id === m.post ? 'Take it into your bag' : `Go to the post in ${m.post_name ?? ''}`}
                      onclick={async () => { await collectMail(m); void loadLarder(); }}>📦 Collect</button>
                    {#if !m.returned && m.from_id && m.from_id !== game.me?.character.id}
                      <button disabled={game.busy} onclick={() => returnMail(m)}>↩ Send back</button>
                    {/if}
                  {:else}
                    {#if m.from_id && m.from_id !== game.me?.character.id}
                      <button onclick={() => { to = m.from; subject = m.subject.startsWith('Re: ') ? m.subject : 'Re: ' + m.subject; view = 'write'; }}>✎ Reply</button>
                    {/if}
                    <button disabled={game.busy} onclick={() => deleteMail(m)}>🗑 Delete</button>
                  {/if}
                  {#if (m.subject || m.body) && !m.returned && m.from_id && m.from_id !== game.me?.character.id}
                    <button aria-expanded={reporting === m.id} onclick={() => (reporting = reporting === m.id ? null : m.id)}>🚩 Report</button>
                  {/if}
                </div>
                {#if reporting === m.id}<ReportLine channel="mail" id={m.id} ondone={() => (reporting = null)} />{/if}
              </div>
            {/if}
          </li>
        {/each}
      </ul>
    {/if}
  {:else if view === 'write'}
    <form class="stack write" onsubmit={(e) => { e.preventDefault(); if (canSend) void send(); }}>
      <label>To <input bind:value={to} maxlength="16" list="mail-friends" placeholder="Hero name" /></label>
      <datalist id="mail-friends">{#each friendNames as n (n)}<option value={n}></option>{/each}</datalist>
      <label>Subject <input bind:value={subject} maxlength="60" /></label>
      <textarea bind:value={body} maxlength="1000" rows="5" placeholder="Your letter" aria-label="Your letter"></textarea>
      <label class="check"><input type="checkbox" bind:checked={withParcel} /> Add a parcel (items, materials, gold)</label>
      {#if withParcel}
        <div class="stack parcel-edit">
          <label>Deliver to the post in
            <select bind:value={post}>
              {#each mail.posts as p (p.id)}<option value={p.id}>{trData(p.name)} ({trData(p.region_name)})</option>{/each}
            </select>
          </label>
          <label>Gold <input type="number" min="0" max={game.me?.character.gold ?? 0} bind:value={gold} /></label>
          <p class="muted small">{cost.stacks}/{mail.maxStacks} stacks. Each item is a stack, and so is each kind of material.</p>
          {#if bag.length}
            <div class="cells">
              {#each bag as e (e.id)}
                <button type="button" class="cell {e.rarity ?? e.item.rarity}" class:on={items.has(e.id)} onclick={() => toggleItem(e.id)}
                  disabled={!items.has(e.id) && stacksLeft <= 0} title="{e.name ?? e.item.name} · {num(e.value)}g">
                  <ItemIcon e={e} size={28} />
                  <span class="nm">{e.name ?? e.item.name}</span>
                </button>
              {/each}
            </div>
          {:else}
            <p class="muted small">Your bag is empty.</p>
          {/if}
          {#if mats.length}
            <ul class="mats">
              {#each mats as r (r.id)}
                <li><span>{trData(r.name)} <span class="muted small">{r.id?.startsWith('heart_') ? '' : `T${r.tier} · `}{r.n}</span></span>
                  <input type="number" min="0" max={r.n} value={res[r.id] ?? 0} aria-label="How many {r.name}"
                    oninput={(ev) => setRes(r.id, Number((ev.currentTarget as HTMLInputElement).value), r.n)} /></li>
              {/each}
            </ul>
          {/if}
          {#if larderDishes.length}
            <p class="muted small">From your Larder</p>
            <ul class="mats">
              {#each larderDishes as d (d.id)}
                <li><span>{dishName(d)} <span class="muted small">{#if d.quality}{QUALITY[d.quality]} ·{' '}{/if}{d.qty}</span></span>
                  <input type="number" min="0" max={d.qty} value={res['dish:' + d.id] ?? 0} aria-label="How many {dishName(d)}"
                    oninput={(ev) => setRes('dish:' + d.id, Number((ev.currentTarget as HTMLInputElement).value), d.qty ?? 0)} /></li>
              {/each}
            </ul>
          {/if}
        </div>
      {/if}
      <div class="spread">
        <span class="small">
          {cost.parcel ? 'Parcel' : 'Letter'}: <strong class="gold">{num(cost.fee)} gold</strong> postage{#if withParcel && coins > 0}{" "}+ {coins.toLocaleString()} gold inside{/if}.
          <span class="muted">{cost.parcel ? 'Takes 5 to 30 minutes by distance.' : 'Arrives in a minute.'}</span>
        </span>
        <button class="primary" type="submit" disabled={game.busy || !canSend}
          title={mail.here ? '' : 'Go to a post in a city or village first'}>Send</button>
      </div>
      {#if !mail.here}<p class="muted small">Go to a post in a city or village to send this.</p>{/if}
    </form>
  {:else}
    {#if mail.sent.length === 0}
      <p class="muted small">Nothing on the road.</p>
    {:else}
      <ul class="rows">
        {#each mail.sent as m (m.id)}
          <li class="req">
            <span><span class="ico">{m.parcel ? '📦' : '✉'}</span> to <strong>{m.to}</strong> <span class="muted small">{m.subject}</span></span>
            <span class="muted small">
              {#if !m.arrived}arrives in {left(m.arrives_at)}{#if m.post_name}{" "}at {trData(m.post_name)}{/if}
              {:else}waiting at {trData(m.post_name ?? '')}{/if}
            </span>
          </li>
        {/each}
      </ul>
    {/if}
  {/if}
  </div>
</div>

<style>
  .rows { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.35rem; }
  .req { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap; padding: 0.4rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; }
  .rows { container-type: inline-size; }
  /* On a phone the subject stands under the name, on a PC beside it; what is too long is cut and the letter says all of it. */
  .letter { width: 100%; display: grid; grid-template-columns: 28px minmax(0, 1fr) auto; grid-template-areas: 'i w t' 'i s s'; align-items: center; gap: 0 0.6rem; text-align: left; padding: 0.45rem 0.6rem; border: 1px solid var(--line); border-radius: var(--r-2); background: transparent; color: inherit; }
  .letter .ico { grid-area: i; }
  .who, .subj { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .who { grid-area: w; }
  .subj { grid-area: s; }
  .when { grid-area: t; text-align: right; }
  @container (min-width: 560px) { .letter { grid-template-columns: 28px 11rem minmax(0, 1fr) auto; grid-template-areas: 'i w s t'; } }
  .letter.on { border-color: var(--accent); }
  .letter.new .subj { font-weight: 700; }
  .open { padding: 0.5rem 0.6rem; display: flex; flex-direction: column; gap: 0.5rem; }
  .body { white-space: pre-wrap; margin: 0; }
  .parcel { display: flex; flex-direction: column; gap: 0.3rem; }
  .it { display: flex; align-items: center; gap: 0.4rem; }
  .acts { display: flex; gap: 0.4rem; flex-wrap: wrap; }
  .here { color: var(--good); margin: 0; }
  .seg { display: flex; gap: 0.3rem; flex-wrap: wrap; }
  .write label { display: flex; flex-direction: column; gap: 0.2rem; }
  .write label.check { flex-direction: row; align-items: center; gap: 0.4rem; }
  .write textarea { width: 100%; }
  .parcel-edit { border: 1px solid var(--line); border-radius: 8px; padding: 0.6rem; }
  .cells { display: grid; grid-template-columns: repeat(auto-fill, minmax(92px, 1fr)); gap: 0.3rem; max-height: 260px; overflow: auto; }
  .cell { display: flex; flex-direction: column; align-items: center; gap: 0.2rem; padding: 0.3rem; font-size: 0.78em; }
  .cell.on { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent) inset; }
  .cell .nm { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; max-width: 100%; }
  .mats { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.25rem; max-height: 220px; overflow: auto; }
  .mats li { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; }
  .mats input { width: 5.5rem; }
  .gold { color: var(--gold, #d4a94a); }
</style>
