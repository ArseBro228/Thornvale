<script lang="ts">
  // The two choices that follow a class: the subclass (level 10, v0.13.8) and the specialization under it (level 20). A server without that
  // ladder has a specialization at level 5 and a second one at 25. The panel on the Skills page and at the tree names the paths; the choice
  // itself stands in the frame of the first choices (Chooser): one path at a time with everything it opens, and what it costs to change it.
  import { num } from '../lib/num';
  import { chooseRole, chooseSecondSpec, chooseSubclass, game } from '../lib/game.svelte';
  import { DMG_INFO, className, roleEffects } from '../lib/types';
  import { ROLE_MECH } from '../lib/classmech';
  import { crownColor } from '../lib/crowns';
  import { screen } from '../lib/screen.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import type { Choice } from '../lib/choice';
  import Chooser from './Chooser.svelte';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';

  let { second = false }: { second?: boolean } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const ladder = $derived(me.spec_level !== undefined);
  const asRole = $derived(ladder && !c.role);
  const myRole = $derived(game.roles.find((r) => r.id === c.role));
  const roles = $derived(asRole ? game.roles.filter((r) => r.class === c.class).sort((a, b) => a.sort - b.sort) : []);
  const specs = $derived(asRole ? [] : game.subclasses.filter((s) => s.class === c.class && (ladder ? s.role === c.role : !second || s.id !== c.subclass)));
  const at = $derived(asRole ? (me.role_level ?? 10) : second ? (me.second_spec_level ?? 25) : (me.spec_level ?? 5));
  const ready = $derived(c.level >= at);
  const cost = $derived(num(me.switch_spec_cost ?? c.level * 10));

  const skillsOf = (id: string | null) => game.skills.filter((s) => (asRole ? s.scope === 'role' && s.role === id : s.scope === 'subclass' && s.subclass === id)).sort((a, b) => a.min_level - b.min_level);
  const specsOf = (id: string) => game.subclasses.filter((s) => s.role === id).map((s) => trData(s.name)).join(', ');
  /** The named nodes of the specialization's crown on the subclass branch. */
  const crownOf = (id: string) => game.perks.filter((p) => p.subclass_id === id && (p.kind === 'keystone' || p.kind === 'notable')).sort((a, b) => a.req_level - b.req_level || a.sort - b.sort);
  /** "Briar skills": what stands before the first colon. */
  const short = (text: string) => /^[^:.]+/.exec(text)?.[0] ?? text;
  const signOf = (id: string) => DMG_INFO[skillsOf(id).find((s) => s.kind !== 'support')?.dmg_type ?? 'physical'].icon;
  const rows = $derived<Choice[]>(asRole
    ? roles.map((r) => ({ id: r.id, name: trData(r.name), line: trData(r.role), sign: ROLE_MECH[r.id]?.icon ?? '✦', color: 'var(--accent)' }))
    : specs.map((s) => ({ id: s.id, name: trData(s.name), line: short(trData(s.description)), sign: signOf(s.id), color: crownColor(s.id) })));

  let open = $state(false), pick = $state<string | null>(null);
  const role = $derived(roles.find((r) => r.id === pick));
  const spec = $derived(specs.find((s) => s.id === pick));
  const name = $derived(rows.find((r) => r.id === pick)?.name);
  const fx = $derived(role ? roleEffects(role) : []);
  const title = $derived(asRole ? (ready ? __t('Choose your subclass') : __t('Subclasses open at level {0}', [at]))
    : second ? (ready ? __t('Choose a second specialization') : __t('A second specialization opens at level {0}', [at]))
    : ready ? __t('Which skills do you want to master?') : __t('Specializations open at level {0}', [at]));
  const yes = $derived(!ready ? __t('From level {0}', [at]) : asRole ? (name ? __t('Become a {0}', [name]) : __t('Choose a subclass')) : name ? __t('Specialize in {0}', [name]) : __t('Choose a specialization'));
  const note = $derived(!ready ? __t('You are level {0}.', [c.level]) : asRole ? __t('Your class trainer can change it later ({0} gold).', [cost])
    : __t('Your class trainer in the city can switch it later ({0} gold); skills you learned stay yours.', [cost]));

  /** With a name its page; without one the first on a PC and the names on a phone. */
  function show(id?: string) { pick = id ?? (screen.phone ? null : rows[0]?.id ?? null); open = true; }
  async function take() {
    const id = pick;
    if (!id) return;
    await (asRole ? chooseRole(id) : second ? chooseSecondSpec(id) : chooseSubclass(id));
    const now = game.me!.character;   // a refusal is said in a toast, and the window stays
    if ([now.role, now.subclass, now.subclass2].includes(id)) open = false;
  }
</script>

