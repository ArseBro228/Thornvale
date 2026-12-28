<script lang="ts">
  import { num } from '../lib/num';
  import { lazy } from '../lib/lazy';
  import LoadLine from './LoadLine.svelte';
  import { store } from '../lib/store';
  import { said } from '../lib/said';
  import TemperMark from './TemperMark.svelte';
  import Metal from './Metal.svelte';
  import { confirm } from '../lib/ask.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import SellTag from './SellTag.svelte';
  const FallenBoard = lazy('FallenBoard');
  import { __t, fmtDur, U } from '../lib/i18n/index.svelte';
  import { noticeOrder, noticeSeconds } from '../lib/nextstep.svelte';
  import { cityAt } from '../lib/settlement.svelte';
  import { guild } from '../lib/guild.svelte';
  import BrewIcon from './BrewIcon.svelte';
  import TradeRow from './TradeRow.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { effectText, isMana, isOther } from '../lib/consumables';
  import { onMount } from 'svelte';
  import { game, liftCurse, repair, serverNow, switchRole, switchSpec } from '../lib/game.svelte';
  import { crownColor } from '../lib/crowns';
  import {
    SHOPKEEPERS,
    type ShopNpc,
    NPCS,
    TRAINERS,
    askAbandon,
    questGoal,
    questPlace,
    acceptQuest,
    buyConsumable,
    city,
    cityView,
    CHARTER_PROFS,
    story,
    dialogue,
    claimQuest,
    equipBelt,
    loadCity,
    resetStats,
    resetTree,
    upgradeItem,
    walkSeconds,
    walkTo,
    DISTRICTS,
    districtOf,
    sellsAt,
    type District,
    type CitySpot,
    type Initiation,
    type Quest,
    type QuestNpc,
    type TrainerNpc,
    spotArt,
  } from '../lib/city.svelte';
  import { TOWNSFOLK, loadHeard, newAt } from '../lib/townsfolk.svelte';
  import PeopleHere from './PeopleHere.svelte';
  import StoryTag from './StoryTag.svelte';
  import { STORY } from '../lib/storyline';
  const Guild = lazy('Guild');
  const Stable = lazy('Stable');
  const Tavern = lazy('Tavern');
  const Shop = lazy('Shop');
  const AuctionHouse = lazy('AuctionHouse');
  const JunkDealer = lazy('JunkDealer');
  const Grocer = lazy('Grocer');
  const TradePost = lazy('TradePost');
  const Kitchen = lazy('Kitchen');
  const RoyalCourt = lazy('RoyalCourt');
  const Embassy = lazy('Embassy');
  const Bank = lazy('Bank');
  const HomeStreet = lazy('HomeStreet');
  const CraftRow = lazy('CraftRow');
  const Shipyard = lazy('Shipyard');
  const Harbour = lazy('Harbour');
  const Charters = lazy('Charters');
  const SiegeEngines = lazy('SiegeEngines');
  import { baseStats, bonusList, curseList, grandLine } from '../lib/itemtext';
  const Workshop = lazy('Workshop');
  const Trainings = lazy('Trainings');
  import { MASTER_NAME, PROF_LABEL, profLevel, profXpFor } from '../lib/types';
  const Enchanting = lazy('Enchanting');
  const Runes = lazy('Runes');
  const CityWorks = lazy('CityWorks');
  import ArtSlot from './ArtSlot.svelte';
  import HScroll from './HScroll.svelte';
  import Info from './Info.svelte';
  import Fold from './Fold.svelte';
  import Tabs from './Tabs.svelte';
  import { artSlug, artUrl } from '../lib/art';
  import { isSecret, knows } from '../lib/secrets.svelte';
  import { CLASSES, itemTier, rarityName, SLOT_LABEL, SLOTS, className, mountMul, type InventoryEntry } from '../lib/types';

  // v0.12.7: on the unified map each district is an area; its panel shows City with `area` set.
  let { area }: { area?: District } = $props();
  type View = 'smith' | 'apothecary' | 'quests' | 'auction';
  let view = $state<View>((store.get('tv-city-view') as View) || 'quests');
  $effect(() => store.set('tv-city-view', view));

  onMount(() => {
    void loadCity();
  });
  $effect.pre(() => {
    void game.me?.character.id;
    loadHeard();
  });

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const cs = $derived(city.state);
  const gold = $derived(c.gold);
  const inFight = $derived(Boolean(me.battle));

  // ---- where you are (v0.3.5: cities are places, and you walk to each service) ----
  const town = $derived(city.town);
  const here = $derived(game.zones.find((z) => z.id === c.location));
  // The painting of the city itself (city-<name>), on its square and wherever the city has no quarters.
  const cityArt = $derived(here && artUrl(`city-${artSlug(here.name)}`) ? `city-${artSlug(here.name)}` : null);
  // v0.7.1: a guild's city (a settlement that is a town).
  const gcity = $derived(cityAt(c.location));
  const mineCity = $derived(!!gcity && gcity.guild_id === guild.mine?.guild?.id);
  const inCity = $derived(!town || !!here?.city);
  const spots = $derived(city.spots.filter((s) => s.city === c.location));
  /** v0.13.1: line icons per district (PlaceIcon keys). */
  const DGLYPH: Record<string, string> = { square: 'gate', market: 'auction', crafts: 'workshop', hall: 'trainer', masters: 'master', homes: 'home', port: 'harbour' };
  let district = $state<District | null>(null);
  const spot = $derived(spots.find((s) => s.id === (town?.spot ?? c.city_spot)) ?? spots.find((s) => s.kind === 'gate'));
  const walking = $derived(c.action === 'walk');
  // v0.22.17: on phones, once you stand at a building its district shows one line (where you are) and the
  // building itself comes right under it; the other buildings open from that line.
  let tilesOpen = $state(false);
  /** A quest or an initiation can be handed in at this building. */
  const spotReady = (s: CitySpot) => {
    const givers = TOWNSFOLK.filter((p) => p.spot === s.id).flatMap((p) => p.gives ?? []);
    return (cs?.quests.some((q) => (q.npc === s.npc || givers.includes(q.npc)) && q.status === 'ready') || town?.initiations.some((q) => q.npc === s.npc && q.status === 'ready')) ?? false;
  };
  $effect(() => { void spot?.id; void walking; tilesOpen = false; });
  const target = $derived(walking ? spots.find((s) => s.id === (town?.walk_to ?? c.walk_to)) : undefined);
  const openDistrict = $derived<District>(area ?? district ?? (spot ? districtOf(target ?? spot) : 'square'));
  /** In district mode, a building's service only shows while you stand in that district. */
  const serviceHere = $derived(!area || (!!spot && districtOf(target ?? spot) === area));
  const cities = $derived(game.zones.filter((z) => z.city));
  const headingTo = $derived(c.action === 'travel' ? game.zones.find((z) => z.id === c.action_zone) : undefined);

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 250);
    return () => clearInterval(t);
  });
  const walkStart = $derived(walking && c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  const walkEnd = $derived(walking && c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const walkLeft = $derived(Math.max(0, Math.ceil((walkEnd - now) / 1000)));
  const walkProgress = $derived(walkEnd ? Math.min(1, (now - walkStart) / Math.max(1, walkEnd - walkStart)) : 0);
  // v0.10.7: the Smithy is the Enhancement Center: upgrades and repairs, enchanting and runes in one place.
  const EC_TABS = [{ id: 'upgrade', label: 'Upgrades & repairs' }, { id: 'enchant', label: 'Enchanting' }, { id: 'runes', label: 'Runes' }];
  $effect(() => store.set('tv-ec-tab', cityView.ec));
  type Shown = 'quests' | 'apothecary' | 'smith' | 'auction' | 'trainer' | 'gate' | 'guild' | 'stable' | 'shop' | 'craft' | 'tavern' | 'junk' | 'master' | 'grocer' | 'kitchen' | 'court' | 'market' | 'embassy' | 'homes' | 'plots' | 'shipyard' | 'harbour' | 'bank';
  const shown = $derived<Shown>(town ? (walking ? 'gate' : (spot?.kind ?? 'gate')) : view);
  const spotNpc = (s: CitySpot) =>
    s.kind === 'craft' ? (({ brann: 'Brann Ironhand', ysolde: 'Ysolde Quill', orrin: 'Orrin Vael', linnea: 'Linnea Goldwright', herbalist: 'Alchemy bench' } as Record<string, string>)[s.npc ?? ''] ?? __t('Tilda Brandt'))
    : s.kind === 'master' ? (MASTER_NAME[(s.npc ?? '') as string] ?? null)
    : s.kind === 'junk' ? (s.city === 'hearthmoor' ? 'Magpie Venn' : 'a cousin of Magpie Venn')
    : s.kind === 'tavern' ? __t('Marda Fenn')
    : s.kind === 'grocer' ? __t('Hilde Barleycorn')
    : s.kind === 'market' ? __t('the market factor')
    : s.kind === 'embassy' ? __t('the envoy of the merchants\' league')
    : s.kind === 'kitchen' ? __t('Cook Ambrose Tallow')
    : s.kind === 'homes' ? __t('Petra Lockett, who has all the keys')
    : s.kind === 'plots' ? __t('Jory Tenpenny, the master builder')
    : s.kind === 'shipyard' ? __t('Bera Holt, the shipwright')
    : s.kind === 'harbour' ? __t('Ivo Marr, the harbour master')
    : s.kind === 'bank' ? __t('Wilmot Grice, who counts everything twice')
    : s.kind === 'court' ? ((s.npc as string | null) === 'ashcross' ? __t('The Speaker of the Council') : __t('The Herald of the Crown'))
    : s.kind === 'shop' && s.npc && s.npc in SHOPKEEPERS ? SHOPKEEPERS[s.npc as ShopNpc].name
    : s.kind === 'trainer' && s.npc ? TRAINERS[s.npc as TrainerNpc].name
    : s.kind === 'quests' && s.npc && NPCS[s.npc as QuestNpc].name !== s.name ? NPCS[s.npc as QuestNpc].name : null;
  const aClass = (id: TrainerNpc) => __t(/^(a|o|hour)/.test(id) ? 'an {0}' : 'a {0}', [CLASSES[id].name]);
  // v0.35.7: what the gravedigger tells people who only came to look. He says nothing about a class, because nobody has asked him the right thing yet.
  // v0.35.8: and what the woman under the upturned boat says.
  const BOAT = [
    __t('The small ones go back into the water. Everybody knows that. Nobody does it.'),
    __t('A pond is no good. A pond never wrote to anybody.'),
    __t('There was one that shone. I had it with butter. That was forty years ago, and I am still sorry.'),
    __t('The sea keeps accounts. It is bad at it, but it never throws a page away.'),
    __t('If it clears its throat, it is not for the pan.'),
  ];
  const BOAT_KNOWN = [
    __t('Follow the wet footprints. They are yours, only from later.'),
    __t('You will want a trident. Ask for a fork, and mind your face while you say it.'),
    __t('It goes out and it comes in. That is all I know, and I have been at it for sixty years.'),
  ];
  const DESK = [
    __t('A combo is only a sentence with two words in it. The good ones have more.'),
    __t('Six is a nice number for the big ones. After six, the book lies differently when you open it.'),
    __t('Mine has an empty page in the middle too. No, you cannot see it. Look in yours.'),
    __t('I was somebody once. Then I crossed it out. It read better.'),
    __t('Mind the ink. That puddle used to be a duke.'),
  ];
  const DESK_KNOWN = [
    __t('It stands in the middle, where you could have seen it all the time. Everybody walks around it.'),
    __t('You will need a quill. The Curio shop has some. Do not ask how big the goose was.'),
    __t('The first page is what it reads. The second is what it leaves. I cannot say it shorter, and I have tried.'),
  ];
  const HUT = [
    __t('Third time is the one that counts. The first two, people only trip.'),
    __t('Always the same door. People try another door, and then they wonder.'),
    __t('Nobody has ever come back at noon. It is the light.'),
    __t('With friends you get home. That is something else.'),
    __t('The ones who came back still had all their bandages. I count such things.'),
  ];
  const HUT_KNOWN = [
    __t('It begins where the path ends. You have seen it, so why do you ask me?'),
    __t('You will need a spade. The Weaponsmith has some. He does not know who orders them.'),
    __t('Take your time. That is what it is for, afterwards.'),
  ];
  let hut = $state(new Date().getMinutes() % 5);
  const questNpcs = $derived<QuestNpc[]>(
    town ? (spot?.kind === 'quests' && spot.npc ? [spot.npc as QuestNpc] : []) : ['captain', 'mag', 'wren', 'board'],
  );
  const npcName = (npc: string) => (npc in NPCS ? NPCS[npc as QuestNpc].name : npc in TRAINERS ? TRAINERS[npc as TrainerNpc].name : npc);

  // ---- class trainers ----
  const trainer = $derived(shown === 'trainer' && spot?.npc ? (spot.npc as TrainerNpc) : null);
  const spendCost = $derived(game.me?.switch_spec_cost ?? (game.me?.character.level ?? 1) * 10);
  const initiation = $derived<Initiation | undefined>(town?.initiations.find((q) => q.npc === trainer));
  const myInitiations = $derived(town ? town.initiations.filter((q) => q.status) : []);

  // ---- item display (same wording as the Hero tab) ----
  // ---- smith ----
  const gear = $derived(
    me.inventory
      .filter((e) => e.item.slot !== 'tome')
      .sort((a, b) => Number(b.equipped) - Number(a.equipped) || SLOTS.indexOf(a.item.slot) - SLOTS.indexOf(b.item.slot) || b.id - a.id),
  );
  // v0.9.9: worn gear first, then sorted and grouped like the bag.
  const smithView = new ItemView<InventoryEntry>('smith', fromEntry, (e) => (e.equipped ? 'worn' : 'bag'));
  const smithGroups = $derived.by(() => {
    const worn = gear.filter((e) => e.equipped);
    const g = smithView.apply(gear.filter((e) => !e.equipped), game.weaponTypes);
    const w = smithView.apply(worn, game.weaponTypes).flatMap((x) => x.items);
    return w.length ? [{ key: 'worn', label: 'Worn now', items: w }, ...g] : g;
  });
  const totalRepair = $derived(me.inventory.reduce((a, e) => a + (e.repair_cost ?? 0), 0));
  const up = (e: InventoryEntry) => cs?.upgrades[String(e.id)] ?? { upgrade: 0, cost: 0 };
  async function doUpgrade(e: InventoryEntry) {
    const lvl = await upgradeItem(e.id);
    if (lvl) game.toast = { text: `${e.item.name} is now +${lvl}.`, kind: 'ok' };
  }

  // ---- apothecary ----
  let qty = $state<Record<string, number>>({});
  const pct = (x: number) => `${Math.round(x * 100)}%`;
  const beltItem = $derived(cs?.shop.find((k) => k.id === cs?.belt) ?? null);
  const beltQty = $derived(cs && cs.belt ? (cs.pouch[cs.belt] ?? 0) : 0);
  const manaItem = $derived(cs?.shop.find((k) => k.id === cs?.belt_mana) ?? null);
  const manaQty = $derived(cs && cs.belt_mana ? (cs.pouch[cs.belt_mana] ?? 0) : 0);
  // ---- quests ----
  // v0.15.7: the goal and the place in the map's own words (land bounties, boss lairs, far lands).
  const goal = (q: Pick<Quest, 'kind' | 'need' | 'target'> & { id?: string }) => {
    const where = questPlace(q);
    return questGoal(q) + (where && q.kind !== 'land' ? ` ${q.kind === 'kill' ? __t('· at {0}', [where]) : __t('· in {0}', [where])}` : '');
  };
  function rewards(q: Quest): string {
    const r = [`${num(q.reward_gold)} gold`, `${num(q.reward_xp)} XP`];
    if (q.reward_item) r.push(q.reward_item);
    if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
    if (q.reward_relic) r.push(__t('keepsake: {0}', [q.reward_relic]));
    return r.join(' · ');
  }
  const activeCount = $derived(cs ? cs.quests.filter((q) => q.status === 'active' || q.status === 'ready').length : 0);
  const readyCount = $derived(cs ? cs.quests.filter((q) => q.status === 'ready').length : 0);
  // The board lists what you hold first, then the notices that suit you: near your level, and not too far a road.
  const byNpc = (npc: QuestNpc) => {
    const list = cs ? cs.quests.filter((q) => q.npc === npc) : [];
    if (npc !== 'board') return list;
    const held = (q: Quest) => (q.status === 'ready' ? 0 : q.status === 'active' ? 1 : 2);
    return [...list].sort((x, y) => held(x) - held(y) || noticeOrder(x) - noticeOrder(y) || x.min_level - y.min_level);
  };
  let boardAll = $state(false);
  const waitText = (iso: string) => {
    const ms = new Date(iso).getTime() - serverNow();
    if (ms <= 0) return null;
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${U(h, 'h')} ${U(m, 'm')}` : U(m, 'm');
  };

  const VIEWS: { id: View; label: string }[] = [
    { id: 'quests', label: 'Quests' },
    { id: 'apothecary', label: 'Apothecary' },
    { id: 'smith', label: 'Enhancement Center' },
    { id: 'auction', label: 'Auction house' },
  ];
</script>

{#snippet itemInfo(e: InventoryEntry)}
  <div class="grow">
    <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
    <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)} · {SLOT_LABEL[e.item.slot] ?? e.item.slot} · <Metal t={itemTier(e.item)} of={e.item} />{e.item.min_level > 1 ? ` · lv ${e.item.min_level}` : ''}</span>
    <div class="muted small">{baseStats(e)}</div>
    {#if e.temper || e.heart}<div class="small"><TemperMark {e} /></div>{/if}
    {#each bonusList(e) as b}<div class="small bonus" class:grand={grandLine(b)}>{b}</div>{/each}
    {#if e.curse}<div class="small cursed" class:bargain={e.curse.bargain} title={e.curse.blurb}>{e.curse.bargain ? '⚖' : '☠'} {e.curse.name}: {curseList(e).join(', ')}</div>{/if}
    {#if e.max_durability}
      <div class="small muted" class:bad={e.durability !== null && e.durability <= 0}>Durability {e.durability}/{e.max_durability}</div>
    {/if}
  </div>
{/snippet}

{#snippet spotButton(s: CitySpot)}
  {@const at = !walking && spot?.id === s.id}
  {@const going = target?.id === s.id}
  {@const who = spotNpc(s) ?? (TOWNSFOLK.find((p) => p.spot === s.id && p.name !== s.name)?.name ?? null)}
  {@const givers = TOWNSFOLK.filter((p) => p.spot === s.id).flatMap((p) => p.gives ?? [])}
  {@const ready = cs?.quests.some((q) => (q.npc === s.npc || givers.includes(q.npc)) && q.status === 'ready') || town?.initiations.some((q) => q.npc === s.npc && q.status === 'ready')}
  {@const offer = !ready && cs?.quests.some((q) => givers.includes(q.npc) && !q.status && q.min_level <= c.level)}
  <button class="spot" class:at class:going disabled={game.busy || at || going || (!!c.action && !walking)} onclick={() => walkTo(s)}>
    <span class="sname"><PlaceIcon spot={s} size={26} /> {__t(s.name)}{#if ready}<span class="dot"></span>{:else if offer}<span class="qmk" title="Someone here has work for you">!</span>{/if}{#if newAt(s.id, c.level)}{" "}<span class="talk" title="Someone here has something new to tell you">💬</span>{/if}</span>
    {#if who}<span class="muted small">{who}</span>{/if}
    {#if sellsAt(s)}<SellTag what={sellsAt(s)!} />{/if}
    <span class="small {at ? 'good' : 'muted'}">{at ? 'you are here' : going ? 'walking…' : __t(me.mount ? '{0}s ride' : '{0}s walk', [walkSeconds(spot, s, mountMul(me.mount))])}</span>
  </button>
{/snippet}

<div class="stack">
  {#if town && !inCity}
    <div class="panel stack">
      <h2>No city here</h2>
      <p class="small">
        You are in <strong>{here?.name ?? 'the wilds'}</strong>. Cities are places on the map now: travel to
        {cities.map((z) => z.name).join(' or ')} to shop, take quests, upgrade gear and visit the class trainers.
        {#if cities.some((z) => z.id === 'hearthmoor')}Hearthmoor lies next to Mossy Hollow and the Old Mill Road.{/if}
      </p>
      {#if headingTo?.city}
        <p class="good small">You are on the road to {headingTo.name}.</p>
      {/if}
      {#if myInitiations.length || (cs && readyCount > 0)}
        <p class="small muted">
          {#if readyCount > 0}{readyCount} quest{readyCount === 1 ? ' is' : 's are'} ready to hand in.{/if}
          {#each myInitiations as q (q.id)}{' '}{q.title}: {q.progress}/{q.need}.{/each}
        </p>
      {/if}
      <div class="row"><button class="primary" onclick={() => (game.mapOpen = true)}>🗺 World map</button></div>
    </div>
  {:else}
  {#if here && !area}<ArtSlot slot={cityArt ?? `terrain-${game.regions.find((r) => r.id === here.region)?.terrain}`} />{/if}
  {#if area && town}
    {@const mineHere = spots.filter((s) => districtOf(s) === area)}
    <ArtSlot slot={(!walking && spot && districtOf(spot) === area ? spotArt(spot) : null) ?? (area === 'square' ? cityArt : null) ?? (artUrl(`district-${area}`) ? `district-${area}` : 'district-square')} />
    {#if walking}
      <div class="wk">
        <div class="spread small"><span>Walking to <strong>{target ? __t(target.name) : '…'}</strong></span><span>{walkLeft}s</span></div>
        <div class="bar thin"><div style="width:{walkProgress * 100}%; background: var(--accent)"></div></div>
      </div>
    {/if}
    {#if !walking && spot && districtOf(spot) === area && spot.kind !== 'gate' && !tilesOpen}
      <!-- v0.34.0: inside a building the others of the district are one row of names, one tap away. -->
      <div class="strip">
        <div class="grow"><HScroll label="Other buildings">
          {#each mineHere as s (s.id)}
            {@const at = s.id === spot.id}
            <button class="sb" class:at aria-pressed={at} disabled={game.busy || at || !!c.action} onclick={() => walkTo(s)}
              title={at ? 'You are here' : __t(me.mount ? '{0}s ride' : '{0}s walk', [walkSeconds(spot, s, mountMul(me.mount))])}>
              <PlaceIcon spot={s} size={20} /><span>{__t(s.name)}</span>{#if spotReady(s)}<span class="d"></span>{/if}
            </button>
          {/each}
        </HScroll></div>
        <button class="sall" onclick={() => (tilesOpen = true)} title="Show all buildings with their people" aria-label="Show all buildings with their people">▾</button>
      </div>
    {:else}
      <div class="tiles">{#each mineHere as s (s.id)}{@render spotButton(s)}{/each}</div>
      {#if tilesOpen}<button class="link small" onclick={() => (tilesOpen = false)}>Hide the list ▴</button>{/if}
    {/if}
  {:else}
  <div class="panel hero-panel">
    {#if gcity}
      <h2>{gcity.name} <span class="muted small">· city of {gcity.guild_name} [{gcity.guild_tag}]</span><Info>A guild city: its shops, smithy, auction house and workshop serve anyone{gcity.policy && !gcity.policy.open ? ' in its guild' : ''}. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.</Info></h2>
      {#if gcity.policy}
        <p class="small law">⚖ {mineCity ? 'Your guild pays no taxes here.' : `Taxes on what you spend here: shops ${Math.round(gcity.policy.shop_tax * 1000) / 10}%, auctions ${Math.round(gcity.policy.auction_tax * 1000) / 10}%, crafting ${Math.round(gcity.policy.craft_tax * 1000) / 10}%. Road toll into the land: ${gcity.policy.toll} gold.`}</p>
      {/if}
    {:else}
    <h2>{town ? (here?.name ?? 'Hearthmoor') : 'Hearthmoor'} <span class="muted small">· the Starting City</span><Info>The last walls before the thorns. Mend your gear, stock your belt, take work from the townsfolk, trade with other adventurers and find your calling in the class hall. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.</Info></h2>
    {/if}
    {#if town}
      {#if walking}
        <div class="spread small"><span>Walking to <strong>{target ? __t(target.name) : '…'}</strong></span><span>{walkLeft}s</span></div>
        <div class="bar"><div style="width:{walkProgress * 100}%; background: var(--accent)"></div></div>
      {:else}
        <p class="small">You stand at <strong>{spot ? __t(spot.name) : 'the gate'}</strong>. Walk to a place to use it.</p>
      {/if}
      <div class="districts" role="tablist">
        {#each DISTRICTS.filter((d) => spots.some((s) => districtOf(s) === d.id)) as d (d.id)}
          {@const here_ = spot && !walking && districtOf(spot) === d.id}
          {@const sells = (['items', 'goods', 'heroes'] as const).find((w) => spots.some((s) => districtOf(s) === d.id && sellsAt(s) === w))}
          {@const ready = spots.some((s) => districtOf(s) === d.id && (cs?.quests.some((q) => q.npc === s.npc && q.status === 'ready') || town?.initiations.some((q) => q.npc === s.npc && q.status === 'ready')))}
          <button role="tab" class="district" class:open={openDistrict === d.id} aria-selected={openDistrict === d.id} onclick={() => (district = d.id)}>
            <span class="dicon"><PlaceIcon name={DGLYPH[d.id]} size={22} /></span><span class="dname">{d.name}</span>{#if sells}<SellTag what={sells} mark />{/if}{#if ready}<span class="dot"></span>{/if}
            {#if here_}<span class="small good you">you</span>{/if}
          </button>
        {/each}
      </div>
      <p class="small muted dblurb">{DISTRICTS.find((d) => d.id === openDistrict)?.blurb}</p>
      <div class="spots">{#each spots.filter((s) => districtOf(s) === openDistrict) as s (s.id)}{@render spotButton(s)}{/each}</div>
    {:else}
      <div class="subnav">
        {#each VIEWS as v (v.id)}
          <button class:active={view === v.id} onclick={() => (view = v.id)}>
            {v.label}{#if v.id === 'quests' && readyCount > 0}<span class="dot"></span>{/if}
          </button>
        {/each}
      </div>
    {/if}
  </div>
  {/if}

  {#if area && town && !serviceHere}
    <p class="small muted away">{walking ? 'On your way…' : `You stand at ${spot ? __t(spot.name) : 'the gate'}, in ${DISTRICTS.find((d) => spot && d.id === districtOf(spot))?.name ?? 'another district'}. Pick a building above to walk there.`}</p>
  {:else if !cs}
    <div class="panel"><LoadLine of="get_city_state" again={loadCity} /></div>
  {:else if shown === 'gate'}
    <div class="panel stack">
      {#if walking}
        <p class="muted small">On your way. You can do nothing else until you get there, but it only takes a moment.</p>
      {:else}
        <p class="muted small">To leave, pick a place on the map, or open the world map for the long roads.</p>
        <div class="row"><button onclick={() => (game.mapOpen = true)}>🗺 World map</button></div>
      {/if}
      {#if activeCount > 0 || myInitiations.length}
        <h3>Your quests</h3>
        {#each cs.quests.filter((q) => q.status === 'active' || q.status === 'ready') as q (q.id)}
          <div class="small">
            <strong class:good={q.status === 'ready'}>{q.title}</strong>
            <span class="muted">· {npcName(q.npc)} · {q.status === 'ready' ? 'ready to hand in' : `${q.progress}/${q.need}`}</span>
          </div>
        {/each}
      {/if}
    </div>
    {#if gcity && mineCity && !walking}<CityWorks city={gcity} />{/if}
  {:else if shown === 'trainer' && trainer && isSecret(trainer) && c.class !== trainer}
    {@const lines = trainer === 'unwritten' ? (knows(trainer) ? DESK_KNOWN : DESK) : trainer === 'tidecaller' ? (knows(trainer) ? BOAT_KNOWN : BOAT) : knows(trainer) ? HUT_KNOWN : HUT}
    <div class="panel stack">
      <h3>{TRAINERS[trainer].name}</h3>
      <p class="small muted">{TRAINERS[trainer].blurb}</p>
      <p class="story">“{lines[hut % lines.length]}”</p>
      <div class="row"><button onclick={() => (hut += 1)}>{trainer === 'tidecaller' || trainer === 'unwritten' ? 'Ask her something else' : 'Ask him something else'}</button></div>
    </div>
  {:else if shown === 'trainer' && trainer}
    {@const t = TRAINERS[trainer]}
    {@const mine = c.class === trainer}
    <div class="panel stack">
      <h3>{t.name}<Info><p><em>{t.blurb}</em></p><p>{CLASSES[trainer].blurb}</p>{#if mine}<p>You are {aClass(trainer)}. Your trainer can undo your training, for a price, and teaches the drills below.</p>{/if}</Info></h3>
      {#if !mine}<p class="small">{CLASSES[trainer].blurb}</p>{/if}
      {#if mine}
        <Trainings master={trainer} kind="class" />
      {:else if initiation}
        {@const q = initiation}
        {@const switching = !!c.class}
        <div class="quest" class:ready={q.status === 'ready'}>
          <strong>Initiation: {q.title}</strong>
          <p class="small story">{said(q.intro)}</p>
          <div class="small">{goal(q)}</div>
          {#if q.status}
            <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
            <div class="small muted">{q.progress}/{q.need}</div>
          {/if}
          <div class="small muted">Reward: become {aClass(trainer)} · {num(q.reward_gold)} gold · {num(q.reward_xp)} XP · {CLASSES[trainer].name} weapon and first class skill</div>
          {#if switching}
            <p class="small bad">
              You are {c.class ? aClass(c.class) : 'classless'}. Switching costs <strong>{town?.class_switch_cost.toLocaleString()} gold</strong>, paid when you hand this in.
              Your stats go back to the {CLASSES[trainer].name} base (every spent point refunded), your skill tree and specialization are cleared, and your
              {className(c.class)} skills are forgotten (their skill points come back, the gold does not).
            </p>
          {:else}
            <p class="small muted">Joining sets your stats to the {CLASSES[trainer].name} base and refunds every point you spent, so nothing is lost.</p>
          {/if}
          <div class="row">
            {#if q.status === 'ready'}
              <button class="primary" disabled={game.busy || (switching && gold < (town?.class_switch_cost ?? 0))}
                onclick={async () => { if (!switching || await confirm(`Pay ${num(town?.class_switch_cost)} gold and become ${aClass(trainer)}?`)) void claimQuest(q.id); }}>
                {switching ? `Switch class (${town?.class_switch_cost.toLocaleString()}g)` : `Become ${aClass(trainer)}`}
              </button>
            {:else if q.status === 'active'}
              <button class="small" disabled={game.busy} onclick={() => askAbandon(q)}>Abandon</button>
            {:else}
              <button disabled={game.busy || activeCount >= cs.quest_max_active} onclick={() => acceptQuest(q.id)}>Accept</button>
            {/if}
          </div>
        </div>
      {/if}
    </div>
    {#if mine || (!c.class && (town?.stats_spent ?? 0) > 0)}
      <div class="panel stack">
        <h3>Training<Info>{mine ? 'Only your own class trainer can reset you.' : 'Without a class any trainer can reset your stats.'} Each reset costs 25 gold per level.</Info></h3>
        <div class="item">
          <div class="grow">
            <strong>Reset stats</strong>
            <div class="small muted">Back to the {className(c.class)} base. {town?.stats_spent ?? 0} spent point{town?.stats_spent === 1 ? '' : 's'} come back to spend on the Hero tab.</div>
          </div>
          <button disabled={game.busy || !town?.stats_spent || gold < (town?.reset_stats_cost ?? 0)}
            onclick={async () => { if (await confirm(`Reset your stats for ${num(town?.reset_stats_cost)} gold?`)) void resetStats(); }}>Reset {num(town?.reset_stats_cost)}g</button>
        </div>
        {#if mine}
          <div class="item">
            <div class="grow">
              <strong>Reset passive tree and specialization</strong>
              <div class="small muted">All {town?.tree_spent ?? 0} passive point{town?.tree_spent === 1 ? '' : 's'} back, and you can pick a new specialization.</div>
            </div>
            <button disabled={game.busy || (!town?.tree_spent && !c.subclass) || gold < (town?.reset_tree_cost ?? 0)}
              onclick={async () => { if (await confirm(`Reset your skill tree and specialization for ${num(town?.reset_tree_cost)} gold?`)) void resetTree(); }}>Reset {num(town?.reset_tree_cost)}g</button>
          </div>
          {#if !c.role || !c.subclass}
            <div class="item">
              <div class="grow">
                <strong>{!c.role ? 'Choose your subclass' : 'Choose your specialization'}</strong>
                <div class="small muted">{!c.role
                  ? `You pick it yourself, for free, from level ${game.me?.role_level ?? 10}: open the Skills tab and then Skill tree (or the Skills list). You are level ${c.level}.`
                  : `You pick it yourself, for free, from level ${game.me?.spec_level ?? 20}: open the Skills tab and then Skill tree (or the Skills list). You are level ${c.level}.`}
                  Here you can change it later for gold.</div>
              </div>
            </div>
          {/if}
          {#if c.role && game.roles.length}
            {@const curRole = game.roles.find((x) => x.id === c.role)}
            <div class="item">
              <div class="grow">
                <strong>Change your subclass</strong>
                <div class="small muted">Now: <strong>{curRole?.name ?? c.role}</strong>. Its skills wait until you return, and your specialization is dropped with it: you choose a new one under the new subclass. {num(spendCost)}g.</div>
                <div class="switch-row">
                  {#each game.roles.filter((x) => x.class === c.class && x.id !== c.role) as x (x.id)}
                    <button class="small" disabled={game.busy || gold < spendCost}
                      onclick={async () => { if (await confirm(`Leave the ${curRole?.name ?? __t('old path')} and become a ${x.name} for ${num(spendCost)} gold? Your specialization is dropped.`, { yes: 'Change path', danger: true })) void switchRole(x.id); }}>{x.name} ({x.role})</button>
                  {/each}
                </div>
              </div>
            </div>
          {/if}
          {#each [[1, c.subclass], [2, c.subclass2 ?? null]] as const as [which, cur] (which)}
            {#if cur}
              {@const specs = game.subclasses.filter((x) => x.class === c.class && (!c.role || !x.role || x.role === c.role))}
              {@const curName = specs.find((x) => x.id === cur)?.name ?? cur}
              <div class="item">
                <div class="grow">
                  <strong>Switch your {c.role ? '' : which === 1 ? 'first ' : 'second '}specialization</strong>
                  <div class="small muted">Now: <strong>{__t(curName)}</strong>. Your tree and the rest stay; nodes and masteries that need {__t(curName)} come off (their points come back) and its skills wait until you return. {num(spendCost)}g.</div>
                  <div class="switch-row">
                    {#each specs.filter((x) => x.id !== c.subclass && x.id !== c.subclass2) as x (x.id)}
                      <button class="small" style="border-color:{crownColor(x.id)}" disabled={game.busy || gold < spendCost}
                        onclick={async () => { if (await confirm(`Switch from ${curName} to ${x.name} for ${num(spendCost)} gold?`)) void switchSpec(which, x.id); }}>{__t(x.name)}</button>
                    {/each}
                  </div>
                </div>
              </div>
            {/if}
          {/each}
        {/if}
      </div>
    {/if}
  {:else if shown === 'guild'}
    <Guild embedded />
  {:else if shown === 'stable'}
    <Stable />
  {:else if shown === 'tavern'}
    <Tavern />
  {:else if shown === 'craft'}
    <Workshop npc={spot?.npc} station={spot?.station} />
  {:else if shown === 'junk'}
    <JunkDealer />
  {:else if shown === 'grocer'}
    <Grocer />
  {:else if shown === 'market'}
    <TradePost />
  {:else if shown === 'embassy'}
    <Embassy />
  {:else if shown === 'kitchen'}
    <Kitchen />
  {:else if shown === 'bank'}
    <Bank />
  {:else if shown === 'homes'}
    <HomeStreet />
  {:else if shown === 'plots'}
    <CraftRow />
  {:else if shown === 'shipyard'}
    <Shipyard />
  {:else if shown === 'harbour'}
    <Harbour />
  {:else if shown === 'court'}
    <RoyalCourt />
    <Fold id="charters" title="📜 Specialist Charters"><Charters /></Fold>
  {:else if shown === 'master' && spot?.npc}
    {@const pid = spot.npc as string}
    {@const lv = profLevel(game.me?.profs?.[pid])}
    {@const xp = game.me?.profs?.[pid] ?? 0}
    <div class="panel stack">
      <h3>{MASTER_NAME[pid] ?? spot.name}</h3>
      <div class="small">Your {PROF_LABEL[pid] ?? pid}: <strong>level {lv}</strong>{#if lv < 100}{' '}<span class="muted">· {(xp - profXpFor(lv)).toLocaleString()} / {(profXpFor(lv + 1) - profXpFor(lv)).toLocaleString()} XP to level {lv + 1}</span>{/if}</div>
      {#if lv < 100}<div class="bar thin"><div style="width:{Math.min(100, ((xp - profXpFor(lv)) / (profXpFor(lv + 1) - profXpFor(lv))) * 100)}%;background:var(--good)"></div></div>{/if}
      <Trainings master={pid} kind="prof" />
    </div>
    {#if CHARTER_PROFS.includes(pid)}<Fold id="charter" title="📜 Specialist Charters"><Charters prof={pid} /></Fold>{/if}
    {#if pid === 'woodworking' || pid === 'alchemy'}<div class="panel"><SiegeEngines prof={pid} /></div>{/if}
  {:else if shown === 'shop' && spot?.npc && spot.npc in SHOPKEEPERS}
    <Shop npc={spot.npc as ShopNpc} />
  {:else if shown === 'quests'}
    <p class="muted small">Quests in progress: <button class="link small" title="Quests tab" onclick={() => (game.wantTab = 'quests')}>{activeCount}/{cs.quest_max_active}</button><Info>Wins count from the moment you accept, in manual and auto fights alike.</Info></p>
    {#each questNpcs as npc (npc)}
      {@const list = byNpc(npc)}
      {@const teller = TOWNSFOLK.find((p) => (p.gives ?? []).includes(npc))}
      <div class="panel">
        <div class="spread"><h3>{NPCS[npc].name}<Info>{NPCS[npc].role}. <em>{NPCS[npc].blurb}</em></Info></h3>{#if teller}<button class="small" onclick={() => (dialogue.with = teller.id)}>💬 Talk</button>{/if}</div>
        {#if list.length === 0}
          <p class="muted small">{npc === 'board' ? 'No bounties for your level right now.' : 'Nothing for you right now. Come back stronger.'}</p>
        {/if}
        {#each (npc === 'board' && !boardAll ? list.slice(0, 8) : list) as q (q.id)}
          {@const wait = q.available_at ? waitText(q.available_at) : null}
          <div class="quest" class:ready={q.status === 'ready'} class:beginner={q.id in STORY}>
            <StoryTag id={q.id} />
            <div class="spread">
              <strong>{q.title}</strong>
              {#if q.min_level > c.level}<span class="muted small">needs lv {q.min_level}</span>{/if}
            </div>
            <p class="small story">{said(q.intro)}</p>
            <div class="small">{goal(q)}{#if npc === 'board'}{@const road = noticeSeconds(q)}{#if road}<span class="muted">{' '}· 🚶 {fmtDur(road)}</span>{/if}{/if}</div>
            {#if q.status === 'active' || q.status === 'ready'}
              <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
              <div class="small muted">{q.progress}/{q.need}</div>
            {/if}
            <div class="small muted">Reward: {rewards(q)}</div>
            <div class="row">
              {#if q.status === 'ready'}
                <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
              {:else if q.status === 'active'}
                <button class="small" disabled={game.busy} onclick={() => askAbandon(q)}>Abandon</button>
              {:else if wait}
                <span class="muted small">Done{q.times_done > 1 ? ` ${q.times_done} times` : ''}. New bounty in {wait}.</span>
              {:else}
                <button disabled={game.busy || q.min_level > c.level || activeCount >= cs.quest_max_active} onclick={() => acceptQuest(q.id)}>Accept</button>
              {/if}
            </div>
          </div>
        {/each}
        {#if npc === 'harbourmaster'}
          {@const mootDone = (cs?.quests ?? []).some((q) => q.id === 'story_banner') || c.level >= 10}
          <div class="board-ship">
            {#if c.side}
              <p class="small muted">You already serve a banner. The ships at this quay are for newcomers.</p>
            {:else if c.level < 6 || !mootDone}
              <p class="small muted">⛵ "No berth for you yet. Stand in the Hearth Moot first, and be level 6 at least." The envoy ships wait at the quay until then.</p>
            {:else}
              <p class="small">⛵ The envoy ships are waiting. Choose your banner, and you sail at once to its capital. <strong>No ship comes back to the isle.</strong></p>
              <button class="primary" disabled={game.busy} onclick={() => (story.board = true)}>Choose a banner and board</button>
            {/if}
          </div>
        {/if}
        {#if npc === 'board' && list.length > 8}
          <button class="link small" onclick={() => (boardAll = !boardAll)}>{boardAll ? 'Show the nearest 8' : `Show all ${list.length} notices`}</button>
        {/if}
      </div>
      {#if npc === 'board'}<FallenBoard />{/if}
    {/each}
    {#if spot?.station && game.recipes.some((r) => r.station === spot.station)}
      <Workshop npc={spot.npc} station={spot.station} head />
    {/if}
  {:else if shown === 'apothecary'}
    <div class="panel">
      <h3>Your belt<Info>Your belt has two slots. The medicine slot holds bandages, salves and tonics; the mana slot holds mana potions. In a fight each slot has its own button. Auto-combat uses medicine at your heal threshold, and drinks a mana potion when skills are on and your mana is under 30%. Consumables sit in your pouch and take no bag space. Better belts (loot, the auction house, Smith upgrades) give more uses per fight and carry more. Change belts on the Hero tab.</Info></h3>
      <p class="small">
        <span class="muted">Medicine:</span>
        {#if beltItem}
          <strong>{beltItem.name}</strong> × {beltQty} · heals {pct(beltItem.heal_pct)} HP{beltItem.mana_pct ? ` and ${pct(beltItem.mana_pct)} mana` : ''}.
        {:else}
          nothing.
        {/if}
        <br />
        <span class="muted">Mana:</span>
        {#if manaItem}
          <strong>{manaItem.name}</strong> × {manaQty} · restores {pct(manaItem.mana_pct)} mana.
        {:else}
          nothing.
        {/if}
      </p>
      <p class="small">
        {#if cs.belt_item}You wear a <strong>{cs.belt_item}</strong>{:else}You wear no belt{/if}: <strong>{cs.belt_per_fight}</strong>
        use{cs.belt_per_fight === 1 ? '' : 's'} per fight from each slot, carries <strong>{cs.pouch_max}</strong> of each consumable.
      </p>
      {#each cs.shop.filter((k) => (cs.pouch[k.id] ?? 0) > 0) as k (k.id)}
        {@const on = isMana(k) ? cs.belt_mana === k.id : cs.belt === k.id}
        <div class="item">
          <BrewIcon k={k} size={28} />
          <span class="grow">{k.name} × {cs.pouch[k.id]} <span class="muted small">{isOther(k) ? 'from the Items panel' : isMana(k) ? 'mana' : 'medicine'}</span></span>
          {#if isOther(k)}<span class="muted small">in fights</span>
          {:else if on}<span class="good small">on belt</span>
            <button class="small" disabled={game.busy} onclick={() => equipBelt(null, isMana(k) ? 'mana' : 'heal')}>Take off</button>
          {:else}<button class="small" disabled={game.busy} onclick={() => equipBelt(k.id, isMana(k) ? 'mana' : 'heal')}>Put on belt</button>{/if}
        </div>
      {/each}
    </div>
    <div class="panel">
      <h3>For sale<Info>Stronger salves, draughts and flasks are brewed by alchemists at the Herb Garden, never sold here.</Info></h3>
      {#each cs.shop.filter((k) => !k.brewed_only) as k (k.id)}
        {@const n = qty[k.id] ?? 5}
        {@const locked = k.min_level > c.level}
        <TradeRow why={!locked && gold < k.price * n ? __t('Not enough gold.') : ''}>
          {#snippet pic()}<BrewIcon k={k} size={40} />{/snippet}
          {#snippet name()}{k.name}{/snippet}
          {#snippet sub()}{num(k.price)}g each{locked ? ` · needs lv ${k.min_level}` : ''}{/snippet}
          <div>{effectText(k)}{isMana(k) ? ' · mana slot' : isOther(k) ? ' · use from the Items panel in a fight' : ''}</div>
          {#if k.flavor}<div class="muted"><em>{k.flavor}</em></div>{/if}
          {#snippet left()}<select aria-label="How many" value={n} onchange={(e) => (qty[k.id] = Number((e.target as HTMLSelectElement).value))}>
              {#each [1, 5, 10, 20] as o (o)}<option value={o}>{o}</option>{/each}
            </select>{/snippet}
          {#snippet act()}<button disabled={game.busy || locked || gold < k.price * n} onclick={() => buyConsumable(k.id, n, k.name)}>Buy {num(k.price * n)}g</button>{/snippet}
        </TradeRow>
      {/each}
    </div>
  {:else if shown === 'smith'}
    <Tabs label="Enhancement Center" tabs={EC_TABS} value={cityView.ec} onpick={(v) => (cityView.ec = v as typeof cityView.ec)} />
    {#if cityView.ec === 'enchant'}
    <div class="panel stack"><h3>Enchanting<Info>Put magic into gear with essence: cheap random enchants, or pick the stats yourself. Break unwanted gear into essence.</Info></h3><Enchanting /></div>
    {:else if cityView.ec === 'runes'}
    <div class="panel stack"><h3>Runes<Info>Inscribe runes, combine three into a stronger one, refine them and set them into your gear.</Info></h3><Runes /></div>
    {:else}
    <div class="panel">
      <div class="spread">
        <h3>Upgrades & repairs<Info>Each upgrade adds {Math.round(cs.upgrade_step * 100)}% to an item's base stats (attack, armor, attributes, bag slots, resource capacity, belt carry). There is no limit, but every level costs a lot more than the last (about 1.5 times, on top of the item's growing value). Belts also carry 4 more of each consumable per level and get an extra use per fight every second level. Rolled bonuses stay the same. Upgrades always succeed and raise the item's sale value. {#if inFight}<span class="bad">Finish your fight first.</span>{/if}</Info></h3>
        {#if totalRepair > 0}
          <button class="small" disabled={game.busy || gold < totalRepair} onclick={() => repair()}>Repair all ({num(totalRepair)}g)</button>
        {/if}
      </div>
      {#if gear.length === 0}<p class="muted small">You have no gear yet.</p>{:else}<ItemTools view={smithView} items={gear} placeholder="Search your gear" />{/if}
      {#each smithGroups as g (g.key)}
      {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      {#each g.items as e (e.id)}
        {@const u = up(e)}
        <div class="item">
          <ItemIcon e={e} size={32} title={e.equipped ? 'worn' : 'in your bag'} />
          {@render itemInfo(e)}
          <div class="row does">
            {#if e.repair_cost > 0}<button disabled={game.busy || gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {num(e.repair_cost)}g</button>{/if}
            {#if e.curse}<button class="liftc" disabled={game.busy || inFight || gold < (e.curse_lift ?? 0)} onclick={async () => { if (await confirm(`Lift the ${e.curse?.name} from ${e.name ?? e.item.name} for ${num(e.curse_lift)} gold?`)) void liftCurse(e.id); }}>☠ Lift curse · {num(e.curse_lift)}g</button>{/if}
            {#if cs.upgrade_max < 1000 && u.upgrade >= cs.upgrade_max}
              <span class="muted small">+{cs.upgrade_max} (max)</span>
            {:else}
              <button disabled={game.busy || inFight || gold < u.cost} onclick={() => doUpgrade(e)}>Upgrade to +{u.upgrade + 1} · {num(u.cost)}g</button>
            {/if}
          </div>
        </div>
      {/each}
      {/each}
    </div>
    {/if}
  {:else if shown === 'auction'}
    <AuctionHouse />
  {/if}
  {#if town && !walking && spot && TOWNSFOLK.some((p) => p.spot === spot.id)}
    <div class="panel stack"><h3>People here</h3><PeopleHere people={TOWNSFOLK.filter((p) => p.spot === spot.id)} compact /></div>
  {/if}
  {/if}
</div>

<style>
  .cursed { color: #d0644f; }
  .cursed.bargain { color: #d99a4e; }
  .liftc { border-color: #d0644f; color: #e58a77; }
  .subnav { display: flex; gap: 0.4rem; flex-wrap: wrap; margin-top: 0.5rem; }
  .subnav button { position: relative; }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .subnav.ec { margin: 0 0 0.6rem; }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  /* v0.39.3: phones: what the smith does with a piece fills the line under it. */
  @media (max-width: 860px) { .does { flex: 1 1 100%; } .does button { flex: 1; min-height: 2.8rem; } }
  .slot { width: 2.5rem; }
  .grow { flex: 1; min-width: 10rem; }
  .bonus { color: var(--uncommon); }
  .bonus.grand { color: #f0c45c; }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
  .gold { color: var(--accent); }
  .quest { padding: 0.6rem 0; border-bottom: 1px solid var(--line); }
  .quest:last-child { border-bottom: none; }
  .quest p { margin: 0.25rem 0; }
  .quest .row { margin-top: 0.4rem; }
  .quest.ready strong { color: var(--good); }
  .qmk { display: inline-grid; place-items: center; width: 1rem; height: 1rem; margin-left: 0.3rem; border-radius: 50%; background: var(--accent); color: #1a1408; font-size: max(0.7rem, var(--fs-min)); font-weight: 800; }
  .quest.beginner { padding: 0.6rem 0.7rem; margin: 0.4rem 0; border: 1px solid color-mix(in srgb, var(--good) 40%, var(--line)); border-left: 4px solid var(--good); border-radius: 10px; background: linear-gradient(135deg, color-mix(in srgb, var(--good) 8%, transparent), transparent 60%); }
  .board-ship { margin-top: 0.5rem; padding: 0.5rem 0.6rem; border: 1px dashed color-mix(in srgb, var(--accent) 60%, transparent); border-radius: 8px; display: grid; gap: 0.4rem; }
  .board-ship p { margin: 0; }
  .area { margin: 0.6rem 0 0.3rem; font-size: 0.95rem; }
  @media (max-width: 600px) { .intro { display: none; } }
  .districts { display: grid; grid-template-columns: repeat(auto-fit, minmax(5.2rem, 1fr)); gap: 0.35rem; margin-top: 0.6rem; }
  .district { display: flex; flex-direction: column; align-items: center; gap: 0.05rem; padding: 0.4rem 0.2rem; position: relative; min-width: 0; }
  .district.open { border-color: var(--accent); color: var(--accent); background: var(--panel-2); }
  .dicon { font-size: 1.25rem; line-height: 1; }
  .dname { font-size: 0.82rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
  .district .you { position: absolute; top: 0.15rem; right: 0.3rem; font-size: max(0.65rem, var(--fs-min)); }
  .district .dot { position: absolute; top: 0.3rem; left: 0.35rem; }
  .dblurb { margin: 0.4rem 0 0.4rem; }
  .sicon { display: inline-block; width: 1.3em; text-align: center; }
  .spots { display: grid; grid-template-columns: repeat(auto-fill, minmax(9.5rem, 1fr)); gap: 0.4rem; }
  .spot { display: flex; flex-direction: column; align-items: flex-start; text-align: left; gap: 0.1rem; padding: 0.45rem 0.6rem; position: relative; }
  .spot.at { border-color: var(--good); opacity: 1; }
  .spot.going { border-color: var(--accent); }
  .ph { display: flex; align-items: center; gap: 0.5rem; }
  .sname { display: inline-flex; align-items: center; gap: 0.4rem; font-weight: 600; max-width: 100%; min-width: 0; overflow-wrap: anywhere; }
  /* v0.26.2: a long building name ("Городські ворота 💬") wraps inside its card instead of pushing the 💬 past the screen edge. */
  .spot > * { max-width: 100%; }
  .sname :global(svg), .sname .talk, .sname .qmk, .sname .dot { flex: none; }
  .wk { display: grid; gap: 0.3rem; }
  .strip { --hs-gap: 0.3rem; display: flex; gap: 0.35rem; align-items: center; }
  .strip .grow { min-width: 0; }
  .sb { display: inline-flex; align-items: center; gap: 0.35rem; flex: none; min-height: 2.3rem; padding: 0.2rem 0.65rem 0.2rem 0.4rem; border-radius: 999px; font-size: 0.88rem; white-space: nowrap; }
  .sb.at { opacity: 1; border-color: var(--good); background: rgba(40, 60, 30, 0.55); }
  .sb .d { width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .sall { flex: none; min-height: 2.3rem; padding: 0.2rem 0.7rem; border-radius: 999px; color: var(--accent); }
  .tiles { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.45rem; }
  .tiles .spot { border-radius: 10px; padding: 0.5rem 0.6rem; min-height: 3.6rem; }
  .tiles .spot .sicon { font-size: 1.3rem; width: 1.6em; }
  .tiles .spot.at { box-shadow: inset 0 0 0 1px var(--good); background: rgba(40, 60, 30, 0.55); }
  .away { margin: 0.2rem 0.2rem 0; }
  .talk { font-size: 0.8em; font-weight: normal; }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
  .law { color: var(--accent); }
  .switch-row { display: flex; flex-wrap: wrap; gap: 0.35rem; margin-top: 0.35rem; }
</style>
