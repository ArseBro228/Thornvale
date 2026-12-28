<script lang="ts">
  // v0.37.2: the harbour of a port: the hero's ships that lie here (sailors, rations, the hold, setting sail), ships of friends to board, and ships elsewhere to send for.
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import Fold from './Fold.svelte';
  import QtyInput from './QtyInput.svelte';
  import GalleonActs from './GalleonActs.svelte';
  import ShipHead from './ShipHead.svelte';
  import ShipHold from './ShipHold.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { softUp } from '../lib/softcap';
  import { heldBy } from '../lib/held';
  import Why from './Why.svelte';
  import { boardShip, buyRations, callRescue, chart, fetchShip, goAshore, hireSailors, loadCatalog, loadShips, loadWaters, ships, type Ship } from '../lib/ships.svelte';

  onMount(() => { void loadShips(); void loadCatalog(); void loadWaters(); });
  const c = $derived(game.me!.character), gold = $derived(c.gold);
  const st = $derived(ships.state), cat = $derived(ships.catalog);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  let asked = '';
  $effect(() => {
    const due = st?.ships.find((s) => s.state === 'coming' && s.ready_at && new Date(s.ready_at).getTime() <= now)?.ready_at;
    if (due && due !== asked) { asked = due; setTimeout(() => void loadShips(), 1200); }
  });
  const here = $derived((st?.ships ?? []).filter((s) => s.state === 'docked' && s.city === c.location));
  const friends = $derived([...(st?.on ? [st.on] : []), ...(st?.here ?? [])].filter((s) => s.state === 'docked'));
  /** The galleon of the guild, when it lies somewhere else and somebody else has the helm. */
  const galleon = $derived(st?.galleon && !friends.some((s) => s.id === st.galleon!.id) ? st.galleon : null);
  const away = $derived((st?.ships ?? []).filter((s) => !here.includes(s)));

  /** Rations the full crew eats in an hour under way. */
  const eats = (s: Ship) => s.sailors * (cat?.tune.ship_food ?? 0.5) * (1 - softUp(s.spec.fx.food ?? 0, 0.6));
  const lasts = (s: Ship) => (eats(s) > 0 ? s.rations / eats(s) : 0);
  let want = $state<Record<number, number>>({});
  const amount = (s: Ship) => want[s.id] ?? Math.min(s.room, Math.max(1, Math.ceil(Math.max(6, s.spec.sailors) * 4)));
  const ration = $derived(cat?.tune.ship_ration ?? 2);
  /** Opens the map: the chart takes over from there. */
  function plan(s: Ship) {
    Object.assign(chart, { ship: s.id, pick: null, dock: null });
    chart.show++;
  }
  async function send(s: Ship) {
    if (s.fetch && (await confirm(__t('Send a pilot for {0}? It costs {1} gold and takes {2}. What is in the hold stays there.', [s.name, s.fetch.gold.toLocaleString(), fmtDur(s.fetch.secs)])))) void fetchShip(s.id);
  }
</script>

