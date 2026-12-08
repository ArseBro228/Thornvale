<script lang="ts">
  import { equippedSkills, fightAction, game, startFight } from '../lib/game.svelte';
  import type { Battle, FightAction } from '../lib/types';
  import BattleLog from './BattleLog.svelte';

  let { battle }: { battle: Battle } = $props();

  const me = $derived(game.me!);
  const active = $derived(battle.status === 'active');
  const level = $derived(Number(battle.hero.level ?? me.character.level));
  const skills = $derived(equippedSkills(level));
  const cd = (id: string) => battle.skill_cds?.[id] ?? 0;
  const mana = $derived(battle.mana ?? 0);
  const hasMana = $derived((battle.max_mana ?? 0) > 0);
  const usable = (s: { id: string; mana?: number }) => cd(s.id) === 0 && (!hasMana || (s.mana ?? 0) <= mana);
  const anyReady = $derived(skills.some(usable));
  let skillsOpen = $state(false);
  function act(a: FightAction) {
    skillsOpen = false;
    void fightAction(a);
  }
  const heroPct = $derived((battle.hero_hp / battle.hero_max_hp) * 100);
  const monPct = $derived((battle.monster_hp / battle.monster_max_hp) * 100);
  const loot = $derived(battle.loot_item ? game.lootNames[battle.loot_item] : null);
  const used = $derived(battle.swings_total - battle.swings_left);
  const heavyNext = $derived(!!battle.monster_heavy && battle.turn % battle.monster_heavy === 0);

  function onKey(e: KeyboardEvent) {
    if (!active || game.busy || e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
    const k = e.key.toLowerCase();
    if (skillsOpen && /^[1-9]$/.test(k)) {
      const sk = skills[Number(k) - 1];
      if (sk && usable(sk)) { e.preventDefault(); act(`skill:${sk.id}`); }
      return;
    }
    if (k === 's') { e.preventDefault(); skillsOpen = !skillsOpen; return; }
    if (k === 'escape') { skillsOpen = false; return; }
    const map: Record<string, FightAction> = { a: 'attack', d: 'guard', b: 'bandage', w: 'skip' };
    const a = map[k];
    if (!a || (a === 'bandage' && battle.bandages < 1)) return;
    e.preventDefault();
    act(a);
  }
</script>

<svelte:window onkeydown={onKey} />

<div class="panel stack fight">
  <div class="spread">
    <h2>
      {#if battle.kind === 'boss'}<span class="epic">☠</span>{/if}
      {battle.monster_name} <span class="muted small">lv {battle.monster_level}{battle.kind === 'boss' ? ' · boss' : ''}</span>
    </h2>
    <span class="muted small">{battle.mode === 'auto' ? 'Auto fight · ' : ''}Turn {battle.turn}</span>
  </div>

  {#if battle.ambush && active}
    <p class="bad small banner">Ambush! It struck first. Fight, or try to flee.</p>
  {/if}
  {#if heavyNext && active}
    <p class="small banner warn">A crushing blow is coming this turn. Defend to halve it.</p>
  {/if}

  <div>
    <div class="spread small"><span>{battle.monster_name}{battle.stunned ? ' (stunned)' : ''}{battle.m_weak_turns > 0 ? ` (weakened ${battle.m_weak_turns})` : ''}{battle.dot_turns ? ` (suffering ${battle.dot_dmg}/turn, ${battle.dot_turns})` : ''}</span><span>{battle.monster_hp} / {battle.monster_max_hp}</span></div>
    <div class="bar"><div style="width:{monPct}%; background: var(--bad)"></div></div>
  </div>
  <div>
    <div class="spread small"><span>{me.character.name}{battle.shield ? ` (shield ${battle.shield})` : ''}</span><span>{battle.hero_hp} / {battle.hero_max_hp}</span></div>
    <div class="bar"><div style="width:{heroPct}%; background: var(--good)"></div></div>
  </div>
  {#if hasMana}
    <div>
      <div class="spread small"><span class="muted">Mana</span><span>{mana} / {battle.max_mana}</span></div>
      <div class="bar thin"><div style="width:{(mana / (battle.max_mana || 1)) * 100}%; background: var(--rare)"></div></div>
    </div>
  {/if}

  {#if active}
    <div class="spread small">
      <span>
        Attacks this turn:
        {#each { length: battle.swings_total } as _, i}<span class="pip" class:spent={i < used}></span>{/each}
      </span>
      <span class="muted">Attack speed {Number(battle.hero.speed).toFixed(2)}</span>
    </div>
    <div class="actions">
      <button class="primary big" disabled={game.busy} onclick={() => act('attack')}>Attack</button>
      <button class:open={skillsOpen} disabled={game.busy || skills.length === 0} onclick={() => (skillsOpen = !skillsOpen)}>
        Skills{skills.length === 0 ? ' (none equipped)' : anyReady ? '' : ' (recovering)'}
      </button>
      <button disabled={game.busy} onclick={() => act('guard')} title="End your turn and take half damage">Defend</button>
      <button disabled={game.busy || battle.bandages < 1} onclick={() => act('bandage')} title="Use what is on your belt (set it in the City), ends your turn. {Math.round(Number(battle.hero.belt_heal ?? 0.3) * 100)}% HP">
        {battle.hero.belt_name ?? 'Bandage'} ({battle.bandages})
      </button>
      <button disabled={game.busy} onclick={() => act('skip')} title="End your turn without acting">Skip turn</button>
      <button disabled={game.busy} onclick={() => act('flee')} title="Try to escape. No reward, no penalty.">Flee</button>
    </div>
    {#if skillsOpen}
      <div class="skills">
        {#each skills as sk, i (sk.id)}
          {@const wait = cd(sk.id)}
          {@const short = hasMana && (sk.mana ?? 0) > mana}
          <button class="skill" disabled={game.busy || wait > 0 || short} onclick={() => act(`skill:${sk.id}`)}>
            <span class="spread"><strong>{i + 1}. {sk.name}</strong><span class="small muted">{sk.mana ? `${sk.mana} mana · ` : ''}{wait > 0 ? `ready in ${wait}` : short ? 'not enough mana' : `cooldown ${sk.cooldown - 1}`}</span></span>
            <span class="small muted">{sk.description}</span>
          </button>
        {/each}
        <div class="skill locked small muted">Learn and equip skills on the Skills tab.</div>
      </div>
    {/if}
    <p class="muted small hint">
      Attack can land twice ({Math.round(Number(battle.hero.double ?? 0) * 100)}% double strike chance). Skills use one
      attack and most cost mana. Defend, Bandage, Skip and Flee end your turn. Keys: A attack, S skills, D defend, B bandage, W skip.
    </p>
  {:else}
    <div class="result {battle.status}">
      {#if battle.status === 'won'}
        <strong>Victory</strong> in {battle.turn} turns. +{battle.xp} XP, +{battle.gold} gold{loot ? `, ${loot}` : ''}.
      {:else if battle.status === 'lost'}
        <strong>Defeat.</strong> You lost {-battle.gold} gold and need to rest.
      {:else}
        <strong>The fight ends</strong> without a winner.
      {/if}
      <div class="muted small">
        Dealt {battle.dmg_dealt} · Taken {battle.dmg_taken} · Best hit {battle.best_hit} · Crits {battle.crits}
      </div>
    </div>
    {#if battle.mode === 'manual'}
      <div class="row">
        <button class="primary" disabled={game.busy || !!me.character.action} onclick={() => startFight(battle.monster_id)}>
          Fight another {battle.monster_name}
        </button>
        <button onclick={() => (game.lastBattle = null)}>Back to the map</button>
      </div>
    {/if}
  {/if}

  <BattleLog lines={battle.log} live={active} />
</div>

<style>
  .actions { display: grid; grid-template-columns: repeat(5, 1fr); gap: 0.4rem; }
  .actions .open { border-color: var(--accent); color: var(--accent); }
  .skills { display: grid; gap: 0.4rem; }
  .skill { display: flex; flex-direction: column; align-items: stretch; text-align: left; gap: 0.15rem; }
  .skill.locked { padding: 0.2rem 0.9rem; }
  .actions .big { grid-column: 1 / -1; min-height: 52px; font-size: 1.1rem; }
  .pip { display: inline-block; width: 10px; height: 10px; border-radius: 50%; background: var(--accent); margin-left: 4px; }
  .pip.spent { background: var(--line); }
  .hint { margin: 0; }
  .banner { margin: 0; padding: 0.4rem 0.6rem; border-radius: 8px; background: rgba(208, 100, 79, 0.12); }
  .banner.warn { color: var(--accent); background: rgba(201, 161, 74, 0.12); }
  .result { background: var(--panel-2); border-radius: 8px; padding: 0.6rem 0.8rem; }
  .result.won strong { color: var(--good); }
  .result.lost strong { color: var(--bad); }
  @media (max-width: 480px) {
    .actions { grid-template-columns: 1fr 1fr 1fr; }
    .actions button { padding: 0.5rem 0.3rem; }
  }
</style>
