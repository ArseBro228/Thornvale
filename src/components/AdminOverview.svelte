<script lang="ts">
  // v0.44.3: the front page of the admin panel: how the game is doing, what waits for someone, and the way to the
  // things done most. One small call (admin_dashboard).
  import { onMount } from 'svelte';
  import { adminCall } from '../lib/game.svelte';
  import { dateLocale } from '../lib/i18n/index.svelte';
  import type { Dash } from '../lib/admindash';
  import { className } from '../lib/types';

  let { dash = $bindable(null), go, openHero, newItem }: { dash?: Dash | null; go: (section: string) => void; openHero: (id: string) => void; newItem: () => void } = $props();

  let failed = $state(false);
  async function load() {
    failed = false;
    const r = await adminCall<Dash>('admin_dashboard');
    if (r) dash = r; else failed = true;
  }
  onMount(() => void load());

  const mb = (n: number) => Math.round(n / 1024 / 1024);
  const when = (t: string) => new Date(t).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' });
  /** What waits, most pressing first. */
  const waiting = $derived.by(() => {
    if (!dash) return [];
    const out: { text: string; to: string }[] = [];
    if (dash.support) out.push({ text: dash.support === 1 ? '1 support message waits for an answer' : `${dash.support} support messages wait for an answer`, to: 'support' });
    if (dash.reports) out.push({ text: dash.reports === 1 ? '1 chat report is open' : `${dash.reports} chat reports are open`, to: 'moderation' });
    if (dash.trouble.length) out.push({ text: `Background jobs late or failing: ${dash.trouble.join(', ')}`, to: 'world' });
    if (dash.size >= dash.size_warn) out.push({ text: `The database is getting full: ${mb(dash.size)} of 500 MB`, to: 'stats' });
    if (dash.errors) out.push({ text: dash.errors === 1 ? '1 error was reported in the last day' : `${dash.errors} errors were reported in the last day`, to: 'errors' });
    return out;
  });
</script>

{#if !dash}
  <div class="panel">
    {#if failed}<p class="muted">The numbers could not be read.</p><button onclick={load}>Try again</button>{:else}<p class="muted">Loading…</p>{/if}
  </div>
{:else}
  <div class="tiles">
    <div class="tile"><span class="n">{dash.online}</span><span class="l">Online now</span></div>
    <div class="tile"><span class="n">{dash.today}</span><span class="l">Played in the last day</span></div>
    <div class="tile"><span class="n">{dash.new_week}</span><span class="l">New this week</span></div>
    <div class="tile"><span class="n">{dash.heroes}</span><span class="l">Heroes in all</span></div>
  </div>

  <div class="cols">
    <section class="panel stack">
      <h3>Needs you</h3>
      {#if !waiting.length}<p class="muted">Nothing is waiting.</p>
      {:else}
        <ul>{#each waiting as w (w.to)}<li><button class="go" onclick={() => go(w.to)}><span class="mark" aria-hidden="true">●</span><span>{w.text}</span><span class="arr" aria-hidden="true">›</span></button></li>{/each}</ul>
      {/if}
    </section>
    <section class="panel stack">
      <h3>Do</h3>
      <div class="stack acts">
        <button class="primary" onclick={newItem}>✦ New exclusive item</button>
        <button onclick={() => go('heroes')}>Find a hero</button>
        <button onclick={() => go('world')}>Announce something</button>
      </div>
      <p class="muted small">Database {mb(dash.size)} of 500 MB · {dash.designs === 1 ? '1 forge design' : `${dash.designs} forge designs`}</p>
    </section>
  </div>

  <div class="cols">
    <section class="panel stack">
      <h3>Newest heroes</h3>
      <ul>
        {#each dash.newest as h (h.id)}
          <li><button class="go" onclick={() => openHero(h.id)}><span><strong>{h.name}</strong> <span class="muted small">Lv {h.level} {className(h.class)}</span></span><span class="muted small end">{when(h.created_at)}</span></button></li>
        {/each}
      </ul>
    </section>
    <section class="panel stack">
      <div class="spread"><h3>Latest admin actions</h3><button class="link" onclick={() => go('history')}>All</button></div>
      {#if !dash.recent.length}<p class="muted">Nothing yet.</p>{/if}
      <ul class="small">
        {#each dash.recent as a (a.id)}
          <li class="act"><span><strong>{a.admin_name}</strong> → {a.target_name ?? '?'}: {a.detail}</span><span class="muted">{when(a.created_at)}</span></li>
        {/each}
      </ul>
    </section>
  </div>
{/if}

<style>
  h3, p { margin: 0; }
  ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-1); }
  .tiles { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: var(--s-3); }
  .tile { background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-3); padding: var(--s-3) var(--s-4); display: flex; flex-direction: column; }
  .n { font-size: var(--fs-6); font-weight: 700; font-variant-numeric: tabular-nums; }
  .l { color: var(--muted); font-size: var(--fs-2); }
  .cols { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-3); align-items: start; }
  .go { width: 100%; display: flex; gap: var(--s-2); align-items: center; text-align: left; }
  .mark { color: var(--accent); }
  .arr, .end { margin-left: auto; }
  .panel > * + * { margin-top: var(--s-3); }
  .acts { display: flex; flex-direction: column; gap: var(--s-2); }
  .acts > button { margin: 0; }
  .act { display: flex; justify-content: space-between; gap: var(--s-3); border-bottom: 1px solid var(--line); padding-bottom: var(--s-1); }
  .act .muted { white-space: nowrap; }
  @container (min-width: 720px) { .cols { grid-template-columns: minmax(0, 3fr) minmax(0, 2fr); } .cols:last-child { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @container (max-width: 559px) { .tiles { grid-template-columns: repeat(2, minmax(0, 1fr)); } .act { flex-direction: column; gap: 0; } }
</style>
