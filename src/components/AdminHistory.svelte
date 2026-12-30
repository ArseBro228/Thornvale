<script lang="ts">
  // v0.44.3: what the admins did, by day, narrowed by kind or by a word.
  import { onMount } from 'svelte';
  import { adminCall } from '../lib/game.svelte';
  import { dateLocale, trObj } from '../lib/i18n/index.svelte';

  interface Action { id: number; admin_name: string; target_name: string | null; action: string; detail: string; created_at: string }

  const KINDS = trObj({ forge: 'Free Forge', items: 'Items', money: 'Gold & XP', heroes: 'Heroes', talk: 'Chat', world: 'World' });
  type Kind = keyof typeof KINDS;
  function kindOf(a: string): Kind {
    if (a.startsWith('forge')) return 'forge';
    if (/^(item|take_item|resource|consumable|rune|mount)/.test(a)) return 'items';
    if (/^(gold|xp|stat_points|proficiency)/.test(a)) return 'money';
    if (/^(chat|report|filter)/.test(a)) return 'talk';
    if (/^(heal|mana|race|side|admin|password|teleport)$/.test(a)) return 'heroes';
    return 'world';
  }

  let rows = $state<Action[] | null>(null);
  let limit = $state(50);
  let kind = $state<Kind | ''>('');
  let q = $state('');
  async function load() {
    rows = (await adminCall<Action[]>('admin_history', { p_limit: limit })) ?? rows ?? [];
  }
  onMount(() => void load());

  const present = $derived((Object.keys(KINDS) as Kind[]).filter((k) => rows?.some((r) => kindOf(r.action) === k)));
  const shown = $derived((rows ?? []).filter((r) => (!kind || kindOf(r.action) === kind) && (!q.trim() || `${r.admin_name} ${r.target_name ?? ''} ${r.detail}`.toLowerCase().includes(q.trim().toLowerCase()))));
  const day = (t: string) => new Date(t).toLocaleDateString(dateLocale(), { weekday: 'long', day: 'numeric', month: 'long' });
  const time = (t: string) => new Date(t).toLocaleTimeString(dateLocale(), { timeStyle: 'short' });
  const days = $derived.by(() => {
    const out: { day: string; rows: Action[] }[] = [];
    for (const r of shown) {
      const d = day(r.created_at);
      if (out.at(-1)?.day !== d) out.push({ day: d, rows: [] });
      out.at(-1)!.rows.push(r);
    }
    return out;
  });
  const more = () => { limit = 200; void load(); };
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Admin history</h3>
    <button class="link" onclick={load}>Refresh</button>
  </div>
  {#if !rows}
    <p class="muted">Loading…</p>
  {:else if !rows.length}
    <p class="muted">Nothing yet.</p>
  {:else}
    <div class="row">
      <button class="chip" class:on={!kind} aria-pressed={!kind} onclick={() => (kind = '')}>All</button>
      {#each present as k (k)}<button class="chip" class:on={kind === k} aria-pressed={kind === k} onclick={() => (kind = k)}>{KINDS[k]}</button>{/each}
      <input type="search" placeholder="Search" bind:value={q} style="flex:1;min-width:9rem" />
    </div>
    {#if !shown.length}<p class="muted">Nothing matches.</p>{/if}
    {#each days as d (d.day)}
      <h4>{d.day}</h4>
      <ul>
        {#each d.rows as r (r.id)}
          <li><span class="muted t">{time(r.created_at)}</span><span><strong>{r.admin_name}</strong> → {r.target_name ?? '?'}: {r.detail}</span></li>
        {/each}
      </ul>
    {/each}
    {#if limit < 200 && rows.length >= limit}<div><button onclick={more}>Show older</button></div>{/if}
  {/if}
</div>

<style>
  .stack > * + * { margin-top: var(--s-3); }   /* over the margin resets below */
  h3, h4 { margin: 0; }
  h4 { font-size: var(--fs-2); color: var(--muted); text-transform: capitalize; margin-top: var(--s-2); }
  ul { list-style: none; margin: 0; padding: 0; }
  li { display: flex; gap: var(--s-3); padding: var(--s-1) 0; border-bottom: 1px solid var(--line); font-size: var(--fs-2); }
  .t { min-width: 3.2rem; font-variant-numeric: tabular-nums; }
</style>
