<script lang="ts">
  // v0.36.4 (from Workshop.svelte): the rarity to aim for, how many to make, and the two buttons.
  import { city } from '../lib/city.svelte';
  import { craft, game } from '../lib/game.svelte';
  import { __t, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { aimChoices, aimCost, aimP, bagBound, baseRar, canAim, bench, canMake, failP, goldOf, have, maxOf, missP, needs, pct as pc, pouchFree, resBound, secsOf } from '../lib/bench.svelte';
  import { screen } from '../lib/screen.svelte';
  import { rarityName, type Recipe } from '../lib/types';
  import { ammoKind } from '../lib/ammo';
  import { ammoStore, bundleRoom } from '../lib/gearslots';
  import { num } from '../lib/num';
  import NavIcon from './NavIcon.svelte';
  import PhoneBar from './PhoneBar.svelte';
  let { r, aim, onaim, temper = null, heart = null, shape = null, name = null, working, blocked = null, onstart }: {
    r: Recipe; aim: string; onaim: (a: string) => void; temper?: string | null; heart?: string | null; /** v0.38.0: the shape it is made in, and what it is called then. */ shape?: string | null; name?: string | null; /** A job is running. */ working: boolean; /** Why nothing can be made, when it is not the materials. */ blocked?: string | null;
    /** The job is about to begin. */ onstart?: () => void;
  } = $props();
  const n = $derived(canMake(r, aim, temper, heart));
  const cap = $derived(blocked ? 0 : maxOf(r, aim, temper, heart));
  let want = $state(1);
  $effect(() => { if (bench.order?.recipe === r.id) want = bench.order.n; });   // v0.37.1: as many as the town order still needs
  const q = $derived(Math.max(1, Math.min(Math.max(1, cap), want)));
  const rName = $derived(name ?? (r.out_kind === 'consumable' ? trData(r.name, 'Consumable') : r.name));
  const uid = $props.id();
  /** v0.39.3: a finger sees no hints on a grey button, so on phones the reason stands above it. v0.42.1: on a PC under it; there the materials stand in red right above. */
  const lack = $derived.by(() => {
    if (!screen.phone && working) return __t('One job at a time: wait for this one, or stop it.');
    if (blocked || cap > 0) return blocked;
    const short = Object.entries(needs(r, aim, temper, heart)).filter(([k, v]) => have(k) < v).map(([k, v]) => `${(v - have(k)).toLocaleString()} × ${game.resources[k]?.name ?? k}`);
    if (short.length && !screen.phone) return __t('You lack the materials');
    const gold = goldOf(r, aim) - game.me!.character.gold;
    if (gold > 0) short.push(__t('{0} gold', [gold.toLocaleString()]));
    if (short.length) return __t('Still missing: {0}', [short.join(', ')]);
    const room = r.out_kind === 'item' && bundleRoom(r.out_id) < 1 ? ammoStore(ammoKind(r.out_id)) : null;
    if (room) return __t('No room: you carry {0} of {1}', [num(room.carried), num(room.holds)]);
    if (pouchFree(r) < r.out_qty) return __t('Your pouch holds {0} of those (you have {1})', [city.state!.pouch_max.toLocaleString(), (city.state!.pouch[r.out_id] ?? 0).toLocaleString()]);
    return n > 0 ? __t('No room for what this makes') : null;
  });
  // v0.43.1: room for what comes out. While a job runs its own slots are counted in `reserved`, so nothing is said then.
  const free = $derived(bagBound(r) && game.me!.bag ? Math.max(0, game.me!.bag.capacity - game.me!.bag.used) : null);
  const bids = $derived(working ? 0 : game.me!.bag?.reserved ?? 0);
  function start() { onstart?.(); void craft(r.id, q, aim || null, temper, heart, shape); }
  const step = (d: number) => (want = Math.max(1, Math.min(Math.max(1, cap), q + d)));
</script>

{#snippet amount(off: boolean)}
      <div class="step">
        <button aria-label="One less" disabled={q <= 1 || off} onclick={() => step(-1)}>−</button>
        <input type="number" inputmode="numeric" min="1" max={Math.max(1, cap)} value={q} disabled={cap < 1 || off} onfocus={(e) => e.currentTarget.select()}
          onchange={(e) => { const v = +e.currentTarget.value; want = Number.isFinite(v) ? Math.max(1, Math.min(Math.max(1, cap), Math.floor(v))) : 1; e.currentTarget.value = String(q); }} aria-label="Quantity of {rName}" />
        <button aria-label="One more" disabled={q >= cap || off} onclick={() => step(1)}>+</button>
      </div>
{/snippet}
{#snippet room()}
  {#if free != null && !working}
    <p class={['small', q > free - bids ? 'bad' : 'muted']}><span>Free bag slots: {free.toLocaleString()}</span>{#if bids}{' · '}<span>Held for your Junk Dealer bids: {bids}</span>{#if q > free - bids}{' · '}<span>What does not fit will wait for room.</span>{/if}{/if}</p>
  {/if}
{/snippet}
{#if screen.phone}
  <!-- v0.39.3: phones: one bar under the thumb. The rarity is a line of its own above it (Forge.svelte). While the work runs, its own bar stands here (Workshop.svelte). -->
  {#if !working}
  <PhoneBar>
    {#if lack}<p class="small bad">{lack}</p>{/if}
    {@render room()}
    <div class="line">
      {@render amount(false)}
      <button class="max" disabled={cap < 1 || q === cap} onclick={() => (want = cap)}>Max<span class="small muted">{cap.toLocaleString()}</span></button>
      <button class="primary go" disabled={game.busy || cap < 1} onclick={start}>{missP(r, aim) > 0 ? 'Attempt' : 'Craft'}<span class="small time"><NavIcon name="clock" size={13} />{fmtDur(secsOf(r) * q)}</span></button>
    </div>
  </PhoneBar>
  {/if}
{:else}
<!-- v0.42.1: a PC: the same three things in one line where there is room, the gold button under them where there is not. -->
<div class="acts">
  {#if canAim(r)}
    <label class="aim small" title="Aim for a rarity above the pattern's own. The higher you aim, the more pieces fail and the more materials and gold each piece takes; a piece that comes out can still be rarer than the aim.">Rarity
      <select value={aim} disabled={working} onchange={(e) => onaim((e.currentTarget as HTMLSelectElement).value)} aria-label="Rarity to aim for with {rName}">
        <option value="">As it comes ({rarityName(baseRar(r))}+)</option>
        {#each aimChoices(r) as a (a)}<option value={a}>{rarityName(a)} · {pc((1 - failP(r)) * aimP(r, a))} comes out · ×{aimCost(r, a)} cost</option>{/each}
      </select>
    </label>
  {/if}
  <div class="line">
    {@render amount(working)}
    <button class="max" disabled={cap < 1 || q === cap || working} title={cap > 0 ? `Everything your materials, gold${bagBound(r) ? ' and bag space' : ''}${resBound(r, aim) ? ' and Resource Bag room' : ''} allow: ${cap.toLocaleString()} · about ${fmtDur(secsOf(r) * cap)}` : undefined} onclick={() => (want = cap)}>Max <span class="small muted">{cap.toLocaleString()}</span></button>
    <button class="primary go" disabled={game.busy || cap < 1 || working} aria-describedby={lack ? uid : undefined} onclick={start}><span>{missP(r, aim) > 0 ? 'Attempt' : 'Craft'}{q > 1 ? ` ${q.toLocaleString()}` : ''}</span><span class="small time"><NavIcon name="clock" size={14} />{fmtDur(secsOf(r) * q)}</span></button>
  </div>
  {@render room()}
  {#if lack}<p class="small bad" id={uid}>{lack}</p>{/if}
</div>
{/if}

<style>
  .line { display: flex; flex-wrap: wrap; gap: 0.45rem; }
  .line button { min-height: 3.1rem; }
  .step { flex: none; display: flex; border: 1px solid var(--line); border-radius: 10px; overflow: hidden; }
  .step button { width: 2.5rem; padding: 0; border: 0; border-radius: 0; font-size: 1.3rem; }
  .step input { width: 2.8rem; padding: 0; border: 0; border-radius: 0; text-align: center; font-weight: 600; appearance: textfield; -moz-appearance: textfield; }
  .step input::-webkit-inner-spin-button { appearance: none; -webkit-appearance: none; }
  .max, .go { display: grid; align-content: center; justify-items: center; line-height: 1.15; }
  .max { flex: 1 0 auto; min-width: 3.6rem; padding: 0 0.4rem; }
  .go { flex: 99 1 6rem; min-width: 6rem; padding: 0 0.4rem; font-size: 1.05rem; }
  .go .small { font-weight: 500; }
  .acts { display: grid; gap: 0.35rem; grid-template-columns: minmax(0, 1fr); }
  .aim { display: flex; align-items: center; gap: 0.5rem; }
  .aim select { flex: 1; min-width: 0; min-height: 32px; padding: 0.2rem 0.35rem; }
  .acts .line { gap: 0.35rem; }
  .acts .line button { min-height: var(--h-2); }
  .acts .line .go { min-height: var(--h-3); }
  .acts .step button { width: 2.2rem; font-size: 1.15rem; }
  .acts .step input { width: 3.2rem; }
  .acts .max { display: block; min-width: 0; padding: 0 0.7rem; }
  .acts .go { display: flex; flex-wrap: wrap; align-items: center; justify-content: center; gap: 0 0.7rem; flex: 99 1 7.5rem; padding-block: 0.1rem; font-size: var(--fs-4); }
  .time { display: inline-flex; align-items: center; gap: 0.25rem; }
  .acts p { margin: 0; }
</style>
