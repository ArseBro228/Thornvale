<script lang="ts">
  // v0.9.8: the quiver. Arrows live here, not in a hand: buy quivers at the Fletcher or craft them
  // at the Workshop, then pick which kind to shoot.
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { game, setArrows } from '../lib/game.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { DMG_INFO, itemTier, wearLevel, type DmgType } from '../lib/types';

  let { compact = false }: { compact?: boolean } = $props();
  const me = $derived(game.me!);
  const quiver = $derived(me.quiver ?? []);
  const kinds = $derived(
    quiver
      .map((a) => ({ ...a, t: game.arrowTypes[a.id] }))
      .filter((a) => a.t)
      .sort((a, b) => b.t.atk - a.t.atk || b.t.min_level - a.t.min_level),
  );
  const total = $derived(quiver.reduce((s, a) => s + a.qty, 0));
  const shooting = $derived(me.gear?.arrow_id ?? null);
  const hasBow = $derived(me.gear?.grip === 'bow' || me.gear?.grip === 'bow_empty');
  const dmg = (t: string | null | undefined) => (t && t in DMG_INFO ? DMG_INFO[t as DmgType] : null);
</script>

<div class="panel quiver" class:compact>
  <div class="spread">
    <h3>🏹 Quiver{#if !compact}<Info>Arrows have their own storage and take no bag space. A bow fills both hands and shoots one arrow per hit, used up when the fight ends. Buy quivers at the Fletcher or make them at the Ranged Workshop: each adds its arrows here. With an empty quiver a bow hits for 60%.</Info>{/if}</h3>
    <span class="small muted">{total.toLocaleString()} arrow{total === 1 ? '' : 's'}</span>
  </div>
  {#if kinds.length === 0}
    <p class="small muted">Empty. The Fletcher in the Hearthmoor market sells arrows by the quiver.</p>
  {:else}
    <div class="row small pickrow">
      <span class="muted">Shoot:</span>
      <button class="small" class:on={!me.arrow_pick} disabled={game.busy || !!me.battle} onclick={() => setArrows(null)}>Strongest I can use</button>
    </div>
    {#each kinds as a (a.id)}
      {@const low = wearLevel(a.t.min_level) > me.character.level}
      {@const d = dmg(a.t.atk_type)}
      <div class="arrow" class:now={shooting === a.id && hasBow}>
        <ItemIcon kind="arrows" rarity={a.t.rarity} size={26} />
        <div class="grow">
          <span class={a.t.rarity}>{a.t.name.replace(/^Quiver of /, '')}</span>
          <span class="small muted">+{a.t.atk} attack{d ? ` · ${d.icon} ${d.name}` : ''} · <Metal t={itemTier(a.t)} /> · lv {a.t.min_level}</span>
          {#if low}<span class="small bad"> · needs level {wearLevel(a.t.min_level)}</span>{/if}
        </div>
        <strong class="qty">{a.qty.toLocaleString()}</strong>
        {#if shooting === a.id && hasBow}<span class="small good">nocked</span>{/if}
        <button class="small" class:on={me.arrow_pick === a.id} disabled={game.busy || low || !!me.battle || me.arrow_pick === a.id} onclick={() => setArrows(a.id)}>
          {me.arrow_pick === a.id ? 'Picked' : 'Shoot these'}
        </button>
      </div>
    {/each}
    {#if !hasBow}<p class="small muted">Equip a bow to shoot them.</p>{/if}
  {/if}
</div>

<style>
  .quiver h3 { margin: 0; }
  .arrow { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.2rem; border-bottom: 1px solid var(--line); }
  .arrow:last-of-type { border-bottom: none; }
  .arrow.now { background: color-mix(in srgb, var(--good) 8%, transparent); }
  .grow { flex: 1; min-width: 0; }
  .qty { min-width: 3.5rem; text-align: right; }
  .pickrow { gap: 0.4rem; align-items: center; margin: 0.3rem 0; }
  button.on { border-color: var(--accent); color: var(--accent); }
  /* v0.22.12: on a phone the arrow's name and numbers get the whole first row; the count and the button go below. */
  @media (max-width: 480px) { .arrow { flex-wrap: wrap; } .grow { flex: 1 1 calc(100% - 40px); } .qty { margin-left: auto; min-width: 0; } }
</style>
