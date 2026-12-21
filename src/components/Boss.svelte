<script lang="ts">
  import ScreenHead from './ScreenHead.svelte';
  import Info from './Info.svelte';
  import { attackBoss, equippedSkills, game, liveMana, serverNow } from '../lib/game.svelte';
  import { DMG_INFO, type DmgType } from '../lib/types';
  import { __t } from '../lib/i18n/index.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import SkillFacts from './SkillFacts.svelte';

  const COOLDOWN_MS = 30_000;
  let now = $state(serverNow());
  let localNow = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => { now = serverNow(); localNow = Date.now(); }, 500);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const boss = $derived(game.boss);
  const last = $derived(me.character.last_boss_hit ? new Date(me.character.last_boss_hit).getTime() : 0);
  const wait = $derived(Math.max(0, Math.ceil((last + COOLDOWN_MS - now) / 1000)));
  const tooLow = $derived(me.character.level < 3);

  // v0.13.4: strike with an equipped skill. Each skill recovers on the king by its own clock.
  const skills = $derived(equippedSkills());
  const mana = $derived(liveMana(localNow));
  const maxMana = $derived(me.max_mana ?? 0);
  const skillWait = (id: string) => {
    const at = me.character.boss_cds?.[id];
    return at ? Math.max(0, Math.ceil((new Date(at).getTime() - now) / 1000)) : 0;
  };
  const clock = (s: number) => (s >= 60 ? `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}` : `${s}s`);
  let skillsOpen = $state(typeof localStorage !== 'undefined' && localStorage.getItem('tv-boss-skills') !== '0');
  $effect(() => { try { localStorage.setItem('tv-boss-skills', skillsOpen ? '1' : '0'); } catch { /* private mode */ } });
</script>

<div class="stack">
  {#if boss}
    <ScreenHead title={__t('The {0}', [__t(boss.name)])} art="scene-briar-king">
      {#snippet info()}<Info>The heart of the thorns. Every hero in Thornvale strikes the same king. When it falls, everyone who drew blood shares the spoils, and it regrows stronger.</Info>{/snippet}
      {#snippet sub()}Awakening #{boss.generation}{/snippet}
      <div class="bar big"><div style="width:{(boss.hp / boss.max_hp) * 100}%; background: var(--bad)"></div></div>
      <p class="small">{boss.hp.toLocaleString()} / {boss.max_hp.toLocaleString()} HP</p>
      <button class="primary" disabled={tooLow || wait > 0 || game.busy} onclick={() => attackBoss()}>
        {tooLow ? 'Reach level 3 to fight' : wait > 0 ? `Catch your breath (${wait}s)` : 'Strike the king'}
      </button>

      {#if !tooLow}
        <div class="dropr">
        <button class="drop" class:open={skillsOpen} aria-expanded={skillsOpen} onclick={() => (skillsOpen = !skillsOpen)}>
          <span>Strike with a skill{skills.length === 0 ? ' (none equipped)' : ''}</span>
          <span class="small muted">{maxMana > 0 ? `${mana} / ${maxMana} mana` : ''} <span class="caret" aria-hidden="true">{skillsOpen ? '▴' : '▾'}</span></span>
        </button><Info>A skill strike takes the place of your plain strike and uses the skill's own damage, hits and effects. Skills with no blow of their own (heals, shields, wards) add their effect to a plain strike. A stun stops the king's answer, Defend-style skills halve it and a shield soaks it up. Each skill recovers on its own clock (its cooldown × 30 s), and mana comes from your normal pool.</Info>
        </div>
        {#if skillsOpen}
          <div class="skills">
            {#each skills as sk (sk.id)}
              {@const cd = skillWait(sk.id)}
              {@const short = (sk.mana ?? 0) > mana}
              {@const dt = (sk.dmg_type ?? 'physical') as DmgType}
              <button class="skill" disabled={game.busy || wait > 0 || cd > 0 || short} onclick={() => attackBoss(sk.id)}>
                <SkillIcon skill={sk} size={34} dim={cd > 0 || short} />
                <span class="body">
                  <span class="spread">
                    <strong>{__t(sk.name)}{#if sk.kind !== 'support'}{' '}<span style="color:{DMG_INFO[dt].color}">{DMG_INFO[dt].icon}</span>{/if}</strong>
                    <span class="small muted">{sk.mana ? __t('{0} mana · ', [sk.mana]) : ''}{cd > 0 ? `ready in ${clock(cd)}` : short ? 'not enough mana' : wait > 0 ? `${wait}s` : `recovers ${clock(Math.max(1, sk.cooldown) * 30)}`}</span>
                  </span>
                  <SkillFacts skill={sk} compact />
                </span>
              </button>
            {/each}
            {#if skills.length === 0}
              <p class="small muted">Learn and equip skills on the Skills tab to use them here.</p>
            {/if}
          </div>
        {/if}
      {/if}
    </ScreenHead>
  {/if}

  <div class="panel">
    <h3>Damage this awakening</h3>
    {#if game.board.length === 0}<p class="muted small">No one has struck yet. Be the first.</p>{/if}
    <ol class="board">
      {#each game.board as b (b.character_id)}
        <li class:me={b.character_id === me.character.id}>
          <span>{b.name}</span><span class="muted small">{b.hits} hits</span><strong>{b.damage.toLocaleString()}</strong>
        </li>
      {/each}
    </ol>
  </div>
</div>

<style>
  .dropr { display: flex; align-items: center; }
  .dropr .drop { flex: 1; }
  .bar.big { height: 18px; }
  .board { margin: 0; padding-left: 1.4rem; }
  .board li { padding: 0.25rem 0; }
  .board li > * + * { margin-left: 0.6rem; }
  .board li.me { color: var(--accent); }
  .drop { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; }
  .skills { display: grid; gap: 0.4rem; }
  .skill { display: flex; gap: 0.6rem; align-items: flex-start; text-align: left; padding: 0.5rem 0.6rem; }
  .skill .body { flex: 1; min-width: 0; display: grid; gap: 0.1rem; }
</style>
