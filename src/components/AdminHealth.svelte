<script lang="ts">
  // v0.39.7 admin: is the work in the background running (the minute, trade, the fronts), does a part of it fail, and how
  // full is the database. The free plan of the host ends at 500 MB, so the warning comes long before.
  import { onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { fmtDur } from '../lib/i18n/index.svelte';

  type Part = { part: string; ran_at: string; ms: number; ok_at: string | null; fails: number; error: string | null; failed_at: string | null; late: boolean };
  type Health = { now: string; size: number; size_warn: number; parts: Part[]; big: { table: string; bytes: number }[] };

  let h = $state<Health | null>(null);
  async function load() {
    const { data } = await supabase.rpc('admin_health');   // a server without it: no block, and no complaint
    h = (data as Health | null) ?? null;
  }
  onMount(load);

  const mb = (n: number) => `${Math.round(n / 1048576).toLocaleString()} MB`;
  const ago = (iso: string) => fmtDur(Math.max(0, Math.round((new Date(h!.now).getTime() - new Date(iso).getTime()) / 1000)));
  const minute = $derived(h?.parts.find((p) => p.part === 'minute'));
  const failing = $derived(h?.parts.filter((p) => p.fails > 0) ?? []);
  const late = $derived(h?.parts.filter((p) => p.late) ?? []);
  const full = $derived(!!h && h.size > h.size_warn);
</script>

{#if h}
  <div class="tool stack">
    <div class="spread"><h3>Background work</h3><button class="link" onclick={load}>Refresh</button></div>
    {#if !minute}
      <p class="bad small">⚠ The background work has not run yet. Is the job tv-minute there?</p>
    {:else}
      <p class="small" class:bad={minute.late} class:good={!minute.late && !failing.length}>
        {minute.late ? '⚠' : '✓'} Last run {ago(minute.ran_at)} ago, it took {(minute.ms / 1000).toFixed(1)} s.
      </p>
    {/if}
    {#each late.filter((p) => p.part !== 'minute' && !minute?.late) as p (p.part)}
      <p class="bad small">⚠ {p.part}: last run {ago(p.ran_at)} ago.</p>
    {/each}
    {#each failing as p (p.part)}
      <p class="bad small">⚠ {p.part}: failed {p.fails}× in a row. <code>{p.error ?? ''}</code></p>
    {/each}
    <p class="small" class:bad={full} class:muted={!full}>
      {full ? '⚠' : ''} The database holds {mb(h.size)}{full ? `, more than ${mb(h.size_warn)}. The free plan stops at 500 MB.` : '.'}
      <span class="muted">{h.big.map((t) => `${t.table} ${mb(t.bytes)}`).join(' · ')}</span>
    </p>
  </div>
{/if}

<style>
  p { margin: 0; }
  code { overflow-wrap: anywhere; }
</style>
