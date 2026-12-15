<script lang="ts">
  // v0.11.5: a skill's numbers as small chips: damage, stun (and for how long), cooldown, mana...
  import { game } from '../lib/game.svelte';
  import { skillFacts } from '../lib/skillfacts';
  import type { Skill } from '../lib/types';
  let { skill, compact = false }: { skill: Skill; compact?: boolean } = $props();
  const facts = $derived(skillFacts(skill, game.me).filter((f) => !compact || (f.tone !== 'mana' && f.tone !== 'cd')));
</script>

<span class="facts" class:compact>
  {#each facts as f, i (i)}<span class="f {f.tone}"><b>{f.k}</b> {f.v}</span>{/each}
</span>

<style>
  .facts { display: flex; flex-wrap: wrap; gap: 0.2rem 0.35rem; margin-top: 0.2rem; font-size: max(0.78rem, var(--fs-min)); line-height: 1.25; }
  .f { background: var(--panel-2); border: 1px solid var(--line); border-radius: 6px; padding: 0.05rem 0.4rem; }
  .compact .f { font-size: max(0.72rem, var(--fs-min)); }
  .f b { font-weight: 600; color: var(--muted); }
  .dmg b { color: #e0a060; }
  .stun { border-color: #c9a14a; }
  .stun b { color: #e8c25a; }
  .nostun { opacity: 0.7; }
  .heal b { color: var(--good); }
  .debuff b { color: #c98ad8; }
  .buff b { color: #7fb4e6; }
  .cd b, .mana b { color: #8fb7d9; }
</style>
