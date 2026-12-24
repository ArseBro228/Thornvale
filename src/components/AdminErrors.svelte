<script lang="ts">
  // v0.39.8 admin: the crashes the players' browsers told the server (lib/report.ts, migration 0306), by version of the game,
  // the newest first. A tap on one shows where in the code it happened.
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { adminCall, game } from '../lib/game.svelte';
  import { dateLocale, plural } from '../lib/i18n/index.svelte';
  import { older } from '../lib/versions';

  type Trouble = { fp: string; version: string; kind: string; message: string; stack: string; place: string; ua: string; lang: string; n: number; first_at: string; last_at: string; hero: string | null };
  let list = $state.raw<Trouble[] | null>(null);
  let open = $state<string | null>(null);

  async function load() { list = (await adminCall<Trouble[]>('admin_errors')) ?? list; }
  onMount(load);

  const versions = $derived([...new Set((list ?? []).map((e) => e.version))].sort((a, b) => (older(a, b) ? 1 : -1))
    .map((v) => { const l = list!.filter((e) => e.version === v); return { v, l, n: l.reduce((a, e) => a + e.n, 0) }; }));
  const when = (iso: string) => new Date(iso).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' });
  async function clear(args: Record<string, unknown>, ask: string) {
    if (await confirm(ask) && (await adminCall<number>('admin_errors_clear', args)) !== null) await load();
  }
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Errors<Info>Crashes in the players' browsers. The same trouble is one line for each version, with how often it came. What players type, e-mail addresses and logins are never sent. A line goes 30 days after it was last seen.</Info></h3>
    <span class="row">
      <button class="small" disabled={game.busy} onclick={() => void load()}>↻ Refresh</button>
      {#if list?.length}<button class="small" disabled={game.busy} onclick={() => void clear({}, 'Clear all errors?')}>Clear all</button>{/if}
    </span>
  </div>
  {#if !list}
    <p class="muted small">Loading…</p>
  {:else if !list.length}
    <p class="muted small">No errors. All quiet.</p>
  {/if}
  {#each versions as g (g.v)}
    <section>
      <div class="head">
        <strong>v{g.v}{#if g.v === __APP_VERSION__}{' '}<span class="muted small">(this version)</span>{/if}</strong>
        <span class="row"><span class="muted small">{plural(g.l.length, 'error', 'errors')}, {g.n}×</span>
          <button class="small" disabled={game.busy} onclick={() => void clear({ p_version: g.v }, `Clear the errors of v${g.v}?`)}>Clear</button></span>
      </div>
      <ul>
        {#each g.l as e (e.fp)}
          {@const on = open === e.fp + e.version}
          <li>
            <button class="err" aria-expanded={on} onclick={() => (open = on ? null : e.fp + e.version)}>
              <span class="n" title="How often">{e.n}×</span>
              <span class="m"><span data-noi18n>{e.message || e.kind}</span>
                <span class="muted small">{e.kind}{#if e.place}{' · '}{e.place}{/if} · {when(e.last_at)}{#if e.hero}{' · '}{e.hero}{/if}</span></span>
              <span aria-hidden="true">{on ? '▴' : '▾'}</span>
            </button>
            {#if on}
              <pre data-noi18n>{e.stack || '-'}</pre>
              <div class="spread small muted"><span>{e.ua} · {e.lang} · first seen {when(e.first_at)}</span>
                <button class="small" disabled={game.busy} onclick={() => void clear({ p_version: e.version, p_fp: e.fp }, 'Clear this error?')}>Clear</button></div>
            {/if}
          </li>
        {/each}
      </ul>
    </section>
  {/each}
</div>

<style>
  h3 { margin: 0; }
  .row { display: inline-flex; gap: 0.4rem; align-items: center; }
  .head { display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 0.3rem 0.8rem; border-bottom: 1px solid var(--line); padding-bottom: 0.3rem; }
  ul { list-style: none; margin: 0; padding: 0; }
  li { border-bottom: 1px solid var(--line); padding: 0.3rem 0; }
  .err { all: unset; box-sizing: border-box; display: flex; gap: 0.6rem; align-items: flex-start; width: 100%; cursor: pointer; padding: 0.25rem 0; }
  .err:focus-visible { outline: 2px solid var(--accent); }
  .n { flex: none; min-width: 2.6rem; color: var(--accent); font-weight: 600; }
  .m { flex: 1; min-width: 0; display: flex; flex-direction: column; overflow-wrap: anywhere; }
  pre { margin: 0.3rem 0; padding: 0.5rem; max-height: 16rem; overflow: auto; font-size: 0.78rem; background: var(--panel-2); border-radius: 6px; white-space: pre-wrap; overflow-wrap: anywhere; }
</style>
