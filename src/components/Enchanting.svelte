<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  import { errText } from '../lib/logtext.svelte';
  import { trObj } from '../lib/i18n/index.svelte';
  // Enchanting table at the Workshop (v0.7.4).
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { BONUS_GROUPS, BONUS_INFO, type BonusKey, type ItemTemplate } from '../lib/types';
  import { game, refresh, toast } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';

  interface EnchItem {
    id: number; name: string; slot: string; level: number; tier: number; rarity: string; equipped: boolean; locked: boolean;
    ench: Record<string, number>; ench_count: number; pool: string[]; max: Record<string, number>;
    cost_random: { essence: number; cutgem: number; gold: number };
    cost_target_line: { essence: number; cutgem: number; gold: number };
    disenchant: number;
  }
  interface Info { level: number; lines: number; target_level: number; next_line: number | null; items: EnchItem[] }

  const STAT: Record<string, string> = { ...Object.fromEntries(Object.entries(BONUS_INFO).map(([k, v]) => [k, v.label])), ...trObj({
    atk: 'Attack', def: 'Armor', str: 'Strength', agi: 'Agility', intellect: 'Intellect', vit: 'Vitality', dex: 'Dexterity', spirit: 'Spirit', resolve: 'Resolve',
    hp_pct: 'Max HP', crit: 'Crit chance', dodge: 'Dodge', speed: 'Attack speed', double: 'Double strike', lifesteal: 'Lifesteal', spikes: 'Spikes',
    res_fire: 'Fire res', res_frost: 'Frost res', res_lightning: 'Lightning res', res_poison: 'Poison res', res_shadow: 'Shadow res', res_arcane: 'Arcane res',
  }) };
  // v0.14.0: the wider list is shown in groups.
  const grouped = (pool: string[]) => BONUS_GROUPS.map((g) => ({ g, keys: pool.filter((k) => (BONUS_INFO[k as BonusKey]?.group ?? 'Offence') === g) })).filter((x) => x.keys.length);
  const pct = (k: string) => !(BONUS_INFO[k as BonusKey]?.int ?? ['atk', 'def'].includes(k));
  const fmt = (k: string, v: number) => (pct(k) ? `+${(v * 100).toFixed(1).replace(/\.0$/, '')}%` : `+${Math.round(v)}`);

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  let info = $state<Info | null>(null);
  let sel = $state<number | null>(null);
  let picks = $state<string[]>([]);
  let mode = $state<'random' | 'target'>('random');
  let filter = $state<'all' | 'worn' | 'bag'>('all');

  async function load() {
    const { data } = await supabase.rpc('enchant_info');
    info = data as Info;
  }
  $effect(() => { void load(); });

  const items = $derived((info?.items ?? []).filter((i) => filter === 'all' || (filter === 'worn' ? i.equipped : !i.equipped)));
  // v0.9.9: sorted and grouped like the bag (the server's list joined to your inventory).
  const enchView = new ItemView<EnchItem>('enchant', (i) => {
    const e = me.inventory.find((x) => x.id === i.id);
    return e ? fromEntry(e) : { t: { name: i.name, slot: i.slot, min_level: i.level, rarity: i.rarity, value: 0 } as ItemTemplate, id: i.id, name: i.name, rarity: i.rarity };
  });
  const enchGroups = $derived(enchView.apply(items, game.weaponTypes));
  const item = $derived(info?.items.find((i) => i.id === sel) ?? null);
  const canTarget = $derived(!!info && info.level >= info.target_level);

  function choose(i: EnchItem) {
    sel = sel === i.id ? null : i.id;
    picks = [];
  }
  function toggle(k: string) {
    if (picks.includes(k)) picks = picks.filter((x) => x !== k);
    else if (info && picks.length < info.lines) picks = [...picks, k];
  }
  function costOk(c: { essence: number; cutgem: number; gold: number }, tier: number) {
    return have(`essence_${tier}`) >= c.essence && have(`cutgem_${tier}`) >= c.cutgem && me.character.gold >= c.gold;
  }
  const targetCost = (i: EnchItem) => ({
    essence: i.cost_target_line.essence * Math.max(1, picks.length),
    cutgem: i.cost_target_line.cutgem * Math.max(1, picks.length),
    gold: i.cost_target_line.gold * Math.max(1, picks.length),
  });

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
  async function disenchant(i: EnchItem) {
    if (!await confirm(`Break ${i.name} into ${i.disenchant} essence? The item is gone for good.`)) return;
    sel = null;
    await run('disenchant', { p_inv: i.id }, (d) => `You draw ${d} essence out of ${i.name}.`);
  }
