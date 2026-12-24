<script lang="ts">
  import { num } from '../lib/num';
  import LoadLine from './LoadLine.svelte';
  import { loadInto } from '../lib/loading.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { __t, trObj } from '../lib/i18n/index.svelte';
  // Enchanting table at the Workshop (v0.7.4).
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { screen } from '../lib/screen.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { grandPart, grandText, magicKind, type Grand } from '../lib/magic';
  import { BONUS_GROUPS, BONUS_INFO, RARITY_ORDER, describeBonus, groupLabel, matId, type BonusKey, type ItemTemplate } from '../lib/types';
  import { game, refresh, toast } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';

  interface EnchItem {
    id: number; name: string; slot: string; level: number; tier: number; rarity: string; equipped: boolean; locked: boolean;
    ench: Record<string, number>; ench_count: number; pool: string[]; max: Record<string, number>;
    cost_random: { essence: number; cutgem: number; gold: number };
    cost_target_line: { essence: number; cutgem: number; gold: number };
    disenchant: number;
    /** v0.34.8: the grand enchantment it carries, and what one costs. */
    grand?: { id: string; n: number } | null; cost_grand?: { essence: number; cutgem: number; gold: number };
  }
  interface Table { level: number; lines: number; target_level: number; next_line: number | null; items: EnchItem[] }

  const STAT: Record<string, string> = { ...Object.fromEntries(Object.entries(BONUS_INFO).map(([k, v]) => [k, v.label])), ...trObj({
    atk: 'Attack', def: 'Armor', str: 'Strength', agi: 'Agility', intellect: 'Intellect', vit: 'Vitality', dex: 'Dexterity', spirit: 'Spirit', resolve: 'Resolve',
    hp_pct: 'Max HP', crit: 'Crit chance', dodge: 'Dodge', speed: 'Attack speed', double: 'Double strike', lifesteal: 'Lifesteal', spikes: 'Spikes',
    res_fire: 'Fire res', res_frost: 'Frost res', res_lightning: 'Lightning res', res_poison: 'Poison res', res_shadow: 'Shadow res', res_arcane: 'Arcane res',
  }) };
  // v0.14.0: the wider list is shown in groups.
  const grouped = (pool: string[]) => BONUS_GROUPS.map((g) => ({ g, keys: pool.filter((k) => (BONUS_INFO[k as BonusKey]?.group ?? 'Offence') === g) })).filter((x) => x.keys.length);
  const pct = (k: string) => !(BONUS_INFO[k as BonusKey]?.int ?? ['atk', 'def'].includes(k));
  const fmt = (k: string, v: number) => (pct(k) ? `${v < 0 ? '−' : '+'}${(Math.abs(v) * 100).toFixed(1).replace(/\.0$/, '')}%` : `+${Math.round(v)}`);

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  let info = $state<Table | null>(null);
  let sel = $state<number | null>(null);
  let picks = $state<string[]>([]);
  let mode = $state<'random' | 'target' | 'grand'>('random');
  let grand = $state<string | null>(null);
  let filter = $state<'all' | 'worn' | 'bag'>('all');

  async function load() {
    await loadInto<Table>('enchant_info', (d) => { info = d; });
  }
  $effect(() => { void load(); });

  const owned = (id: number) => me.inventory.find((x) => x.id === id);
  const items = $derived((info?.items ?? []).filter((i) => filter === 'all' || (filter === 'worn' ? i.equipped : !i.equipped)));
  // v0.9.9: sorted and grouped like the bag (the server's list joined to your inventory).
  const enchView = new ItemView<EnchItem>('enchant', (i) => {
    const e = owned(i.id);
    return e ? fromEntry(e) : { t: { name: i.name, slot: i.slot, min_level: i.level, rarity: i.rarity, value: 0 } as ItemTemplate, id: i.id, name: i.name, rarity: i.rarity };
  });
  const enchGroups = $derived(enchView.apply(items, game.weaponTypes));
  const canTarget = $derived(!!info && info.level >= info.target_level);

  function choose(i: EnchItem) {
    sel = sel === i.id ? null : i.id;
    picks = [];
    grand = null;
  }
  function toggle(k: string) {
    if (picks.includes(k)) picks = picks.filter((x) => x !== k);
    else if (info && picks.length < info.lines) picks = [...picks, k];
  }
  function costOk(c: { essence: number; cutgem: number; gold: number }, tier: number) {
    return have(matId('essence', tier)) >= c.essence && have(matId('cutgem', tier)) >= c.cutgem && me.character.gold >= c.gold;
  }
  const targetCost = (i: EnchItem) => ({
    essence: i.cost_target_line.essence * Math.max(1, picks.length),
    cutgem: i.cost_target_line.cutgem * Math.max(1, picks.length),
    gold: i.cost_target_line.gold * Math.max(1, picks.length),
  });

  // v0.34.8: grand enchantments, one on an item beside its ordinary lines.
  const grandsFor = (i: EnchItem) => game.grands.filter((g) => g.kind === magicKind(i.slot));
  const rareUp = (i: EnchItem) => RARITY_ORDER.indexOf(i.rarity) >= RARITY_ORDER.indexOf('rare');
  const grandName = (id: string) => game.grands.find((g) => g.id === id)?.name ?? id;
  const does = (i: EnchItem, g: Grand) => (g.grow && i.grand?.id === g.id && grandPart(g, i.grand.n) < 1 && grandPart(g, i.grand.n) > 0
    ? `${grandText(g, i.grand.n).join(', ')} (${__t('up to {0}', [grandText(g).join(', ')])})` : g.grow ? __t('up to {0}', [grandText(g).join(', ')]) : grandText(g).join(', '));

  async function run(fn: string, args: Record<string, unknown>, ok: (d: unknown) => string) {
    game.busy = true;
    try {
      const { data, error } = await supabase.rpc(fn, args);
      if (error) return toast(errText(error), 'error');
      toast(ok(data));
      await Promise.all([load(), refresh()]);
    } finally {
      game.busy = false;
    }
  }
  const lines = (e: Record<string, number>) => Object.entries(e).map(([k, v]) => `${STAT[k] ?? k} ${fmt(k, v)}`).join(', ');
  const enchantRandom = (i: EnchItem) => run('enchant_random', { p_inv: i.id }, (d) => `Enchanted: ${lines(d as Record<string, number>)}`);
  const enchantTarget = (i: EnchItem) => run('enchant_targeted', { p_inv: i.id, p_stats: picks }, (d) => `Enchanted: ${lines(d as Record<string, number>)}`);
  async function enchantGrand(i: EnchItem) {
    const id = grand!;
    if (i.grand && !await confirm(__t('{0} already carries {1}. The new one takes its place, and the old one is gone.', [i.name, grandName(i.grand.id)]))) return;
    await run('enchant_grand', { p_inv: i.id, p_grand: id }, () => __t('{0} carries {1} now.', [i.name, grandName(id)]));
    grand = null;
  }
  async function disenchant(i: EnchItem) {
    if (!await confirm(`Break ${i.name} into ${i.disenchant} essence? The item is gone for good.`, { yes: 'Break it', danger: true })) return;
    sel = null;
    await run('disenchant', { p_inv: i.id }, (d) => `You draw ${d} essence out of ${i.name}.`);
  }
