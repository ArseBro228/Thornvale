<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  // v0.7.9: admin tools for the newer hero systems: resources and essences, consumables, runes,
  // proficiencies, teleport, mana and horse training. Grants are not capped (admins test with them).
  import { onMount } from 'svelte';
  import { dateLocale } from '../lib/i18n/index.svelte';
  import { supabase } from '../lib/supabase';
  import { keptQuery } from '../lib/contentcache';
  import { adminCall, game } from '../lib/game.svelte';
  import { className, type ClassId } from '../lib/types';

  // v0.34.0: `part` picks what to show: things to give, or what to change on the hero.
  let { charId, part }: { charId: string; part: 'give' | 'hero' } = $props();

  interface Named { id: string; name: string; kind?: string; tier?: number; city?: boolean }
  interface More {
    location: string | null;
    location_name: string | null;
    seen_at: string | null;
    mana: number;
    guild: { id: string; name: string; tag: string; rank: string } | null;
    resources: { id: string; name: string; kind: string; tier: number; qty: number }[];
    consumables: { id: string; name: string; qty: number }[];
    runes: { id: number; kind: string; name: string; glyph: string; rank: number; refine: number; socketed_in: number | null }[];
    horses: { id: number; name: string; equipped: boolean; train: Record<string, number> }[];
    profs: { id: string; name: string; kind: string; xp: number; level: number }[];
    /** v0.35.7: the classes on no list, and which of them this hero has found (none on an older server). */
    hidden?: string[];
    secrets?: string[];
  }

  let more = $state<More | null>(null);
  // v0.42.9: resources and places are in the game already, and the other two lists are kept on the device: all four used to
  // be read from the server again with every hero and every switch between Give and Change.
  const resources = $derived<Named[]>(Object.values(game.resources).sort((a, b) => a.kind.localeCompare(b.kind) || a.tier - b.tier || a.sort - b.sort));
  const zones = $derived<Named[]>([...game.zones].sort((a, b) => a.name.localeCompare(b.name)));
  let consumables = $state<Named[]>([]);
  let runeKinds = $state<Named[]>([]);

  let resId = $state('');
  let resQty = $state(10);
  let conId = $state('');
  let conQty = $state(10);
  let runeKind = $state('');
  let runeRank = $state(1);
  let runeRefine = $state(0);
  let runeCount = $state(1);
  let zoneId = $state('hearthmoor');
  let zoneFilter = $state('');
  let profEdit = $state<Record<string, number>>({});
  let horseEdit = $state<Record<number, { gait: number; bags: number; barding: number }>>({});

  let resQ = $state('');
  let conQ = $state('');
  const resGroups = $derived.by(() => {
    const q = resQ.trim().toLowerCase();
    const list = resources.filter((r) => !q || r.name.toLowerCase().includes(q) || (r.kind ?? '').includes(q) || `t${r.tier}` === q);
    return [...new Set(list.map((r) => r.kind!))].map((k) => ({ kind: k, list: list.filter((r) => r.kind === k) }));
  });
  const conList = $derived(consumables.filter((c) => !conQ.trim() || c.name.toLowerCase().includes(conQ.trim().toLowerCase())));
  // v0.13.1: keep the pick on something the search still shows.
  $effect(() => { const f = resGroups[0]?.list[0]; if (f && !resGroups.some((g) => g.list.some((r) => r.id === resId))) resId = f.id; });
  $effect(() => { if (conList[0] && !conList.some((c) => c.id === conId)) conId = conList[0].id; });
  const zoneList = $derived(
    zones.filter((z) => !zoneFilter || z.name.toLowerCase().includes(zoneFilter.toLowerCase())).slice(0, 200),
  );

  onMount(async () => {
    const [c, k] = await Promise.all([
      keptQuery<Named>('admin_consumables', 'consumables', () => supabase.from('consumables').select('id,name').not('id', 'like', '%~%').order('sort')),
      keptQuery<Named>('admin_rune_kinds', 'rune_kinds', () => supabase.from('rune_kinds').select('id,name').order('sort')),
    ]);
    consumables = c ?? [];
    runeKinds = k ?? [];
    conId ||= consumables[0]?.id ?? '';
    runeKind ||= runeKinds[0]?.id ?? '';
  });

  async function load() {
    more = await adminCall<More>('admin_hero_more', { p_char: charId });
    if (!more) return;
    profEdit = Object.fromEntries(more.profs.map((p) => [p.id, p.level]));
    horseEdit = Object.fromEntries(
      more.horses.map((h) => [h.id, { gait: h.train?.gait ?? 0, bags: h.train?.bags ?? 0, barding: h.train?.barding ?? 0 }]),
    );
  }
  $effect(() => {
    void charId;
    void load();
  });

  async function run(fn: string, args: Record<string, unknown>, ok: string) {
    const r = await adminCall(fn, { p_char: charId, ...args }, ok);
    if (r !== null) await load();
  }
  const nameOf = (list: Named[], id: string) => list.find((x) => x.id === id)?.name ?? id;
