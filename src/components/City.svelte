<script lang="ts">
  import { __t, U } from '../lib/i18n/index.svelte';
  import { cityAt } from '../lib/settlement.svelte';
  import { guild } from '../lib/guild.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { conIcon, effectText, isMana, isOther } from '../lib/consumables';
  import { itemGlyph } from '../lib/icons';
  import { onMount } from 'svelte';
  import { catchUp, game, repair, serverNow, switchSpec } from '../lib/game.svelte';
  import { SPEC_COLORS } from '../lib/types';
  import {
    SHOPKEEPERS,
    type ShopNpc,
    NPCS,
    TRAINERS,
    abandonQuest,
    acceptQuest,
    auctionCut,
    auctionFee,
    browse,
    buyConsumable,
    buyListing,
    cancelListing,
    city,
    claimQuest,
    equipBelt,
    listItem,
    loadCity,
    resetStats,
    resetTree,
    upgradeItem,
    walkSeconds,
    walkTo,
    type CitySpot,
    type Initiation,
    type Listing,
    type Quest,
    type QuestNpc,
    type TrainerNpc,
  } from '../lib/city.svelte';
  import { TOWNSFOLK, loadHeard, newAt } from '../lib/townsfolk.svelte';
  import Talk from './Talk.svelte';
  import Guild from './Guild.svelte';
  import Stable from './Stable.svelte';
  import Tavern from './Tavern.svelte';
  import Shop from './Shop.svelte';
  import Workshop from './Workshop.svelte';
  import CityWorks from './CityWorks.svelte';
  import { CLASSES, SLOTS, STAT_NAMES, className, consumableText, describeBonus, mountMul, type BonusKey, type InventoryEntry, type StatId } from '../lib/types';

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
  // v0.6.4 city redesign: four districts with icons, one open at a time, so the services stay easy to find.
  type District = 'square' | 'market' | 'crafts' | 'hall';
  const DISTRICTS: { id: District; name: string; icon: string; blurb: string }[] = [
    { id: 'square', name: 'Square', icon: '⛲', blurb: 'The gate, quests, the guild hall, the tavern and the townsfolk.' },
    { id: 'market', name: 'Market', icon: '🏪', blurb: 'Shops, arrows, medicine and the auction house.' },
    { id: 'crafts', name: 'Crafts', icon: '⚒', blurb: 'Repairs and upgrades, the Workshop, horses and herbs.' },
    { id: 'hall', name: 'Class hall', icon: '🏛', blurb: 'Trainers: classes, specializations and resets.' },
  ];
  const districtOf = (s: CitySpot): District =>
    s.area === 'class_hall' ? 'hall'
    : s.area === 'market' || s.kind === 'auction' || s.kind === 'apothecary' ? 'market'
    : s.kind === 'smith' || s.kind === 'craft' || s.kind === 'stable' || s.id === 'hm_herbs' ? 'crafts'
    : 'square';
  const SPOT_ICON: Record<string, string> = {
    gate: '🚪', quests: '📜', apothecary: '⚗', smith: '🔨', auction: '⚖', trainer: '🎓', guild: '🛡', stable: '🐎', shop: '🛒', craft: '⚒', tavern: '🍺',
  };
  const iconOf = (s: CitySpot) =>
    s.npc === 'fletcher' ? '🏹' : s.npc === 'armorer' ? '🛡' : s.npc === 'weaponsmith' ? '⚔' : s.npc === 'curios' ? '🔮' : s.id === 'hm_herbs' ? '🌿' : SPOT_ICON[s.kind] ?? '•';
  let district = $state<District | null>(null);
  const spot = $derived(spots.find((s) => s.id === (town?.spot ?? c.city_spot)) ?? spots.find((s) => s.kind === 'gate'));
  const walking = $derived(c.action === 'walk');
  const target = $derived(walking ? spots.find((s) => s.id === (town?.walk_to ?? c.walk_to)) : undefined);
  const openDistrict = $derived<District>(district ?? (spot ? districtOf(target ?? spot) : 'square'));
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
  let lastArrive = 0;
  $effect(() => {
    if (walkEnd && now >= walkEnd + 200 && lastArrive !== walkEnd && !game.busy) {
      lastArrive = walkEnd;
      void catchUp().then(loadCity);
    }
  });

  type Shown = 'quests' | 'apothecary' | 'smith' | 'auction' | 'trainer' | 'gate' | 'guild' | 'stable' | 'shop' | 'craft' | 'tavern';
  const shown = $derived<Shown>(town ? (walking ? 'gate' : (spot?.kind ?? 'gate')) : view);
  const spotNpc = (s: CitySpot) =>
    s.kind === 'craft' ? __t('Tilda Brandt')
    : s.kind === 'tavern' ? __t('Marda Fenn')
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
  const statIds: StatId[] = ['str', 'agi', 'intellect', 'vit'];
  function baseStats(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`+${Math.round(t.atk * q)} attack`);
    if (t.def) parts.push(`+${Math.round(t.def * q)} armor`);
    for (const s of statIds) if (t[s]) parts.push(`+${Math.round(t[s] * q)} ${STAT_NAMES[s]}`);
    if (t.speed) parts.push(`+${t.speed} attack speed`);
    if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} bag slots`);
    if (t.mount_speed) parts.push(`+${Math.round(Number(t.mount_speed) * 100)}% travel speed`);
    if (t.slot === 'belt') {
      const up = e.upgrade ?? Number(e.name?.match(/ \+(\d+)$/)?.[1] ?? 0);
      const legend = ['legendary', 'mythical'].includes(e.rarity ?? t.rarity) ? 1 : 0;
      parts.push(`${(t.belt_uses ?? 0) + Math.floor(up / 2) + legend} uses per fight`);
      parts.push(`carries ${Math.round((t.belt_carry ?? 0) * q) + 4 * up} of each consumable`);
    }
    return parts.join(', ');
  }
  const bonusList = (e: InventoryEntry) =>
    Object.entries(e.bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));

  // ---- smith ----
  const gear = $derived(
    me.inventory
      .filter((e) => e.item.slot !== 'tome')
      .sort((a, b) => Number(b.equipped) - Number(a.equipped) || SLOTS.indexOf(a.item.slot) - SLOTS.indexOf(b.item.slot) || b.id - a.id),
  );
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
  const targetName = (q: Pick<Quest, 'kind' | 'target'>) =>
    q.kind === 'kill'
      ? (game.monsters.find((m) => m.id === q.target)?.name ?? q.target)
      : (game.zones.find((z) => z.id === q.target)?.name ?? q.target);
  const goal = (q: Pick<Quest, 'kind' | 'need' | 'target'>) =>
    q.kind === 'kill'
      ? q.need === 1 ? `Defeat ${targetName(q)}` : `Defeat ${q.need} × ${targetName(q)}`
      : `Win ${q.need} fights in ${targetName(q)}`;
  function rewards(q: Quest): string {
    const r = [`${q.reward_gold} gold`, `${q.reward_xp} XP`];
    if (q.reward_item) r.push(q.reward_item);
    if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
    return r.join(' · ');
  }
  const activeCount = $derived(cs ? cs.quests.filter((q) => q.status === 'active' || q.status === 'ready').length : 0);
  const readyCount = $derived(cs ? cs.quests.filter((q) => q.status === 'ready').length : 0);
  const byNpc = (npc: QuestNpc) => (cs ? cs.quests.filter((q) => q.npc === npc) : []);
  const waitText = (iso: string) => {
    const ms = new Date(iso).getTime() - Date.now();
    if (ms <= 0) return null;
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${U(h, 'h')} ${U(m, 'm')}` : U(m, 'm');
  };

  // ---- auction ----
  let search = $state('');
  let slot = $state('');
  let sort = $state('new');
  let page = $state(0);
  let sellId = $state<number | null>(null);
  let sellPrice = $state(0);
  const auctionOpen = $derived(cs ? c.level >= cs.auction_level : false);
  const sellable = $derived(me.inventory.filter((e) => !e.equipped && !e.locked));
  const openListings = $derived(cs ? cs.my_listings.filter((l) => l.status === 'open').length : 0);
  function doBrowse(p = 0) {
    page = p;
    void browse({ search, slot, sort, page: p });
  }
  let browsed = false;
  $effect(() => {
    if (shown === 'auction' && auctionOpen && !browsed) {
      browsed = true;
      doBrowse(0);
    }
  });
  async function confirmSell() {
    if (sellId === null || sellPrice < 1) return;
    if (await listItem(sellId, Math.floor(sellPrice))) {
      sellId = null;
      sellPrice = 0;
      doBrowse(page);
    }
  }
  const listingState = (l: Listing) =>
    l.status === 'sold' ? `Sold to ${l.buyer} for ${l.price - auctionCut(l.price)}g` :
    l.status === 'returned' ? 'Taken back' :
    l.expired ? 'Expired, not sold' : `Ends in ${waitText(l.expires_at) ?? 'a moment'}`;

  const VIEWS: { id: View; label: string }[] = [
    { id: 'quests', label: 'Quests' },
    { id: 'apothecary', label: 'Apothecary' },
    { id: 'smith', label: 'Smith' },
    { id: 'auction', label: 'Auction house' },
  ];
