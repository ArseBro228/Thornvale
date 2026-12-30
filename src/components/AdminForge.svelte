<script lang="ts">
  // v0.44.3: the Free Forge: the designs the admins have made, and one of them open beside the list.
  import { onMount, untrack } from 'svelte';
  import AdminForgeEdit from './AdminForgeEdit.svelte';
  import AdminForgeGive from './AdminForgeGive.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { entryOf, type ForgeDesign } from '../lib/adminforge';
  import { loadAdminItems } from '../lib/adminitems.svelte';
  import { adminCall, game, toast } from '../lib/game.svelte';
  import { rarityName, SLOT_LABEL } from '../lib/types';

  let { start = null, online = null, heroes = null }: {
    /** How the panel came here: for a new design, or to give something to one hero. */
    start?: { make?: boolean; hero?: { id: string; name: string } } | null;
    online?: number | null; heroes?: number | null;
  } = $props();

  let designs = $state<ForgeDesign[] | null>(null);
  let failed = $state(false);
  let openId = $state<number | null>(null);
  let editing = $state<ForgeDesign | 'new' | null>(null);
  let forHero = $state<{ id: string; name: string } | null>(null);
  const current = $derived(designs?.find((d) => d.id === openId) ?? null);

  async function load() {
    failed = false;
    const r = await adminCall<ForgeDesign[]>('admin_forge_list');
    if (r) designs = r; else failed = true;
  }
  onMount(() => void load());

  function make() {
    editing = 'new';
    void loadAdminItems();
  }
  function change(d: ForgeDesign) {
    editing = d;
    void loadAdminItems();
  }
  $effect(() => {
    const s = start;
    if (!s) return;
    untrack(() => {
      forHero = s.hero ?? null;
      if (s.make) make(); else editing = null;
    });
  });

  function put(d: ForgeDesign) {
    designs = designs?.some((x) => x.id === d.id) ? designs.map((x) => (x.id === d.id ? d : x)) : [d, ...(designs ?? [])];
  }
  function saved(d: ForgeDesign) {
    put(d);
    openId = d.id;
    editing = null;
  }

  async function retire(d: ForgeDesign) {
    const r = await adminCall<ForgeDesign>('admin_forge_retire', { p_design: d.id, p_retired: !d.retired });
    if (r) put(r);
  }
  async function remove(d: ForgeDesign) {
    if (!await confirm(`Delete the design of ${d.item.name} for good?`)) return;
    if ((await adminCall('admin_forge_delete', { p_design: d.id })) === null) return;
    designs = designs?.filter((x) => x.id !== d.id) ?? null;
    openId = null;
    toast('Design deleted.');
  }
</script>

<div class="stack">
  <div class="panel spread top">
    <div class="grow">
      <h3>Free Forge</h3>
      <p class="muted small">Items that exist nowhere else. You choose their numbers and their look and give them to players. It costs nothing.</p>
    </div>
    {#if !editing}<button class="primary" onclick={make}>✦ New design</button>{/if}
  </div>

  {#if editing}
    {#key editing}<AdminForgeEdit design={editing === 'new' ? null : editing} onsaved={saved} oncancel={() => (editing = null)} />{/key}
  {:else}
    {#if forHero}
      <div class="panel spread note">
        <span>Choose a design to give to <strong>{forHero.name}</strong>, or make a new one.</span>
        <button class="link" onclick={() => (forHero = null)}>Cancel</button>
      </div>
    {/if}
    <div class="duo" class:open={!!current}>
      <div class="designs">
        {#if failed}
          <p class="muted">The designs could not be read.</p><button onclick={load}>Try again</button>
        {:else if !designs}
          <p class="muted">Loading…</p>
        {:else if !designs.length}
          <div class="panel empty">
            <p>No designs yet.</p>
            <p class="muted small">Start from any weapon, armor or jewel of the game, give it a name of its own and hand it to whoever earned it.</p>
            <button class="primary" onclick={make}>✦ New design</button>
          </div>
        {:else}
          <ul>
            {#each designs as d (d.id)}
              <li>
                <button class="card" class:on={d.id === openId} class:away={d.retired} aria-pressed={d.id === openId} onclick={() => (openId = d.id)}>
                  <ItemIcon of={d.item} size={44} />
                  <span class="text">
                    <strong class={d.item.rarity}>{d.item.name}</strong>
                    <span class="muted small">{rarityName(d.item.rarity)} · {SLOT_LABEL[d.item.slot] ?? d.item.slot}</span>
                    <span class="muted small">
                      {#if d.retired}Put away ·{' '}{/if}{d.holders === 0 ? 'Nobody has one' : d.holders === 1 ? '1 hero has it' : `${d.holders} heroes have it`}{d.max_copies ? ` · ${d.made}/${d.max_copies} made` : ''}
                    </span>
                  </span>
                </button>
              </li>
            {/each}
          </ul>
        {/if}
      </div>

      {#if current}
        {#key current.id}
          <div class="stack detail">
            <div class="panel stack">
              <button class="link back" onclick={() => (openId = null)}>← All designs</button>
              <ItemDetails entry={entryOf(current, game.weaponTypes, -current.id)} compare={false} />
              <div class="row">
                <button disabled={game.busy} onclick={() => change(current)}>Change</button>
                <button disabled={game.busy} onclick={() => retire(current)}>{current.retired ? 'Bring back' : 'Put away'}</button>
                <button disabled={game.busy || current.holders > 0} title={current.holders > 0 ? 'Take its copies back first' : ''} onclick={() => remove(current)}>Delete</button>
              </div>
              <p class="muted small">Built on {current.base_name}. Made by {current.created_by}.</p>
            </div>
            <AdminForgeGive design={current} hero={forHero} {online} {heroes} onchange={put} />
          </div>
        {/key}
      {/if}
    </div>
  {/if}
</div>

<style>
  .stack > * + * { margin-top: var(--s-3); }   /* over the margin resets below */
  h3, p { margin: 0; }
  .top { align-items: center; gap: var(--s-3); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .note { align-items: center; border-color: var(--accent); }
  .duo { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-4); align-items: start; }
  ul { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(14rem, 1fr)); gap: var(--s-2); }
  .card { width: 100%; height: 100%; display: flex; gap: var(--s-2); text-align: left; align-items: center; padding: var(--s-2); }
  .card.on { border-color: var(--accent); }
  .card.away { opacity: 0.6; }
  .text { display: flex; flex-direction: column; min-width: 0; }
  .empty { display: flex; flex-direction: column; gap: var(--s-2); align-items: flex-start; }
  .back { align-self: flex-start; }
  @container (min-width: 720px) {
    .duo.open { grid-template-columns: minmax(14rem, 17rem) minmax(0, 1fr); }
    .duo.open ul { grid-template-columns: minmax(0, 1fr); }
    .back { display: none; }
  }
  @container (max-width: 719px) { .duo.open .designs { display: none; } }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); } .secret { color: var(--secret); }
</style>
