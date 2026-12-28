<script lang="ts">
  // v0.16.0: a profession's level and the way to the next one, shown where the work happens.
  import { game } from '../lib/game.svelte';
  import { PROF_LABEL, profLevel, profXpFor } from '../lib/types';
  let { prof, gained = 0 }: { prof: string; gained?: number } = $props();
  const xp = $derived(game.me?.profs?.[prof] ?? 0);
  const lv = $derived(profLevel(xp));
  const from = $derived(profXpFor(lv));
  const to = $derived(profXpFor(Math.min(100, lv + 1)));
</script>

<div class="pp small" title="{PROF_LABEL[prof] ?? prof}: {xp.toLocaleString()} XP in all">
  <div class="spread">
    <span><strong>{PROF_LABEL[prof] ?? prof} · level {lv}</strong>{#if gained > 0}{' '}<span class="good">+{gained.toLocaleString()} XP this run</span>{/if}</span>
    <span class="muted">{lv >= 100 ? 'mastered' : `${(xp - from).toLocaleString()} / ${(to - from).toLocaleString()} XP to level ${lv + 1}`}</span>
  </div>
  <div class="m"><i style:width="{lv >= 100 ? 100 : Math.min(100, ((xp - from) / Math.max(1, to - from)) * 100)}%"></i></div>
</div>

<style>
  .pp { display: flex; flex-direction: column; gap: 0.2rem; }
  .m { height: 7px; border-radius: 4px; background: var(--panel-2); border: 1px solid var(--border); overflow: hidden; }
  .m i { display: block; height: 100%; background: var(--accent, #c9a14a); transition: width 0.4s; }
</style>
