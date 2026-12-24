<script lang="ts">
  // v0.36.4 (from Workshop.svelte): how long a piece takes, how often it fails and how good it comes out.
  import { dur, excP, failP, fineP, hasQ, missP, pct as pc, qOf, qTip, secsOf } from '../lib/bench.svelte';
  import { rarityName, type Recipe } from '../lib/types';
  import { screen } from '../lib/screen.svelte';
  import CraftWorth from './CraftWorth.svelte';
  import Info from './Info.svelte';
  let { r, aim = '', temper = null, heart = null }: { r: Recipe; aim?: string; temper?: string | null; heart?: string | null } = $props();
</script>

<div class="small odds">
  <span class="muted">⏱ {dur(secsOf(r))} a piece</span>
  {#if missP(r, aim) > 0}<span class="bad" title="{failP(r) > 0 ? 'Below the level the pattern asks for: 25% + 7% for every missing level, at most 95%. ' : ''}{aim ? `Aiming for ${rarityName(aim)}: each step above the pattern's rarity multiplies the chance to come out by 45% (a little better for every level you are above the pattern). ` : ''}A failed piece spends its materials.">✗ {pc(missP(r, aim))} fails</span>{/if}
  {#if aim}<span class="aimed" title="A piece that comes out is at least {rarityName(aim)}, and can still roll rarer">◆ at least {rarityName(aim)}</span>{/if}
  {#if hasQ(r)}<span class="qual" title={qTip(r)}>◈ quality +{pc(qOf(r))} · {pc(fineP(r))} Fine or better{#if screen.phone}<Info>{qTip(r)}</Info>{/if}</span>{/if}
  {#if excP(r) > 0}<span class="good" title={r.out_kind === 'item' && r.kind !== 'ammo' ? 'Exceptional: at least Superior quality and five tries at a higher rarity' : 'Exceptional: double the amount'}>★ {pc(excP(r))} exceptional</span>{/if}
  <CraftWorth {r} {aim} {temper} {heart} />
</div>

<style>
  .odds { display: flex; flex-wrap: wrap; gap: 0.2rem 0.7rem; margin-top: 0.15rem; }
  .aimed { color: #b58cff; }
  .qual { color: #6fb7d9; cursor: help; }
</style>
