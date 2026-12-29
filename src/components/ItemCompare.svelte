<script lang="ts">
  // v0.13.1: what an item needs (each requirement ticked or crossed for your hero) and how it compares,
  // stat by stat, with what you wear in that slot.
  import { __t } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { freeWords, PLACE_LABEL, placeOf, placesOf, swapDiff, swapNums, swapOf, swapWords, together, wornOf } from '../lib/gearslots';
  import { numRows, numText } from '../lib/itemnums';
  import { PROF_LABEL, SLOT_LABEL, profLevel, rarityName, wearLevel, type EquipSlot, type InventoryEntry } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';

  let { e, compare = false, place = null }: { e: InventoryEntry; compare?: boolean; /** where it would go, when that is settled */ place?: EquipSlot | null } = $props();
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

  // v0.42.1: measured with what really comes off: a free finger is a gain, a two-handed weapon stands against both hands. Another worn
  // piece can be picked for a look; a two-hander takes both off whatever is picked.
  const on = $derived(wornOf(me.inventory));
  /** What you wear in the places this item could go to (both rings, both hands...). */
  const worn = $derived(placesOf(e).flatMap((s) => on[s] ?? []));
  let picked = $state<EquipSlot | null>(null);
  const swap = $derived(swapOf(on, e, picked ?? place));
  const a = $derived(together(e));
  const b = $derived(swapNums(swap));
  // In the hands the change is not always the difference of the two pieces: swapWords() says why.
  const diff = $derived(swapDiff(on, e, swap));
  const rows = $derived(numRows(a, b));
  const free = $derived(swap.free && rows.every((r) => Math.abs((diff[r.key] ?? 0) - (a[r.key] ?? 0)) < 1e-6));
  const nameOf = (w: InventoryEntry) => w.name ?? w.item.name;
</script>

{#if reqs.length}
  <div class="reqs small">
    <span class="muted">Needs</span>
    {#each reqs as r}<span class="req" class:ok={r.ok} class:no={!r.ok}>{r.ok ? '✓' : '✗'} {r.label}</span>{/each}
  </div>
{:else}
  <div class="reqs small"><span class="good">✓ No requirements</span></div>
{/if}

{#if compare}
  <div class="cmp">
    {#if free}
      <p class="small"><span class="good">▲</span> <strong>{freeWords(on, swap)}:</strong>{' '}everything it gives is a gain.</p>
    {:else}
      <div class="cols">
        <!-- The worn piece has a line of its own: in the head of its column a long name was cut off after a few letters. -->
        {#if swap.on && !swap.also}
          <span class="who">
            {#if worn.length > 1}
              <select value={placeOf(swap.on)} onchange={(ev) => (picked = ev.currentTarget.value as EquipSlot)} aria-label="Compare with">
                {#each worn as w (w.id)}<option value={placeOf(w)}>{nameOf(w)}</option>{/each}
              </select>
            {:else}<ItemIcon e={swap.on} size={18} /> <span>{nameOf(swap.on)}</span>{/if}
          </span>
        {/if}
        <span></span>
        <span class="hd">This</span>
        <span class="hd">
          {#if !swap.on}{PLACE_LABEL[swap.at!]}
          {:else if swap.also}<span class="wn"><ItemIcon e={swap.on} size={18} /><ItemIcon e={swap.also} size={18} /> {__t('Both hands')}</span>
          {:else}Worn{/if}
        </span>
        <span class="hd">±</span>
        {#each rows as r (r.key)}
          {@const d = diff[r.key] ?? 0}{@const same = Math.abs(d) < 1e-6}
          <span class="lb">{r.label}</span>
          <span>{numText(r, a[r.key] ?? 0)}</span>
          <span class="muted">{numText(r, b[r.key] ?? 0)}</span>
          <span class:good={!same && (r.low ? d < 0 : d > 0)} class:bad={!same && (r.low ? d > 0 : d < 0)}>{same ? '=' : `${d > 0 ? '▲' : '▼'} ${numText(r, Math.abs(d))}`}</span>
        {/each}
      </div>
      {#if swap.on && swap.also}<p class="small muted">{__t('It takes both hands: instead of {0} and {1}.', [nameOf(swap.on), nameOf(swap.also)])}</p>
      {:else if swap.on}<p class="small muted">Worn: {rarityName(swap.on.rarity ?? swap.on.item.rarity)} · {SLOT_LABEL[swap.on.item.slot] ?? swap.on.item.slot}{swap.on.max_durability ? `, durability ${swap.on.durability}/${swap.on.max_durability}` : ''}.{#if picked && swapOf(on, e, place).free}{' '}<button class="link small" onclick={() => (picked = null)}>{__t('Put it on the free place instead')}</button>{/if}</p>{/if}
      {#each swapWords(on, e, swap) as w}<p class="small muted">{w}.</p>{/each}
    {/if}
    {#if swap.free}{#each worn as w (w.id)}<button class="link small inst" onclick={() => (picked = placeOf(w)!)}>{__t('Instead of {0}', [nameOf(w)])} ▾</button>{/each}{/if}
  </div>
{/if}

<style>
  .reqs { display: flex; flex-wrap: wrap; gap: 0.25rem 0.45rem; align-items: center; }
  .req { border-radius: 999px; padding: 0 0.45rem; border: 1px solid var(--line); }
  .req.ok { color: var(--good, #7fbf6a); border-color: color-mix(in srgb, #7fbf6a 40%, transparent); }
  .req.no { color: var(--bad-text); border-color: color-mix(in srgb, #e06a5a 50%, transparent); }
  .cmp { border-top: 1px dashed var(--line); padding-top: 0.35rem; margin-top: 0.2rem; }
  .cols { display: grid; grid-template-columns: auto 1fr minmax(min-content, 1fr) auto; gap: 0.15rem 0.6rem; font-size: 0.82rem; align-items: center; }
  .hd { font-size: max(0.72rem, var(--fs-min)); color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; min-width: 0; }
  .who { grid-column: 1 / -1; display: flex; align-items: center; gap: 0.3rem; min-width: 0; line-height: 1.25; }
  .who > span { min-width: 0; overflow-wrap: anywhere; }
  .who select { font-size: max(0.75rem, var(--fs-min)); max-width: 100%; min-width: 0; padding: 0.1rem; }
  .wn { display: inline-flex; gap: 0.25rem; align-items: center; text-transform: none; letter-spacing: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
  .lb { color: var(--muted); }
  .inst { display: block; min-height: 32px; text-align: left; }
  .good { color: var(--good); } .bad { color: var(--bad-text); }
</style>
