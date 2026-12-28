<script lang="ts">
  // v0.33.5: the road to a crown. Shown on the Guild tab to guilds with the Royal charter, a coronation under way or
  // a kingdom of their own; every guild sees the player kingdoms and coronations of the world, and one without land or charter reads what they need.
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { num } from '../lib/num';
  import { countdown } from '../lib/siege.svelte';
  import { abandonCrown, answerPledge, kingdom, loadKingdom, pledge, proclaim, unpledge } from '../lib/kingdom.svelte';
  import CrownPanel from './CrownPanel.svelte';

  onMount(() => void loadKingdom());
  const d = $derived(kingdom.data);
  const r = $derived(d?.reqs ?? null);
  const leader = $derived(d?.rank === 'leader');
  const mine = $derived(d?.mine?.status === 'coronation' ? d.mine : null);

  let name = $state('');
  let capital = $state<number | null>(null);
  let edict = $state('');
  $effect(() => {
    if (capital === null && r?.capital) capital = r.capital;
  });
  const city = $derived(d?.cities.find((x) => x.id === capital) ?? null);
  const realmOk = $derived((city?.realm ?? 0) >= (r?.lands_min ?? 8));
  const regaliaOk = $derived(!!r && r.regalia.every((m) => m.have >= m.qty));
  const ready = $derived(!!r && r.independent && r.charter && !r.royal && !r.busy && !r.wait_until && r.crowns < r.crowns_max && !!city && realmOk
    && r.treasury >= r.gold && regaliaOk && name.trim().length >= 3 && !!edict);

  async function go() {
    if (!r || !capital) return;
    if (!await confirm(`Proclaim the Kingdom of ${name.trim()} with ${city?.name} as its capital, for ${num(r.gold)} gold and the Crown regalia? For ${d?.days ?? 7} days any guild may declare war on you.`, { yes: 'Proclaim' })) return;
    await proclaim(name.trim(), capital, edict);
  }
  async function swear(x: { id: string; name: string; tag: string; kingdom: string | null }) {
    const msg = x.kingdom
      ? `Ask to become a vassal of ${x.kingdom}? If its Monarch accepts, your guild is no longer independent and every hero in it becomes a citizen of ${x.kingdom}, for free.`
      : `Pledge your guild to ${x.name} [${x.tag}]? Your lands count toward their realm, and at the crowning your guild becomes their vassal and every hero in it a citizen of the new kingdom.`;
    if (await confirm(msg)) await pledge(x.id);
  }
  async function giveUp() {
    if (!mine) return;
    if (!await confirm(`Give up the coronation of ${mine.name}? Half the gold (${num(Math.floor(mine.gold * (d?.refund ?? 0.5)))}) comes back.`, { yes: 'Give it up', danger: true })) return;
    await abandonCrown();
  }
</script>

