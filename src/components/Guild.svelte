<script lang="ts">
  import { num } from '../lib/num';
  import { guildColors } from '../lib/ink';
  import LoadLine from './LoadLine.svelte';
  import Fold from './Fold.svelte';
  import Tabs from './Tabs.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Info from './Info.svelte';
  import { confirm, prompt } from '../lib/ask.svelte';
  import { dateLocale, plural, __t } from '../lib/i18n/index.svelte';
  import { onMount } from 'svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { city, loadCity, walkTo } from '../lib/city.svelte';
  import {
    RANK_NAMES,
    answerRequest,
    askToJoin,
    disbandGuild,
    declareIndependence,
    joinKingdom,
    foundGuild,
    guild,
    guildSettings,
    guildView,
    kickMember,
    leaveGuild,
    loadGuild,
    loadGuildList,
    setRank,
    withdrawRequest,
    type GuildMember,
  } from '../lib/guild.svelte';
  import { className, type ClassId } from '../lib/types';
  import { countdown, phase, siege } from '../lib/siege.svelte';
  import { nearestSpot } from '../lib/nextstep.svelte';
  import { answerGuild } from '../lib/social.svelte';
  import { donate, settle, storeDonate, storeGive, typeOf } from '../lib/settlement.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import GuildOrders from './GuildOrders.svelte';
  import Diplomacy from './Diplomacy.svelte';
  import GuildHall from './GuildHall.svelte';
  import KingdomPanel from './KingdomPanel.svelte';
  import { kingdom, loadKingdom } from '../lib/kingdom.svelte';
  import { diplo, loadDiplo } from '../lib/diplomacy.svelte';
  import { loadWars, wars } from '../lib/guildwar.svelte';
  import { sideOf, sideName, loadSides, sides } from '../lib/sides.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { supabase } from '../lib/supabase';
  import { act } from '../lib/game.svelte';

  // v0.26.9: the toll this guild takes from outsiders' caravans in its lands.
  let toll = $state<{ pct: number; can_set: boolean; lands: number } | null>(null);
  let tollPick = $state(0);
  async function loadToll() {
    const { data } = await supabase.rpc('caravan_toll_state');
    toll = (data as typeof toll) ?? null;
    tollPick = toll?.pct ?? 0;
  }
  onMount(() => void loadToll());
  async function setToll() {
    if ((await act('guild_set_caravan_toll', { p_pct: tollPick })) !== null) game.toast = { text: `Caravan toll set to ${tollPick}%.`, kind: 'ok' };
    await loadToll();
  }

  let { embedded = false }: { embedded?: boolean } = $props();

  onMount(() => {
    void loadGuild();
    void loadGuildList();
    if (!city.spots.length) void loadCity();
    void loadSides();
    void loadKingdom(); // the banner needs it, and the tabs count what waits for an answer
    void loadDiplo();
    void loadWars();
  });

  const c = $derived(game.me!.character);
  const mine = $derived(guild.mine);
  const g = $derived(mine?.guild ?? null);
  const rank = $derived(mine?.rank ?? 'member');
  const officer = $derived(rank === 'leader' || rank === 'officer');
  // v0.20.0: kingdom guilds and independence.
  const gSide = $derived(g && !g.independent ? sideOf(g.side) : null);
  const otherSide = $derived(g && !g.independent && g.side ? (mine?.members ?? []).filter((m) => m.side !== g.side).length : 0);
  const rejoinLeft = $derived(mine?.rejoin_at ? Math.max(0, Math.ceil((new Date(mine.rejoin_at).getTime() - serverNow()) / 86400e3)) : 0);
  const mySideKind = $derived(sideOf(c.side)?.kind);
  const hall = $derived(nearestSpot((s) => s.kind === 'guild'));   // v0.40.6: here, or else the nearest by road
  const hallHere = $derived(city.spots.find((s) => s.kind === 'guild' && s.city === c.location));
  const atHall = $derived(!!hallHere && c.city_spot === hallHere.id && !c.action);
  const hallCity = $derived(game.zones.find((z) => z.id === hall?.city)?.name ?? 'Hearthmoor');
  const online = $derived(new Set(game.online));
  const landName = (id: string) => game.regions.find((r) => r.id === id)?.name ?? id;
  const ourSieges = $derived(siege.data?.sieges.filter((x) => x.status === 'pending' && g && (x.attacker === g.id || x.defender_ref === g.id)) ?? []);

  // v0.33.8: the tabs, each with the number of things that wait for an answer.
  const waiting = $derived(rank !== 'leader' ? 0 : (diplo.data?.offers_in?.length ?? 0)
    + (wars.data?.wars ?? []).filter((w) => g && ((w.status === 'mobilising' && !w.my_joined)
      || (w.status !== 'ended' && w.peace_from && w.peace_from !== g.id && (w.attacker === g.id || w.defender === g.id)))).length);
  const tabs = $derived([
    { id: 'guild' as const, label: 'Members', n: officer ? mine?.requests?.length ?? 0 : 0 },
    { id: 'stores' as const, label: 'Treasury', n: 0 },
    { id: 'diplomacy' as const, label: 'Diplomacy', n: waiting },
    { id: 'hall' as const, label: 'Kingdom', n: kingdom.data?.reqs?.royal ? kingdom.data?.pledges?.length ?? 0 : 0 },
  ]);

  // founding
  let fname = $state('');
  let ftag = $state('');
  let fmotto = $state('');
  let showFound = $state(false);
  const canFound = $derived(!!mine && c.level >= mine.found_level && c.gold >= mine.found_cost);
  async function doFound(e: SubmitEvent) {
    e.preventDefault();
    if (!mine) return;
    if (!await confirm(`Found ${fname.trim()} [${ftag.trim().toUpperCase()}] for ${num(mine.found_cost)} gold?`)) return;
    if (await foundGuild(fname.trim(), ftag.trim(), fmotto.trim())) {
      fname = ftag = fmotto = '';
      showFound = false;
      void loadGuildList();
    }
  }

  // browsing
  let search = $state('');
  let searchTimer: ReturnType<typeof setTimeout> | undefined;
  function onSearch() {
    clearTimeout(searchTimer);
    searchTimer = setTimeout(() => void loadGuildList(search.trim()), 300);
  }
  const asked = (id: string) => mine?.my_requests.some((r) => r.guild_id === id) ?? false;

  // settings
  let editing = $state(false);
  let motto = $state('');
  let color = $state('#c9a14a');
  let open = $state(false);
  function startEdit() {
    if (!g) return;
    motto = g.motto;
    color = g.color;
    open = g.open;
    editing = true;
  }
  async function saveEdit() {
    if (await guildSettings(motto, open, color)) editing = false;
  }

  let gift = $state(100);
  let giveTo = $state('');
  let donRes = $state('');
  let donQty = $state(10);
  const ours = $derived(settle.data?.settlements.filter((x) => g && x.guild_id === g.id) ?? []);
  const upkeepDay = $derived(ours.reduce((a, x) => a + x.soldiers, 0) * (settle.data?.upkeep ?? 0));
  const canKick = (m: GuildMember) =>
    m.id !== c.id && m.rank !== 'leader' && (rank === 'leader' || (rank === 'officer' && m.rank === 'member'));
  const since = (iso: string) => new Date(iso).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'short' });
  /** The member whose rank buttons are open. */
  let manage = $state<string | null>(null);
