<script lang="ts">
  import { fightAction, game, startFight } from '../lib/game.svelte';
  import { SKILLS, type Battle, type ClassId } from '../lib/types';
  import BattleLog from './BattleLog.svelte';

  let { battle }: { battle: Battle } = $props();

  const me = $derived(game.me!);
  const active = $derived(battle.status === 'active');
  const skill = $derived(SKILLS[(battle.hero.class as ClassId) ?? me.character.class]);
  const heroPct = $derived((battle.hero_hp / battle.hero_max_hp) * 100);
  const monPct = $derived((battle.monster_hp / battle.monster_max_hp) * 100);
  const loot = $derived(battle.loot_item ? game.lootNames[battle.loot_item] : null);
  const used = $derived(battle.swings_total - battle.swings_left);
  const heavyNext = $derived(!!battle.monster_heavy && battle.turn % battle.monster_heavy === 0);

  function onKey(e: KeyboardEvent) {
    if (!active || game.busy || e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
    const map: Record<string, Parameters<typeof fightAction>[0]> = {
      a: 'attack', '1': 'attack', s: 'skill', '2': 'skill', g: 'guard', '3': 'guard', b: 'bandage', '4': 'bandage',
    };
    const act = map[e.key.toLowerCase()];
    if (!act) return;
    if (act === 'skill' && battle.skill_cd > 0) return;
    if (act === 'bandage' && battle.bandages < 1) return;
    e.preventDefault();
    void fightAction(act);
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
    <p class="small banner warn">A crushing blow is coming this turn. Guard to halve it.</p>
  {/if}

  <div>
    <div class="spread small"><span>{battle.monster_name}{battle.stunned ? ' (stunned)' : ''}</span><span>{battle.monster_hp} / {battle.monster_max_hp}</span></div>
    <div class="bar"><div style="width:{monPct}%; background: var(--bad)"></div></div>
  </div>
  <div>
    <div class="spread small"><span>{me.character.name}</span><span>{battle.hero_hp} / {battle.hero_max_hp}</span></div>
    <div class="bar"><div style="width:{heroPct}%; background: var(--good)"></div></div>
  </div>

  {#if active}
    <div class="spread small">
      <span>
        Attacks this turn:
        {#each { length: battle.swings_total } as _, i}<span class="pip" class:spent={i < used}></span>{/each}
      </span>
      <span class="muted">Attack speed {Number(battle.hero.speed).toFixed(2)}</span>
    </div>
    <div class="actions">
      <button class="primary big" disabled={game.busy} onclick={() => fightAction('attack')}>Attack</button>
      <button disabled={game.busy || battle.skill_cd > 0} onclick={() => fightAction('skill')} title={skill.text}>
        {skill.name}{battle.skill_cd > 0 ? ` (${battle.skill_cd})` : ''}
      </button>
      <button disabled={game.busy} onclick={() => fightAction('guard')} title="End your turn and take half damage">Guard</button>
      <button disabled={game.busy || battle.bandages < 1} onclick={() => fightAction('bandage')} title="Heal 30% HP, ends your turn">
        Bandage ({battle.bandages})
      </button>
      <button disabled={game.busy} onclick={() => fightAction('flee')} title="Try to escape. No reward, no penalty.">Flee</button>
    </div>
    <p class="muted small hint">
      {skill.name}: {skill.text} Guard, Bandage and Flee end your turn. Keys: A, S, G, B.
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
  .actions { display: grid; grid-template-columns: repeat(4, 1fr); gap: 0.4rem; }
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
    .actions { grid-template-columns: 1fr 1fr; }
    .actions button { padding: 0.5rem 0.3rem; }
  }
</style>
