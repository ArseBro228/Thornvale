<script lang="ts">
  import { num } from '../lib/num';
  import LoadLine from './LoadLine.svelte';
  import { loadInto } from '../lib/loading.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { __t, trObj } from '../lib/i18n/index.svelte';
  // Enchanting table at the Workshop (v0.7.4).
  // v0.42.1: on a PC the piece, what it gets, what goes and the price stand on the desk (BenchDesk) before anything is paid; the pieces are one flat list, worn ones first.
  import { store } from '../lib/store';
  import type { BenchStep } from '../lib/benchsteps';
  import { heldBy } from '../lib/held';
  import BenchCost from './BenchCost.svelte';
  import { tick } from 'svelte';
  import BenchDesk from './BenchDesk.svelte';
  import Info from './Info.svelte';
  import Why from './Why.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { screen } from '../lib/screen.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { loadSets, setLoss } from '../lib/gearsets.svelte';
  import { grandPart, grandText, magicKind, type Grand } from '../lib/magic';
  import { BONUS_GROUPS, BONUS_INFO, RARITY_ORDER, describeBonus, groupLabel, matId, SLOT_LABEL, type BonusKey, type ItemTemplate } from '../lib/types';
  import { act, game } from '../lib/game.svelte';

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
  type Shelf = 'worn' | 'bag' | 'all';
  let filter = $state<Shelf>((store.get('tv-ench-shelf') as Shelf) || 'worn');

  async function load() {
    await loadInto<Table>('enchant_info', (d) => { info = d; });
  }
  $effect(() => { void load(); });

  const owned = (id: number) => me.inventory.find((x) => x.id === id);
  const every = $derived(info?.items ?? []), wornN = $derived(every.filter((i) => i.equipped).length);
  /** Nothing worn: the whole list instead of an empty one. */
  const shelf = $derived<Shelf>(filter === 'worn' && !wornN ? 'all' : filter);
  const SHELVES: { id: Shelf; label: string }[] = [{ id: 'worn', label: 'Worn' }, { id: 'bag', label: 'In the bag' }, { id: 'all', label: 'All' }];
  const shelfN = (id: Shelf) => (id === 'worn' ? wornN : id === 'bag' ? every.length - wornN : every.length);
  const items = $derived(every.filter((i) => shelf === 'all' || (shelf === 'worn' ? i.equipped : !i.equipped)));
  // v0.9.9: sorted and grouped like the bag (the server's list joined to your inventory).
  const enchView = new ItemView<EnchItem>('enchant', (i) => {
    const e = owned(i.id);
    return e ? fromEntry(e) : { t: { name: i.name, slot: i.slot, min_level: i.level, rarity: i.rarity, value: 0 } as ItemTemplate, id: i.id, name: i.name, rarity: i.rarity };
  });
  /** One flat list: the kind stands in the second line of a piece. What is worn is short and needs no filters. */
  const rows = $derived(shelf === 'worn' ? items : enchView.apply(items, game.weaponTypes).flatMap((g) => g.items));
  const cur = $derived(every.find((i) => i.id === sel) ?? null);
  const canTarget = $derived(!!info && info.level >= info.target_level);

  function choose(i: EnchItem) {
    if (sel !== i.id) { picks = []; grand = null; if (mode === 'grand' && !grandsFor(i).length) mode = 'random'; }
    sel = i.id;
    if (!screen.phone) at = mode === 'random' ? 'way' : 'pick';
  }
  function way(m: typeof mode) {
    mode = m;
    if (!screen.phone) at = m === 'random' ? 'way' : 'pick';
  }
  function toggle(k: string) {
    if (picks.includes(k)) picks = picks.filter((x) => x !== k);
    else if (info && picks.length < info.lines) picks = [...picks, k];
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

  const none = { essence: 0, cutgem: 0, gold: 0 };
  /** What this way costs with what is picked now. */
  const costOf = (i: EnchItem) => (mode === 'random' ? i.cost_random : mode === 'grand' ? i.cost_grand ?? none : targetCost(i));
  const mats = (i: EnchItem) => { const c = costOf(i); return [{ id: matId('essence', i.tier), n: c.essence }, { id: matId('cutgem', i.tier), n: c.cutgem }].filter((m) => m.n > 0); };
  /** The least and the most a line can roll: half of its best by chance, three quarters when it is picked. */
  const range = (i: EnchItem, k: string) => __t('{0} to {1}', [fmt(k, i.max[k] * (mode === 'random' ? 0.5 : 0.75)), fmt(k, i.max[k])]);
  /** What stands on the piece after it is paid, in one sentence. */
  const gives = (i: EnchItem): string => (mode === 'random' ? __t('{0} of {1} possible stats, by chance.', [info!.lines, i.pool.length])
    : mode === 'grand' ? (grand ? `${grandName(grand)}: ${does(i, grandsFor(i).find((g) => g.id === grand)!)}` : __t('Pick one of the grand enchantments.'))
    : picks.length ? picks.map((k) => `${STAT[k] ?? k} ${range(i, k)}`).join(', ') : __t('Pick up to {0} of its stats.', [info!.lines]));
  /** What the piece loses by it. */
  const goes = (i: EnchItem): string | null => (mode === 'grand' ? (i.grand ? grandName(i.grand.id) : null) : Object.keys(i.ench).length ? lines(i.ench) : null);
  /** Why the button is off, in the order a player can do something about it. */
  const off = (i: EnchItem | null): string | null => {
    if (!i) return __t('Pick a piece first.');
    if (mode === 'target' && !canTarget) return __t('You pick the stats yourself from Enchanting {0} on, and you have {1}.', [info!.target_level, info!.level]);
    if (mode === 'grand' && !rareUp(i)) return __t('Only rare gear and better can carry one.');
    if (mode === 'grand' && !grand) return __t('Pick one of them first.');
    if (mode === 'target' && !picks.length) return __t('Pick a stat first.');
    const held = heldBy();
    if (held) return held;
    const c = costOf(i), less = me.character.gold < c.gold, lack = mats(i).find((m) => have(m.id) < m.n);
    if (lack) return lack.id.startsWith('essence') ? __t('{0} more {1} needed. Essence comes out of gear you break here.', [lack.n - have(lack.id), resName(lack.id)]) : __t('{0} more {1} needed.', [lack.n - have(lack.id), resName(lack.id)]);
    return less ? __t('You are {0} gold short.', [num(c.gold - me.character.gold)]) : null;
  };
  const pieceLine = (i: EnchItem) => [SLOT_LABEL[i.slot as keyof typeof SLOT_LABEL] ?? i.slot, __t('lv {0}', [i.level]), i.equipped ? __t('worn') : ''].filter(Boolean).join(' · ');
  const WAY = $derived({ random: __t('By chance'), target: __t('Stats you pick'), grand: __t('Grand') });
  const steps = $derived<BenchStep[]>([
    { id: 'piece', label: __t('Piece'), value: cur?.name ?? __t('Pick a piece'), sub: cur ? pieceLine(cur) : undefined, right: __t('{0} pieces', [every.length]) },
    ...(cur ? [{ id: 'way', label: __t('Way'), value: WAY[mode] }] : []),
    ...(cur && mode !== 'random' ? [{ id: 'pick', label: mode === 'grand' ? __t('Grand') : __t('Stats'), value: mode === 'grand' ? (grand ? grandName(grand) : '…') : picks.map((k) => STAT[k] ?? k).join(', ') || '…', right: mode === 'target' ? `${picks.length}/${info!.lines}` : undefined }] : []),
  ]);
  let at = $state<string | null>('piece');

  const run = (fn: string, args: Record<string, unknown>, ok: (d: unknown) => string) => act<unknown>(fn, args, true, { ok, also: [load, 'enchant_info'] });
  const lines = (e: Record<string, number>) => Object.entries(e).map(([k, v]) => `${STAT[k] ?? k} ${fmt(k, v)}`).join(', ');
  const enchantRandom = (i: EnchItem) => run('enchant_random', { p_inv: i.id }, (d) => `Enchanted: ${lines(d as Record<string, number>)}`);
  const enchantTarget = (i: EnchItem) => run('enchant_targeted', { p_inv: i.id, p_stats: picks }, (d) => `Enchanted: ${lines(d as Record<string, number>)}`);
  async function enchantGrand(i: EnchItem) {
    const id = grand!;
    if (i.grand && !await confirm(__t('{0} already carries {1}. The new one takes its place, and the old one is gone.', [i.name, grandName(i.grand.id)]))) return;
    await run('enchant_grand', { p_inv: i.id, p_grand: id }, () => __t('{0} carries {1} now.', [i.name, grandName(id)]));
    grand = null;
  }
  const go = (i: EnchItem) => void (mode === 'random' ? enchantRandom(i) : mode === 'grand' ? enchantGrand(i) : enchantTarget(i));
  async function disenchant(i: EnchItem) {
    await loadSets();
    const e = owned(i.id);
    if (!await confirm(`Break ${i.name} into ${i.disenchant} essence? The item is gone for good.` + (e ? setLoss([e]) : ''), { yes: 'Break it', danger: true })) return;
    sel = null; at = 'piece';   // the next one is picked in the open list; the button that had the focus is gone
    void tick().then(() => document.querySelector<HTMLElement>('[data-step="piece"]')?.focus());
    await run('disenchant', { p_inv: i.id }, (d) => `You draw ${d} essence out of ${i.name}.`);
  }
</script>

<!-- What can be done with one piece: beside the desk on a PC, a sheet of its own on a phone (v0.39.3). -->
{#snippet ways(i: EnchItem)}
  <div class="modes" role="group" aria-label="Way of enchanting">
    <button class:active={mode === 'random'} aria-pressed={mode === 'random'} onclick={() => way('random')}><strong>{WAY.random}</strong><span class="small muted">cheap, any of its stats</span></button>
    <button class:active={mode === 'target'} aria-pressed={mode === 'target'} disabled={!canTarget} onclick={() => way('target')}><strong>{WAY.target}</strong><span class="small muted">{#if canTarget}stronger, and dearer{:else}Enchanting {info!.target_level}{/if}</span></button>
    {#if grandsFor(i).length}<button class:active={mode === 'grand'} aria-pressed={mode === 'grand'} onclick={() => way('grand')}><strong>★ {WAY.grand}</strong><span class="small muted">one, beside the others</span></button>{/if}
  </div>
{/snippet}

<!-- Everything a throw can bring, with the least and the most of it. -->
{#snippet chances(i: EnchItem)}
  <p class="small muted">Each stat that comes up is rolled from half of its best to its best:</p>
  {#each grouped(i.pool) as grp (grp.g)}
    <div class="can small"><span class="glabel muted">{groupLabel(grp.g)}</span>{#each grp.keys as k (k)}<span class="one" title={describeBonus(k as BonusKey, i.max[k])}>{STAT[k] ?? k} <span class="muted">{range(i, k)}</span></span>{/each}</div>
  {/each}
{/snippet}

{#snippet statPicks(i: EnchItem)}
  <p class="small muted">Pick up to {info!.lines} stat{info!.lines > 1 ? 's' : ''}; each rolls 75-100% of its best (shown).</p>
  {#each grouped(i.pool) as grp (grp.g)}
  <div class="stats">
    <span class="glabel small muted">{groupLabel(grp.g)}{#if grp.g === 'Living'}<Info>Living lines wait for their moment: a combo, the night, a foe near death. Hold the pointer over one, or pick it, to read when it works.</Info>{/if}</span>
    {#each grp.keys as k (k)}
      <button class="stat small" class:active={picks.includes(k)} aria-pressed={picks.includes(k)} onclick={() => toggle(k)} title={describeBonus(k as BonusKey, i.max[k])}
        disabled={!picks.includes(k) && picks.length >= info!.lines}>{STAT[k] ?? k} <span class="muted">{fmt(k, i.max[k])}</span></button>
    {/each}
  </div>
  {/each}
  {#each picks.filter((k) => BONUS_INFO[k as BonusKey]?.group === 'Living') as k (k)}<p class="small lv">{STAT[k]}: {describeBonus(k as BonusKey, i.max[k])}</p>{/each}
{/snippet}

{#snippet grandPicks(i: EnchItem)}
  <p class="small muted">One grand enchantment fits on an item, beside its ordinary ones.
    {#if !rareUp(i)}<span class="bad">Only rare gear and better can carry one.</span>{/if}
    <Info>A new one takes the place of the old one. A weapon, a piece of armor and a piece of jewelry can each carry one. If you wear two on gear of the same group, for example on boots and a helmet, only the one that needs more Enchanting works.</Info></p>
  <div class="grands">
    {#each grandsFor(i) as g (g.id)}
      {@const has = i.grand?.id === g.id}
      <button class="grand" class:active={grand === g.id} class:has aria-pressed={grand === g.id} disabled={has || info!.level < g.need || !rareUp(i)} onclick={() => (grand = grand === g.id ? null : g.id)}>
        <strong>★ {g.name}</strong>
        <span class="small fx">{does(i, g)}</span>
        <span class="small line">{g.line}</span>
        {#if g.grow}<span class="small muted">It starts asleep and grows with every fight you win while you wear it: full after {g.grow.goal} fights.{#if has}{' '}{__t('{0} of {1} fights won', [Math.min(i.grand!.n - 1, g.grow.goal), g.grow.goal])}.{/if}</span>{/if}
        <span class="small" class:muted={info!.level >= g.need} class:bad={info!.level < g.need}>{has ? __t('✓ on this item') : __t('Enchanting {0}', [g.need])}</span>
      </button>
    {/each}
  </div>
{/snippet}

<!-- What it gets and what goes, the price, the button: this stands together, so nobody pays without having read it. -->
{#snippet pay(i: EnchItem)}
  {@const why = off(i)}
  <p class="small get"><span class="muted">You get:</span> {gives(i)}</p>
  {#if goes(i)}<p class="small go"><span class="muted">You lose:</span> {goes(i)}</p>{/if}
  <BenchCost mats={mats(i)} gold={costOf(i).gold} />
  <Why text={why}>{#snippet children(by)}<button class="primary pay" disabled={game.busy || !!why} aria-describedby={by} onclick={() => go(i)}>{mode === 'grand' ? '★' : '✧'} {mode === 'grand' && grand ? __t('Lay on {0}', [grandName(grand)]) : __t('Enchant')}</button>{/snippet}</Why>
{/snippet}

{#snippet broken(i: EnchItem)}
  {#if !i.equipped && !i.locked}<button class="link small dis" disabled={game.busy} onclick={() => disenchant(i)}>Break it into {i.disenchant} × {resName(matId('essence', i.tier))}</button>{/if}
{/snippet}

{#snippet list()}
  <div class="shelf" role="group" aria-label="Which gear">
    {#each SHELVES as t (t.id)}{#if shelfN(t.id) || t.id === 'all'}<button class="chip small" class:on={shelf === t.id} aria-pressed={shelf === t.id} onclick={() => { filter = t.id; store.set('tv-ench-shelf', t.id); }}>{__t(t.label)} <span class="muted">{shelfN(t.id)}</span></button>{/if}{/each}
  </div>
  {#if !every.length}<p class="small muted">No gear to enchant.</p>{:else if shelf !== 'worn'}<ItemTools view={enchView} items={items} placeholder="Search gear" />{/if}
  <ul class="list">
    {#each rows as i (i.id)}
      <li>
        <button class="item" class:on={sel === i.id} onclick={() => choose(i)} aria-pressed={sel === i.id}>
          <ItemIcon e={owned(i.id)} kind={i.slot === 'weapon' ? 'weapon' : i.slot} rarity={i.rarity} size={34} />
          <span class="grow">
            <strong class={i.rarity}>{i.name}</strong>
            <span class="muted small">{pieceLine(i)}</span>
            {#if Object.keys(i.ench).length}<span class="ench small">✧ {lines(i.ench)}</span>{/if}
            {#if i.grand}<span class="gr small">★ {grandName(i.grand.id)}</span>{/if}
          </span>
        </button>
      </li>
    {/each}
  </ul>
{/snippet}

{#if info}
  <p class="small muted">
    Enchanting <strong>{info.level}</strong>: {info.lines} line{info.lines > 1 ? 's' : ''} per enchant, rolls +{Math.min(100, info.level)}%.
    {#if info.next_line}A new line at {info.next_line}.{/if}
    {#if !canTarget}Targeted enchanting opens at {info.target_level}.{/if}
    A new enchant replaces the old one.
  </p>
  {#if screen.phone}
    {@render list()}
    {#if cur}
      {@const i = cur}
      <PhoneSheet title={i.name} onclose={() => (sel = null)}>
        <div class="box stack">
          {@render ways(i)}
          {@render broken(i)}
          {#if mode === 'random'}{@render chances(i)}{:else if mode === 'grand'}{@render grandPicks(i)}{:else}{@render statPicks(i)}{/if}
          <PhoneBar>{@render pay(i)}</PhoneBar>
        </div>
      </PhoneSheet>
    {/if}
  {:else if every.length}
    <BenchDesk {steps} bind:open={at}>
      {#snippet art()}<div class="drawn">{#if cur}<ItemIcon e={owned(cur.id)} kind={cur.slot === 'weapon' ? 'weapon' : cur.slot} rarity={cur.rarity} size={60} />{:else}<span class="blank" aria-hidden="true">✧</span>{/if}</div>{/snippet}
      {#snippet about()}
        <h4 class={cur?.rarity}>{cur?.name ?? __t('Pick a piece')}</h4>
        {#if cur}<span class="small muted">{pieceLine(cur)}</span>
          {#if Object.keys(cur.ench).length}<span class="ench small">✧ {lines(cur.ench)}</span>{:else}<span class="small muted">no enchantment yet</span>{/if}
          {#if cur.grand}<span class="gr small">★ {grandName(cur.grand.id)}</span>{/if}
          {@render broken(cur)}
        {:else}<span class="small muted">Then you see what it can get and what that costs.</span>{/if}
      {/snippet}
      {#snippet make()}{#if cur}{@render pay(cur)}{:else}<button class="primary pay" disabled>✧ {__t('Enchant')}</button>{/if}{/snippet}
      {#snippet body(id: string)}
        {#if id === 'piece'}{@render list()}
        {:else if cur && id === 'way'}{@render ways(cur)}{#if mode === 'random'}{@render chances(cur)}{/if}
        {:else if cur && mode === 'grand'}{@render grandPicks(cur)}
        {:else if cur}{@render statPicks(cur)}{/if}
      {/snippet}
    </BenchDesk>
  {:else}<p class="small muted">No gear to enchant.</p>{/if}
{:else}
  <LoadLine of="enchant_info" again={load}>The enchanter clears the table…</LoadLine>
{/if}

<style>
  .shelf { display: flex; flex-wrap: wrap; gap: var(--s-1); margin-bottom: var(--s-2); }
  .list { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 13rem), 1fr)); gap: 0 var(--s-3); }
  .item { width: 100%; height: 100%; display: flex; gap: var(--s-2); align-items: center; text-align: left; background: transparent; line-height: 1.3;
    border: 1px solid transparent; border-top-color: var(--line); border-radius: 0; padding: var(--s-1); min-height: var(--h-4); }
  .item.on { border-color: var(--accent); background: var(--chosen); border-radius: var(--r-2); }
  .grow { flex: 1; min-width: 0; display: grid; gap: 0.05rem; overflow-wrap: anywhere; }
  .ench, .lv { color: #c88ef0; }
  .gr { color: #f0c45c; }
  .drawn { display: grid; place-items: center; min-height: 66px; }
  .blank { font-size: var(--fs-7); color: var(--muted); }
  .grands { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 230px), 1fr)); gap: var(--s-2); }
  .grand { display: grid; gap: var(--s-1); align-content: start; text-align: left; padding: var(--s-2) var(--s-3); border-radius: var(--r-2); min-width: 0; overflow-wrap: anywhere; }
  .grand:disabled { border-style: dashed; }
  .grand strong { color: #f0c45c; }
  .grand:disabled strong { color: var(--muted); }
  .grand .fx::first-letter { text-transform: uppercase; }
  .grand.active { border-color: var(--accent); background: var(--chosen); }
  .grand.has { border: 1px solid var(--good); }
  .line { font-style: italic; color: var(--muted); }
  .box { gap: var(--s-2); }
  .modes { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: var(--s-1); margin-bottom: var(--s-2); }
  .modes button { display: grid; align-content: center; padding: var(--s-1) var(--s-2); min-height: var(--h-4); line-height: 1.25; white-space: normal; }
  .modes button.active, .stat.active { border-color: var(--accent); background: var(--chosen); }
  .modes button.active strong, .stat.active { color: var(--accent); }
  .stats, .can { display: flex; flex-wrap: wrap; gap: var(--s-1); align-items: center; margin-bottom: var(--s-2); }
  .can { gap: 0.1rem var(--s-3); }
  .one { overflow-wrap: break-word; }
  .glabel { flex-basis: 100%; text-transform: uppercase; letter-spacing: 0.06em; }
  .get, .go { line-height: 1.35; overflow-wrap: anywhere; }
  .go { color: var(--bad-text); }
  .pay { min-height: var(--h-3); }
  .bad { color: var(--bad-text); }
  .dis { color: var(--muted); }
  p { margin: 0; }
  .can + .can, .stats + .stats { margin-top: 0; }
  /* v0.39.3: phones */
  @media (max-width: 860px) {
    .box { padding: 0; min-height: 100%; }
    .modes button { padding: 0 0.3rem; }
    .stat { min-height: var(--h-3); }
    .pay { min-height: 3.1rem; font-size: var(--fs-4); }
    .dis { min-height: var(--h-3); text-decoration: underline; }
    .box :global(.why) { width: 100%; }
  }
</style>
