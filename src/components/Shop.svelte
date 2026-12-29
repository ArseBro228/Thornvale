<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ReqTag from './ReqTag.svelte';
  import TradeRow from './TradeRow.svelte';
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import Versus from './Versus.svelte';
  import { __t, trObj } from '../lib/i18n/index.svelte';
  // v0.5.7: a market stall. Plain common gear of every category, and at the Fletcher ammunition and its storages.
  import { onMount } from 'svelte';
  import { buyItem, game } from '../lib/game.svelte';
  import { ammoKind } from '../lib/ammo';
  import { ammoStore, bundleRoom } from '../lib/gearslots';
  import { SHOPKEEPERS, city, loadShops, type ShopNpc } from '../lib/city.svelte';
  import { modsText, elWord, ARMOR_INFO, STAT_NAMES, itemTier, holderHoldsText, holderPerkText, SLOT_LABEL, type ArmorType, type ItemTemplate, type ShopItem } from '../lib/types';

  let { npc }: { npc: ShopNpc } = $props();
  onMount(() => void loadShops());

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const keeper = $derived(SHOPKEEPERS[npc]);
  const stock = $derived(city.shop.filter((s) => s.npc === npc));

  // Filters: a category, and by default only what suits your level.
  const groupOf = (t: ItemTemplate): string =>
    t.slot === 'arrows' ? `ammo_${ammoKind(t.id)}` : t.slot === 'holder' ? `holder_${t.ammo_kind}` : t.slot === 'shield' ? 'shield' : t.armor_type ? t.armor_type : (t.wtype ?? 'other');
  const GROUP_NAME: Record<string, string> = trObj({
    ammo_arrow: 'Arrows', ammo_bolt: 'Bolts', ammo_shot: 'Shot', holder_arrow: 'Quivers', holder_bolt: 'Bolt pouches', holder_shot: 'Shot bags', shield: 'Shields',
  });
  const groupName = (g: string): string => GROUP_NAME[g] ?? (g in ARMOR_INFO ? ARMOR_INFO[g as ArmorType].name : (game.weaponTypes[g]?.name ?? g));
  const groups = $derived([...new Set(stock.map((s) => groupOf(s.item)))]);
  let group = $state<string>('all');
  let nearLevel = $state(true);
  const shown = $derived(
    stock.filter((s) => (group === 'all' || groupOf(s.item) === group) && (!nearLevel || (s.item.min_level <= c.level + 5 && s.item.min_level >= c.level - 10))),
  );
  // Of a kind together, each under its name; on a phone the first ones and "Show all".
  const byKind = $derived.by(() => {
    const m = new Map<string, ShopItem[]>();
    for (const s of shown) { const g = groupOf(s.item); (m.get(g) ?? m.set(g, []).get(g)!).push(s); }
    return [...m].map(([g, items]) => ({ g, items }));
  });
  const FIRST = 24;
  let all = $state(false);
  const cut = $derived(screen.phone && !all && shown.length > FIRST + 4 ? FIRST : Infinity);
  const rows = $derived.by(() => { let n = cut; return byKind.map((k) => { const items = k.items.slice(0, n); n -= items.length; return { ...k, items }; }).filter((k) => k.items.length); });
  const bagFree = $derived(me.bag && me.bag.capacity > 0 ? Math.max(0, me.bag.capacity - me.bag.used) : 99);

  function stats(t: ItemTemplate): string {
    const p: string[] = [];
    if (t.atk) p.push(`+${t.atk} attack${t.atk_type ? ` (${elWord(t.atk_type)})` : ''}`);
    if (t.def) p.push(`+${t.def} armor`);
    for (const k of ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'] as const) if (t[k]) p.push(`+${t[k]} ${STAT_NAMES[k]}`);
    p.push(...modsText(t.mods));
    if (t.spell_power) p.push(`+${Math.round(Number(t.spell_power) * 100)}% spell damage`);
    if (t.ammo) {
      const k = ammoKind(t.id);
      p.push(k === 'bolt' ? __t('{0} bolts to your ammunition slot', [t.ammo]) : k === 'shot' ? __t('{0} shot to your ammunition slot', [t.ammo]) : __t('{0} arrows to your ammunition slot', [t.ammo]));
    }
    if (t.slot === 'holder' && t.ammo_kind) p.push(holderHoldsText(t.ammo_kind, t.holds ?? 0), holderPerkText(t.ammo_kind, Number(t.perk ?? 0)));
    return p.join(', ');
  }
  async function buy(s: ShopItem, n: number) {
    const total = s.price * n;
    if (total > 500 && !await confirm(`Buy ${n > 1 ? `${n} x ` : ''}${s.item.name} for ${total.toLocaleString()} gold?`, { yes: 'Buy' })) return;
    void buyItem(s.item_id, n);
  }
</script>

<div class="panel stack">
  <p class="small">{#if bagFree < 1}<strong class="bad">Your bag is full.</strong>{:else}<strong>{bagFree}</strong> free bag {bagFree === 1 ? 'slot' : 'slots'}.{/if}<Info><p><em>"{keeper.hello}"</em> {keeper.name}</p><p>Shop gear is plain (common, normal quality): the best pieces still come from monsters.</p><p>Green and red numbers say what changes when you put a piece on instead of what you wear now. A two-handed weapon counts against both hands, and a free finger or hand is always a gain.</p></Info></p>

  {#if stock.length === 0}
    <LoadLine of="shop_stock" again={loadShops} />
  {:else}
    <div class="row filters">
      {#if groups.length > 1}<label class="small">Type
        <select value={group} onchange={(e) => (group = (e.currentTarget as HTMLSelectElement).value as typeof group)}>
          <option value="all">All</option>
          {#each groups as g (g)}<option value={g}>{groupName(g)}</option>{/each}
        </select>
      </label>{/if}
      <label class="small near"><input type="checkbox" bind:checked={nearLevel} /> Near my level</label>
    </div>
    {#if group !== 'all' && game.weaponTypes[group]?.blurb}<p class="small muted">{game.weaponTypes[group].blurb}</p>{/if}
    {#if group in ARMOR_INFO}<p class="small muted">{ARMOR_INFO[group as ArmorType].perk}.</p>{/if}
    {#if shown.length === 0}
      <p class="small">{nearLevel ? __t('{0} has nothing here between level {1} and {2}.', [keeper.name, Math.max(1, c.level - 10), c.level + 5]) : __t('{0} has nothing of this kind.', [keeper.name])}{' '}<button class="small" onclick={() => { nearLevel = false; group = 'all'; }}>{__t('Show everything')}</button></p>
    {/if}
    {#each rows as k (k.g)}
      {#if byKind.length > 1}<h5 class="ghead">{groupName(k.g)} <span class="muted">{byKind.find((b) => b.g === k.g)?.items.length}</span></h5>{/if}
      {#each k.items as s (s.item_id)}
        {@const t = s.item}
        {@const have = t.slot === 'arrows' ? me.quiver?.find((a) => a.id === t.id)?.qty ?? 0 : 0}
        {@const poor = c.gold < s.price}
        {@const full = bagFree < 1 && t.slot !== 'arrows'}
        {@const room = t.slot === 'arrows' ? bundleRoom(t.id) : Infinity}
        {@const held = room < 1 ? ammoStore(ammoKind(t.id)) : null}
        {@const few = c.gold < s.price * 5 ? ' · ' + __t('Not enough gold for {0}.', [5]) : ''}
        <TradeRow price={s.price} why={full ? __t('Your bag is full: sell or put something away first.') : held ? __t('No room: you carry {0} of {1}', [num(held.carried), num(held.holds)]) : poor ? __t('Not enough gold.') : t.slot === 'arrows' ? (have ? __t('{0} in your ammunition slot', [num(have)]) : __t('goes to your ammunition slot')) + few : ''}>
          {#snippet pic()}<ItemIcon of={t} size={40} />{/snippet}
          {#snippet name()}<span class={t.rarity}>{t.name}</span>{/snippet}
          {#snippet sub()}<Metal t={itemTier(t)} of={t} /> · lv {t.min_level}{#if t.slot !== 'weapon' && t.slot !== 'arrows'}{' '}· {SLOT_LABEL[t.slot] ?? t.slot}{/if}{#if stats(t)}{' '}· <span class="st">{stats(t)}</span>{/if}{/snippet}
          {#if t.slot !== 'arrows'}<div class="facts"><Versus item={t} /><ReqTag item={t} short /></div>{/if}
          {#snippet act()}
            <button disabled={game.busy || poor || full || room < 1} onclick={() => buy(s, 1)}>Buy</button>
            {#if t.slot === 'arrows'}<button disabled={game.busy || c.gold < s.price * 5 || room < 5} aria-label={__t('Buy 5 for {0} gold', [num(s.price * 5)])} onclick={() => buy(s, 5)}>{__t('Buy 5')}</button>{/if}
          {/snippet}
        </TradeRow>
      {/each}
    {/each}
    {#if cut < shown.length}<button onclick={() => (all = true)}>{__t('Show all {0}', [shown.length])}</button>{/if}
  {/if}
</div>

<style>
  .filters { flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .filters label { display: inline-flex; gap: 0.4rem; align-items: center; min-width: 0; }
  .filters select { max-width: 13rem; }
  .near { margin-left: auto; }
  .st { color: var(--text); }
  .facts { display: flex; flex-wrap: wrap; align-items: center; gap: 0.15rem 0.6rem; }
  .bad { color: var(--bad-text); }
</style>
