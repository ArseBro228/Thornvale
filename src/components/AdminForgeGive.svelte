<script lang="ts">
  import { __t } from '../lib/i18n/index.svelte';
  // v0.44.3: giving a design of the Free Forge to heroes, and taking it back.
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import type { ForgeDesign, ForgeHolder } from '../lib/adminforge';
  import { adminCall, game, refresh, toast } from '../lib/game.svelte';
  import { className, type ClassId } from '../lib/types';

  let { design, hero = null, online = null, heroes = null, onchange }: {
    design: ForgeDesign; hero?: { id: string; name: string } | null; online?: number | null; heroes?: number | null; onchange: (d: ForgeDesign) => void;
  } = $props();

  type Found = { id: string; name: string; level: number; class: ClassId | null };
  type Change = { heroes: number; copies: number; design: ForgeDesign };

  let mode = $state<'heroes' | 'online' | 'all'>('heroes');
  // svelte-ignore state_referenced_locally
  let chosen = $state<{ id: string; name: string }[]>(hero ? [hero] : []);
  let query = $state('');
  let found = $state<Found[] | null>(null);
  let count = $state(1);
  let note = $state('');
  let holders = $state<ForgeHolder[] | null>(null);
  $effect(() => {
    const h = hero;
    if (h && !chosen.some((c) => c.id === h.id)) chosen = [...chosen, h];
  });

  async function loadHolders() {
    holders = (await adminCall<ForgeHolder[]>('admin_forge_holders', { p_design: design.id })) ?? [];
  }
  onMount(() => void loadHolders());

  async function search() {
    found = (await adminCall<Found[]>('admin_find2', { p_query: query.trim(), p_filter: '' })) ?? [];
  }
  const add = (f: Found) => { if (!chosen.some((c) => c.id === f.id)) chosen = [...chosen, { id: f.id, name: f.name }]; };
  const drop = (id: string) => (chosen = chosen.filter((c) => c.id !== id));
  const mine = (ids: string[]) => ids.includes(game.me?.character.id ?? '');

  const inAll = (n: number | null) => (n === null ? '' : ` (${n})`);
  const whom = $derived(mode === 'online' ? __t('everyone online{0}', [inAll(online)]) : mode === 'all' ? __t('every hero{0}', [inAll(heroes)])
    : chosen.length === 1 ? chosen[0].name : __t('{0} heroes', [chosen.length]));
  const left = $derived(design.max_copies === null ? null : Math.max(0, design.max_copies - design.made));
  const can = $derived(!design.retired && count >= 1 && count <= 20 && (mode !== 'heroes' || chosen.length > 0) && left !== 0);

  async function give() {
    if (!can) return;
    if (mode !== 'heroes' && !await confirm(`Give ${count} × ${design.item.name} to ${whom}?`)) return;
    const ids = mode === 'heroes' ? chosen.map((c) => c.id) : null;
    const to = whom;
    const r = await adminCall<Change>('admin_forge_give', { p_design: design.id, p_heroes: ids, p_group: ids ? null : mode, p_count: count, p_note: note.trim() || null });
    if (!r) return;
    toast(__t('Given to {0}.', [r.heroes === 1 && ids ? to : __t('{0} heroes', [r.heroes])]));
    if (!ids || mine(ids)) void refresh();
    onchange(r.design);
    chosen = [];
    found = null;
    query = '';
    note = '';
    await loadHolders();
  }

  async function take(h: ForgeHolder | null) {
    const who = h ? h.name : 'everyone who has one';
    if (!await confirm(`Take ${design.item.name} back from ${who}? Their copies are deleted.`)) return;
    const r = await adminCall<Change>('admin_forge_take', { p_design: design.id, p_char: h?.id ?? null });
    if (!r) return;
    toast(`Took back ${r.copies}.`);
    if (!h || mine([h.id])) void refresh();
    onchange(r.design);
    await loadHolders();
  }
</script>

