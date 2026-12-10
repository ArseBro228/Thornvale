<script lang="ts">
  import SkillFacts from './SkillFacts.svelte';
  import { skillFactsLine } from '../lib/skillfacts';
  import { __t } from '../lib/i18n/index.svelte';
  // Pick a specialization: the set of specialist skills a hero wants to master.
  // Shown on the Skill tree and Skills tabs until the hero has chosen one; from level 25
  // (v0.8.8) it offers a second one.
  import { chooseSecondSpec, chooseSubclass, game } from '../lib/game.svelte';
  import { DMG_INFO, SPEC_COLORS, className } from '../lib/types';
  import RoleChooser from './RoleChooser.svelte';

  let { second = false }: { second?: boolean } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const all = $derived(game.subclasses.filter((s) => s.class === c.class));
  // v0.13.8: on the ladder a specialization is chosen at level 20 from the ones under your subclass.
  const ladder = $derived(me.spec_level !== undefined);
  const myRole = $derived(game.roles.find((r) => r.id === c.role));
  const specs = $derived(ladder ? all.filter((s) => s.role === c.role) : second ? all.filter((s) => s.id !== c.subclass) : all);
  const firstAt = $derived(me.spec_level ?? 5);
  const secondAt = $derived(me.second_spec_level ?? 25);
  const ready = $derived(c.level >= (second ? secondAt : firstAt));
  const colorOf = (id: string) => SPEC_COLORS[Math.max(0, all.findIndex((s) => s.id === id)) % SPEC_COLORS.length];

  const skillsOf = (id: string) =>
    game.skills.filter((s) => s.scope === 'subclass' && s.subclass === id).sort((a, b) => a.min_level - b.min_level);
  const keystonesOf = (id: string) => game.perks.filter((p) => p.kind === 'keystone' && p.subclass_id === id).sort((a, b) => a.req_level - b.req_level);
  const masteriesOf = (id: string) => game.masteries.filter((m) => m.subclass === id);
  let open = $state<string | null>(null);
</script>

{#if ladder && !c.role}
  <RoleChooser />
{:else}
<div class="panel stack">
  {#if second}
    <h3>{ready ? 'Choose a second specialization' : `A second specialization opens at level ${secondAt}`}</h3>
    <p class="small muted">
      From level {secondAt} you can follow a second family of skills next to your first. Its skills, capstones and masteries
      open too. Your class trainer can switch either one later ({me.switch_spec_cost ?? c.level * 10} gold), and you keep every skill you learned.
    </p>
  {:else}
    <h3>{ready ? 'Which skills do you want to master?' : `Specializations open at level ${firstAt}`}</h3>
    <p class="small muted">
      {#if ladder && myRole}As a <strong>{myRole.name}</strong> you can specialize in one of these families of skills.{:else}Every {className(c.class)} can specialize in a family of skills.{/if}
      Pick the one you want to learn: it opens its 8 skills on
      the Skills tab (you still buy and equip each one), the capstone and apex at the end of its branch in the tree, and its
      masteries. The rest of the passive tree stays open to everyone.{#if !ladder} At level {secondAt} you add a second specialization.{/if}
      {ready
        ? `Your class trainer in the city can switch it later (${me.switch_spec_cost ?? c.level * 10} gold); skills you learned stay yours.`
        : `You are level ${c.level}.`}
    </p>
  {/if}
  <div class="specs">
    {#each specs as s (s.id)}
      {@const sk = skillsOf(s.id)}
      {@const ks = keystonesOf(s.id)}
      {@const ms = masteriesOf(s.id)}
      <div class="spec" style="--c:{colorOf(s.id)}">
        <strong>{__t(s.name)} skills</strong>
        <p class="small muted">{__t(s.description)}</p>
        <ul class="small">
          {#each open === s.id ? sk : sk.slice(0, 4) as k (k.id)}
            <li title={`${__t(k.description)}\n${skillFactsLine(k, game.me)}`}>
              <span class="lv">lv {k.min_level}</span>
              <span class="ic" style="color:{DMG_INFO[k.dmg_type ?? 'physical'].color}">{DMG_INFO[k.dmg_type ?? 'physical'].icon}</span>
              <span><strong>{__t(k.name)}</strong>{open === s.id ? `: ${__t(k.description)}` : ''}{#if open === s.id}<SkillFacts skill={k} compact />{/if}</span>
            </li>
          {/each}
        </ul>
        <button class="link small more" onclick={() => (open = open === s.id ? null : s.id)}>
          {open === s.id ? 'Show less' : `All ${sk.length} skills, capstones and masteries`}
        </button>
        {#if open === s.id}
          {#if ks.length}<p class="small muted">Tree: {ks.map((k) => `${k.name} (level ${k.req_level})`).join(', ')}.</p>{/if}
          {#if ms.length}<p class="small muted">Masteries: {ms.map((m) => m.name).join(', ')}.</p>{/if}
        {/if}
        {#if ready}
          <button class="primary small" disabled={game.busy} onclick={() => (second ? chooseSecondSpec(s.id) : chooseSubclass(s.id))}>Specialize in {__t(s.name)}</button>
        {/if}
      </div>
    {/each}
  </div>
</div>
{/if}

<style>
  .specs { display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 0.6rem; }
  .spec { border: 1px solid var(--line); border-top: 3px solid var(--c); border-radius: 10px; padding: 0.6rem; background: var(--panel-2); display: flex; flex-direction: column; gap: 0.35rem; }
  .spec > strong { color: var(--c); }
  .spec p { margin: 0; }
  .spec ul { list-style: none; padding: 0; margin: 0; display: flex; flex-direction: column; gap: 0.3rem; }
  .spec li { display: flex; gap: 0.35rem; align-items: baseline; }
  .spec .lv { flex: none; min-width: 2.6rem; color: var(--muted); font-variant-numeric: tabular-nums; }
  .spec .ic { flex: none; }
  .spec .more { align-self: flex-start; padding: 0; }
  .spec button.primary { margin-top: auto; align-self: flex-start; }
</style>
