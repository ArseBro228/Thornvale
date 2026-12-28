<script lang="ts">
  // v0.37.2: beside the sea chart: the ship, the weather, the voyage that is planned or under way, and what can be done at anchor (go ashore, into a harbour, search a wreck).
  // In a harbour it plans the voyage of a ship that lies there.
  import RunBar from './RunBar.svelte';
  import Fold from './Fold.svelte';
  import { screen } from '../lib/screen.svelte';
  import Info from './Info.svelte';
  import GalleonActs from './GalleonActs.svelte';
  import ShipHead from './ShipHead.svelte';
  import ShipHold from './ShipHold.svelte';
  import ShipStats from './ShipStats.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { voyage } from '../lib/ships';
  import {
    atSea, callRescue, chart, chartShip, dockShip, goAshore, haltShip, loadShips, myShip, portsAt, SEA_KIND, SIGHT, sailing, sailShip, salvageWreck, setMood, ships, towShip, waterName, waterOf, wayTo, willAttack, windTo, type Leviathan, type Seen, type Ship,
  } from '../lib/ships.svelte';
  import { attackSea, chance, robShip, seaWin } from '../lib/seabattle.svelte';
  import { loadSails, ROB_NO, robWarning, sails, watchSails, type Sail } from '../lib/sails.svelte';
  import { levelTier, tierName } from '../lib/types';

  const c = $derived(game.me!.character);
  const st = $derived(ships.state);
  const ship = $derived(chartShip()), aboard = $derived(!!myShip() && ship?.id === myShip()?.id);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  // The wind turned: look again.
  let turned = '';
  $effect(() => { if (st && new Date(st.wind_until).getTime() <= now && turned !== st.wind_until) { turned = st.wind_until; setTimeout(() => void loadShips(), 800); } });

  const place = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.name ?? '';
  const land = (id: string) => game.regions.find((r) => r.id === id);
  const secsTo = (iso: string | null | undefined) => (iso ? Math.max(0, Math.ceil((new Date(iso).getTime() - now) / 1000)) : 0);
  const mins = (s: number) => fmtDur(Math.max(60, Math.round(s / 60) * 60));

  const under = $derived(ship?.state === 'sailing');
  const water = $derived(ship?.water != null ? ships.waters?.get(ship.water) : waterOf(c.location) != null ? ships.waters?.get(waterOf(c.location)!) : undefined);
  const anchored = $derived(atSea() && !under && ship?.state === 'anchored');
  const sight = $derived(water && anchored ? st?.sights[water.id] : undefined);
  const ports = $derived(anchored ? portsAt(water) : []);
  const shores = $derived(anchored && water ? water.shore.map(land).filter((r) => !!r && r.open && !!r.entry && !(ship?.mine && ports.includes(r.entry))) : []);
  const fee = (region: string) => st?.writs?.[region] ?? 0;
  const portFee = (city: string | null) => fee(game.zones.find((z) => z.id === city)?.region ?? '');

  // ---- the way that lies ahead of a ship under way ----
  const ahead = $derived.by(() => {
    if (!ship || !under || !ships.waters) return null;
    const q = sailing(ship), w = ships.waters.get(ship.to_water ?? -1), left = secsTo(ship.arrives_at);
    if (!q || !w) return null;
    const v = voyage(ships.waters, w, ship.route, q);
    return { n: ship.route.length + 1, secs: left + v.secs, food: v.food, last: ship.dock_at ? place(ship.dock_at) : waterName(ship.route.at(-1) ?? ship.to_water) };
  });

  // ---- the plan ----
  const steer = $derived(!!ship?.mine && !under && ship.state !== 'battle' && (ship.state === 'docked' ? ship.city === c.location : aboard));
  const picked = $derived(chart.pick != null ? ships.waters?.get(chart.pick) : undefined);
  const pickPorts = $derived(portsAt(picked));
  const way = $derived(!ship || !steer ? null : chart.dock ? wayTo(ship, { city: chart.dock }) : chart.pick != null && chart.pick !== ship.water ? wayTo(ship, { water: chart.pick }) : null);
  const asked = $derived(!!chart.dock || (chart.pick != null && chart.pick !== ship?.water));
  const stormy = $derived((way?.route ?? []).filter((id) => st?.sights[id]?.k === 'storm').length);
  const foesAhead = $derived((way?.route ?? []).map((id) => ({ id, s: st?.sights[id] })).filter((x) => willAttack(x.id, x.s)).map((x) => x.s!));
  const foeKind = (v: Seen) => ships.catalog?.foes.find((f) => f.id === v.foe);
  const allPorts = $derived((ships.catalog?.ports ?? []).map((p) => ({ ...p, name: place(p.city), land: land(p.region)?.name ?? '' })).filter((p) => p.city !== ship?.city).sort((a, b) => a.name.localeCompare(b.name)));
  // A water picked on the map: its plan comes into view, on a phone it lies below the edge of the panel.
  let planBox = $state<HTMLDivElement>();
  $effect(() => { if ((chart.pick != null || chart.dock) && planBox) requestAnimationFrame(() => planBox?.scrollIntoView({ block: 'nearest', behavior: 'smooth' })); });
  function choosePort(city: string) { chart.dock = city || null; chart.pick = null; }
  async function go(dock: string | null) {
    if (!ship || !way?.route.length) return;
    if (ship.sailors > 0 && way.food > ship.rations && !(await confirm(__t('The crew will eat about {0} rations and you have {1}. When the food runs out the ship gets half as slow again. Set sail all the same?', [way.food, ship.rations])))) return;
    await sailShip(ship.id, way.route, dock);
  }
  async function attack(v: Seen) {
    if (v.k === 'maw' && !(await confirm(__t('No ship has ever killed the Leviathan alone: it takes several, and a good part of an hour. Its wounds stay, also when your ship has to leave. If you are beaten, the ship is towed to a port and a part of the cargo is gone. Attack it?')))) return;
    if (v.k !== 'maw' && (v.worth ?? 1) < 0.65 && !(await confirm(__t('{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone. Attack all the same?', [v.name ?? ''])))) return;
    await attackSea();
  }
  // ---- the ships of other players ----
  $effect(() => watchSails());
  const beside = $derived(anchored && water ? sails.all.filter((s) => s.at === water.id) : []);
  const abroad = $derived(sails.all.filter((s) => !beside.includes(s)));
  const hullName = (id: string) => ships.catalog?.hulls.find((h) => h.id === id)?.name ?? '';
  async function rob(s: Sail) {
    const w = robWarning(s);
    if (w && !(await confirm(w))) return;
    await robShip(s.id);
    void loadSails();
  }
  // v0.40.5: a hull that no longer sails is towed from where it lies.
  async function tow(s: Ship) {
    if (s.tow && (await confirm(__t('Fishermen tow {0} to {1}. As after a lost battle, about {2}% of the cargo and all rations are gone. Everybody aboard comes along.', [s.name, place(s.tow.city), Math.round(100 * s.tow.part)])))) void towShip(s.id);
  }
  // ---- the Leviathan (v0.38.8) ----
  const lev = $derived(st?.leviathan ?? null), levHere = $derived(!!lev && water?.id === lev.water);
  /** Told in rough water, where a ship can reach it, and everywhere while it is up. */
  const levShown = $derived(atSea() && !!lev && !levHere && (lev.up || (water?.kind ?? 1) >= 3) && (ship?.spec.water ?? 1) >= 4);
  const near = $derived(Object.entries(st?.sights ?? {}).filter(([id]) => Number(id) !== water?.id).map(([id, v]) => ({ id: Number(id), ...v })));
  const gunsText = (s: Ship) => (s.guns ? `${s.guns.n} × ${ships.catalog?.guns.find((g) => g.id === s.guns!.kind)?.name ?? ''} (${game.resources[s.guns.metal]?.name ?? ''})` : __t('none'));
