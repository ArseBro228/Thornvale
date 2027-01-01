<script lang="ts">
  // v0.37.8: a piece you love goes one tier up and keeps everything on it. Weapons, shields and armor at the three gear workshops, jewelry at the Jewelry Workshop,
  // tools at the General Workshop (v0.43.1).
  import { supabase } from '../lib/supabase';
  import { game, reforgeItem, toast } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { have } from '../lib/bench.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { dressed, pictureFor } from '../lib/gearlook';
  import { itemNums, numRows, numText } from '../lib/itemnums';
  import { noReforge } from '../lib/forgerules';
  import { temperFamily } from '../lib/temper';
  import { itemTier, PROF_LABEL, profLevel, wearLevel, type InventoryEntry, type ItemTemplate, type Station } from '../lib/types';
  import { screen } from '../lib/screen.svelte';
  import { matColor, bodyFamily } from '../lib/temper';
  import type { BenchStep } from '../lib/benchsteps';
  import BenchCost from './BenchCost.svelte';
  import BenchDesk from './BenchDesk.svelte';
  import ForgeArt from './ForgeArt.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import Metal from './Metal.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import PickRow from './PickRow.svelte';
  import TemperMark from './TemperMark.svelte';

  let { station }: { station: Station } = $props();
  const me = $derived(game.me!);
  const GEAR = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet'], JEWELS = ['ring', 'necklace', 'artifact'];
  const LAST = 18;
  const fits = $derived(me.inventory.filter((e) => !noReforge(e.item) && (station === 'jewelry' ? JEWELS : station === 'general' ? ['tool'] : GEAR).includes(e.item.slot)));   // v0.44.3, v0.45.7: an exclusive piece only if its maker allows it
  const wornN = $derived(fits.filter((e) => e.equipped).length);
  const pieces = $derived(fits.filter((e) => !e.equipped && itemTier(e.item) < LAST).sort((a, b) => itemTier(b.item) - itemTier(a.item) || b.item.min_level - a.item.min_level || a.id - b.id));
  let pickedId = $state<number | null>(null);
  const e = $derived(pieces.find((x) => x.id === pickedId) ?? pieces[0]);
  let keep = $state(true);
  /** v0.39.3: phones: the sheet with the pieces is open. */
  let choosing = $state(false);
  const up = $derived(e?.upgrade ?? 0);
  /** A tool has no item level to speak of: it goes by its tier. */
  const rank = (x: InventoryEntry) => (x.item.slot === 'tool' ? __t('tier {0}', [itemTier(x.item)]) : __t('level {0}', [x.item.min_level]));
  const uid = $props.id();

  interface Look {
    inputs: Record<string, number>; gold: number; /** what the +N costs on the new tier */ smith: number; prof: string; need: number; have: number; tier: number;
    item: ItemTemplate; name: string; piece: Pick<InventoryEntry, 'bonus' | 'temper_bonus' | 'heart_bonus' | 'upgrade' | 'quality_mult'>;
  }
  let look = $state<{ key: string; l: Look | null; err: string } | null>(null);
  const key = $derived(e ? `${e.id}:${e.item.id}:${e.upgrade ?? 0}:${e.temper ?? ''}:${e.heart ?? ''}:${JSON.stringify(e.bonus)}:${up ? keep : true}` : '');
  $effect(() => {
    const k = key, id = e?.id;
    if (!k || id === undefined || look?.key === k) return;
    void supabase.rpc('reforge_look', { p_inv: id, p_keep: up ? keep : true }).then(({ data, error }) => {
      if (k === key) look = { key: k, l: error ? null : (data as Look), err: error ? errText(error) : '' };
    });
  });
  const l = $derived(look?.key === key ? look.l : null);
  const after = $derived(l && e ? { ...e, item: l.item, name: l.name, ...l.piece } : null);
  const a = $derived(e ? itemNums(e) : {});
  const b = $derived(after ? itemNums(after) : {});
  const rows = $derived(numRows(a, b));
  const grown = $derived(rows.filter((r) => Math.abs((a[r.key] ?? 0) - (b[r.key] ?? 0)) > 1e-6));
  const same = $derived(rows.filter((r) => !grown.includes(r)));

  const own = $derived(ownAt(station));
  const above = $derived(!!l && !!own && l.tier > own.tier);
  const fee = $derived(l ? Math.ceil(l.gold * (own?.pct ?? 1)) : 0);
  const total = $derived(fee + (l?.smith ?? 0));
  const mats = $derived(Object.entries(l?.inputs ?? {}));
  const able = $derived(!!l && !above && l.have >= l.need && mats.every(([k, n]) => have(k) >= n) && me.character.gold >= total);
  /** What the hero lacks to wear the new piece. */
  const lacks = $derived.by(() => {
    if (!l) return [];
    const t = l.item, s = me.stats, out: string[] = [];
    if (me.character.level < wearLevel(t.min_level)) out.push(__t('level {0}', [wearLevel(t.min_level)]));
    if (t.req_str && s.str < t.req_str) out.push(__t('{0} Strength', [t.req_str]));
    if (t.req_dex && (s.dex ?? 0) < t.req_dex) out.push(__t('{0} Dexterity', [t.req_dex]));
    if (t.req_agi && s.agi < t.req_agi) out.push(__t('{0} Agility', [t.req_agi]));
    if (t.req_int && s.intellect < t.req_int) out.push(__t('{0} Intellect', [t.req_int]));
    if (t.prof && profLevel(me.profs?.[t.prof]) < (t.prof_level ?? 0)) out.push(`${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`);
    return out;
  });
  // v0.42.1: a PC: the new piece, its price and the button on the desk (BenchDesk.svelte), beside it the line of the piece with its list, and what changes under it.
  const steps = $derived<BenchStep[]>(!e ? [] : [{ id: 'piece', label: __t('Piece'), value: e.name ?? '', sub: rank(e), right: __t('{0} in the bag', [pieces.length]) }]);
  // svelte-ignore state_referenced_locally
  let at = $state<string | null>(pieces.length > 1 ? 'piece' : null);
  /** Why the button is off, when it is not the price: that stands in red above it. */
  const why = $derived(able || !l ? null : __t('Something is missing: it stands in red.'));
  async function go() {
    if (!e || !l) return;
    const id = e.id, name = await reforgeItem(id, station, up ? keep : true, e.item.id);
    if (name) { pickedId = id; toast(__t('Reforged: {0}.', [name])); }
  }
