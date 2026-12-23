<script lang="ts">
  // v0.37.3: the lines of a guest book. The owner and the writer can take a line out, everybody else can report it.
  import ReportLine from './ReportLine.svelte';
  import { modDelete } from '../lib/chat.svelte';
  import { game } from '../lib/game.svelte';
  import { dateLocale } from '../lib/i18n/index.svelte';
  import { unsignBook, type BookLine } from '../lib/homes.svelte';
  let { lines, owner = false, onchange }: { lines: BookLine[]; /** it is the hero's own book */ owner?: boolean; onchange?: () => void } = $props();
  let picked = $state<number | null>(null);
  const day = (iso: string) => new Date(iso).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'short' });
  async function out(id: number) { picked = null; await unsignBook(id); onchange?.(); }
  async function del(id: number) { if ((await modDelete('book', id)).ok) { picked = null; onchange?.(); } }
</script>

<div class="book">
  {#each lines as b (b.id)}
    <div class="ln">
      <div class="tx"><strong>{b.author}</strong> <span class="small muted">{day(b.at)}</span><div class="body">{b.body}</div></div>
      {#if owner || b.mine}<button class="small" disabled={game.busy} title="Take this line out of the book" aria-label="Take this line out of the book" onclick={() => void out(b.id)}>×</button>{/if}
      {#if !b.mine}<button class="small" title="Report this line" aria-label="Report this line" aria-expanded={picked === b.id} onclick={() => (picked = picked === b.id ? null : b.id)}>🚩</button>{/if}
    </div>
    {#if picked === b.id}
      <div class="acts stack"><ReportLine channel="book" id={b.id} ondone={() => (picked = null)} />
        {#if game.isAdmin}<div class="row"><button class="small" onclick={() => void del(b.id)}>🗑 Delete line</button></div>{/if}</div>
    {/if}
  {/each}
</div>

<style>
  .book { max-height: 22rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 8px; background: color-mix(in srgb, #b99a5a 7%, var(--panel)); }
  .ln { display: flex; align-items: flex-start; gap: 0.4rem; padding: 0.4rem 0.55rem; border-bottom: 1px solid var(--line); }
  .ln:last-child { border-bottom: none; }
  .tx { flex: 1; min-width: 0; overflow-wrap: anywhere; }
  .body { font-style: italic; }
  .ln button { min-height: 32px; min-width: 32px; padding: 0 0.5rem; }
  .acts { --gap: 0.4rem; padding: 0.4rem 0.55rem 0.55rem; border-bottom: 1px solid var(--line); }
</style>
