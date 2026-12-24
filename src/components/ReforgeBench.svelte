<script lang="ts">
  // v0.37.8: a piece you love goes one tier up and keeps everything on it. Weapons, shields and armor at the three gear workshops, jewelry at the Jewelry Workshop.
  import { supabase } from '../lib/supabase';
  import { game, reforgeItem, toast } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { have } from '../lib/bench.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { dressed, pictureFor } from '../lib/gearlook';
  import { heartOf } from '../lib/hearts';
  import { itemNums, numRows, numText } from '../lib/itemnums';
  import { artColors, matColor, temperFamily, temperOf } from '../lib/temper';
  import { itemTier, PROF_LABEL, profLevel, wearLevel, type InventoryEntry, type ItemTemplate, type Station } from '../lib/types';
  import { screen } from '../lib/screen.svelte';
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
  const fits = $derived(me.inventory.filter((e) => (station === 'jewelry' ? JEWELS : GEAR).includes(e.item.slot)));
  const wornN = $derived(fits.filter((e) => e.equipped).length);
  const pieces = $derived(fits.filter((e) => !e.equipped && itemTier(e.item) < LAST).sort((a, b) => b.item.min_level - a.item.min_level || a.id - b.id));
  let pickedId = $state<number | null>(null);
  const e = $derived(pieces.find((x) => x.id === pickedId) ?? pieces[0]);
  let keep = $state(true);
  /** v0.39.3: phones: the sheet with the pieces is open. */
  let choosing = $state(false);
  const up = $derived(e?.upgrade ?? 0);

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
  async function go() {
    if (!e || !l) return;
    const id = e.id, name = await reforgeItem(id, station, up ? keep : true);
    if (name) { pickedId = id; toast(__t('Reforged: {0}.', [name])); }
  }
</script>

