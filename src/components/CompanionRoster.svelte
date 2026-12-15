<script lang="ts">
  // v0.8.1: your hired companions. Call to your side / send back anywhere; train only at a tavern.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { dismiss, loadTavern, ROLE_NAMES, setActive, share, tavern, trainCompanion, type Companion } from '../lib/tavern.svelte';

  let { atTavern = false }: { atTavern?: boolean } = $props();
  onMount(() => {
    if (!tavern.state) void loadTavern();
  });
  const c = $derived(game.me!.character);
  const st = $derived(tavern.state);
  const activeCount = $derived(st?.mine.filter((m) => m.active).length ?? 0);
  const inFight = $derived(Boolean(game.me?.battle));

  function doDismiss(m: Companion) {
    if (confirm(`Part ways with ${m.name}? Hiring them again costs the full price.`)) void dismiss(m);
  }
</script>

{#if st}
  {#if st.mine.length === 0}
    <p class="muted small tuck">{atTavern ? 'No one follows you yet.' : 'No companions. Hire one at a tavern: The Thorn & Tankard in Hearthmoor, or a guild city with a tavern.'}</p>
  {:else}
    <div class="roster">
      {#each st.mine as m (m.id)}
        <div class="comp" class:on={m.active}>
          <div class="spread">
            <strong><span aria-hidden="true">{m.icon}</span> {m.name}</strong>
            <span class="small muted">Lv {m.level} {ROLE_NAMES[m.role]}</span>
          </div>
          <p class="small">
            {share(m.hp_share, m.factor)}% HP · {share(m.atk_share, m.factor)}% attack · {share(m.def_share, m.factor)}% armor{m.heal_pct > 0 ? ` · heals ${share(m.heal_pct, m.factor)}%` : ''}{m.taunt ? ' · guardian' : ''}
            <span class="muted">· {m.wins} wins</span>
          </p>
          {#if m.factor < 1}<p class="small bad">Behind you by {c.level - m.level} level{c.level - m.level === 1 ? '' : 's'}: at {Math.round(m.factor * 100)}% strength.</p>{/if}
          <div class="row">
            {#if m.active}
              <button disabled={game.busy || inFight} onclick={() => setActive(m, false)}>Send back</button>
            {:else}
              <button class="primary" disabled={game.busy || inFight || activeCount >= st.active_max} onclick={() => setActive(m, true)}>Call to your side</button>
            {/if}
            {#if atTavern && m.level < c.level}
              <button disabled={game.busy || c.gold < m.train_cost} onclick={() => trainCompanion(m)}>Train to Lv {c.level} ({m.train_cost.toLocaleString()}g)</button>
            {/if}
            <button class="link small" disabled={game.busy || inFight} onclick={() => doDismiss(m)}>Dismiss</button>
          </div>
        </div>
      {/each}
    </div>
  {/if}
{/if}

<style>
  .roster { display: grid; gap: 0.5rem; }
  .comp { border: 1px solid var(--line); border-radius: 10px; padding: 0.55rem 0.7rem; display: grid; gap: 0.3rem; }
  .comp.on { border-color: rgba(122, 176, 98, 0.6); background: rgba(122, 176, 98, 0.06); }
  .comp p { margin: 0; }
</style>
