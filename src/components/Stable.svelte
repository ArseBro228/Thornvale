<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import ArtIcon from './ArtIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import TradeRow from './TradeRow.svelte';
  import { num } from '../lib/num';
  import { __t } from '../lib/i18n/index.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { buyMount, city, loadMounts, trainMount } from '../lib/city.svelte';
  import { METAL_COLOR, MOUNT_ROAD_MULT, MOUNT_TRACKS, levelTier, type Mount, type MountTrack } from '../lib/types';

  onMount(() => void loadMounts());

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const gold = $derived(c.gold);
  const riding = $derived(me.mount ?? null);
  const inFight = $derived(Boolean(me.battle));
  const bagFull = $derived(!!me.bag && me.bag.capacity > 0 && me.bag.used >= me.bag.capacity);
  const owned = (m: Mount) => me.inventory.filter((e) => e.item.id === m.id).length;
  /** 4 = "+400%" = five times as fast: a player reads the second one. */
  const times = (v: number) => (Math.round((1 + Number(v)) * 100) / 100).toLocaleString();
  const fast = (v: number) => __t('{0} times as fast as on foot, {1} times on long roads', [times(v), times(v * MOUNT_ROAD_MULT)]);

  async function buy(m: Mount) {
    const where = riding ? 'It goes into your bag; equip it in your Mount slot on the Hero tab.' : 'You saddle it straight away.';
    if (await confirm(`Buy the ${m.name} for ${m.price.toLocaleString()} gold? ${where}`, { yes: 'Buy' })) void buyMount(m.id, m.name);
  }
</script>

<div class="panel stack">
  <p class="small">
    {#if riding}
      You ride a <strong>{riding.name}</strong>: {fast(riding.speed)}, +{riding.bag} bag slots.
    {:else}
      Your Mount slot is empty: you go <strong>on foot</strong>.
    {/if}
    <Info>Hobb Tanner sells horses, and he does not haggle. A horse is gear: it goes in your <strong>Mount</strong> slot on the Hero tab, and only the horse you have equipped counts. It makes every journey shorter (walks in the city, paths between places and the long roads between lands), and its saddlebags give you more bag slots. Spare horses wait in your bag. Sell one for half its price, or trade it at the auction house.</Info>
  </p>
  {#if riding?.costs}
    <h4 class="sub">Training your {riding.name}</h4>
    <p class="small muted">Hobb trains the horse in your Mount slot. Training stays with that horse, even if you sell or trade it.</p>
    {#each Object.entries(MOUNT_TRACKS) as [id, tr] (id)}
      {@const lvl = riding.train?.[id as MountTrack] ?? 0}
      {@const cost = riding.costs[id as MountTrack]}
      <TradeRow price={lvl >= tr.max ? 0 : cost} why={lvl < tr.max && gold < cost ? __t('Not enough gold.') : ''}>
        {#snippet name()}{tr.name} <span class="small muted lv">{lvl}/{tr.max}</span>{/snippet}
        <span class="pips">{#each { length: tr.max } as _, i}<span class:on={i < lvl}></span>{/each}</span>
        <span>{__t('{0} each', [tr.per])}</span>
        <span class="muted">{tr.blurb}</span>
        {#snippet act()}<button disabled={game.busy || inFight || lvl >= tr.max || gold < cost} onclick={() => void trainMount(id, tr.name)}>{lvl >= tr.max ? 'Fully trained' : 'Train'}</button>{/snippet}
      </TradeRow>
    {/each}
    <h4 class="sub">Horses for sale</h4>
  {/if}
  {#if city.mounts.length === 0}
    <LoadLine of="mounts" again={loadMounts} />
  {/if}
  {#each city.mounts as m (m.id)}
    {@const locked = m.min_level > c.level}
    {@const have = owned(m)}
    {@const noRoom = !!riding && bagFull}
    <TradeRow mine={riding?.id === m.id} price={m.price} why={noRoom ? __t('bag full') : !locked && gold < m.price ? __t('{0}g short', [num(m.price - gold)]) : ''}>
      {#snippet pic()}<ArtIcon art={`mount-${m.id}`}><ItemIcon kind="mount" tint={METAL_COLOR[levelTier(m.min_level) - 1]} size={40} /></ArtIcon>{/snippet}
      {#snippet name()}{m.name}{/snippet}
      {#snippet sub()}<Metal t={levelTier(m.min_level)} /> · <span class="lv" class:bad={locked}>{locked ? `needs lv ${m.min_level}` : `lv ${m.min_level}+`}</span>{/snippet}
      <div>{fast(m.speed)}</div>
      <div>+{m.bag} bag slots, room for {num(m.bag * 100)} more materials</div>
      {#if m.flavor}<div class="muted tale"><em>{m.flavor}</em></div>{/if}
      {#if riding && riding.id !== m.id && m.speed <= riding.speed}<div class="muted">Not faster than the horse you ride.</div>{/if}
      {#if riding?.id === m.id}<div class="good">You ride this one.</div>
      {:else if have}<div class="muted">You have {have === 1 ? 'one' : have} in your bag.</div>{/if}
      {#snippet act()}<button disabled={game.busy || inFight || locked || noRoom || gold < m.price} onclick={() => buy(m)}>Buy</button>{/snippet}
    </TradeRow>
  {/each}
  <p class="muted small">Speed stacks with travel perks from the skill tree. Long roads still take at least a minute, paths at least 10 seconds.</p>
</div>

<style>
  .lv { white-space: nowrap; font-weight: 400; }
  .tale { text-wrap: pretty; }
  .pips { display: flex; gap: 3px; margin: 0.2rem 0; }
  .pips span { width: 14px; height: 6px; border-radius: 2px; background: var(--panel-2); border: 1px solid var(--line); }
  .pips span.on { background: var(--accent); border-color: var(--accent); }
</style>
