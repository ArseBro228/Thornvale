<script lang="ts">
  // v0.8.1: the tavern (Hearthmoor's Thorn & Tankard, or one a guild built in its city).
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { hire, loadTavern, tavern, type Merc } from '../lib/tavern.svelte';
  import CompanionRoster from './CompanionRoster.svelte';
  import { ROLE_NAMES, share } from '../lib/tavern.svelte';

  let { title = 'The Thorn & Tankard' }: { title?: string } = $props();
  onMount(() => void loadTavern());

  const c = $derived(game.me!.character);
  const st = $derived(tavern.state);
  const full = $derived(!!st && st.mine.length >= st.roster_max);

  function doHire(m: Merc) {
    if (confirm(`Hire a ${m.name} for ${m.cost.toLocaleString()} gold? They join at your level (${c.level}).`)) void hire(m.id);
  }
</script>

<div class="panel stack">
  <div class="spread"><h3>{title}</h3><span class="muted small">Marda Fenn, innkeeper</span></div>
  <p class="muted small tuck">
    <em>"Looking for steel? Half the people in here are for hire, and the other half owe me money."</em>
    Companions fight beside you as their own units: their own health, a strike every turn after yours, and the monster sometimes
    goes for them instead of you. One that falls sits out the rest of the fight and is back for the next one. A companion is as
    strong as a share of your own stats and joins at your level; as you grow they fall behind, so bring them back here to train.
  </p>
  {#if !st}
    <p class="muted">Loading…</p>
  {:else}
    <p class="small">
      You have <strong>{st.mine.length}/{st.roster_max}</strong> companions, and <strong>{st.active_max}</strong> can fight beside
      you{c.level < 25 ? ' (2 from level 25)' : ''}. Gold: <strong class="gold">{c.gold.toLocaleString()}</strong>.
    </p>
    <CompanionRoster atTavern />
    <h4>For hire</h4>
    <div class="mercs">
      {#each st.mercs as m (m.id)}
        {@const locked = c.level < m.min_level}
        <div class="merc" class:locked>
          <div class="spread">
            <strong><span aria-hidden="true">{m.icon}</span> {m.name}</strong>
            <span class="muted small">{ROLE_NAMES[m.role]}{m.dmg_type !== 'physical' ? ` · ${m.dmg_type}` : ''}</span>
          </div>
          <p class="small muted"><em>{m.blurb}</em></p>
          <p class="small">
            {share(m.hp_share)}% of your HP · {share(m.atk_share)}% of your attack · {share(m.def_share)}% of your armor{m.heal_pct > 0 ? ` · heals you ${share(m.heal_pct)}% HP a turn` : ''}{m.taunt ? " · draws the monster's blows" : ''}
          </p>
          <div class="spread">
            <span class="small {locked ? 'bad' : 'muted'}">{locked ? `Needs level ${m.min_level}` : `Level ${m.min_level}+`}</span>
            <button disabled={game.busy || locked || full || c.gold < m.cost} onclick={() => doHire(m)}>Hire {m.cost.toLocaleString()}g</button>
          </div>
        </div>
      {/each}
    </div>
    {#if full}<p class="small muted">Your roster is full. Dismiss someone to hire another.</p>{/if}
  {/if}
</div>

<style>
  .mercs { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(260px, 100%), 1fr)); gap: 0.5rem; }
  .merc { border: 1px solid var(--line); border-radius: 10px; padding: 0.6rem 0.7rem; display: grid; gap: 0.3rem; }
  .merc p { margin: 0; }
  .merc.locked { opacity: 0.6; }
  h4 { margin: 0.3rem 0 0; }
</style>
