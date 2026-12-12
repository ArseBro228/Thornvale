<script lang="ts">
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  // v0.5.7: a market stall. Plain common gear of every category, priced at three times what a shop pays you.
  import { onMount } from 'svelte';
  import { buyItem, game } from '../lib/game.svelte';
  import { SHOPKEEPERS, city, loadShops, type ShopNpc } from '../lib/city.svelte';
  import { modsText, ARMOR_INFO, STAT_NAMES, categoryText, itemTier, tierFull, missingReqs, type ArmorType, type ItemTemplate, type ShopItem } from '../lib/types';

  let { npc, title }: { npc: ShopNpc; title: string } = $props();
  onMount(() => void loadShops());

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const keeper = $derived(SHOPKEEPERS[npc]);
  const stock = $derived(city.shop.filter((s) => s.npc === npc));

  // Filters: a category, and by default only what suits your level.
  const groupOf = (t: ItemTemplate): string =>
    t.slot === 'arrows' ? 'arrows' : t.slot === 'shield' ? 'shield' : t.armor_type ? t.armor_type : (t.wtype ?? 'other');
  const groupName = (g: string): string =>
    g === 'arrows' ? 'Arrows' : g === 'shield' ? 'Shields' : g in ARMOR_INFO ? ARMOR_INFO[g as ArmorType].name : (game.weaponTypes[g]?.name ?? g);
  const groups = $derived([...new Set(stock.map((s) => groupOf(s.item)))]);
  let group = $state<string>('all');
  let nearLevel = $state(true);
  const shown = $derived(
    stock.filter((s) => (group === 'all' || groupOf(s.item) === group) && (!nearLevel || (s.item.min_level <= c.level + 5 && s.item.min_level >= c.level - 10))),
  );
  const bagFree = $derived(me.bag && me.bag.capacity > 0 ? me.bag.capacity - me.bag.used : 99);

  function stats(t: ItemTemplate): string {
    const p: string[] = [];
    if (t.atk) p.push(`+${t.atk} attack${t.atk_type ? ` (${t.atk_type})` : ''}`);
    if (t.def) p.push(`+${t.def} armor`);
    for (const k of ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'] as const) if (t[k]) p.push(`+${t[k]} ${STAT_NAMES[k]}`);
    p.push(...modsText(t.mods));
    if (t.spell_power) p.push(`+${Math.round(Number(t.spell_power) * 100)}% spell damage`);
    if (t.ammo) p.push(`${t.ammo} arrows to your quiver`);
    return p.join(', ');
  }
  function buy(s: ShopItem, n: number) {
    const total = s.price * n;
    if (total > 500 && !confirm(`Buy ${n > 1 ? `${n} x ` : ''}${s.item.name} for ${total.toLocaleString()} gold?`)) return;
    void buyItem(s.item_id, n);
  }
</script>

<div class="panel stack">
  <div class="spread">
    <h3>{title}</h3>
    <span class="small muted">{keeper.name}</span>
  </div>
  <p class="small muted"><em>"{keeper.hello}"</em></p>
  <p class="small">You have <strong class="gold">{c.gold.toLocaleString()} gold</strong> and {bagFree} free bag {bagFree === 1 ? 'slot' : 'slots'}. Shop gear is plain (common, normal quality): the best pieces still come from monsters.</p>

  {#if stock.length === 0}
    <p class="muted small">The stall is still shuttered. (The server has not been updated for this version yet.)</p>
  {:else}
    <div class="row filters">
      <button class="small" class:on={group === 'all'} onclick={() => (group = 'all')}>All</button>
      {#each groups as g (g)}
        <button class="small" class:on={group === g} onclick={() => (group = g)}>{groupName(g)}</button>
      {/each}
      <label class="small near"><input type="checkbox" bind:checked={nearLevel} /> Near my level</label>
    </div>
    {#if group !== 'all' && game.weaponTypes[group]?.blurb}<p class="small muted">{game.weaponTypes[group].blurb}</p>{/if}
    {#if group in ARMOR_INFO}<p class="small muted">{ARMOR_INFO[group as ArmorType].perk}.</p>{/if}
    {#if shown.length === 0}<p class="muted small">Nothing here near your level. Untick "Near my level" to see everything.</p>{/if}
    {#each shown as s (s.item_id)}
      {@const t = s.item}
      {@const miss = missingReqs(t, me.stats, me.profs)}
      {@const low = t.min_level > c.level}
      <div class="item">
        <ItemIcon kind={itemGlyph(t, game.weaponTypes)} rarity={t.rarity} size={34} />
        <div class="grow">
          <span class={t.rarity}>{t.name}</span>
          <span class="muted small"><span class="tier" title={tierFull(itemTier(t))}>Tier {itemTier(t)}</span> · lv {t.min_level}{t.slot !== 'weapon' && t.slot !== 'arrows' ? ` · ${t.slot}` : ''}</span>
          <div class="small cat">{categoryText(t, game.weaponTypes)}</div>
          <div class="small muted">{stats(t)}</div>
          {#if miss.length}<div class="small bad">You need {miss.join(' and ')} to equip it.</div>{/if}
          {#if low}<div class="small bad">You need level {t.min_level} to equip it.</div>{/if}
        </div>
        <div class="buy">
          {#if t.slot === 'arrows'}
            {@const have = me.quiver?.find((a) => a.id === t.id)?.qty ?? 0}
            <button disabled={game.busy || c.gold < s.price} onclick={() => buy(s, 1)}>Buy {s.price.toLocaleString()}g</button>
            <button class="small" disabled={game.busy || c.gold < s.price * 5} onclick={() => buy(s, 5)}>5 for {(s.price * 5).toLocaleString()}g</button>
            <span class="small muted">{have ? `${have.toLocaleString()} in your quiver` : 'goes to your quiver'}</span>
          {:else}
            <button disabled={game.busy || c.gold < s.price || bagFree < 1} onclick={() => buy(s, 1)}>Buy {s.price.toLocaleString()}g</button>
          {/if}
        </div>
      </div>
    {/each}
  {/if}
</div>

<style>
  .gold { color: var(--accent); }
  .filters { flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .filters button.on { border-color: var(--accent); color: var(--accent); }
  .near { margin-left: auto; display: inline-flex; gap: 0.3rem; align-items: center; }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .cat { color: #cdbf9c; }
  .bad { color: var(--bad); }
  .buy { display: flex; flex-direction: column; gap: 0.25rem; align-items: stretch; }
</style>
