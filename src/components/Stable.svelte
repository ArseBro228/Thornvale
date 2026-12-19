<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { buyMount, city, loadMounts, trainMount } from '../lib/city.svelte';
  import { MOUNT_ROAD_MULT, MOUNT_TRACKS, levelTier, type Mount, type MountTrack } from '../lib/types';

  onMount(() => void loadMounts());

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const gold = $derived(c.gold);
  const riding = $derived(me.mount ?? null);
  const inFight = $derived(Boolean(me.battle));
  const bagFull = $derived(!!me.bag && me.bag.capacity > 0 && me.bag.used >= me.bag.capacity);
  const owned = (m: Mount) => me.inventory.filter((e) => e.item.id === m.id).length;
  const pct = (v: number) => `+${Math.round(Number(v) * 100)}%`;

  async function buy(m: Mount) {
    const where = riding ? 'It goes into your bag; equip it in your Mount slot on the Hero tab.' : 'You saddle it straight away.';
    if (await confirm(`Buy the ${m.name} for ${m.price.toLocaleString()} gold? ${where}`)) void buyMount(m.id, m.name);
  }
</script>

<div class="panel stack">
  <h3>Stables</h3>
  <p class="muted small tuck">
    Hobb Tanner sells horses, and he does not haggle. A horse is gear: it goes in your <strong>Mount</strong> slot on the Hero tab, and only
    the horse you have equipped counts. It makes every journey shorter (walks in the city, paths between places and the long roads between
    lands), and its saddlebags give you more bag slots. Spare horses wait in your bag. Sell one for half its price, or trade it at the auction
    house.
  </p>
  <p class="small">
    {#if riding}
      You ride a <strong>{riding.name}</strong>: {pct(riding.speed)} travel speed (walks and paths take {Math.round(100 / (1 + Number(riding.speed)))}% of the time on foot; on the long roads between lands it counts five times, {pct(riding.speed * MOUNT_ROAD_MULT)}, so a road takes {Math.round(100 / (1 + MOUNT_ROAD_MULT * Number(riding.speed)))}%), +{riding.bag} bag slots.
    {:else}
      Your Mount slot is empty: you go <strong>on foot</strong>.
    {/if}
    You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
  </p>
  {#if riding?.costs}
    <h4 class="sub">Training your {riding.name}</h4>
    <p class="small muted">Hobb trains the horse in your Mount slot. Training stays with that horse, even if you sell or trade it.</p>
    {#each Object.entries(MOUNT_TRACKS) as [id, tr] (id)}
      {@const lvl = riding.train?.[id as MountTrack] ?? 0}
      {@const cost = riding.costs[id as MountTrack]}
      <div class="item">
        <div class="grow">
          <strong>{tr.name}</strong> <span class="small muted">{lvl}/{tr.max} · {tr.per} each</span>
          <div class="pips">{#each { length: tr.max } as _, i}<span class:on={i < lvl}></span>{/each}</div>
          <div class="small muted">{tr.blurb}</div>
        </div>
        <button disabled={game.busy || inFight || lvl >= tr.max || gold < cost} onclick={() => void trainMount(id, tr.name)}>
          {lvl >= tr.max ? 'Fully trained' : `Train ${cost.toLocaleString()}g`}
        </button>
      </div>
    {/each}
    <h4 class="sub">Horses for sale</h4>
  {/if}
  {#if city.mounts.length === 0}
    <p class="muted small">The stalls are still empty. (The server has not been updated for this version yet.)</p>
  {/if}
  {#each city.mounts as m (m.id)}
    {@const locked = m.min_level > c.level}
    {@const have = owned(m)}
    {@const noRoom = !!riding && bagFull}
    <div class="item" class:mine={riding?.id === m.id}>
      <span class="icon" aria-hidden="true">🐎</span>
      <div class="grow">
        <strong>{m.name}</strong>
        <span class="muted small">Tier {levelTier(m.min_level)} · {locked ? `needs lv ${m.min_level}` : `lv ${m.min_level}+`}</span>
        <div class="small">{pct(m.speed)} travel speed ({pct(m.speed * MOUNT_ROAD_MULT)} on long roads) · +{m.bag} bag slots · +{(m.bag * 100).toLocaleString()} resource capacity</div>
        {#if m.flavor}<div class="muted small"><em>{m.flavor}</em></div>{/if}
        {#if riding?.id === m.id}<div class="good small">You ride this one.</div>
        {:else if have}<div class="muted small">You have {have === 1 ? 'one' : have} in your bag.</div>{/if}
      </div>
      <div class="stack-r">
        <button disabled={game.busy || inFight || locked || noRoom || gold < m.price} onclick={() => buy(m)}>
          Buy {m.price.toLocaleString()}g
        </button>
        {#if noRoom}<span class="muted small">bag full</span>
        {:else if !locked && gold < m.price}<span class="muted small">{(m.price - gold).toLocaleString()}g short</span>{/if}
      </div>
    </div>
  {/each}
  <p class="muted small">Speed stacks with travel perks from the skill tree. Long roads still take at least a minute, paths at least 10 seconds.</p>
</div>

<style>
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  .item.mine strong { color: var(--good); }
  .icon { font-size: 1.4rem; width: 2rem; text-align: center; }
  .grow { flex: 1; min-width: 10rem; }
  .gold { color: var(--accent); }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
  .sub { margin: 0.6rem 0 0; font-size: 0.8rem; letter-spacing: 0.06em; text-transform: uppercase; color: var(--muted); }
  .pips { display: flex; gap: 3px; margin: 0.2rem 0; }
  .pips span { width: 14px; height: 6px; border-radius: 2px; background: var(--panel-2); border: 1px solid var(--line); }
  .pips span.on { background: var(--accent); border-color: var(--accent); }
</style>