</script>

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
          <ItemIcon kind={i.slot === 'weapon' ? 'weapon' : i.slot} rarity={i.rarity} size={30} />
          <span class="grow">
            <strong class={i.rarity}>{i.name}</strong>
            <span class="muted small">lv {i.level}{i.equipped ? ' · worn' : ''}</span>
            {#if Object.keys(i.ench).length}<span class="ench small">✧ {lines(i.ench)}</span>{/if}
          </span>
        </button>
        {#if sel === i.id}
          <div class="box stack">
            <div class="modes">
              <button class:active={mode === 'random'} onclick={() => (mode = 'random')}>Random</button>
              <button class:active={mode === 'target'} disabled={!canTarget} onclick={() => (mode = 'target')}>Targeted{canTarget ? '' : ` (Enchanting ${info.target_level})`}</button>
            </div>
            {#if mode === 'random'}
              <p class="small muted">{info.lines} random stat{info.lines > 1 ? 's' : ''}, each rolled 50-100% of its best.</p>
              <div class="cost small">
                <span class:bad={have(`essence_${i.tier}`) < i.cost_random.essence}>{i.cost_random.essence} × {resName(`essence_${i.tier}`)} ({have(`essence_${i.tier}`)})</span>
                <span class:bad={me.character.gold < i.cost_random.gold}>{i.cost_random.gold} gold</span>
              </div>
              <button class="primary" disabled={game.busy || !costOk(i.cost_random, i.tier)} onclick={() => enchantRandom(i)}>✧ Enchant at random</button>
            {:else}
              <p class="small muted">Pick up to {info.lines} stat{info.lines > 1 ? 's' : ''}; each rolls 75-100% of its best (shown).</p>
              {#each grouped(i.pool) as grp (grp.g)}
              <div class="stats">
                <span class="glabel small muted">{grp.g}</span>
                {#each grp.keys as k (k)}
                  <button class="stat small" class:active={picks.includes(k)} onclick={() => toggle(k)} title={BONUS_INFO[k as BonusKey]?.text.replace('{0}', fmt(k, i.max[k]).replace('+', '')) ?? ''}
                    disabled={!picks.includes(k) && picks.length >= info.lines}>{STAT[k] ?? k} <span class="muted">{fmt(k, i.max[k])}</span></button>
                {/each}
              </div>
              {/each}
              {@const tc = targetCost(i)}
              <div class="cost small">
                <span class:bad={have(`essence_${i.tier}`) < tc.essence}>{tc.essence} × {resName(`essence_${i.tier}`)} ({have(`essence_${i.tier}`)})</span>
                <span class:bad={have(`cutgem_${i.tier}`) < tc.cutgem}>{tc.cutgem} × {resName(`cutgem_${i.tier}`)} ({have(`cutgem_${i.tier}`)})</span>
                <span class:bad={me.character.gold < tc.gold}>{tc.gold} gold</span>
              </div>
              <button class="primary" disabled={game.busy || !picks.length || !costOk(tc, i.tier)} onclick={() => enchantTarget(i)}>✧ Enchant {picks.map((k) => STAT[k]).join(', ') || '…'}</button>
            {/if}
            {#if !i.equipped && !i.locked}
              <button class="link small dis" disabled={game.busy} onclick={() => disenchant(i)}>Disenchant into {i.disenchant} × {resName(`essence_${i.tier}`)}</button>
            {/if}
          </div>
        {/if}
      </li>
    {/each}
    {/each}
  </ul>
{:else}
  <p class="small muted">The enchanter clears the table…</p>
{/if}

<style>
  .filters { gap: 1rem; align-items: center; }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.15rem; }
  .item { width: 100%; display: flex; gap: 0.6rem; align-items: center; text-align: left; background: transparent;
    border: 1px solid transparent; border-top-color: var(--line); border-radius: 0; padding: 0.45rem 0.2rem; min-height: 44px; }
  .item.on { border: 1px solid var(--accent); border-radius: 8px; }
  .grow { flex: 1; min-width: 0; display: flex; flex-wrap: wrap; gap: 0.1rem 0.5rem; align-items: baseline; }
  .ench { color: #c88ef0; flex-basis: 100%; }
  .box { padding: 0.5rem 0.4rem 0.7rem; gap: 0.5rem; }
  .box > button { justify-self: start; }
  .modes { display: flex; gap: 0.3rem; }
  .modes button.active, .stat.active { border-color: var(--accent); color: var(--accent); }
  .stats { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; margin-bottom: 0.35rem; }
  .glabel { flex-basis: 100%; text-transform: uppercase; letter-spacing: 0.06em; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.9rem; }
  .bad { color: var(--bad, #e06c5a); }
  .dis { color: var(--muted); }
  p { margin: 0; }
</style>
