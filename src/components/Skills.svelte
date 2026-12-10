<script lang="ts">
  import SkillFacts from './SkillFacts.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import { equipSkill, game, learnSkill, skillOpen, wandererOpen } from '../lib/game.svelte';
  import { DMG_INFO, className, type Skill, roleEffects } from '../lib/types';
  import SpecChooser from './SpecChooser.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const learned = $derived(me.my_skills ?? {});
  const slots = $derived(me.skill_slots ?? 0);
  const usedSlots = $derived(game.skills.filter((s) => learned[s.id] && skillOpen(s)).length);
  const tomes = $derived(me.inventory.filter((i) => i.item.slot === 'tome' && !i.equipped).length);
  const sub = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const sub2 = $derived(game.subclasses.find((s) => s.id === c.subclass2));
  const secondAt = $derived(me.second_spec_level ?? 25);
  // v0.13.8: class (5), subclass (10), specialization (20).
  const ladder = $derived(me.spec_level !== undefined);
  const role = $derived(game.roles.find((r) => r.id === c.role));
  /** Skills you learned for a specialization you no longer follow: they wait until you switch back. */
  const resting = $derived(game.skills.filter((s) => s.scope === 'subclass' && learned[s.id] !== undefined && !skillOpen(s)));
  const specName = (id: string | null) => __t(game.subclasses.find((s) => s.id === id)?.name ?? '');
  const sp = $derived(game.skillPoints);
  const cost = (s: Skill) => s.skill_points ?? 1;
  const nextSlotAt = $derived(slots >= 10 ? null : (Math.floor(c.level / 5) + 1) * 5);

  const groups = $derived([
    c.class
      ? { title: `${className(c.class)} skills`, chooser: false, note: null, list: game.skills.filter((s) => s.scope === 'class' && s.class === c.class) }
      : { title: 'Classless skills', chooser: false,
          note: 'Tricks of the open road that only heroes without a class can use. Taking a class later clears them and gives their skill points back. A trainer in the Hearthmoor class hall can start you on a class.',
          list: game.skills.filter((s) => s.scope === 'classless') },
    ...(!c.class && wandererOpen()
      ? [{ title: "Wanderer's Path skills", chooser: false,
           note: 'You walked far enough without a master to find your own way. These open only to classless heroes of level 25 and up.',
           list: game.skills.filter((s) => s.scope === 'wanderer') }]
      : []),
    ...(c.class && ladder && role ? [{
      title: `${role.name} skills (your subclass)`, chooser: false,
      note: `${role.role}. ${role.blurb} On your sheet: ${roleEffects(role).map((e) => e.text).join(', ')}.`,
      list: game.skills.filter((s) => s.scope === 'role' && s.role === c.role).sort((a, b) => a.min_level - b.min_level),
    }] : []),
    ...(c.class ? [{
      title: sub ? `${__t(sub.name)} skills (your specialization)` : 'Specialist skills',
      note: sub ? null : 'Specializations open once you have a class.',
      chooser: !sub && !!c.class,
      list: game.skills.filter((s) => s.scope === 'subclass' && s.subclass === c.subclass),
    }] : []),
    ...(sub2
      ? [{ title: `${__t(sub2.name)} skills (your second specialization)`, chooser: false, note: null, list: game.skills.filter((s) => s.scope === 'subclass' && s.subclass === c.subclass2) }]
      : sub && !ladder
        ? [{ title: 'Second specialization', chooser: false, list: [],
             note: c.level >= secondAt ? 'You can add a second specialization now: pick it on the Skill tree tab.' : `At level ${secondAt} you can add a second specialization and learn its skills too.` }]
        : []),
    ...(resting.length
      ? [{ title: 'Skills waiting for you', chooser: false, list: resting,
           note: 'You learned these for a specialization you switched away from. They stay yours: switch back at your class trainer to use them again.' }]
      : []),
    { title: 'Universal skills', chooser: false, note: 'Any class can learn these.', list: game.skills.filter((s) => s.scope === 'universal') },
  ]);

  function state(s: Skill): 'equipped' | 'learned' | 'can' | 'locked' {
    if (learned[s.id] === true) return 'equipped';
    if (learned[s.id] === false) return 'learned';
    if (c.level >= s.min_level) return 'can';
    return 'locked';
  }
  const kindLabel = { physical: 'Physical', magic: 'Magic', support: 'Support' } as const;
</script>

