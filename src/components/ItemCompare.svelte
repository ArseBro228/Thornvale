<script lang="ts">
  // v0.13.1: what an item needs (each requirement ticked or crossed for your hero) and how it compares,
  // stat by stat, with what you wear in that slot.
  import { __t } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { itemGlyph } from '../lib/icons';
  import { itemNums, numRows, numText } from '../lib/itemnums';
  import { PROF_LABEL, SLOT_LABEL, profLevel, rarityName, wearLevel, type InventoryEntry } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';

  let { e, compare = false }: { e: InventoryEntry; compare?: boolean } = $props();
  const me = $derived(game.me!);
  const c = $derived(me.character);

  /** Every requirement, met or not. */
  const reqs = $derived.by(() => {
    const t = e.item, s = me.stats, out: { label: string; ok: boolean }[] = [];
    const lv = wearLevel(t.min_level ?? 1); // item level 75 and more asks for 70
    if (lv > 1) out.push({ label: __t('Level {0}', [lv]), ok: c.level >= lv });
    if (t.req_str) out.push({ label: __t('{0} Strength', [t.req_str]), ok: s.str >= t.req_str });
    if (t.req_agi) out.push({ label: __t('{0} Agility', [t.req_agi]), ok: s.agi >= t.req_agi });
    if (t.req_int) out.push({ label: __t('{0} Intellect', [t.req_int]), ok: s.intellect >= t.req_int });
    if (t.req_dex) out.push({ label: `${t.req_dex} Dexterity`, ok: (s.dex ?? 0) >= t.req_dex });
    if (t.prof && (t.prof_level ?? 0) > 0)
      out.push({ label: `${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`, ok: profLevel(me.profs?.[t.prof]) >= (t.prof_level ?? 0) });
    return out;
  });
  const canWear = $derived(reqs.every((r) => r.ok));

  /** What you wear in the place this item would go (both rings, both hands...). */
  const worn = $derived.by(() => {
    const s = e.item.slot;
    const same = me.inventory.filter((w) => w.equipped && (w.item.slot === s ||
      ((s === 'weapon' || s === 'shield') && (w.equip_slot === 'hand1' || w.equip_slot === 'hand2'))));
    return same;
  });
  let against = $state<number | null>(null);
  const vs = $derived(worn.find((w) => w.id === against) ?? worn[0] ?? null);
  const a = $derived(itemNums(e));
  const b = $derived(vs ? itemNums(vs) : {});
  const rows = $derived(numRows(a, b));
</script>

{#if reqs.length}
  <div class="reqs small">
    <span class="muted">Needs</span>
    {#each reqs as r (r.label)}<span class="req" class:ok={r.ok} class:no={!r.ok}>{r.ok ? '✓' : '✗'} {r.label}</span>{/each}
    {#if !canWear}<span class="bad">· you can't wear it yet</span>{/if}
  </div>
{:else}
  <div class="reqs small"><span class="good">✓ No requirements</span></div>
{/if}

{#if compare}
  <div class="cmp">
    {#if vs}
      <div class="cols">
        <span></span>
        <span class="hd">This</span>
        <span class="hd">
          {#if worn.length > 1}
            <select bind:value={against} aria-label="Compare with">
              {#each worn as w (w.id)}<option value={w.id}>{w.name ?? w.item.name}</option>{/each}
            </select>
          {:else}
            <span class="wn"><ItemIcon kind={itemGlyph(vs.item, game.weaponTypes)} rarity={vs.rarity ?? vs.item.rarity} size={18} /> {vs.name ?? vs.item.name}</span>
          {/if}
        </span>
        <span class="hd">±</span>
        {#each rows as r (r.key)}
          {@const d = (a[r.key] ?? 0) - (b[r.key] ?? 0)}{@const same = Math.abs(d) < 1e-6}
          <span class="lb">{r.label}</span>
          <span>{numText(r, a[r.key] ?? 0)}</span>
          <span class="muted">{numText(r, b[r.key] ?? 0)}</span>
          <span class:good={!same && (r.low ? d < 0 : d > 0)} class:bad={!same && (r.low ? d > 0 : d < 0)}>{same ? '=' : `${d > 0 ? '▲' : '▼'} ${numText(r, Math.abs(d))}`}</span>
        {/each}
      </div>
      <p class="small muted">Worn: {rarityName(vs.rarity ?? vs.item.rarity)} {SLOT_LABEL[vs.item.slot] ?? vs.item.slot}{vs.max_durability ? `, durability ${vs.durability}/${vs.max_durability}` : ''}.</p>
    {:else}
      <p class="small muted">You wear nothing in that slot: everything it gives is a gain.</p>
    {/if}
  </div>
{/if}

<style>
  .reqs { display: flex; flex-wrap: wrap; gap: 0.25rem 0.45rem; align-items: center; }
  .req { border-radius: 999px; padding: 0 0.45rem; border: 1px solid var(--line); }
  .req.ok { color: var(--good, #7fbf6a); border-color: color-mix(in srgb, #7fbf6a 40%, transparent); }
  .req.no { color: var(--bad, #e06a5a); border-color: color-mix(in srgb, #e06a5a 50%, transparent); }
  .cmp { border-top: 1px dashed var(--line); padding-top: 0.35rem; margin-top: 0.2rem; }
  .cols { display: grid; grid-template-columns: auto 1fr 1fr auto; gap: 0.15rem 0.6rem; font-size: 0.82rem; align-items: center; }
  .hd { font-size: max(0.72rem, var(--fs-min)); color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; min-width: 0; }
  .hd select { font-size: max(0.75rem, var(--fs-min)); max-width: 100%; padding: 0.1rem; }
  .wn { display: inline-flex; gap: 0.25rem; align-items: center; text-transform: none; letter-spacing: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
  .lb { color: var(--muted); }
</style>
