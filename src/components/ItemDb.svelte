<script lang="ts">
  // v0.14.7: the item database inside the guide. Search every item, material and consumable; each
  // entry says where it comes from and what it is for, with links to the things it mentions.
  import { tierName, TIER_LEVELS } from '../lib/types';
  import Info from './Info.svelte';
  import BrewIcon from './BrewIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { game } from '../lib/game.svelte';
  import { itemdb, loadItemDb, type DbEntry, type DbGroup, type DbLine, type DbPlace } from '../lib/itemdb.svelte';
  import { untrack } from 'svelte';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { ISLE_REGIONS } from '../lib/types';
  import { freeLand, goTo, placeSeconds } from '../lib/nextstep.svelte';
  import { sideName } from '../lib/sides.svelte';
  import { num } from '../lib/num';
  import { wantedOf, type WantOrder } from '../lib/wanted.svelte';

  let { query = '' }: { query?: string } = $props();

  const GROUPS: { id: DbGroup | 'all'; label: string }[] = [
    { id: 'all', label: 'Everything' }, { id: 'material', label: 'Materials' }, { id: 'weapon', label: 'Weapons & shields' },
    { id: 'armor', label: 'Armor & belts' }, { id: 'jewelry', label: 'Jewelry' }, { id: 'bag', label: 'Bags & mounts' },
    { id: 'tool', label: 'Tools & tomes' }, { id: 'ammo', label: 'Ammunition' }, { id: 'consumable', label: 'Consumables' },
  ];
  const SOURCES = [
    { id: '', label: 'Any source' }, { id: '⚒', label: 'Crafted' }, { id: '🏪', label: 'Sold in shops' }, { id: '☠', label: 'Boss drop' },
    { id: '⚔', label: 'Monster drop' }, { id: '📜', label: 'Quest reward' }, { id: 'gather', label: 'Gathered' },
  ];
  // svelte-ignore state_referenced_locally
  let q = $state(query);
  let group = $state<DbGroup | 'all'>('all');
  let tier = $state(0);
  let source = $state('');
  let limit = $state(60);
  let trail = $state<string[]>([]);
  let open = $state<Record<string, boolean>>({});
  const current = $derived(trail.length ? itemdb.byKey[trail[trail.length - 1]] : null);

  $effect(() => {
    if (!itemdb.ready && game.zones.length) void loadItemDb();
  });
  $effect(() => {
    void q; void group; void tier; void source;
    limit = 60;
  });

  // A list of places begins with what this hero can reach: own lands and lands without a crown, the nearest first. The isle is out of
  // reach for good once a hero has sailed. Worked out for the open entry only, and again when the hero stands somewhere else.
  interface Way extends DbPlace { secs: number | null; free: boolean; owner: string | null }
  const c = $derived(game.me?.character);
  const from = $derived(`${c?.location}|${c?.side}|${c?.level}|${game.me?.mount?.id}`);
  const ways = $derived.by(() => {
    void from;
    const out = new Map<DbLine, { ways: Way[]; rest: string[] }>();
    const e = current;
    if (e) untrack(() => {
      const land = new Map(game.zones.map((z) => [z.id, z.region]));
      for (const l of e.sources) {
        const places = (l.more ?? []).filter((m): m is DbPlace => typeof m !== 'string');
        if (!places.length) continue;
        const list = places.filter((m) => !(c?.side && ISLE_REGIONS.has(land.get(m.zone) ?? ''))).map((m): Way => ({ ...m, secs: placeSeconds(m.zone), free: freeLand(land.get(m.zone)),
          owner: game.regions.find((r) => r.id === land.get(m.zone))?.side ?? null }));
        const last = (w: Way) => (w.secs === null ? 2 : w.free ? 0 : 1);
        list.sort((a, b) => last(a) - last(b) || (a.secs ?? 0) - (b.secs ?? 0));
        out.set(l, { ways: list, rest: (l.more ?? []).filter((m): m is string => typeof m === 'string') });
      }
    });
    return out;
  });
  // v0.42.3: who asks for this material right now. One question when its entry opens (kept for five minutes), nothing for gear.
  let asks = $state<{ id: string; list: WantOrder[] }>({ id: '', list: [] });
  $effect(() => {
    const id = current && game.resources[current.id] ? current.id : '';
    if (id && game.me) void wantedOf(id).then((list) => { if (current?.id === id) asks = { id, list }; });
  });
  const stuck = $derived(game.busy || !!c?.action || !!c?.auto_monster || !!game.me?.battle);
  function lead(zone: string) {
    game.guideOpen = false;
    game.wantTab = 'adventure';
    goTo({ zone });
  }

  const words = $derived(q.toLowerCase().split(/\s+/).filter(Boolean));
  const hasSource = (e: DbEntry, s: string) => (s === 'gather' ? e.sources.some((l) => l.gather) : e.sources.some((l) => l.icon === s));
  const found = $derived(
    itemdb.entries.filter((e) =>
      (group === 'all' || e.group === group) && (!tier || e.tier === tier) && (!source || hasSource(e, source)) && words.every((w) => e.search.includes(w))),
  );
  // Names that start with the search come first.
  const shown = $derived.by(() => {
    const w = q.trim().toLowerCase();
    const list = w ? [...found].sort((a, b) => Number(b.name.toLowerCase().startsWith(w)) - Number(a.name.toLowerCase().startsWith(w)) || a.level - b.level || a.name.localeCompare(b.name)) : found;
    return list.slice(0, limit);
  });

  function go(key: string) {
    if (!itemdb.byKey[key]) return;
    trail = [...trail, key];
    open = {};
  }
  function back() {
    trail = trail.slice(0, -1);
    open = {};
  }
  const icon = (e: DbEntry): { kind: string; tint?: string } => {
    if (e.glyph.startsWith('res:')) { const k = e.glyph.slice(4); return { kind: RESOURCE_GLYPH[k] ?? 'ore', tint: resTint({ id: e.id, kind: k }, RESOURCE_TINT) }; }
    if (e.glyph.startsWith('con:')) {
      const k = e.glyph.slice(4);
      return k === 'bomb' ? { kind: 'essence', tint: '#e8814a' } : k === 'mana' ? { kind: 'potion', tint: '#6aa8e8' } : k === 'potion' ? { kind: 'potion', tint: '#e05a5a' } : k === 'other' ? { kind: 'scroll', tint: '#d8c870' } : { kind: 'bandage', tint: '#e07a6a' };
    }
    return { kind: e.glyph };
  };