{#snippet art(x: InventoryEntry)}
  {@const look = dressed(x)}
  {#if temperFamily(x.item)}<ForgeArt picture={pictureFor(x.item)} body={look.ink.b} temper={look.ink.t} heart={look.heart} wood={look.ink.w} label={x.name} rich={look.rich} />
  {:else}<ItemIcon e={x} size={84} />{/if}
{/snippet}

{#snippet price(l: Look)}
          <div class="small cost">
            {#each mats as [k, n] (k)}<span class:bad={have(k) < n} class:good={have(k) >= n}>{n} × {game.resources[k]?.name ?? k} <span class="muted">({have(k).toLocaleString()})</span></span>{/each}
            <span class:bad={me.character.gold < total}>{total.toLocaleString()} gold</span>
            {#if l.need > 0}<span class:bad={l.have < l.need} class:muted={l.have >= l.need}>{PROF_LABEL[l.prof] ?? l.prof} {l.need} (you: {l.have})</span>{/if}
            {#if above}<span class="bad">needs a better workshop</span>{/if}
          </div>
          <button class="primary go" disabled={game.busy || !able} onclick={go}>Reforge it</button>
{/snippet}
{#snippet list()}
  <div class="list">
    {#each pieces as x (x.id)}
      <button class:on={x.id === e?.id} aria-pressed={x.id === e?.id} onclick={() => { pickedId = x.id; choosing = false; }}>
        <ItemIcon e={x} size={36} />
        <span class="w"><span class={x.rarity ?? x.item.rarity}>{x.name}</span><span class="small muted"><Metal t={itemTier(x.item)} of={x.item} /> · lv {x.item.min_level}</span></span>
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
    <PickRow label={__t('Piece')} value={e.name} sub={__t('level {0}', [e.item.min_level])} right={__t('{0} in the bag', [pieces.length])} onclick={() => (choosing = true)}>
      {#snippet icon()}<ItemIcon {e} size={38} />{/snippet}
    </PickRow>
    {#if choosing}
      <PhoneSheet title={__t('What do you reforge?')} onclose={() => (choosing = false)}>
        {#if wornN}<p class="small muted">What you wear is not listed. Take a piece off to reforge it.</p>{/if}
        {@render list()}
      </PhoneSheet>
    {/if}
  {:else}{@render list()}{/if}
  {#if e}
    <div class="wrap"><div class="bench">
      <div class="art">
        <div class="pic">{@render art(e)}<span class="small"><Metal t={itemTier(e.item)} of={e.item} /></span></div>
        <span class="arrow" aria-hidden="true">➜</span>
        <div class="pic">{#if after}{@render art(after)}<span class="small"><Metal t={itemTier(after.item)} of={after.item} /></span>{/if}</div>
      </div>
      <div class="side">
        {#if look?.key === key && look.err}
          <p class="bad small">{look.err}</p>
        {:else if !l || !after}
          <p class="muted small">Looking at the piece…</p>
        {:else}
          <h5><span class={after.rarity ?? after.item.rarity}>{after.name}</span></h5>
          <div class="cols" role="table" aria-label="Before and after">
            <span class="hd"></span><span class="hd">Now</span><span class="hd">After</span><span class="hd">±</span>
            <span class="lb">Item level</span><span class="muted">{e.item.min_level}</span><span>{after.item.min_level}</span><span class="good">▲ {after.item.min_level - e.item.min_level}</span>
            {#each grown as r (r.key)}
              {@const d = (b[r.key] ?? 0) - (a[r.key] ?? 0)}
              <span class="lb">{r.label}</span><span class="muted">{numText(r, a[r.key] ?? 0)}</span><span>{numText(r, b[r.key] ?? 0)}</span>
              <span class:good={r.low ? d < 0 : d > 0} class:bad={r.low ? d > 0 : d < 0}>{d > 0 ? '▲' : '▼'} {numText(r, Math.abs(d))}</span>
            {/each}
          </div>
          {#if same.length}<p class="small muted">Stays as it is: {#each same as r, i (r.key)}{i ? ', ' : ''}{r.label} {numText(r, a[r.key] ?? 0)}{/each}.</p>{/if}
          {#if e.temper || e.heart}<p class="small"><TemperMark e={after} /></p>{/if}
          {#if lacks.length}<p class="small bad">You can't wear it yet: it asks for {lacks.join(', ')}.</p>{/if}
          {#if up}
            <label class="small keep"><input type="checkbox" bind:checked={keep} /><span>Keep the +{up} of the smith{#if keep && l.smith}: {l.smith.toLocaleString()} gold of the price{/if}</span></label>
          {/if}
          {#if screen.phone}<PhoneBar>{@render price(l)}</PhoneBar>{:else}{@render price(l)}{/if}
        {/if}
      </div>
    </div></div>
  {/if}
{/if}

<style>
  p { margin: 0.2rem 0 0.5rem; }
  .list { display: grid; grid-template-columns: repeat(auto-fill, minmax(15rem, 1fr)); gap: 0.35rem; max-height: 17rem; overflow-y: auto; }
  .list button { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; text-align: left; white-space: normal; line-height: 1.25; min-width: 0; }
  .list button.on { border-color: var(--accent); background: var(--panel-2); }
  .w { display: grid; min-width: 0; overflow-wrap: anywhere; }
  .wrap { container-type: inline-size; }
  .bench { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.8rem 1.1rem; align-items: start; margin-top: 0.8rem; }
  .art { display: grid; grid-template-columns: minmax(0, 1fr) auto minmax(0, 1fr); align-items: center; gap: 0.5rem; padding: 0.6rem 0.7rem; border: 1px solid var(--line); border-radius: 12px; background: radial-gradient(circle at 75% 45%, rgb(255 255 255 / 0.08), transparent 9rem), #120e0c; }
  .art :global(.fa) { width: 100%; max-width: 9rem; height: auto; }
  .pic { display: grid; gap: 0.3rem; justify-items: center; text-align: center; min-width: 0; }
  .arrow { color: var(--accent); font-size: 1.3rem; }
  @container (min-width: 720px) { .bench { grid-template-columns: 19rem minmax(0, 1fr); } }
  .side { display: grid; gap: 0.55rem; min-width: 0; grid-template-columns: minmax(0, 1fr); }
  .side h5, .side p { margin: 0; }
  .side > button { justify-self: start; }
  .cols { display: grid; grid-template-columns: minmax(0, 1.6fr) auto auto auto; gap: 0.15rem 1rem; font-size: 0.88rem; align-items: baseline; justify-self: start; min-width: min(100%, 22rem); }
  .cols > span:not(.lb) { text-align: right; font-variant-numeric: tabular-nums; }
  .hd { font-size: max(0.72rem, var(--fs-min)); color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; }
  .lb { color: var(--muted); }
  .keep { display: flex; gap: 0.4rem; align-items: center; }
  /* v0.39.3: phones */
  @media (max-width: 860px) {
    .bench { margin-top: 0.6rem; }
    .list { grid-template-columns: minmax(0, 1fr); max-height: none; overflow: visible; }
    .list button { min-height: 3.6rem; }
    .cols { min-width: 100%; gap: 0.2rem 0.8rem; font-size: 0.95rem; }
    .go { min-height: 3.1rem; font-size: 1.05rem; }
  }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.9rem; }
</style>