</script>

{#snippet drawn(x: InventoryEntry)}
  {@const look = dressed(x)}
  {#if temperFamily(x.item)}<ForgeArt picture={pictureFor(x.item)} body={look.ink.b} temper={look.ink.t} heart={look.heart} wood={look.ink.w} label={x.name} rich={look.rich} />
  {:else}<ItemIcon e={x} size={84} />{/if}
{/snippet}

{#snippet price(l: Look)}
          <BenchCost mats={mats.map(([id, n]) => ({ id, n }))} gold={total} {above} skill={l.need > 0 ? { name: PROF_LABEL[l.prof] ?? l.prof, need: l.need, have: l.have } : null} />
          {#if up}
            <label class="small keep"><input type="checkbox" bind:checked={keep} /><span>Keep the +{up} of the smith{#if keep && l.smith}: {l.smith.toLocaleString()} gold of the price{/if}</span></label>
          {/if}
          <button class="primary go" disabled={game.busy || !able} aria-describedby={why ? uid : undefined} onclick={go}>Reforge it</button>
          {#if why}<p class="small bad" id={uid}>{why}</p>{/if}
{/snippet}
{#snippet changes(e: InventoryEntry)}
        {#if look?.key === key && look.err}
          <p class="bad small">{look.err}</p>
        {:else if !l || !after}
          <p class="muted small">Looking at the piece…</p>
        {:else}
          {#if screen.phone}<h5><span class={after.rarity ?? after.item.rarity}>{after.name}</span></h5>{/if}
          <div class="cols" role="table" aria-label="Before and after">
            <span class="hd"></span><span class="hd">Now</span><span class="hd">After</span><span class="hd">±</span>
            {#if e.item.slot !== 'tool'}<span class="lb">Item level</span><span class="muted">{e.item.min_level}</span><span>{after.item.min_level}</span><span class="good">▲ {after.item.min_level - e.item.min_level}</span>{/if}
            {#each grown as r (r.key)}
              {@const d = (b[r.key] ?? 0) - (a[r.key] ?? 0)}
              <span class="lb">{r.label}</span><span class="muted">{numText(r, a[r.key] ?? 0)}</span><span>{numText(r, b[r.key] ?? 0)}</span>
              <span class:good={r.low ? d < 0 : d > 0} class:bad={r.low ? d > 0 : d < 0}>{d > 0 ? '▲' : '▼'} {numText(r, Math.abs(d))}</span>
            {/each}
          </div>
          {#if same.length}<p class="small muted">Stays as it is: {#each same as r, i (r.key)}{i ? ', ' : ''}{r.label} {numText(r, a[r.key] ?? 0)}{/each}.</p>{/if}
          {#if e.temper || e.heart}<p class="small"><TemperMark e={after} /></p>{/if}
          {#if lacks.length}<p class="small bad">You can't wear it yet: it asks for {lacks.join(', ')}.</p>{/if}
        {/if}
{/snippet}
{#snippet both(e: InventoryEntry)}
      <div class="art">
        <div class="pic">{@render drawn(e)}<span class="small"><Metal t={itemTier(e.item)} of={e.item} /></span></div>
        <span class="arrow" aria-hidden="true">➜</span>
        <div class="pic">{#if after}{@render drawn(after)}<span class="small"><Metal t={itemTier(after.item)} of={after.item} /></span>{/if}</div>
      </div>
{/snippet}
{#snippet list()}
  <div class="list">
    {#each pieces as x (x.id)}
      <button class:on={x.id === e?.id} aria-pressed={x.id === e?.id} onclick={() => { pickedId = x.id; choosing = false; at = null; }}>
        <ItemIcon e={x} size={36} />
        <span class="w"><span class={x.rarity ?? x.item.rarity}>{x.name}</span><span class="small muted"><Metal t={itemTier(x.item)} of={x.item} />{#if x.item.slot !== 'tool'}{' '}· lv {x.item.min_level}{/if}</span></span>
      </button>
    {/each}
  </div>
{/snippet}

<p class="small muted">Reforging takes a piece one tier up. It never fails, and everything on the piece stays: rarity, quality, bonuses, enchantments, runes, temper and heart.</p>
{#if !pieces.length}
  <p class="small muted">{wornN ? 'Everything that could be reforged here is worn. Take a piece off first.' : 'There is nothing in your bag that could be reforged here.'}</p>
{:else}
  {#if wornN && !screen.phone}<p class="small muted">What you wear is not listed. Take a piece off to reforge it.</p>{/if}
  {#if screen.phone && e}
    <PickRow label={__t('Piece')} value={e.name} sub={rank(e)} right={__t('{0} in the bag', [pieces.length])} onclick={() => (choosing = true)}>
      {#snippet icon()}<ItemIcon {e} size={38} />{/snippet}
    </PickRow>
    {#if choosing}
      <PhoneSheet title={__t('What do you reforge?')} onclose={() => (choosing = false)}>
        {#if wornN}<p class="small muted">What you wear is not listed. Take a piece off to reforge it.</p>{/if}
        {@render list()}
      </PhoneSheet>
    {/if}
    <div class="bench">{@render both(e)}<div class="side">{@render changes(e)}</div></div>
    {#if l}<PhoneBar>{@render price(l)}</PhoneBar>{/if}
  {:else if e}
    {@const shown = after ?? e}
    <BenchDesk {steps} bind:open={at} color={matColor(bodyFamily(shown.item), itemTier(shown.item))}>
      {#snippet art()}{@render drawn(shown)}{/snippet}
      {#snippet about()}<h4 class={shown.rarity ?? shown.item.rarity}>{shown.name}</h4><div class="small"><Metal t={itemTier(e.item)} of={e.item} />{#if after}{' '}<span class="arrow" aria-hidden="true">➜</span> <Metal t={itemTier(after.item)} of={after.item} />{/if}</div>{/snippet}
      {#snippet make()}{#if l}{@render price(l)}{:else}<p class="muted small">Looking at the piece…</p>{/if}{/snippet}
      {#snippet body()}{@render list()}{/snippet}
      <div class="side box">{@render both(e)}{@render changes(e)}</div>
    </BenchDesk>
  {/if}
{/if}

<style>
  p { margin: 0.2rem 0 0.5rem; }
  .list { display: grid; grid-template-columns: repeat(auto-fill, minmax(12.5rem, 1fr)); gap: 0.35rem; }
  .list button { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; text-align: left; white-space: normal; line-height: 1.25; min-width: 0; }
  .list button.on { border-color: var(--accent); background: var(--chosen); }
  .w { display: grid; min-width: 0; overflow-wrap: anywhere; }
  .bench { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.8rem 1.1rem; align-items: start; margin-top: 0.6rem; }
  .box { padding: 0.7rem 0.75rem; border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); }
  .art { display: grid; grid-template-columns: minmax(0, 1fr) auto minmax(0, 1fr); align-items: center; gap: 0.5rem; padding: 0.6rem 0.7rem; border: 1px solid var(--line); border-radius: 12px; background: radial-gradient(circle at 75% 45%, rgb(255 255 255 / 0.08), transparent 9rem), #120e0c; }
  .art :global(.fa) { width: 100%; max-width: 9rem; height: auto; }
  .pic { display: grid; gap: 0.3rem; justify-items: center; text-align: center; min-width: 0; }
  .arrow { color: var(--accent); font-size: 1.3rem; }
  .side { display: grid; gap: 0.55rem; min-width: 0; grid-template-columns: minmax(0, 1fr); }
  .side h5, .side p { margin: 0; }
  .go { min-height: var(--h-3); }
  .cols { display: grid; grid-template-columns: minmax(0, 1.6fr) auto auto auto; gap: 0.15rem 1rem; font-size: 0.88rem; align-items: baseline; justify-self: start; min-width: min(100%, 22rem); }
  .cols > span:not(.lb) { text-align: right; font-variant-numeric: tabular-nums; }
  .hd { font-size: max(0.72rem, var(--fs-min)); color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; }
  .lb { color: var(--muted); }
  .keep { display: flex; gap: 0.4rem; align-items: center; }
  /* v0.39.3: phones */
  @media (max-width: 860px) {
    .list { grid-template-columns: minmax(0, 1fr); }
    .list button { min-height: 3.6rem; }
    .cols { min-width: 100%; gap: 0.2rem 0.8rem; font-size: 0.95rem; }
    .go { min-height: 3.1rem; font-size: 1.05rem; }
  }
</style>
