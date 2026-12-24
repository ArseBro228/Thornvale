<script lang="ts">
  // v0.13.8: pick a subclass (level 10): two per class, each a role with its own strengths, costs, four
  // skills for levels 10 to 19 and the specializations that open under it at level 20.
  import { num } from '../lib/num';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { chooseRole, game } from '../lib/game.svelte';
  import { DMG_INFO, className, roleEffects } from '../lib/types';
  import { ROLE_MECH } from '../lib/classmech';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const roles = $derived(game.roles.filter((r) => r.class === c.class));
  const at = $derived(me.role_level ?? 10);
  const specAt = $derived(me.spec_level ?? 20);
  const ready = $derived(c.level >= at);
  const skillsOf = (id: string) => game.skills.filter((s) => s.scope === 'role' && s.role === id).sort((a, b) => a.min_level - b.min_level);
  const specsOf = (id: string) => game.subclasses.filter((s) => s.role === id);
</script>

<div class="panel stack">
  <h3>{ready ? 'Choose your subclass' : `Subclasses open at level ${at}`}<Info>Every {className(c.class)} takes one of two paths at level {at}. A subclass is a role: it changes your stat sheet for good or ill, opens four skills of its own, and decides which specializations you can pick at level {specAt}. {ready ? `Your class trainer can change it later (${num(me.switch_spec_cost ?? c.level * 10)} gold).` : `You are level ${c.level}.`}</Info></h3>
  <div class="roles">
    {#each roles as r (r.id)}
      <div class="role">
        <div class="spread"><strong class="nm">{r.name}</strong><span class="tag">{r.role}</span></div>
        <p class="small muted">{r.blurb}</p>
        {#if ROLE_MECH[r.id]}
          <p class="small mech" title={ROLE_MECH[r.id].long}><strong>{ROLE_MECH[r.id].icon} {ROLE_MECH[r.id].name}:</strong> {ROLE_MECH[r.id].long}</p>
        {/if}
        <div class="fx small">
          {#each roleEffects(r) as e (e.text)}<span class:good={e.good} class:bad={!e.good}>{e.text}</span>{/each}
        </div>
        <ul class="small">
          {#each skillsOf(r.id) as k (k.id)}
            <li>
              <span class="lv">lv {k.min_level}</span>
              <span class="ic" style="color:{DMG_INFO[k.dmg_type ?? 'physical'].color}">{k.kind === 'support' ? '✚' : DMG_INFO[k.dmg_type ?? 'physical'].icon}</span>
              <span><strong>{__t(k.name)}</strong>: {__t(k.description)}<SkillFacts skill={k} compact /></span>
            </li>
          {/each}
        </ul>
        <p class="small muted">At level {specAt}: {specsOf(r.id).map((s) => __t(s.name)).join(', ')}.</p>
        {#if ready}
          <button class="primary small" disabled={game.busy} onclick={() => chooseRole(r.id)}>Become a {r.name}</button>
        {/if}
      </div>
    {/each}
  </div>
</div>

<style>
  .roles { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.6rem; }
  .role { display: grid; gap: 0.4rem; align-content: start; padding: 0.7rem 0.8rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); }
  .nm { font-size: 1.1rem; }
  .tag { font-size: max(0.72rem, var(--fs-min)); border: 1px solid var(--accent); color: var(--accent); border-radius: 999px; padding: 0.05rem 0.5rem; white-space: nowrap; }
  .role p { margin: 0; }
  .mech { border-left: 3px solid var(--accent); padding-left: 0.5rem; }
  .fx { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .fx span { border: 1px solid var(--line); border-radius: 4px; padding: 0 0.4rem; }
  .fx .good { color: var(--good); border-color: color-mix(in srgb, var(--good) 45%, var(--line)); }
  .fx .bad { color: var(--bad); border-color: color-mix(in srgb, var(--bad) 45%, var(--line)); }
  ul { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.3rem; }
  li { display: grid; grid-template-columns: 2.6rem 1.2rem 1fr; gap: 0.3rem; align-items: baseline; }
  .lv { color: var(--muted); }
  @media (max-width: 640px) { .roles { grid-template-columns: 1fr; } }
</style>
