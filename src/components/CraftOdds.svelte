<script lang="ts">
  // v0.36.4 (from Workshop.svelte): how long a piece takes, how often it fails and how good it comes out.
  import { excP, failP, fineP, hasQ, missP, pct as pc, qOf, qTip, secsOf } from '../lib/bench.svelte';
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { rarityName, type Recipe } from '../lib/types';
  import { isHolderId } from '../lib/ammo';
  import { screen } from '../lib/screen.svelte';
  import CraftWorth from './CraftWorth.svelte';
  import Info from './Info.svelte';
  import NavIcon from './NavIcon.svelte';
  let { r, aim = '', temper = null, heart = null, brief = false }: { r: Recipe; aim?: string; temper?: string | null; heart?: string | null; /** the button below says how long it takes */ brief?: boolean } = $props();
</script>

<div class="small odds">
  {#if !brief}<span class="muted ic"><NavIcon name="clock" size={14} /><span>{fmtDur(secsOf(r))} a piece</span></span>{/if}
  {#if missP(r, aim) > 0}<span class="bad" title="{failP(r) > 0 ? 'Below the level the pattern asks for: 25% + 7% for every missing level, at most 95%. ' : ''}{aim ? `Aiming for ${rarityName(aim)}: each step above the pattern's rarity multiplies the chance to come out by 45% (a little better for every level you are above the pattern). ` : ''}A failed piece spends its materials.">✗ {pc(missP(r, aim))} fails</span>{/if}
  {#if aim}<span class="aimed" title="A piece that comes out is at least {rarityName(aim)}, and can still roll rarer">◆ at least {rarityName(aim)}</span>{/if}
  {#if hasQ(r)}<span class="qual" title={qTip(r)}>◈ quality +{pc(qOf(r))} · {pc(fineP(r))} Fine or better{#if screen.phone}<Info>{qTip(r)}</Info>{/if}</span>{/if}
  {#if excP(r) > 0 && !isHolderId(r.out_id)}<span class="good" title={r.out_kind === 'item' && r.kind !== 'ammo' ? 'Exceptional: at least Superior quality and five tries at a higher rarity' : 'Exceptional: double the amount'}>★ {pc(excP(r))} exceptional</span>{/if}
  <CraftWorth {r} {aim} {temper} {heart} />
</div>

<style>
  .odds { display: flex; flex-wrap: wrap; gap: 0.1rem 0.7rem; margin-top: 0.15rem; line-height: 1.4; }
  .ic { display: inline-flex; align-items: center; gap: 0.3em; }
  .aimed { color: #b58cff; }
  .qual { color: #6fb7d9; cursor: help; }
</style>