</script>

{#snippet way(w: Way)}{w.text}{#if w.secs !== null}<span class="far">{' '}· 🚶 {fmtDur(w.secs)}</span>{/if}{#if !w.free && w.owner}{' '}· {sideName(w.owner)}{/if}{/snippet}

{#snippet lines(list: DbLine[], id: string)}
  <ul class="lines">
    {#each list as l, i (i)}
      {@const at = ways.get(l)}
      {@const near = at?.ways[0]}
      <li>
        <span class="ic" aria-hidden="true">{l.icon}</span>
        <div>
          <strong>{l.head}{#if l.gather && at}{' '}({plural(at.ways.length, 'place', 'places')}){/if}.</strong> {l.text}
          {#if near && near.secs !== null}
            <div class="near small">Nearest: {@render way(near)}{#if l.gather && near.zone !== c?.location}{' '}<button class="small" disabled={stuck} onclick={() => lead(near.zone)}>🚶 Take me there</button>{/if}</div>
          {/if}
          {#if at ? at.ways.length + at.rest.length > 1 : l.more?.length}
            {#if open[id + i]}
              <ul class="more">{#if at}{#each at.ways as w, j (j)}<li>{@render way(w)}</li>{/each}{#each at.rest as m, j (j)}<li>{m}</li>{/each}{:else}{#each l.more ?? [] as m, j (j)}<li>{m}</li>{/each}{/if}</ul>
              <button class="link small" onclick={() => (open[id + i] = false)}>Hide the list</button>
            {:else}
              <button class="link small" onclick={() => (open[id + i] = true)}>Show all {at ? at.ways.length + at.rest.length : l.more?.length}</button>
            {/if}
          {/if}
          {#if l.refs?.length}
            <div class="refs">{#each l.refs as r (r.key)}<button class="chip" onclick={() => go(r.key)}>{r.label}</button>{/each}</div>
          {/if}
        </div>
      </li>
    {/each}
  </ul>
{/snippet}

<div class="db">
  {#if itemdb.error}
    <p class="bad">The database could not be loaded: {itemdb.error} <button class="link" onclick={() => loadItemDb(true)}>Try again</button></p>
  {:else if !itemdb.ready}
    <p class="muted">Loading the item database…</p>
  {:else if current}
    {@const ic = icon(current)}
    <div class="row top">
      <button onclick={back}>← {trail.length > 1 ? 'Back' : 'Back to the list'}</button>
      {#if trail.length > 1}<button class="link small" onclick={() => (trail = [])}>Back to the list</button>{/if}
    </div>
    <div class="card">
      <div class="row headrow">
        {#if current.kind === 'consumable'}<BrewIcon k={{ id: current.id }} size={44} />{:else}<ItemIcon of={game.itemBrief[current.id]} kind={ic.kind} tint={ic.tint} rarity={current.rarity} size={56} />{/if}
        <div>
          <h3 class={current.kind === 'item' ? current.rarity : ''}>{current.name}</h3>
          <div class="small muted">{current.sub}</div>
        </div>
      </div>
      {#if current.facts.length}<p class="small">{current.facts.join(' · ')}</p>{/if}
      {#if current.flavor}<p class="small muted"><em>{current.flavor}</em></p>{/if}
      {#if current.kind === 'item' && game.itemBrief[current.id]?.slot !== 'holder'}<p class="small muted">These are the base numbers. A drop or a crafted piece rolls its own quality, rarity and bonus attributes.</p>{/if}
      {#if asks.id === current.id && asks.list.length}
        {@const o = asks.list[0]}
        <p class="small wanted"><strong>{__t('Wanted: {0} at {1} gold in {2}.', [num(o.left), num(o.price), o.city_name])}</strong>{#if asks.list.length > 1}{' '}<span class="muted">{__t('Orders for it: {0}.', [asks.list.length])}</span>{/if}{' '}<span class="muted">{__t('Any auction house and any village board takes it.')}</span></p>
      {/if}
      <h4>Where to get it</h4>
      {@render lines(current.sources, 's')}
      <h4>What it is for</h4>
      {@render lines(current.uses, 'u')}
    </div>
  {:else}
    <div class="row tools">
      <!-- svelte-ignore a11y_autofocus -->
      <input type="search" placeholder="Search: iron ore, pickaxe, salve, bow…" bind:value={q} aria-label="Search the item database" /><Info>Every item, material and consumable in the game: {itemdb.entries.length.toLocaleString()} entries. Search by name, or narrow the list down, then tap an entry to see every way to get it and everything it is used for.</Info>
      <select bind:value={tier} aria-label="Tier">
        <option value={0}>Any level</option>
        {#each TIER_LEVELS as lv, i (lv)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}
      </select>
      <select bind:value={source} aria-label="Source">{#each SOURCES as s (s.id)}<option value={s.id}>{s.label}</option>{/each}</select>
    </div>
    <div class="chips">
      {#each GROUPS as g (g.id)}<button class="chip" class:on={group === g.id} onclick={() => (group = g.id)}>{g.label}</button>{/each}
    </div>
    <p class="small muted">{found.length.toLocaleString()} found{found.length > shown.length ? `, showing ${shown.length}` : ''}.</p>
    <div class="list">
      {#each shown as e (e.key)}
        {@const ic = icon(e)}
        <button class="entry" onclick={() => go(e.key)}>
          {#if e.kind === 'consumable'}<BrewIcon k={{ id: e.id }} size={30} />{:else}<ItemIcon of={game.itemBrief[e.id]} kind={ic.kind} tint={ic.tint} rarity={e.rarity} size={32} />{/if}
          <span class="grow"><span class={e.kind === 'item' ? e.rarity : ''}>{e.name}</span><br /><span class="small muted">{e.sub}</span></span>
          <span class="small muted src">{[...new Set(e.sources.map((l) => l.icon).filter((i) => i !== '⚖' && i !== '🎪'))].join(' ')}</span>
        </button>
      {/each}
    </div>
    {#if found.length > shown.length}<button onclick={() => (limit += 120)}>Show more</button>{/if}
    {#if !found.length}<p class="muted">Nothing matches. Try fewer words or another category.</p>{/if}
    <p class="small muted">Signs: ⚒ crafted · 🏪 sold in a shop · ☠ boss drop · ⚔ monster drop · 📜 quest reward · ⛏ 🌲 🌿 gathered · 🔨 from dismantling · 🏘 guild buildings.</p>
  {/if}
</div>

<style>
  .db { display: grid; gap: 0.6rem; }
  .tools input { flex: 1 1 12rem; min-width: 0; }
  .tools { flex-wrap: wrap; }
  .chips, .refs { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .refs { margin-top: 0.25rem; }
  .list { display: grid; gap: 0.3rem; grid-template-columns: repeat(auto-fill, minmax(17rem, 1fr)); }
  .entry { display: flex; align-items: center; gap: 0.5rem; text-align: left; padding: 0.35rem 0.5rem; }
  .entry .grow { flex: 1; min-width: 0; line-height: 1.25; }
  .src { white-space: nowrap; }
  .card { border: 1px solid var(--line); border-radius: 10px; padding: 0.7rem 0.8rem; background: var(--panel-2); display: grid; gap: 0.45rem; }
  .headrow { align-items: center; gap: 0.6rem; }
  .card h3 { margin: 0; }
  .card h4 { margin: 0.4rem 0 0; color: var(--accent); }
  .lines { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.5rem; }
  .lines > li { display: flex; gap: 0.5rem; align-items: flex-start; }
  .ic { flex: none; width: 1.5rem; text-align: center; }
  .more { margin: 0.25rem 0; padding-left: 1.1rem; font-size: 0.88rem; color: var(--muted, #a89f8c); max-height: 16rem; overflow: auto; }
  .near { margin: 0.2rem 0; }
  .far { color: var(--accent); }
  .top { align-items: center; gap: 0.75rem; }
  .wanted { margin: 0; padding-left: 0.6rem; border-left: 3px solid var(--accent); }
</style>