<div class="panel stack">
  <h3>Give it</h3>
  {#if design.retired}
    <p class="muted">This design is put away. Bring it back to give it.</p>
  {:else}
    <div class="row" role="group" aria-label="Who gets it">
      <button class="chip" class:on={mode === 'heroes'} aria-pressed={mode === 'heroes'} onclick={() => (mode = 'heroes')}>Chosen heroes</button>
      <button class="chip" class:on={mode === 'online'} aria-pressed={mode === 'online'} onclick={() => (mode = 'online')}>Everyone online</button>
      <button class="chip" class:on={mode === 'all'} aria-pressed={mode === 'all'} onclick={() => (mode = 'all')}>Everyone</button>
    </div>
    {#if mode === 'heroes'}
      {#if chosen.length}
        <div class="row">
          {#each chosen as c (c.id)}<span class="pill">{c.name} <button class="link" aria-label="Remove {c.name}" onclick={() => drop(c.id)}>×</button></span>{/each}
        </div>
      {/if}
      <form class="row" onsubmit={(e) => { e.preventDefault(); void search(); }}>
        <input type="search" placeholder="Hero name" bind:value={query} style="flex:1;min-width:10rem" />
        <button type="submit" disabled={game.busy}>Find</button>
      </form>
      {#if found}
        {#if !found.length}<p class="muted small">No heroes found.</p>
        {:else}
          <ul class="found">
            {#each found as f (f.id)}
              <li class="spread">
                <span>{f.name} <span class="muted small">Lv {f.level} {className(f.class)}</span></span>
                <button class="tiny" disabled={chosen.some((c) => c.id === f.id)} onclick={() => add(f)}>{chosen.some((c) => c.id === f.id) ? 'Added' : 'Add'}</button>
              </li>
            {/each}
          </ul>
        {/if}
      {/if}
    {/if}
    <div class="row">
      <label class="field">Copies each <input type="number" min="1" max="20" bind:value={count} style="width:5rem" /></label>
      <label class="field grow">A note in their journal (optional) <input type="text" maxlength="200" bind:value={note} placeholder="For the first winter" /></label>
    </div>
    {#if left !== null}<p class="muted small">{left} of {design.max_copies} left to make.</p>{/if}
    <div><button class="primary" disabled={game.busy || !can} onclick={give}>{mode === 'heroes' && !chosen.length ? 'Give' : `Give to ${whom}`}</button></div>
  {/if}
</div>

<div class="panel stack">
  <div class="spread">
    <h3>Who has it{holders?.length ? ` (${holders.length})` : ''}</h3>
    {#if holders && holders.length > 1}<button class="link" disabled={game.busy} onclick={() => take(null)}>Take back from all</button>{/if}
  </div>
  {#if !holders}<p class="muted small">Loading…</p>
  {:else if !holders.length}<p class="muted small">Nobody yet.</p>
  {:else}
    <ul class="held">
      {#each holders as h (h.id)}
        <li class="spread">
          <span class="who">
            {#if h.online}<span class="dot" title="Online"></span>{/if}<strong>{h.name}</strong>
            <span class="muted small">Lv {h.level}{h.copies > 1 ? ` · ${h.copies} copies` : ''}{h.worn ? ' · worn' : ''}{h.away ? ' · put away' : ''}</span>
          </span>
          <button class="tiny" disabled={game.busy} onclick={() => take(h)}>Take back</button>
        </li>
      {/each}
    </ul>
  {/if}
</div>

<style>
  .stack > * + * { margin-top: var(--s-3); }   /* over the margin resets below */
  h3, p { margin: 0; }
  ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: var(--s-1); }
  .found li, .held li { align-items: center; border-bottom: 1px solid var(--line); padding-bottom: var(--s-1); }
  .pill { display: inline-flex; gap: var(--s-1); align-items: center; border: 1px solid var(--accent); border-radius: 999px; padding: 0.1rem 0.6rem; }
  .field { display: flex; flex-direction: column; gap: 0.2rem; font-size: var(--fs-1); color: var(--muted); }
  .grow { flex: 1; min-width: 12rem; }
  .grow input { width: 100%; box-sizing: border-box; }
  .who { display: inline-flex; gap: var(--s-2); align-items: baseline; flex-wrap: wrap; }
  .dot { width: 0.5rem; height: 0.5rem; border-radius: 50%; background: var(--good); align-self: center; }
</style>