<div class="harbour stack">
{#if !st || !cat}
  <div class="panel"><p class="muted small">Ivo ties a knot and looks up…</p></div>
{:else}
  {#each here as s (s.id)}
    {@const free = s.spec.sailors - s.sailors}
    {@const cost = free * (s.sailor_price ?? 40)}
    <div class="panel stack">
      <ShipHead ship={s} {now} />
      <div class="need">
        <div class="line">
          <span><strong>Sailors</strong> <span class:good={!free} class:bad={!s.sailors}>{s.sailors}/{s.spec.sailors}</span><Info>With half a crew the ship is a quarter slower. Sailors stay with the ship until it is towed or broken up, and they eat one ration every two hours under way.</Info></span>
          {#if free}<button class="small" disabled={game.busy || gold < (s.sailor_price ?? 40)} onclick={() => void hireSailors(s.id, Math.min(free, Math.floor(gold / (s.sailor_price ?? 40))))}>Hire {Math.min(free, Math.max(1, Math.floor(gold / (s.sailor_price ?? 40))))} · {Math.min(cost, Math.max(1, Math.floor(gold / (s.sailor_price ?? 40))) * (s.sailor_price ?? 40)).toLocaleString()}g</button>{/if}
        </div>
        <div class="line">
          <span><strong>Rations</strong> <span class:bad={s.sailors > 0 && lasts(s) < 1}>{s.rations.toLocaleString()}</span> <span class="small muted">{#if s.sailors && s.rations}enough for {fmtDur(Math.floor(lasts(s) * 60) * 60)} under way{:else if s.sailors}nothing to eat on the way{/if}</span><Info>Rations take room in the hold. When they run out the crew goes hungry and the ship gets half as slow again.</Info></span>
          <span class="buy"><QtyInput value={amount(s)} max={Math.max(1, s.room)} label="Rations" onchange={(n) => (want[s.id] = n)} />
            <button class="small" disabled={game.busy || s.room < 1 || gold < amount(s) * ration} onclick={() => void buyRations(s.id, amount(s))}>Buy · {(amount(s) * ration).toLocaleString()}g</button></span>
        </div>
      </div>
      <div class="row">
        <Why text={heldBy()}>{#snippet children(by)}<button class:primary={s.id === here[0].id && !c.action} disabled={game.busy || !!c.action} aria-describedby={by} onclick={() => plan(s)}>⛵ Open the chart and set sail</button>{/snippet}</Why>
        {#if s.aboard.length}<span class="small muted">Aboard: {s.aboard.map((a) => a.name).join(', ')}</span>{/if}
      </div>
      <GalleonActs ship={s} />
      {#if !s.sailors}<p class="small warn">A ship without sailors goes at half its speed.</p>{/if}
      <Fold id="harbour-hold" plain title="The hold" note={`${(s.spec.hold - s.room).toLocaleString()}/${s.spec.hold.toLocaleString()}`}><ShipHold ship={s} /></Fold>
    </div>
  {:else}
    <div class="panel"><p class="small">{away.length ? 'None of your ships lies in this harbour.' : 'You have no ship yet. The shipyard next door builds one from any materials you like, once you have the licence.'}</p></div>
  {/each}

  {#if friends.length}
    <h3>Ships that would take you along</h3>
    {#each friends as s (s.id)}
      {@const on = st.aboard === s.id}
      <div class="panel stack">
        <ShipHead ship={s} {now} width={96} />
        <div class="row">
          {#if on}<span class="small good">You are aboard and wait for {s.owner} to set sail.</span><button disabled={game.busy} onclick={() => void goAshore()}>Go ashore again</button>
          {:else}<Why text={s.aboard.length >= s.spec.heroes ? __t('Every place aboard is taken.') : heldBy()}>{#snippet children(by)}<button class:primary={!here.length && s.id === friends[0].id && !c.action} disabled={game.busy || !!c.action || s.aboard.length >= s.spec.heroes} aria-describedby={by} onclick={() => void boardShip(s.id)}>Go aboard</button>{/snippet}</Why>{/if}
          <span class="small muted">{s.aboard.length}/{s.spec.heroes} heroes{#if s.aboard.length}: {s.aboard.map((a) => a.name).join(', ')}{/if}</span>
        </div>
        <GalleonActs ship={s} />
        <Fold id="harbour-help" plain title="Bring materials for the voyage"><ShipHold ship={s} /></Fold>
      </div>
    {/each}
  {/if}

  {#if st.stranded?.far}
    <div class="panel stack">
      <h3>Passage home</h3>
      <p class="small">No road leads away from here. A pilot takes heroes without a ship to {game.zones.find((z) => z.id === st.stranded!.city)?.name ?? ''}, the nearest port at home: {fmtDur(st.stranded.secs ?? 5400)}, {st.stranded.gold.toLocaleString()} gold. If you have less, he takes what there is.</p>
      <div class="row"><button disabled={game.busy || !!c.action} onclick={() => void callRescue()}>⛵ Take the passage home</button></div>
    </div>
  {/if}

  {#if galleon}
    <div class="panel stack"><h3>{__t('The galleon of your guild')}</h3><ShipHead ship={galleon} {now} width={96} /><GalleonActs ship={galleon} /></div>
  {/if}

  {#if away.length}
    <div class="panel stack">
      <h3>Your ships elsewhere</h3>
      {#each away as s (s.id)}
        <ShipHead ship={s} {now} width={76}>
          {#if s.fetch}<div class="row"><button class="small" disabled={game.busy || gold < s.fetch.gold || (s.held ?? s.aboard.length > 0)} onclick={() => void send(s)}>Send a pilot for it</button><span class="small muted">{s.fetch.gold.toLocaleString()} gold, {fmtDur(s.fetch.secs)}</span></div>{#if s.held}<p class="small muted">Somebody is still aboard and was in the game today. A pilot comes once they have been away for a day.</p>{/if}{/if}
        </ShipHead>
      {/each}
    </div>
  {/if}
{/if}
</div>

<style>
  .harbour { min-width: 0; }
  .harbour p, .harbour h3 { margin: 0; }
  .need { display: grid; gap: 0.35rem; }
  .line { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 0.3rem 0.8rem; }
  .buy { display: inline-flex; align-items: center; gap: 0.5rem; }
</style>