</script>

<!-- What can be done with one piece: under its line on a PC, a sheet of its own on a phone (v0.39.3). -->
{#snippet table(i: EnchItem, info: Table)}
          <div class="box stack">
            <div class="modes">
              <button class:active={mode === 'random'} onclick={() => (mode = 'random')}>Random</button>
              <button class:active={mode === 'target'} disabled={!canTarget} onclick={() => (mode = 'target')}>Targeted{canTarget ? '' : ` (Enchanting ${info.target_level})`}</button>
              {#if grandsFor(i).length}<button class:active={mode === 'grand'} onclick={() => (mode = 'grand')}>★ Grand</button>{/if}
            </div>
            {#if !i.equipped && !i.locked && screen.phone}
              <button class="link small dis" disabled={game.busy} onclick={() => disenchant(i)}>Disenchant into {i.disenchant} × {resName(matId('essence', i.tier))}</button>
            {/if}
            {#if mode === 'random'}
              <p class="small muted">{info.lines} random stat{info.lines > 1 ? 's' : ''}, each rolled 50-100% of its best.</p>
              {#snippet payRandom()}
              <div class="cost small">
                <span class:bad={have(matId('essence', i.tier)) < i.cost_random.essence}>{i.cost_random.essence} × {resName(matId('essence', i.tier))} ({have(matId('essence', i.tier))})</span>
                <span class:bad={me.character.gold < i.cost_random.gold}>{num(i.cost_random.gold)} gold</span>
              </div>
              <button class="primary" disabled={game.busy || !costOk(i.cost_random, i.tier)} onclick={() => enchantRandom(i)}>✧ Enchant at random</button>
              {/snippet}
              {#if screen.phone}<PhoneBar>{@render payRandom()}</PhoneBar>{:else}{@render payRandom()}{/if}
            {:else if mode === 'grand' && grandsFor(i).length}
              {@const cost = i.cost_grand ?? { essence: 0, cutgem: 0, gold: 0 }}
              <p class="small muted">One grand enchantment fits on an item, beside its ordinary ones.
                {#if !rareUp(i)}<span class="bad">Only rare gear and better can carry one.</span>{/if}
                <Info>A new one takes the place of the old one. A weapon, a piece of armor and a piece of jewelry can each carry one. If you wear two on gear of the same group, for example on boots and a helmet, only the one that needs more Enchanting works.</Info></p>
              <div class="grands">
                {#each grandsFor(i) as g (g.id)}
                  {@const has = i.grand?.id === g.id}
                  <button class="grand" class:active={grand === g.id} class:has disabled={has || info.level < g.need || !rareUp(i)} onclick={() => (grand = grand === g.id ? null : g.id)}>
                    <strong>★ {g.name}</strong>
                    <span class="small fx">{does(i, g)}</span>
                    <span class="small line">{g.line}</span>
                    {#if g.grow}<span class="small muted">It starts asleep and grows with every fight you win while you wear it: full after {g.grow.goal} fights.{#if has}{' '}{__t('{0} of {1} fights won', [Math.min(i.grand!.n - 1, g.grow.goal), g.grow.goal])}.{/if}</span>{/if}
                    <span class="small" class:muted={info.level >= g.need} class:bad={info.level < g.need}>{has ? __t('✓ on this item') : __t('Enchanting {0}', [g.need])}</span>
                  </button>
                {/each}
              </div>
              {#snippet payGrand()}
              <div class="cost small">
                <span class:bad={have(matId('essence', i.tier)) < cost.essence}>{cost.essence} × {resName(matId('essence', i.tier))} ({have(matId('essence', i.tier))})</span>
                <span class:bad={have(matId('cutgem', i.tier)) < cost.cutgem}>{cost.cutgem} × {resName(matId('cutgem', i.tier))} ({have(matId('cutgem', i.tier))})</span>
                <span class:bad={me.character.gold < cost.gold}>{cost.gold.toLocaleString()} gold</span>
              </div>
              <button class="primary" disabled={game.busy || !grand || !costOk(cost, i.tier)} onclick={() => enchantGrand(i)}>★ {grand ? __t('Lay on {0}', [grandName(grand)]) : __t('Pick one')}</button>
              {/snippet}
              {#if screen.phone}<PhoneBar>{@render payGrand()}</PhoneBar>{:else}{@render payGrand()}{/if}
            {:else}
              <p class="small muted">Pick up to {info.lines} stat{info.lines > 1 ? 's' : ''}; each rolls 75-100% of its best (shown).</p>
              {#each grouped(i.pool) as grp (grp.g)}
              <div class="stats">
                <span class="glabel small muted">{groupLabel(grp.g)}{#if grp.g === 'Living'}<Info>Living lines wait for their moment: a combo, the night, a foe near death. Hold the pointer over one, or pick it, to read when it works.</Info>{/if}</span>
                {#each grp.keys as k (k)}
                  <button class="stat small" class:active={picks.includes(k)} onclick={() => toggle(k)} title={describeBonus(k as BonusKey, i.max[k])}
                    disabled={!picks.includes(k) && picks.length >= info.lines}>{STAT[k] ?? k} <span class="muted">{fmt(k, i.max[k])}</span></button>
                {/each}
              </div>
              {/each}
              {#each picks.filter((k) => BONUS_INFO[k as BonusKey]?.group === 'Living') as k (k)}<p class="small lv">{STAT[k]}: {describeBonus(k as BonusKey, i.max[k])}</p>{/each}
              {@const tc = targetCost(i)}
              {#snippet payLines()}
              <div class="cost small">
                <span class:bad={have(matId('essence', i.tier)) < tc.essence}>{tc.essence} × {resName(matId('essence', i.tier))} ({have(matId('essence', i.tier))})</span>
                <span class:bad={have(matId('cutgem', i.tier)) < tc.cutgem}>{tc.cutgem} × {resName(matId('cutgem', i.tier))} ({have(matId('cutgem', i.tier))})</span>
                <span class:bad={me.character.gold < tc.gold}>{tc.gold.toLocaleString()} gold</span>
              </div>
              <button class="primary" disabled={game.busy || !picks.length || !costOk(tc, i.tier)} onclick={() => enchantTarget(i)}>✧ Enchant {picks.map((k) => STAT[k]).join(', ') || '…'}</button>
              {/snippet}
              {#if screen.phone}<PhoneBar>{@render payLines()}</PhoneBar>{:else}{@render payLines()}{/if}
            {/if}
            {#if !i.equipped && !i.locked && !screen.phone}
              <button class="link small dis" disabled={game.busy} onclick={() => disenchant(i)}>Disenchant into {i.disenchant} × {resName(matId('essence', i.tier))}</button>
            {/if}
          </div>
{/snippet}

{#if info}
  <p class="small muted">
    Enchanting <strong>{info.level}</strong>: {info.lines} line{info.lines > 1 ? 's' : ''} per enchant, rolls +{Math.min(100, info.level)}%.
    {#if info.next_line}A new line at {info.next_line}.{/if}
    {#if !canTarget}Targeted enchanting opens at {info.target_level}.{/if}
    A new enchant replaces the old one.
  </p>
  <div class="row small filters">
    <label>Show
      <select bind:value={filter}>
        <option value="all">All gear</option><option value="worn">Worn</option><option value="bag">In the bag</option>
      </select>
    </label>
  </div>
  {#if !items.length}<p class="small muted">No gear to enchant.</p>{:else}<ItemTools view={enchView} items={items} placeholder="Search gear" />{/if}
  <ul class="list">
    {#each enchGroups as g (g.key)}
    {#if g.label}<li class="ghead">{g.label} <span class="muted">{g.items.length}</span></li>{/if}
    {#each g.items as i (i.id)}
      <li>
        <button class="item" class:on={sel === i.id} onclick={() => choose(i)} aria-expanded={sel === i.id}>
          <ItemIcon e={owned(i.id)} kind={i.slot === 'weapon' ? 'weapon' : i.slot} rarity={i.rarity} size={34} />
          <span class="grow">
            <strong class={i.rarity}>{i.name}</strong>
            <span class="muted small">lv {i.level}{i.equipped ? ' · worn' : ''}</span>
            {#if Object.keys(i.ench).length}<span class="ench small">✧ {lines(i.ench)}</span>{/if}
            {#if i.grand}<span class="gr small">★ {grandName(i.grand.id)}</span>{/if}
          </span>
        </button>
        {#if sel === i.id}
          {#if screen.phone}<PhoneSheet title={i.name} onclose={() => (sel = null)}>{@render table(i, info)}</PhoneSheet>{:else}{@render table(i, info)}{/if}
        {/if}
      </li>
    {/each}
    {/each}
  </ul>
{:else}
  <LoadLine of="enchant_info" again={load}>The enchanter clears the table…</LoadLine>
{/if}

<style>
  .filters { gap: 1rem; align-items: center; }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.15rem; }
  .item { width: 100%; display: flex; gap: 0.6rem; align-items: center; text-align: left; background: transparent;
    border: 1px solid transparent; border-top-color: var(--line); border-radius: 0; padding: 0.45rem 0.2rem; min-height: 44px; }
  .item.on { border: 1px solid var(--accent); border-radius: 8px; }
  .grow { flex: 1; min-width: 0; display: flex; flex-wrap: wrap; gap: 0.1rem 0.5rem; align-items: baseline; }
  .ench { color: #c88ef0; flex-basis: 100%; }
  .gr { color: #f0c45c; flex-basis: 100%; }
  .lv { color: #c88ef0; }
  .grands { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 230px), 1fr)); gap: 0.4rem; }
  .grand { display: grid; gap: 0.2rem; align-content: start; text-align: left; padding: 0.6rem 0.7rem; border-radius: 10px; min-width: 0; overflow-wrap: anywhere; }
  .grand:disabled { opacity: 0.72; }
  .grand strong { color: #f0c45c; }
  .grand .fx::first-letter { text-transform: uppercase; }
  .grand.active { border-color: #f0c45c; background: rgba(240, 196, 92, 0.08); }
  .grand.has { border-color: #f0c45c; opacity: 1; }
  .line { font-style: italic; color: var(--muted); }
  .box { padding: 0.5rem 0.4rem 0.7rem; gap: 0.5rem; }
  .box > button { justify-self: start; }
  .modes { display: flex; flex-wrap: wrap; gap: 0.3rem; margin-bottom: 0.3rem; }
  .modes button.active, .stat.active { border-color: var(--accent); color: var(--accent); }
  .stats { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; margin-bottom: 0.35rem; }
  .glabel { flex-basis: 100%; text-transform: uppercase; letter-spacing: 0.06em; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.9rem; }
  .bad { color: var(--bad, #e06c5a); }
  .dis { color: var(--muted); }
  p { margin: 0; }
  /* v0.39.3: phones */
  @media (max-width: 860px) {
    .box { padding: 0; min-height: 100%; }
    .modes { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); }
    .modes button { padding: 0 0.3rem; white-space: normal; }
    .stat { min-height: 2.6rem; }
    .box :global(.primary) { min-height: 3.1rem; font-size: 1.05rem; }
    .dis { min-height: 2.4rem; text-decoration: underline; }
  }
</style>
