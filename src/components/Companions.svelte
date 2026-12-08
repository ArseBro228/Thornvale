<script lang="ts">
  /**
   * Companions and summons fighting beside a hero. Companions have their own HP bar
   * (same style as the hero's bar) and sit out the rest of a fight once they fall;
   * summons have no HP and show how many turns they have left.
   */
  import type { Pet } from '../lib/types';
  import DualMeter from './DualMeter.svelte';

  let { pets = [], compact = false }: { pets?: Pet[]; compact?: boolean } = $props();
  const down = (p: Pet) => p.kind !== 'summon' && (p.hp ?? 0) <= 0;
</script>

{#if pets.length}
  <div class="pets" class:compact>
    {#each pets as p (p.id)}
      <div class="pet" class:down={down(p)} class:summon={p.kind === 'summon'} title="{p.name}: hits for {Math.round(p.power * 100)}% of your attack every turn{p.kind === 'summon' ? '' : '. The monster sometimes attacks it instead of you.'}">
        <span class="icon" aria-hidden="true">{p.icon}</span>
        <div class="body">
          <div class="head small">
            <span class="nm">{p.name}</span>
            <span class="muted tag">
              {#if p.kind === 'summon'}{p.turns} {p.turns === 1 ? 'turn' : 'turns'} left{:else if down(p)}down until next fight{:else if !compact}{Math.round(p.power * 100)}% atk{/if}
            </span>
          </div>
          {#if p.kind === 'summon'}
            <div class="turns" aria-label="{p.turns} turns left">
              {#each { length: p.max_turns ?? p.turns ?? 0 } as _, i}<span class="t" class:gone={i >= (p.turns ?? 0)}></span>{/each}
            </div>
          {:else}
            <DualMeter hp={p.hp ?? 0} maxHp={p.max_hp ?? 1} ally size={compact ? 'sm' : 'md'} labels={false} />
          {/if}
        </div>
      </div>
    {/each}
  </div>
{/if}

<style>
  .pets { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(200px, 100%), 1fr)); gap: 0.4rem; }
  .pets.compact { grid-template-columns: minmax(0, 1fr); gap: 0.25rem; }
  .pet { min-width: 0; display: flex; align-items: center; gap: 0.45rem; padding: 0.3rem 0.5rem; border-radius: 8px;
         background: rgba(122, 176, 98, 0.08); border: 1px solid rgba(122, 176, 98, 0.3); }
  .compact .pet { padding: 0.15rem 0.35rem; background: transparent; border-style: dashed; }
  .pet.summon { background: rgba(122, 176, 98, 0.04); border-style: dashed; }
  .pet.down { opacity: 0.5; filter: grayscale(0.7); }
  .icon { font-size: 1.25rem; line-height: 1; }
  .compact .icon { font-size: 1rem; }
  .body { flex: 1; min-width: 0; display: grid; gap: 0.2rem; }
  .head { display: flex; align-items: baseline; gap: 0.4rem; min-width: 0; }
  .nm { flex: 1 1 0; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--good); font-weight: 600; }
  .tag { flex: 0 0 auto; font-size: 0.72rem; white-space: nowrap; }
  .compact .tag { font-size: 0.68rem; }
  .turns { display: flex; gap: 3px; }
  .t { flex: 1; height: 6px; border-radius: 3px; background: var(--good); opacity: 0.85; }
  .t.gone { background: var(--line); opacity: 1; }
</style>
