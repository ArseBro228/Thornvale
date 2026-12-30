<script lang="ts">
  // The hero's journal. v0.40.0: news (sales, work, loans, levels...) can be read without the fights and finds between them.
  import { untrack } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { ago } from '../lib/ago';
  import Tabs from './Tabs.svelte';

  type Line = { id: number; kind: string; body: string; created_at: string };
  let show = $state<'all' | 'news'>('all');
  let news = $state<Line[] | null>(null);
  const newest = $derived(game.me?.log[0]?.id ?? 0);
  async function load() {
    const hero = game.me?.character.id;
    if (!hero) return;
    // The hero by name: the rows are closed to others anyway, but without it the server looks through everybody's journal to find them.
    const { data, error } = await supabase.from('adventure_log').select('id, kind, body, created_at').eq('character_id', hero).not('kind', 'in', '(win,loss,loot)').order('created_at', { ascending: false }).order('id', { ascending: false }).limit(50);
    if (!error) news = data as Line[];
  }
  $effect(() => { void newest; if (show === 'news') untrack(() => void load()); });
  const lines = $derived(show === 'news' ? news : (game.me?.log.slice(0, 30) as Line[] | undefined) ?? []);
</script>

<Tabs label="Journal" value={show} onpick={(v) => (show = v as typeof show)} tabs={[{ id: 'all', label: 'Everything' }, { id: 'news', label: 'News' }]} />
{#if lines === null}<p class="small muted">Loading…</p>
{:else}<ul class="log">{#each lines as l (l.id)}<li class={l.kind}>{l.body}{#if show === 'news'}<span class="muted small">{' '}· {ago(l.created_at)}</span>{/if}</li>{/each}</ul>{/if}

<style>
  .log { list-style: none; padding: 0; margin: 0; font-size: 0.85rem; }
  .log li { padding: 0.2rem 0; border-bottom: 1px solid #2e2922; }
  .log li.loss, .log li.debt { color: var(--bad-text); }
  .log li.loot, .log li.trade { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
</style>
