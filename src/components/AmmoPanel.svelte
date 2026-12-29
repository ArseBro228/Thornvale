<script lang="ts">
  // v0.43.6: what lies in the ammunition slot: arrows, bolts and shot (before: Quiver.svelte, arrows only). Buy or craft them,
  // then pick which to shoot of each kind, or let the game use the strongest. v0.44.1: each kind has its storage, a place of
  // the hero drawn by GearView (quiver, bolt pouch, shot bag), and only so much of it can be carried.
  import type { Snippet } from 'svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { AMMO_KINDS, ammoKind, holderPlace, type HolderPlace } from '../lib/ammo';
  import { game, setArrows } from '../lib/game.svelte';
  import { ammoStore } from '../lib/gearslots';
  import { __t } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { AMMO_TEXT, DMG_INFO, holderPerkText, itemTier, pickOf, wearLevel, type DmgType } from '../lib/types';

  let { storage }: { /** the place of a kind's storage, as every other place of the hero */ storage: Snippet<[HolderPlace]> } = $props();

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
  const NONE = { arrow: 'No quiver', bolt: 'No bolt pouch', shot: 'No shot bag' } as const;
  const dmg = (t: string | null | undefined) => (t && t in DMG_INFO ? DMG_INFO[t as DmgType] : null);
</script>

<div class="panel ammo">
  <h3>Ammunition<Info><p>Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells arrows; bolts and shot are made at the Ranged Workshop. With none left, the weapon hits for 60%.</p><p>You carry up to 500 of each kind. A quiver, a bolt pouch and a shot bag raise that and help while you shoot their kind. They are made at the Ranged Workshop with Leatherworking, and players can sell them to each other.</p></Info></h3>
  {#each groups as g (g.kind)}
    <div class="kind">
      <span class="place">{@render storage(holderPlace(g.kind))}</span>
      <div class="grow">
        <div class="spread">
          <strong>{AMMO_TEXT[g.kind].name}</strong>
          <span class="small qty" class:bad={g.carried >= g.holds}>{num(g.carried)} / {num(g.holds)}</span>
        </div>
        <div class="small muted">{#if g.worn}<span class={g.worn.rarity ?? g.worn.item.rarity}>{g.worn.item.name}</span> · {holderPerkText(g.kind, Number(g.worn.item.perk ?? 0))}{:else}{__t(NONE[g.kind])}{/if}</div>
      </div>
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
          {#if shooting === a.id}<span class="small good">loaded</span>{/if}
          <button class="small" class:on={picked} disabled={game.busy || low || !!me.battle || picked} onclick={() => setArrows(a.id, g.kind)}>
            {picked ? 'Picked' : 'Shoot these'}
          </button>
        </div>
      {/each}
    {/if}
  {/each}
  {#if !used && held.length > 0}<p class="small muted">Equip a bow, a crossbow or a gun to shoot.</p>{/if}
</div>

<style>
  .ammo h3 { margin: 0; }
  .kind { display: flex; align-items: center; gap: 0.6rem; margin-top: 0.6rem; }
  .place { width: 46px; flex: none; }
  .one { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.2rem; border-bottom: 1px solid var(--line); }
  .one:last-child { border-bottom: none; }
  .one.now { background: color-mix(in srgb, var(--good) 8%, transparent); }
  .grow { flex: 1; min-width: 0; }
  .qty { min-width: 3.5rem; text-align: right; }
  .pickrow { gap: 0.4rem; align-items: center; margin: 0.3rem 0; }
  .bad { color: var(--bad-text); }
  button.on { border-color: var(--accent); color: var(--accent); }
  /* v0.22.12: on a phone the name and numbers get the whole first row; the count and the button go below. */
  @media (max-width: 480px) { .one { flex-wrap: wrap; } .grow { flex: 1 1 calc(100% - 40px); } .qty { margin-left: auto; min-width: 0; } }
</style>
