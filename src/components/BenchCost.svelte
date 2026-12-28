<script lang="ts">
  // v0.43.0: what a piece of work takes, the same at every bench: each material with its colour, how much of it and (in brackets) how much you have, then the gold and the skill. What is missing is red.
  import type { Snippet } from 'svelte';
  import { have } from '../lib/bench.svelte';
  import { game } from '../lib/game.svelte';
  import { num } from '../lib/num';
  let { mats, gold = 0, skill = null, above = false, children }: {
    mats: { id: string; n: number; name?: string; color?: string }[]; gold?: number; skill?: { name: string; need: number; have: number } | null;
    /** the hero's own workshop cannot do it yet */ above?: boolean; children?: Snippet;
  } = $props();
</script>

<div class="bc">
  {#each mats as m (m.id)}<span class:short={have(m.id) < m.n}><i style:background={m.color ?? 'var(--muted)'}></i><strong>{num(m.n)}</strong> {m.name ?? game.resources[m.id]?.name ?? m.id} <span class="h">({num(have(m.id))})</span></span>{/each}
  {#if gold}<span class:short={game.me!.character.gold < gold}><i style:background="#e0b34c"></i>{num(gold)} gold</span>{/if}
  {#if skill && skill.need > 0}<span class:short={skill.have < skill.need}>{skill.name} {skill.need}{skill.have < skill.need ? ` (you: ${skill.have})` : ''}</span>{/if}
  {#if above}<span class="short">needs a better workshop</span>{/if}
  {@render children?.()}
</div>

<style>
  .bc { display: flex; flex-wrap: wrap; gap: 0.1rem 0.8rem; font-size: var(--fs-2); line-height: 1.4; }
  .bc > span { color: var(--good); }
  .bc > span.short { color: var(--bad-text); }
  .h { color: var(--muted); }
  i { display: inline-block; width: 0.65em; height: 0.65em; margin-right: 0.35em; border-radius: 50%; }
</style>
