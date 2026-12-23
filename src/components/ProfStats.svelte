<script lang="ts">
  // v0.15.9: the profession side of the Stats panel: Auto-Gathering efficiency and what the Masters taught you.
  import Metal from './Metal.svelte';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { game } from '../lib/game.svelte';
  import { GATHER_INFO, GATHER_PROF, PROF_LABEL, profLevel, profXpFor, qualityAvg, qualityChances, QUALITIES, QUALITY_LABEL, QUALITY_MULT, type GatherKind, type ProfSheet, tierName } from '../lib/types';

  const me = $derived(game.me!);
  let sheet = $state<ProfSheet | null>(null);
  let missing = $state(false);
  async function load() {
    const { data, error } = await supabase.rpc('profession_sheet');
    if (error) missing = true; else sheet = data as ProfSheet;
  }
  onMount(load);
  // Re-read when a rank is bought or a tool changes.
  let seen = '';
  $effect(() => {
    const key = JSON.stringify(me.trainings ?? {}) + me.inventory.filter((e) => e.equipped).map((e) => `${e.id}+${e.upgrade ?? 0}`).join(',');
    if (seen && key !== seen) void load();
    seen = key;
  });
  const KINDS: GatherKind[] = ['mine', 'forest', 'herbs', 'water'];
  const pct = (v: number | undefined) => `${Math.round((v ?? 0) * 1000) / 10}%`;
  const xp = (id: string) => me.profs?.[id] ?? 0;
  const CRAFTS = ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'gemcutting', 'alchemy', 'enchanting', 'runecrafting'];
  const b = (prof: string, eff: string) => sheet?.bonus?.[prof]?.[eff] ?? 0;
  // v0.16.5: item quality. The bonus for a pattern of your own level, and for one 30 levels below (the most skill can add).
  const TOOL: Record<string, string> = { smithing: 'hammer', woodworking: 'saw', leatherworking: 'knife', tailoring: 'needle', gemcutting: 'chisel', enchanting: 'enchanting rod' };
  const PLAIN = qualityChances(0);
  const sign = (v: number) => `${v >= 0 ? '+' : '−'}${Math.round(Math.abs(v) * 1000) / 10}%`;
  /** The trade whose details are open. */
  let open = $state<string | null>(null);
</script>

