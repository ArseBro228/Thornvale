<script lang="ts">
  // v0.43.6: what lies in the ammunition slot: arrows, bolts and shot (before: Quiver.svelte, arrows only). Buy or craft them,
  // then pick which to shoot of each kind, or let the game use the strongest. Only so much of a kind can be carried; one storage
  // (quiver, bolt pouch or shot bag), a place of the hero drawn by GearView, raises the limit of its kind.
  import type { Snippet } from 'svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { AMMO_KINDS, ammoBundleYield, ammoKind, NO_HOLDER } from '../lib/ammo';
  import { dismantleAmmo, game, resText, setArrows } from '../lib/game.svelte';
  import { ammoStore } from '../lib/gearslots';
  import { __t } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { AMMO_TEXT, DMG_INFO, holderHoldsText, holderPerkText, itemTier, pickOf, wearLevel, type DmgType } from '../lib/types';

  let { storage }: { /** the one place for a storage, drawn like every other place of the hero */ storage: Snippet } = $props();

  const me = $derived(game.me!);
  /** What the weapon in hand shoots; null when it shoots nothing. */
  const used = $derived(me.gear?.ammo_kind ?? null);
  const shooting = $derived(me.gear?.arrow_id ?? null);
  const held = $derived(
    (me.quiver ?? [])
      .map((a) => ({ ...a, t: game.arrowTypes[a.id] }))
      .filter((a) => a.t && a.qty > 0),
  );
  const groups = $derived(
    AMMO_KINDS.map((kind) => ({ kind, ...ammoStore(kind), list: held.filter((a) => ammoKind(a.id) === kind).sort((a, b) => b.t.atk - a.t.atk || b.t.min_level - a.t.min_level) })),
  );
  const worn = $derived(me.inventory.find((e) => e.equipped && e.equip_slot === 'holder'));
  const dmg = (t: string | null | undefined) => (t && t in DMG_INFO ? DMG_INFO[t as DmgType] : null);
  /** The ammunition whose "Take apart" is open, and how many bundles of it. */
  let apart = $state<string | null>(null);
  let bundles = $state(1);
</script>

