<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  import { screen } from '../lib/screen.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import SellTag from './SellTag.svelte';
  import FallenBoard from './FallenBoard.svelte';
  import { __t, U } from '../lib/i18n/index.svelte';
  import { cityAt } from '../lib/settlement.svelte';
  import { guild } from '../lib/guild.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { conIcon, effectText, isMana, isOther } from '../lib/consumables';
  import { itemGlyph } from '../lib/icons';
  import { onMount } from 'svelte';
  import { catchUp, game, liftCurse, repair, serverNow, switchRole, switchSpec } from '../lib/game.svelte';
  import { SPEC_COLORS } from '../lib/types';
  import {
    SHOPKEEPERS,
    type ShopNpc,
    NPCS,
    TRAINERS,
    abandonQuest,
    questGoal,
    questPlace,
    acceptQuest,
    buyConsumable,
    city,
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
  } from '../lib/city.svelte';
  import { TOWNSFOLK, loadHeard, newAt } from '../lib/townsfolk.svelte';
  import PeopleHere from './PeopleHere.svelte';
  import StoryTag from './StoryTag.svelte';
  import { STORY } from '../lib/storyline';
  import Guild from './Guild.svelte';
  import Stable from './Stable.svelte';
  import Tavern from './Tavern.svelte';
  import Shop from './Shop.svelte';
  import AuctionHouse from './AuctionHouse.svelte';
  import JunkDealer from './JunkDealer.svelte';
  import Grocer from './Grocer.svelte';
  import TradePost from './TradePost.svelte';
  import Kitchen from './Kitchen.svelte';
  import RoyalCourt from './RoyalCourt.svelte';
  import Embassy from './Embassy.svelte';
  import Charters from './Charters.svelte';
  import SiegeEngines from './SiegeEngines.svelte';
  const CHARTER_PROFS = ['smithing', 'woodworking', 'leatherworking', 'tailoring', 'alchemy', 'gemcutting', 'enchanting', 'cooking', 'mining', 'woodcutting', 'herbalism', 'skinning', 'fishing'];
  import { baseStats, bonusList, curseList } from '../lib/itemtext';
  import Workshop from './Workshop.svelte';
  import Trainings from './Trainings.svelte';
  import { MASTER_NAME, PROF_LABEL, profLevel, profXpFor } from '../lib/types';
  import Enchanting from './Enchanting.svelte';
  import Runes from './Runes.svelte';
  import CityWorks from './CityWorks.svelte';
  import ArtSlot from './ArtSlot.svelte';
  import { artSlug, artUrl } from '../lib/art';
  import { CLASSES, itemTier, rarityName, SLOTS, STAT_NAMES, className, consumableText, describeBonus, mountMul, type BonusKey, type InventoryEntry, type StatId } from '../lib/types';

  // v0.12.7: on the unified map each district is an area; its panel shows City with `area` set.
  let { area }: { area?: District } = $props();
  type View = 'smith' | 'apothecary' | 'quests' | 'auction';
  let view = $state<View>((localStorage.getItem('tv-city-view') as View) || 'quests');
  $effect(() => localStorage.setItem('tv-city-view', view));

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
  // v0.7.1: a guild's city (a settlement that is a town).
  const gcity = $derived(cityAt(c.location));
  const mineCity = $derived(!!gcity && gcity.guild_id === guild.mine?.guild?.id);
  const inCity = $derived(!town || !!here?.city);
  const spots = $derived(city.spots.filter((s) => s.city === c.location));
  const townSpots = $derived(spots.filter((s) => s.area === 'town'));
  const hallSpots = $derived(spots.filter((s) => s.area === 'class_hall'));
  const marketSpots = $derived(spots.filter((s) => s.area === 'market'));
  /** v0.13.1: line icons per district (PlaceIcon keys). */
  const DGLYPH: Record<string, string> = { square: 'gate', market: 'auction', crafts: 'workshop', hall: 'trainer', masters: 'master' };
  let district = $state<District | null>(null);
  const spot = $derived(spots.find((s) => s.id === (town?.spot ?? c.city_spot)) ?? spots.find((s) => s.kind === 'gate'));
  const walking = $derived(c.action === 'walk');
  // v0.22.17: on phones, once you stand at a building its district shows one line (where you are) and the
  // building itself comes right under it; the other buildings open from that line.
  let tilesOpen = $state(false);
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
  const EC_TABS = [{ id: 'upgrade', label: '⚒ Upgrades & repairs' }, { id: 'enchant', label: '✧ Enchanting' }, { id: 'runes', label: 'ᚱ Runes' }] as const;
  // v0.28.9: the building you stand in shows its own painting instead of the district's, never both.
  const SPOT_ART: Record<string, string> = {
    guild: 'scene-guild', stable: 'scene-stable', tavern: 'scene-tavern', junk: 'scene-junk-dealer', grocer: 'scene-grocer',
    market: 'scene-trade-post', embassy: 'scene-embassy', kitchen: 'scene-kitchen', court: 'scene-royal-court',
    trainer: 'scene-trainer', shop: 'scene-shop', auction: 'scene-auction',
  };
  const spotArt = $derived.by(() => {
    const k = shown === 'craft' ? (spot?.station === 'alchemy' ? 'scene-alchemy' : 'scene-workshop')
      : shown === 'smith' ? (ecTab === 'enchant' ? 'scene-enchanting' : ecTab === 'runes' ? 'scene-runes' : 'scene-workshop')
      : shown === 'master' ? (['woodworking', 'alchemy'].includes(spot?.npc as string) ? 'scene-siege-engines' : CHARTER_PROFS.includes(spot?.npc as string) ? 'scene-charters' : 'scene-trainer')
      : SPOT_ART[shown as string];
    return k && artUrl(k) ? k : null;
  });
  let ecTab = $state<(typeof EC_TABS)[number]['id']>((localStorage.getItem('tv-ec-tab') as 'upgrade') || 'upgrade');
  $effect(() => localStorage.setItem('tv-ec-tab', ecTab));
  type Shown = 'quests' | 'apothecary' | 'smith' | 'auction' | 'trainer' | 'gate' | 'guild' | 'stable' | 'shop' | 'craft' | 'tavern' | 'junk' | 'master' | 'grocer' | 'kitchen' | 'court' | 'market' | 'embassy';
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
    : s.kind === 'court' ? ((s.npc as string | null) === 'ashcross' ? __t('The Speaker of the Council') : __t('The Herald of the Crown'))
    : s.kind === 'shop' && s.npc && s.npc in SHOPKEEPERS ? SHOPKEEPERS[s.npc as ShopNpc].name
    : s.kind === 'trainer' && s.npc ? TRAINERS[s.npc as TrainerNpc].name
    : s.kind === 'quests' && s.npc && NPCS[s.npc as QuestNpc].name !== s.name ? NPCS[s.npc as QuestNpc].name : null;
  const aClass = (id: TrainerNpc) => `${id === 'arcanist' ? 'an' : 'a'} ${CLASSES[id].name}`;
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
  const goal = (q: Pick<Quest, 'kind' | 'need' | 'target'>) => {
    const where = questPlace(q);
    return questGoal(q) + (where && q.kind !== 'land' ? ` · ${q.kind === 'kill' ? 'at' : 'in'} ${where}` : '');
  };
  function rewards(q: Quest): string {
    const r = [`${q.reward_gold} gold`, `${q.reward_xp} XP`];
    if (q.reward_item) r.push(q.reward_item);
    if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
    if (q.reward_relic) r.push(__t('keepsake: {0}', [q.reward_relic]));
    return r.join(' · ');
  }
  const activeCount = $derived(cs ? cs.quests.filter((q) => q.status === 'active' || q.status === 'ready').length : 0);
  const readyCount = $derived(cs ? cs.quests.filter((q) => q.status === 'ready').length : 0);
  // The board lists what you hold first, then Wanted notices and land bounties nearest your level.
  const byNpc = (npc: QuestNpc) => {
    const list = cs ? cs.quests.filter((q) => q.npc === npc) : [];
    if (npc !== 'board') return list;
    const held = (q: Quest) => (q.status === 'ready' ? 0 : q.status === 'active' ? 1 : 2);
    return [...list].sort((x, y) => held(x) - held(y) || Math.abs(x.min_level - c.level) - Math.abs(y.min_level - c.level) || x.min_level - y.min_level);
  };
  let boardAll = $state(false);
  const waitText = (iso: string) => {
    const ms = new Date(iso).getTime() - Date.now();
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
    <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)} {e.item.slot} · Tier {itemTier(e.item)}{e.item.min_level > 1 ? ` · lv ${e.item.min_level}` : ''}</span>
    <div class="muted small">{baseStats(e)}</div>
    {#each bonusList(e) as b (b)}<div class="small bonus">{b}</div>{/each}
    {#if e.curse}<div class="small cursed" title={e.curse.blurb}>☠ {e.curse.name}: {curseList(e).join(', ')}</div>{/if}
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
          {#each myInitiations as q (q.id)} {q.title}: {q.progress}/{q.need}.{/each}
        </p>
      {/if}
      <div class="row"><button class="primary" onclick={() => (game.mapOpen = true)}>🗺 World map</button></div>
    </div>
  {:else}
  {#if here && !area}<ArtSlot slot={`city-${artSlug(here.name)}`} />{/if}
  {#if area && town}
    {@const d = DISTRICTS.find((x) => x.id === area)!}
    <ArtSlot slot={spotArt ?? `district-${area}`} />
    <div class="district-card d-{area}">
      <div class="dhead">
        <span class="dbig"><PlaceIcon name={DGLYPH[d.id]} size={44} /></span>
        <div class="grow">
          <div class="dtitle">{d.name}</div>
          <div class="small dsub">{d.blurb}</div>
        </div>
        <span class="small gold">{gold.toLocaleString()} g</span>
      </div>
      {#if walking}
        <div class="spread small"><span>Walking to <strong>{target ? __t(target.name) : '…'}</strong></span><span>{walkLeft}s</span></div>
        <div class="bar"><div style="width:{walkProgress * 100}%; background: var(--accent)"></div></div>
      {/if}
      {#if screen.phone && !walking && spot && districtOf(spot) === area && spot.kind !== 'gate' && !tilesOpen}
        <button class="herebar" onclick={() => (tilesOpen = true)} aria-expanded="false">
          <PlaceIcon {spot} size={26} />
          <span class="grow"><strong>{__t(spot.name)}</strong>{#if sellsAt(spot)}{' '}<SellTag what={sellsAt(spot)!} />{/if}</span>
          <span class="small other">Other buildings ▾</span>
        </button>
      {:else}
        <div class="tiles">{#each spots.filter((s) => districtOf(s) === area) as s (s.id)}{@render spotButton(s)}{/each}</div>
        {#if tilesOpen}<button class="link small" onclick={() => (tilesOpen = false)}>Hide the list ▴</button>{/if}
      {/if}
    </div>
  {:else}
  <div class="panel hero-panel">
    {#if gcity}
      <h2>{gcity.name} <span class="muted small">· city of {gcity.guild_name} [{gcity.guild_tag}]</span></h2>
      <p class="muted small intro tuck">
        A guild city: its shops, smithy, auction house and workshop serve anyone{gcity.policy && !gcity.policy.open ? ' in its guild' : ''}. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
      </p>
      {#if gcity.policy}
        <p class="small law">⚖ {mineCity ? 'Your guild pays no taxes here.' : `Taxes on what you spend here: shops ${Math.round(gcity.policy.shop_tax * 1000) / 10}%, auctions ${Math.round(gcity.policy.auction_tax * 1000) / 10}%, crafting ${Math.round(gcity.policy.craft_tax * 1000) / 10}%. Road toll into the land: ${gcity.policy.toll} gold.`}</p>
      {/if}
    {:else}
    <h2>{town ? (here?.name ?? 'Hearthmoor') : 'Hearthmoor'} <span class="muted small">· the Starting City</span></h2>
    <p class="muted small intro tuck">
      The last walls before the thorns. Mend your gear, stock your belt, take work from the townsfolk, trade with other
      adventurers and find your calling in the class hall. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
    </p>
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
    <div class="panel"><p class="muted">The city gates are still being built. (The server has not been updated for this version yet.)</p></div>
  {:else if shown === 'gate'}
    <div class="panel stack">
      {#if walking}
        <p class="muted small">On your way. You can do nothing else until you get there, but it only takes a moment.</p>
      {:else}
        <h3 class="ph">{#if spot}<PlaceIcon {spot} size={30} />{/if} {spot ? __t(spot.name) : 'City gate'}</h3>
        <p class="muted small">{spot?.blurb ?? ''} To leave, pick a path below, or open the world map for the long roads.</p>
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
  {:else if shown === 'trainer' && trainer}
    {@const t = TRAINERS[trainer]}
    {@const mine = c.class === trainer}
    <div class="panel stack">
      <div class="spread"><h3>{t.name}</h3><span class="muted small">{CLASSES[trainer].name} trainer</span></div>
      <p class="muted small"><em>{t.blurb}</em></p>
      <p class="small">{CLASSES[trainer].blurb}</p>
      {#if mine}
        <p class="small good">You are {aClass(trainer)}. Your trainer can undo your training, for a price, and teaches the drills below.</p>
        <Trainings master={trainer} kind="class" />
      {:else if initiation}
        {@const q = initiation}
        {@const switching = !!c.class}
        <div class="quest" class:ready={q.status === 'ready'}>
          <strong>Initiation: {q.title}</strong>
          <p class="small"><em>“{q.intro}”</em></p>
          <div class="small">{goal(q)}</div>
          {#if q.status}
            <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
            <div class="small muted">{q.progress}/{q.need}</div>
          {/if}
          <div class="small muted">Reward: become {aClass(trainer)} · {q.reward_gold} gold · {q.reward_xp} XP · {CLASSES[trainer].name} weapon and first class skill</div>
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
                onclick={async () => { if (!switching || await confirm(`Pay ${town?.class_switch_cost} gold and become ${aClass(trainer)}?`)) void claimQuest(q.id); }}>
                {switching ? `Switch class (${town?.class_switch_cost.toLocaleString()}g)` : `Become ${aClass(trainer)}`}
              </button>
            {:else if q.status === 'active'}
              <button class="small" disabled={game.busy} onclick={() => abandonQuest(q.id)}>Abandon</button>
            {:else}
              <button class="primary" disabled={game.busy || activeCount >= cs.quest_max_active} onclick={() => acceptQuest(q.id)}>Accept</button>
            {/if}
          </div>
        </div>
      {/if}
    </div>
    {#if mine || (!c.class && (town?.stats_spent ?? 0) > 0)}
      <div class="panel stack">
        <h3>Training</h3>
        <p class="muted small tuck">
          {mine ? 'Only your own class trainer can reset you.' : 'Without a class any trainer can reset your stats.'} Each reset costs
          25 gold per level.
        </p>
        <div class="item">
          <div class="grow">
            <strong>Reset stats</strong>
            <div class="small muted">Back to the {className(c.class)} base. {town?.stats_spent ?? 0} spent point{town?.stats_spent === 1 ? '' : 's'} come back to spend on the Hero tab.</div>
          </div>
          <button disabled={game.busy || !town?.stats_spent || gold < (town?.reset_stats_cost ?? 0)}
            onclick={async () => { if (await confirm(`Reset your stats for ${town?.reset_stats_cost} gold?`)) void resetStats(); }}>Reset {town?.reset_stats_cost}g</button>
        </div>
        {#if mine}
          <div class="item">
            <div class="grow">
              <strong>Reset passive tree and specialization</strong>
              <div class="small muted">All {town?.tree_spent ?? 0} passive point{town?.tree_spent === 1 ? '' : 's'} back, and you can pick a new specialization.</div>
            </div>
            <button disabled={game.busy || (!town?.tree_spent && !c.subclass) || gold < (town?.reset_tree_cost ?? 0)}
              onclick={async () => { if (await confirm(`Reset your skill tree and specialization for ${town?.reset_tree_cost} gold?`)) void resetTree(); }}>Reset {town?.reset_tree_cost}g</button>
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
                <div class="small muted">Now: <strong>{curRole?.name ?? c.role}</strong>. Its skills wait until you return, and your specialization is dropped with it: you choose a new one under the new subclass. {spendCost}g.</div>
                <div class="switch-row">
                  {#each game.roles.filter((x) => x.class === c.class && x.id !== c.role) as x (x.id)}
                    <button class="small" disabled={game.busy || gold < spendCost}
                      onclick={async () => { if (await confirm(`Leave the ${curRole?.name ?? 'old path'} and become a ${x.name} for ${spendCost} gold? Your specialization is dropped.`)) void switchRole(x.id); }}>{x.name} ({x.role})</button>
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
                  <div class="small muted">Now: <strong>{__t(curName)}</strong>. Your tree and the rest stay; nodes and masteries that need {__t(curName)} come off (their points come back) and its skills wait until you return. {spendCost}g.</div>
                  <div class="switch-row">
                    {#each specs.filter((x) => x.id !== c.subclass && x.id !== c.subclass2) as x (x.id)}
                      <button class="small" style="border-color:{SPEC_COLORS[specs.findIndex((y) => y.id === x.id) % SPEC_COLORS.length]}" disabled={game.busy || gold < spendCost}
                        onclick={async () => { if (await confirm(`Switch from ${curName} to ${x.name} for ${spendCost} gold?`)) void switchSpec(which, x.id); }}>{__t(x.name)}</button>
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
    <Tavern title={spot ? __t(spot.name) : 'Tavern'} />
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
  {:else if shown === 'court'}
    <RoyalCourt />
    <div class="panel"><Charters /></div>
  {:else if shown === 'master' && spot?.npc}
    {@const pid = spot.npc as string}
    {@const lv = profLevel(game.me?.profs?.[pid])}
    {@const xp = game.me?.profs?.[pid] ?? 0}
    <div class="panel stack">
      <div class="spread"><h3>{MASTER_NAME[pid] ?? spot.name}</h3><span class="muted small">{spot.name}</span></div>
      {#if spot.blurb}<p class="muted small"><em>{spot.blurb}</em></p>{/if}
      <div class="small">Your {PROF_LABEL[pid] ?? pid}: <strong>level {lv}</strong>{#if lv < 100} <span class="muted">· {(xp - profXpFor(lv)).toLocaleString()} / {(profXpFor(lv + 1) - profXpFor(lv)).toLocaleString()} XP to level {lv + 1}</span>{/if}</div>
      {#if lv < 100}<div class="bar thin"><div style="width:{Math.min(100, ((xp - profXpFor(lv)) / (profXpFor(lv + 1) - profXpFor(lv))) * 100)}%;background:var(--good)"></div></div>{/if}
      <Trainings master={pid} kind="prof" />
    </div>
    {#if CHARTER_PROFS.includes(pid)}<div class="panel"><Charters prof={pid} /></div>{/if}
    {#if pid === 'woodworking' || pid === 'alchemy'}<div class="panel"><SiegeEngines prof={pid} /></div>{/if}
  {:else if shown === 'shop' && spot?.npc && spot.npc in SHOPKEEPERS}
    <Shop npc={spot.npc as ShopNpc} title={__t(spot.name)} />
  {:else if shown === 'quests'}
    <p class="muted small">Quests in progress: {activeCount}/{cs.quest_max_active} (see the <button class="link small" onclick={() => (game.wantTab = 'quests')}>Quests tab</button>). Wins count from the moment you accept, in manual and auto fights alike.</p>
    {#each questNpcs as npc (npc)}
      {@const list = byNpc(npc)}
      {@const teller = TOWNSFOLK.find((p) => (p.gives ?? []).includes(npc))}
      <div class="panel">
        <div class="spread"><h3>{NPCS[npc].name}</h3><span class="row"><span class="muted small">{NPCS[npc].role}</span>{#if teller}<button class="small" onclick={() => (dialogue.with = teller.id)}>💬 Talk</button>{/if}</span></div>
        <p class="muted small"><em>{NPCS[npc].blurb}</em></p>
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
            <p class="small"><em>“{q.intro}”</em></p>
            <div class="small">{goal(q)}</div>
            {#if q.status === 'active' || q.status === 'ready'}
              <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
              <div class="small muted">{q.progress}/{q.need}</div>
            {/if}
            <div class="small muted">Reward: {rewards(q)}</div>
            <div class="row">
              {#if q.status === 'ready'}
                <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
              {:else if q.status === 'active'}
                <button class="small" disabled={game.busy} onclick={() => abandonQuest(q.id)}>Abandon</button>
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
      <Workshop npc={spot.npc} station={spot.station} />
    {/if}
  {:else if shown === 'apothecary'}
    <div class="panel">
      <h3>Your belt</h3>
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
      <p class="muted small tuck">
        Your belt has two slots. The medicine slot holds bandages, salves and tonics; the mana slot holds mana potions. In a fight each slot has its own
        button. Auto-combat uses medicine at your heal threshold, and drinks a mana potion when skills are on and your mana is under 30%.
        Consumables sit in your pouch and take no bag space. Better belts (loot, the auction house, Smith upgrades) give more uses per fight and
        carry more. Change belts on the Hero tab.
      </p>
      {#each cs.shop.filter((k) => (cs.pouch[k.id] ?? 0) > 0) as k (k.id)}
        {@const on = isMana(k) ? cs.belt_mana === k.id : cs.belt === k.id}
        <div class="item">
          <ItemIcon kind={conIcon(k)[0]} tint={conIcon(k)[1]} size={28} />
          <span class="grow">{k.name} × {cs.pouch[k.id]} <span class="muted small">{__t(isOther(k) ? 'from the Items panel' : isMana(k) ? 'mana' : 'medicine')}</span></span>
          {#if isOther(k)}<span class="muted small">in fights</span>
          {:else if on}<span class="good small">on belt</span>
            <button class="small" disabled={game.busy} onclick={() => equipBelt(null, isMana(k) ? 'mana' : 'heal')}>Take off</button>
          {:else}<button class="small" disabled={game.busy} onclick={() => equipBelt(k.id, isMana(k) ? 'mana' : 'heal')}>Put on belt</button>{/if}
        </div>
      {/each}
    </div>
    <div class="panel">
      <h3>Apothecary</h3>
      {#each cs.shop.filter((k) => !k.brewed_only) as k (k.id)}
        {@const n = qty[k.id] ?? 5}
        {@const locked = k.min_level > c.level}
        <div class="item">
          <ItemIcon kind={conIcon(k)[0]} tint={conIcon(k)[1]} size={32} />
          <div class="grow">
            <strong>{k.name}</strong> <span class="muted small">{k.price}g each{locked ? ` · needs lv ${k.min_level}` : ''}</span>
            <div class="small">{effectText(k)}{isMana(k) ? ' · mana slot' : isOther(k) ? ' · use from the Items panel in a fight' : ''}</div>
            {#if k.flavor}<div class="muted small"><em>{k.flavor}</em></div>{/if}
          </div>
          <div class="row">
            <select class="small" aria-label="How many" value={n} onchange={(e) => (qty[k.id] = Number((e.target as HTMLSelectElement).value))}>
              {#each [1, 5, 10, 20] as o (o)}<option value={o}>{o}</option>{/each}
            </select>
            <button disabled={game.busy || locked || gold < k.price * n} onclick={() => buyConsumable(k.id, n, k.name)}>Buy {k.price * n}g</button>
          </div>
        </div>
      {/each}
      <p class="small muted">Stronger salves, draughts and flasks are brewed by alchemists at the Herb Garden, never sold here.</p>
    </div>
  {:else if shown === 'smith'}
    <div class="subnav ec">
      {#each EC_TABS as t (t.id)}<button class:active={ecTab === t.id} onclick={() => (ecTab = t.id)}>{t.label}</button>{/each}
    </div>
    {#if ecTab === 'enchant'}
    <div class="panel stack"><h3>✧ Enchanting</h3><p class="small muted">Put magic into gear with essence: cheap random enchants, or pick the stats yourself. Break unwanted gear into essence.</p><Enchanting /></div>
    {:else if ecTab === 'runes'}
    <div class="panel stack"><h3>ᚱ Runes</h3><p class="small muted">Inscribe runes, combine three into a stronger one, refine them and set them into your gear.</p><Runes /></div>
    {:else}
    <div class="panel">
      <div class="spread">
        <h3>Upgrades & repairs</h3>
        {#if totalRepair > 0}
          <button class="small" disabled={game.busy || gold < totalRepair} onclick={() => repair()}>Repair all ({totalRepair}g)</button>
        {/if}
      </div>
      <p class="muted small tuck">
        Each upgrade adds {Math.round(cs.upgrade_step * 100)}% to an item's base stats (attack, armor, attributes, bag slots, resource capacity, belt carry). There is no limit, but every level costs a lot more than the last (about 1.5 times, on top of the item's growing value). Belts also carry 4 more of each consumable per level and get an extra use per fight every second level.
        Rolled bonuses stay the same. Upgrades always succeed and raise the item's sale value.
        {#if inFight}<span class="bad">Finish your fight first.</span>{/if}
      </p>
      {#if gear.length === 0}<p class="muted small">You have no gear yet.</p>{:else}<ItemTools view={smithView} items={gear} placeholder="Search your gear" />{/if}
      {#each smithGroups as g (g.key)}
      {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      {#each g.items as e (e.id)}
        {@const u = up(e)}
        <div class="item">
          <ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={32} title={__t(e.equipped ? 'worn' : 'in your bag')} />
          {@render itemInfo(e)}
          <div class="row">
            {#if e.repair_cost > 0}<button disabled={game.busy || gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {e.repair_cost}g</button>{/if}
            {#if e.curse}<button class="liftc" disabled={game.busy || inFight || gold < (e.curse_lift ?? 0)} onclick={async () => { if (await confirm(`Lift the ${e.curse?.name} from ${e.name ?? e.item.name} for ${e.curse_lift} gold?`)) void liftCurse(e.id); }}>☠ Lift curse · {e.curse_lift?.toLocaleString()}g</button>{/if}
            {#if cs.upgrade_max < 1000 && u.upgrade >= cs.upgrade_max}
              <span class="muted small">+{cs.upgrade_max} (max)</span>
            {:else}
              <button disabled={game.busy || inFight || gold < u.cost} onclick={() => doUpgrade(e)}>Upgrade to +{u.upgrade + 1} · {u.cost}g</button>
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
  .liftc { border-color: #d0644f; color: #e58a77; }
  .subnav { display: flex; gap: 0.4rem; flex-wrap: wrap; margin-top: 0.5rem; }
  .subnav button { position: relative; }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .subnav.ec { margin: 0 0 0.6rem; }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  .slot { width: 2.5rem; }
  .grow { flex: 1; min-width: 10rem; }
  .bonus { color: var(--uncommon); }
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
  /* v0.12.7: a district of the city as an area on the unified map */
  .district-card { border-radius: 12px; padding: 0.7rem; border: 1px solid var(--line); background: linear-gradient(160deg, var(--dc, #3a3020) 0%, var(--panel) 70%); }
  .d-square { --dc: #4a3c22; } .d-market { --dc: #24403a; } .d-crafts { --dc: #4a2f22; } .d-hall { --dc: #2f2c4a; } .d-masters { --dc: #23404a; }
  .dhead { display: flex; align-items: center; gap: 0.6rem; margin-bottom: 0.55rem; }
  .dbig { display: grid; place-items: center; flex: none; }
  .dtitle { font-size: 1.1rem; font-weight: 700; letter-spacing: 0.03em; }
  .dsub { color: #cfc4ad; }
  .herebar { display: flex; align-items: center; gap: 0.55rem; width: 100%; text-align: left; min-height: 3rem; background: rgba(40, 60, 30, 0.55); border-color: var(--good); border-radius: 10px; }
  .herebar .grow { flex: 1; min-width: 0; }
  .herebar .other { flex: none; color: var(--accent); }
  @media (max-width: 860px) {
    .district-card { padding: 0.55rem; }
    .dhead { margin-bottom: 0.4rem; }
    .dhead .dsub, .dhead .gold { display: none; }
    .dhead .dbig :global(svg) { width: 30px; height: 30px; }
    .tiles .spot { min-height: 3.6rem; }
  }
  .tiles { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.45rem; }
  .tiles .spot { background: rgba(20, 18, 15, 0.75); border-radius: 10px; padding: 0.55rem 0.6rem; min-height: 4.4rem; }
  .tiles .spot .sicon { font-size: 1.3rem; width: 1.6em; }
  .tiles .spot.at { box-shadow: inset 0 0 0 1px var(--good); background: rgba(40, 60, 30, 0.55); }
  .away { margin: 0.2rem 0.2rem 0; }
  .talk { font-size: 0.8em; font-weight: normal; }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
  .law { color: var(--accent); }
  .switch-row { display: flex; flex-wrap: wrap; gap: 0.35rem; margin-top: 0.35rem; }
</style>
