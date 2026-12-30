<script lang="ts">
  import { untrack } from 'svelte';
  import { tabKeys } from '../lib/tabkeys';
  import { lazy } from '../lib/lazy';
  import Metal from './Metal.svelte';
  import Fold from './Fold.svelte';
  const TradePost = lazy('TradePost');
  const BoardList = lazy('BoardList');
  const Wanted = lazy('Wanted');
  import { TRADE_SIZE } from '../lib/trade';
  // v0.12.6: the panel of one area on the unified map (beside the map on wide screens, a sheet under it
  // on phones): its monsters with Fight / Auto-Battle / Info, gathering, the city, who is here, what
  // lies on the ground, and your journal.
  import { __t, U, fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import Info from './Info.svelte';
  import Journal from './Journal.svelte';
  import NavIcon from './NavIcon.svelte';
  import Tabs from './Tabs.svelte';
  import { artSlug, artUrl, dungeonArt } from '../lib/art';
  import { isGiant } from '../lib/giants';
  import { beatOpen } from '../lib/beat';
  import { game, gather, gatherStop, heroHp, liveHp, loadBattles, partyFight, planWalk, serverNow, startFight, stopWalk, withMe } from '../lib/game.svelte';
  import {
    autoKills, BOSS_COOLDOWN_MIN, DUNGEON_KIND, PARTY_MAX, GATHER_INFO, dungeonMult, GATHER_PROF, PROF_LABEL, TIER_LEVELS, isleMul, mountMul, profLevel, xpGap, type GatherRun,
    tierName, type Battle, type Monster, type Zone,
  } from '../lib/types';
  import { lampOf, sky, wardLeft, weatherIn } from '../lib/clime.svelte';
  import { HEART_WEATHER, heartName, heartOfLand } from '../lib/hearts';
  import { city, DISTRICTS, districtOf, loadCity, questsFor, sellsAt, spotArt, standsAt } from '../lib/city.svelte';
  import SellTag from './SellTag.svelte';
  import { mobArt, monsterIcon, monstersByZone, shortestPath, type Area } from '../lib/areas';
  import { planStart, walkPlan } from '../lib/walkplan.svelte';
  import { joinFight, social, watchNearby } from '../lib/social.svelte';
  const AutoSetup = lazy('AutoSetup');
  const GroupAutoSetup = lazy('GroupAutoSetup');
  import Leaves from './Leaves.svelte';
  import { num } from '../lib/num';
  const MonsterInfo = lazy('MonsterInfo');
  import HeroesHere from './HeroesHere.svelte';
  import NextStep from './NextStep.svelte';
  import { atTarget, fair, firstVillageTab, hasVillageBoard, nextStep } from '../lib/nextstep.svelte';
  import { heldBy } from '../lib/held';
  import { goldFight } from '../lib/placeview';
  import Why from './Why.svelte';
  import Ground from './Ground.svelte';
  import { ground, loadGround } from '../lib/ground.svelte';
  import { onPulse } from '../lib/pulse';
  import Party from './Party.svelte';
  import { screen } from '../lib/screen.svelte';
  const City = lazy('City');
  import PeopleHere from './PeopleHere.svelte';
  import { SEA_KIND, ships, waterOf } from '../lib/ships.svelte';
  const SeaPanel = lazy('SeaPanel');
  import LampCard from './LampCard.svelte';
  import SeaShore from './SeaShore.svelte';
  import Safe from './Safe.svelte';
  import { peopleIn } from '../lib/townsfolk.svelte';
  import BattleLog from './BattleLog.svelte';
  const SettlementInside = lazy('SettlementInside');
  import { guild } from '../lib/guild.svelte';
  import { buildIn, loadSettlements, settle, settlementsIn } from '../lib/settlement.svelte';
  import { SITE_LABEL, siteClear, siteCleared, siteFound, siteRules, siteState, siteType, siteWorks } from '../lib/sites.svelte';

  let { area, onclose, phone = false, room = false, onpick }: { area: Area; onclose?: () => void; phone?: boolean; /** v0.42.1: the panel has most of the window (a building on a PC) */ room?: boolean; onpick?: (key: string) => void } = $props();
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
  // v0.34.2: another place or building starts at its top, not where the last one was scrolled to.
  let body = $state<HTMLDivElement | null>(null);
  const huntHere = $derived(!z.city && area.type !== 'gather' && mons.length > 0);
  const spotKey = $derived(`${z.id}|${here ? c.city_spot : ''}`);
  // v0.40.3: inside a building on a phone what you came for is on the screen: the painting moves up as far as the building needs, and no further.
  const told = $derived(!!nextStep());
  $effect(() => {
    void spotKey;
    void told;   // the first step comes a moment after the hero
    const el = body;
    if (!el) return;
    el.scrollTo({ top: 0 });
    // v0.40.9: the same where monsters are: the first of them with its Fight button, and above it the rest of the painting.
    // v0.43.5: the step card stands under the scroll (the foot of the panel). In the building it is about, the counter goes to the top.
    const hunt = huntHere;
    if (!screen.phone || !here || c.action) return;
    let top = 0;
    const show = () => {
      const first = (hunt && el.querySelector('.mon.next')) || el.querySelector(hunt ? '.mon' : '.strip');
      if (!first || Math.abs(el.scrollTop - top) > 2) return;   // the player scrolls by hand
      const box = el.getBoundingClientRect(), at = (e: Element) => e.getBoundingClientRect().top - box.top + el.scrollTop;
      const end = at(first) + first.getBoundingClientRect().height, target = nextStep()?.target;
      const low = !hunt ? end - box.height * (target && atTarget(target) ? 0 : 0.45) : end + 8 - box.height;
      el.scrollTo({ top: Math.max(0, Math.min(at(first) - 8, low)) });
      top = el.scrollTop;
    };
    const waits = [60, 400, 1000].map((ms) => setTimeout(show, ms));   // the picture, the sheet that grows and the shop itself come one after the other
    return () => waits.forEach(clearTimeout);
  });
  const mySpot = $derived(here && area.district ? city.spots.find((sp) => sp.id === standsAt()) : undefined);
  const inDistrict = $derived(here && (!area.district || (!!mySpot && districtOf(mySpot) === area.district)));
  const land = $derived(game.regions.find((r) => r.id === area.land));
  // v0.28.1: the most specific painting there is: this place's own, else its land's, else its terrain's.
  // v0.28.9: a guild building shows the painting of its type first.
  const landArt = $derived.by(() => {
    const sid = area.type === 'settlement' ? area.settlement : works?.id;
    const st = sid != null ? settle.data?.settlements.find((x) => x.id === sid)?.type : undefined;
    return [st ? `settlement-${st}` : '', `place-${artSlug(z.name)}`, ...(floors.length ? dungeonArt(dungeon?.kind) : []), land ? `land-${artSlug(land.name)}` : ''].find((k) => k && artUrl(k)) ?? `terrain-${land?.terrain ?? 'meadow'}`;
  });
  // v0.34.0: inside a city the head names the building you stand in.
  const building = $derived(inDistrict && mySpot && mySpot.kind !== 'gate' && c.action !== 'walk' ? mySpot : null);
  /**
   * v0.42.1: the one painting of this panel, on a PC small beside the name, on a phone above what the place offers: the building you stand in, else the
   * quarter, else the city; out in the land the place itself.
   */
  const pic = $derived.by(() => {
    if (area.type === 'sea') return null;
    if (!z.city) return artUrl(landArt) ? landArt : null;
    const own = `city-${artSlug(z.name)}`, quarter = area.district && area.district !== 'square' ? `district-${area.district}` : '';
    return [inDistrict && mySpot && c.action !== 'walk' ? (spotArt(mySpot) ?? '') : '', quarter, own, 'district-square', landArt].find((k) => k && artUrl(k)) ?? null;
  });
  const about = $derived(building?.blurb ? building.blurb : area.type === 'city' ? (DISTRICTS.find((d) => d.id === area.district)?.blurb ?? '') : dungeon ? dungeon.description : (z.description ?? ''));
  const myLand = $derived(game.zones.find((x) => x.id === c.location)?.region);
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  const travelMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount) * isleMul(c.side, area.land));
  // v0.17.0: the whole shortest walk, followed stop after stop without clicking each one.
  const inLand = $derived(new Set(game.zones.filter((x) => x.region === area.land).map((x) => x.id)));
  const path = $derived(
    here || myLand !== area.land ? null : shortestPath(c.location, z.id, game.paths, (id) => inLand.has(id)),
  );
  const pathSecs = $derived(path ? Math.max(10 * path.zones.length, Math.round(path.total * travelMul)) : 0);
  const viaNames = $derived(path ? path.zones.slice(0, -1).map((id) => game.zones.find((x) => x.id === id)?.name ?? id) : []);
  const walkingHere = $derived(c.action === 'travel' && (c.action_zone === z.id || (c.walk_route ?? []).at(-1) === z.id));

  type Tab = 'main' | 'board' | 'fish' | 'people' | 'here' | 'ground' | 'journal';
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
  // Every village has the board of a city. It comes first while there is something to take or to hand in there.
  const village = $derived(area.type === 'village');
  const board = $derived(here && hasVillageBoard(z));
  const known = $derived(!!city.state);
  const boardReady = $derived(board && (city.state?.quests ?? []).some((q) => q.npc === 'board' && q.status === 'ready'));
  let tab = $state<Tab>('main');
  let atPlace = '';
  $effect(() => {
    const came = !!atPlace && atPlace === placeKey;   // the hero walked in while this place was open: whoever reads another tab stays on it
    const first = village && board && known;
    atPlace = placeKey;
    untrack(() => { if (!came || (first && tab === 'main')) tab = first ? firstVillageTab() : 'main'; });
  });

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const dark = $derived(land?.continent === 'sunless' && !z.dungeon && !lampOf(z.region, now));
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
  // v0.36.1: beyond the hearth-light the night wears a worker down, at home or away. Say so before it happens.
  const nightNote = $derived.by(() => {
    const k = sky();
    if (!k || k.underground || !(k.gloom ?? 0)) return null;
    if (!k.night && k.lamp) return k.pitched ? null : { now: false, text: __t('While the lamp of this land burns, the dark takes nothing. When it goes out, the dark wears you down here, also while you are away: you keep what you gathered and wake up by the nearest hearth.') };
    if (!k.night) return k.pitched ? null : { now: false, text: __t('After nightfall the dark wears you down here, also while you are away. When it takes the last of your strength, the work ends: you keep what you gathered and wake up by the nearest hearth.') };
    // k.tick already counts the half that work and a camp fire take off. For an idle hero away from a fire it is the full bite, so the half is taken here to show what working costs.
    // Only a pitched camp also heals (guide: "Camp fire and torch").
    const working = c.action === 'gather', hp = heroHp(now), burns = k.camp || k.pitched || working;
    const bite = (k.tick ?? 0) * (burns ? 1 : 0.5) * hp.max, net = bite / 5 - ((k.regen ?? 0) * hp.max) / 120;
    if (bite <= 0 || net <= 0) return null;
    const lasts = wardLeft(now) + hp.hp / net;
    const args = [Math.max(1, Math.round(bite)).toLocaleString(), fmtDur(Math.max(60, Math.round(lasts / 60) * 60))];
    return { now: true, text: working
      ? __t('The dark takes {0} HP every 5 seconds here while you work. In about {1} it takes the last of your strength and the work ends: you keep what you gathered and wake up by the nearest hearth. A town\'s own works are safe at any hour.', args)
      : __t('If you work here now, the dark takes {0} HP every 5 seconds. After about {1} it takes the last of your strength and the work ends: you keep what you gathered and wake up by the nearest hearth. A town\'s own works are safe at any hour.', args) };
  });
  function runHaul(r: GatherRun): string {
    return Object.entries(r.res ?? {}).map(([id, n]) => `${n.toLocaleString()} × ${game.resources[id]?.name ?? id}`).join(', ');
  }

  function xpTag(level: number) {
    const g = xpGap(c.level, level);
    if (g === 1) return '';
    return g < 1 ? __t(' · {0}% XP', [g < 0.1 ? (g * 100).toFixed(1) : Math.round(g * 100)]) : __t(' · +{0}% XP', [Math.round((g - 1) * 100)]);
  }
  function bossWait(m: Monster): number {
    const last = me.records[m.id]?.last_win_at;
    if (!last) return 0;
    return Math.max(0, Math.ceil((new Date(last).getTime() + BOSS_COOLDOWN_MIN * 60_000 - now) / 60_000));
  }
  const pty = $derived(game.party?.party ?? null);
  const leadsParty = $derived(!!pty && pty.leader_id === c.id);
  const alliesHere = $derived(withMe());
  const danger = $derived(z.min_level > c.level + 2);
  const hereCount = $derived(here ? (social.data?.here_n ?? social.data?.here?.length ?? 0) : 0);
  const helpCalls = $derived(here ? (social.data?.help ?? []) : []);
  const helpOpen = $derived(helpCalls.filter((h) => !h.mine).length);
  $effect(() => {
    if (here) return watchNearby();
  });

  /** v0.42.1: why nothing can begin here right now. Said once over a list and tied to its buttons, because it counts for every row. */
  const held = $derived(!here ? __t('Walk here first.') : heldBy() ?? (heroHp(now).hp < 1 ? __t('You are too wounded to fight. Your wounds close in a minute or two.') : null));
  const heldId = $props.id();
  /** The monster of the step card, when it is one of these. */
  const stepMon = $derived.by(() => { const id = here ? nextStep()?.act?.fight : undefined; return mons.find((m) => m.id === id)?.id; });
  /** The one gold button among the monsters: at the one of the step card, at one a task of yours asks for, else at the one that is a fair fight for your level. */
  const gold = $derived.by(() => !here ? null : goldFight(area.type === 'gather' ? roaming : mons, c.level,
    { ready: (m) => !(m.kind === 'boss' && bossWait(m) > 0), asked: (m) => stepMon ? m.id === stepMon : questsFor(m).length > 0, best: fair }));
  let setup = $state<Monster | null>(null);
  let gsetup = $state<Monster | null>(null);
  let info = $state<Monster | null>(null);
  const fight = (m: Monster) => { info = null; void (isGiant(m) ? partyFight(m.id) : startFight(m.id)); };

  let history = $state<Battle[]>([]);
  let openId = $state<number | null>(null);
  $effect(() => { if (tab === 'journal') void loadBattles().then((b) => (history = b)); });
  // v0.25.1: what lies on the ground here is loaded while you stand here (also after each fight, since a drop
  // that does not fit a full bag lands there), so the Ground tab can show how many.
  // v0.31.1: no timer of its own any more. The heartbeat's ground stamp says when something was dropped or
  // picked up here (also by others), and the effect is keyed on the values, not on the state object, so it
  // no longer reloads after every sync.
  // v0.41.6: nor after every fight: what a full bag left here changes the stamp too.
  const groundKey = $derived(c.location);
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
  // v0.37.6: the heart of this land, and whether its weather is here.
  const heart = $derived(z.gather ? heartOfLand(game.regions.find((r) => r.id === z.region)?.terrain) : null);
  const heartHot = $derived(!!heart && !!z.region && !z.dungeon && heart.weather.includes((z.id === c.location ? sky()?.weather : null) ?? weatherIn(z.region)));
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
  const mainLabel = $derived(area.type === 'sea' ? 'Ship' : area.type === 'settlement' ? 'Inside' : area.type === 'city' ? 'Buildings' : area.type === 'gather' ? 'Gather' : area.type === 'dungeon' ? `Floor ${floorNo}` : village ? 'Trade' : 'Monsters');
