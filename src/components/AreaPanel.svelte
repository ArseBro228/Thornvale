<script lang="ts">
  import TradePost from './TradePost.svelte';
  import { TRADE_SIZE } from '../lib/trade';
  // v0.12.6: the panel of one area on the unified map (beside the map on wide screens, a sheet under it
  // on phones): its monsters with Fight / Auto-Battle / Info, gathering, the city, who is here, what
  // lies on the ground, and your journal.
  import { __t, U, fmtDur, trData } from '../lib/i18n/index.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import { artSlug, artUrl } from '../lib/art';
  import { game, gather, gatherStop, liveHp, loadBattles, partyFight, planWalk, serverNow, startFight, stopWalk } from '../lib/game.svelte';
  import {
    autoKills, BOSS_COOLDOWN_MIN, DUNGEON_KIND, GATHER_INFO, dungeonMult, GATHER_PROF, PROF_LABEL, TIER_LEVELS, mountMul, profLevel, turnLimit, xpGap, type GatherRun,
    type Battle, type Monster,
  } from '../lib/types';
  import { city, districtOf, loadCity, questsFor, sellsAt } from '../lib/city.svelte';
  import SellTag from './SellTag.svelte';
  import { mobArt, monsterIcon, monstersByZone, shortestPath, type Area } from '../lib/areas';
  import { planStart, walkPlan } from '../lib/walkplan.svelte';
  import { joinFight, social, watchNearby } from '../lib/social.svelte';
  import AutoSetup from './AutoSetup.svelte';
  import GroupAutoSetup from './GroupAutoSetup.svelte';
  import MonsterInfo from './MonsterInfo.svelte';
  import HeroesHere from './HeroesHere.svelte';
  import FirstSteps from './FirstSteps.svelte';
  import Ground from './Ground.svelte';
  import { ground, loadGround } from '../lib/ground.svelte';
  import { onPulse } from '../lib/pulse';
  import Party from './Party.svelte';
  import City from './City.svelte';
  import PeopleHere from './PeopleHere.svelte';
  import Safe from './Safe.svelte';
  import { peopleIn } from '../lib/townsfolk.svelte';
  import BattleLog from './BattleLog.svelte';
  import SettlementInside from './SettlementInside.svelte';
  import SettlementsPanel from './SettlementsPanel.svelte';
  import { guild } from '../lib/guild.svelte';
  import { loadSettlements, settle } from '../lib/settlement.svelte';
  import { SITE_LABEL, siteClear, siteCleared, siteFound, siteRules, siteState, siteType, siteWorks } from '../lib/sites.svelte';

  let { area, onclose, phone = false }: { area: Area; onclose?: () => void; phone?: boolean } = $props();
  // v0.26.1: the map hands this panel a new `area` object whenever it rebuilds its places (a guild building, a land
  // changing hands, the place list reloading), even when it is still the same place. Effects that should run only
  // when you open a different place follow this key, which changes only then; following `area.key` directly
  // re-ran them on every rebuild and threw you back to the first tab a moment after you opened People.
  const placeKey = $derived(area.key);

  const me = $derived(game.me!);
  const c = $derived(me.character);
  // v0.22.10: a dungeon is one area with a stair of floors. The panel shows one floor at a time: the one you
  // stand on, or else the deepest one whose stair is open to you.
  const dungeon = $derived(area.dungeon ? game.dungeons.find((d) => d.id === area.dungeon) : undefined);
  const floors = $derived(area.floors ?? []);
  const guardianOf = (zid: string) => (monstersByZone(game.monsters).get(zid) ?? []).find((m) => m.kind === 'boss');
  /** Floor n is open once the guardian of floor n - 1 has fallen to you. */
  const floorOpen = (n: number) => {
    if (n <= 1) return true;
    const g = floors[n - 2] ? guardianOf(floors[n - 2].id) : undefined;
    return !g || (me.records[g.id]?.kills ?? 0) > 0;
  };
  const deepest = $derived.by(() => {
    let n = 1;
    while (n < floors.length && floorOpen(n + 1)) n++;
    return n;
  });
  const myFloor = $derived(floors.find((f) => f.id === c.location)?.floor ?? 0);
  let floorPick = $state<number | null>(null);
  $effect(() => {
    void placeKey;
    void myFloor;
    floorPick = null;
  });
  const floorNo = $derived(floors.length ? Math.min(floors.length, floorPick ?? (myFloor || deepest)) : 0);
  const z = $derived(floors.length ? (floors[floorNo - 1] ?? area.zone) : area.zone);
  const mons = $derived(floors.length ? (monstersByZone(game.monsters).get(z.id) ?? []).filter((m) => m.kind === 'normal' || m.kind === 'boss') : area.monsters);
  const barred = $derived(floors.length > 0 && !floorOpen(floorNo));
  const here = $derived(c.location === z.id);
  const mySpot = $derived(here && area.district ? city.spots.find((sp) => sp.id === (city.town?.spot ?? c.city_spot)) : undefined);
  const inDistrict = $derived(here && (!area.district || (!!mySpot && districtOf(mySpot) === area.district)));
  const land = $derived(game.regions.find((r) => r.id === area.land));
  // v0.28.1: the most specific painting there is: this place's own, else its land's, else its terrain's.
  // v0.28.9: a guild building shows the painting of its type first.
  const landArt = $derived.by(() => {
    const sid = area.type === 'settlement' ? area.settlement : works?.id;
    const st = sid != null ? settle.data?.settlements.find((x) => x.id === sid)?.type : undefined;
    return [st ? `settlement-${st}` : '', `place-${artSlug(z.name)}`, floors.length ? 'scene-dungeon' : '', land ? `land-${artSlug(land.name)}` : ''].find((k) => k && artUrl(k)) ?? `terrain-${land?.terrain ?? 'meadow'}`;
  });
  const myLand = $derived(game.zones.find((x) => x.id === c.location)?.region);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  const travelMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount));
  // v0.17.0: the whole shortest walk, followed stop after stop without clicking each one.
  const path = $derived(
    here || myLand !== area.land ? null : shortestPath(c.location, z.id, game.paths, (id) => game.zones.find((x) => x.id === id)?.region === area.land),
  );
  const pathSecs = $derived(path ? Math.max(10 * path.zones.length, Math.round(path.total * travelMul)) : 0);
  const viaNames = $derived(path ? path.zones.slice(0, -1).map((id) => game.zones.find((x) => x.id === id)?.name ?? id) : []);
  const walkingHere = $derived(c.action === 'travel' && (c.action_zone === z.id || (c.walk_route ?? []).at(-1) === z.id));

  type Tab = 'main' | 'people' | 'here' | 'ground' | 'journal';
  // Quest givers out on the isle need the quest list even far from a town.
  let askedCity = false;
  $effect(() => {
    if (!city.state && !askedCity) { askedCity = true; void loadCity(); }
  });
  // v0.22.15: the people of this place (townsfolk at its buildings, or folk out in the land).
  const people = $derived.by(() => {
    if (!z.city) return peopleIn(z.id);
    const ids = new Set(city.spots.filter((sp) => sp.city === z.id && (!area.district || districtOf(sp) === area.district)).map((sp) => sp.id));
    return peopleIn(z.id, ids);
  });
  const peopleWork = $derived(people.some((p) => (city.state?.quests ?? []).some((q) => (p.gives ?? []).includes(q.npc) && (q.status === 'ready' || (!q.status && q.min_level <= c.level)))));
  let tab = $state<Tab>('main');
  $effect(() => {
    void placeKey;
    tab = 'main';
  });

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const endsAt = $derived(c.action === 'gather' && c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const startedAt = $derived(c.action === 'gather' && c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  // v0.14.5: between syncs an Auto-Gather run keeps cycling, so the countdown loops with it.
  const left = $derived.by(() => {
    if (!endsAt) return 0;
    const span = Math.max(1000, endsAt - startedAt);
    if (now <= endsAt || !(c.gather_auto || c.gather_left)) return Math.max(0, Math.ceil((endsAt - now) / 1000));
    return Math.ceil((span - ((now - endsAt) % span)) / 1000);
  });
  const run = $derived(c.gather_run ?? null);
  function runHaul(r: GatherRun): string {
    return Object.entries(r.res ?? {}).map(([id, n]) => `${n.toLocaleString()} × ${game.resources[id]?.name ?? id}`).join(', ');
  }

  function xpTag(level: number) {
    const g = xpGap(c.level, level);
    if (g === 1) return '';
    return g < 1 ? __t(' · only {0}% XP and gold', [g < 0.1 ? (g * 100).toFixed(1) : Math.round(g * 100)]) : __t(' · +{0}% XP and gold', [Math.round((g - 1) * 100)]);
  }
  function bossWait(m: Monster): number {
    const last = me.records[m.id]?.last_win_at;
    if (!last) return 0;
    return Math.max(0, Math.ceil((new Date(last).getTime() + BOSS_COOLDOWN_MIN * 60_000 - now) / 60_000));
  }
  const pty = $derived(game.party?.party ?? null);
  const leadsParty = $derived(!!pty && pty.leader_id === c.id);
  const alliesHere = $derived((pty?.members ?? []).filter((m) => m.id !== c.id && m.location === c.location && !m.action && !m.auto && m.hp > 0).length);
  const danger = $derived(z.min_level > c.level + 2);
  const hereCount = $derived(here ? (social.data?.here?.length ?? 0) : 0);
  const helpCalls = $derived(here ? (social.data?.help ?? []) : []);
  const helpOpen = $derived(helpCalls.filter((h) => !h.mine).length);
  $effect(() => {
    if (here) return watchNearby();
  });

  let setup = $state<Monster | null>(null);
  let gsetup = $state<Monster | null>(null);
  let info = $state<Monster | null>(null);
  const fight = (m: Monster) => { info = null; void startFight(m.id); };

  let history = $state<Battle[]>([]);
  let openId = $state<number | null>(null);
  $effect(() => { if (tab === 'journal') void loadBattles().then((b) => (history = b)); });
  // v0.25.1: what lies on the ground here is loaded while you stand here (also after each fight, since a drop
  // that does not fit a full bag lands there), so the Ground tab can show how many.
  // v0.31.1: no timer of its own any more. The heartbeat's ground stamp says when something was dropped or
  // picked up here (also by others), and the effect is keyed on the values, not on the state object, so it
  // no longer reloads after every sync.
  const groundKey = $derived(`${game.lastBattle?.id ?? 0}|${c.location}`);
  $effect(() => {
    if (!here) return;
    void groundKey;
    void loadGround();
    return onPulse('ground', () => void loadGround());
  });
  const groundN = $derived(here ? ground.items.filter((g) => new Date(g.expires_at).getTime() > now).length : 0);
  const ago = (iso: string) => {
    const s = Math.max(0, Math.round((now - new Date(iso).getTime()) / 1000));
    return __t('{0} ago', [s < 60 ? U(s, 's') : s < 3600 ? U(Math.round(s / 60), 'm') : U(Math.round(s / 3600), 'h')]);
  };
  // v0.22.11: a gathering place is a resource site (wild lair, safe town works, cleared, or a guild's works).
  const site = $derived(area.type === 'gather' ? siteState(z) : null);
  const works = $derived(area.type === 'gather' ? siteWorks(z) : null);
  const cleared = $derived(site === 'cleared' ? siteCleared(z) : null);
  const rules = $derived(siteRules());
  const fits = $derived(area.type === 'gather' ? siteType(z) : undefined);
  const myGuild = $derived(guild.mine?.guild?.id ?? null);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const holdsLand = $derived(!!land && land.owner_kind === 'guild' && !!myGuild && land.owner_ref === myGuild);
  const worksMine = $derived(!!works && works.guild_id === myGuild);
  const roaming = $derived(area.type !== 'gather' || site === 'wild' ? mons : []);
  const hoursLeft = (iso: string) => Math.max(1, Math.ceil((new Date(iso).getTime() - now) / 3_600_000));
  let foundName = $state('');
  // The lair fight, a founding or a teardown changes the site: look again when a fight ends here.
  let hadBattle = false;
  $effect(() => {
    const fighting = !!me.battle;
    if (hadBattle && !fighting && area.type === 'gather') void loadSettlements();
    hadBattle = fighting;
  });
  const mainLabel = $derived(area.type === 'settlement' ? 'Inside' : area.type === 'city' ? 'Buildings' : area.type === 'gather' ? 'Gather' : area.type === 'dungeon' ? `Floor ${floorNo}` : area.type === 'village' ? 'Trade' : 'Monsters');
</script>

{#snippet monsterList()}
{#each roaming as m (m.id)}
  {@const r = me.records[m.id]}
  {@const kills = r?.kills ?? 0}
  {@const qs = questsFor(m)}
  {@const wait = m.kind === 'boss' ? bossWait(m) : 0}
  <div class="mon" class:boss={m.kind === 'boss'} class:quest={qs.length > 0}>
    <span class="av" class:pic={!!mobArt(m.name)}>{#if mobArt(m.name)}<img src={artUrl(mobArt(m.name)!)} alt="" />{:else}{monsterIcon(m)}{/if}</span>
    <div class="grow">
      <div><strong class:epic={m.kind === 'boss'} class:bad={m.kind === 'aggressive'}>{#if qs.length}<span title="Counts toward a quest">📜 </span>{/if}{m.name}</strong> <span class="muted small">lv {m.level}{xpTag(m.level)}</span></div>
      <div class="small muted">
        {#if m.kind === 'aggressive'}Ambusher: it finds you, you can't hunt it
        {:else if m.kind === 'boss'}Boss{m.phase2 ? ' · two health bars' : ''} · manual only{wait > 0 ? ` · back in ${U(wait, 'm')}` : ''}
        {:else if r?.fights || r?.kills}Kills {r.kills} · Lost {r.deaths}{kills < autoKills(m, game.zones) ? ` · auto at ${autoKills(m, game.zones)}` : ''}
        {:else}Never fought{/if}
        {#if m.kind !== 'aggressive'}<span class="tl" title="If you have not won by the end of turn {turnLimit(m.phase2 ? 2 : 1, 0, (m.traits ?? []).includes('hoarder'))}, the monster slinks away with no reward"> · ⏳ {turnLimit(m.phase2 ? 2 : 1, 0, (m.traits ?? []).includes('hoarder'))} turns</span>{/if}
        {#if m.pack && (m.pack_max ?? 0) > 0 && m.level >= 4 && m.kind !== 'boss' && !m.phase2}<span class="tl" title="Others of its kind from this place may join the fight (see its details)"> · 🐾 {(m.traits ?? []).includes('pack_leader') ? 'leads a pack' : 'pack'}</span>{/if}
      </div>
      {#each qs as q (q.id)}<div class="small qline">📜 {q.title} · {q.progress}/{q.need}</div>{/each}
    </div>
    <div class="acts">
      {#if m.kind !== 'aggressive'}
        <button class="primary" disabled={!here || busy || wait > 0 || liveHp() < 1} onclick={() => fight(m)} title={here ? '' : 'Walk here first'}>⚔ {m.kind === 'boss' ? 'Challenge' : 'Fight'}</button>
        {#if leadsParty}<button class="together" disabled={!here || busy || wait > 0 || liveHp() < 1 || alliesHere === 0} onclick={() => partyFight(m.id)} title={alliesHere ? `You and ${alliesHere} more` : 'Nobody in your party is here and free'}>👥</button>{/if}
        {#if leadsParty && m.kind === 'normal'}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy || alliesHere === 0} onclick={() => (gsetup = m)} title={alliesHere ? `Group Auto-Battle: you and ${alliesHere} more fight it on repeat` : 'Nobody in your party is here and free'}>👥⟳</button>{/if}
        {#if m.kind === 'normal'}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy} onclick={() => (setup = m)}>⟳ {kills >= autoKills(m, game.zones) ? 'Auto' : `${kills}/${autoKills(m, game.zones)}`}</button>{/if}
      {/if}
      <button class="info" onclick={() => (info = m)} aria-label="Info about {m.name}">ⓘ</button>
    </div>
  </div>
{/each}
{/snippet}

<div class="area-panel" class:phone>
  <div class="ph">
    <div class="spread top">
      <h2>{area.type === 'lair' ? '☠ ' : dungeon ? `${DUNGEON_KIND[dungeon.kind]?.icon ?? ''} ` : ''}{area.name}</h2>
      {#if onclose}<button class="link small" onclick={onclose} aria-label="Close">✕</button>{/if}
    </div>
    <div class="small muted sub tuck one">
      {land?.name ?? ''}{area.type === 'settlement' ? '' : area.type === 'city' ? ` · ${z.name}` : dungeon ? ` · ${DUNGEON_KIND[dungeon.kind]?.name ?? 'Dungeon'} · ${dungeon.floors} floors · Lv ${area.level}+ · ${dungeon.description}` : ` · Lv ${area.level}+${z.description ? ` · ${z.description}` : ''}`}
    </div>
    <div class="where">
      {#if inDistrict}
        <span class="chip good">● you are here</span>
      {:else if here}
        <span class="chip">🏘 In town{mySpot ? `, at ${mySpot.name}` : ''}. Pick a building below to walk over.</span>
      {:else if myLand !== area.land}
        <span class="small muted">In another land. Travel there on the world map first.</span>
      {:else if walkingHere}
        <span class="small good">🚶 On your way{(c.walk_route?.length ?? 0) ? ` · ${c.walk_route!.length} more ${c.walk_route!.length === 1 ? 'stop' : 'stops'} after this one` : ''}…</span>
        {#if c.walk_route?.length}<button class="small" disabled={game.busy} onclick={stopWalk}>Stop at the next place</button>{/if}
      {:else if barred}
        <span class="small muted">🔒 The stair to this floor is barred. Beat {guardianOf(floors[floorNo - 2].id)?.name ?? 'the guardian'} on floor {floorNo - 1} first.</span>
      {:else if path && path.zones.length}
        <button class="primary small" disabled={busy} onclick={() => planWalk(path.zones)}
          title={viaNames.length ? `Shortest way, via ${viaNames.join(', ')}` : ''}>
          🚶 Walk here · {fmtDur(pathSecs)}{viaNames.length ? ` · via ${viaNames.length === 1 ? viaNames[0] : `${viaNames.length} places`}` : ''}
        </button>
        {#if !walkPlan.on}<button class="small" disabled={busy} onclick={() => planStart(z.id)} title="Pick the places to pass through on the map">🧭 Plan my own route</button>{/if}
      {:else}
        <span class="small muted">No known path leads here from where you stand.</span>
      {/if}
    </div>
    {#if danger}<p class="small bad">⚠ Meant for level {z.min_level}+, and you are level {c.level}. You may go, at your own risk.</p>{/if}
    <div class="tabs" role="tablist">
      <button class:on={tab === 'main'} onclick={() => (tab = 'main')}>{mainLabel}{#if roaming.length} <span class="muted small">{roaming.length}</span>{/if}</button>
      <button class:on={tab === 'people'} onclick={() => (tab = 'people')} title="People you can talk to here">People <span class="muted small">{people.length}</span>{#if peopleWork}<span class="qdot" title="Someone here has a quest for you">!</span>{/if}</button>
      <button class:on={tab === 'here'} onclick={() => (tab = 'here')} disabled={!here} title={here ? '' : 'You see who is here once you stand here'}>Here now{#if here} <span class="muted small">{hereCount}</span>{/if}{#if helpOpen}<span class="sos" title="Someone here calls for help">🆘 {helpOpen}</span>{/if}</button>
      <button class:on={tab === 'ground'} onclick={() => (tab = 'ground')} disabled={!here} title={here ? 'Items lying here: anyone in this place can pick them up' : 'You see what lies here once you stand here'}>Ground{#if groundN} <span class="gcount small">{groundN}</span>{/if}</button>
      <button class:on={tab === 'journal'} onclick={() => (tab = 'journal')}>Journal</button>
    </div>
  </div>

  <div class="pb stack">
    {#if !z.city}<ArtSlot slot={landArt} />{/if}
    <Safe what="The place panel">
    {#if tab === 'main'}
      <FirstSteps />
      {#if here && !me.battle && area.type !== 'city'}<Party />{/if}
      {#if area.type === 'settlement' && area.settlement != null}
        <SettlementInside id={area.settlement} {here} />
        {#if land}<SettlementsPanel {land} only={area.settlement} />{/if}
        {#if !z.city && z.trade}
          {#if here}<TradePost />
          {:else}<p class="small muted tuck"><SellTag what="goods" /> {TRADE_SIZE[z.trade] ?? 'Village'} trade post: anyone may trade here. Walk here to see its prices and trade.</p>{/if}
        {/if}
        {#if z.city}
          {@const quartered = city.spots.some((sp) => sp.city === z.id && districtOf(sp) !== 'square')}
          {#if here}<City area={quartered ? 'square' : undefined} />{:else}<p class="small muted tuck">Walk into the city to use its shops, workshops and trainers{quartered ? '. Its quarters are marked inside the walls on the map' : ''}.</p>{/if}
        {/if}
      {:else if area.type === 'city'}
        {#if here}<City area={area.district} />{#if !me.battle}<Party />{/if}
        {:else}
          <p class="small muted">Walk into the city to use its buildings{area.district ? ':' : '.'}</p>
          {#if area.district}
            <ul class="blist">{#each city.spots.filter((sp) => sp.city === z.id && districtOf(sp) === area.district) as sp (sp.id)}<li>{sp.name}{#if sellsAt(sp)}{' '}<SellTag what={sellsAt(sp)!} />{/if}</li>{/each}</ul>
          {/if}
        {/if}
      {:else if area.type === 'village'}
        {#if here}<TradePost />
        {:else}<p class="small muted tuck"><SellTag what="goods" /> {TRADE_SIZE[z.trade ?? ''] ?? 'Village'} with a trade post. Walk here to see its prices and trade.</p>{/if}
      {:else if area.type === 'gather' && z.gather}
        {@const gi = GATHER_INFO[z.gather]}
        {@const g = me.gather}
        {@const tier = z.gather_tier ?? 1}
        {#if site}
          <div class="row-card stack site {site}">
            <div class="spread"><strong>{SITE_LABEL[site].icon} {site === 'enterprise' && works ? `${works.name} · [${works.guild_tag}]` : SITE_LABEL[site].name}</strong>
              {#if site === 'cleared' && cleared}<span class="small muted">monsters back in {U(hoursLeft(cleared.until), 'h')}</span>{/if}</div>
            {#if site === 'wild'}
              <p class="small muted tuck">Nobody holds this place. Something attacks about every {Math.round(rules.ambush_secs / 60)} minutes of work here: by hand you fight it yourself, on Auto-Gather your hero fights on instinct and a defeat ends the run. Untouched ground pays: {Math.round(rules.rich * 100)}% chance of one more unit a find.</p>
              {#if holdsLand}
                <div class="row">
                  <button class="primary" disabled={!here || busy || liveHp() < 1} onclick={siteClear} title={here ? '' : 'Walk here first'}>⚔ Clear the lair</button>
                  <span class="small muted">A hard fight alone against its brood. Then an officer can found a {fits?.name.toLowerCase() ?? 'works'} here.</span>
                </div>
              {:else}
                <p class="small muted">The guild that holds {land?.name ?? 'this land'} can clear the lair and found a {fits?.name.toLowerCase() ?? 'works'} here.</p>
              {/if}
            {:else if site === 'safe'}
              <p class="small muted">Worked by the townsfolk and watched by the guard: no monsters, no ambushes, and no bonus for untouched ground.</p>
            {:else if site === 'cleared'}
              <p class="small muted">{cleared?.by ?? 'Someone'} beat the brood: no monsters and no ambushes for now. If no works are founded here, they come back.</p>
              {#if cleared && cleared.guild_id === myGuild && fits}
                {#if officer}
                  <div class="row">
                    <input type="text" bind:value={foundName} maxlength="48" placeholder="Name (optional)" aria-label="Name of the works" />
                    <button class="primary" disabled={!here || busy || (settle.data?.treasury ?? 0) < fits.cost} onclick={() => siteFound(foundName.trim())}
                      title={here ? '' : 'Walk here first'}>{fits.icon} Found a {fits.name.toLowerCase()} · {fits.cost.toLocaleString()} gold</button>
                  </div>
                  <p class="small muted">Paid from the guild treasury ({(settle.data?.treasury ?? 0).toLocaleString()} gold). {fits.blurb}</p>
                  <p class="small en-note">Names must be written in English (Latin letters A-Z).</p>
                {:else}
                  <p class="small muted">An officer of your guild can found a {fits.name.toLowerCase()} here ({fits.cost.toLocaleString()} gold from the treasury).</p>
                {/if}
              {/if}
            {:else if works}
              <p class="small muted tuck">{worksMine
                ? `Your guild's works: safe ground, and members keep the ${Math.round(rules.rich * 100)}% chance of one more unit a find.`
                : `Safe ground under the guard of ${works.guild_name}. You may gather here, but ${Math.round(rules.tithe * 100)}% of the ore, logs or herbs you find goes to their works.`}</p>
            {/if}
          </div>
        {/if}
        <div class="row-card stack">
          <div class="spread"><strong>{gi.icon} {gi.name} · tier {tier}</strong>
            <span class="small muted">Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}</span></div>
          <p class="small muted tuck">Gives {gi.gives} of tier {tier} (lands of level {TIER_LEVELS[tier - 1]}). A {gi.tool} of tier {tier} or better gives a fair chance; any tool, or none, may still be tried.</p>
          {#if here && g}
            <p class="small">With <strong>{g.tool.name}</strong>{g.tool.tier > 0 && !g.tool.right ? ' (the wrong tool)' : ''}:
              <strong class:bad={g.chance < 0.3} class:good={g.chance >= 0.6}>{Math.round(g.chance * 100)}%</strong> a try, {g.secs} s each.
              <span class="muted">{PROF_LABEL[GATHER_PROF[z.gather]]} {profLevel(me.profs?.[GATHER_PROF[z.gather]])}.</span></p>
            {#if g.base_secs != null}
              <ul class="gfacts small">
                <li><span class="muted">Speed</span> {g.base_secs} s ÷ {(1 + (g.speed_prof ?? 0) + (g.speed_tool ?? 0)).toFixed(2)}
                  <span class="muted">(skill +{Math.round((g.speed_prof ?? 0) * 100)}%, tool +{Math.round((g.speed_tool ?? 0) * 100)}%)</span></li>
                <li><span class="muted">Haul</span> about {g.yield_avg} a find{#if g.extra_chance}&nbsp;<span class="muted">(tool: {Math.round(g.extra_chance * 100)}% for one more)</span>{/if}{#if g.gem_chance} <span class="muted">· gem {Math.round(g.gem_chance * 100)}%</span>{/if}</li>
                <li><span class="muted">Rate</span> <strong>≈ {(g.per_hour ?? 0).toLocaleString()}</strong> an hour</li>
                {#if g.xp_find != null}<li><span class="muted">Skill</span> {g.xp_find} XP a find{#if g.xp_find <= 1 && (g.xp_cap ?? 100) < 100} <span class="muted">(this place teaches in full only up to {PROF_LABEL[GATHER_PROF[z.gather]]} {g.xp_cap}: move on to a higher tier)</span>{/if}</li>{/if}
              </ul>
            {/if}
          {/if}
          {#if here && c.action === 'gather'}
            {@const secs = Math.max(1, (endsAt - startedAt) / 1000)}
            <div class="spread"><span class="small">{c.gather_auto ? 'Auto-gathering' : 'Gathering'}{c.gather_left ? `, ${c.gather_left} more after this` : ''}…</span><span>{fmtDur(left)}</span></div>
            <div class="gbar"><i style:width="{Math.min(100, Math.max(0, 100 - (left / secs) * 100))}%"></i></div>
            {#if run && run.tries > 0}<p class="small muted">So far: {runHaul(run) || 'nothing yet'} · {run.hits} of {run.tries} tries found something{run.fights ? ` · ambushes ${run.fights}, won ${run.won ?? 0}` : ''}{run.tithe ? ` · the works kept ${run.tithe}` : ''}.</p>{/if}
            <ProfProgress prof={GATHER_PROF[z.gather]} gained={run?.xp ?? 0} />
            <div class="row"><button disabled={game.busy} onclick={gatherStop}>Stop</button></div>
            {#if c.gather_auto}<p class="small muted">Keeps going while you are away (the last 12 hours count) until the Resource Bag is full.</p>{/if}
          {:else}
            <div class="row">
              <button class="primary" disabled={busy || !here} onclick={() => gather(1)}>{gi.icon} Gather</button>
              <button disabled={busy || !here} onclick={() => gather(10)}>×10</button>
              <button disabled={busy || !here} onclick={() => gather(50)} title="Keeps going while you are away">×50</button>
              {#if !g || g.base_secs != null}
                <button disabled={busy || !here} onclick={() => gather(0)} title="Gathers until you stop or the Resource Bag is full, offline too">∞ Auto-Gather</button>
              {/if}
            </div>
            {#if here && run?.ended && run.zone === z.id && run.tries > 0}
              <p class="small muted">Last run: {runHaul(run) || 'nothing'} · {run.hits} of {run.tries} tries{run.why === 'full' ? ' · stopped: bag full' : run.why === 'ambush' ? ' · stopped: ambushed' : run.why === 'beaten' ? ' · stopped: beaten by an ambusher' : ''}{run.fights ? ` · ambushes ${run.fights}, won ${run.won ?? 0}` : ''}{run.tithe ? ` · the works kept ${run.tithe}` : ''}.</p>
            {/if}
          {/if}
        </div>
        {#if works && land}
          <SettlementInside id={works.id} {here} />
          <SettlementsPanel {land} only={works.id} />
        {/if}
        {#if site === 'wild' && roaming.length}
          <h3 class="roam">Roaming here</h3>
          {@render monsterList()}
          {#if here && liveHp() < 1}<p class="bad small">You are too wounded to fight. Your wounds close in a minute or two.</p>{/if}
        {/if}
      {:else}
        {#if dungeon}
          <div class="floors" role="tablist" aria-label="Floors">
            {#each floors as f, i (f.id)}
              {@const open = floorOpen(i + 1)}
              {@const g = guardianOf(f.id)}
              <button class:on={floorNo === i + 1} class:locked={!open} class:me={myFloor === i + 1} onclick={() => (floorPick = i + 1)}
                title="{trData(dungeon.floor_names[i] ?? '')} · Lv {f.min_level}+{open ? '' : ' · barred'}">
                {#if myFloor === i + 1}🧝{:else if !open}🔒{:else if g && (me.records[g.id]?.kills ?? 0) > 0}✓{/if} {i + 1}
              </button>
            {/each}
          </div>
          <div class="row-card stack floor-card">
            <div class="spread"><strong>Floor {floorNo} of {floors.length}: {trData(dungeon.floor_names[floorNo - 1] ?? '')}</strong><span class="small muted">Lv {z.min_level}+</span></div>
            <p class="small muted tuck">
              Everything on this floor pays <strong class="good">+{Math.round((dungeonMult(floorNo) - 1) * 100)}%</strong> XP and gold and drops loot that much more often.
              {#if floorNo < floors.length}Beat its guardian once to open the stair to floor {floorNo + 1} for good; the first win also opens a chest.
              {:else}This is the bottom. The first win over its guardian gives <strong class="epic">{(dungeon.relic && game.itemBrief[dungeon.relic]?.name) || 'the relic of this dungeon'}</strong>, which drops nowhere else.{/if}
              Lose a fight down here and you wake at the entrance.
            </p>
          </div>
        {/if}
        {#each mons as m (m.id)}
          {@const r = me.records[m.id]}
          {@const kills = r?.kills ?? 0}
          {@const qs = questsFor(m)}
          {@const wait = m.kind === 'boss' ? bossWait(m) : 0}
          <div class="mon" class:boss={m.kind === 'boss'} class:quest={qs.length > 0}>
            <span class="av" class:pic={!!mobArt(m.name)}>{#if mobArt(m.name)}<img src={artUrl(mobArt(m.name)!)} alt="" />{:else}{monsterIcon(m)}{/if}</span>
            <div class="grow">
              <div><strong class:epic={m.kind === 'boss'} class:bad={m.kind === 'aggressive'}>{#if qs.length}<span title="Counts toward a quest">📜 </span>{/if}{m.name}</strong> <span class="muted small">lv {m.level}{xpTag(m.level)}</span></div>
              <div class="small muted">
                {#if m.kind === 'aggressive'}Ambusher: it finds you, you can't hunt it
                {:else if m.kind === 'boss'}{dungeon ? 'Floor guardian' : 'Boss'}{m.phase2 ? ' · two health bars' : ''} · manual only{wait > 0 ? ` · back in ${U(wait, 'm')}` : ''}
                {:else if r?.fights || r?.kills}Kills {r.kills} · Lost {r.deaths}{kills < autoKills(m, game.zones) ? ` · auto at ${autoKills(m, game.zones)}` : ''}
                {:else}Never fought{/if}
                {#if m.kind !== 'aggressive'}<span class="tl" title="If you have not won by the end of turn {turnLimit(m.phase2 ? 2 : 1, 0, (m.traits ?? []).includes('hoarder'))}, the monster slinks away with no reward"> · ⏳ {turnLimit(m.phase2 ? 2 : 1, 0, (m.traits ?? []).includes('hoarder'))} turns</span>{/if}
                {#if m.pack && (m.pack_max ?? 0) > 0 && m.level >= 4 && m.kind !== 'boss' && !m.phase2}<span class="tl" title="Others of its kind from this place may join the fight (see its details)"> · 🐾 {(m.traits ?? []).includes('pack_leader') ? 'leads a pack' : 'pack'}</span>{/if}
              </div>
              {#each qs as q (q.id)}<div class="small qline">📜 {q.title} · {q.progress}/{q.need}</div>{/each}
            </div>
            <div class="acts">
              {#if m.kind !== 'aggressive'}
                <button class="primary" disabled={!here || busy || wait > 0 || liveHp() < 1} onclick={() => fight(m)} title={here ? '' : 'Walk here first'}>⚔ {m.kind === 'boss' ? 'Challenge' : 'Fight'}</button>
                {#if leadsParty}<button class="together" disabled={!here || busy || wait > 0 || liveHp() < 1 || alliesHere === 0} onclick={() => partyFight(m.id)} title={alliesHere ? `You and ${alliesHere} more` : 'Nobody in your party is here and free'}>👥</button>{/if}
                {#if leadsParty && m.kind === 'normal'}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy || alliesHere === 0} onclick={() => (gsetup = m)} title={alliesHere ? `Group Auto-Battle: you and ${alliesHere} more fight it on repeat` : 'Nobody in your party is here and free'}>👥⟳</button>{/if}
                {#if m.kind === 'normal'}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy} onclick={() => (setup = m)}>⟳ {kills >= autoKills(m, game.zones) ? 'Auto' : `${kills}/${autoKills(m, game.zones)}`}</button>{/if}
              {/if}
              <button class="info" onclick={() => (info = m)} aria-label="Info about {m.name}">ⓘ</button>
            </div>
          </div>
        {/each}
        {#if !mons.length}<p class="small muted">Nothing to hunt here.</p>{/if}
        {#if here && liveHp() < 1}<p class="bad small">You are too wounded to fight. Your wounds close in a minute or two.</p>{/if}
      {/if}
    {:else if tab === 'people'}
      <PeopleHere {people} />
    {:else if tab === 'here'}
      {#if helpCalls.length}
        <div class="help stack">
          <h3>Fights here</h3>
          {#each helpCalls as h (h.id)}
            <div class="call" class:mine={h.mine}>
              <div class="grow">
                <strong>{h.monster}</strong> <span class="muted small">lv {h.level}{h.kind === 'boss' ? ' · boss' : ''}</span>
                <div class="small muted">{h.mine ? 'Your fight' : `${h.by ?? 'Someone'} calls for help`} · {h.heroes.join(', ')} ({h.heroes.length}/4)</div>
                <div class="hpbar" title="{h.hp} / {h.max_hp} HP"><span style="width:{Math.max(2, Math.round((100 * h.hp) / Math.max(1, h.max_hp)))}%"></span></div>
              </div>
              {#if !h.mine}
                <button class="primary small" disabled={busy || !!me.battle || h.heroes.length >= 4 || liveHp() < 1} onclick={() => joinFight(h.id)}
                  title="Join the fight. The monster grows (+75% HP per hero); everyone gets full XP and 75% gold.">⚔ Join fight</button>
              {/if}
            </div>
          {/each}
        </div>
      {/if}
      <HeroesHere />
    {:else if tab === 'ground'}
      <Ground />
    {:else}
      <ul class="log">{#each me.log.slice(0, 30) as l (l.id)}<li class={l.kind}>{l.body}</li>{/each}</ul>
      <h3>Battle history</h3>
      {#each history as b (b.id)}
        <div class="hist">
          <button class="link" onclick={() => (openId = openId === b.id ? null : b.id)}>
            <span class={b.status === 'won' ? 'good' : b.status === 'lost' ? 'bad' : 'muted'}>{b.status === 'won' ? 'Won' : b.status === 'lost' ? 'Lost' : 'Ended'}</span>
            vs {b.monster_name} · {b.turn} turns{b.mode === 'auto' ? ' · auto' : ''}{b.ambush ? ' · ambush' : ''}
            <span class="muted small">· {b.ended_at ? ago(b.ended_at) : ''}</span>
          </button>
          {#if openId === b.id}<BattleLog lines={b.log} />{/if}
        </div>
      {/each}
    {/if}
    </Safe>
  </div>
</div>

{#if setup}<AutoSetup monster={setup} onclose={() => (setup = null)} />{/if}
{#if gsetup}<GroupAutoSetup monster={gsetup} onclose={() => (gsetup = null)} />{/if}
{#if info}
  {@const m = info}
  <MonsterInfo monster={m} onclose={() => (info = null)}
    onfight={here && m.kind !== 'aggressive' && !busy ? () => fight(m) : undefined}
    onauto={here && m.kind === 'normal' && !busy ? () => { info = null; setup = m; } : undefined} />
{/if}

<style>
  .area-panel { display: flex; flex-direction: column; min-height: 0; height: 100%; }
  .ph { padding: 0.8rem 0.9rem 0; }
  .top h2 { margin: 0; font-size: 1.3rem; }
  .where { margin: 0.45rem 0 0.2rem; display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  .chip { border: 1px solid #4b6b3c; border-radius: 999px; padding: 1px 9px; font-size: max(0.75rem, var(--fs-min)); }
  /* v0.26.2: on wide screens the tabs wrap to a second row instead of hiding Journal behind a scroll bar. */
  .tabs { display: flex; flex-wrap: wrap; gap: 2px; margin-top: 0.5rem; border-bottom: 1px solid var(--line); }
  .phone .tabs { flex-wrap: nowrap; overflow-x: auto; }
  .tabs button { background: none; border: none; border-bottom: 2px solid transparent; border-radius: 0; padding: 0.45rem 0.6rem; color: var(--muted); white-space: nowrap; }
  .tabs button :global(.small) { margin-left: 0.3rem; }
  .tabs button.on { color: var(--accent); border-color: var(--accent); }
  .qdot { display: inline-grid; place-items: center; width: 1rem; height: 1rem; margin-left: 0.3rem; border-radius: 50%; background: var(--accent); color: #1a1408; font-size: max(0.7rem, var(--fs-min)); font-weight: 800; }
  .tabs button:disabled { opacity: 0.4; }
  .gcount { display: inline-grid; place-items: center; min-width: 1.1rem; height: 1.1rem; padding: 0 0.25rem; margin-left: 0.3rem; border-radius: 0.55rem; background: var(--accent); color: #1a1408; font-weight: 800; }
  .pb { padding: 0.6rem 0.7rem 0.9rem; overflow-y: auto; flex: 1; min-height: 0; overscroll-behavior: contain; }
  .gfacts { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.15rem; }
  .gfacts li > .muted:first-child { display: inline-block; min-width: 3.4rem; }
  .gbar { height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .gbar i { display: block; height: 100%; background: var(--accent); transition: width 1s linear; }
  .mon { display: flex; align-items: center; gap: 0.5rem; border: 1px solid var(--line); background: var(--panel-2); border-radius: 10px; padding: 0.45rem 0.5rem; flex-wrap: wrap; }
  .mon .grow { min-width: 8.5rem; }
  .mon.boss { border-color: #6b4a20; }
  .mon.quest { box-shadow: inset 3px 0 0 var(--accent); }
  .av.pic { overflow: hidden; }
  .av img { width: 100%; height: 100%; object-fit: cover; display: block; }
  .av { width: 36px; height: 36px; border-radius: 9px; background: #141210; border: 1px solid var(--line); display: grid; place-items: center; font-size: 19px; flex: none; }
  .grow { flex: 1; min-width: 0; }
  .acts { display: flex; gap: 0.3rem; flex: none; margin-left: auto; }
  .acts button { padding: 0.35rem 0.55rem; font-size: 0.85rem; }
  .acts .auto { border-color: #5b7d47; color: #b8e0a0; }
  .acts .auto.locked { border-color: var(--line); color: var(--muted); }
  .qline { color: var(--accent); }
  .floors { display: flex; gap: 0.3rem; flex-wrap: wrap; }
  .floors button { min-width: 2.6rem; padding: 0.35rem 0.5rem; font-size: 0.9rem; }
  .floors button.on { border-color: var(--accent); color: var(--accent); }
  .floors button.locked { color: var(--muted); border-style: dashed; }
  .floors button.me { border-color: #5b7d47; }
  .floor-card p { margin: 0; }
  .row-card { border: 1px solid var(--line); background: var(--panel-2); border-radius: 10px; padding: 0.6rem; }
  .site.wild { border-color: #7a3524; }
  .site.safe { border-color: #4b6b3c; }
  .site.cleared, .site.enterprise { border-color: #6b5a2a; }
  .site input { flex: 1; min-width: 8rem; }
  .roam { margin: 0.3rem 0 0; font-size: 0.95rem; }
  .log { list-style: none; padding: 0; margin: 0; font-size: 0.85rem; }
  .log li { padding: 0.2rem 0; border-bottom: 1px solid #2e2922; }
  .log li.loss { color: var(--bad); }
  .log li.loot { color: var(--rare); }
  .log li.level, .log li.boss { color: var(--accent); }
  .hist { padding: 0.2rem 0; }
  .blist { margin: 0.2rem 0 0 1.1rem; padding: 0; font-size: 0.9rem; }
  .phone .ph { padding: 0.1rem 0.8rem 0; }
  /* v0.22.17: phones. The description is one line until tapped; a monster is a card with its buttons on a row of their own. */
  .phone .top h2 { font-size: 1.25rem; }
  .phone .where { margin: 0.3rem 0 0; }
  .phone .chip { font-size: 0.8rem; padding: 2px 10px; }
  .phone .tabs { margin-top: 0.35rem; gap: 0; scrollbar-width: none; }
  .phone .tabs::-webkit-scrollbar { display: none; }
  .phone .tabs button { padding: 0.5rem 0.7rem; font-size: 0.95rem; min-height: 2.6rem; }
  .phone .pb { padding: 0.6rem 0.6rem 1rem; }
  .phone .mon { display: grid; grid-template-columns: auto minmax(0, 1fr); align-items: center; gap: 0.5rem 0.6rem; padding: 0.6rem; border-radius: 12px; }
  .phone .mon .grow { min-width: 0; }
  .phone .mon .grow > div:first-child { font-size: 1.02rem; }
  .phone .av { width: 42px; height: 42px; font-size: 22px; }
  .phone .acts { grid-column: 1 / -1; margin: 0; gap: 0.4rem; }
  .phone .acts button { min-height: 2.7rem; padding: 0.4rem 0.8rem; font-size: 0.95rem; }
  .phone .acts .primary { flex: 1; }
  .phone .acts .auto { min-width: 5.2rem; }
  .phone .acts .info { min-width: 2.9rem; font-size: 1.1rem; }
  @media (max-width: 420px) { .acts button { padding: 0.35rem 0.45rem; } }
  .sos { margin-left: 0.3rem; color: #e8735a; font-size: 0.8em; }
  .help h3 { margin: 0; }
  .call { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0.6rem; border: 1px solid #a8452f; border-radius: 8px; background: rgba(168, 69, 47, 0.12); }
  .call.mine { border-color: var(--line, #444); background: transparent; }
  .call .grow { flex: 1; min-width: 0; }
  .hpbar { height: 5px; background: rgba(255, 255, 255, 0.08); border-radius: 3px; margin-top: 0.3rem; overflow: hidden; }
  .hpbar span { display: block; height: 100%; background: #b8433a; }
  .sub { display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
</style>