<div class="panel ammo">
  <h3>Ammunition<Info><p>Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells them, and the Ranged Workshop makes them for less. With none left, the weapon hits for 60%.</p><p>You carry up to 500 of each kind. You can wear one storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its kind and helps while you shoot it. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and players can sell them to each other.</p><p>Ammunition can go to another player in the trade window or on the auction house, and the Junk Dealer buys it for little. Take apart turns it into a few logs or ore, a bundle at a time.</p></Info></h3>
  <div class="store">
    <span class="place">{@render storage()}</span>
    <div class="grow">
      {#if worn?.item.ammo_kind}
        <span class={worn.rarity ?? worn.item.rarity}>{worn.item.name}</span>
        <div class="small muted">{holderHoldsText(worn.item.ammo_kind, worn.item.holds ?? 0)} · {holderPerkText(worn.item.ammo_kind, Number(worn.item.perk ?? 0))}</div>
      {:else}
        <strong>{__t('No storage worn')}</strong>
        <div class="small muted">{__t('You carry up to {0} of each kind.', [num(NO_HOLDER)])}</div>
      {/if}
    </div>
  </div>
  {#each groups as g (g.kind)}
    <div class="spread kind">
      <strong>{AMMO_TEXT[g.kind].name}</strong>
      <span class="small qty" class:bad={g.carried >= g.holds}>{num(g.carried)} / {num(g.holds)}</span>
    </div>
    {#if g.list.length === 0}
      {#if g.kind === used}<p class="small bad">{AMMO_TEXT[g.kind].where}</p>{/if}
    {:else}
      <div class="row small pickrow">
        <span class="muted">Shoot:</span>
        <button class="small" class:on={!pickOf(me, g.kind)} disabled={game.busy || !!me.battle} onclick={() => setArrows(null, g.kind)}>Strongest I can use</button>
      </div>
      {#each g.list as a (a.id)}
        {@const low = wearLevel(a.t.min_level) > me.character.level}
        {@const d = dmg(a.t.atk_type)}
        {@const picked = pickOf(me, g.kind) === a.id}
        <div class="one" class:now={shooting === a.id}>
          <ItemIcon of={a.t} size={30} />
          <div class="grow">
            <span class={a.t.rarity}>{a.t.name}</span>
            <span class="small muted">+{a.t.atk} attack{d ? ` · ${d.icon} ${d.name}` : ''} · <Metal t={itemTier(a.t)} of={a.t} /> · lv {a.t.min_level}</span>
            {#if low}<span class="small bad"> · needs level {wearLevel(a.t.min_level)}</span>{/if}
          </div>
          <strong class="qty">{num(a.qty)}</strong>
          <div class="acts">
            {#if shooting === a.id}<span class="small good">loaded</span>{/if}
            <button class="small" class:on={picked} disabled={game.busy || low || !!me.battle || picked} onclick={() => setArrows(a.id, g.kind)}>
              {picked ? 'Picked' : 'Shoot these'}
            </button>
            <button class="small" aria-expanded={apart === a.id} disabled={game.busy || !!me.battle} onclick={() => { apart = apart === a.id ? null : a.id; bundles = 1; }}>Take apart</button>
          </div>
        </div>
        {#if apart === a.id && !me.battle}
          {@const size = a.t.ammo ?? 1}
          {@const most = Math.floor(a.qty / size)}
          {@const y = ammoBundleYield(a.id, game.recipes, game.resources)}
          {@const n = Math.min(most, Math.max(1, Math.floor(bundles || 1)))}
          <div class="apart small">
            {#if !y}
              <span class="muted">This cannot be taken apart.</span>
            {:else if most < 1}
              <span class="muted">{__t('It comes apart by the bundle: you need {0} of them.', [num(size)])}</span>
            {:else}
              <label>{__t('Bundles of {0}', [num(size)])} <input type="number" min="1" max={most} bind:value={bundles} /></label>
              <button class="small" onclick={() => (bundles = most)}>Max</button>
              <span>{__t('You get {0}.', [resText({ [y.id]: y.qty * n })])}</span>
              <button class="small primary" disabled={game.busy} onclick={() => dismantleAmmo(a.id, n)}>{__t('Take {0} apart', [num(n * size)])}</button>
            {/if}
          </div>
        {/if}
      {/each}
    {/if}
  {/each}
  {#if !used && held.length > 0}<p class="small muted">Equip a bow, a crossbow or a gun to shoot.</p>{/if}
</div>

<style>
  .ammo h3 { margin: 0; }
  .store { display: flex; align-items: center; gap: 0.6rem; margin-top: 0.6rem; }
  .place { width: 46px; flex: none; }
  .kind { margin-top: 0.8rem; }
  .one { display: flex; flex-wrap: wrap; align-items: center; gap: 0.3rem 0.5rem; padding: 0.3rem 0.2rem; border-bottom: 1px solid var(--line); }
  .one:last-child { border-bottom: none; }
  .one.now { background: color-mix(in srgb, var(--good) 8%, transparent); }
  .grow { flex: 1; min-width: 0; }
  .qty { min-width: 3.5rem; text-align: right; }
  /* v0.45.1: two buttons stand under the name, which keeps the width of the narrow column. */
  .acts { flex-basis: 100%; display: flex; justify-content: flex-end; align-items: center; gap: 0.4rem; }
  .pickrow { gap: 0.4rem; align-items: center; margin: 0.3rem 0; }
  .apart { display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; padding: 0.3rem 0.2rem; }
  .apart input { width: 4.5rem; }
  .bad { color: var(--bad-text); }
  button.on { border-color: var(--accent); color: var(--accent); }
</style>
