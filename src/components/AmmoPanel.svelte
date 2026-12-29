<script lang="ts">
  // v0.43.5: what lies in the ammunition slot: arrows, bolts and shot (before: Quiver.svelte, arrows only). Buy or craft them,
  // then pick which to shoot of each kind, or let the game use the strongest.
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { AMMO_KINDS, ammoKind } from '../lib/ammo';
  import { game, setArrows } from '../lib/game.svelte';
  import { num } from '../lib/num';
  import { AMMO_TEXT, ammoCount, DMG_INFO, itemTier, pickOf, wearLevel, type DmgType } from '../lib/types';

  const me = $derived(game.me!);
  /** What the weapon in hand shoots; null when it shoots nothing. */
  const used = $derived(me.gear?.ammo_kind ?? null);
  const shooting = $derived(me.gear?.arrow_id ?? null);
  const held = $derived(
    (me.quiver ?? [])
      .map((a) => ({ ...a, t: game.arrowTypes[a.id] }))
      .filter((a) => a.t && a.qty > 0),
  );
  /** A kind is listed when some of it is held, or when the weapon in hand asks for it. */
  const groups = $derived(
    AMMO_KINDS.map((kind) => ({ kind, list: held.filter((a) => ammoKind(a.id) === kind).sort((a, b) => b.t.atk - a.t.atk || b.t.min_level - a.t.min_level) }))
      .filter((g) => g.list.length > 0 || g.kind === used),
  );
  const dmg = (t: string | null | undefined) => (t && t in DMG_INFO ? DMG_INFO[t as DmgType] : null);
</script>

<div class="panel ammo">
  <h3>Ammunition<Info>Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells arrows; bolts and shot are made at the Ranged Workshop. With none left, the weapon hits for 60%.</Info></h3>
  {#if groups.length === 0}
    <p class="small muted">Empty. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot.</p>
  {/if}
  {#each groups as g (g.kind)}
    <div class="spread kind">
      <strong>{AMMO_TEXT[g.kind].name}</strong>
      <span class="small muted">{ammoCount(g.kind, g.list.reduce((s, a) => s + a.qty, 0))}</span>
    </div>
    {#if g.list.length === 0}
      <p class="small bad">{AMMO_TEXT[g.kind].where}</p>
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
            <span class={a.t.rarity}>{a.t.name.replace(/^(Quiver|Case|Pouch) of /, '')}</span>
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
  {#if !used && groups.length > 0}<p class="small muted">Equip a bow, a crossbow or a gun to shoot.</p>{/if}
</div>

<style>
  .ammo h3 { margin: 0; }
  .kind { margin-top: 0.5rem; }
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
