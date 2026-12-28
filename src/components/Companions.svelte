<script lang="ts">
  /**
   * Companions and summons fighting beside a hero. Both have their own HP bar (same style as the
   * hero's bar). Companions sit out the rest of a fight once they fall; summons (v0.17.6) also
   * show how many turns they have left and their reach, and crumble when destroyed.
   */
  import { __t } from '../lib/i18n/index.svelte';
  import type { Pet } from '../lib/types';
  import { petArt } from '../lib/art';
  import ArtIcon from './ArtIcon.svelte';
  import DualMeter from './DualMeter.svelte';

  let { pets = [], compact = false, aim = null, onaim }: { pets?: Pet[]; compact?: boolean; /** v0.40.8: the one who gets your healing */ aim?: number | null; /** a tap aims your healing (again: takes it back) */ onaim?: (i: number | null) => void } = $props();
  const down = (p: Pet) => p.kind !== 'summon' && (p.hp ?? 0) <= 0;
  const hasHp = (p: Pet) => typeof p.hp === 'number' && (p.max_hp ?? 0) > 0;
  function tip(p: Pet): string {
    const bits = [`${p.name}: hits for ${Math.round(p.power * 100)}% of your attack every turn`];
    if (hasHp(p)) bits.push(`${p.hp}/${p.max_hp} HP${p.def ? `, ${p.def} armor` : ''}`);
    if (p.reach) bits.push(`reach ${p.reach}${p.eng ? __t(" (at the foe's side)") : ''}`);
    if (p.part) bits.push(`${p.part} part${p.part === 1 ? '' : 's'}: use its skill again to add one and repair it`);
    if (p.taunt) bits.push('draws the foe\'s blows');
    bits.push(p.kind === 'summon' ? 'Foes often strike it instead of you; destroyed, it is gone for this fight' : 'The monster sometimes attacks it instead of you');
    return bits.join('. ') + '.';
  }
</script>

{#if pets.length}
  <div class="pets" class:compact>
    {#each pets as p, i (p.id + ':' + i)}
      <svelte:element this={onaim && hasHp(p) && !down(p) ? 'button' : 'div'} class="pet" class:down={down(p)} class:summon={p.kind === 'summon'} class:aimed={aim === i} title={tip(p)}
        role={onaim && hasHp(p) && !down(p) ? 'button' : undefined} aria-pressed={onaim ? aim === i : undefined} onclick={onaim && hasHp(p) && !down(p) ? () => onaim(aim === i ? null : i) : undefined}>
        <ArtIcon art={petArt(p)} size={compact ? 22 : 34} round><span class="icon" aria-hidden="true">{p.icon}</span></ArtIcon>
        <div class="body">
          <div class="head small">
            <span class="nm">{p.name}</span>
            <span class="muted tag">
              {#if p.kind === 'summon'}{#if p.taunt}🛡{' '}{/if}{#if p.reach && !compact}↔{p.reach}{p.turns || p.part ? ' · ' : ''}{/if}{#if p.part}⚙ {p.part} {p.part === 1 ? 'part' : 'parts'}{p.turns ? ' · ' : ''}{/if}{#if p.turns}{p.turns} {p.turns === 1 ? 'turn' : 'turns'} left{/if}{:else if down(p)}down until next fight{:else if !compact}{Math.round(p.power * 100)}% atk{/if}
            </span>
          </div>
          {#if p.kind === 'summon'}
            {#if hasHp(p)}<DualMeter hp={p.hp ?? 0} maxHp={p.max_hp ?? 1} ally size={compact ? 'sm' : 'md'} labels={false} />{/if}
            {#if p.turns}<div class="turns" aria-label="{p.turns} turns left">
              {#each { length: p.max_turns ?? p.turns ?? 0 } as _, i}<span class="t" class:gone={i >= (p.turns ?? 0)}></span>{/each}
            </div>{/if}
          {:else}
            <DualMeter hp={p.hp ?? 0} maxHp={p.max_hp ?? 1} ally size={compact ? 'sm' : 'md'} labels={false} />
          {/if}
        </div>
      </svelte:element>
    {/each}
  </div>
{/if}

<style>
  .pets { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(200px, 100%), 1fr)); gap: 0.4rem; }
  .pets.compact { grid-template-columns: minmax(0, 1fr); gap: 0.25rem; }
  .pet { min-width: 0; display: flex; align-items: center; gap: 0.45rem; padding: 0.3rem 0.5rem; border-radius: 8px;
         background: rgba(122, 176, 98, 0.08); border: 1px solid rgba(122, 176, 98, 0.3); }
  button.pet { min-height: 0; color: inherit; text-align: left; font-weight: 400; }
  .pet.aimed { border-color: var(--good); border-style: solid; box-shadow: 0 0 0 1px var(--good); }
  .compact .pet { padding: 0.15rem 0.35rem; background: transparent; border-style: dashed; }
  .pet.summon { background: rgba(122, 176, 98, 0.04); border-style: dashed; }
  .pet.down { opacity: 0.5; filter: grayscale(0.7); }
  .icon { font-size: 1.25rem; line-height: 1; }
  .compact .icon { font-size: 1rem; }
  .body { flex: 1; min-width: 0; display: grid; gap: 0.2rem; }
  .head { display: flex; align-items: baseline; gap: 0.4rem; min-width: 0; }
  .nm { flex: 1 1 0; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--good); font-weight: 600; }
  .tag { flex: 0 0 auto; font-size: max(0.72rem, var(--fs-min)); white-space: nowrap; }
  .compact .tag { font-size: max(0.68rem, var(--fs-min)); }
  .turns { display: flex; gap: 3px; }
  .t { flex: 1; height: 6px; border-radius: 3px; background: var(--good); opacity: 0.85; }
  .t.gone { background: var(--line); opacity: 1; }
</style>