</script>

{#snippet itemInfo(e: InventoryEntry)}
  <div class="grow">
    <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
    <span class="muted small">{e.rarity ?? e.item.rarity} {e.item.slot}{e.item.min_level > 1 ? ` · lv ${e.item.min_level}` : ''}</span>
    <div class="muted small">{baseStats(e)}</div>
    {#each bonusList(e) as b (b)}<div class="small bonus">{b}</div>{/each}
    {#if e.max_durability}
      <div class="small muted" class:bad={e.durability !== null && e.durability <= 0}>Durability {e.durability}/{e.max_durability}</div>
    {/if}
  </div>
{/snippet}

{#snippet spotButton(s: CitySpot)}
  {@const at = !walking && spot?.id === s.id}
  {@const going = target?.id === s.id}
  {@const who = spotNpc(s) ?? (TOWNSFOLK.find((p) => p.spot === s.id && p.name !== s.name)?.name ?? null)}
  {@const ready = cs?.quests.some((q) => q.npc === s.npc && q.status === 'ready') || town?.initiations.some((q) => q.npc === s.npc && q.status === 'ready')}
  <button class="spot" class:at class:going disabled={game.busy || at || going || (!!c.action && !walking)} onclick={() => walkTo(s)}>
    <span class="sname"><span class="sicon">{iconOf(s)}</span> {__t(s.name)}{#if ready}<span class="dot"></span>{/if}{#if newAt(s.id, c.level)}{" "}<span class="talk" title="Someone here has something new to tell you">💬</span>{/if}</span>
    {#if who}<span class="muted small">{who}</span>{/if}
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
  <div class="panel hero-panel">
    {#if gcity}
      <h2>{gcity.name} <span class="muted small">· city of {gcity.guild_name} [{gcity.guild_tag}]</span></h2>
      <p class="muted small intro">
        A guild city: its shops, smithy, auction house and workshop serve anyone{gcity.policy && !gcity.policy.open ? ' in its guild' : ''}. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
      </p>
      {#if gcity.policy}
        <p class="small law">⚖ {mineCity ? 'Your guild pays no taxes here.' : `Taxes on what you spend here: shops ${Math.round(gcity.policy.shop_tax * 1000) / 10}%, auctions ${Math.round(gcity.policy.auction_tax * 1000) / 10}%, crafting ${Math.round(gcity.policy.craft_tax * 1000) / 10}%. Road toll into the land: ${gcity.policy.toll} gold.`}</p>
      {/if}
    {:else}
    <h2>{town ? (here?.name ?? 'Hearthmoor') : 'Hearthmoor'} <span class="muted small">· the Starting City</span></h2>
    <p class="muted small intro">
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
          {@const ready = spots.some((s) => districtOf(s) === d.id && (cs?.quests.some((q) => q.npc === s.npc && q.status === 'ready') || town?.initiations.some((q) => q.npc === s.npc && q.status === 'ready')))}
          <button role="tab" class="district" class:open={openDistrict === d.id} aria-selected={openDistrict === d.id} onclick={() => (district = d.id)}>
            <span class="dicon">{d.icon}</span><span class="dname">{d.name}</span>{#if ready}<span class="dot"></span>{/if}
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

  {#if !cs}
    <div class="panel"><p class="muted">The city gates are still being built. (The server has not been updated for this version yet.)</p></div>
  {:else if shown === 'gate'}
    <div class="panel stack">
      {#if walking}
        <p class="muted small">On your way. You can do nothing else until you get there, but it only takes a moment.</p>
      {:else}
        <h3>{spot ? __t(spot.name) : 'City gate'}</h3>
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
        <p class="small good">You are {aClass(trainer)}. Your trainer can undo your training, for a price.</p>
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
                onclick={() => { if (!switching || confirm(`Pay ${town?.class_switch_cost} gold and become ${aClass(trainer)}?`)) void claimQuest(q.id); }}>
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
        <p class="muted small">
          {mine ? 'Only your own class trainer can reset you.' : 'Without a class any trainer can reset your stats.'} Each reset costs
          25 gold per level.
        </p>
        <div class="item">
          <div class="grow">
            <strong>Reset stats</strong>
            <div class="small muted">Back to the {className(c.class)} base. {town?.stats_spent ?? 0} spent point{town?.stats_spent === 1 ? '' : 's'} come back to spend on the Hero tab.</div>
          </div>
          <button disabled={game.busy || !town?.stats_spent || gold < (town?.reset_stats_cost ?? 0)}
            onclick={() => { if (confirm(`Reset your stats for ${town?.reset_stats_cost} gold?`)) void resetStats(); }}>Reset {town?.reset_stats_cost}g</button>
        </div>
        {#if mine}
          <div class="item">
            <div class="grow">
              <strong>Reset skill tree, masteries and specializations</strong>
              <div class="small muted">All {town?.tree_spent ?? 0} passive point{town?.tree_spent === 1 ? '' : 's'} back, and you can pick a new specialization.</div>
            </div>
            <button disabled={game.busy || (!town?.tree_spent && !c.subclass) || gold < (town?.reset_tree_cost ?? 0)}
              onclick={() => { if (confirm(`Reset your skill tree and specialization for ${town?.reset_tree_cost} gold?`)) void resetTree(); }}>Reset {town?.reset_tree_cost}g</button>
          </div>
          {#each [[1, c.subclass], [2, c.subclass2 ?? null]] as const as [which, cur] (which)}
            {#if cur}
              {@const specs = game.subclasses.filter((x) => x.class === c.class)}
              {@const curName = specs.find((x) => x.id === cur)?.name ?? cur}
              <div class="item">
                <div class="grow">
                  <strong>Switch your {which === 1 ? 'first' : 'second'} specialization</strong>
                  <div class="small muted">Now: <strong>{__t(curName)}</strong>. Your tree and the rest stay; nodes and masteries that need {__t(curName)} come off (their points come back) and its skills wait until you return. {spendCost}g.</div>
                  <div class="switch-row">
                    {#each specs.filter((x) => x.id !== c.subclass && x.id !== c.subclass2) as x (x.id)}
                      <button class="small" style="border-color:{SPEC_COLORS[specs.findIndex((y) => y.id === x.id) % SPEC_COLORS.length]}" disabled={game.busy || gold < spendCost}
                        onclick={() => { if (confirm(`Switch from ${curName} to ${x.name} for ${spendCost} gold?`)) void switchSpec(which, x.id); }}>{__t(x.name)}</button>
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
    <Workshop />
  {:else if shown === 'shop' && spot?.npc && spot.npc in SHOPKEEPERS}
    <Shop npc={spot.npc as ShopNpc} title={__t(spot.name)} />
  {:else if shown === 'quests'}
    <p class="muted small">Quests in progress: {activeCount}/{cs.quest_max_active} (see the <button class="link small" onclick={() => (game.wantTab = 'quests')}>Quests tab</button>). Wins count from the moment you accept, in manual and auto fights alike.</p>
    {#each questNpcs as npc (npc)}
      {@const list = byNpc(npc)}
      <div class="panel">
        <div class="spread"><h3>{NPCS[npc].name}</h3><span class="muted small">{NPCS[npc].role}</span></div>
        <p class="muted small"><em>{NPCS[npc].blurb}</em></p>
        {#if list.length === 0}
          <p class="muted small">{npc === 'board' ? 'No bounties for your level right now.' : 'Nothing for you right now. Come back stronger.'}</p>
        {/if}
        {#each list as q (q.id)}
          {@const wait = q.available_at ? waitText(q.available_at) : null}
          <div class="quest" class:ready={q.status === 'ready'}>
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
      </div>
    {/each}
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
      <p class="muted small">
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
      <p class="small muted">Stronger salves, draughts and flasks are brewed by alchemists at the Workshop, never sold here.</p>
    </div>
  {:else if shown === 'smith'}
    <div class="panel">
      <div class="spread">
        <h3>Smith</h3>
        {#if totalRepair > 0}
          <button class="small" disabled={game.busy || gold < totalRepair} onclick={() => repair()}>Repair all ({totalRepair}g)</button>
        {/if}
      </div>
      <p class="muted small">
        Each upgrade adds {Math.round(cs.upgrade_step * 100)}% to an item's base stats (attack, armor, attributes, bag slots, belt carry). There is no limit, but every level costs a lot more than the last (about 1.5 times, on top of the item's growing value). Belts also carry 4 more of each consumable per level and get an extra use per fight every second level.
        Rolled bonuses stay the same. Upgrades always succeed and raise the item's sale value.
        {#if inFight}<span class="bad">Finish your fight first.</span>{/if}
      </p>
      {#if gear.length === 0}<p class="muted small">You have no gear yet.</p>{/if}
      {#each gear as e (e.id)}
        {@const u = up(e)}
        <div class="item">
          <ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={32} title={__t(e.equipped ? 'worn' : 'in your bag')} />
          {@render itemInfo(e)}
          <div class="row">
            {#if e.repair_cost > 0}<button disabled={game.busy || gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {e.repair_cost}g</button>{/if}
            {#if cs.upgrade_max < 1000 && u.upgrade >= cs.upgrade_max}
              <span class="muted small">+{cs.upgrade_max} (max)</span>
            {:else}
              <button disabled={game.busy || inFight || gold < u.cost} onclick={() => doUpgrade(e)}>Upgrade to +{u.upgrade + 1} · {u.cost}g</button>
            {/if}
          </div>
        </div>
      {/each}
    </div>
  {:else if shown === 'auction'}
    {#if !auctionOpen}
      <div class="panel">
        <h3>Auction house</h3>
        <p class="small">The auction house opens to you at level {cs.auction_level}. Here adventurers sell their finds to each other.</p>
      </div>
    {:else}
      <div class="panel stack">
        <h3>Sell</h3>
        <p class="muted small">
          Listing fee 2% (min 1g, kept even if it doesn't sell). When it sells you get the price minus a 5% cut. Listings last 48 hours.
          Up to {cs.auction_max_listings} at once ({openListings} now). Locked and worn items can't be listed.
        </p>
        <div class="row">
          <select bind:value={sellId} aria-label="Item to sell" style="flex:1;min-width:12rem">
            <option value={null}>Pick an item from your bag…</option>
            {#each sellable as e (e.id)}<option value={e.id}>{e.name} ({e.rarity ?? e.item.rarity}, shop value {e.value}g)</option>{/each}
          </select>
          <input type="number" min="1" max="100000000" bind:value={sellPrice} aria-label="Price in gold" placeholder="Price" style="width:8rem" />
          <button class="primary" disabled={game.busy || sellId === null || sellPrice < 1 || gold < auctionFee(sellPrice || 1)} onclick={confirmSell}>
            List{sellPrice >= 1 ? ` (fee ${auctionFee(sellPrice)}g)` : ''}
          </button>
        </div>
        {#if cs.my_listings.length}
          <h3>Your listings</h3>
          {#each cs.my_listings as l (l.id)}
            <div class="item">
              <ItemIcon kind={itemGlyph(l.entry.item, game.weaponTypes)} rarity={l.entry.rarity ?? l.entry.item.rarity} size={32} />
              {@render itemInfo(l.entry)}
              <div class="stack-r">
                <strong class="gold">{l.price.toLocaleString()}g</strong>
                <span class="small muted">{listingState(l)}</span>
                {#if l.status === 'open'}
                  <button class="small" disabled={game.busy} onclick={() => cancelListing(l.id)}>{l.expired ? 'Collect' : 'Take back'}</button>
                {/if}
              </div>
            </div>
          {/each}
        {/if}
      </div>

      <div class="panel stack">
        <div class="spread"><h3>Buy</h3><button class="small" disabled={city.browsing} onclick={() => doBrowse(page)}>Refresh</button></div>
        <form class="row" onsubmit={(e) => { e.preventDefault(); doBrowse(0); }}>
          <input type="search" bind:value={search} placeholder="Search by name" style="flex:1;min-width:10rem" />
          <select bind:value={slot} aria-label="Slot" onchange={() => doBrowse(0)}>
            <option value="">All slots</option>
            {#each [...SLOTS, 'tome'] as s (s)}<option value={s}>{s}</option>{/each}
          </select>
          <select bind:value={sort} aria-label="Sort" onchange={() => doBrowse(0)}>
            <option value="new">Newest</option>
            <option value="cheap">Cheapest</option>
            <option value="dear">Most expensive</option>
            <option value="level">Highest level</option>
          </select>
          <button type="submit">Search</button>
        </form>
        {#if city.listings.length === 0}
          <p class="muted small">{city.browsing ? 'Looking…' : 'Nothing for sale here yet.'}</p>
        {/if}
        {#each city.listings as l (l.id)}
          {@const mine = l.seller === c.name}
          <div class="item">
            <ItemIcon kind={itemGlyph(l.entry.item, game.weaponTypes)} rarity={l.entry.rarity ?? l.entry.item.rarity} size={32} />
            {@render itemInfo(l.entry)}
            <div class="stack-r">
              <strong class="gold">{l.price.toLocaleString()}g</strong>
              <span class="small muted">by {l.seller}</span>
              <button disabled={game.busy || mine || gold < l.price} onclick={() => { if (confirm(`Buy ${l.entry.name} for ${l.price} gold?`)) void buyListing(l.id); }}>
                {mine ? 'Yours' : 'Buy'}
              </button>
            </div>
          </div>
        {/each}
        {#if city.listings.length === 30 || page > 0}
          <div class="row">
            <button class="small" disabled={page === 0} onclick={() => doBrowse(page - 1)}>Previous</button>
            <span class="small muted">Page {page + 1}</span>
            <button class="small" disabled={city.listings.length < 30} onclick={() => doBrowse(page + 1)}>Next</button>
          </div>
        {/if}
      </div>
    {/if}
  {/if}
  {#if town && !walking && spot}<Talk spot={spot.id} />{/if}
  {/if}
</div>

<style>
  .subnav { display: flex; gap: 0.4rem; flex-wrap: wrap; margin-top: 0.5rem; }
  .subnav button { position: relative; }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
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
  .area { margin: 0.6rem 0 0.3rem; font-size: 0.95rem; }
  @media (max-width: 600px) { .intro { display: none; } }
  .districts { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.35rem; margin-top: 0.6rem; }
  .district { display: flex; flex-direction: column; align-items: center; gap: 0.05rem; padding: 0.4rem 0.2rem; position: relative; min-width: 0; }
  .district.open { border-color: var(--accent); color: var(--accent); background: var(--panel-2); }
  .dicon { font-size: 1.25rem; line-height: 1; }
  .dname { font-size: 0.82rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
  .district .you { position: absolute; top: 0.15rem; right: 0.3rem; font-size: 0.65rem; }
  .district .dot { position: absolute; top: 0.3rem; left: 0.35rem; }
  .dblurb { margin: 0.4rem 0 0.4rem; }
  .sicon { display: inline-block; width: 1.3em; text-align: center; }
  .spots { display: grid; grid-template-columns: repeat(auto-fill, minmax(9.5rem, 1fr)); gap: 0.4rem; }
  .spot { display: flex; flex-direction: column; align-items: flex-start; text-align: left; gap: 0.1rem; padding: 0.45rem 0.6rem; position: relative; }
  .spot.at { border-color: var(--good); opacity: 1; }
  .spot.going { border-color: var(--accent); }
  .sname { font-weight: 600; }
  .talk { font-size: 0.8em; font-weight: normal; }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
  .law { color: var(--accent); }
  .switch-row { display: flex; flex-wrap: wrap; gap: 0.35rem; margin-top: 0.35rem; }
</style>
