<script lang="ts">
  // v0.33.5: the road to a crown. Shown on the Guild tab to guilds with the Royal charter, a coronation under way or
  // a kingdom of their own; every guild sees the player kingdoms and coronations of the world.
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { countdown } from '../lib/siege.svelte';
  import { abandonCrown, kingdom, loadKingdom, proclaim } from '../lib/kingdom.svelte';

  onMount(() => void loadKingdom());
  const d = $derived(kingdom.data);
  const r = $derived(d?.reqs ?? null);
  const leader = $derived(d?.rank === 'leader');
  const mine = $derived(d?.mine?.status === 'coronation' ? d.mine : null);
  const show = $derived(!!d && (!!r?.charter || !!mine || !!r?.royal || (d.kingdoms.length + d.coronations.length) > 0));

  let name = $state('');
  let capital = $state<number | null>(null);
  let edict = $state('');
  $effect(() => {
    if (capital === null && r?.capital) capital = r.capital;
  });
  const city = $derived(d?.cities.find((x) => x.id === capital) ?? null);
  const realmOk = $derived((city?.realm ?? 0) >= (r?.lands_min ?? 8));
  const regaliaOk = $derived(!!r && r.regalia.every((m) => m.have >= m.qty));
  const ready = $derived(!!r && r.independent && r.charter && !r.royal && !r.busy && r.crowns < r.crowns_max && !!city && realmOk
    && r.treasury >= r.gold && regaliaOk && name.trim().length >= 3 && !!edict);

  async function go() {
    if (!r || !capital) return;
    if (!await confirm(`Proclaim the Kingdom of ${name.trim()} with ${city?.name} as its capital, for ${r.gold} gold and the Crown regalia? For ${d?.days ?? 7} days any guild may declare war on you.`)) return;
    await proclaim(name.trim(), capital, edict);
  }
  async function giveUp() {
    if (!mine) return;
    if (!await confirm(`Give up the coronation of ${mine.name}? Half the gold (${Math.floor(mine.gold * (d?.refund ?? 0.5))}) comes back.`)) return;
    await abandonCrown();
  }
</script>

{#if show && d}
  <div class="panel stack">
    <h3>♛ Kingdoms</h3>
    {#if d.kingdoms.length}
      <div class="small">
        {#each d.kingdoms as k (k.id)}
          <div><strong>{k.name}</strong> <span class="muted">· capital {k.capital}{#if k.tag} · [{k.tag}] {k.guild_name}{/if} · {k.advantage} {k.drawback}</span></div>
        {/each}
      </div>
    {/if}
    {#if d.coronations.length}
      <div class="small">
        {#each d.coronations as k (k.id)}
          <div>Coronation of <strong>{k.name}</strong> <span class="muted">· [{k.tag}] {k.guild_name} · crowned in {countdown(k.ends_at)}</span></div>
        {/each}
      </div>
    {/if}

    {#if mine}
      <div class="small stack">
        <div class="good">Your guild is being crowned: <strong>{mine.name}</strong>, capital {mine.capital_name}. Crowning in {countdown(mine.ends_at)}.</div>
        <div class="muted">The realm holds {mine.realm} of the {r?.lands_min ?? 8} lands joined by roads it needs. If it falls below that, or the capital's land is lost, the coronation fails and half the gold is lost. Until the crowning any guild may declare war on you, with no new-land shield.</div>
        {#if leader}<div><button class="tiny danger" disabled={game.busy} onclick={giveUp}>Give up the coronation</button></div>{/if}
      </div>
    {:else if r?.royal}
      <p class="small good">Your guild rules a kingdom.</p>
    {:else if r?.charter}
      <p class="small muted">
        Your guild holds a Royal charter. To found a kingdom it must be independent and hold {r.lands_min} lands joined by roads,
        one of them with a city of the guild's. The chosen city becomes the capital; your other cities stay as towns of the kingdom.
        Proclaiming costs {r.gold} gold and the Crown regalia. Then the realm must hold for {d.days} days, open to war, before the crowning.
      </p>
      <ul class="small reqs">
        <li class:ok={r.independent}>{r.independent ? '✓' : '✗'} An independent guild</li>
        <li class:ok={!!city && realmOk}>{!!city && realmOk ? '✓' : '✗'} {city?.realm ?? 0} / {r.lands_min} lands joined by roads to the capital</li>
        <li class:ok={r.treasury >= r.gold}>{r.treasury >= r.gold ? '✓' : '✗'} {r.gold} gold in the treasury ({r.treasury})</li>
        {#each r.regalia as m (m.id)}
          <li class:ok={m.have >= m.qty}>{m.have >= m.qty ? '✓' : '✗'} {m.qty} {m.name} for the Crown regalia ({m.have})</li>
        {/each}
        <li class:ok={r.crowns < r.crowns_max}>{r.crowns < r.crowns_max ? '✓' : '✗'} Player kingdoms: {r.crowns} of at most {r.crowns_max}</li>
      </ul>
      {#if leader}
        {#if !d.cities.length}
          <p class="small bad">Your guild has no city yet. Build one in a land it holds.</p>
        {:else}
          <label class="small">Name of the kingdom <input maxlength="30" bind:value={name} placeholder="Kingdom of…" /></label>
          <label class="small">Capital
            <select bind:value={capital}>
              {#each d.cities as x (x.id)}<option value={x.id}>{x.name} ({x.region_name}, realm of {x.realm} lands)</option>{/each}
            </select>
          </label>
          <div class="small">Royal edict</div>
          {#each d.edicts as e (e.id)}
            <label class="small edict"><input type="radio" name="edict" value={e.id} bind:group={edict} />
              <span><strong>{e.name}</strong> <span class="good">{e.advantage}</span> <span class="bad">{e.drawback}</span></span></label>
          {/each}
          <div><button class="small" disabled={game.busy || !ready} onclick={go}>Proclaim the kingdom</button></div>
        {/if}
      {:else}
        <p class="small muted">Only the guild leader can proclaim a kingdom.</p>
      {/if}
    {/if}
  </div>
{/if}

<style>
  .reqs { margin: 0; padding-left: 1rem; list-style: none; }
  .reqs li { color: var(--bad, #d0463b); }
  .reqs li.ok { color: var(--good, #6fae5f); }
  .edict { display: flex; gap: 0.4rem; align-items: flex-start; }
</style>