</script>

{#snippet foe(v: Seen, water: number)}
  {@const k = foeKind(v)}
  {@const ch = v.k === 'maw' ? null : chance(v.worth)}
  <div class="small">
    <div><span class="ic" aria-hidden="true">{SIGHT[v.k].icon}</span> <strong>{v.name}</strong> <span class="muted">{k && k.name !== v.name ? `${k.name}, ` : ''}lv {v.lv}</span>{#if ch}{' · '}<span class={ch.tone}>{ch.text}</span>{/if}</div>
    <div class="muted">{k?.blurb}</div>
    <div>{#if willAttack(water, v)}<span class="bad">Attacks every ship that comes into this water.</span>{:else}Leaves you alone as long as you leave it alone.{/if}{' '}<span class="muted">For another {mins(secsTo(v.until))}.</span></div>
  </div>
{/snippet}

{#snippet body(l: Leviathan)}
  <div class="small lev">
    <div class="bar thin"><div style="width:{Math.max(1, (100 * l.hp) / l.hp_max)}%;background:var(--bad)"></div></div>
    <span class="nums">{Math.ceil(l.hp).toLocaleString()} / {l.hp_max.toLocaleString()}</span>
  </div>
  {#if l.ships.length}<div class="small">{__t('Ships that fight it: {0}.', [l.ships.map((s) => `${s.name} (${Math.round(s.hurt).toLocaleString()})`).join(', ')])}</div>{/if}
{/snippet}

<div class="sea stack">
{#if !st || !ships.waters || !ships.catalog}
  <p class="muted small">The lookout climbs the mast…</p>
{:else if !ship}
  <p class="small">You are at sea without a ship, in a boat that is mostly holes.</p>
  {#if st.stranded}<div class="row"><button class="primary" disabled={game.busy || !!c.action} onclick={() => void callRescue()}>🔥 Wave for a fishing boat</button></div>{/if}
{:else}
  <ShipHead {ship} {now} width={116}>
    <div class="small nums"><span class:bad={ship.sailors < ship.spec.sailors / 2}>{ship.sailors}/{ship.spec.sailors} sailors</span> · <span class:bad={ship.sailors > 0 && ship.rations < ship.sailors}>{ship.rations.toLocaleString()} rations</span>{#if ship.hungry}{' '}<span class="bad">· the crew is hungry</span>{/if}</div>
  </ShipHead>
  <GalleonActs {ship} />

  <div class="wind small">
    <svg viewBox="-12 -12 24 24" width="30" height="30" aria-hidden="true" style="transform:rotate({st.wind * 45}deg)"><circle r="11" /><path d="M-8 -2.500H2V-6.500L9 0L2 6.500V2.500H-8Z" /></svg>
    <span>{#if st.wind === st.wind_next}The wind blows to the {windTo(st.wind)} and keeps to it for hours.{:else}The wind blows to the {windTo(st.wind)} for another {mins(secsTo(st.wind_until))}, then to the {windTo(st.wind_next)}.{/if}{#if st.night && !ship.spec.fx.night}{' '}<span class="muted">It is night: ships go slower.</span>{/if}<Info label="Wind"><p>With the wind a ship needs a fifth less time, against it a quarter more. It turns every hour and a half, and mostly keeps near the direction of the day.</p></Info></span>
  </div>

  {#if ship.state === 'battle'}
    <div class="box stack"><p><strong>The ship is in a battle.</strong></p>{#if aboard}<div class="row"><button class="primary" onclick={() => (seaWin.hidden = false)}>⚔ Back to the battle</button></div>{/if}</div>
  {/if}

  {#if under && ahead}
    <div class="box stack">
      {#if ship.started_at && ship.arrives_at}<RunBar from={Date.parse(ship.started_at)} to={Date.parse(ship.arrives_at)} />{/if}
      {#if ahead.n > 1 || ship.dock_at}<p class="small">Then on to {ahead.last}: {plural(ahead.n, 'water', 'waters')} in about {mins(ahead.secs)}{#if ahead.food > ship.rations}, <span class="bad">and the food will not last</span>{/if}. The voyage goes on while you are away.</p>{/if}
      {#if ship.mine && (ship.route.length || ship.dock_at)}<div class="row"><button disabled={game.busy} onclick={() => void haltShip(ship.id)}>⚓ Drop anchor at the next water</button></div>{/if}
      {#if !ship.mine}<p class="small muted">{ship.owner} is the captain and chooses the way.</p>{/if}
    </div>
  {/if}

  {#if anchored && water}
    {#if sight?.foe}
      <div class="box stack">
        {@render foe(sight, water.id)}
        {#if sight.k === 'maw' && lev}{@render body(lev)}{/if}
        {#if ship.mine}<div class="row"><button class="primary" disabled={game.busy || !!c.action} onclick={() => void attack(sight)}>⚔ Attack</button>{#if !ship.guns}<span class="small warn">This ship has no guns.</span>{/if}</div>{:else}<p class="small muted">{ship.owner} is the captain and decides whether to attack.</p>{/if}
      </div>
    {:else if sight}
      <div class="box small sight"><span class="ic" aria-hidden="true">{SIGHT[sight.k].icon}</span><span><strong>{SIGHT[sight.k].name}.</strong> {SIGHT[sight.k].what} <span class="muted">For another {mins(secsTo(sight.until))}.</span></span>
        {#if sight.k === 'wreck'}<button class="primary" disabled={game.busy || !!c.action} onclick={() => void salvageWreck()}>Search the wreck</button>{/if}</div>
    {/if}
    {#each beside as s (s.id)}
      {@const ch = chance(s.worth)}
      <div class="box stack">
        <div class="small">
          <div><span class="ic" aria-hidden="true">⛵</span> <strong>{s.name}</strong> <span class="muted">{hullName(s.hull)}{' · '}captain {s.captain}, lv {s.level}{#if s.guild}{' '}[{s.guild}]{/if}</span>{#if ch && !s.no}{' · '}<span class={ch.tone}>{ch.text}</span>{/if}</div>
          <div class="muted">{#if s.state === 'battle'}The guns are firing.{:else if s.state === 'sailing'}Sails through this water.{:else}Lies at anchor.{/if}{' '}{#if !s.aboard}Nobody is aboard.{:else}{plural(s.aboard, 'hero', 'heroes')} aboard{#if !s.awake}, all of them asleep{/if}.{/if}</div>
          {#if s.wanted}<div class="bad">⚠ Wanted for robbery{#if s.bounty}: {s.bounty.toLocaleString()} gold for whoever beats the captain{/if}.</div>{:else if s.war}<div class="bad">Your guilds are at war.</div>{/if}
        </div>
        {#if ship.mine}<div class="row"><button class="danger" disabled={!!s.no || game.busy || !!c.action} onclick={() => void rob(s)}>⚔ Attack this ship</button>
          <span class="small muted">{#if s.no}{ROB_NO[s.no]}{:else if s.crime}Here this is a crime.{:else if s.gank}Far below you: nothing to win.{:else}Win, and a quarter of the cargo is yours.{/if}</span></div>{/if}
      </div>
    {/each}
    {#if ports.length || shores.length}
      <div class="lands">
        {#each ports as p (p)}
          {#if ship.mine}<button class="primary" disabled={game.busy || !!c.action} onclick={() => void dockShip(ship.id, p)}><strong>⚓ Into the harbour of {place(p)}</strong>{#if portFee(p)}<span class="small">border writ {portFee(p).toLocaleString()} gold</span>{/if}</button>{/if}
        {/each}
        {#each shores as r (r!.id)}
          <button disabled={game.busy || !!c.action} onclick={() => void goAshore(r!.id)}><strong>🚣 Go ashore: {r!.name}</strong><span class="small muted">Lv {r!.min_level}+{#if fee(r!.id)}{' · '}border writ {fee(r!.id).toLocaleString()} gold{/if}</span></button>
        {/each}
      </div>
    {/if}
  {/if}

  {#if levShown && lev}
    <div class="box stack">
      {#if lev.up}
        <div class="small"><span class="ic" aria-hidden="true">🌀</span> <strong>{__t('The Maw is open.')}</strong> {__t('The Leviathan stays for another {0}.', [mins(secsTo(lev.until))])}</div>
        {@render body(lev)}
        {#if steer}<div class="row"><button class="small" onclick={() => { chart.pick = lev.water; chart.dock = null; }}>{__t('Show me the way')}</button></div>{/if}
      {:else}<p class="small muted">🌀 {__t('The Leviathan comes up in the Maw in {0}, before the south-west coast of Worldsend, and stays for two hours.', [mins(secsTo(lev.next))])}</p>{/if}
    </div>
  {/if}

  {#if steer && ship.tow}
    <div class="box stack">
      <p class="small"><strong class="bad">The hull would not survive another water.</strong> Without a shipyard nobody can repair it out here, but fishermen can tow the ship to {place(ship.tow.city)}.</p>
      <div class="row"><button class="primary" disabled={game.busy || !!c.action} onclick={() => void tow(ship)}>⚓ Call for a tow</button></div>
    </div>
  {:else if steer}
    <div class="box stack" bind:this={planBox}>
      <div class="spread"><strong>Where to?</strong>
        <select value={chart.dock ?? ''} onchange={(e) => choosePort(e.currentTarget.value)} aria-label="A port"><option value="">To a port…</option>{#each allPorts as p (p.city)}<option value={p.city}>{p.name} ({p.land})</option>{/each}</select></div>
      {#if !asked}
        <p class="small muted">{#if screen.phone}Tap any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.{:else}Click any water on the map, or choose a port. The quickest way goes from water to water and around the storms you can see.{/if}</p>
      {:else}
        {#if picked}
          {@const s = st.sights[picked.id]}
          <div class="small"><strong>{waterName(picked.id)}</strong> <span class="muted">{SEA_KIND[picked.kind]} · fish of the {tierName(levelTier(picked.level))} tier</span>
            {#if s?.foe}{@render foe(s, picked.id)}{:else if s}<div>{SIGHT[s.k].icon} {SIGHT[s.k].name}. {SIGHT[s.k].what}</div>{/if}
            {#if picked.shore.length}<div>Lands you can reach from it: {picked.shore.map((id) => land(id)?.name ?? '').filter(Boolean).join(', ')}.</div>{/if}</div>
        {/if}
        {#if way?.route.length}
          <p class="small"><strong>{plural(way.route.length, 'water', 'waters')}, about {mins(way.secs)}</strong>{#if ship.sailors}, <span class:bad={way.food > ship.rations}>{plural(way.food, 'ration', 'rations')}</span>{/if}{#if way.route.length > 1}{' '}<span class="muted">(with the wind of this moment)</span>{/if}.{#if stormy}{' '}<span class="warn">⛈ {plural(stormy, 'storm', 'storms')} on the way.</span>{/if}{#if foesAhead.length}{' '}<span class="bad">⚔ {foesAhead.map((v) => `${v.name} (${v.lv})`).join(', ')} will attack you on the way.</span>{/if}</p>
          <div class="row">
            {#if chart.dock}<button class="primary" disabled={game.busy || !!c.action} onclick={() => void go(chart.dock)}><span>⛵ Set sail for {place(chart.dock)}</span>{#if portFee(chart.dock)}<span class="small">border writ {portFee(chart.dock).toLocaleString()} gold</span>{/if}</button>
            {:else}
              <button class="primary" disabled={game.busy || !!c.action} onclick={() => void go(null)}>⛵ Set sail</button>
              {#each pickPorts as p (p)}{#if p !== ship.city}<button disabled={game.busy || !!c.action} onclick={() => void go(p)}><span>…and into {place(p)}</span>{#if portFee(p)}<span class="small muted">border writ {portFee(p).toLocaleString()} gold</span>{/if}</button>{/if}{/each}
            {/if}
            <button class="link small" onclick={() => { chart.pick = null; chart.dock = null; }}>Clear</button>
          </div>
        {:else if way}<p class="small">You are already before {place(chart.dock)}.</p>
        {:else}<p class="small warn">{picked && picked.kind > ship.spec.water ? __t('This water is too rough for {0}. A bigger hull, better planks or a deep build would do.', [ship.name]) : __t('No way leads there that {0} can take.', [ship.name])}</p>{/if}
      {/if}
      {#if ship.state === 'docked'}<p class="small muted">Setting sail takes everybody along who waits aboard{#if ship.aboard.length}: {ship.aboard.map((a) => a.name).join(', ')}{/if}.</p>{/if}
    </div>
  {:else if anchored && !ship.mine}
    <p class="small muted">{ship.owner} is the captain and chooses the way. {#if shores.length}You can fish, or go ashore.{:else}You can fish while you wait.{/if}</p>
    {#if st.stranded}<div class="row"><button disabled={game.busy || !!c.action} onclick={() => void callRescue()}>🔥 Wave for a fishing boat</button><span class="small muted">It takes you to {place(st.stranded.city)}.</span></div>{/if}
  {/if}

  {#if near.length || abroad.length}
    <Fold id="sea-sights" plain title="What the lookout sees" note={`${near.length + abroad.length}`} start>
      <ul class="see small">{#each abroad as s (s.id)}<li><button class="link small" onclick={() => { chart.pick = s.at; chart.dock = null; }}>⛵ {s.name}</button> <span class="muted">{hullName(s.hull)}{' · '}{s.captain}, lv {s.level}{#if s.guild}{' '}[{s.guild}]{/if}{' · '}{waterName(s.at)}</span></li>{/each}{#each near as s (s.id)}<li><button class="link small" onclick={() => { chart.pick = s.id; chart.dock = null; }}>{SIGHT[s.k].icon} {#if s.foe}{s.name}{:else}{SIGHT[s.k].name}{/if}</button> <span class="muted">{#if s.foe}{foeKind(s)?.name}, lv {s.lv}{' · '}{/if}{waterName(s.id)}, for {mins(secsTo(s.until))}</span></li>{/each}</ul>
    </Fold>
  {/if}
  {#if atSea()}
    {#if ship.aboard.length > 1}<p class="small">Aboard: {ship.aboard.map((a) => `${a.name} (${a.level})`).join(', ')}.</p>{/if}
    <Fold id="sea-hold" plain title="The hold" note={`${(ship.spec.hold - ship.room).toLocaleString()}/${ship.spec.hold.toLocaleString()}`}><ShipHold {ship} /></Fold>
  {/if}
  {#if ship.mine && atSea()}
    <label class="small mood">When somebody attacks and nobody aboard is awake, the mates <select value={ship.mood} disabled={game.busy} onchange={(e) => void setMood(ship.id, e.currentTarget.value as Ship['mood'])}><option value="run">try to get away</option><option value="fight">fight</option></select></label>
  {/if}
  <Fold id="sea-ship" plain title="What this ship can do" note={`${__t('Sailing')} ${st.sail.level}`}><ShipStats spec={ship.spec} guns={gunsText(ship)} /></Fold>
{/if}
</div>

<style>
  .sea { min-width: 0; }
  .sea p { margin: 0; }
  .box { padding: 0.6rem 0.7rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); --gap: 0.45rem; }
  .wind { display: flex; align-items: center; gap: 0.6rem; }
  .wind svg { flex: none; }
  .wind circle { fill: #24525b; stroke: #9fc3c0; stroke-width: 1; }
  .wind path { fill: #eef6f1; }
  .sight { display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; }
  .sight > span:nth-child(2) { flex: 1 1 10rem; }
  .ic { font-size: 1.4rem; }
  .row button span.small { display: inline-block; margin-left: 0.5rem; white-space: nowrap; }
  .lands { display: grid; gap: 0.4rem; }
  .lands button { display: flex; justify-content: space-between; align-items: center; gap: 0.2rem 0.6rem; flex-wrap: wrap; text-align: left; }
  .danger { border-color: #a33; color: #ef5a5a; }
  .mood select { max-width: 100%; }
  .lev { display: grid; grid-template-columns: 1fr auto; gap: 0.6rem; align-items: center; }
  .see button { min-height: var(--h-2); }
  .see { margin: 0; padding: 0; list-style: none; display: grid; gap: 0.2rem; }
  .nums { font-variant-numeric: tabular-nums; }
  .bar.thin { height: 6px; }
  .spread select { max-width: 60%; }
</style>