</script>

{#if more}
  <p class="small muted">
    At <strong>{more.location_name ?? more.location ?? '?'}</strong> · {more.mana} mana
    {#if more.guild}· guild [{more.guild.tag}] {more.guild.name} ({more.guild.rank}){/if}
    {#if more.seen_at}· last seen {new Date(more.seen_at).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' })}{/if}
  </p>

  <div class="grid">
    {#if part === 'give'}
    <div class="tool stack">
      <h3>Resources and essences</h3>
      <input type="search" placeholder="Search: name, kind (ore, herb...) or T5" bind:value={resQ} />
      <div class="row">
        <select bind:value={resId} style="flex:1;min-width:10rem">
          {#each resGroups as g (g.kind)}
            <optgroup label={g.kind}>
              {#each g.list as r (r.id)}<option value={r.id}>{r.name} (T{r.tier})</option>{/each}
            </optgroup>
          {/each}
        </select>
        <input type="number" bind:value={resQty} />
      </div>
      <div class="row">
        <button disabled={game.busy} onclick={() => run('admin_give_resource', { p_res: resId, p_qty: resQty }, `Gave ${resQty} ${nameOf(resources, resId)}.`)}>Give</button>
        <button disabled={game.busy} onclick={() => run('admin_give_resource', { p_res: resId, p_qty: -Math.abs(resQty) }, `Took ${Math.abs(resQty)} ${nameOf(resources, resId)}.`)}>Take</button>
      </div>
      {#if more.resources.length}
        <p class="small muted">{more.resources.map((r) => `${r.name} ${r.qty}`).join(' · ')}</p>
      {:else}<p class="small muted">No resources.</p>{/if}
    </div>

    <div class="tool stack">
      <h3>Medicine, potions, other</h3>
      <input type="search" placeholder="Search" bind:value={conQ} />
      <div class="row">
        <select bind:value={conId} style="flex:1;min-width:10rem">
          {#each conList as c (c.id)}<option value={c.id}>{c.name}</option>{/each}
        </select>
        <input type="number" bind:value={conQty} />
      </div>
      <div class="row">
        <button disabled={game.busy} onclick={() => run('admin_give_consumable', { p_id: conId, p_qty: conQty }, `Gave ${conQty} ${nameOf(consumables, conId)}.`)}>Give</button>
        <button disabled={game.busy} onclick={() => run('admin_give_consumable', { p_id: conId, p_qty: -Math.abs(conQty) }, `Took ${Math.abs(conQty)} ${nameOf(consumables, conId)}.`)}>Take</button>
      </div>
      <p class="small muted">Not limited by the belt.</p>
      {#if more.consumables.length}
        <p class="small muted">{more.consumables.map((c) => `${c.name} ${c.qty}`).join(' · ')}</p>
      {/if}
    </div>

    <div class="tool stack">
      <h3>Runes</h3>
      <div class="row">
        <select bind:value={runeKind} style="flex:1">
          {#each runeKinds as k (k.id)}<option value={k.id}>{k.name}</option>{/each}
        </select>
        <label class="small">Rank <input type="number" min="1" max="10" bind:value={runeRank} style="width:4rem" /></label>
      </div>
      <div class="row">
        <label class="small">Refine <input type="number" min="0" bind:value={runeRefine} style="width:5rem" /></label>
        <label class="small">Count <input type="number" min="1" max="50" bind:value={runeCount} style="width:4rem" /></label>
        <button disabled={game.busy} onclick={() => run('admin_give_rune', { p_kind: runeKind, p_rank: runeRank, p_refine: runeRefine, p_count: runeCount }, `Gave ${runeCount} rune(s).`)}>Give</button>
      </div>
      <ul class="list small">
        {#each more.runes as r (r.id)}
          <li class="spread">
            <span>{r.glyph} {r.name} rank {r.rank}{r.refine ? ` +${r.refine}` : ''}{r.socketed_in ? ' (socketed)' : ''}</span>
            <button class="link" disabled={game.busy} onclick={async () => await confirm(`Take ${r.name}?`) && run('admin_take_rune', { p_rune: r.id }, 'Rune taken.')}>Take</button>
          </li>
        {/each}
      </ul>
    </div>

    {:else}
    <div class="tool stack">
      <h3>Location and mana</h3>
      <input placeholder="Filter places" bind:value={zoneFilter} />
      <div class="row">
        <select bind:value={zoneId} style="flex:1;min-width:10rem">
          {#each zoneList as z (z.id)}<option value={z.id}>{z.name}{z.city ? ' (city)' : ''}</option>{/each}
        </select>
        <button disabled={game.busy} onclick={() => run('admin_teleport', { p_zone: zoneId }, `Moved to ${nameOf(zones, zoneId)}.`)}>Teleport</button>
      </div>
      <div><button disabled={game.busy} onclick={() => run('admin_fill_mana', {}, 'Mana filled.')}>Fill mana</button></div>
    </div>
    {/if}
  </div>

  {#if part === 'hero' && more.hidden?.length}
    <div class="tool stack">
      <h3>Classes on no list</h3>
      {#each more.hidden as id (id)}
        {@const has = !!more.secrets?.includes(id)}
        <div class="row small">
          <strong>{className(id as ClassId)}</strong> <span class="muted">{has ? 'found' : 'not found'}</span>
          <button disabled={game.busy} onclick={() => run('admin_secret', { p_id: id, p_on: !has }, has ? 'Forgotten.' : 'The crest stands on the tree now.')}>{has ? 'Forget it' : 'Let them know'}</button>
        </div>
      {/each}
      <p class="small muted">The hero sees the crest on the skill tree and can take the class there. It is not told to the others: only a hero who finds a class in play is named as the first.</p>
    </div>
  {/if}

  {#if part === 'hero' && more.horses.length}
    <div class="tool stack">
      <h3>Horse training</h3>
      {#each more.horses as h (h.id)}
        {#if horseEdit[h.id]}
          <div class="row small">
            <strong>{h.name}{h.equipped ? ' (ridden)' : ''}</strong>
            <label>Gait <input type="number" min="0" bind:value={horseEdit[h.id].gait} style="width:4.5rem" /></label>
            <label>Bags <input type="number" min="0" bind:value={horseEdit[h.id].bags} style="width:4.5rem" /></label>
            <label>Barding <input type="number" min="0" bind:value={horseEdit[h.id].barding} style="width:4.5rem" /></label>
            <button disabled={game.busy} onclick={() => run('admin_train_mount', { p_inv: h.id, p_gait: horseEdit[h.id].gait, p_bags: horseEdit[h.id].bags, p_barding: horseEdit[h.id].barding }, 'Training set.')}>Set</button>
          </div>
        {/if}
      {/each}
      <p class="small muted">Give horses with Give item (Mount group).</p>
    </div>
  {/if}

  {#if part === 'hero'}
  <details class="tool">
    <summary><strong>Proficiencies</strong> <span class="muted small">(set any level 0-100)</span></summary>
    <div class="profs">
      {#each more.profs as p (p.id)}
        <label class="small prof">
          <span>{p.name} <span class="muted">({p.level})</span></span>
          <input type="number" min="0" max="100" bind:value={profEdit[p.id]} style="width:4.5rem" />
          <button class="link" disabled={game.busy || profEdit[p.id] === p.level}
                  onclick={() => run('admin_set_prof', { p_prof: p.id, p_level: profEdit[p.id] }, `${p.name} set.`)}>Set</button>
        </label>
      {/each}
    </div>
  </details>
  {/if}
{/if}

<style>
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(260px, 100%), 1fr)); gap: 0.75rem; }
  .tool { border: 1px solid var(--line); border-radius: 10px; padding: 0.75rem; }
  .tool input[type='number'] { width: 6rem; }
  .list { list-style: none; margin: 0; padding: 0; }
  .profs { display: grid; grid-template-columns: repeat(auto-fill, minmax(220px, 1fr)); gap: 0.35rem 0.75rem; margin-top: 0.5rem; }
  .prof { display: flex; gap: 0.4rem; align-items: center; justify-content: space-between; }
  label { display: inline-flex; gap: 0.35rem; align-items: center; }
</style>
