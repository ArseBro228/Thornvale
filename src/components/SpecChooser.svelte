<script lang="ts">
  import { __t } from '../lib/i18n/index.svelte';
  // Pick a specialization: the set of specialist skills a hero wants to master.
  // Shown on the Skill tree and Skills tabs until the hero has chosen one.
  import { chooseSubclass, game } from '../lib/game.svelte';
  import { DMG_INFO, className } from '../lib/types';

  const c = $derived(game.me!.character);
  const specs = $derived(game.subclasses.filter((s) => s.class === c.class));
  const ready = $derived(c.level >= 5);
  // Same colours as the tree's branches.
  const COLORS = ['#d0644f', '#7fb069', '#5b9bd5'];

  const skillsOf = (id: string) =>
    game.skills.filter((s) => s.scope === 'subclass' && s.subclass === id).sort((a, b) => a.min_level - b.min_level);
  const capstoneOf = (id: string) => game.perks.find((p) => p.kind === 'keystone' && p.subclass_id === id);
</script>

<div class="panel stack">
  <h3>{ready ? 'Which skills do you want to master?' : 'Specializations unlock at level 5'}</h3>
  <p class="small muted">
    Every {className(c.class)} can specialize in one family of skills. Pick the one you want to learn: it opens those
    skills on the Skills tab (you still buy and equip each one) and the capstone at the end of its branch in the tree.
    The rest of the passive tree stays open to everyone.
    {ready
      ? `You can change your mind later with a reset at your class trainer in the city (${c.level * 25} gold).`
      : `You are level ${c.level}.`}
  </p>
  <div class="specs">
    {#each specs as s, i (s.id)}
      {@const cap = capstoneOf(s.id)}
      <div class="spec" style="--c:{COLORS[i]}">
        <strong>{__t(s.name)} skills</strong>
        <p class="small muted">{__t(s.description)}</p>
        <ul class="small">
          {#each skillsOf(s.id) as sk (sk.id)}
            <li title={__t(sk.description)}>
              <span class="lv">lv {sk.min_level}</span>
              <span class="ic" style="color:{DMG_INFO[sk.dmg_type ?? 'physical'].color}">{DMG_INFO[sk.dmg_type ?? 'physical'].icon}</span>
              <span><strong>{__t(sk.name)}</strong>: {__t(sk.description)}</span>
            </li>
          {/each}
        </ul>
        {#if cap}<p class="small muted">Capstone: <strong>{cap.name}</strong> (level {cap.req_level}{cap.req_subclass ? '' : `, open to every ${className(c.class)}`}).</p>{/if}
        {#if ready}
          <button class="primary small" disabled={game.busy} onclick={() => chooseSubclass(s.id)}>Specialize in {__t(s.name)}</button>
        {/if}
      </div>
    {/each}
  </div>
</div>

<style>
  .specs { display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 0.6rem; }
  .spec { border: 1px solid var(--line); border-top: 3px solid var(--c); border-radius: 10px; padding: 0.6rem; background: var(--panel-2); display: flex; flex-direction: column; gap: 0.35rem; }
  .spec > strong { color: var(--c); }
  .spec p { margin: 0; }
  .spec ul { list-style: none; padding: 0; margin: 0; display: flex; flex-direction: column; gap: 0.3rem; }
  .spec li { display: flex; gap: 0.35rem; align-items: baseline; }
  .spec .lv { flex: none; min-width: 2.6rem; color: var(--muted); font-variant-numeric: tabular-nums; }
  .spec .ic { flex: none; }
  .spec button { margin-top: auto; align-self: flex-start; }
</style>
