<script lang="ts">
  import { num } from '../lib/num';
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { goTo, secondsTo } from '../lib/nextstep.svelte';
  import { screen } from '../lib/screen.svelte';
  import { store } from '../lib/store';
  import MatMark from './MatMark.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { resTint } from '../lib/hearts';
  // The Resource Bag (v0.6.2): raw and worked materials, apart from the item bag. Sold to the Junk Dealer (v0.9.2).
  import { atJunk, game, openItemDb, sellResource, throwBack } from '../lib/game.svelte';
  import { RESOURCE_KIND, tierFull, type ResourceKind, tierName, TIER_LEVELS } from '../lib/types';

  const me = $derived(game.me!);
  // v0.9.9: grouped by resource type, with sorting, a tier filter and search.
  type RSort = 'type' | 'tier' | 'amount' | 'value' | 'name';
  let rsort = $state<RSort>((store.get('tv-sort-res') as RSort) || 'type');
  $effect(() => store.set('tv-sort-res', rsort));
  let tier = $state(0);
  let q = $state('');
  const c = $derived(me.character);
  const held = $derived(
    Object.entries(me.resources ?? {})
      .filter(([, n]) => n > 0)
      .map(([id, n]) => ({ r: game.resources[id], id, n }))
      .filter((x) => x.r)
      .filter((x) => !q.trim() || x.r.name.toLowerCase().includes(q.trim().toLowerCase()))
      .filter((x) => !tier || (x.r.tier === tier && x.r.kind !== 'heart'))
      .sort((a, b) =>
        rsort === 'tier' ? b.r.tier - a.r.tier || a.r.sort - b.r.sort
        : rsort === 'amount' ? b.n - a.n
        : rsort === 'value' ? b.n * b.r.value - a.n * a.r.value
        : rsort === 'name' ? a.r.name.localeCompare(b.r.name)
        : a.r.sort - b.r.sort),
  );
  // v0.42.3: a full bag is 170 pieces with their pictures: a phone draws the first forty at once.
  const FIRST = 40;
  let all = $state(false);
  const drawn = $derived(screen.phone && !all && held.length > FIRST + 5 ? held.slice(0, FIRST) : held);
  const kinds = $derived([...new Set(drawn.map((x) => x.r.kind))] as ResourceKind[]);
  /** As the Junk Dealer's own list does: what is sold does not come back, so it asks. */
  async function sellIt(r: { id: string; name: string; value: number }, n: number) {
    if (await confirm(`Sell ${n} × ${r.name} for ${(n * r.value).toLocaleString()} gold?`, { yes: 'Sell' })) void sellResource(r.id, n);
  }
  /** Where a hero without anything begins: the mine, wood or glade of this land that is nearest and not above them. */
  const first = $derived.by(() => {
    if (total > 0) return null;
    const land = game.zones.find((z) => z.id === c.location)?.region;
    const near = game.zones.filter((z) => z.gather && z.region === land && (z.min_level ?? 1) <= c.level).map((z) => ({ z, secs: secondsTo({ zone: z.id }) ?? Infinity })).sort((a, b) => a.secs - b.secs)[0];
    return near && near.z.id !== c.location ? near : null;
  });
  const atCurios = $derived(atJunk());
  const parts = $derived(me.res_cap_parts ?? null);
  const total = $derived(Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0));
  // v0.35.8: what came out of the water may go back into it, where there is water. One of them would like to.
  const atWater = $derived(game.zones.find((z) => z.id === c.location)?.gather === 'water');
  const GOLD = 'ing_golden_fish';
  const swims = (id: string) => id === GOLD || (game.ingredients[id]?.source === 'fishing' && ['fish', 'shellfish'].includes(game.ingredients[id]?.family ?? ''));
  const full = $derived(total >= (me.res_cap ?? 10000));
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Resource Bag <span class="muted small">· {total.toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}</span><Info>{#if parts}<p>Room: {parts.base.toLocaleString()} to start, +{parts.str.toLocaleString()} from Strength (30 each), +{parts.vit.toLocaleString()} from Vitality (10 each){parts.pack ? `, +${parts.pack.toLocaleString()} from your backpack` : ', and a backpack adds more'}{parts.mount ? `, +${parts.mount.toLocaleString()} from your mount` : ', and a mount adds more'}.{#if parts.charter}{' '}Charters add {parts.charter.toLocaleString()}.{/if}</p>{/if}<p>The coin beside a material is the metal of its tier: Copper comes from lands of level 1-4, Thornheart from level 30, Heartstone from level 60. Gear of a tier is made from materials of that tier.</p><p>The Junk Dealer at any city's market buys materials, and the auction house sells them to other heroes. The workshops turn them into tools, medicine and gear: General for materials and tools, Melee, Ranged and Arcane for gear, the Jewelry Workshop for rings, pendants and artifacts, and the Herb Garden for alchemy.</p></Info></h3>
    <span class="row"><button class="link small" onclick={() => openItemDb()} title="Where every material comes from and what it is for">🔎 Item database</button></span>
  </div>
    {#if full}<p class="small bad">Full: nothing more fits until you use or sell some.</p>{/if}
    {#if !held.length}
      <p class="small muted">Empty. Gather at mines, timberwoods and herb glades (marked on the World map), take hides, rags and essence from monsters, or dismantle gear from your bag (🔨).</p>
      {#if first}<div class="row"><button onclick={() => { goTo({ zone: first.z.id }); game.wantTab = 'adventure'; }}>Go to {first.z.name}{#if first.secs < Infinity}{' '}· {fmtDur(Math.max(60, Math.round(first.secs / 60) * 60))}{/if}</button></div>{/if}
    {/if}
    {#if Object.keys(me.resources ?? {}).length}
      <div class="row small tools">
        <input type="search" placeholder="Search materials" bind:value={q} aria-label="Search materials" />
        <select bind:value={tier} aria-label="Tier"><option value={0}>Every tier</option>{#each TIER_LEVELS as lv, i (lv)}<option value={i + 1}>{tierName(i + 1)}</option>{/each}</select>
        <select bind:value={rsort} aria-label="Sort">
          <option value="type">By type</option><option value="tier">Tier</option><option value="amount">Amount</option><option value="value">Total value</option><option value="name">Name</option>
        </select>
      </div>
    {/if}
    {#each kinds as k (k)}
      <div class="kind">
        <span class="small muted label">{RESOURCE_KIND[k]}</span>
        <div class="items">
          {#each drawn.filter((x) => x.r.kind === k) as x (x.id)}
            <span class="res" title="{x.r.kind === 'heart' ? '' : `${tierFull(x.r.tier)} · `}{num(x.r.value)} gold each at the Junk Dealer">
              <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={22} />
              {x.r.name} <span class="small t"><MatMark r={x.r} /></span> <strong>{x.n}</strong>
              {#if atCurios}
                <button class="link small" disabled={game.busy} onclick={() => sellIt(x.r, 1)}>sell 1</button>
                {#if x.n > 1}<button class="link small" disabled={game.busy} onclick={() => sellIt(x.r, x.n)}>all ({(x.n * x.r.value).toLocaleString()}g)</button>{/if}
              {/if}
              {#if atWater && swims(x.id)}<button class="link small" disabled={game.busy || !!c.action || me.battle?.status === 'active'} onclick={() => throwBack(x.id)}>throw one back</button>{/if}
              {#if x.id === GOLD}<span class="small gold">{atWater ? 'It looks at the water.' : 'It clears its throat.'}</span>{/if}
            </span>
          {/each}
        </div>
      </div>
    {/each}
    {#if drawn.length < held.length}<button onclick={() => (all = true)}>Show all {held.length}</button>{/if}
</div>

<style>
  .tools { gap: 0.4rem; flex-wrap: wrap; }
  .tools input { flex: 1; min-width: 8rem; }
  .kind { display: flex; gap: 0.6rem; align-items: baseline; border-top: 1px solid var(--line); padding-top: 0.3rem; flex-wrap: wrap; }
  .label { min-width: 5rem; }
  .items { display: flex; flex-wrap: wrap; gap: 0.2rem 1rem; flex: 1; }
  .gold { color: #e9bd55; font-style: italic; }
  .res { font-size: 0.92rem; display: inline-flex; align-items: center; gap: 0.35rem; }
</style>