{#if d}
  <div class="panel stack">
    <h3>Kingdoms</h3>
    {#if !r?.charter && !mine && !d.crown}
      {#if guild.mine?.lands?.length}
        <p>Eight lands joined by roads and a Royal charter (a Guild Hall upgrade) can become a kingdom of your own.</p>
      {:else}
        <p>Your guild holds no land yet. Take one in a siege: eight lands joined by roads can become a kingdom of your own.</p>
      {/if}
      <div><button onclick={() => { game.mapOpen = true; game.wantTab = 'adventure'; }}>To the world map</button></div>
    {/if}
    {#if d.kingdoms.length}
      <div class="small">
        {#each d.kingdoms as k (k.id)}
          <div><strong>{k.name}</strong> <span class="muted">· capital {k.capital} {#if k.tag}· [{k.tag}] {k.guild_name}{" "}{/if}· {k.advantage} {k.drawback} {#if k.citizens_max !== undefined}· lands {k.size} · heroes {k.citizens}/{k.citizens_max}{/if}</span></div>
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
      <!-- The crown panel below says the rest. -->
    {:else if r?.wait_until}
      <p class="small muted">Your guild's kingdom ended. It can found another in {countdown(r.wait_until)}.</p>
    {:else if r?.charter}
      <p class="small muted">
        Your guild holds a Royal charter. To found a kingdom it must be independent and hold {r.lands_min} lands joined by roads,
        one of them with a city of the guild's. The chosen city becomes the capital; your other cities stay as towns of the kingdom.
        Proclaiming costs {num(r.gold)} gold and the Crown regalia. Then the realm must hold for {d.days} days, open to war, before the crowning.
      </p>
      <ul class="small reqs">
        <li class:ok={r.independent}>{r.independent ? '✓' : '✗'} An independent guild</li>
        <li class:ok={!!city && realmOk}>{!!city && realmOk ? '✓' : '✗'} {city?.realm ?? 0} / {r.lands_min} lands joined by roads to the capital</li>
        <li class:ok={r.treasury >= r.gold}>{r.treasury >= r.gold ? '✓' : '✗'} {num(r.gold)} gold in the treasury ({num(r.treasury)})</li>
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

    {#if d.pledges?.length}
      <h4>Guilds pledged to your crown</h4>
      {#each d.pledges as x (x.id)}
        <div class="small row">
          <span class="grow">[{x.tag}] <strong>{x.name}</strong> <span class="muted">· heroes {x.members} · lands {x.lands}</span></span>
          {#if leader}
            {#if r?.royal}<button class="tiny" disabled={game.busy} onclick={() => answerPledge(x.id, true)}>Accept as vassal</button>{/if}
            <button class="tiny danger" disabled={game.busy} onclick={() => answerPledge(x.id, false)}>Turn down</button>
          {/if}
        </div>
      {/each}
      {#if !r?.royal}<p class="small muted">Their lands count toward your realm while you are allies. At the crowning they become your vassals.</p>{/if}
    {/if}
    {#if d.pledge}
      <div class="small row">
        <span class="grow">Your guild is pledged to <strong>{d.pledge.kingdom ?? `${d.pledge.name} [${d.pledge.tag}]`}</strong>. <span class="muted">{d.pledge.kingdom ? 'The Monarch has yet to answer.' : 'At its crowning you become its vassal.'}</span></span>
        {#if leader}<button class="tiny danger" disabled={game.busy} onclick={unpledge}>Take the pledge back</button>{/if}
      </div>
    {:else if d.pledge_to?.length && !mine}
      <h4>Pledge to a crown</h4>
      <p class="small muted">An independent guild can become the vassal of a player kingdom. It keeps its lands, its treasury and its leader; its lands join the realm and its heroes become citizens for free. A vassal can leave again by declaring independence.</p>
      {#each d.pledge_to as x (x.id)}
        <div class="small row">
          <span class="grow">[{x.tag}] <strong>{x.name}</strong> <span class="muted">{x.kingdom ? `· rules ${x.kingdom}` : '· holds a Royal charter'}</span></span>
          <button class="tiny" disabled={game.busy} onclick={() => swear(x)}>Pledge</button>
        </div>
      {/each}
    {/if}

    {#if d.crown}<CrownPanel crown={d.crown} {leader} royal={!!r?.royal} vassal={!!d.guild && d.crown.guilds.some((g) => g.id === d.guild)} />{/if}
  </div>
{/if}

<style>
  .reqs { margin: 0; padding-left: 1rem; list-style: none; }
  .reqs li { color: var(--bad-text); }
  .reqs li.ok { color: var(--good, #6fae5f); }
  .row { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; }
  .grow { flex: 1 1 12rem; min-width: 0; overflow-wrap: anywhere; }
  h4 { margin: 0.4rem 0 0; }
  p { margin: 0; }
  button.tiny, button.small { min-height: var(--h-2); }
  @media (pointer: coarse) { button.tiny, button.small, .edict { min-height: var(--h-3); } }
  .edict { display: flex; gap: 0.4rem; align-items: flex-start; }
</style>