<div class="panel stack">
  <h3>{title}{#if asRole}<Info>Every {className(c.class)} takes one of two paths at level {at}. A subclass is a role: it changes your stat sheet for good or ill, opens four skills of its own, and decides which specializations you can pick at level {me.spec_level}. {ready ? `Your class trainer can change it later (${cost} gold).` : `You are level ${c.level}.`}</Info>
    {:else if second}<Info>From level {at} you can follow a second family of skills next to your first. Its skills and its crown on the branch open too. Your class trainer can switch either one later ({cost} gold), and you keep every skill you learned.</Info>
    {:else}<Info>{#if ladder && myRole}As a <strong>{myRole.name}</strong> you can specialize in one of these families of skills.{:else}Every {className(c.class)} can specialize in a family of skills.{/if} Pick the one you want to learn: it opens its 8 skills on the Skills tab (you still buy and equip each one), and its own crown on your subclass branch, with its masteries and two keystones. The Thornweb stays open to everyone.{#if !ladder}{' '}At level {me.second_spec_level ?? 25} you add a second specialization.{/if} {ready ? `Your class trainer in the city can switch it later (${cost} gold); skills you learned stay yours.` : `You are level ${c.level}.`}</Info>{/if}</h3>
  <div class="paths">
    {#each rows as r (r.id)}
      <button class="path" style:--c={r.color} onclick={() => show(r.id)}><span class="sign" aria-hidden="true">{r.sign}</span><span><strong>{r.name}</strong><span class="small muted">{r.line}</span></span></button>
    {/each}
  </div>
  <button class="cmp" class:primary={ready} onclick={() => show()}>{ready ? 'Compare and choose' : 'Compare them'}</button>
</div>

{#if open}
  <Chooser kind="way" {title} {rows} bind:pick {yes} {note} busy={game.busy || !ready} z="var(--z-over)" onclose={() => (open = false)} onyes={take}
    sub={asRole ? 'Two ways to play your class. Each changes your numbers and opens skills of its own.' : 'Each opens 8 skills and a crown of its own on your branch of the tree.'}>
    {#snippet detail()}
      {#if role || spec}
        <div class="top bare">
          <div class="say">
            <h3>{name}</h3>
            {#if role}<p class="kind">{trData(role.role)}</p>{/if}
            <p>{trData(role ? role.blurb : spec!.description)}</p>
          </div>
          {#if fx.length}
            <dl class="pm">
              {#if fx.some((e) => e.good)}<dt>Gives</dt>{#each fx.filter((e) => e.good) as e (e.text)}<dd class="gives">{e.text}</dd>{/each}{/if}
              {#if fx.some((e) => !e.good)}<dt>Costs</dt>{#each fx.filter((e) => !e.good) as e (e.text)}<dd class="costs">{e.text}</dd>{/each}{/if}
            </dl>
          {/if}
        </div>
        {#if role && ROLE_MECH[role.id]}{@const m = ROLE_MECH[role.id]}<p class="mech"><strong>{m.icon} {m.name}:</strong> {m.long}</p>{/if}
        <h4>The skills it opens</h4>
        <ul>
          {#each skillsOf(pick) as k (k.id)}
            <li>
              <span class="lv">lv {k.min_level}</span>
              <span style:color={DMG_INFO[k.dmg_type ?? 'physical'].color}>{k.kind === 'support' ? '✚' : DMG_INFO[k.dmg_type ?? 'physical'].icon}</span>
              <span><strong>{trData(k.name)}</strong>: {trData(k.description)}<SkillFacts skill={k} compact /></span>
            </li>
          {/each}
        </ul>
        {#if role}<p class="muted">At level {me.spec_level}: {specsOf(role.id)}.</p>
        {:else if spec && crownOf(spec.id).length}<p class="muted">Its crown on the branch: {crownOf(spec.id).map((k) => `${k.name} (level ${k.req_level})`).join(', ')}.</p>{/if}
      {/if}
    {/snippet}
  </Chooser>
{/if}

<style>
  .paths { display: grid; grid-template-columns: repeat(auto-fill, minmax(12.5rem, 1fr)); gap: 0.45rem; }
  .path { display: grid; grid-template-columns: 1.8rem minmax(0, 1fr); gap: 0.6rem; align-items: center; min-height: 3.2rem; padding: 0.35rem 0.7rem; text-align: left; font-weight: normal; line-height: 1.25; border-left: 4px solid var(--c); }
  .path strong, .path .small { display: block; }
  .sign { font-size: 1.25rem; text-align: center; }
  .cmp { justify-self: start; min-height: var(--h-4); }
  .kind { color: var(--accent); }
  .mech { padding-left: 0.7rem; border-left: 3px solid var(--accent); }
  h4 { margin: 0.2rem 0 -0.3rem; }
  ul { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.55rem; }
  li { display: grid; grid-template-columns: 3.5rem 1.3rem minmax(0, 1fr); gap: 0.3rem; align-items: baseline; }
  .lv { color: var(--muted); font-variant-numeric: tabular-nums; white-space: nowrap; }
</style>