<!-- v0.34.0: one line for each trade (its level and the number that matters); a tap opens the rest. -->
<div class="panel">
  <h3>Gathering<Info>What an hour of gathering brings at the best tier your skill opens, with the tool you carry. Auto-Gathering keeps going while you are away (up to 12 hours) until the Resource Bag is full.</Info></h3>
  {#if missing}
    <p class="small muted">These numbers open with the next server update.</p>
  {:else if !sheet}
    <p class="small muted">Counting…</p>
  {:else}
    {#each KINDS.filter((k) => sheet?.gather[k]) as k (k)}
      {@const g = sheet.gather[k]}
      {@const p = GATHER_PROF[k]}
      {@const on = open === p}
      <button class="tr" aria-expanded={on} onclick={() => (open = on ? null : p)}>
        <span class="nm"><span aria-hidden="true">{GATHER_INFO[k].icon}</span> {PROF_LABEL[p]} <b>{g.prof_level}</b></span>
        <span class="val"><b>{g.per_hour.toLocaleString()}</b> <span class="small muted">units an hour</span></span><span class="car" aria-hidden="true">{on ? '▴' : '▾'}</span>
      </button>
      {#if on}
        <div class="open">
          <div class="rows small">
            <div><span>Best places</span><b><Metal t={g.tier} /></b></div>
            <div><span>Time per attempt</span><b>{g.secs}s</b></div>
            <div><span>Chance to find</span><b>{pct(g.chance)}</b></div>
            <div><span>Units per find</span><b>{g.yield_avg}</b></div>
            <div><span>Extra unit chance</span><b>{pct(g.extra_chance + (g.extra_master ?? 0))}</b></div>
            {#if g.gem_chance}<div><span>Gem with a find</span><b>{pct(g.gem_chance)}</b></div>{/if}
            <div><span>XP per find</span><b>{Math.round(g.xp_find * (1 + (g.xp_master ?? 0)))}</b></div>
          </div>
          <p class="small muted">Speed: base {g.base_secs}s, {PROF_LABEL[p]} +{pct(g.speed_prof)}, tool{g.tool?.name ? ` (${g.tool.name})` : ''} +{pct(g.speed_tool)}{(g.speed_master ?? 0) > 0 ? `, Master +${pct(g.speed_master)}` : ''}. Never faster than 4s.</p>
        </div>
      {/if}
    {/each}
    <div class="rows small wide">
      <div title="Strength, Vitality, your backpack and your mount set it"><span>Resource Bag</span><b>{sheet.res_used.toLocaleString()} / {sheet.res_cap.toLocaleString()}</b></div>
      <div title="Skinning level, your skinning knife and the Master Skinner raise it."><span>Hide from a beast (Skinning {profLevel(xp('skinning'))})</span><b>{pct(sheet.spoils?.skinning ?? sheet.skin_chance)}</b></div>
      {#if sheet.spoils}
        <div title="Tailoring level and your needle raise it."><span>Rags from folk (Tailoring {profLevel(xp('tailoring'))})</span><b>{pct(sheet.spoils.tailoring)}</b></div>
        <div title="Mining level and your pickaxe raise it."><span>Ore from a golem or elemental (Mining {profLevel(xp('mining'))})</span><b>{pct(sheet.spoils.mining)}</b></div>
        <div title="Herbalism level and your sickle raise it."><span>Herbs from a plant (Herbalism {profLevel(xp('herbalism'))})</span><b>{pct(sheet.spoils.herbalism)}</b></div>
      {/if}
    </div>
  {/if}
</div>

<div class="panel">
  <h3>Crafting<Info>Levels come from making things. Each craft has a Master in the Profession Masters district of Hearthmoor who sells lasting perks.</Info></h3>
  {#each CRAFTS as p (p)}
    {@const lv = profLevel(xp(p))}
    {@const q = sheet?.quality?.[p]}
    {@const on = open === p}
    <button class="tr" aria-expanded={on} onclick={() => (open = on ? null : p)}>
      <span class="nm">{PROF_LABEL[p]} <b>{lv}</b></span>
      {#if q}<span class="val" title="Quality bonus on a pattern of your level"><b>+{pct(q.base)}</b> <span class="small muted">quality</span></span>{/if}<span class="car" aria-hidden="true">{on ? '▴' : '▾'}</span>
      <span class="meter"><i style="width:{lv >= 100 ? 100 : ((xp(p) - profXpFor(lv)) / Math.max(1, profXpFor(lv + 1) - profXpFor(lv))) * 100}%"></i></span>
    </button>
    {#if on}
      <div class="open">
        <div class="small muted">
          {#if lv < 100}{xp(p) - profXpFor(lv)}/{profXpFor(lv + 1) - profXpFor(lv)} XP{/if}
        </div>
        <div class="small muted">
          {#if sheet && sheet.bonus?.[p]}
            {[b(p, 'craft_safe') ? `failures −${pct(b(p, 'craft_safe'))}` : '', b(p, 'craft_exc') ? `exceptional +${pct(b(p, 'craft_exc'))}` : '',
              b(p, 'craft_save') ? `materials kept ${pct(b(p, 'craft_save'))}` : '', b(p, 'craft_speed') ? `speed +${pct(b(p, 'craft_speed'))}` : '',
              b(p, 'prof_xp') ? `XP +${pct(b(p, 'prof_xp'))}` : ''].filter(Boolean).join(' · ')}
          {:else}No Master perks yet.{/if}
        </div>
        {#if q}
          {@const c = qualityChances(q.base)}
          {@const top = Math.min(1.5, q.base + 0.3)}
          {@const one = qualityChances(top)}
          <div class="rows small">
            <div title="Fine Finish, taught by this craft's Master: +6% a rank, 5 ranks"><span>Master: Fine Finish</span><b>+{pct(q.train)}</b></div>
            <div title="+4% for each tier of the {TOOL[p]} you carry in its tool slot"><span>Tool ({q.tool_tier ? `${tierName(q.tool_tier)} ${TOOL[p]}` : `no ${TOOL[p]}`})</span><b>+{pct(q.tool)}</b></div>
            <div title="+2% for each upgrade level of that tool at the Enhancement Center, at most +20%"><span>Tool upgrades (+{q.upgrade_lv})</span><b>+{pct(q.upgrade)}</b></div>
            <div title="+1% for every profession level you are above the pattern you work, at most +30%. A pattern 30 levels below your skill gets all of it."><span>Skill above the pattern</span><b>+0% to +30%</b></div>
          </div>
          <div class="chances small">
            {#each QUALITIES as k, i (k)}<div class:dim={c[i] < 0.0005}><span>{QUALITY_LABEL[k]}</span><b>{pct(c[i])}</b></div>{/each}
          </div>
          <p class="small muted">Average base stats {sign(qualityAvg(q.base) - 1)}. On a pattern 30 or more levels below your skill the bonus is +{pct(top)}: {QUALITIES.map((k, i) => `${QUALITY_LABEL[k]} ${pct(one[i])}`).join(', ')}. Exceptional work is always at least Superior.</p>
        {/if}
      </div>
    {/if}
  {/each}
  <Fold id="makes" title="Item quality" plain>
    {#snippet info()}<Info>Every piece of gear has a make that scales its base numbers. Drops and shop goods roll the plain chances. What you craft rolls with your <strong>quality bonus</strong>: it moves chance away from Crude and Normal to the better makes. The Guide (Gathering and crafting, Item quality) has the whole rule.</Info>{/snippet}
    <div class="qt-wrap">
      <table class="qt small">
        <thead><tr><th>Make</th>{#each QUALITIES as k (k)}<th>{QUALITY_LABEL[k]}</th>{/each}<th title="Average base stats of a piece">Average</th></tr></thead>
        <tbody>
          <tr><th>Base stats</th>{#each QUALITIES as k (k)}<td>{sign(QUALITY_MULT[k] - 1)}</td>{/each}<td></td></tr>
          <tr><th>Drops and shops</th>{#each PLAIN as c, i (i)}<td>{pct(c)}</td>{/each}<td>{sign(qualityAvg(0) - 1)}</td></tr>
        </tbody>
      </table>
    </div>
    <p class="small muted">The whole bonus is capped at +150%. Alchemy and Runecrafting make no gear, so they have no quality.</p>
  </Fold>
</div>

<style>
  .qt-wrap { overflow-x: auto; }
  .qt { border-collapse: collapse; width: 100%; }
  .qt th, .qt td { border-bottom: 1px dotted var(--border); padding: 0.2rem 0.5rem; text-align: right; white-space: nowrap; }
  .qt th:first-child { text-align: left; }
  .chances { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 0.25rem; text-align: center; }
  .chances div { border: 1px solid var(--border); border-radius: 6px; padding: 0.2rem 0.1rem; display: flex; flex-direction: column; min-width: 0; font-size: max(0.72rem, var(--fs-min)); overflow: hidden; }
  .chances b { font-size: 0.85rem; }
  .chances .dim { opacity: 0.45; }
  .tr { position: relative; display: flex; align-items: center; gap: 0.6rem; width: 100%; min-height: 2.7rem; padding: 0.3rem 0; background: none; border: 0; border-bottom: 1px solid var(--line); border-radius: 0; text-align: left; }
  .tr:hover .nm { color: var(--accent); }
  .nm { flex: 1; min-width: 0; }
  .val { white-space: nowrap; font-variant-numeric: tabular-nums; }
  .car { color: var(--muted); }
  .open { display: grid; gap: 0.4rem; padding: 0.5rem 0 0.8rem 0.8rem; border-bottom: 1px solid var(--line); }
  .rows { display: grid; grid-template-columns: 1fr; gap: 0.15rem; }
  .rows.wide { margin-top: 0.6rem; }
  .rows div { display: flex; justify-content: space-between; gap: 0.6rem; }
  .rows span { color: var(--muted); }
  /* The way to the next level, along the line under the row. */
  .meter { position: absolute; left: 0; right: 0; bottom: -1px; height: 2px; }
  .meter i { display: block; height: 100%; background: var(--good); }
</style>