<div class="stack">
  {#if me.skill_slots === undefined}
    <div class="panel"><p class="muted">Skills arrive with the next update.</p></div>
  {:else}
    <div class="panel stack">
      <div class="spread">
        <h2>Skills</h2>
        <span class="small">
          {#if sp}<span class="pts" class:good={sp.left > 0}>{sp.left} skill point{sp.left === 1 ? '' : 's'}</span> · {/if}
          <span class:full={usedSlots >= slots}>{usedSlots} / {slots} slots used</span>
        </span>
      </div>
      <p class="small muted">
        Learn a skill with gold{sp ? ' and skill points (you get 1 every 2 levels plus a bonus point every 10 levels; skills that need a tome cost 2)' : ''} once you reach its level, then equip it. Only equipped skills appear in fights and auto-combat.
        You get 2 slots, plus 1 every 5 levels (up to 10){nextSlotAt ? `: next slot at level ${nextSlotAt}` : ''}.
        Most skills cost mana. You have <strong>{me.max_mana}</strong> mana: what you have left after a fight carries into the next one. It recovers {Math.round((me.stats.mregen ?? 0.05) * 1000) / 10}% each turn in a fight (more with Spirit) and refills slowly between fights (empty to full in {Math.round((me.mana_regen_secs ?? 300) / 60)} minutes).
        Magic skills strike with your spell attack (<strong>{me.stats.matk ?? me.stats.atk}</strong>, from Intellect), other damaging skills with your attack (<strong>{me.stats.atk}</strong>). Skill tree bonuses to skill and spell damage add up to at most +100%. Each skill has a damage type
        (⚔ physical, 🔥 fire, ❄ frost, ⚡ lightning, ☣ poison, ☾ shadow, ✦ arcane): aim for a monster's weak spot.
        {#if tomes}You have {tomes} Ancient Tome{tomes === 1 ? '' : 's'}.{/if}
      </p>
    </div>

    {#each groups as g (g.title)}
      {#if g.chooser}
        <SpecChooser />
      {:else}
      <div class="panel">
        <h3>{g.title}</h3>
        {#if g.note}<p class="muted small">{g.note}</p>{/if}
        {#each g.list as s (s.id)}
          {@const st = state(s)}
          <div class="skill" class:on={st === 'equipped'} class:dim={st === 'locked'}>
            <SkillIcon skill={s} size={40} dim={st === 'locked'} />
            <div class="grow">
              <div>
                <strong>{__t(s.name)}</strong>
                <span class="muted small">
                  {kindLabel[s.kind]}{#if s.dmg_type && s.kind !== 'support' && s.dmg_type !== s.kind}{' · '}<span style="color:{DMG_INFO[s.dmg_type].color}">{DMG_INFO[s.dmg_type].icon} {DMG_INFO[s.dmg_type].name.toLowerCase()}</span>{/if} · lv {s.min_level} · {s.mana ? `${s.mana} mana` : 'no mana'} · cooldown {s.cooldown - 1}{#if s.party}{' · '}<span class="party">👥 whole party</span>{/if}
                </span>
              </div>
              <div class="small">{__t(s.description)}</div>
              <SkillFacts skill={s} />
            </div>
            <div class="row">
              {#if st === 'equipped'}
                <span class="tag">equipped</span>
                <button disabled={game.busy || c.action === 'fight'} onclick={() => equipSkill(s.id, false)}>Unequip</button>
              {:else if st === 'learned'}
                {#if skillOpen(s)}
                  <button disabled={game.busy || c.action === 'fight' || usedSlots >= slots} onclick={() => equipSkill(s.id, true)}>Equip</button>
                {:else}
                  <span class="muted small">{s.scope === 'classless' || s.scope === 'wanderer' ? 'classless only' : `needs ${specName(s.subclass)}`}</span>
                {/if}
              {:else if st === 'can'}
                <button class="primary" disabled={game.busy || c.gold < s.unlock_gold || (s.tome && tomes < 1) || (!!sp && sp.left < cost(s))} onclick={() => learnSkill(s.id)}>
                  Learn {s.unlock_gold}g{sp && cost(s) ? ` + ${cost(s)} pt` : ''}{s.tome ? ' + tome' : ''}
                </button>
              {:else}
                <span class="muted small">level {s.min_level} · {s.unlock_gold}g{sp && cost(s) ? ` · ${cost(s)} skill point${cost(s) === 1 ? '' : 's'}` : ''}{s.tome ? ' + Ancient Tome' : ''}</span>
              {/if}
            </div>
          </div>
        {/each}
      </div>
      {/if}
    {/each}
  {/if}
</div>

<style>
  .skill { display: flex; gap: 0.6rem; align-items: center; padding: 0.55rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .skill.on strong { color: var(--accent); }
  .skill.dim { opacity: 0.55; }
  .grow { flex: 1; min-width: 12rem; }
  .tag { font-size: 0.75rem; border: 1px solid var(--accent); color: var(--accent); border-radius: 6px; padding: 0 0.35rem; }
  .full { color: var(--accent); }
  .pts { font-weight: 600; }
  .party { color: #8fd1a0; }
</style>
