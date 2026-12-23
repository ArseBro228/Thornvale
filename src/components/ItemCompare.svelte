<script lang="ts">
  // v0.13.1: what an item needs (each requirement ticked or crossed for your hero) and how it compares,
  // stat by stat, with what you wear in that slot.
  import { __t } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { itemGlyph } from '../lib/icons';
  import { BONUS_INFO, PROF_LABEL, SLOT_LABEL, STAT_NAMES, profLevel, rarityName, type InventoryEntry } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';

  let { e, compare = false }: { e: InventoryEntry; compare?: boolean } = $props();
  const me = $derived(game.me!);
  const c = $derived(me.character);

  /** Every requirement, met or not. */
  const reqs = $derived.by(() => {
    const t = e.item, s = me.stats, out: { label: string; ok: boolean }[] = [];
    if ((t.min_level ?? 1) > 1) out.push({ label: __t('Level {0}', [t.min_level]), ok: c.level >= t.min_level });
    if (t.req_str) out.push({ label: __t('{0} Strength', [t.req_str]), ok: s.str >= t.req_str });
    if (t.req_agi) out.push({ label: __t('{0} Agility', [t.req_agi]), ok: s.agi >= t.req_agi });
    if (t.req_int) out.push({ label: __t('{0} Intellect', [t.req_int]), ok: s.intellect >= t.req_int });
    if (t.req_dex) out.push({ label: `${t.req_dex} Dexterity`, ok: (s.dex ?? 0) >= t.req_dex });
    if (t.prof && (t.prof_level ?? 0) > 0)
      out.push({ label: `${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`, ok: profLevel(me.profs?.[t.prof]) >= (t.prof_level ?? 0) });
    return out;
  });
  const canWear = $derived(reqs.every((r) => r.ok));

  type Row = { key: string; label: string; pct?: boolean; /** less is better (damage taken) */ low?: boolean };
  const ROWS: Row[] = [
    { key: 'atk', label: 'Attack' }, { key: 'def', label: 'Armor' }, { key: 'spell_power', label: 'Spell power', pct: true },
    { key: 'str', label: STAT_NAMES.str }, { key: 'agi', label: STAT_NAMES.agi }, { key: 'intellect', label: STAT_NAMES.intellect },
    { key: 'vit', label: STAT_NAMES.vit }, { key: 'speed', label: 'Attack speed' }, { key: 'hp_pct', label: 'Max HP', pct: true },
    { key: 'crit', label: 'Critical hit', pct: true }, { key: 'dodge', label: 'Dodge', pct: true }, { key: 'double', label: 'Double strike', pct: true },
    { key: 'lifesteal', label: 'Lifesteal', pct: true }, { key: 'spikes', label: 'Spikes', pct: true }, { key: 'capacity', label: 'Bag slots' },
    { key: 'res_capacity', label: 'Resource capacity' },
    { key: 'summon_dmg', label: 'Summon damage', pct: true }, { key: 'summon_hp', label: 'Summon health', pct: true },
    { key: 'ally_dmg', label: 'Companion damage', pct: true }, { key: 'ally_hp', label: 'Companion health', pct: true },
    ...Object.entries(BONUS_INFO).filter(([, b]) => b.group === 'Living').map(([key, b]) => ({ key, label: b.label, pct: true, low: key.endsWith(':taken') })),
  ];
  /** Numbers an item gives: base stats after quality, plus its rolled bonuses. */
  function nums(x: InventoryEntry): Record<string, number> {
    const t = x.item as unknown as Record<string, number>, q = x.quality_mult ?? 1, o: Record<string, number> = {};
    for (const k of ['atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'capacity', 'res_capacity']) if (t[k]) o[k] = Math.round(Number(t[k]) * q);
    if (t.speed) o.speed = Number(t.speed);
    if (t.spell_power) o.spell_power = Number(t.spell_power);
    for (const [k, v] of Object.entries((x.item.mods ?? {}) as Record<string, number>)) o[k] = Number(v) * q;
    if (t.spikes) o.spikes = Number(t.spikes) * q;
    for (const [k, v] of Object.entries(x.bonus ?? {})) o[k] = (o[k] ?? 0) + Number(v);
    return o;
  }
  /** What you wear in the place this item would go (both rings, both hands...). */
  const worn = $derived.by(() => {
    const s = e.item.slot;
    const same = me.inventory.filter((w) => w.equipped && (w.item.slot === s ||
      ((s === 'weapon' || s === 'shield') && (w.equip_slot === 'hand1' || w.equip_slot === 'hand2'))));
    return same;
  });
  let against = $state<number | null>(null);
  const vs = $derived(worn.find((w) => w.id === against) ?? worn[0] ?? null);
  const a = $derived(nums(e));
  const b = $derived(vs ? nums(vs) : {});
  const rows = $derived(ROWS.filter((r) => (a[r.key] ?? 0) !== 0 || (b[r.key] ?? 0) !== 0));
  const fmt = (r: Row, v: number) => (v === 0 ? '–' : r.pct ? `${Math.round(v * 1000) / 10}%` : r.key === 'speed' ? String(Math.round(v * 100) / 100) : String(Math.round(v)));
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
          {@const d = (a[r.key] ?? 0) - (b[r.key] ?? 0)}
          <span class="lb">{r.label}</span>
          <span>{fmt(r, a[r.key] ?? 0)}</span>
          <span class="muted">{fmt(r, b[r.key] ?? 0)}</span>
          <span class:good={r.low ? d < 0 : d > 0} class:bad={r.low ? d > 0 : d < 0}>{d === 0 ? '=' : `${d > 0 ? '▲' : '▼'} ${fmt(r, Math.abs(d))}`}</span>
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
