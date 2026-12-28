<script lang="ts">
  // v0.33.6: the hero's player kingdom: treasury, tax and upkeep, crown lands, the Royal Council; the Monarch's powers.
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { num } from '../lib/num';
  import { countdown } from '../lib/siege.svelte';
  import { abdicate, giveCrown, grantGold, setTax, type Crown } from '../lib/kingdom.svelte';

  let { crown, leader, royal, vassal }: { crown: Crown; leader: boolean; royal: boolean; vassal: boolean } = $props();
  const monarch = $derived(leader && royal);
  const days = $derived(crown.upkeep > 0 ? Math.floor(crown.treasury / crown.upkeep) : 0);

  let gift = $state<number | null>(null);
  let grant = $state<number | null>(null);
  let grantTo = $state('');
  // svelte-ignore state_referenced_locally
  let tax = $state(crown.tax);
  $effect(() => { tax = crown.tax; });
  $effect(() => { if (!grantTo) grantTo = crown.guilds[0]?.id ?? ''; });
  const ok = (n: number | null) => !!n && Number.isInteger(n) && n > 0;

  async function give(fromGuild: boolean) {
    if (!ok(gift)) return;
    if (!await confirm(fromGuild ? `Give ${num(gift!)} gold from the guild treasury to the crown of ${crown.name}? It does not come back.` : `Give ${num(gift!)} gold from your purse to the crown of ${crown.name}? It does not come back.`, { yes: 'Give' })) return;
    if (await giveCrown(gift!, fromGuild)) gift = null;
  }
  async function doGrant() {
    const to = crown.guilds.find((g) => g.id === grantTo);
    if (!ok(grant) || !to || !await confirm(`Grant ${num(grant!)} gold from the crown treasury to ${to.name}? The crown treasury pays the upkeep of the kingdom.`, { yes: 'Grant' })) return;
    if (await grantGold(grantTo, grant!)) grant = null;
  }
  async function quit() {
    if (await confirm(`Give up the crown of ${crown.name}? The kingdom ends for good, its guilds become independent and its heroes choose a new side. The crown treasury returns to your guild, and your guild must wait 30 days before it can found another kingdom.`, { yes: 'Give it up', danger: true })) await abdicate();
  }
</script>

<div class="crown stack small">
  <h4>{crown.name}</h4>
  <div class="muted">Capital {crown.capital} · Monarch {crown.monarch ?? '?'} · heroes {crown.citizens}/{crown.citizens_max}</div>
  <div>
    Crown treasury: <strong>{num(crown.treasury)} gold</strong>. Upkeep {num(crown.upkeep)} gold a day, next in {countdown(crown.upkeep_at)}. {#if days > 0}Days of upkeep in the treasury: {days}.{" "}{/if}Crown tax {crown.tax}%.
  </div>
  {#if crown.unpaid > 0}
    <div class="bad">⚠ Unpaid days: {crown.unpaid}. From day {crown.unpaid_max} on, the outermost land leaves the crown every unpaid day.</div>
  {/if}
  {#if crown.size <= crown.fall_lands}
    <div class="bad">⚠ With {crown.fall_lands} crown lands or fewer the capital itself can be claimed in a war. If it is taken, the kingdom falls.</div>
  {/if}
  {#if new Date(crown.fronts_at).getTime() > serverNow()}
    <div class="muted">The old kingdoms open fronts on your borders in {countdown(crown.fronts_at)}.</div>
  {/if}

  <details>
    <summary>Crown lands: {crown.size}</summary>
    {#each crown.lands as l (l.id)}
      <div class:off={l.lapsed}>{l.name} <span class="muted">· {l.holder} {#if l.lapsed}· left the crown until the upkeep is paid{/if}</span></div>
    {/each}
  </details>
  <details open>
    <summary>Royal Council</summary>
    {#each crown.guilds as g (g.id)}
      <div>{g.royal ? '♛' : '⚑'} [{g.tag}] <strong>{g.name}</strong> <span class="muted">· {g.leader ?? '?'} · heroes {g.members} · lands {g.lands}</span></div>
    {/each}
  </details>

  <div class="row">
    <label>Give to the crown <input type="number" min="1" step="1" bind:value={gift} placeholder="gold" /></label>
    <button class="tiny" disabled={game.busy || !ok(gift)} onclick={() => give(false)}>From your purse</button>
    {#if leader && vassal}<button class="tiny" disabled={game.busy || !ok(gift)} onclick={() => give(true)}>From the guild treasury</button>{/if}
  </div>

  {#if monarch}
    <div class="row">
      <label>Crown tax <input type="range" min="0" max={crown.tax_max} step="1" bind:value={tax} /> {tax}%</label>
      <button class="tiny" disabled={game.busy || tax === crown.tax} onclick={() => setTax(tax)}>Set the tax</button>
    </div>
    <div class="row">
      <label>Grant <input type="number" min="1" step="1" bind:value={grant} placeholder="gold" /></label>
      <select bind:value={grantTo} aria-label="Guild">
        {#each crown.guilds as g (g.id)}<option value={g.id}>[{g.tag}] {g.name}</option>{/each}
      </select>
      <button class="tiny" disabled={game.busy || !ok(grant)} onclick={doGrant}>Grant from the crown treasury</button>
    </div>
    <div><button class="tiny danger" disabled={game.busy} onclick={quit}>Give up the crown</button></div>
  {/if}
  <p class="muted">The tax takes its share of the gold guilds of the kingdom collect from their settlements and cities.</p>
</div>

<style>
  .crown { gap: 0.4rem; border-top: 1px solid var(--line); padding-top: 0.5rem; }
  h4, p { margin: 0; }
  .row { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; }
  .row label { display: inline-flex; gap: 0.35rem; align-items: center; }
  input[type='number'] { width: 7rem; }
  .off { color: var(--muted); }
  summary { min-height: var(--h-2); align-content: center; }
  button.tiny { min-height: var(--h-2); }
  @media (pointer: coarse) { button.tiny, summary { min-height: var(--h-3); } }
</style>