</script>

{#snippet monsterList(list: Monster[])}
{#if held && list.some((m) => m.kind !== 'aggressive')}<p class="small muted held" id={heldId}>{held}</p>
{:else if pty && !leadsParty && list.some(isGiant)}<p class="small muted held" id={heldId}>Only the leader of your party starts a fight with a giant.</p>
{:else if list.length && leadsParty && !alliesHere}<p class="small muted held">Nobody in your party is here and free, so you fight alone.</p>{/if}
{#each list as m (m.id)}
  {@const r = me.records[m.id]}
  {@const kills = r?.kills ?? 0}
  {@const qs = questsFor(m)}
  {@const wait = m.kind === 'boss' ? bossWait(m) : 0}
  <div class="mon" class:boss={m.kind === 'boss'} class:quest={qs.length > 0} class:next={m.id === stepMon}>
    <!-- The portrait and the name open everything about the monster. -->
    <button class="who" onclick={() => (info = m)} title="About {m.name}">
      <span class="av" class:pic={!!mobArt(m.name)}>{#if mobArt(m.name)}<img src={artUrl(mobArt(m.name)!)} alt="" />{:else}{monsterIcon(m)}{/if}</span>
      <span class="grow">
        <span class="mn"><strong class:epic={m.kind === 'boss'} class:bad={m.kind === 'aggressive'}>{m.name}</strong></span>
        <span class="small muted">lv {m.level}{xpTag(m.level)}
          {#if isGiant(m)}· <span class="gi">🦴 {__t('giant')}</span>{' '}{/if}{#if m.kind === 'aggressive'}· <span title="It finds you, you can't hunt it">ambusher</span>
          {:else if m.kind === 'boss'}· {dungeon ? 'Floor guardian' : 'Boss'}{m.phase2 ? ' · two health bars' : ''}{wait > 0 ? ` · back in ${U(wait, 'm')}` : ''}
          {:else if r?.fights || r?.kills}· Kills {r.kills} · Lost {r.deaths}{/if}</span>
        <Leaves monster={m} />
        {#each qs as q (q.id)}<span class="small qline">📜 {q.title} · {q.progress}/{q.need}</span>{/each}
      </span>
    </button>
    <div class="acts">
      {#if m.kind !== 'aggressive'}
        {#if isGiant(m)}
        <!-- v0.38.2: a giant is always fought the party way, also by a hero who came alone. -->
        <button class:primary={gold === m.id} disabled={!here || busy || wait > 0 || liveHp() < 1 || (!!pty && !leadsParty)} onclick={() => fight(m)} aria-describedby={held || (pty && !leadsParty) ? heldId : undefined}
          title={pty && !leadsParty ? __t('Only the leader of your party starts the fight') : alliesHere ? undefined : __t('It fights as if three heroes had come. You are alone.')}>{#if alliesHere}👥 Fight together: {alliesHere + 1}{:else}⚔ {m.kind === 'boss' ? 'Challenge' : 'Fight'}{/if}</button>
        {:else}
        <!-- v0.42.5: the party stands together: its fight comes first and is the gold one. -->
        {#if alliesHere}<button class:primary={gold === m.id} disabled={!here || busy || wait > 0 || liveHp() < 1} onclick={() => partyFight(m.id)} aria-describedby={held ? heldId : undefined}>👥 Fight together: {alliesHere + 1}</button>{/if}
        <button class:primary={gold === m.id && !alliesHere} disabled={!here || busy || wait > 0 || liveHp() < 1} onclick={() => fight(m)} aria-describedby={held ? heldId : undefined}>⚔ {m.kind === 'boss' ? 'Challenge' : 'Fight'}</button>
        {/if}
        {#if alliesHere && m.kind === 'normal'}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy} onclick={() => (gsetup = m)} title="Group Auto-Battle: you and {alliesHere} more fight it on repeat">👥⟳ Group Auto</button>{/if}
        {#if m.kind === 'normal' && !isGiant(m)}<button class="auto" class:locked={kills < autoKills(m, game.zones)} disabled={!here || busy} onclick={() => (setup = m)} title={kills >= autoKills(m, game.zones) ? 'Auto-Battle: fight it on repeat' : `Auto-Battle opens after ${autoKills(m, game.zones)} kills`}>⟳ {kills >= autoKills(m, game.zones) ? 'Auto' : `${kills}/${autoKills(m, game.zones)}`}</button>{/if}
      {/if}
    </div>
  </div>
{/each}
{/snippet}

<!-- Gathering at this place (v0.37.2: also fishing at sea). -->
{#snippet gatherCard(kind: NonNullable<Zone['gather']>)}
        {@const gi = GATHER_INFO[kind]}
        {@const g = me.gather}
        {@const tier = z.gather_tier ?? 1}
        <div class="row-card stack">
          <div class="spread"><strong>{gi.icon} {gi.name} <Metal t={tier} /><Info>Gives {gi.gives} of the {tierName(tier)} tier (lands of level {TIER_LEVELS[tier - 1]}). A {gi.tool} of the same tier or better gives a fair chance; any tool, or none, may still be tried.</Info></strong>
            <span class="small muted">Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}</span></div>
          {#if here && g}
            <p class="small">With <strong>{g.tool.name}</strong>{g.tool.tier > 0 && !g.tool.right ? ' (the wrong tool)' : ''}:
              <strong class:bad={g.chance < 0.3} class:good={g.chance >= 0.6}>{Math.round(g.chance * 100)}%</strong> a try, {g.secs} s each{#if g.per_hour}, <strong>≈ {g.per_hour.toLocaleString()}</strong> an hour{/if}.
              <span class="muted">{PROF_LABEL[GATHER_PROF[kind]]} {profLevel(me.profs?.[GATHER_PROF[kind]])}.</span></p>
            {#if g.base_secs != null}
              <Fold id="gather" title="Speed, haul and skill" plain>
              <ul class="gfacts small">
                <li><span class="muted">Speed</span> {g.base_secs} s ÷ {(1 + (g.speed_prof ?? 0) + (g.speed_tool ?? 0)).toFixed(2)}
                  <span class="muted">(skill +{Math.round((g.speed_prof ?? 0) * 100)}%, tool +{Math.round((g.speed_tool ?? 0) * 100)}%)</span></li>
                <li><span class="muted">Haul</span> about {g.yield_avg} a find{#if g.extra_chance}&nbsp;<span class="muted">(tool: {Math.round(g.extra_chance * 100)}% for one more)</span>{/if}{#if g.gem_chance}{' '}<span class="muted">· gem {Math.round(g.gem_chance * 100)}%</span>{/if}</li>
                {#if g.xp_find != null}<li><span class="muted">Skill</span> {g.xp_find} XP a find{#if g.xp_find <= 1 && (g.xp_cap ?? 100) < 100}{' '}<span class="muted">(this place teaches in full only up to {PROF_LABEL[GATHER_PROF[kind]]} {g.xp_cap}: move on to a higher tier)</span>{/if}</li>{/if}
              </ul>
              </Fold>
            {/if}
          {/if}
          {#if beatOpen(land?.beat, now)}<p class="small good">🫀 {__t('The ground has opened here: twice as much is found until the next beat of the heart.')}</p>{/if}
          {#if heart}<p class="small ht" style:--c={heart.color}><i aria-hidden="true"></i><span><strong>{heartName(heart)}</strong> <span class="muted">{heartHot ? __t('now and then, and twice as often in this weather') : __t('now and then, twice as often {0}', [HEART_WEATHER[heart.element]])}</span></span></p>{/if}
          {#if here && c.action === 'gather'}
            {@const secs = Math.max(1, (endsAt - startedAt) / 1000)}
            <div class="spread"><span class="small">{c.gather_auto ? 'Auto-gathering' : 'Gathering'}{c.gather_left ? `, ${c.gather_left} more after this` : ''}…</span><span>{fmtDur(left)}</span></div>
            <div class="gbar"><i style:transform="scaleX({Math.min(1, Math.max(0, 1 - left / secs))})"></i></div>
            {#if run && run.tries > 0}<p class="small muted">So far: {runHaul(run) || 'nothing yet'} · {run.hits} of {run.tries} tries found something{run.fights ? ` · ambushes ${run.fights}, won ${run.won ?? 0}` : ''}{run.tithe ? ` · the works kept ${run.tithe}` : ''}.</p>{/if}
            <ProfProgress prof={GATHER_PROF[kind]} gained={run?.xp ?? 0} />
            <div class="row"><button disabled={game.busy} onclick={gatherStop}>Stop</button></div>
            {#if c.gather_auto}<p class="small muted">Keeps going while you are away (the last 12 hours count) until the Resource Bag is full.</p>{/if}
            {#if nightNote}<p class="small" class:bad={nightNote.now} class:muted={!nightNote.now}>🌙 {nightNote.text}</p>{/if}
          {:else}
            <Why text={!here ? held : heldBy()}>{#snippet children(by)}<div class="row">
              <button class="primary" disabled={busy || !here} aria-describedby={by} onclick={() => gather(1)}>{gi.icon} Gather</button>
              <button disabled={busy || !here} aria-describedby={by} onclick={() => gather(10)}>×10</button>
              <button disabled={busy || !here} aria-describedby={by} onclick={() => gather(50)} title="Keeps going while you are away">×50</button>
              {#if !g || g.base_secs != null}
                <button disabled={busy || !here} aria-describedby={by} onclick={() => gather(0)} title="Gathers until you stop or the Resource Bag is full, offline too">∞ Auto-Gather</button>
              {/if}
            </div>{/snippet}</Why>
            {#if here && nightNote}<p class="small" class:bad={nightNote.now} class:muted={!nightNote.now}>🌙 {nightNote.text}</p>{/if}
            {#if here && run?.ended && run.zone === z.id && run.tries > 0}
              <p class="small muted">Last run: {runHaul(run) || 'nothing'} · {run.hits} of {run.tries} tries{run.why === 'full' ? ' · stopped: bag full' : run.why === 'ambush' ? ' · stopped: ambushed' : run.why === 'beaten' ? ' · stopped: beaten by an ambusher' : run.why === 'dark' ? ' · stopped: the dark took your strength' : ''}{run.fights ? ` · ambushes ${run.fights}, won ${run.won ?? 0}` : ''}{run.tithe ? ` · the works kept ${run.tithe}` : ''}.</p>
            {/if}
          {/if}
        </div>
{/snippet}

<div class="area-panel" class:phone class:room>
  <!-- v0.34.0: name and one short line; the long description is under ⓘ. In a city the name is the building you stand
       in, not its district. v0.42.1: on a PC the painting stands small beside the name, so what you came for begins at once. -->
  <div class="ph" class:pic={!phone && pic}>
    {#if !phone && pic}<div class="art-box" class:sunless={dark}><ArtSlot slot={pic} /></div>{/if}
    <div class="hd">
    <div class="top">
      <div class="tt">
        <h2>{#if building}{__t(building.name)}{:else}{area.type === 'lair' ? '☠ ' : dungeon ? `${DUNGEON_KIND[dungeon.kind]?.icon ?? ''} ` : ''}{area.name}{/if}{#if about}<Info>{about}</Info>{/if}</h2>
        <div class="small muted sub">
          {#if inDistrict}<span class="good" title="You are here">●</span>{' '}{/if}{#if area.settlement != null && area.district && onpick}{#if building}{area.name}{' · '}{/if}<button class="link small" onclick={() => onpick(z.id)}>{building ? '' : '‹ '}{z.name}</button>{:else if building}{area.name} · {z.name}{:else if area.type === 'sea'}{SEA_KIND[ships.waters?.get(waterOf(z.id) ?? -1)?.kind ?? 1]}{:else}{[area.type === 'city' ? z.name : land?.name, dungeon ? DUNGEON_KIND[dungeon.kind]?.name ?? 'Dungeon' : '', dungeon ? plural(dungeon.floors, 'floor', 'floors') : ''].filter(Boolean).join(' · ')}{#if area.type !== 'settlement' && area.type !== 'city'}{' '}· <span class:bad={danger}>Lv {area.level}+</span>{/if}{/if}
        </div>
      </div>
      {#if onclose}<button class="link small" onclick={onclose} aria-label="Close">✕</button>{/if}
    </div>
    {#if !inDistrict && area.type !== 'sea'}
    <div class="where">
      {#if here}
        <span class="small muted">Pick a building below to walk over.</span>
      {:else if myLand !== area.land}
        <span class="small muted">In another land. Travel there on the world map first.</span>
      {:else if walkingHere}
        <span class="small good">🚶 On your way{(c.walk_route?.length ?? 0) ? ` · ${c.walk_route!.length} more ${c.walk_route!.length === 1 ? 'stop' : 'stops'} after this one` : ''}…</span>
        {#if c.walk_route?.length}<button class="small" disabled={game.busy} onclick={stopWalk}>Stop at the next place</button>{/if}
      {:else if barred}
        <span class="small muted">🔒 The stair to this floor is barred. Beat {guardianOf(floors[floorNo - 2].id)?.name ?? 'the guardian'} on floor {floorNo - 1} first.</span>
      {:else if path && path.zones.length}
        <Why text={heldBy()}>{#snippet children(by)}<div class="row">
          <button class="primary small" disabled={busy} aria-describedby={by} onclick={() => planWalk(path.zones)}
            title={viaNames.length ? `Shortest way, via ${viaNames.join(', ')}` : ''}>
            🚶 Walk here · {fmtDur(pathSecs)}{viaNames.length ? ` · via ${viaNames.length === 1 ? viaNames[0] : `${viaNames.length} places`}` : ''}
          </button>
          {#if !walkPlan.on}<button class="small" disabled={busy} aria-describedby={by} onclick={() => planStart(z.id)} title="Pick the places to pass through on the map">🧭 Plan my own route</button>{/if}
        </div>{/snippet}</Why>
      {:else}
        <span class="small muted">No known path leads here from where you stand.</span>
      {/if}
    </div>
    {/if}
    {#if danger}<p class="small bad">⚠ Meant for level {z.min_level}+, and you are level {c.level}. You may go, at your own risk.</p>{/if}
    <!-- Tabs with nothing behind them are not shown: People when nobody here talks, Ground when nothing lies there. -->
    <Tabs label="This place" value={tab} onpick={(v) => (tab = v as Tab)} tabs={[
      ...(board && village ? [{ id: 'board', label: 'Board', dot: boardReady }] : []),
      { id: 'main', label: mainLabel, count: roaming.length || undefined },
      ...(board && !village ? [{ id: 'board', label: 'Board', dot: boardReady }] : []),
      ...(area.type === 'sea' && here && c.action !== 'sail' ? [{ id: 'fish', label: 'Fishing', dot: c.action === 'gather' }] : []),
      ...(people.length || tab === 'people' ? [{ id: 'people', label: 'People', count: people.length, dot: peopleWork, title: peopleWork ? 'Someone here has a quest for you' : 'People you can talk to here' }] : []),
      ...(here ? [{ id: 'here', label: helpOpen ? '🆘 Here now' : 'Here now', count: hereCount || undefined, title: helpOpen ? 'Someone here calls for help' : 'Heroes who stand here' }] : []),
      ...(here && (groundN || tab === 'ground') ? [{ id: 'ground', label: 'Ground', points: groundN, title: 'Items lying here: anyone in this place can pick them up' }] : []),
      { id: 'journal', label: 'Journal' },
    ]} />
    </div>
  </div>

  <div class="pb stack" bind:this={body}>
    {#if phone && pic && (!z.city || (here && tab === 'main'))}<div class:sunless={dark}><ArtSlot slot={pic} /></div>{/if}
    <Safe what="The place panel">
    {#if tab === 'main'}
      {#if here && land?.continent === 'sunless' && !z.city && !z.dungeon}<LampCard />{/if}
      {#if here && !me.battle}<Party brief onmore={() => (tab = 'here')} />{/if}
      {#if here && land && !z.city}<SeaShore />{/if}
      {#if here && holdsLand && officer && land && settlementsIn(land.id).length < (settle.data?.max_per_land ?? 0)}
        <!-- v0.40.6: the list of buildings stood only on the panel of the land. -->
        <div class="row"><button class="small" onclick={() => buildIn(land.id)}>🏗 Build in {land.name}</button></div>
      {/if}
      {#if area.type === 'sea'}<SeaPanel />
      {:else if area.type === 'settlement' && area.settlement != null}
        <SettlementInside id={area.settlement} {here} {onpick} />
        {#if !z.city && z.trade}
          {#if here}<TradePost />
          {:else}<p class="small muted"><SellTag what="goods" /> {TRADE_SIZE[z.trade] ?? 'Village'} trade post: anyone may trade here. Walk here to see its prices and trade.</p>{/if}
        {/if}
        {#if z.city}
          {@const quartered = city.spots.some((sp) => sp.city === z.id && districtOf(sp) !== 'square')}
          {#if here}<City area={quartered ? 'square' : undefined} />{:else}<p class="small muted">Walk into the city to use its shops, workshops and trainers{quartered ? '. Its quarters are marked inside the walls on the map' : ''}.</p>{/if}
        {/if}
      {:else if area.type === 'city'}
        {#if here}<City area={area.district} />
        {:else}
          <p class="small muted">Walk into the city to use its buildings{area.district ? ':' : '.'}</p>
          {#if area.district}
            <ul class="blist">{#each city.spots.filter((sp) => sp.city === z.id && districtOf(sp) === area.district) as sp (sp.id)}<li>{sp.name}{#if sellsAt(sp)}{' '}<SellTag what={sellsAt(sp)!} />{/if}</li>{/each}</ul>
          {/if}
        {/if}
      {:else if area.type === 'village'}
        {#if here}<TradePost />
        {:else}<p class="small muted"><SellTag what="goods" /> {TRADE_SIZE[z.trade ?? ''] ?? 'Village'} with a trade post and a Bounty board. Walk here to trade, and to take or hand in bounties.</p>{/if}
      {:else if area.type === 'gather' && z.gather}
        {#if site}
          <div class="row-card stack site {site}">
            <div class="spread"><strong>{SITE_LABEL[site].icon} {site === 'enterprise' && works ? `${works.name} · [${works.guild_tag}]` : SITE_LABEL[site].name}<Info>{#if site === 'wild'}Nobody holds this place. Something attacks about every {Math.round(rules.ambush_secs / 60)} minutes of work here: by hand you fight it yourself, on Auto-Gather your hero fights on instinct and a defeat ends the run. Untouched ground pays: {Math.round(rules.rich * 100)}% chance of one more unit a find.{#if !holdsLand}{' '}The guild that holds {land?.name ?? 'this land'} can clear the lair and found a {fits?.name.toLowerCase() ?? 'works'} here.{/if}{:else if site === 'safe'}Worked by the townsfolk and watched by the guard: no monsters, no ambushes, and no bonus for untouched ground.{:else if site === 'cleared'}{cleared?.by ?? 'Someone'} beat the brood: no monsters and no ambushes for now. If no works are founded here, they come back.{:else if works}{worksMine ? `Your guild's works: safe ground, and members keep the ${Math.round(rules.rich * 100)}% chance of one more unit a find.` : `Safe ground under the guard of ${works.guild_name}. You may gather here, but ${Math.round(rules.tithe * 100)}% of the ore, logs or herbs you find goes to their works.`}{/if}</Info></strong>
              {#if site === 'cleared' && cleared}<span class="small muted">monsters back in {U(hoursLeft(cleared.until), 'h')}</span>{/if}</div>
            {#if site === 'wild'}
              {#if holdsLand}
                <Why text={held}>{#snippet children(by)}<button class="primary" disabled={!here || busy || liveHp() < 1} aria-describedby={by} onclick={siteClear}>⚔ Clear the lair</button>{/snippet}</Why>
                <p class="small muted">A hard fight alone against its brood. Then an officer can found a {fits?.name.toLowerCase() ?? 'works'} here.</p>
              {/if}
            {:else if site === 'cleared'}
              {#if cleared && cleared.guild_id === myGuild && fits}
                {#if officer}
                  <div class="row">
                    <input type="text" bind:value={foundName} maxlength="48" placeholder="Name (optional)" aria-label="Name of the works" />
                    <Why text={!here ? held : heldBy() ?? ((settle.data?.treasury ?? 0) < fits.cost ? __t('The guild treasury is {0} gold short.', [num(fits.cost - (settle.data?.treasury ?? 0))]) : null)}>{#snippet children(by)}
                      <button class="primary" disabled={!here || busy || (settle.data?.treasury ?? 0) < fits.cost} aria-describedby={by} onclick={() => siteFound(foundName.trim())}>{fits.icon} Found a {fits.name.toLowerCase()} · {fits.cost.toLocaleString()} gold</button>{/snippet}</Why>
                  </div>
                  <p class="small muted">Paid from the guild treasury ({(settle.data?.treasury ?? 0).toLocaleString()} gold). {fits.blurb}</p>
                  <p class="small en-note">Names must be written in English (Latin letters A-Z).</p>
                {:else}
                  <p class="small muted">An officer of your guild can found a {fits.name.toLowerCase()} here ({fits.cost.toLocaleString()} gold from the treasury).</p>
                {/if}
              {/if}
            {/if}
          </div>
        {/if}
        {@render gatherCard(z.gather)}
        {#if works && land}
          <SettlementInside id={works.id} {here} />
        {/if}
        {#if site === 'wild' && roaming.length}
          <h3 class="roam">Roaming here</h3>
          {@render monsterList(roaming)}
        {/if}
      {:else}
        {#if dungeon}
          <div class="floors" role="tablist" aria-label="Floors" use:tabKeys>
            {#each floors as f, i (f.id)}
              {@const open = floorOpen(i + 1)}
              {@const g = guardianOf(f.id)}
              <button role="tab" aria-selected={floorNo === i + 1} class:on={floorNo === i + 1} class:locked={!open} class:me={myFloor === i + 1} onclick={() => (floorPick = i + 1)}
                title="{trData(dungeon.floor_names[i] ?? '')} · Lv {f.min_level}+{open ? '' : ' · barred'}">
                {#if myFloor === i + 1}🧝{:else if !open}🔒{:else if g && (me.records[g.id]?.kills ?? 0) > 0}✓{/if} {i + 1}
              </button>
            {/each}
          </div>
          <div class="spread"><strong>Floor {floorNo} of {floors.length}: {trData(dungeon.floor_names[floorNo - 1] ?? '')}<Info>Everything on this floor pays <strong class="good">+{Math.round((dungeonMult(floorNo) - 1) * 100)}%</strong> XP and gold and drops loot that much more often. {#if floorNo < floors.length}Beat its guardian once to open the stair to floor {floorNo + 1} for good; the first win also opens a chest. {:else}This is the bottom. The first win over its guardian gives <strong class="epic">{(dungeon.relic && game.itemBrief[dungeon.relic]?.name) || 'the relic of this dungeon'}</strong>, which drops nowhere else.{/if} Lose a fight down here and you wake at the entrance.</Info></strong><span class="small muted">Lv {z.min_level}+</span></div>
        {/if}
        {@render monsterList(mons)}
        {#if !mons.length}<p class="small muted">Nothing to hunt here.</p>{/if}
      {/if}
    {:else if tab === 'board'}<BoardList village /><Wanted village />
    {:else if tab === 'fish' && z.gather}{@render gatherCard(z.gather)}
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
                <div class="small muted">{h.mine ? 'Your fight' : `${h.by ?? 'Someone'} calls for help`} · {h.heroes.join(', ')} ({h.heroes.length}/{PARTY_MAX})</div>
                <div class="hpbar" title="{h.hp} / {h.max_hp} HP"><span style="width:{Math.max(2, Math.round((100 * h.hp) / Math.max(1, h.max_hp)))}%"></span></div>
              </div>
              {#if !h.mine}
                <Why end text={h.heroes.length >= PARTY_MAX ? __t('No room for another hero.') : held}>{#snippet children(by)}<button class="primary small" disabled={busy || !!me.battle || h.heroes.length >= PARTY_MAX || liveHp() < 1} aria-describedby={by} onclick={() => joinFight(h.id)}
                  title="Join the fight. The monster grows (+75% HP per hero); everyone gets full XP and 75% gold, a little less with more than four heroes.">⚔ Join fight</button>{/snippet}</Why>
              {/if}
            </div>
          {/each}
        </div>
      {/if}
      <Party form />
      <HeroesHere />
    {:else if tab === 'ground'}
      <Ground />
    {:else}
      <Journal />
      <h3>Battle history</h3>
      {#each history as b (b.id)}
        <div class="hist">
          <button class="past {b.status}" aria-expanded={openId === b.id} onclick={() => (openId = openId === b.id ? null : b.id)}>
            <span class="res">{b.status === 'won' ? 'Won' : b.status === 'lost' ? 'Lost' : 'Ended'}</span>
            <span class="who">
              <strong>{b.monster_name}</strong>
              <span class="muted small">{plural(b.turn, 'turn', 'turns')}{b.mode === 'auto' ? ' · auto' : ''}{b.ambush ? ' · ambush' : ''}{b.ended_at ? ` · ${ago(b.ended_at)}` : ''}</span>
            </span>
            <NavIcon name={openId === b.id ? 'up' : 'down'} size={16} />
          </button>
          {#if openId === b.id}{#if b.log?.length}<BattleLog lines={b.log} foe={b.monster_name} />{:else}<p class="small muted">The report of this fight is no longer kept.</p>{/if}{/if}
        </div>
      {/each}
    {/if}
    </Safe>
  </div>
  <!-- v0.43.5: the story card stands at the foot of the panel, outside what scrolls. It stood under "Walk here" and on top of
       the monsters, where its gold button was pressed by accident, above all right after a walk. It stays put there. In a
       fight there is nothing to press on it, and the button back to the fight needs the room. -->
  {#if area.type !== 'sea' && !me.battle}<div class="step-of-place"><NextStep foot quiet={!here} brief /></div>{/if}
</div>

{#if setup}<AutoSetup monster={setup} onclose={() => (setup = null)} />{/if}
{#if gsetup}<GroupAutoSetup monster={gsetup} onclose={() => (gsetup = null)} />{/if}
{#if info}
  {@const m = info}
  <MonsterInfo monster={m} onclose={() => (info = null)}
    onfight={here && m.kind !== 'aggressive' && !busy ? () => fight(m) : undefined}
    onauto={here && m.kind === 'normal' && !isGiant(m) && !busy ? () => { setup = m; info = null; } : undefined} />   <!-- v0.41.0: m is info itself: take it before it goes -->
{/if}

<style>
  .area-panel { display: flex; flex-direction: column; min-height: 0; height: 100%; }
  .ph { padding: 0.8rem 0.9rem 0; }
  /* v0.42.1: painting | name; the rest of the head under both. In a room the painting is bigger and all of the head stands beside it. */
  .ph.pic { display: grid; grid-template-columns: 128px minmax(0, 1fr); column-gap: var(--s-3); align-items: center; }
  .pic > .hd { display: contents; }
  .pic > .hd > :global(*) { grid-column: 1 / -1; min-width: 0; }
  .pic > .hd > .top { grid-column: 2; }
  .pic > .art-box { grid-column: 1; }
  .art-box :global(.art)::after { display: none; }
  .room > .ph.pic { --art: 250px; grid-template-columns: var(--art) minmax(0, 1fr); column-gap: var(--s-4); align-items: stretch; }
  .room > .pic > .hd { display: flex; flex-direction: column; gap: var(--s-2); }
  .room > .pic > .hd > :global(.vt) { margin-top: auto; }
  @media (max-height: 900px) { .room > .ph.pic { --art: 196px; } }
  /* v0.43.5: the foot of the panel. It never scrolls away, and an opened card takes most of the panel at most. */
  .step-of-place { flex: none; max-height: 62%; overflow-y: auto; overscroll-behavior: contain; padding: 0.45rem 0.7rem; border-top: 1px solid var(--line); background: var(--panel); }
  .step-of-place:empty { display: none; }
  :global(.umap.narrow .side:not(.open)) .step-of-place { display: none; }   /* a folded sheet shows the name and no more */
  .top { display: flex; align-items: center; gap: 0.7rem; min-width: 0; }
  .tt { flex: 1; min-width: 0; }
  .top h2 { margin: 0; font-size: 1.25rem; overflow-wrap: anywhere; }
  .where { margin: 0.5rem 0 0.1rem; display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  .ph :global(.vt) { margin-top: 0.35rem; }
  /* What stands in this place lies on the panel itself: no box inside a box, only a line between two parts. */
  .pb :global(.panel) { padding: 0; border: 0; background: none; box-shadow: none; border-radius: 0; }
  .pb :global(.panel + .panel) { border-top: 1px solid var(--line); padding-top: 0.8rem; }
  .pb { position: relative; padding: 0.6rem 0.7rem 0.9rem; overflow-y: auto; flex: 1; min-height: 0; overscroll-behavior: contain; }
  .gfacts { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.15rem; }
  .gfacts li > .muted:first-child { display: inline-block; min-width: 3.4rem; }
  .gi { color: #c9ab8b; }
  .ht { display: flex; align-items: baseline; gap: 0.45rem; margin: 0; }
  .ht strong { color: color-mix(in srgb, var(--c) 45%, #fff); }
  .ht i { flex: none; width: 0.7em; height: 0.7em; border-radius: 50%; background: radial-gradient(circle at 40% 35%, #fff, var(--c) 45%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0.5em 0.1em color-mix(in srgb, var(--c) 65%, transparent); }
  .gbar { height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .gbar i { display: block; height: 100%; background: var(--accent); transform-origin: left; transition: transform 1s linear; will-change: transform; } /* see TurnClock */
  .held { margin: 0; padding: var(--s-1) var(--s-2); border-left: 3px solid var(--line); }
  .mon { display: flex; align-items: center; gap: 0.5rem; border: 1px solid var(--line); background: var(--panel-2); border-radius: 10px; padding: 0.4rem 0.5rem; flex-wrap: wrap; }
  .who { display: flex; align-items: center; gap: 0.55rem; flex: 1 1 12rem; /* less, and long names break inside a word beside a party's four buttons: those go below then */ min-width: 0; min-height: 0; padding: 0; border: 0; background: none; color: inherit; font: inherit; text-align: left; }
  .who:hover .mn { color: var(--accent); }
  .who .grow { min-width: 0; display: grid; }
  .mn { line-height: 1.25; overflow-wrap: anywhere; }
  .mon.boss { border-color: #6b4a20; }
  .mon.quest { box-shadow: inset 3px 0 0 var(--accent); }
  .mon.next { border-color: var(--accent); }
  .av.pic { overflow: hidden; }
  /* the thorn frame of the painting takes a quarter of a square this small */
  .av.pic img { transform: scale(1.3); filter: brightness(1.18); }
  .av img { width: 100%; height: 100%; object-fit: cover; display: block; }
  .av { width: 36px; height: 36px; border-radius: 9px; background: #141210; border: 1px solid var(--line); display: grid; place-items: center; font-size: 19px; flex: none; }
  .grow { flex: 1; min-width: 0; }
  .acts { display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 0.3rem; margin-left: auto; }
  .acts button { padding: 0.35rem 0.55rem; font-size: 0.85rem; }
  .acts .auto { border-color: #5b7d47; color: #b8e0a0; }
  .acts .auto.locked { border-color: var(--line); color: var(--muted); }
  .qline { color: var(--accent); }
  .floors { display: flex; gap: 0.3rem; flex-wrap: wrap; }
  .floors button { min-width: 2.6rem; padding: 0.35rem 0.5rem; font-size: 0.9rem; }
  .floors button.on { border-color: var(--accent); color: var(--accent); }
  .floors button.locked { color: var(--muted); border-style: dashed; }
  .floors button.me { border-color: #5b7d47; }
  .row-card { border: 1px solid var(--line); background: var(--panel-2); border-radius: 10px; padding: 0.6rem; }
  .site.wild { border-color: #7a3524; }
  .site.safe { border-color: #4b6b3c; }
  .site.cleared, .site.enterprise { border-color: #6b5a2a; }
  .site input { flex: 1; min-width: 8rem; }
  .roam { margin: 0.3rem 0 0; font-size: 0.95rem; }
  /* v0.44.8: a past fight is a row with how it ended at its edge; its report opens under it. */
  .hist { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-1); margin-bottom: var(--s-1); }
  .past { --end: var(--muted); display: grid; grid-template-columns: 4.8rem minmax(0, 1fr) auto; align-items: center; gap: var(--s-2); min-height: var(--h-4); padding: var(--s-1) var(--s-2); text-align: left; border-left: 3px solid var(--end); }
  .past.won { --end: var(--good); }
  .past.lost { --end: var(--bad-text); }
  .past .res { padding: 0.05rem 0.25rem; overflow-wrap: anywhere; border-radius: var(--r-1); text-align: center; font-size: var(--fs-1); font-weight: 700; color: var(--end); background: color-mix(in srgb, var(--end) 16%, transparent); }
  .past .who { display: grid; line-height: 1.3; overflow-wrap: anywhere; }
  .blist { margin: 0.2rem 0 0 1.1rem; padding: 0; font-size: 0.9rem; }
  .phone .ph { padding: 0.1rem 0.8rem 0; pointer-events: none; }   /* the grip of the sheet reaches under the name (WorldMap) */
  .phone .hd > :global(:not(.top)), .phone .top :global(button) { pointer-events: auto; }
  /* v0.22.17: phones. The description is one line until tapped; a monster is one row. */
  .phone .pb { padding: 0.6rem 0.6rem 1rem; }
  .phone .mon { padding: 0.5rem; border-radius: 12px; }
  .phone .who { flex-basis: 8.5rem; }
  .phone .mn { font-size: 0.97rem; }
  .phone .av { width: 42px; height: 42px; font-size: 22px; }
  .phone .acts button { min-height: 2.6rem; padding: 0.4rem 0.5rem; font-size: 0.88rem; }
  @media (max-width: 420px) { .acts button { padding: 0.35rem 0.45rem; } }
  .help h3 { margin: 0; }
  .call { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0.6rem; border: 1px solid #a8452f; border-radius: 8px; background: rgba(168, 69, 47, 0.12); }
  .call.mine { border-color: var(--line, #444); background: transparent; }
  .call .grow { flex: 1; min-width: 0; }
  .hpbar { height: 5px; background: rgba(255, 255, 255, 0.08); border-radius: 3px; margin-top: 0.3rem; overflow: hidden; }
  .hpbar span { display: block; height: 100%; background: #b8433a; }
  /* v0.38.6: where no lamp burns on the Sunless Coast, the picture of the land lies in the dark too. */
  .sunless { filter: brightness(0.5) saturate(0.55) hue-rotate(12deg); }
</style>
