<script lang="ts">
  import { allocate, equip, game, linkEmail, repair, sell, signOut, unequip } from '../lib/game.svelte';
  import { CLASSES, STAT_NAMES, describeBonus, type BonusKey, type InventoryEntry, type StatId } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const equipped = $derived(me.inventory.filter((i) => i.equipped));
  const bag = $derived(me.inventory.filter((i) => !i.equipped));
  const isGuest = $derived(Boolean(game.session?.user.is_anonymous));
  let email = $state('');

  const statIds: StatId[] = ['str', 'agi', 'intellect', 'vit'];

  // Lifetime combat numbers, summed over every monster.
  const totals = $derived(
    Object.values(me.records).reduce(
      (a, r) => ({
        fights: a.fights + r.fights,
        kills: a.kills + r.kills,
        deaths: a.deaths + r.deaths,
        dealt: a.dealt + r.dmg_dealt,
        taken: a.taken + r.dmg_taken,
        crits: a.crits + r.crits,
        best: Math.max(a.best, r.best_hit),
      }),
      { fights: 0, kills: 0, deaths: 0, dealt: 0, taken: 0, crits: 0, best: 0 },
    ),
  );

  /** Base stats after quality, then the rolled bonus attributes. */
  function baseStats(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`+${Math.round(t.atk * q)} attack`);
    if (t.def) parts.push(`+${Math.round(t.def * q)} armor`);
    for (const s of statIds) if (t[s]) parts.push(`+${Math.round(t[s] * q)} ${STAT_NAMES[s]}`);
    if (t.speed) parts.push(`+${t.speed} attack speed`);
    return parts.join(', ');
  }
  const bonusList = (e: InventoryEntry) =>
    Object.entries(e.bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));
  const broken = (e: InventoryEntry) => e.durability !== null && e.durability <= 0;
  const totalRepair = $derived(me.inventory.reduce((a, e) => a + (e.repair_cost ?? 0), 0));
</script>

<div class="stack">
  <div class="panel stack">
    <div class="spread">
      <h2>{c.name}</h2>
      <span class="muted">Level {c.level} {CLASSES[c.class].name}</span>
    </div>
    <div class="grid">
      {#each statIds as s (s)}
        <div class="stat">
          <span>{STAT_NAMES[s]}{CLASSES[c.class].primary === s ? ' ★' : ''}</span>
          <strong>{me.stats[s]}</strong>
          {#if c.stat_points > 0}
            <button aria-label="Add a point to {STAT_NAMES[s]}" disabled={game.busy} onclick={() => allocate(s)}>+</button>
          {/if}
        </div>
      {/each}
    </div>
    {#if c.stat_points > 0}
      <p class="good small">{c.stat_points} stat points to spend. ★ marks your class's main stat.</p>
    {/if}
    <p class="small muted">
      Attack {me.stats.atk} · Armor {me.stats.def} · Max HP {me.stats.max_hp} · Crit {Math.round(me.stats.crit * 100)}% ·
      Dodge {Math.round(me.stats.dodge * 100)}% · Attack speed {me.stats.speed.toFixed(2)} · Double strike {Math.round((me.stats.double ?? 0) * 100)}% · Kills {c.kills}
    </p>
  </div>

  <div class="panel">
    <h3>Combat record</h3>
    <p class="small">
      Fights {totals.fights} · Won {totals.kills} · Lost {totals.deaths} · Damage dealt {totals.dealt.toLocaleString()} ·
      Damage taken {totals.taken.toLocaleString()} · Crits {totals.crits} · Best hit {totals.best}
    </p>
    <p class="muted small">Per-monster records are on the Adventure tab. Counted from v0.1.3.</p>
  </div>

  {#snippet itemInfo(e: InventoryEntry)}
    <div class="grow">
      <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
      <span class="muted small">{e.rarity ?? e.item.rarity}{e.item.min_level > c.level ? ` · needs lv ${e.item.min_level}` : ''}</span>
      <div class="muted small">{baseStats(e)}</div>
      {#each bonusList(e) as b (b)}<div class="small bonus">{b}</div>{/each}
      {#if e.max_durability}
        <div class="small" class:bad={broken(e)} class:muted={!broken(e)}>
          Durability {e.durability}/{e.max_durability}{broken(e) ? ' · broken, gives nothing' : ''}
        </div>
      {/if}
      {#if e.item.flavor}<div class="muted small"><em>{e.item.flavor}</em></div>{/if}
    </div>
  {/snippet}

  <div class="panel">
    <div class="spread">
      <h3>Equipped</h3>
      {#if totalRepair > 0}
        <button class="small" disabled={game.busy || me.character.gold < totalRepair} onclick={() => repair()}>Repair all ({totalRepair}g)</button>
      {/if}
    </div>
    {#each ['weapon', 'armor', 'trinket'] as slot (slot)}
      {@const e = equipped.find((i) => i.item.slot === slot)}
      <div class="item">
        <span class="slot muted small">{slot}</span>
        {#if e}
          {@render itemInfo(e)}
          <div class="row">
            {#if e.repair_cost > 0}<button disabled={game.busy || me.character.gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {e.repair_cost}g</button>{/if}
            <button disabled={game.busy} onclick={() => unequip(e.id)}>Remove</button>
          </div>
        {:else}
          <span class="grow muted">empty</span>
        {/if}
      </div>
    {/each}
  </div>

  <div class="panel">
    <h3>Bag ({bag.length})</h3>
    {#if bag.length === 0}<p class="muted small">Nothing yet. Monsters drop gear. No two drops are quite the same.</p>{/if}
    {#each bag as e (e.id)}
      <div class="item">
        <span class="slot muted small">{e.item.slot}</span>
        {@render itemInfo(e)}
        <div class="row">
          {#if e.repair_cost > 0}<button disabled={game.busy || me.character.gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {e.repair_cost}g</button>{/if}
          <button disabled={game.busy || e.item.min_level > c.level} onclick={() => equip(e.id)}>Equip</button>
          <button disabled={game.busy} onclick={() => sell(e.id)}>Sell {e.value ?? e.item.value}g</button>
        </div>
      </div>
    {/each}
  </div>

  <div class="panel stack">
    <h3>Account</h3>
    {#if isGuest}
      <p class="small">You are playing as a guest. Add an email so you can keep this hero on any device.</p>
      <form
        class="row"
        onsubmit={(e) => {
          e.preventDefault();
          if (email) void linkEmail(email);
        }}
      >
        <input type="email" bind:value={email} placeholder="you@example.com" required style="flex:1" />
        <button type="submit">Save my hero</button>
      </form>
    {:else}
      <p class="small muted">Signed in as {game.session?.user.email}</p>
    {/if}
    <button class="link small" onclick={signOut}>Sign out</button>
  </div>
</div>

<style>
  .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 0.5rem; }
  .stat { display: flex; align-items: center; gap: 0.5rem; background: var(--panel-2); border-radius: 8px; padding: 0.4rem 0.6rem; }
  .stat span { flex: 1; }
  .stat button { min-height: 30px; padding: 0 0.6rem; }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .slot { width: 4.5rem; text-transform: capitalize; }
  .grow { flex: 1; min-width: 10rem; }
  .bonus { color: var(--uncommon); }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
</style>
