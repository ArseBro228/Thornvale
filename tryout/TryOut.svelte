<script lang="ts">
  import SkillTree from '../src/components/SkillTree.svelte';
  import { className } from '../src/lib/types';
  import { screen } from '../src/lib/screen.svelte';
  import { become, forget, game } from './hero.svelte';
  // On a phone the tree fills the screen: the choices come first, and the tree's own Back leads here again.
  game.perksView = screen.hand ? 'skills' : 'perks';
  const CLASSES = ['warden', 'mimic', 'druid', 'twinsoul', 'necromancer', 'artificer', 'arcanist', 'augur', 'priest', 'hourkeeper', 'bard', 'ranger', 'oathsworn', 'monk', 'marshal'];
  const c = $derived(game.me!.character);
  const roles = $derived(game.roles.filter((r) => r.class === c.class));
  const specs = $derived(game.subclasses.filter((s) => s.role === c.role));
</script>

<div class="page">
  <div class="picks">
    <strong>Try the big skill tree</strong>
    <label>Class <select value={c.class} onchange={(e) => become(e.currentTarget.value, c.level)}>{#each CLASSES as k (k)}<option value={k}>{className(k as never)}</option>{/each}</select></label>
    <label>Level <input type="number" min="1" max="70" value={c.level} onchange={(e) => become(c.class, Math.max(1, Math.min(70, Math.round(+e.currentTarget.value) || 1)), c.role, c.subclass, game.me!.perks)} /></label>
    {#if c.role}<label>Subclass <select value={c.role} onchange={(e) => become(c.class, c.level, e.currentTarget.value, null, game.me!.perks)}>{#each roles as r (r.id)}<option value={r.id}>{r.name}</option>{/each}</select></label>{/if}
    {#if c.subclass}<label>Specialization <select value={c.subclass} onchange={(e) => become(c.class, c.level, c.role, e.currentTarget.value, game.me!.perks)}>{#each specs as s (s.id)}<option value={s.id}>{s.name}</option>{/each}</select></label>{/if}
    <button onclick={() => forget()}>Start again</button>
    <span class="note">{game.note || 'A made-up hero: nothing here touches your own.'}</span>
  </div>
  {#if game.perksView === 'perks'}<div class="tree">{#key c.class}<SkillTree />{/key}</div>
  {:else}<button class="primary open" onclick={() => (game.perksView = 'perks')}>Open the tree</button>{/if}
</div>

<style>
  .page { height: 100dvh; display: flex; flex-direction: column; gap: 0.5rem; padding: 0.5rem; box-sizing: border-box; }
  .picks { flex: none; display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem 0.9rem; font-size: 0.95rem; }
  .picks label { display: inline-flex; align-items: center; gap: 0.35rem; }
  .picks input { width: 4.5rem; }
  .note { color: var(--muted); }
  .open { align-self: start; font-size: 1.05rem; }
  .tree { flex: 1; min-height: 0; display: flex; flex-direction: column; }
  .tree :global(.tree-root) { flex: 1; }
</style>