</script>

<!-- v0.40.6: a land's name opens it on the map, where it is built up. -->
{#snippet landList()}<span>Lands held:</span> {#each mine?.lands ?? [] as l, i (l.id)}{#if i}&#8288;,{' '}{/if}<button class="link small" style="padding: 0" onclick={() => { game.mapLand = l.id; game.mapOpen = true; game.wantTab = 'adventure'; }}>{l.name}</button>{/each}&#8288;.{/snippet}

<div class="stack">
  {#if !embedded && !g}<ScreenHead title="Guild" art="scene-guild" />{/if}
  {#if !mine}
    <div class="panel"><LoadLine of="my_guild" again={loadGuild}>Reading the guild rolls…</LoadLine></div>
  {:else if g}
    <!-- ======================= My guild ======================= -->
    <!-- v0.34.0: the guild's name on top, its page in four tabs under it -->
    <ScreenHead title={`[${g.tag}] ${g.name}`} art={embedded ? null : 'scene-guild'}>
      {#snippet sub()}{RANK_NAMES[rank]} · {mine.members?.length ?? 0}/{mine.max_members} members{#if g.motto}<div class="motto">“{g.motto}”</div>{/if}{/snippet}
    </ScreenHead>
    <Tabs label="Guild page" value={guildView.tab} onpick={(v) => (guildView.tab = v as typeof guildView.tab)} tabs={tabs.map((t) => ({ id: t.id, label: t.label, points: t.n || undefined }))} />

    {#if guildView.tab === 'stores'}
      {#if g.treasury !== undefined}
        <div class="panel stack">
          <div class="spread"><h3>Treasury<Info>Pays for settlements and strategic points in lands your guild holds, and for their garrisons. {#if upkeepDay}Garrisons cost <strong>{upkeepDay.toLocaleString()} gold a day</strong>; soldiers leave if it runs dry.{/if}</Info></h3><strong class="gold">{(g.treasury ?? 0).toLocaleString()} gold</strong></div>
          <div class="row">
            <input type="number" min="1" max={c.gold} bind:value={gift} style="width:7rem" aria-label="Gold to give" />
            <button disabled={game.busy || gift < 1 || gift > c.gold} onclick={() => donate(Math.floor(gift))}>Give gold</button>
            <span class="small muted">You have {c.gold.toLocaleString()}.</span>
          </div>
          {#if toll}
            <div class="toll small">
              <span>🐂 Caravan toll: {toll.pct}% of the value of the trade goods outsiders carry into your lands ({toll.lands} held). It goes to the treasury.</span>
              {#if toll.can_set}
                <span class="row">
                  <select class="small" aria-label="Caravan toll" bind:value={tollPick}>
                    {#each [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10] as v (v)}<option value={v}>{v}%</option>{/each}
                  </select>
                  <button class="small" disabled={game.busy || tollPick === toll.pct} onclick={setToll}>Set toll</button>
                </span>
              {/if}
            </div>
          {/if}
          {#if ours.length}
            <div class="small">
              {#each ours as x (x.id)}
                <div>{typeOf(x.type)?.icon} <strong>{x.name}</strong> <span class="muted">· {landName(x.region)} · garrison {x.soldiers}{typeOf(x.type)?.kind === 'settlement' ? ` · stash ${x.stash.toLocaleString()}` : ''}</span></div>
              {/each}
            </div>
          {/if}
        </div>
      {/if}

      {#if g.treasury !== undefined && settle.data?.storehouse}
        {@const store = Object.entries(settle.data.storehouse).filter(([, n]) => n > 0).sort((a, b) => (game.resources[a[0]]?.sort ?? 0) - (game.resources[b[0]]?.sort ?? 0))}
        {@const myRes = Object.entries(game.me?.resources ?? {}).filter(([, n]) => n > 0)}
        <div class="panel stack">
          <div class="spread"><h3>Storehouse<Info>Ore, gems, logs and herbs from your mines, sawmills and gardens land here when someone collects them. Officers hand them out to members' Resource Bags; anyone can give.</Info></h3><span class="small muted">{store.reduce((a, [, n]) => a + n, 0).toLocaleString()} goods</span></div>
          {#if !store.length}<p class="small muted">Empty for now.</p>{/if}
          <div class="store">
            {#each store as [id, n] (id)}
              {@const r = game.resources[id]}
              <div class="sres small">
                <ItemIcon kind={RESOURCE_GLYPH[r?.kind ?? 'ore'] ?? 'ore'} tint={RESOURCE_TINT[r?.kind ?? 'ore']} size={22} />
                <span class="grow">{r?.name ?? id} <strong>{n.toLocaleString()}</strong></span>
                {#if officer}
                  <button class="tiny" disabled={game.busy} onclick={() => storeGive(id, Math.min(n, 10), giveTo || null)}>Give 10</button>
                  <button class="tiny" disabled={game.busy} onclick={async () => { const q = Number(await prompt(`How many ${r?.name ?? id}? (up to ${n})`, String(n))); if (q > 0) void storeGive(id, Math.min(n, Math.floor(q)), giveTo || null); }} aria-label="Another amount">…</button>
                {/if}
              </div>
            {/each}
          </div>
          {#if officer && store.length}
            <label class="small row">Hand out to
              <select bind:value={giveTo}>
                <option value="">myself</option>
                {#each mine.members ?? [] as mm (mm.id)}<option value={mm.id}>{mm.name}</option>{/each}
              </select>
            </label>
          {/if}
          {#if myRes.length}
            <div class="row small">
              <span class="muted">Give from your bag:</span>
              <select bind:value={donRes} aria-label="Give from your bag:">
                <option value="" disabled>Pick a material…</option>
                {#each myRes as [id, n] (id)}<option value={id}>{game.resources[id]?.name ?? id} ({n})</option>{/each}
              </select>
              <input type="number" min="1" bind:value={donQty} style="width:5rem" aria-label="How many" />
              <button class="tiny" disabled={game.busy || !donRes || donQty < 1} onclick={() => storeDonate(donRes, Math.floor(donQty))}>Give</button>
            </div>
          {/if}
        </div>
      {/if}

      <GuildOrders />
    {:else if guildView.tab === 'diplomacy'}
      <Diplomacy />
    {:else if guildView.tab === 'hall'}
      <GuildHall />

      {#if !kingdom.data?.reqs?.charter && !kingdom.data?.crown}
        <!-- v0.40.3: without land or charter this page was nearly empty and did not say why. -->
        <div class="panel stack">
          <h3>♛ Kingdoms</h3>
          {#if mine.lands?.length}
            <p>{@render landList()}</p>
            <p>Eight lands joined by roads and a Royal charter (a Guild Hall upgrade) can become a kingdom of your own.</p>
          {:else}
            <p>Your guild holds no land yet. Take one in a siege: eight lands joined by roads can become a kingdom of your own.</p>
          {/if}
          <div class="row"><button onclick={() => { game.mapOpen = true; game.wantTab = 'adventure'; }}>🗺 World map</button></div>
        </div>
      {/if}
      <KingdomPanel />
    {:else}
      <div class="panel stack banner" style={guildColors(g.color)}>
        <p class="small sideinfo">
          {#if g.independent}
            ⚖ <strong>Independent</strong>: answers to no crown and takes heroes of every side.
          {:else if gSide}
            <span style="color:{gSide.color}">{gSide.crest} <strong>{trData(gSide.name)}</strong></span>: a kingdom guild. It only takes heroes of {trData(gSide.name)}.
            {#if otherSide}<span class="bad">{otherSide} member(s) belong to another side.</span>{/if}
          {:else}
            <span class="muted">No side yet: the guild takes its side when its leader chooses one.</span>
          {/if}
        </p>
        {#if rank === 'leader' && g.side}
          <div class="row">
            {#if !g.independent && kingdom.data?.reqs?.royal}
              <span class="small muted">Your guild wears the crown: it cannot break away from its own kingdom.</span>
            {:else if !g.independent}
              <button disabled={game.busy}
                title="An independent guild answers to no crown, takes heroes of every side and keeps all its land income"
                onclick={async () => { if (await confirm(mine.independence_cost ? `Break away from ${sideName(g.side)} for ${mine.independence_cost.toLocaleString()} gold (treasury first, then your purse)?` : `Break away from ${sideName(g.side)}? It is free for guilds founded before the kingdoms, until Dec 27.`)) void declareIndependence(); }}>
                ⚖ Declare independence{" "}{#if mine.independence_cost === 0}(free){:else}({(mine.independence_cost ?? 5000).toLocaleString()} gold){/if}</button>
            {:else if mySideKind === 'kingdom'}
              <button disabled={game.busy || rejoinLeft > 0}
                title={rejoinLeft > 0 ? `Possible again in ${rejoinLeft} days` : 'Every member must belong to your kingdom'}
                onclick={async () => { if (await confirm(`Swear ${g.name} to ${sideName(c.side)} for 5,000 gold? Every member must belong to it.`)) void joinKingdom(); }}>
                {sides.list.find((x) => x.id === c.side)?.crest ?? '⚑'} Swear to {sideName(c.side)} (5,000 gold){#if rejoinLeft > 0}{' '}· in {rejoinLeft} days{/if}</button>
            {/if}
          </div>
        {/if}
        <p class="small">
          {#if mine.lands?.length}
            {@render landList()}
          {:else}
            Your guild holds no land yet. Officers can declare a siege on a land from the World map.
          {/if}
        </p>
        {#each ourSieges as x (x.id)}
          <p class="small warn">
            ⚔ {x.attacker === g.id ? `We besiege ${landName(x.region)}` : `${x.attacker_name} besieges our land ${landName(x.region)}`}:
            {phase(x) === 'warning' ? `assault opens in ${countdown(x.starts_at)}` : `assault under way, ${countdown(x.ends_at)} left`}.
            <button class="link small" onclick={() => (game.mapOpen = true, game.wantTab = 'adventure')}>World map</button>
          </p>
        {/each}
        <p class="muted small">founded {since(g.created_at)} · {g.open ? 'open: anyone at a guild hall can join' : 'joining needs an officer’s yes'}</p>
      </div>

      {#if officer && (mine.requests?.length ?? 0) > 0}
        <div class="panel stack">
          <h3>Asking to join</h3>
          {#each mine.requests ?? [] as r (r.id)}
            <div class="item">
              <div class="grow">
                <strong>{r.name}</strong>
                <span class="muted small">level {r.level} {className(r.class as ClassId | null)}</span>
              </div>
              <button class="primary" disabled={game.busy} onclick={() => answerRequest(r.id, true)}>Accept</button>
              <button disabled={game.busy} onclick={() => answerRequest(r.id, false)}>Refuse</button>
            </div>
          {/each}
        </div>
      {/if}

      <div class="panel stack">
        <h3>Members</h3>
        {#each mine.members ?? [] as m (m.id)}
          <div class="item">
            <span class="on" class:yes={online.has(m.name)} title={online.has(m.name) ? 'Online' : 'Offline'}></span>
            <div class="grow">
              <button class="hname" title="See the hero" onclick={() => lookAt(m.name)}><strong>{m.name}</strong></button>{#if m.id === c.id}<span class="muted small">&nbsp;(you)</span>{/if}
              <div class="muted small">level {m.level} {className(m.class as ClassId | null)} · {RANK_NAMES[m.rank]} {#if m.side}· {sideOf(m.side)?.crest ?? ''} {sideName(m.side)}{/if}</div>
            </div>
            {#if (rank === 'leader' && m.id !== c.id) || canKick(m)}
              <button class="small" aria-expanded={manage === m.id} onclick={() => (manage = manage === m.id ? null : m.id)}>Manage {manage === m.id ? '▴' : '▾'}</button>
            {/if}
            {#if manage === m.id}
              <div class="row acts">
                {#if rank === 'leader' && m.id !== c.id}
                  {#if m.rank === 'member'}
                    <button class="small" disabled={game.busy} onclick={() => setRank(m.id, 'officer')}>Make officer</button>
                  {:else}
                    <button class="small" disabled={game.busy} onclick={() => setRank(m.id, 'member')}>Make member</button>
                  {/if}
                  <button class="small" disabled={game.busy}
                    onclick={async () => { if (await confirm(`Make ${m.name} the leader of ${g.name}? You become an officer.`, { yes: 'Hand over', danger: true })) void setRank(m.id, 'leader'); }}>Make leader</button>
                {/if}
                {#if canKick(m)}
                  <button class="small" disabled={game.busy}
                    onclick={async () => { if (await confirm(`Remove ${m.name} from the guild?`, { yes: 'Remove', danger: true })) void kickMember(m.id); }}>Remove</button>
                {/if}
              </div>
            {/if}
          </div>
        {/each}
      </div>

      <Fold id="guildset" title="Guild settings">
        {#if officer}
          {#if editing}
            <label class="small">Motto <input bind:value={motto} maxlength="140" style="width:100%" /></label>
            <div class="row small">
              <label>Banner colour <input type="color" bind:value={color} /></label>
              <label><input type="checkbox" bind:checked={open} style="min-height:0" /> Open: anyone at a guild hall can join without asking</label>
            </div>
            <div class="row">
              <button class="primary" disabled={game.busy} onclick={saveEdit}>Save</button>
              <button onclick={() => (editing = false)}>Cancel</button>
            </div>
          {:else}
            <div class="row"><button onclick={startEdit}>Edit motto, colour and joining</button></div>
          {/if}
        {/if}
        <div class="row">
          {#if rank === 'leader' && (mine.members?.length ?? 0) > 1}
            <span class="muted small">To leave, make someone else leader first, or disband the guild.</span>
          {:else}
            <button disabled={game.busy}
              onclick={async () => { if (await confirm((mine.members?.length ?? 0) === 1 ? `You are the last member. Leaving disbands ${g.name}: its treasury and everything in the storehouse are gone. Leave?` : `Leave ${g.name}?`, { yes: 'Leave', danger: true })) void leaveGuild(); }}>Leave guild</button>
          {/if}
          {#if rank === 'leader'}
            <button class="danger" disabled={game.busy}
              onclick={async () => { if (await confirm(`Disband ${g.name} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.`, { yes: 'Disband', danger: true })) void disbandGuild(); }}>Disband</button>
          {/if}
        </div>
      </Fold>
    {/if}
  {:else}
    <!-- ======================= No guild ======================= -->
    {#if mine.invites?.length}
      <div class="panel stack">
        <h3>You are invited</h3>
        {#each mine.invites as i (i.guild_id)}
          <div class="item">
            <div class="grow"><span class="tag" style={guildColors(i.color)}>{i.tag}</span> <strong>{i.name}</strong>
              <div class="small muted">{plural(i.members, 'member', 'members')} · from {i.by}{i.motto ? ` · “${i.motto}”` : ''}</div></div>
            <button class="primary" disabled={game.busy} onclick={() => answerGuild(i, true)}>Join</button>
            <button disabled={game.busy} onclick={() => answerGuild(i, false)}>No thanks</button>
          </div>
        {/each}
        <p class="small muted">An invite stands for a day. You can answer it from anywhere.</p>
      </div>
    {/if}
    <div class="panel stack">
      <h2>Guilds<Info>Guilds are companies of adventurers. Members share a guild chat and a storehouse, besiege the lands of the valley, hold them, and raise farms, mines, castles and whole cities in them. An officer who stands where you stand can also invite you: the invite comes to this page, and you can answer it from anywhere.</Info></h2>
      {#if atHall}
        <p class="small good">You are at the {hallHere?.name ?? 'Guild hall'}. Odile Varn has the rolls open.</p>
      {:else}
        <p class="small muted">
          To found a guild or ask to join one, go to the <strong>Guild hall in {hallCity}</strong>.
          {#if hallHere && !c.action}<button class="link small" onclick={() => walkTo(hallHere)}>Walk there</button>{/if}
        </p>
      {/if}
      {#if mine.my_requests.length}
        <div class="stack">
          <h3>Your requests</h3>
          {#each mine.my_requests as r (r.guild_id)}
            <div class="item">
              <div class="grow"><span class="tag">{r.tag}</span> {r.name} <span class="muted small">· waiting for an officer</span></div>
              <button class="small" disabled={game.busy} onclick={() => withdrawRequest(r.guild_id)}>Withdraw</button>
            </div>
          {/each}
        </div>
      {/if}
      {#if atHall}
        {#if showFound}
          <form class="stack" onsubmit={doFound}>
            <h3>Found a guild</h3>
            <input bind:value={fname} maxlength="24" placeholder="Guild name (3-24 letters)" required />
            <input bind:value={ftag} maxlength="4" placeholder="Tag (2-4 letters or numbers)" required style="text-transform:uppercase" />
            <input bind:value={fmotto} maxlength="140" placeholder="Motto (optional)" />
            <p class="small en-note">Names must be written in English (Latin letters A-Z).</p>
            <p class="muted small">Costs {mine.found_cost} gold and needs level {mine.found_level}. You become its leader.</p>
            <div class="row">
              <button class="primary" type="submit" disabled={game.busy || !canFound}>Found for {num(mine.found_cost)}g</button>
              <button type="button" onclick={() => (showFound = false)}>Cancel</button>
            </div>
            {#if c.level < mine.found_level}<p class="bad small">You need level {mine.found_level}.</p>
            {:else if c.gold < mine.found_cost}<p class="bad small">You need {num(mine.found_cost)} gold.</p>{/if}
          </form>
        {:else}
          <div class="row"><button class="primary" onclick={() => (showFound = true)}>Found a guild ({num(mine.found_cost)}g)</button></div>
        {/if}
      {/if}
    </div>

    <div class="panel stack">
      <div class="spread">
        <h3>Guilds of the valley</h3>
        <input bind:value={search} oninput={onSearch} placeholder="Search" aria-label="Search for a guild" style="max-width:10rem" />
      </div>
      {#if guild.listed && guild.list.length === 0}
        <p class="muted small">{search ? 'No guild by that name.' : 'No guilds yet. Be the first to found one.'}</p>
      {/if}
      {#each guild.list as l (l.id)}
        <div class="item" style={guildColors(l.color)}>
          <div class="grow">
            <div><span class="tag">{l.tag}</span> <strong>{l.name}</strong>
              <span class="muted small">{#if l.independent}⚖ independent{:else if l.side}{sideOf(l.side)?.crest ?? ''} {sideName(l.side)}{/if}</span></div>
            {#if l.motto}<div class="small"><em>“{l.motto}”</em></div>{/if}
            <div class="muted small">
              {l.members}/{l.max_members} members · led by {l.leader ?? '—'} · average level {l.avg_level ?? '—'}
              {#if l.lands.length} · holds {l.lands.map((x) => trData(x)).join(', ')}{/if}
              · {__t(l.open ? 'open' : 'asks first')}
            </div>
          </div>
          {#if atHall}
            {#if asked(l.id)}
              <span class="muted small">asked</span>
            {:else}
              <button disabled={game.busy || l.members >= l.max_members} onclick={() => askToJoin(l)}>{l.open ? 'Join' : 'Ask to join'}</button>
            {/if}
          {/if}
        </div>
      {/each}
    </div>
  {/if}
</div>

<style>
  .acts { flex: 1 0 100%; justify-content: flex-end; }
  .item { display: flex; align-items: center; gap: 0.5rem; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .item:first-of-type { border-top: none; }
  .grow { flex: 1; min-width: 10rem; }
  .tag {
    display: inline-block; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; letter-spacing: 0.05em; padding: 0.05rem 0.35rem;
    border-radius: 4px; background: var(--gc, var(--accent)); color: var(--gi, #14110a); vertical-align: middle;
  }
  .banner { border-left: 4px solid var(--gc, var(--accent)); }
  .on { width: 8px; height: 8px; border-radius: 50%; background: var(--line); flex: none; }
  .on.yes { background: var(--good); }
  button.small { min-height: 32px; padding: 0.3rem 0.6rem; font-size: 0.85rem; }
  .warn { color: var(--accent); }
  .gold { color: var(--accent); }
  button.danger { border-color: var(--bad); color: var(--bad-text); }
  label { display: flex; gap: 0.4rem; align-items: center; }
  .store { display: grid; gap: 0.25rem; }
  .sres { display: flex; gap: 0.4rem; align-items: center; }
  .tiny { min-height: 28px; padding: 0.1rem 0.5rem; font-size: 0.8rem; }
  .sideinfo .bad { color: var(--bad, #d98a7a); }
  .toll { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; justify-content: space-between; }
</style>
