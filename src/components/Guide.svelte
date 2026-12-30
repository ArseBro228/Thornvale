<!-- i18n:rich -->
<script lang="ts">
  import Window from './Window.svelte';
  import { tabKeys } from '../lib/tabkeys';
  import { DISCORD } from '../lib/contact';
  // "How to play" guide. Numbers here mirror the server rules in supabase/migrations (char_stats_calc,
  // battle_act, attack_boss...): keep them in sync when balance changes. Class, subclass and
  // specialization lists are read from the game's own data (classes, class_roles, subclasses).
  // v0.18.2: a sidebar of categories with the sections of the open one, cards for sections, and a
  // Classes category built from the live class data.
  import { store } from '../lib/store';
  import HeartTable from './HeartTable.svelte';
  import LeavesTable from './LeavesTable.svelte';
  import TemperTable from './TemperTable.svelte';
  import Metal from './Metal.svelte';
  import { ATTR, CLASS_INFO, CLASS_ORDER } from '../lib/classinfo';
  import ClassCompare from './ClassCompare.svelte';
  import { AUTO_COMBAT_KILLS, ISLE_AUTO_KILLS, CLASSES, MAX_LEVEL, RESOURCE_KIND, TIER_LEVELS, TIERS as ALL_TIERS, matId, tierPow, DMG_INFO, POST_LEVEL, TRADE_LOAD, consumableText, roleEffects, type ClassId, type ResourceKind } from '../lib/types';
  import { game } from '../lib/game.svelte';
  import { className } from '../lib/types';
  import { harderBlows, partyHp, partyShare } from '../lib/bigparty';
  import { story, TRAINERS } from '../lib/city.svelte';
  import { board, isSecret, knownClasses, knows, loadSecretBoard } from '../lib/secrets.svelte';
  import { guideData, loadGuideData } from '../lib/guidedata.svelte';
  import { COURT_FREE_FROM } from '../lib/court.svelte';
  import ItemDb from './ItemDb.svelte';
  import BrewBook from './BrewBook.svelte';
  import ShapeBook from './ShapeBook.svelte';
  import { supabase } from '../lib/supabase';
  import { races, loadRaces } from '../lib/races.svelte';
  import { openSides, loadSides } from '../lib/sides.svelte';
  import { __t, __tH, dateLocale, plural, trData } from '../lib/i18n/index.svelte';
  import { TIER_NEED } from '../lib/profbonus';
  import { softUp } from '../lib/softcap';
  import { STATES, TYPES } from '../lib/combos';
  import { STATE_TEXT, TWIST_TEXT } from '../lib/combotext';
  import { answerRest, answerWhen } from '../lib/answers';
  import { grandText, wordText } from '../lib/magic';
  import { CLASS_MECH, NEW_ROLE_MECH, ROLE_MECH } from '../lib/classmech';
  import { echoOf, isGreat } from '../lib/echoes';
  import { skillFactsLine } from '../lib/skillfacts';
  import { RANKS } from '../lib/townorders.svelte';
  let { onclose, ruNote = false, onru }: { onclose: () => void; ruNote?: boolean; onru?: () => void } = $props();

  // The guide is split into categories; one is shown at a time.
  const TABS = [
    { id: 'start', label: 'Start here', icon: '📖', blurb: 'New to Thornvale? Where everything is, your first hour, levels and rewards, and the words the game uses.' },
    { id: 'classes', label: 'Classes', icon: '🎭', blurb: 'Every class, its two subclasses and their ten specializations: what each one does and how to grow into it.' },
    { id: 'hero', label: 'Hero & build', icon: '🧙', blurb: 'Attributes, the skill tree, skills and masteries, training with the Masters, and proficiencies.' },
    { id: 'combat', label: 'Combat', icon: '⚔', blurb: 'How a fight works: skill combos, reach and distance, damage types, monster traits and packs, bosses, companions and Auto-Battle.' },
    { id: 'party', label: 'Party & PvP', icon: '👥', blurb: 'Friends, mail and blocking, fighting together, Group Auto-Battle, meeting and trading with other heroes, and the live PvP ring.' },
    { id: 'kingdoms', label: 'Kingdoms & races', icon: '👑', blurb: 'From Hearthmoor Isle to a banner: the six races, the six kingdoms and the Free City, open-world PvP and the endless wars.' },
    { id: 'gear', label: 'Gear', icon: '🛡', blurb: 'Your hero and bag, weapons and hands, belts and consumables, rarity, quality, wear and upgrades.' },
    { id: 'world', label: 'World & travel', icon: '🗺', blurb: 'The map, walking routes inside a land, long roads between lands, ambushes, night and weather, horses, dungeons, villages and trade.' },
    { id: 'craft', label: 'Gathering & crafting', icon: '⛏', blurb: 'The Resource Bag, gathering and Auto-Gathering, crafting at the workshops, dismantling, enchanting, runes and item quality.' },
    { id: 'city', label: 'Cities', icon: '🏰', blurb: 'Hearthmoor and its districts: quests and bounties, shops and services, your own house and workshop, the Junk Dealer and the auction house.' },
    { id: 'guilds', label: 'Guilds & lands', icon: '⚑', blurb: 'Guilds, sieges and the battle for a land, buildings and their economy, and guild cities built from scratch.' },
    { id: 'tables', label: 'Tables & numbers', icon: '🔢', blurb: 'Every number in one place, read from the game\'s own data.' },
    { id: 'db', label: 'Item database', icon: '🔎', blurb: 'Where every item and material comes from, and what it is for.' },
    { id: 'chronicle', label: 'Chronicle', icon: '📜', blurb: 'Every story page you have heard: the wreck of the Gull, the history of Vael, the Hearth Moot and your first days under a banner.' },
  ] as const;
  type Tab = (typeof TABS)[number]['id'];
  // v0.20.8: the Chronicle keeps the story pages this hero has heard.
  let chron = $state<{ id: string; npc: string; title: string; intro: string; at: string }[] | null>(null);
  $effect(() => {
    if (tab === 'chronicle' && chron === null) void supabase.rpc('chronicle').then(({ data }: { data: unknown }) => (chron = (data ?? []) as typeof chron));
  });
  const tabInfo = (id: string) => TABS.find((t) => t.id === id) ?? TABS[0];
  // Older saves used 'basics' for the first category.
  const saved0 = store.get('tv-guide-tab');
  const saved = (saved0 === 'basics' ? 'start' : saved0) as Tab | null;
  const asked = (game.guideAsk?.tab === 'basics' ? 'start' : game.guideAsk?.tab) as Tab | undefined;
  // v0.34.8: grand enchantments and rune words.
  const MAGIC_ON = { weapon: 'A weapon', armor: 'Armor or a shield', jewelry: 'Jewelry or a belt' };
  const runeName = (k: string) => guideData.runes.find((r) => r.id === k)?.name ?? k;
  let tab = $state<Tab>(asked || (saved && TABS.some((t) => t.id === saved) ? saved : 'start'));
  const dbQuery = game.guideAsk?.q ?? '';
  game.guideAsk = null;
  let modal: HTMLDivElement | undefined = $state();
  let pane: HTMLDivElement | undefined = $state();
  function pick(id: Tab) {
    tab = id;
    gq = '';
    store.set('tv-guide-tab', id);
    pane?.scrollTo({ top: 0 });
  }

  // Search the whole guide, and a list of what is on the page.
  let gq = $state('');
  let toc = $state<{ id: string; label: string; tab: string }[]>([]);
  // v0.34.0: a category is a list of headings; a tap opens one. Which ones are open is kept while the guide is open.
  const opened = new Set<string>();
  function setOpen(sec: Element, on: boolean) {
    sec.classList.toggle('open', on);
    const h = sec.querySelector('h2');
    if (h) { h.firstElementChild?.setAttribute('aria-expanded', String(on)); if (on) opened.add(h.id); else opened.delete(h.id); }
  }
  function headTap(e: MouseEvent) {
    const h = (e.target as HTMLElement).closest?.('section > h2');
    if (!h) return;
    e.preventDefault();
    setOpen(h.parentElement!, !h.parentElement!.classList.contains('open'));
  }
  const searching = $derived(gq.trim().length >= 2);
  function scan() {
    if (!modal) return;
    const words = searching ? gq.toLowerCase().split(/\s+/).filter(Boolean) : [];
    const out: { id: string; label: string; tab: string }[] = [];
    modal.querySelectorAll('section').forEach((sec, i) => {
      const hit = words.length > 0 && words.every((w) => (sec.textContent ?? '').toLowerCase().includes(w));
      sec.classList.toggle('hit', hit);
      const h = sec.querySelector('h2');
      if (h && h.firstElementChild?.className !== 'hb') {
        if (!h.id) h.id = 'guide-h-' + i;
        // v0.40.3: a button inside the heading: as a button itself it was no heading any more to those who listen to the page.
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'hb';
        b.append(...h.childNodes);
        h.append(b);
        // Everything starts closed, but for the welcome and the categories that are one page.
        setOpen(sec, opened.has(h.id) || i === 0 || (sec as HTMLElement).dataset.open !== undefined || modal!.querySelectorAll(`section[data-tab="${sec.dataset.tab}"]`).length === 1);
      }
      if (h && (words.length ? hit : !sec.classList.contains('off'))) {
        out.push({ id: h.id, label: h.textContent?.trim() ?? '', tab: tabInfo(sec.dataset.tab ?? '').label });
      }
    });
    toc = out;
  }
  $effect(() => {
    void tab; void gq; void guideData.ready; void game.roles.length; void game.subclasses.length; void board.data;
    const t = setTimeout(scan, 0);
    return () => clearTimeout(t);
  });
  function jump(id: string) {
    const h = document.getElementById(id);
    if (!h) return;
    const sec = h.closest('section');
    if (sec) setOpen(sec, true);
    h.scrollIntoView({ block: 'start', behavior: 'smooth' });
  }
  $effect(() => { if (tab === 'classes' || searching) void loadSecretBoard(); });
  $effect(() => {
    if (tab === 'tables' || tab === 'craft' || tab === 'city' || searching) void loadGuideData();
  });
  /** The prices of the Stables, as the server asks them. */
  const horsePrices = $derived(guideData.mounts.map((m) => __t('{0} {1} gold (level {2})', [m.name, m.price.toLocaleString(), m.min_level])).join(', '));

  // --- Classes, from the game's own data -------------------------------------------------------
  /** pvp_role_hp() (0119): how much of its health a subclass fights with in the ring. */
  const PVP_HP: Record<string, number> = {
    guardian: 0.6, elementalist: 0.8, wildshaper: 0.8, grovewarden: 0.9, skald: 1.15, purifier: 1.3, ravener: 1.35, doppelganger: 1.45, sage: 1.5, trickster: 1.5, siegewright: 1.7,
    shepherd: 1.6, plaguebringer: 1.6, stalker: 2.0, bonelord: 2.0, flaskmaster: 2.2,
  };
  // v0.35.0: the twenty moves a Mimic can learn. The flavour (first sentence or two) stays in the book, the table has the numbers.
  const echoRows = $derived.by(() => {
    if (tab !== 'classes') return [];
    const n: Record<string, number> = {};
    for (const m of game.monsters) for (const mv of new Set([...(m.moves ?? []), ...(m.phase2?.moves ?? [])])) n[mv] = (n[mv] ?? 0) + 1;
    return game.skills.filter((s) => s.scope === 'echo' && !isGreat(s)).sort((a, b) => a.sort - b.sort)
      .map((s) => ({ id: s.id, name: game.monsterMoves[echoOf(s)!]?.name ?? s.name, does: skillFactsLine(s, null), n: n[echoOf(s)!] ?? 0 }));
  });
  const rolesOf = (cls: ClassId) => game.roles.filter((r) => r.class === cls).sort((a, b) => a.sort - b.sort);
  const specsOf = (role: string) => game.subclasses.filter((s) => s.role === role).sort((a, b) => a.sort - b.sort);
  const mechOf = (role: string) => ROLE_MECH[role] ?? NEW_ROLE_MECH[role];
  function jumpClass(cls: ClassId) {
    jump(`guide-class-${cls}`);
  }

  // --- Numbers for the Tables tab (mirrors of server rules; see the migration named beside each) ---
  const LEVELS = Array.from({ length: MAX_LEVEL }, (_, i) => i + 1);
  /** xp_to_next() in 0001 (40 x level^2.5 + 100), bent past 40 in 0151. */
  const xpToNext = (lv: number) => lv <= 40 ? Math.round(40 * Math.pow(lv, 2.5) + 100) : Math.round((40 * Math.pow(40, 2.5) + 100) * Math.pow(lv / 40, 1.3));
  const xpTotal = (lv: number) => LEVELS.filter((l) => l < lv).reduce((a, l) => a + xpToNext(l), 0);
  const TIERS = Array.from({ length: ALL_TIERS }, (_, i) => i + 1);
  const PROF_NEED = TIER_NEED;
  const RES_KINDS: ResourceKind[] = ['wood', 'herb', 'hide', 'rag', 'gem', 'essence'];
  const resName = (kind: string, tier: number) => game.resources[matId(kind, tier)]?.name ?? '';
  /** gather_chance() in 0277, before the skill bonus. */
  const gatherChance = (tool: number, tier: number) => Math.min(0.95, Math.max(0.05, 0.3 + 0.2 * (tierPow(tool) - tierPow(tier)) + (tool > 0 ? 0.25 : 0)));
  /** gather_time() in 0277. */
  const gatherTime = (tier: number, skill: number, tool: number) => Math.max(4, Math.round((Math.round(20 + 5 * tierPow(tier)) / (1 + 0.02 * skill + 0.1 * tierPow(tool))) * 10) / 10);
  const gatherAvg = (tier: number, skill: number, tool: number) => 1 + Math.max(0, tierPow(tool) - tierPow(tier)) / 2 + (skill >= PROF_NEED[tier - 1] + 25 ? 1 : 0) + softUp(0.12 * tierPow(tool), 0.9);
  const gatherHour = (tier: number, skill: number, tool: number) =>
    Math.round((3600 / gatherTime(tier, skill, tool)) * Math.min(0.97, gatherChance(tool, tier) + 0.004 * skill) * gatherAvg(tier, skill, tool));
  const pc = (x: number) => `${Math.round(Number(x) * 100)}%`;
  const SCALE: Record<string, string> = { str: 'Strength', dex: 'Dexterity', int: 'Intellect' };
  const wtypes = $derived(Object.values(game.weaponTypes).sort((a, b) => ((a as unknown as { sort?: number }).sort ?? 0) - ((b as unknown as { sort?: number }).sort ?? 0)));
  const packs = $derived(Object.values(game.itemBrief).filter((t) => t.slot === 'backpack').sort((a, b) => a.min_level - b.min_level || a.name.localeCompare(b.name)));
  function conEffect(c: (typeof guideData.consumables)[number]): string {
    if (Number(c.heal_pct) > 0 || Number(c.mana_pct) > 0)
      return [Number(c.heal_pct) > 0 ? `heals ${pc(c.heal_pct)} HP` : '', Number(c.mana_pct) > 0 ? `restores ${pc(c.mana_pct)} mana` : ''].filter(Boolean).join(', ');
    return consumableText(c as unknown as Parameters<typeof consumableText>[0]);
  }
  void loadRaces();
  void loadSides();
</script>

<Window title="How to play" {onclose} width={1120} book>
  {#snippet side()}<input class="q" type="search" placeholder="Search the guide: thorns, toll, auto-gather…" bind:value={gq} aria-label="Search the guide" />{/snippet}
  <div class="book" class:searching bind:this={modal}>
    {#if ruNote}
      <p class="small runote">Русская версия руководства устарела (v0.8.6), поэтому здесь показано полное руководство на английском. <button class="link small" onclick={onru}>Открыть старую русскую версию</button></p>
    {/if}
    <div class="body">
      <nav class="side" aria-label="Guide categories">
        <div class="cats" role="tablist" aria-label="Chapters" use:tabKeys>
          {#each TABS as t (t.id)}
            <button role="tab" aria-selected={tab === t.id && !searching} class:on={tab === t.id && !searching} onclick={() => pick(t.id)}>
              <span class="ci" aria-hidden="true">{t.icon}</span><span class="cl">{t.label}</span>
            </button>
          {/each}
        </div>
      </nav>
      <!-- svelte-ignore a11y_no_static_element_interactions, a11y_click_events_have_key_events -->
      <div class="pane" bind:this={pane} onclick={headTap}>
        {#if searching}
          <div class="intro">
            <h2 class="ititle">🔍 “{gq.trim()}”</h2>
            <p class="small muted">{plural(toc.length, 'section', 'sections')} found in all categories.{#if !toc.length}{' '}Nothing in the guide matches. For an item or material, try the Item database.{/if}</p>
            {#if toc.length}<div class="found">{#each toc as t (t.id)}<button class="gchip link" onclick={() => jump(t.id)}>{t.label} <span class="muted">· {t.tab}</span></button>{/each}</div>{/if}
          </div>
        {:else}
          <div class="intro">
            <h2 class="ititle">{tabInfo(tab).icon} {tabInfo(tab).label}</h2>
            <p class="small muted">{tabInfo(tab).blurb}</p>
          </div>
        {/if}

    {#if tab === 'db' && !searching}
      <section data-tab="db">
        <h2>🔎 Item database</h2>
        <ItemDb query={dbQuery} />
      </section>
    {/if}

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>👋 Welcome to Thornvale</h2>
      <p class="lead">Thornvale is a text RPG you play in the browser with everyone else in the valley. Fight, gather, craft, trade and join a guild to take lands. Everything keeps going while you are away.</p>
      <p class="note">This guide is a full reference: every rule is written down with its numbers. <strong>Search</strong> looks through every category at once. Tap a heading to open or close it. In a hurry? Read <em>Where everything is</em> and <em>Your first hour</em> and come back when a question comes up.</p>
    </section>

    <!-- v0.34.0: the menu of the game, one line per entry; keep it equal to TABS and the rail in App.svelte. -->
    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🧩 Where everything is</h2>
      <p>On a computer the menu is the strip on the left. On a phone it is the bar at the bottom, and <strong>More</strong> holds the rest.</p>
      <table class="where">
        <tbody>
          <tr><th>Adventure</th><td>The map and the place you stand in: monsters, buildings, people, other heroes. Every journey starts here.</td></tr>
          <tr><th>Quests</th><td>What you carry, how far you are and who to hand it in to.</td></tr>
          <tr><th>Hero</th><td>Gear &amp; bag, Stats, Professions, Materials, Companions.</td></tr>
          <tr><th>Skills</th><td>The skills you fight with, the Skill tree, and the Combo book.</td></tr>
          <tr><th>Guild</th><td>Members, Treasury, Diplomacy, Kingdom.</td></tr>
          <tr><th>Social</th><td>Friends and Mail.</td></tr>
          <tr><th>Boss</th><td>The world boss everyone fights together.</td></tr>
          <tr><th>Chat</th><td>Beside the map on a computer; under More on a phone.</td></tr>
          <tr><th>Pouch (key P)</th><td>Medicine, potions and what is on your belt.</td></tr>
          <tr><th>Cooking (key K)</th><td>The pot, your meals and drinks, and your camp.</td></tr>
          <tr><th>Support</th><td>Your private line to the administration: questions, trouble, a complaint. Only you and the administration can read it.</td></tr>
          <tr><th>Guide, Settings</th><td>This guide; the language, text size, your account and the app.</td></tr>
        </tbody>
      </table>
      <p><strong>Signs that are the same everywhere:</strong> ⓘ beside a heading explains it. A line with ▸ opens the rest. A coloured dot or number on a tab means something waits for you there.</p>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>📍 Where to find what</h2>
      <table class="small where">
        <tbody>
          <tr><th>Medicine, potions, combat items</th><td>Apothecary (any city), or brew them at the Herb Garden (Alchemy)</td></tr>
          <tr><th>What you carry: consumables, belt slots</th><td>🧪 Pouch in the menu, or key P</td></tr>
          <tr><th>Weapons, armor, ammunition</th><td>Shops, monster drops, the auction house, or craft them at the Melee, Ranged or Arcane Workshop</td></tr>
          <tr><th>Repairs, upgrades, enchanting, runes, lifting curses</th><td>Enhancement Center</td></tr>
          <tr><th>Selling items and materials</th><td>Junk Dealer (Shops district of any city)</td></tr>
          <tr><th>Classes, specializations, resets</th><td>Class Masters district (Hall of Masters)</td></tr>
          <tr><th>Horses and horse training</th><td>Stables</td></tr>
          <tr><th>Companions for hire</th><td>Tavern (any city)</td></tr>
          <tr><th>Materials, tools, backpacks, belts</th><td>General Workshop (Tilda Brandt)</td></tr>
          <tr><th>Alchemy: brews and herb transmuting</th><td>Herb Garden (Old Mag's alchemy bench)</td></tr>
          <tr><th>Rings, pendants, artifacts</th><td>Jewelry Workshop (Linnea Goldwright)</td></tr>
          <tr><th>A house, a chest, a workshop of your own</th><td>Home Street and Craftsmen's Row, in the Homes section of every city beyond the isle</td></tr>
          <tr><th>Crafting gear</th><td>Melee Workshop (Brann Ironhand), Ranged Workshop (Ysolde Quill), Arcane Workshop (Orrin Vael)</td></tr>
          <tr><th>Quests</th><td>Townsfolk with 📜, the Steward's hall in a capital, the Bounty board by the gate of every city and in every village; your Quests tab lists them all</td></tr>
          <tr><th>Guilds</th><td>The Guild tab, from anywhere; a Guild hall to found one</td></tr>
          <tr><th>Other heroes, parties, PvP, calls for help</th><td>The Here now tab of the place you stand in</td></tr>
          <tr><th>Travel between lands</th><td>The world map (the Adventure tab)</td></tr>
          <tr><th>What a monster drops</th><td>Tap the monster's name in its area: the XP and gold a win pays you (with your level gap and bonuses), then the items: its own piece first, then what only its place drops, then the rest. Tap any drop in the list to see the whole item: tier, stats, requirements, value and a comparison with what you wear.</td></tr>
          <tr><th>Where an item or material comes from, and what it is for</th><td>🔎 Item database (this guide, or the link on your Resource Bag)</td></tr>
          <tr><th>Exact numbers: levels, tiers, gathering, weapons, consumables</th><td>🔢 Tables &amp; numbers (this guide)</td></tr>
          <tr><th>Account, password, language, display options</th><td>⚙ Settings in the menu</td></tr>
        </tbody>
      </table>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🌅 Your first hour</h2>
      <ol>
        <li><strong>You wash ashore on Hearthmoor Isle</strong>, at the Wreck of the Gull below the town, with no class, an Oak Cudgel, a Worn Belt, the skill Heavy Blow, 20 Bandages and 10 Dewdrop Vials. The Adventure tab is the map; the top bar shows your HP, mana, XP and gold.</li>
        <li><strong>Follow the story.</strong> Captain Brannoc finds you on the shore and gives you the first story quest at once: win two fights at the wreck, then walk up to the town and hand it in at the Watch house. His story quests (most of them also give a <strong>keepsake</strong>, used once on the Hero tab for permanent points) (and the bounty board) pay gold and XP for fights you were going to have anyway. The Quests tab lists what you carry (6 at most). The <strong>next step</strong> card on the map always shows what comes next in the story; its button takes you there (road, path and street, one after another) or does it. In your kingdom's capital the steward goes on with the story up to level 30: outside every capital there is a hunting ground for levels 6 to 10, and from there each quest leads to the next land, dungeon or boss. While the story waits for your next level, the card offers a bounty near you.</li>
        <li><strong>Your first fights</strong> are at the wreck, and next in Mossy Hollow (45 seconds from the city): open Hearthmoor Isle on the map, tap an area and press Walk here. Pick a monster and press Fight. Attack until it falls; press Defend when a ⚠ warning shows; use a Bandage (key B) when you are low.</li>
        <li><strong>Spend your points after every level.</strong> Hero tab, Stats: 5 attribute points a level. Skills tab: learn classless skills with skill points and gold, and put them in your skill slots.</li>
        <li><strong>Put on what drops.</strong> Hero tab, Gear &amp; bag: tap an item to see it against what you wear. A red ✕ means you cannot use it yet. Sell what you do not need to the Junk Dealer (Shops district) or dismantle it (🔨) for materials.</li>
        <li><strong>Level 3:</strong> the Boss tab opens. Strike the Briar King every 30 seconds for a share of his reward.</li>
        <li><strong>Choose a class</strong> early: the story sends you there right after you meet the townsfolk. Walk to the Class Masters district, take an initiation quest (it is done in Mossy Hollow) and hand it in. You get the class weapon, its first skill and the class's skill tree. The auction house opens at level 5.</li>
        <li><strong>Level 6: choose a banner.</strong> After the Hearth Moot, go to the Harbour in Hearthmoor, pick a kingdom or the Free City of Ashcross from the Harbourmaster and sail to its capital, one way. See <em>Kingdoms &amp; races</em> for what each side gives and takes, and report to the Steward's hall when you land.</li>
        <li><strong>Let the hero work for you.</strong> After {AUTO_COMBAT_KILLS} wins against one kind of monster, ⟳ Auto-Battle fights it for you, offline too. At a mine, timberwood or herb glade, ∞ Auto-Gather fills your Resource Bag the same way. Buy a Copper Pickaxe, Woodaxe or Sickle from the Toolmaker first.</li>
        <li><strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs, hides and rags into ingots, planks, cloth, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.</li>
        <li><strong>Later:</strong> a subclass at level 10 and a guild (founding one costs 500 gold), a specialization at level 20, a horse from the Stables when you can afford one, and the long roads to other lands whenever you dare.</li>
      </ol>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🖥 The screen at a glance</h2>
      <ul>
        <li><strong>Top bar</strong>: your name, level and class, your gold (big purses are shortened to 123k or 1.2M: tap and hold for the exact sum) and the sky: day or night, the season and the weather. Small red tags beside your name warn when your <strong>bag</strong> or <strong>Resource Bag</strong> is full: tap one and it opens the bag or the Materials view.</li>
        <li><strong>The status line</strong> under your name shows what your hero is doing, from every tab: fighting, travelling (the destination, the time left and, on a journey over several roads, a bar cut into one segment per road), walking, gathering or Auto-gathering, crafting, Auto-Battle or Group Auto-Battle, a live duel. It has a detail, the time left and a progress fill.</li>
        <li><strong>Tap the status line</strong> to open the window of that process, wherever you are:
          <ul>
            <li><strong>🧭 Travel</strong>: the journey road by road (✓ behind you, the countdown for the road you are on, about how long for the ones ahead) or your walk stop by stop, with <em>Turn back</em>, <em>Stop at the next land</em> or <em>Stop at the next place</em>.</li>
            <li><strong>⛏ Gathering</strong>: the place and its tier, tries and finds on this run, the haul so far, your skill's XP bar, the room left in your Resource Bag, and <em>Stop</em>.</li>
            <li><strong>⚒ Crafting</strong>: what you make and any rarity you aim for, the pieces done out of the job, the time per piece, your profession's XP bar, and <em>Stop</em>.</li>
            <li><strong>⟳ Auto-Battle</strong>: the monster, fights won and lost this session, XP and gold, the latest drops, the last fight's log, <em>Stop</em> and the <em>Full summary</em>. <strong>👥 Group Auto-Battle</strong> shows the party's run with your role and strategy.</li>
            <li>Every window has a button that takes you to the place on the map (the workshop, the gathering ground, the road). In a fight, tapping the line brings a hidden fight window back. The ⏳ replay line explains the catch-up after a night away.</li>
          </ul></li>
        <li><strong>Notices</strong> drop in at the top of the screen when something ends on its own: a crafting job (how many came out, exceptional and failed), a gathering run (the haul, or that the bag filled up), arriving at the end of a road, Auto-Battle stopping, a new hero or profession level. Tap one to dismiss it; it leaves by itself after a few seconds.</li>
        <li><strong>Bars</strong>: the HP and mana bar and the XP bar, with their numbers inside. Outside a fight they are slim, and they grow to full size when a fight starts.</li>
        <li><strong>Chat</strong> sits beside the game on a wide screen (fold it with ⟩ and the game takes the whole width; the 💬 button brings it back with a count of unread messages). On a phone it is under <strong>More</strong>. <strong>Global</strong>, <strong>Location</strong>, <strong>Guild</strong> and <strong>Party</strong> are where heroes talk. <strong>News ▾</strong> opens the read-only channels: your guild's news and <strong>System</strong> announcements.</li>
        <li><strong>Chat rules.</strong> Tap a player's line to <strong>report</strong> it (spam, insults, scams, hate or your own reason) or to <strong>block</strong> them. Reports go to the admins with a copy of the line. Admins can delete lines, <strong>warn</strong> you, <strong>mute</strong> you (no Global, Guild or Party chat for a while) or <strong>ban</strong> a hero from the game; you always see the reason and how long it lasts. Some words are starred out, and Global may have a slow mode or a minimum level when it gets busy.</li>
      </ul>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🧭 How the game works</h2>
      <ul>
        <li>The Adventure tab is one big <strong>map</strong> (see World &amp; travel, The map). You are always in one <strong>area</strong> of one land. Pick a monster in the area panel and press <strong>Fight</strong>. Fights open in a window over the map and are turn-based: you act, then the monster strikes back.</li>
        <li>Winning gives <strong>XP</strong>, <strong>gold</strong> and sometimes <strong>gear</strong>. The Journal tab of any place lists your last 15 fights, each of them blow by blow for three days.</li>
        <li>Each level gives <strong>5 stat points</strong> and fully heals you. The level cap is 70, and every level takes longer than the one before.</li>
        <li>Monsters far below your level give much less XP and gold (10 levels below: a tenth, and less the further you go). Monsters above your level give up to 40% more. The Adventure tab shows it next to each monster.</li>
        <li><strong>HP</strong> refills on its own: from empty to full in about 2 minutes.</li>
        <li>If a monster beats you, you drop <strong>10% of the gold you carry</strong> and must rest until you have HP again. Gold in the bank is safe.</li>
        <li>Travel to new places along the paths from where you stand. Tougher places give more XP, gold and better loot.</li>
        <li>Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to join a class (see the Classes category).</li>
      </ul>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>❤ Your health and mana bar</h2>
      <ul>
        <li>The bar at the top of the screen holds both: <strong class="hp">HP</strong> is the green left half and <strong class="mana">mana</strong> is the blue right half.</li>
        <li>Both fill from the middle. Lost <strong>HP empties from the left edge</strong> toward the middle, and spent <strong>mana empties from the right edge</strong> toward the middle, so a glance tells you how much of each is left.</li>
        <li>A pale trail shows how much the last hit or spell took, and small numbers float up for each change. Stripes beside the HP are a <strong>shield</strong>. The HP half turns red and glows below 25%.</li>
        <li>Outside fights the bar shows the mana your last fight left you, refilling slowly. In fights the same bar shows your HP and mana for that fight, and in party fights every hero's card has one, so you can see who needs help.</li>
      </ul>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>⬆ Levels, experience and rewards</h2>
      <ul>
        <li><strong>XP for a win</strong> = (12 × the monster's level + 6) × its kind × the level gap. Kind: ordinary monster ×1, ambusher ×2.5, boss ×6, and ×1.5 more when you beat a boss's second health bar. XP bonuses from the skill tree and gear multiply it again.</li>
        <li><strong>Level gap</strong> (XP and gold alike): a monster up to 2 levels below you pays in full. Each level further below pays a quarter less than the one before: 3 levels below 75%, 5 below 42%, 8 below 18%, 10 below 10%, 15 below 2.4%. Gear drops from such monsters fall more gently (10 levels below: 32% of the usual chance). Each level above you adds 8%, up to +40%. Farming monsters far below you is not worth it: hunt near your own level.</li>
        <li><strong>Gold for a win</strong> is a handful of coins, between 1 and 2 gold per monster level (level + 1, plus a random 0 to level + 2), times the same kind multiplier, times the level gap, times gold bonuses. In a party of up to four every winner gets full XP and 75% of the gold; with more heroes everybody gets less (see Party &amp; PvP, Parties). What a monster is really worth is what it leaves: hides, gems, essence and gear. Tap its name to see all of it.</li>
        <li><strong>To gain a level</strong> you need 40 × level<sup>2.5</sup> + 100 XP: 140 at level 1, about 2,300 at level 5, 12,700 at level 10, 71,700 at level 20, 197,000 at level 30, 380,000 at level 39. Past level 40 the climb is gentler: each level needs the level-40 amount times (level ÷ 40)<sup>1.3</sup>, about 541,000 at level 50 and 823,000 at level 69. The road to level 40 is about 4.4 million XP, and to level 70 about 22.7 million. The level table is under Tables &amp; numbers.</li>
        <li><strong>Each level gives</strong> 5 attribute points, 1 passive point for the skill tree (2 on every 5th level), a skill point on every even level (2 on every 10th), and a full heal and mana refill.</li>
        <li><strong>Losing a fight</strong> costs 10% of the gold you carry and leaves you at 0 HP. HP grows back by itself, empty to full in 2 minutes; mana takes 5 minutes. At night wounds do not heal in the wild: rest in a city, a village or at a camp fire. Nothing else is lost: no XP, no items.</li>
        <li><strong>Fleeing</strong> works about half the time and costs nothing. A fight that drags past 80 turns (120 against a boss with two health bars, 10 more for each pack helper) ends the same way: the monster loses interest and slinks away, with no reward and no penalty. You always know the limit: a monster's card (tap its name) shows how many turns it stays before you start, the fight shows <strong>Turn 7 of 80</strong>, and a warning counts down the last 10 turns.</li>
      </ul>
      <table>
        <tbody>
          <tr><th>Level 1</th><td>Your class: the story leads you to the trainers. 2 skill slots. Classless skills. Gathering, crafting, quests, parties, trading.</td></tr>
          <tr><th>Level 3</th><td>The Briar King (Boss tab). Ambushers start to hunt you.</td></tr>
          <tr><th>Level 5</th><td>Auction house. 3rd skill slot. First horse (Hill Pony).</td></tr>
          <tr><th>Level 8</th><td>Monsters from this level on have traits and special attacks.</td></tr>
          <tr><th>Level 10</th><td>Subclass and its 4 skills (10, 13, 16, 19). Your subclass branch opens. Found a guild. Targeted enchanting needs Enchanting 10.</td></tr>
          <tr><th>Level 20</th><td>Specialization: 8 skills (20, 22, 24, 27, 30, 33, 36, 40) and its own crown on your subclass branch.</td></tr>
          <tr><th>Level 25</th><td>A second hired companion at your side.</td></tr>
          <tr><th>Level 35</th><td>Enough branch points (11) for the keystone in the heart of your crown.</td></tr>
          <tr><th>Level 40</th><td>10 skill slots, 48 passive points, 13 branch points, 24 skill points.</td></tr>
          <tr><th>Every 5 levels to 70</th><td>A new tier of gear and materials, from Iron at level 5 to Vaelsteel at 70.</td></tr>
          <tr><th>Level 70, skill 90</th><td>The first of the three highest tiers: Godmarrow (item level 75). Gloomsilver (80) asks for skill 95 and Worldsteel (90) for skill 100. No shop sells them.</td></tr>
          <tr><th>Level 45</th><td>Enough passive points (54) for one of the last keystones at the edge of the Thornweb, if you go straight there.</td></tr>
          <tr><th>Level 50</th><td>A 4th Sigil socket in every skill. 11th skill slot. Enough branch points (17) for the keystone on top of your crown.</td></tr>
          <tr><th>Level 60</th><td>12th skill slot.</td></tr>
          <tr><th>Level 65</th><td>A 5th Sigil socket in every skill.</td></tr>
          <tr><th>Level 70</th><td>The level cap. 12 skill slots, 84 passive points, 25 branch points, 42 skill points.</td></tr>
        </tbody>
      </table>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🌙 What keeps going while you are away</h2>
      <p class="small muted">You can close the game at any time. When you come back, a window tells you what happened meanwhile. The Journal keeps the last 30 fights and finds, and the last 50 news of every other kind.</p>
      <table>
        <tbody>
          <tr><th>Travel</th><td>Walks, long roads and whole planned routes finish on their own. A road ambush waits for you: the fight starts when you return.</td></tr>
          <tr><th>Auto-Battle</th><td>Keeps fighting, resting and auto-dismantling. The last 12 hours count. It stops on a defeat unless you told it to keep going. After a long time away only a few fights are played out turn by turn; the rest are worked out at once from your hero's latest real fights, so you get everything within seconds.</td></tr>
          <tr><th>Gathering</th><td>×10, ×50 and Auto-Gather keep going until they are done or the Resource Bag is full. The last 12 hours count.</td></tr>
          <tr><th>HP and mana</th><td>Refill by the clock: 2 minutes and 5 minutes from empty.</td></tr>
          <tr><th>Auctions</th><td>Your listings stay up for 48 hours and sell without you. Junk Dealer lots you lead are settled by the server every minute.</td></tr>
          <tr><th>Guild lands</th><td>Buildings make gold and goods for up to 3 days without a visit. Sieges run on their own clock: 30 minutes from the declaration to the battle for the land, or to the end of a siege of a ruler's land.</td></tr>
          <tr><th>Timers</th><td>Boss returns (30 minutes), Bounty Board notices (20 hours), the Junk Dealer's cart (every hour) and raided buildings (6 hours) all run by the clock.</td></tr>
          <tr><th>Does not wait</th><td>Fights: a turn lasts 30 seconds at most, then your hero acts on instinct with your Auto-Battle settings, also while you are away. Trades wait for you.</td></tr>
        </tbody>
      </table>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🔥 The Day's Embers</h2>
      <ul>
        <li>From the day you choose a banner, the <strong>Quests</strong> tab begins with the Day's Embers. There are ten kinds of deeds, and each counts once a day. <strong>Any three light the ember of the day</strong>: pick the ones you like.</li>
        <li>The ten deeds: answer a bounty, hand in a court task, beat a boss or a floor guardian, make something, cook something, gather something, fill an order of a town, strike the Briar King, fight beside or against another hero, learn a passive or trade at the auction house.</li>
        <li>The ember pays at once: gold worth six fights at your level, and XP worth four.</li>
        <li><strong>Five embers in a week</strong> fill the hearth chest. It holds gold worth forty fights and XP worth twenty-seven, a piece of gear for your level and a Guild Cipher. You open it on the Quests tab. One that you forget opens by itself with your first deed of the next week.</li>
        <li>A day you miss costs you nothing, and there is no prize for days in a row.</li>
        <li>A new day begins at midnight in Kyiv, as at the royal courts, and every Monday a new week.</li>
        <li>The little flame on the Next step card shows how far the day is. In the list, "Go" leads you to the nearest place for a deed.</li>
      </ul>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>❓ Common questions</h2>
      <table class="where">
        <tbody>
          <tr><th>Where do I get a certain item or material?</th><td>Guide, 🔎 Item database: search its name. Every source is listed, with places, monsters, chances, recipes and prices.</td></tr>
          <tr><th>Why can't I equip this?</th><td>It needs a level, an attribute (Strength, Dexterity, Agility or Intellect) or a proficiency you do not have yet. The item's details mark what is missing in red.</td></tr>
          <tr><th>My bag is full.</th><td>A drop that does not fit in a full item bag lands on the ground where you fought and lies there for 30 minutes (the place's Ground tab shows how many); make room and pick it up. Sell at the Junk Dealer, dismantle (🔨), turn on auto-dismantle, wear a bigger backpack, ride a horse, or raise Strength (1 slot per 5).</td></tr>
          <tr><th>My Resource Bag is full.</th><td>Gathering stops and material drops are lost while it is full. Craft with what you hold, sell materials to the Junk Dealer, give them to your guild's storehouse, or get more room: Strength, Vitality, a better backpack, a mount.</td></tr>
          <tr><th>Why did Auto-Battle stop?</th><td>A defeat stops it unless "keep going" is ticked in its setup. It also ends when you stop it or switch to another monster. The summary window says which.</td></tr>
          <tr><th>Why can't I gather?</th><td>You must stand in the gathering area, not be on Auto-Battle or travelling, have at least 1 HP, and have room in the Resource Bag. No tool is needed, but bare hands rarely find anything.</td></tr>
          <tr><th>My bow or gun hits for very little.</th><td>You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). The Fletcher sells arrows, bolts and shot, and the Ranged Workshop makes them; fall back (R) to open the distance.</td></tr>
          <tr><th>A skill button is grey.</th><td>Not enough mana, still recovering, out of reach (physical skills need your weapon's reach), or your skills were sealed by a monster's shriek for a turn.</td></tr>
          <tr><th>I keep losing to a boss.</th><td>Tap its name and read its card: traits, attack order and weak spot. Defend on ⚠ turns, bring the damage type it is weak to, raise Resolve against its afflictions, fill your belt, and bring a party or call for help.</td></tr>
          <tr><th>How do I earn gold?</th><td>Quests and bounties pay the most. After them come gathering, refining and crafting to sell: first for the orders in the city workshops, then at the auction house or the Junk Dealer. Fights bring XP and materials, but few coins. There are also trade posts, the Briar King and a guild's lands.</td></tr>
          <tr><th>Can I change my build?</th><td>Yes. Your class trainer resets attributes (25 gold per level) and the skill tree (25 per level), and switches subclass or specialization (10 per level each). A new class costs 1,000 gold per level.</td></tr>
          <tr><th>Is anything lost for good?</th><td>Gold on a defeat (10%), a PvP stake, an item left on the ground for 30 minutes, and materials that did not fit. Never XP, levels or worn gear.</td></tr>
        </tbody>
      </table>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>📚 Words the game uses</h2>
      <table>
        <tbody>
          <tr><th>Land, area</th><td>The world is made of lands. A land is split into areas: hunting grounds, boss lairs, gathering places, and in some lands a city.</td></tr>
          <tr><th>Province, realm</th><td>A province is a small land with one place. A realm is all the lands one ruler or guild holds.</td></tr>
          <tr><th>Tier</th><td>A step that items, materials, tools, recipes and gathering places follow. There are 18, and each has the name of a metal: Copper, Iron, Silver, Blackiron, Starsilver, Emberite, Thornheart, Rimesteel, Duskiron, Moonsteel, Skyforge, Sunbrass, Heartstone, Kingsgold, Vaelsteel, Godmarrow, Gloomsilver and Worldsteel. The coin in that metal's color beside a thing shows its tier. A piece made in a workshop shows what it is made of instead: an oak bow the oak of the Iron tier.</td></tr>
          <tr><th>Turn limit</th><td>A monster stays for 80 turns (120 for a boss with two health bars, +10 for each pack helper, 20 for a hoarder). After that it slinks away: no reward, no penalty.</td></tr>
          <tr><th>Bag</th><td>Your item bag: gear, tools, horses. Counted in slots.</td></tr>
          <tr><th>Resource Bag</th><td>A separate store for materials, counted in units (Hero tab, Materials).</td></tr>
          <tr><th>Pouch, belt, ammunition</th><td>Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.</td></tr>
          <tr><th>Proficiency</th><td>A skill from 0 to 100 that grows with use: weapons, armor, gathering and crafting trades.</td></tr>
          <tr><th>Rarity, quality</th><td>Two separate rolls on every drop. Rarity (Junk to Mythical) sets bonus attributes and sockets; quality (crude to masterwork) scales the base numbers.</td></tr>
          <tr><th>Thornblessed</th><td>A very rare blessing on a drop: better quality, one rarity higher and an extra doubled bonus.</td></tr>
          <tr><th>Essence</th><td>Magical material left by the undead, spirits and horrors, used for enchanting, runes, arcane gear and some brews.</td></tr>
          <tr><th>Ambusher</th><td>A rare monster that attacks you instead of waiting to be hunted.</td></tr>
          <tr><th>Trait, special attack</th><td>What makes a monster more than a bag of HP: standing traits and attacks that come on a fixed beat.</td></tr>
          <tr><th>Subclass, specialization, mastery</th><td>Your role at level 10, your family of skills at level 20, and the subclass branch where your masteries now grow.</td></tr>
          <tr><th>Reach</th><td>How many steps away a weapon or monster can strike.</td></tr>
          <tr><th>Tenacity</th><td>Your resistance to afflictions: bleeding, burning, poison, seals and dazes.</td></tr>
          <tr><th>Storehouse, treasury</th><td>A guild's shared materials and gold.</td></tr>
        </tbody>
      </table>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>⚙ Settings and keys</h2>
      <ul>
        <li><strong>⚙ Settings</strong> (in the menu; under More on a phone) has three pages. <strong>Display</strong>: language, text size, flavor text, a question before selling or dismantling a single item, and hiding the chat on wide screens. <strong>Account</strong>: save a guest hero with an email and password, change the password, log out. <strong>App</strong>: install the game on your phone or computer.</li>
        <li><strong>New version</strong>: when an update is released while the game is open, a bar at the bottom of the screen offers <strong>Reload</strong>. Your hero is saved on the server at every step, so reloading loses nothing.</li>
        <li><strong>Phones:</strong> everything works on a phone. Area panels are sheets you drag up and down, the skill tree has a bar under it for the node you picked, and the fight window fills the screen. A workbench fills it too: one line for every choice, and the button to make the piece stays at the bottom.</li>
        <li><strong>Keys:</strong> in a fight A attack or advance, R fall back, S skills (then 1-9 and 0), I items, D defend, B belt medicine, M belt mana potion, W skip the turn. Anywhere: 1 to 7 open the screens of the menu on the left, Enter goes to the chat and Esc out of it, P opens the pouch, K the Cooking &amp; camp window, Esc closes a window. In the skill tree: + and − zoom, arrows move, 0 fits. Settings can switch the single letters and numbers off.</li>
      </ul>
    </section>

    <section data-tab="start" class:off={tab !== 'start'}>
      <h2>🔑 Your account</h2>
      <ul class="small">
        <li><strong>Log in</strong> with your hero name or your email, plus your password. Your hero name is your username. Other players never see your email.</li>
        <li><strong>Create account</strong> with an email and a password (at least 8 characters), then name your hero.</li>
        <li><strong>Guest heroes</strong> live in this browser only: if you log out or clear your browser, they are gone. Save a guest hero in <strong>Settings › Account</strong> with an email and password. It stays the same hero, with all its items, gold and progress.</li>
        <li><strong>Forgot your password?</strong> Use "Forgot your password?" on the login screen to get a reset link by email. If no email arrives, ask an admin in chat or on <a href={DISCORD} target="_blank" rel="noopener noreferrer">Discord</a>: they can set a new password for your hero.</li>
        <li><strong>Need help?</strong> Open <strong>Support</strong> in the menu (under <strong>More</strong> on a phone) and write to the administration. It is a private line that only you and they can read, and it stays open to you when you are muted or banned. The answer comes there too, and a dot on Support shows it, also after you were away. Never write your password.</li>
        <li>After 5 wrong passwords for one hero name, logging in with that name pauses for 15 minutes. Your email still works.</li>
      </ul>
    </section>

    <!-- v0.43.9: open from the start: it is what a player comes to this chapter for. -->
    <section data-tab="classes" data-open class:off={tab !== 'classes'}>
      <h2>⚖ The classes side by side</h2>
      <ClassCompare onread={jumpClass} />
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🎭 The classes</h2>
      <p>Every hero starts <strong>classless</strong>. From level 1 a trainer in the <strong>Class Masters</strong> district of any city gives an initiation quest; finish it to join the class. Tap a class for its subclasses, mechanics and specializations.</p>
      <div class="classes">
        {#each knownClasses() as cls (cls)}
          {@const k = CLASSES[cls]}
          {@const ci = CLASS_INFO[cls]}
          <button class="ccard" onclick={() => jumpClass(cls)}>
            <span class="cicon" aria-hidden="true">{ci.icon}</span>
            <span class="cbody">
              <strong>{k.name}</strong>
              <span class="small chips"><span class="gchip">{ATTR[k.primary] ?? k.primary}</span>{#each rolesOf(cls) as r (r.id)}<span class="gchip sub">{r.name}</span>{/each}</span>
              <span class="small muted">{k.blurb}</span>
            </span>
          </button>
        {/each}
      </div>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🕯️ Classes that are on no list</h2>
      <ul>
        <li>Some classes have no trainer, no initiation quest and no page in this guide. The game never says what they are. It only drops hints: a remark, a line in your journal, a path in the skill tree that ends at nothing.</li>
        <li>You find one by <strong>doing something</strong>, with a hero of any class. Then a crest stands in your skill tree where nothing stood before. Walk to it: learn a node beside it, and you can take the class there.</li>
        <li><strong>What it costs.</strong> No gold. Your old class stays behind: its skills are forgotten and their skill points come back, and all your attribute points and passive points come back too. Level, gear, gold and everything you have made stay yours. A trainer takes you back later for the usual price.</li>
        <li><strong>The first one.</strong> The first hero of Thornvale to find such a class is named to everybody. How it was done is not.</li>
      </ul>
      {#if board.data}
        <p>There {board.data.n === 1 ? 'is one of them' : `are ${board.data.n} of them`} in Thornvale today.{#if !board.data.found.length}{' '}Nobody has found any yet.{/if}</p>
        {#if board.data.found.length}<div class="scroll"><table class="grid"><thead><tr><th>Class</th><th>First found by</th><th>When</th></tr></thead><tbody>
          {#each board.data.found as f (f.id)}<tr><th>{knows(f.id) ? className(f.id as ClassId) : f.class}</th><td>{f.name}</td><td>{new Date(f.at).toLocaleDateString(dateLocale())}</td></tr>{/each}
        </tbody></table></div>{/if}
      {/if}
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🏛 Joining a class</h2>
      <ul>
        <li>Every hero starts <strong>classless</strong>: even stats, an Oak Cudgel, and the universal skill Heavy Blow. The classless skills on the Skills tab carry you until you join a class.</li>
        <li>The <strong>Class Masters</strong> district of Hearthmoor has one trainer per class: {#each CLASS_ORDER as cls, i (cls)}{i ? (i === CLASS_ORDER.length - 1 ? ' and ': ', '): ''}<strong>{TRAINERS[cls].name}</strong> ({CLASSES[cls].name}){/each}. Each gives an <strong>initiation quest</strong> from <strong>level 1</strong>, done in Mossy Hollow. The cities of the mainland have the same trainers, and guild cities can hire them: there a trial counts wins over any monster at most five levels below you, so you can take or change a class at any time.</li>
        <li>Hand it in to join the class. Your attributes go to that class's base and every point you spent comes back; you get the class weapon, its first skill and the class's skill tree. Rangers get their wolf from then on.</li>
        <li>A hero grows in <strong>three steps</strong>: a <strong>class</strong> from level 1, a <strong>subclass</strong> at level 10 and a <strong>specialization</strong> at level 20. You choose the last two on the Skills tab when you reach their level.</li>
        <li><strong>Switching class</strong> later is possible but expensive: do the other trainer's initiation quest and pay <strong>1,000 gold per level</strong> when you hand it in. Your stats, skill tree and specialization are reset (points refunded), and your old class skills are forgotten (skill points back, gold not).</li>
        <li><strong>Resets and switches</strong> happen only at your own class trainer: attributes for 25 gold per level; the skill tree, masteries and specialization for 25 gold per level (your subclass stays); a different subclass or specialization for 10 gold per level each. Changing subclass drops your specialization. A classless hero can have stats reset by any trainer.</li>
      </ul>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🌿 Subclasses and specializations</h2>
      <ul>
        <li>A <strong>subclass</strong> is your role, chosen at level 10. Each class has two. A subclass changes your stat sheet for good and for ill, opens <strong>4 skills</strong> of its own (levels 10, 13, 16 and 19) and brings a <strong>signature mechanic</strong>: a resource or rule of its own that shows as a chip above your actions in a fight (and under each fighter in the ring). It works the same by hand, on Auto-Battle, in parties and in the ring.</li>
        <li>A <strong>specialization</strong> is the family of skills you master inside your subclass: every subclass has <strong>five</strong> to choose from, each with its own way to fight (they are listed below, and the picker on the Skill tree shows their skills). Each has <strong>8 specialist skills</strong> (levels 20, 22, 24, 27, 30, 33, 36 and 40; the classes added since the Mimic have 4, because their own mechanics do the rest) and a crown of its own on the subclass branch, with 2 masteries and 2 keystones. A hero follows <strong>one</strong> specialization; the old second specialization is gone.</li>
        <li>In the <strong>PvP ring</strong> each subclass fights with a share of its health, so tanks do not win every duel by outlasting and frail subclasses are not wiped out in a round: the share is listed with each subclass below.</li>
      </ul>
    </section>

    {#each knownClasses() as cls (cls)}
      <section data-tab="classes" class:off={tab !== 'classes'}>
        <h2 id="guide-class-{cls}">{CLASS_INFO[cls].icon} {CLASSES[cls].name}</h2>
        <p>{CLASSES[cls].blurb}</p>
        {#if CLASS_MECH[cls]}<p class="mech"><strong>{CLASS_MECH[cls].icon} {CLASS_MECH[cls].name}.</strong> {CLASS_MECH[cls].long}</p>{/if}
        <p class="small muted">{#if isSecret(cls)}No trainer teaches it. {TRAINERS[cls].name} looks after those who came back.{:else}Trainer: {TRAINERS[cls].name}.{/if} Strikes with {ATTR[CLASSES[cls].primary] ?? ''}. {CLASS_INFO[cls].gear}.</p>
        {#each rolesOf(cls) as r (r.id)}
          {@const m = mechOf(r.id)}
          <div class="sub">
            <div class="subhead"><h3>{r.name} <span class="muted small">· {r.role}</span></h3>
              <span class="small chips">{#each roleEffects(r) as e}<span class="gchip" class:bad={!e.good}>{e.text}</span>{/each}{#if PVP_HP[r.id]}<span class="gchip ring" title="Share of its health a {r.name} fights with in the PvP ring">ring {Math.round(PVP_HP[r.id] * 100)}% HP</span>{/if}</span></div>
            {#if r.blurb}<p class="small">{r.blurb}</p>{/if}
            {#if m}<p class="small mech"><strong>{m.icon} {m.name}</strong>: {m.long}</p>{/if}
            {#if specsOf(r.id).length}
              <dl class="specs">
                {#each specsOf(r.id) as s (s.id)}<dt>{s.name}</dt><dd>{s.description}</dd>{/each}
              </dl>
            {/if}
          </div>
        {:else}
          <p class="small muted">Loading subclasses…</p>
        {/each}
      </section>
    {/each}

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>👥 Echoes, clashes and hides</h2>
      <ul>
        <li><strong>Learning.</strong> A Mimic learns every special move that a foe makes while they fight, once the fight is won. A move that never came (the foe was stunned, or fell first) teaches nothing. Auto-Battle learns the same way, and so does a party fight for every Mimic in it.</li>
        <li><strong>Wearing.</strong> Echoes have slots of their own in the Echo book (Skills, Echo book): 1 at first, 2 from level 6, 3 from 14, 4 from 26, and one more from level 10 for a <strong>great Echo</strong>. There are sixty of those, one for the last guardian of every dungeon.</li>
        <li><strong>Clash.</strong> The fight screen says what the foe is about to do. An Echo of that same move, used in that turn, is a clash: +50% power, the foe loses the move and its strike, and its Poise cracks twice. A Wind-up and the blow after it are one move. The skill list marks a clash with 💥.</li>
        <li><strong>In the ring</strong> every skill counts as one of the twenty moves. A Mimic sees the kind of the rival's last skill; an Echo of the same kind, used in the same round or the next, clashes with it: +35% power, that skill rests 2 turns longer and the rival's Poise cracks twice.</li>
        <li><strong>Seal</strong> takes special moves away for a few turns (one turn less from a foe with Tenacity; in the ring resting skills rest a turn longer). <strong>Open</strong> means more damage from everybody. <strong>Counter</strong> pays back up to 3 blows a turn, at half strength in the ring.</li>
        <li><strong>Hides.</strong> Every trait of a beaten monster becomes a hide in your book. A Ravener wears one from level 10 and two from level 30.</li>
        <li>If you leave the class, the book stays yours: come back, and every Echo is still in it.</li>
      </ul>
      <div class="scroll"><table class="grid wrapc">
        <thead><tr><th>Move</th><th>What your Echo of it does</th><th class="n">Monsters that use it</th></tr></thead>
        <tbody>
          {#each echoRows as e (e.id)}<tr><th>{e.name}</th><td class="w">{e.does}</td><td class="n">{e.n.toLocaleString()}</td></tr>{/each}
        </tbody>
      </table></div>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>⚙ The boiler, machines and mixtures</h2>
      <ul>
        <li><strong>Pressure.</strong> Every Artificer carries a boiler, from level 1. It gains 1 Pressure every turn and 1 for every skill, some skills add more. Every point makes machines 8% stronger and mixtures 5%. The dial above your actions shows it, with the last three points in red.</li>
        <li><strong>The burst.</strong> When the needle reaches the top (10), the boiler bursts at the start of your next turn: 50% of your attack for every point as fire damage to the foe, 18% of your own max HP to you, though never the last of it, and a third of its health off every machine. Then it is cold again.</li>
        <li><strong>Letting it out.</strong> Defending lets out 2. <strong>Vent the Boiler</strong> (key V) is always with you, takes no slot and costs no mana: from 3 Pressure up it lets out everything in one blow of 40% for every point. It rests for a turn after that.</li>
        <li><strong>Machines</strong> are creatures you build with skills: they have health of their own, foes strike at them, and they strike after you. Use the same skill again and the machine gets another <strong>part</strong>, up to 3: 50% more damage and 15% more health for each, and it is repaired. Two machines stand at once; a third takes the place of the oldest. They run down after 6 turns, except those of a <strong>Siegewright</strong>: those stay until they are broken, and hit two and a half times as hard.</li>
        <li><strong>Blowing them up.</strong> Some skills blow up your best machine, or all of them, for more damage with every part they had. In the battle for a land machines stand on good ground and hit 25% harder.</li>
        <li><strong>Mixtures.</strong> A <strong>Flaskmaster</strong> carries four reagents: Ember Salt, Hoar Glass, Bogwater and Quicksilver, up to 3 vials of each. Tap two of them in a fight, or the same one twice, and throw: ten mixtures in all. They cost two vials and nothing else. One vial fills up every turn, always the emptiest.</li>
        <li><strong>The recipe book</strong> on the Skills page is empty at first. Nobody tells you what a mixture does: throw it, win the fight, and it gets its page. Known mixtures have a button of their own in fights.</li>
        <li><strong>Auto-Battle</strong> builds, adds parts, mixes, and lets the steam out in time.</li>
      </ul>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>📜 Oaths, Weight and seals</h2>
      <ul>
        <li><strong>Swearing.</strong> An Oathsworn brings three oaths into every fight and stands under one at a time. The first is sworn before the first blow. Whenever you are under none, you can swear another, and it takes no turn. Each oath says what you will not do.</li>
        <li><strong>Weight.</strong> Every turn you keep your oath adds 1 Weight, 10 at most, and some skills add more. A Weight is worth 3% damage with one seal on the oath, 4% with two, 5% with three and 6% with four. Harder promises carry more seals.</li>
        <li><strong>Kept.</strong> For every Oathsworn but the Forsworn each Weight also takes 1% off the blows against you. A <strong>Vowkeeper</strong> can say <strong>By My Word</strong> (key V, level 10) from 5 Weight up: this turn and the next every Weight counts double and nothing can break the oath. It takes no turn and no mana.</li>
        <li><strong>Broken by accident.</strong> All the Weight falls on you: 2.5% of your max HP for each, though never the last of it. Then comes <strong>Shame</strong>: 3 turns with 20% less damage and no new oath. A cracked seal on a button warns you that pressing it breaks your oath.</li>
        <li><strong>Broken on purpose.</strong> A <strong>Forsworn</strong> has <strong>Break It</strong> (key V, level 10): from 3 Weight up it ends the oath and throws 35% of your attack at the foe for every Weight, a tenth more for every seal after the first. No pain, no Shame, and the next oath can be sworn at once. Technically and one skill of every specialization break oaths too. When an oath of theirs breaks by accident, it hurts half as much, the foe gets half of the blow and the Shame is over in a turn.</li>
        <li><strong>One after the other.</strong> An oath broken in this fight can be sworn again only when all the others you brought are broken as well.</li>
        <li><strong>Forbidden moves.</strong> Some skills forbid the foe its special moves. It may make them all the same, but each one costs it arcane damage. In the ring this counts for every skill of your rival.</li>
        <li><strong>The oath book</strong> on the Skills page holds your oaths and the order in which you swear them. Fights won with an oath earn it stars, and so does breaking it on purpose: at 10, 50 and 200 it gets one, worth 5% of its Weight.</li>
        <li><strong>The ten great oaths</strong> have four seals each. Every specialization has one, behind the keystone of its crown on the subclass tree.</li>
        <li><strong>Auto-Battle</strong> swears your oaths in order and does not break them for nothing: only when your health is low.</li>
      </ul>
      {#if tab === 'classes' && game.oaths.length}
        <div class="scroll"><table class="grid wrapc">
          <thead><tr><th>Oath</th><th>What breaks it</th><th class="n">Seals</th><th class="n">Level</th></tr></thead>
          <tbody>
            {#each game.oaths as o (o.id)}<tr><th>{o.name}</th><td class="w">{o.rule}{#if o.subclass}{' '}<span class="muted">{game.subclasses.find((s) => s.id === o.subclass)?.name ?? ''}</span>{/if}</td><td class="n">{o.seals}</td><td class="n">{o.min_level}</td></tr>{/each}
          </tbody>
        </table></div>
      {/if}
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🌗 Two souls: the Day and the Night</h2>
      <ul>
        <li><strong>One body, two people.</strong> A Twinsoul is the Day and the Night. Each of them has a health bar of its own, as long as yours. One is out and fights, the other one is inside. You fall only when both have fallen.</li>
        <li><strong>Changing places</strong> (key C) takes no turn. You can do it once a turn. Bleeding, burning and poison stay with the one who caught them: inside, they wait.</li>
        <li><strong>The Day</strong> hits 10% harder. <strong>The Night</strong> takes 10% less damage. By day the first number doubles, by night the second, and the one whose hour it is starts the fight.</li>
        <li><strong>Whose skill it is.</strong> A sun means that only the Day can do it, a moon that only the Night can. Press a skill of the one inside, and they change places for it. If they have changed places this turn already, the skill is closed until the next one.</li>
        <li><strong>Inside.</strong> The one inside heals 3% of your max HP every turn and gains 1 <strong>Rest</strong>, 5 at most. When it comes out, its first blow is 10% stronger for each.</li>
        <li><strong>Kindred.</strong> The one inside heals 4%. Whoever goes in leaves something behind: the Day a shield of 6% of your max HP, the Night 5% of your mana. <strong>Side by Side</strong> (key V, level 10) brings both of you out for two turns: every skill is open, the damage you take is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn and no mana.</li>
        <li><strong>Riven.</strong> The one inside gathers <strong>Grudge</strong> instead of Rest: 1 a turn, and 1 more in a turn when you are hit, 6 at most. When it comes out, it strikes at once for 18% of your attack for each: fire from the Day, shadow from the Night. At 6 it breaks out by itself, half again as hard, and pushes the other one in, which costs 5% of your max HP. <strong>Say That Again</strong> (key V, level 10) adds 3 Grudge for 6% of your max HP, and takes no turn.</li>
        <li><strong>The last one.</strong> When one of them falls, the other stands up at once. It fights alone: 15% harder, but there is nobody to change places with, nobody rests, and half of the skills are gone. After the fight both are there again, and your health is what the two of them had left between them.</li>
        <li><strong>In the ring</strong> your rival sees who is out and how the one inside is doing. When the time runs out, the health of both counts.</li>
        <li><strong>Auto-Battle</strong> changes places for a skill it wants, to use up Rest or Grudge, when a heavy blow is coming, and when the one who is out is badly hurt.</li>
      </ul>
    </section>

    {#if knows('unwritten')}
    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>✒️ The desk, the sentence and the Words</h2>
      <ul>
        <li><strong>You have no skills. You write them</strong>, at your desk on the Skills page. Nobody else has them.</li>
        <li><strong>Two pages make a skill.</strong> Every combo in your Combo book is a page. Four pages are open to every Unwritten, and each combo you land for the first time adds one. You join two:
          <table><tbody>
            <tr><th>First page</th><td>its state is what the skill <strong>reads</strong> on the foe and cashes in; its element says how the skill strikes</td></tr>
            <tr><th>Second page</th><td>its element is what the skill strikes with; its state is what the skill <strong>leaves</strong> on the foe for 3 turns</td></tr>
          </tbody></table>
        </li>
        <li><strong>How it strikes</strong> comes from the element of the first page:
          <table><tbody>
            <tr><th>⚔ Physical</th><td>one plain blow, the hardest of them</td></tr>
            <tr><th>🔥 Fire</th><td>burns on for 3 turns</td></tr>
            <tr><th>❄ Frost</th><td>the foe hits softer</td></tr>
            <tr><th>⚡ Lightning</th><td>three hits</td></tr>
            <tr><th>☣ Poison</th><td>a small blow and a lot of poison</td></tr>
            <tr><th>☾ Shadow</th><td>heals you for part of the damage</td></tr>
            <tr><th>✦ Arcane</th><td>raises a shield</td></tr>
          </tbody></table>
        </li>
        <li><strong>How many.</strong> You start with two pages, and more come at levels 3, 6, 10, 14, 18, 23, 28, 34, 40 and 46. Crossing out and writing anew costs nothing. <strong>Write the rest for me</strong> fills what is empty.</li>
        <li><strong>Ink</strong> is what you spend skill points on. Each ink changes a skill in its own way, and it can be in one skill at a time. <strong>The title</strong> is yours, up to 24 letters.</li>
        <li><strong>The sentence.</strong> Every skill you wrote that finds what it reads adds a <strong>Word</strong>, 5 at most. Each Word adds 5% damage to what you wrote. A skill that finds nothing to read begins a new sentence.</li>
        <li><strong>Great Works.</strong> From level 25 the second page of one skill may be a grand combo, from level 45 of two. A Great Work leaves nothing on the foe. It takes the whole sentence with it and hits 12% harder for each Word. Ready again 7 turns later.</li>
        <li><strong>Rewriting</strong> (key C): you cross out the state on the foe and write another one over it, one that a skill of yours reads. It takes no turn, and you can do it every 3 turns.</li>
        <li><strong>Rhymester: rhymes.</strong> A skill with the same element as the one before it rhymes: +25% damage. Then the pair is closed, and the next skill opens a new one. The <strong>Refrain</strong> (key V, level 10) lets your last skill happen once more, at 60%. It always rhymes, and it takes no turn and no mana.</li>
        <li><strong>Proofreader: Corrections.</strong> Every skill that finds what it reads leaves 1 Correction on the foe, 6 at most. For each the foe takes 3% more damage from you and hits you 2% softer. <strong>Strike It Out</strong> (key V, level 10) needs 3: it hits for 35% of your attack for each, and the foe forgets the move it has announced. It takes no turn.</li>
        <li><strong>In the ring</strong> all of this works as well. Strike It Out does not make a rival forget; they hit softer instead. Everybody can read your sentence.</li>
        <li><strong>Auto-Battle</strong> keeps the sentence going, rewrites when there is nothing to read, and saves a Great Work for a long sentence.</li>
      </ul>
    </section>
    {/if}

    {#if knows('tidecaller')}
    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🌊 The tide, the Swell and what the sea leaves</h2>
      <ul>
        <li><strong>The tide.</strong> A Tidecaller starts a fight at low tide, and the tide turns by itself every 4 turns. The card above your actions shows the shore and how long it stays that way.
          <table><tbody>
            <tr><th>Low tide</th><td>your attacks and physical skills hit 20% harder</td></tr>
            <tr><th>High tide</th><td>your spells hit 20% harder, your healing and shields are 30% stronger, and foes hit you 10% softer</td></tr>
          </tbody></table>
        </li>
        <li><strong>Swell.</strong> Whatever you do that fits the tide gathers 1 Swell, 5 at most: an attack that lands at low tide, a spell or a skill that helps you at high tide. The skill list marks what fits with 🌊.</li>
        <li><strong>When the water comes in</strong>, all the Swell breaks over the foe as a wave: 25% of your attack for each. <strong>When it goes out</strong>, it takes your wounds along: 3.5% of your max HP for each, and bleeding, burning and poison with it. Then you gather it anew.</li>
        <li><strong>Calling the tide</strong> (key C) turns it at once. It takes no turn, and you can do it every 4 turns.</li>
        <li><strong>Shorewalker: the beach.</strong> At the start of a fight and whenever the water goes out, two things lie there, and you may take one of them for no turn (keys X, F, G). What you leave goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most.
          <table><tbody>
            <tr><th>An Anchor</th><td>120% of your attack</td></tr>
            <tr><th>A Barrel of Rum</th><td>15% of your max HP</td></tr>
            <tr><th>The Ship's Bell</th><td>the foe forgets the move it has announced; in the ring your rival hits softer in their next turn</td></tr>
            <tr><th>An Old Net</th><td>the foe hits 30% softer for 2 turns</td></tr>
            <tr><th>A Locked Chest</th><td>25% of your mana</td></tr>
            <tr><th>One Boot</th><td>50% of your attack, and 2 Swell</td></tr>
            <tr><th>A Message in a Bottle</th><td>your skills are ready 2 turns sooner</td></tr>
            <tr><th>Wet Gunpowder</th><td>burns for 40% of your attack every turn, 3 turns</td></tr>
          </tbody></table>
        </li>
        <li><strong>The Sea Steps Back</strong> (key V, level 10): the water goes out at once and low tide starts anew. Three things lie on the beach, and you may take two. No turn, ready again 7 turns later.</li>
        <li><strong>Moonherd: the Moon.</strong> It grows by 1 every turn and by 1 more whenever the tide turns. It is full at 6. Each step adds 2% damage.</li>
        <li><strong>Spring Tide</strong> (key V, level 10) needs a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again. No turn.</li>
        <li><strong>In the ring</strong> the tide turns every 2 rounds, and the Moon is full at 3. Everybody sees how your water stands.</li>
        <li><strong>Auto-Battle</strong> takes what lies on the beach, keeps the rum for when it is needed, and calls the tide when the Swell is full or your wounds are deep.</li>
      </ul>
    </section>
    {/if}

    {#if knows('deathless')}
    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>👻 Candles, the body and the ghost</h2>
      <ul>
        <li><strong>The candles.</strong> A Deathless starts a fight with 3 of them. While you are in your body, one lights again every 4 turns.</li>
        <li><strong>Stepping out</strong> (key C) takes no turn, and you can go through that door once a turn, in one direction. Your body stays where it is and keeps its health.</li>
        <li><strong>Outside</strong> you deal 20% more damage, and every blow goes right through you: strikes, special moves, companions of the foe. You have no hands, so there is no Defend and nothing from the belt, and your answer waits. Skills that heal you reach your body. Bleeding, burning and poison wait there too.</li>
        <li><strong>Every turn that you end outside costs a candle.</strong> When the last one goes out, you are back in your body, and there is no light left for a fall.</li>
        <li><strong>The fall.</strong> A blow that would kill you only fells your body while a candle burns. You go on as a ghost, and nobody can hurt you. If a foe dies in that time, your body gets up with 35% of your max HP. If the last candle goes out first, you fall like everybody else. The turn in which your body falls costs no candle.</li>
        <li><strong>Revenant: Breath.</strong> An attack that lands from outside gives 15 Breath, a skill 25, and each point adds 0.2% damage. If your body is down and you have 100, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight. Each time leaves a <strong>scar</strong>: 12% more damage until the fight is over. <strong>Tear Loose</strong> (key V, level 10): you leave your body with a blow of 40% of your attack, and of up to 160% more, the more health your body has lost. No turn, ready again 5 turns later.</li>
        <li><strong>Ferryman: Coins.</strong> Every turn that you end outside leaves a Coin on the foe, 4 at most, and each adds 5% damage. Step back in yourself and you collect: 40% of your attack and 4% of your max HP for each Coin, and from 2 Coins on a candle lights again. If the last candle puts you back, the Coins stay there. If your body is down, a Coin pays for a turn when the last candle flickers. <strong>The Crossing</strong> (key V, level 10): a candle goes out, you step out and take the foe with you. It drops the move it has announced and does not strike this turn, and 2 Coins lie on it. No turn, two candles needed, ready again 8 turns later.</li>
        <li><strong>In a party</strong> the others see how your body is. When your last candle goes out and your body is down, somebody pulls you up with 1 HP.</li>
        <li><strong>In the ring</strong> you have 2 candles and none of them lights again by itself. Half of every blow still finds you outside, but nothing finds you when your body is down. You bring a part of your attack and health there, less at low levels than at high ones.</li>
        <li><strong>Auto-Battle</strong> steps out before a hard blow, when it goes badly and while all candles burn. A Ferryman comes back for the Coins.</li>
      </ul>
    </section>
    {/if}

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🃏 The hand, omens and Certainty</h2>
      <ul>
        <li><strong>Your skills are a deck.</strong> Every skill an Augur equips is a card. In a fight you hold three of them and can use only those. At the start of every turn your hand is full again.</li>
        <li><strong>A played card</strong> goes to the discard and stays away for 2 turns at least. When the deck is empty, the discard is shuffled in. So your skills have no cooldowns; what would shorten a cooldown gives a card you play a chance to go straight back into your hand.</li>
        <li><strong>A thin deck.</strong> With fewer than 5 skills equipped, two plain cards join them: The Fool, a blow for no mana, and The Full Cup, a sip of health and mana. A small deck brings your best cards back sooner, a large one has more answers. Your deck lies on the Skills page.</li>
        <li><strong>Omens</strong> (from level 4). Instead of playing a card, lay it face down and say what the foe is going to do, and when. It costs the mana of the card and no turn, once a turn. Keys: C, X, F for the first, second and third card.
          <table><tbody>
            <tr><th>When</th><td>this turn: 60% of the card</td><td>next turn: 100%</td><td>the turn after that (level 8): 150%</td></tr>
            <tr><th>What</th><td>it strikes: ×1</td><td>it makes a special move: ×1.4</td><td>it does nothing: ×1.5</td></tr>
          </tbody></table>
        </li>
        <li><strong>If you are right</strong>, the card strikes by itself just before the foe acts, and you gain 1 Certainty. A card that heals or shields does that instead. <strong>If you are wrong</strong>, nothing happens, the card goes to the discard and you lose 1 Certainty.</li>
        <li><strong>How many.</strong> One omen can wait at a time, two from level 8.</li>
        <li><strong>How to be right.</strong> Look at the intent of the foe: that is what it does this turn. Under the ⓘ next to it you see on which turns it makes its special moves, so you can count ahead. A foe that is stunned, broken or still on its way to you does nothing. And you can help: say that it will do nothing, then stun it.</li>
        <li><strong>Certainty</strong>: up to 5, and each one adds 4% damage. Some skills bring it, some hit harder for each one you hold, and a few spend all of it at once.</li>
        <li><strong>Doomreader.</strong> Each Certainty adds 8% damage. It Is Written (key V, level 10): every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. So say something bold about a distant turn, and then do not wait for it.</li>
        <li><strong>Fatebinder: the row.</strong> Every card you play joins a row, and the third one closes it. Cards have suits: Cups do no damage, Blades are physical, Suns are fire and lightning, Moons are everything else.
          <table><tbody>
            <tr><th>Pair</th><td>two of one suit</td><td>the third card hits 25% harder</td></tr>
            <tr><th>Three suits</th><td>no suit twice</td><td>40% harder, and you draw one card more</td></tr>
            <tr><th>One suit</th><td>three of the same</td><td>75% harder</td></tr>
          </tbody></table>
          If a Cup closes the row, the bonus waits for your next blow.
        </li>
        <li><strong>Double or Nothing</strong> (key V, level 10): you toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing and all your Certainty is gone. You win half of the time, and 6% more often for each Certainty. <strong>Another Three</strong> (key G): you throw your hand away and draw a new one. Neither takes a turn, and both are ready again 2 turns later.</li>
        <li><strong>A Fatebinder who is wrong</strong> takes the card back into the hand and loses nothing.</li>
        <li><strong>In a party</strong> everybody's omens are about the same foe. They are held against it just before it strikes.</li>
        <li><strong>In the ring</strong> an omen is about the first thing your rival does in a turn: an attack (×1.4), a skill (×1), or neither (×1.8). You walk in with 2 Certainty, because you have known about this duel for some time. Your rival sees that a card is lying there and when it is due, and not what it says. If one lies there about you, do something nobody would expect.</li>
        <li><strong>Auto-Battle</strong> counts the turns of the foe and is right more often than not.</li>
      </ul>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>⏳ Sand, turns taken back and turns owed</h2>
      <ul>
        <li><strong>Sand.</strong> An Hourkeeper starts a fight with 1 Sand and gains 1 every turn, 6 at most. Some skills bring more. In a fight you see it in an hourglass, and beside it a strip of time: what has been on the left, what is still to come on the right.</li>
        <li><strong>Take a turn back</strong> costs Sand and no turn:
          <table><tbody>
            <tr><th>1 turn (key C)</th><td>2 Sand</td><td>from level 1</td></tr>
            <tr><th>2 turns (key X)</th><td>3 Sand</td><td>from level 4</td></tr>
            <tr><th>3 turns (key F)</th><td>4 Sand</td><td>from level 8</td></tr>
          </tbody></table>
        </li>
        <li><strong>What comes back.</strong> 60% of the health you have lost since the start of that turn. Your healing power makes it more. Bleeding, burning and poison are gone. A shield that the foe has put up since then is gone too. Blows of yours that missed in those turns land after all.</li>
        <li><strong>What does not.</strong> The foe keeps its wounds, and your skills keep their cooldowns. A turn that has been taken back is forgotten, so the same one cannot be taken back twice.</li>
        <li><strong>When to do it.</strong> The buttons show what every choice brings now. The best moment is right after a heavy blow: one turn back is cheap and gives back most of it. If you lose a little every turn, wait for three.</li>
        <li><strong>Remembrancer: it happens again.</strong> 40% of the damage that you dealt in the turns you take back lands once more. So a turn in which you hit hard and were hit hard is worth taking back twice over.</li>
        <li><strong>Stop the Clock</strong> (key V, level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later. In the ring your rival hits 40% softer in the next turn.</li>
        <li><strong>Spendthrift: borrow a turn.</strong> Borrow a Turn (key V, level 10) lets you act once more, once a turn, and costs no Sand. You owe that turn. For every turn you owe you hit 8% harder, and you can owe 2.</li>
        <li><strong>The foe comes for it.</strong> 4 turns after you took it, or after 2 turns if you have less than half of your health, the foe strikes once more in its turn. It is a plain blow, without a special move, and you see on the strip of time when it comes. If the foe falls first, you owe nobody anything.</li>
        <li><strong>Paid in Sand</strong> (key G) costs 3 Sand and no turn, and one owed turn is gone.</li>
        <li><strong>Later.</strong> Some skills land once more, two or three turns after you have used them. That blow is on its way whatever you do, and you see it on the strip of time.</li>
        <li><strong>In a party</strong> the foe comes for an owed turn after its own strikes, and it hits the one who owes it.</li>
        <li><strong>In the ring</strong> every rival of a Spendthrift gets a new button: Take their turn. It gives one more action at any time, and 12% more damage for every round they have waited. After 3 rounds the turn comes to them by itself. So a Spendthrift has to win fast, or pay.</li>
        <li><strong>Auto-Battle</strong> takes turns back when it is worth the Sand, stops the clock before a heavy blow, borrows while your health is good and pays when it is not.</li>
      </ul>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🚩 Orders, the banner and the plan</h2>
      <ul>
        <li><strong>Command.</strong> A Marshal starts a fight with 2 Command and gains 1 every turn, 5 at most. Some skills bring more. In a fight you see it as five pennants.</li>
        <li><strong>Orders</strong> cost Command and no turn. You can give one a turn, before or after what you do yourself.</li>
        <li><strong>Strike!</strong> (key C) somebody acts once more. For you it costs 3, for your companion or for one hero of your party 2. A companion strikes at once, together with everything you have called. A hero gets one more action in this turn.</li>
        <li><strong>Shields up!</strong> (key X, level 4, 1 Command) you guard this turn, and still act, and get a shield of 5% of your max HP.</li>
        <li><strong>Focus!</strong> (key F, level 8, 1 Command) points at the foe in front, for this turn and the next two. Every new hand that strikes it, yours, a companion's, a friend's, and every different skill of yours, makes all blows on it 8% stronger, 5 hands at most. Give the order again before it ends, and the hands stay.</li>
        <li><strong>Linebreaker: the banner.</strong> Plant the Banner (key V, level 10) costs 1 Command and no turn. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less. By your own banner everybody hears you: Strike! for the whole party and its companions costs 4, and Shields up! guards all of you for the same 1.</li>
        <li><strong>The banner falls</strong> when you fall back, and when an announced blow wounds you while you are not defending. It stays when a foe of a pack dies and the next one steps up. Another one can be planted 3 turns later.</li>
        <li><strong>Charge!</strong> (key V again) takes it up and runs with it: 40% of your attack for every turn it has stood, 200% at most. It takes no turn, and it carries you to the foe.</li>
        <li><strong>Tactician: the plan.</strong> From level 10 you can write down three steps, one for each turn: Attack, a skill or Defend. It takes no turn. The first thing you do in a turn is the step; items, Skip and Fall back do not count, and the plan waits. A green flag marks the buttons that keep to it.</li>
        <li><strong>A step that comes true</strong> hits 20% harder, or gives a shield of 6% of your max HP. After the third one the plan ends the way its last step says, and you gain 1 Command:
          <table><tbody>
            <tr><th>Last step</th><td>three different steps</td><td>two</td><td>always the same</td></tr>
            <tr><th>Attack: a blow</th><td>150% of attack</td><td>100%</td><td>60%</td></tr>
            <tr><th>Skill: mana, and every skill ready sooner</th><td>12%, 3 turns</td><td>8%, 2 turns</td><td>5%, 1 turn</td></tr>
            <tr><th>Defend: a shield, and health</th><td>18% and 9% of max HP</td><td>12% and 6%</td><td>7% and 4%</td></tr>
          </tbody></table>
        </li>
        <li><strong>Seen coming.</strong> A Defend that you planned for the turn of an announced blow is the best step there is: 60% of what is left of the blow is gone, the foe loses its footing (a combo state), and you gain 2 Command. The foe tells you when its next special attack comes, so count.</li>
        <li><strong>A torn plan</strong> costs nothing but the plan. You can write another one at once.</li>
        <li><strong>Countermand</strong> (key V, level 10) costs 3 Command and no turn: the foe forgets the move it has announced, and does not strike this turn. In the ring your rival hits 40% softer in the next turn.</li>
        <li><strong>In the ring</strong> every side has a banner of its own. Your rival sees that you have a plan and how far it has got, but not what it says.</li>
        <li><strong>Auto-Battle</strong> plants the banner early and charges when it finishes the foe. It writes a Defend where the announced blows fall, and gives Strike! to whoever hits hardest for the price.</li>
      </ul>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>🗡 Class weapons and headgear</h2>
      <p><strong>Weapons.</strong> Scythe: two-handed, cuts with your spell attack (Intellect), +4% crit, reach 2, braces against a foe that steps in. Totem: one-handed, strikes with your spell attack and adds spell damage, +2% dodge, reach 2, the other hand stays free. Lute: two-handed, hits with Dexterity from 4 steps (so a Bard stands in the back row of a party), +2% crit, +3% double strike, a parting chord when you fall back. Chain blade: two-handed, the only weapon that hits with Agility, reach 3, +3% crit, +2% dodge, braces at 40%. Each has its own weapon proficiency. Every tier can also be crafted: scythes (Smithing) and totems (Woodworking) at the Arcane Workshop, lutes (Woodworking) at the Ranged Workshop, chain blades (Smithing) at the Melee Workshop.</p>
      <p><strong>Class headgear.</strong> The Armorer also sells a head piece for each new class, levels 1 to 30, that any hero may wear: the Necromancer's <em>bone circlet</em> (robe; Intellect and Resolve), the Druid's <em>antler crown</em> (medium armor; Intellect and Vitality), the Bard's <em>feathered hat</em> (light armor; Dexterity and Spirit) and the Mimic's <em>beast mask</em> (light armor; Agility and Vitality, in all 18 tiers). They are crafted too: circlets by Tailoring at the Arcane Workshop, crowns by Leatherworking at the Melee Workshop, hats and masks by Leatherworking at the Ranged Workshop.</p>
      <p><strong>Crossbow and goggles.</strong> The crossbow is the Artificer's: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most. It shoots bolts, one per hit; without bolts it hits for 60% and reaches 1. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all 18 tiers.</p>
      <p><strong>Guns.</strong> Three guns any hero may carry, all shooting shot with Dexterity and training the Firearms skill. The <strong>pistol</strong> is one-handed (reach 3, +5% crit, a parting shot when you fall back) and goes with another pistol, a shield or a grimoire. The <strong>musket</strong> is two-handed and slow (reach 7, ignores 30% of physical resistance, you open a fight 2 steps further away, +10% from 4 steps, −15% point blank). The <strong>blunderbuss</strong> is two-handed (reach 3, 25% more at 1 step or closer, 10% of its blows stun). Its shot is 5 pellets: each deals its own damage and can turn critical on its own, and together they do what one blow would. The Fletcher sells them, and they are cast by Smithing at the Ranged Workshop.</p>
      <p><strong>Vowblade and blindfold.</strong> The vowblade is the Oathsworn's: two-handed, the only weapon that hits with Resolve, and with half of your Strength on top. Reach 2, 5% of its blows stun, 5% slower than most, and it braces against a foe that steps in at 40%. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The blindfold is heavy headgear with Resolve and Vitality, in all 18 tiers.</p>
      <p><strong>Twinblade and two-sided hood.</strong> The twinblade is the Twinsoul's: two-handed, one handle with a blade at each end. It hits with Spirit, and with half of your Agility on top. Reach 2, strikes twice 5% more often, +2% dodge. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The hood is light headgear with Spirit and Agility, in all 18 tiers.</p>
      <p><strong>Clock hand and nightcap.</strong> The clock hand is the Hourkeeper's: two-handed, the long hand of a tower clock, sharpened at the end. It hits with Intellect. Reach 2, and 4% of its blows strike twice. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The nightcap belongs to the robes and carries Intellect and Vitality, in all 18 tiers, at the Armorer.</p>
      <p><strong>Quill and paper hat.</strong> The quill is two-handed: a feather as long as a spear, sharpened at the end. It hits with Intellect, and with half of your Spirit on top. Reach 4 (so it stands in the back row of a party), +2% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The paper hat belongs to the robes and carries Intellect and Spirit, in all 18 tiers, at the Armorer.</p>
      <p><strong>Trident and sou'wester.</strong> The trident is two-handed and hits with Agility, and with half of your Intellect on top. Reach 3, +2% critical chance. The Weaponsmith forges it as a fork and does not ask, and it is crafted by Smithing at the Melee Workshop. The sou'wester belongs to the light armor and carries Agility and Intellect, in all 18 tiers, at the Armorer.</p>
      <p><strong>Grave spade and shroud.</strong> The grave spade is two-handed and hits with Vitality, and with half of your Strength on top. Reach 2, +2% critical chance, one blow in twenty stuns, 5% slower than most. The Weaponsmith sells it and does not know who asked for it, and it is crafted by Smithing at the Melee Workshop. The shroud belongs to the medium armor and carries Vitality and Strength, in all 18 tiers, at the Armorer. It fits everybody.</p>
      <p><strong>Deck of cards and veil.</strong> The deck is the Augur's: two-handed, playing cards with sharp edges, thrown one at a time. It hits with Spirit, and with half of your Intellect on top. Reach 4 (so it stands in the back row of a party), +3% critical chance. The Curio shop sells it, and it is crafted by Woodworking at the Arcane Workshop. The veil belongs to the robes and carries Spirit and Intellect, in all 18 tiers, at the Armorer.</p>
      <p><strong>Banner spear and plumed helm.</strong> The banner spear is the Marshal's: two-handed, a long spear with a flag under the point. It hits with Strength. Reach 2, +2% dodge, 5% slower than most, and it strikes a foe that steps in for half a blow. The Weaponsmith sells it, and it is crafted by Smithing at the Melee Workshop. The helm is heavy headgear with Strength and Spirit, in all 18 tiers.</p>
      <p class="note">On instinct (land battles, missed turns in the ring) a hero starts songs, raises the dead and takes a beast shape by themselves.</p>
    </section>

    <section data-tab="classes" class:off={tab !== 'classes'}>
      <h2>💡 Suggested builds</h2>
      <ul>
        <li><strong>Warden:</strong> Strength first, then Vitality, and some Resolve so spells and poison do not go straight through your armor.</li>
        <li><strong>Arcanist:</strong> Intellect for damage, enough Spirit to keep casting (mana no longer comes from Intellect), then Vitality: you start with the least HP.</li>
        <li><strong>Ranger:</strong> Dexterity for bow damage and crits, Agility for speed and dodge, then Vitality.</li>
        <li><strong>Priest:</strong> Intellect and Spirit together: Spirit is your mana and makes your heals and shields stronger. Add Vitality and Resolve to stay standing.</li>
        <li><strong>Monk:</strong> Dexterity for fists and staves, Agility for speed and dodge, then Vitality. Bare fists hit like a weapon of your level (3 + 1.5 per level).</li>
        <li><strong>Necromancer:</strong> Intellect for your spells and your raised dead, then Vitality and Resolve: you have the least health of any class, so let your dead and Undying keep you up.</li>
        <li><strong>Druid:</strong> Intellect for spells and totem blows, Vitality for the bear, Spirit if you heal as a tree.</li>
        <li><strong>Bard:</strong> Dexterity for lute blows and crits, Spirit for songs (they cost mana), then Vitality: a Bard stands in the back row of a party.</li>
        <li><strong>Mimic:</strong> Agility for everything (your chain blade hits with it, and it brings speed and dodge), then Vitality: you want to live long enough to see what the foe can do. Wear Echoes of the moves you meet most often: Wind-up, Piercing blow and Searing strike are the commonest.</li>
        <li><strong>Artificer:</strong> Dexterity for everything, then Vitality, because the boiler takes its share of your health when it bursts. Watch the needle: build and mix while it climbs, and let the steam out two or three points before the top. A Siegewright wants two machines on the field as early as possible and then a part for each; a Flaskmaster learns the whole recipe book first, it takes ten throws.</li>
        <li><strong>Oathsworn:</strong> Resolve for everything: your vowblade hits with it, and spells and poison slide off you. Then Vitality, and Strength where your armor brings it. Start with oaths you would keep anyway. A Vowkeeper picks one that lasts the whole fight; a Forsworn picks the one with the most seals that survives five turns, breaks it, and swears the next.</li>
        <li><strong>Twinsoul:</strong> Spirit for everything: your twinblade hits with it, and it brings mana and stronger heals. Then Vitality, which counts for both of you, and Agility where your armor asks for it. Carry skills of the Day and of the Night in equal parts, so there is always a reason to change. A Kindred changes every three turns or so; a Riven lets the Grudge grow to five, and never forgets that at six nobody will ask.</li>
        <li><strong>Hourkeeper:</strong> Intellect for everything: it is your attack, and every point also makes you 0.3% faster. Then Vitality, because what you take back is a share of what you had. Wear robes. A Remembrancer keeps 4 Sand for the turn in which a heavy blow is announced. A Spendthrift borrows in the first turns, while everybody is still healthy, and keeps 3 Sand to pay.</li>
        <li><strong>Augur:</strong> Spirit for everything: your cards hit with it, and it brings mana and stronger heals. Then Vitality, and Intellect where your robes bring it. Equip at least one Cup, so that there is something to heal you. A Doomreader lays an omen every turn, two turns ahead, and reads them out when two are waiting. A Fatebinder builds the deck out of one suit or evenly out of three, and tosses the coin only with 3 Certainty or more.</li>
        {#if knows('unwritten')}<li><strong>Unwritten:</strong> Intellect for everything, then Vitality, and Spirit where your quill and your robes ask for it. Write your skills in a circle: what one leaves, the next one reads, and the last leaves what the first reads. Land combos of every kind, because each new one is a new page. A Rhymester puts two skills of the same element side by side. A Proofreader keeps Strike It Out for the blow that has been announced.</li>{/if}
        {#if knows('tidecaller')}<li><strong>Tidecaller:</strong> Agility first, then Intellect where your trident asks for it: it hits with both. Bring blows and spells, half and half, and do what fits the water. Call the tide when your Swell is full, or when you are hurt and it is high. A Shorewalker keeps the bell and the net for the blow that has been announced. A Moonherd calls the tide as often as possible, because the Moon grows with it, and saves the big skills for Spring Tide.</li>{/if}
        {#if knows('deathless')}<li><strong>Deathless:</strong> Vitality for everything: your spade hits with it, and it is your health. Then Strength where your spade and your armor ask for it. Step out when a heavy blow is announced, and step back in before the last candle is gone, so that one is left for the fall. A Revenant lets the body take a beating first and tears loose when there is little of it left. A Ferryman goes out for two turns, comes back for the Coins and lights a candle with them.</li>{/if}
        <li><strong>Marshal:</strong> Strength for everything, then Vitality, and Spirit where your armor brings it. Hire a companion as soon as you can: it hears Strike! for less than you do. A Linebreaker plants the banner in the first turn, defends when a heavy blow is announced, and charges to finish. A Tactician counts the turns to the next special attack and writes the Defend there.</li>
        <li>Fighting bosses? A little Resolve goes a long way: their burns, bleeds, seals and dazes all break on tenacity.</li>
      </ul>
    </section>

    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>🧭 From the isle to a banner</h2>
      <ol>
        <li><strong>Hearthmoor Isle.</strong> New heroes wash ashore at the Wreck of the Gull, a hunting place on the isle's shore, where Captain Brannoc finds them. The isle is safe: nobody may attack another hero there and dying costs no gold. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach fighting, gear, shops, gathering, crafting and a class, one at a time. The fifteenth is the Harbourmaster's.</li>
        <li><strong>The Hearth Moot.</strong> At level 5 the envoys of the crowns arrive, and the truce ends with the Briarsworn assassin in Mossy Hollow, a level 6 boss. Use <em>Call for help</em> if he is too strong alone.</li>
        <li><strong>Passage off the isle.</strong> No road or sea lane leaves Hearthmoor Isle. After the Moot, walk to the <strong>Harbour</strong> in Hearthmoor and take <em>Passage off the isle</em> from Osric Harrow, the Harbourmaster. At level 6 you choose your banner there: one of the six kingdoms or the Free City of Ashcross (compare them below). The ship takes you to that side's capital at once, and no ship ever comes back to the isle. Heroes of level 10 or more who skipped the story may board without it.</li>
        <li><strong>Keepsakes.</strong> Most story quests (and the steward's last first-days quest) give a keepsake: a unique item that stays with you and cannot be traded, sold, mailed or dropped. Use it once on the Hero tab (Stats) for Thornweb points or attribute points, for good.</li>
        <li><strong>First days.</strong> In your capital, the <strong>Steward's hall</strong> gives quests only to your side. There are fifteen, up to level 30. The first four are for your first days: read the war board, use the mailbox, clear the threat at the gate and look at the land next door.</li>
        <li><strong>The Unfinished.</strong> From level 31 the story goes on with Perpetua Thwaite, surveyor of the Accord. Her table stands in every capital and in every city where the envoys keep a hall. Fifteen quests, each after the one before, lead over Varrow Landing, Dustwater and Last Wharf to the Briar King at level 70. The fare for the next ship comes with the pay, and you hand every one of them in wherever you stand.</li>
        <li><strong>The story of your banner.</strong> The steward has eleven more quests, one for almost every second level from 10 to 30: your subclass and your specialization, lands, dungeon guardians and bosses, a different story for each of the seven sides. A quest that leads into another land is handed in from your quest log, wherever you stand. Three of them pay with a <strong>gift of the crown</strong> made for your class: a ring around level 15, a necklace around 21 and an artifact at 30.</li>
        <li><strong>Under Ashcross.</strong> The Free City has no quiet lands of its own, so its story goes down instead: the Toll Cellars (levels 11 to 15), the Glass Gardens (16 to 21) and the Crater Stair (22 to 30), a few minutes from the square and each with a boss of its own. Behind each of them lie a mine, a wood and herbs of the same levels.</li>
        <li><strong>Close to home.</strong> Two hunting places lie behind the gate of every capital: a field for levels 6 to 10, and behind it a harder one. At Aurelis it is the Sunken Baths (levels 11 to 17), at Lirethal the Singing Rows (19 to 29), at Saltgrave the Flooded Warehouses (21 to 32), at Skarnhold the Ice Cellars (22 to 32), at Crownwatch the King's Menagerie (23 to 37), at Ashcross the Paid Graves (29 to 36) and at Emberdeep the Old Flues (32 to 41).</li>
        <li>Every story page you have heard is kept in the <strong>Chronicle</strong> tab of this guide. Heroes from before the kingdoms skipped the isle and went straight to their capital.</li>
        <li><strong>Border writs.</strong> Your own kingdom, the neutral lands of Ashcross and the Thornwild are free to walk. Entering the lands of <strong>another kingdom</strong> needs a border writ: 100 gold per level (at least 600), paid as you set out, good for 24 hours in that kingdom. A route through several kingdoms buys a writ for each, and the map shows the price before you go. A war contract on a front lets you cross into that front's enemy for free. Ashcross heroes pay at every kingdom border.</li>
      </ol>
    </section>

    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>🧝 Races</h2>
      <p class="muted small">Every hero belongs to one of six races, chosen once (new heroes right after naming their hero, older heroes on their first login after the races came in). A race adds a few points and a perk and takes a little back. Racial points are not your own points, so a stat reset never touches them; they show in the "bonus" part of each attribute on the Hero tab.</p>
      <table>
        <tbody>
          {#each races.list as r (r.id)}
            <tr><th>{trData(r.name)}</th><td>{trData(r.blurb)}<br /><span class="good">＋ {trData(r.bonus)}</span><br /><span class="bad">－ {trData(r.drawback)}</span></td></tr>
          {/each}
        </tbody>
      </table>
    </section>

    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>👑 Kingdoms and the Free City</h2>
      <ul>
        <li><strong>Capitals and towns:</strong> every kingdom has a capital and two towns, and Ashcross has two towns of its own. Each is a full city like Hearthmoor: shops, auction house, Junk Dealer, apothecary, Enhancement Center, the workshops and Herb Garden bench, tavern, guild hall, stables, the class trainers and the Profession Masters. Kaldmark: Skarnhold, Rimeholt, Gallowsund. Duskmere: Saltgrave, Wreckhollow, Pale Harbour. Sunreach: Aurelis, Saltreach, Glasswater. Varnholt: Emberdeep, Cinderfall, Grimgate. Sylvarran Covenant: Lirethal, Mossgrave, Fenhollow. Valdremar: Crownwatch, Oathford, Greymantle. Ashcross: Ashcross, Waystone, Lastlight.</li>
        <li><strong>Ports</strong> (v0.36.6): each of the six kingdoms also has a port city on its coast, with the same services as a town, a Merchant Embassy, Home Street, a Shipyard and a Harbour. See <em>The port cities</em> under World &amp; travel.</li>
        <li>Six kingdoms fight over the ruins of the Empire of Vael, and the neutral <strong>Free City of Ashcross</strong> stands between them. Every hero picks a <strong>side</strong> once, at level 6 at the end of the story on Hearthmoor Isle. <strong>Ashcross is very dangerous for new heroes:</strong> beyond the city's own hunting ground every land around it is level 35 to 40, and anyone may attack you outside the walls. Around the capital of a kingdom lie 18 quiet lands of levels 6 to 13. Each side has an advantage and a drawback, listed in the table below.</li>
        <li><strong>Changing sides</strong> costs 500 gold per level, works only in a city, and you must then wait 7 days to change again. Open it from your side's line on the Hero tab. You leave a kingdom guild of another side; a guild leader must hand the guild on or make it independent first.</li>
        <li><strong>Kingdom guilds:</strong> a guild belongs to its founder's side and only takes heroes of that side. Guilds founded by Ashcross heroes are independent from the start. Guilds from before the kingdoms take their leader's side once the leader picks one.</li>
        <li><strong>Independence:</strong> the leader can break away from the kingdom for 5,000 gold (from the treasury first, then their purse). An independent guild takes heroes of every side. After 7 days it may swear to its leader's kingdom again for 5,000 gold, once every member belongs to that kingdom.</li>
      </ul>
      <table>
        <tbody>
          {#each openSides() as x (x.id)}
            <tr><th>{x.crest} {trData(x.name)}</th><td>{trData(x.blurb)} <span class="muted">{trData(x.dir)}. Capital {trData(x.capital)}.</span><br /><span class="good">＋ {trData(x.advantage)}</span><br /><span class="bad">－ {trData(x.drawback)}</span>{#if x.later}<br /><span class="muted">⏳ {trData(x.later)}</span>{/if}</td></tr>
          {/each}
        </tbody>
      </table>
    </section>

    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>🗡 Open-world PvP</h2>
      <ul>
        <li>Tap a hero under <strong>Heroes here</strong> and press <strong>🗡 Attack</strong>: the fight starts at once on the live ring (30 seconds a turn); a defender who does not act fights on instinct. Hunting, gathering and walking heroes can be attacked (their Auto-Battle stops); heroes already in a fight cannot.</li>
        <li><strong>Where:</strong> nobody may fight in cities, towns, guild cities, settlements or on Hearthmoor Isle. In <strong>kingdom lands and the Thornwild</strong> you may attack heroes of other sides, but not your own guild, and not anyone 8 or more levels below you. In the <strong>neutral lands</strong> around Ashcross anyone may attack anyone, guildmates and kingdom-mates included. Heroes who have not chosen a side can only fight in the neutral lands. A coloured line at the top of Heroes here says which rule holds where you stand.</li>
        <li><strong>Stakes:</strong> nobody is hurt for real, but the loser drops 5% of the gold they carry to the winner and is safe from attacks for 10 minutes. You cannot attack the same hero again for 30 minutes, and attacking ends your own protection.</li>
        <li><strong>Ganking:</strong> attacking a hero 10 or more levels below you in the neutral lands wins no gold and puts a bounty of 25 gold a level on your head (💰 beside your name). Whoever beats you in the open world claims it.</li>
        <li><strong>Side perks:</strong> Kaldmark fights with +5% damage and health and its crown pays 10 gold a level for each enemy-kingdom hero beaten; Sunreach's hired armies fight with 5% less health.</li>
      </ul>
    </section>
    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>⚔ The endless wars</h2>
      <ul>
        <li>Seven <strong>fronts</strong> run between neighbouring sides, two of them against the Thornwild. Each front has a <strong>war meter</strong> from one side's win to the other's.</li>
        <li>Every <strong>6 hours</strong> each meter moves: a little by chance, and by what heroes did since the last tick. Monsters slain in a front's lands push it a little, an open-world fight won against the other side pushes it more, and a finished war contract pushes it most. The Briar King pushes on his own.</li>
        <li>When a meter is full, the losing side's front land nearest the line <strong>falls</strong> to the winner, the meter starts again, and world chat hears of it. Cities, towns and guild-held lands never fall this way.</li>
        <li><strong>⚔ War board:</strong> open it from your side's line on the Hero tab (Stats). It shows every front, its meter, recent falls and the time of the next tick.</li>
        <li><strong>War contracts:</strong> at the war board in your own capital you can take one contract at a time: slay 25 monsters in a front's lands within 24 hours for 20 gold a level.</li>
        <li><strong>Ashcross sellswords:</strong> Ashcross fights in no war, but its war board pays neutral heroes for contracts on <em>any</em> front. Their kills never move a meter; the contract pays gold only.</li>
      </ul>
    </section>
    <section data-tab="kingdoms" class:off={tab !== 'kingdoms'}>
      <h2>👑 The Royal Court</h2>
      <ul>
        <li>Every capital has a <strong>Royal Court</strong> beside the Steward's hall (in Ashcross the <strong>Free Council</strong>). Its Herald gives tasks only to heroes of that side.</li>
        <li><strong>Envoys' halls.</strong> Far from home the crowns share one roof: the six port cities, Varrow Landing, Dustwater and Last Wharf each have a hall where the envoy of your own side gives out the same tasks and settles them. Only the charters stay at the court in your capital.</li>
        <li>Each day you are offered <strong>3 daily tasks</strong> and <strong>1 hard task</strong>, and each week <strong>2 weekly tasks</strong>, picked for your level. Days turn at midnight Kyiv time, weeks on Monday. Tasks you took and did not finish run out with their day or week.</li>
        <li>Take a task at the Court, do it anywhere, and hand it in at the Court or in any envoys' hall. Kill tasks count monsters in your own kingdom's lands no more than 5 levels below you, and from level {COURT_FREE_FROM} on also those in lands without a crown. Auto-Battle and the fast-forward for time away count too. Dungeon tasks wait until you reach the level of your side's first dungeon. Other tasks count dungeon guardians, land rulers, gathering, crafting jobs, cooking, dismantling or bounties.</li>
        <li><strong>Rewards</strong> grow with your level: gold, XP, <strong>Royal Reputation</strong> (10 for a daily task, 25 for the hard one, 100 for a weekly one) and sometimes an item for your level (always for weekly tasks).</li>
        <li>The hard task pays a <strong>Guild Cipher</strong>. A weekly task pays a <strong>Master's Seal</strong> (two Guild Ciphers below level 25), and from level 40 has a 25% chance of a <strong>Founders' Codex</strong>.</li>
        <li><strong>Royal Reputation</strong> is the game's second currency, after gold. It is kept per side: you earn it with the side you serve. Your own kingdom's Royal Reputation shows next to your gold at the top of the screen (👑); hover or tap it to see what you hold with other kingdoms. It opens the profession <strong>Specialist Charters</strong>, together with gold.</li>
        <li><strong>Charter relics</strong> (Guild Cipher, Master's Seal, Founders' Codex) also come from dungeons: a floor guardian of a dungeon of level 10 and up leaves a Guild Cipher 30% of the time, a guardian on floor 4 or deeper of level 25 and up a Master's Seal 15% of the time, and the last guardian of a dungeon of level 40 and up a Founders' Codex 20% of the time. They go in your Resource Bag and can be sold on the auction's Materials side.</li>
      </ul>
    </section>


    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>💪 Attributes</h2>
      <p class="muted small">You gain 5 points a level and spend them on the Hero tab's Stats view with the + buttons. While points wait, a green number sits on the Stats tab. The Skills tab's tree shows its own points the same way. Each attribute is shown as your own points plus what your gear adds, for example "Strength 20 (+5 from equipment) = 25". The ⚔ mark shows which attribute your weapon in hand strikes with.</p>
      <table>
        <tbody>
          <tr><th>Strength</th><td><strong>Attack with swords, axes, maces, hammers and polearms</strong> (+1.5 per point). Armor penetration (0.1% per point, up to 30%), +1 armor for every 4 points, and 0.1% block per point with a shield in hand.</td></tr>
          <tr><th>Dexterity</th><td><strong>Attack with bows, daggers, fists, knuckles and quarterstaves</strong> (+1.5 per point). +0.25% critical hit chance per point (up to 50% in all) and +0.1% accuracy per point, which takes from the chance that an evasive monster slips your hit.</td></tr>
          <tr><th>Agility</th><td>No damage of its own. +0.3% dodge per point (up to 35%), +0.006 attack speed per point (up to 2.5 attacks a turn) and +0.25% double strike per point (up to 35%). Monks also get +1 armor for every 4 points.</td></tr>
          <tr><th>Intellect</th><td><strong>Spell attack</strong> (+1.5 per point): what magic skills strike with, and the attack of staves, wands and grimoires. Nothing else: it no longer gives mana, magic resistance or a second damage multiplier.</td></tr>
          <tr><th>Spirit</th><td>+4 max mana per point, faster mana recovery in a fight (4% a turn plus 0.02% per point, bending past 12%) and healing power: your own healing and shield skills are 0.4% stronger per point (up to double).</td></tr>
          <tr><th>Vitality</th><td>+10 max HP per point, +1 armor for every 2 points, health recovery in a fight (0.01% of max HP per point each turn, up to 3%) and poison resistance.</td></tr>
          <tr><th>Resolve</th><td><strong>Magic resistance</strong> (fire, frost, lightning, shadow, arcane: 30 Resolve = 17%, 75 = 33%, 150 = 50%, past 60% it keeps rising more slowly) and <strong>tenacity</strong> (slower past 60%, never 100%): bleeding, burning, poison and roars on you are that much weaker, and it is your chance to shake off a seal or a daze.</td></tr>
        </tbody>
      </table>
      <ul>
        <li><strong>One damage rule for everyone:</strong> attack = weapon + 1.5 × the weapon's attribute + your level. Spell attack = weapon (in full for a staff, wand or grimoire, half otherwise) + 1.5 × Intellect + level. A skill hits for its percentage of the matching attack.</li>
        <li><strong>Your class multiplies it.</strong> Attack and spell attack are then multiplied by your class's own factor, so a point of your main attribute adds more or less than 1.5 damage. The comparison in the Classes chapter shows how much.</li>
        <li><strong>Skill tree bonuses</strong> to skill and spell damage keep adding up; past +100% each extra point counts for less.</li>
        <li><strong>Soft cap:</strong> an attribute above 20 + 4 per level (132 at level 28, gear included) counts at half value past that point. Spreading points pays better than stacking one.</li>
        <li><strong>No hard caps.</strong> No stat stops at a limit. Every stat works exactly as listed up to its <em>knee</em> and keeps growing past it, just more slowly. See <em>Stats past their knee</em> in the Combat tab.</li>
        <li>Max HP is 40 + 8 per level + 10 per Vitality, plus a class bonus (see the comparison in the Classes chapter).</li>
      </ul>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>✨ Skills and skill points</h2>
      <ul>
        <li><strong>Skills</strong> opens the skills you have equipped. A skill uses one attack, most cost <strong>mana</strong>, and then it recovers for a few turns. Learn and equip skills on the Skills tab: class skills, specialist skills, universal skills anyone can learn, and <strong>classless skills</strong> only heroes without a class can use (15 of them, levels 2 to 39; joining a class clears them and refunds their skill points). You have 2 skill slots, plus 1 every 5 levels (up to 10). The top of the Skills tab shows your whole <strong>loadout</strong>: one tile per slot with the skill's icon, mana and cooldown, empty slots you can fill with a tap, and locked slots with the level that opens them. Tap an equipped skill to read it or take it off. Under the loadout, a row of buttons narrows the list by state (Equipped, Learned, Can learn now, Level too low), and two lists beside it by category and type. Your choice is remembered. The strongest skills also need an Ancient Tome, which bosses drop.</li>
        <li><strong>Skill damage</strong> is a share of your attack: a 200% skill hits for twice a normal attack. <strong>Magic</strong> skills use your spell attack (from Intellect) in place of your attack. Skill tree bonuses add at most +100%.</li>
        <li><strong>Skill points:</strong> you get 1 skill point every 2 levels, plus 1 bonus point every 10 levels (24 by level 40, 42 by level 70). Each class learns three more skills at levels 45, 55 and 65. Learning an active skill costs skill points as well as gold: 1 point, or 2 for skills that need an Ancient Tome.</li>
        <li><strong>Skill details</strong>: every skill (Skills tab, the fight's skill list, specialization picker) lists plain facts: damage and its type, whether it stuns and for how many turns, mana cost, cooldown, heals, shields and buffs with their length.</li>
        <li><strong>Party skills</strong> (marked 👥 whole party on the Skills tab) also heal, shield, restore mana or buff every other member of your party who is still fighting, each by their own max HP and mana. Most Lightbringer and Lotus Sage skills work this way. <strong>Buffs</strong> from skills (more attack, crit chance or resistances for a few turns) show under your HP in the fight; a buff of the same kind replaces the old one.</li>
        <li><strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. A blessing that also strikes goes to the ally and hits your target, if your weapon reaches it. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally's card; the strike of a blessing falls on the first foe who stands.</li>
      </ul>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>🌳 The Thornweb (passive tree)</h2>
      <ul>
        <li>Every class shares <strong>one great passive tree, the Thornweb</strong>: more than 4,000 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class's land.</li>
        <li>You get <strong>1 point every level, plus 1 bonus point every 5 levels</strong> (48 by level 40, 84 by level 70). Every node costs 1 point, a pair of gates costs 3. <strong>No node asks for a level.</strong> The stronger a node is, the further out it stands, and every step on the road to it costs a point.</li>
        <li><strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Out past the Grave Legion two small nodes lead to nothing. Somebody must have put them there. Out past the Turning Glass there are wet footprints. And close to the very middle a line has been left out. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).</li>
        <li><strong>Small nodes and named nodes</strong>: path nodes give 4 to 8 points of an attribute, small gems a small bonus, and the named nodes in the middle of the circles a big one. All of them give more the further out they stand. <strong>Diamond Sigil nodes</strong> unlock Sigils for your skills.</li>
        <li><strong>Circles</strong>: own every node around a named node and the circle wakes one more power. The panel shows how many you have and what the full circle gives.</li>
        <li><strong>Gates</strong> stand in four pairs on opposite sides of the tree. Opening a pair costs 3 points and gives you both gates: you can go on growing from the other side. A hero keeps one pair open. To choose another pair, close yours at your trainer.</li>
        <li><strong>Forks</strong> hold two powers and you can own one of them. <strong>Growing nodes</strong> get stronger step by step with what your hero does: blows taken, fights won, fights won at night or with a party, bosses defeated, combos landed. Deeds count from the day the new tree came, also before you learn the node.</li>
        <li><strong>Cursed nodes</strong> give a lot and take something. <strong>Combo and answer nodes</strong> change how combos and answers work.</li>
        <li><strong>At the right moment</strong>: many of the new powers work only when their moment comes, for example at night, by day, while you fight alone, in the first 2 turns, from turn 8 on, or against a foe under 30% health. They add up first and then make your blow stronger once. Past +100% each extra point counts for less. They work in the ring too.</li>
        <li><strong>Keystones</strong> change how you fight at a cost. The first sixteen stand behind the ring, about 16 points from your crest: <em>Iron Oath</em>, <em>Stone Vow</em>, <em>Blight Bloom</em>, <em>Twin Fates</em>, <em>Blood Price</em>, <em>Overpressure</em>, <em>Glass Lantern</em>, <em>Loaded Dice</em>, <em>One Voice</em>, <em>Last Hour</em>, <em>Thousand Cuts</em>, <em>Lost Road</em>, <em>Last Ember</em>, <em>Held Breath</em>, <em>Unbroken</em> and <em>Titan's Grip</em> (two two-handed weapons). Tap one on the tree to read its rule. <em>Crown of Thorns</em> (reflection counted before armor) is in the Warden's Shield Wall.</li>
        <li><strong>The far lands</strong>: behind each class the tree goes on for seven belts, with more circles, forks, cursed and growing nodes. The <strong>great wheels</strong> of eight nodes stand about 30 points away, sixteen more keystones about 47, and the <strong>last sixteen</strong> on the very edge about 50: <em>Empty Armour</em>, <em>Skinwalker</em>, <em>Midsummer</em>, <em>Last Light</em>, <em>Perpetual Dead</em>, <em>Unstable Core</em>, <em>Foretold Fire</em>, <em>Open Heavens</em>, <em>Eternal Vigil</em>, <em>Endless Encore</em>, <em>Thief of Songs</em>, <em>No Man's Land</em>, <em>Sworn Arrow</em>, <em>Iron Silence</em>, <em>Storm of Blows</em> and <em>King of the Hill</em>. A road straight to the edge leaves few points for anything else. The far lands are hidden in fog, which opens where your hero owns a node near it. The land behind your own crest is always in sight.</li>
        <li><strong>Plan a route</strong>: tap any node and the cheapest road from what you own is drawn in green. <strong>Learn the route</strong> spends all its points at once. The panel names the forks and curses on the way.</li>
        <li><strong>Find and filter</strong> searches names and effects, and lights up a tag or a kind of node. The list shows what it found, the nearest first. <strong>Your effects</strong> adds up everything you own; tap an effect to light up its nodes.</li>
        <li><strong>Refunds</strong>: take back a single node at your own class trainer, if nothing you still own would be cut off from your start. It costs 10 gold a level. A full reset is at your trainer too. When the tree changed every hero got <strong>7 days of free resets and refunds</strong> (the date shows on the tree).</li>
      </ul>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>◆ Skill tags, sockets and Sigils</h2>
      <ul>
        <li>Every skill has <strong>tags</strong>, the same as the Thornweb's: its style (Melee, Ranged, Spell, Summon, Song, Party), its damage type and what it does (Life, Recovery, Block, Mana, Crit...). Tree nodes that raise melee, ranged or a damage type make the matching skills stronger; an equipped skill's card shows how much your tree adds.</li>
        <li><strong>Sockets</strong>: every skill has 1 socket from level 10, 2 from level 20, 3 from level 35, 4 from level 50 and 5 from level 65. Tap a skill in your loadout on the Skills tab to fill them. Changes are free whenever you are not fighting.</li>
        <li><strong>Sigils</strong> go into sockets and change how the skill works. You unlock each one by taking its diamond ◆ node on the Thornweb (they sit in the lands between two classes and around the middle). Each fits only some skills, a skill holds a Sigil once, and only one <em>Brand</em> (a Sigil that changes the damage type) per skill.</li>
        <li>The 16 Sigils: <em>Bulwark</em> (also shields you for 8% of max health), <em>Rot</em> (damage skills leave the foe rotting for 3 turns; summons deal poison and are 15% stronger), <em>Hex</em> (weakens the foe 10% for 2 turns, or 2 turns longer), <em>Overcharge</em> (+35% power, +50% mana cost), <em>Chorus</em> (healing, shields and buffs reach your party, buffs last a turn longer), <em>Split</em> (twice the hits at 60% each), <em>Swift</em> (cooldown 1 shorter, 15% less power), <em>Leech</em> (10% of the damage back as health), <em>Echo</em> (one more strike at 40%, cooldown 1 longer), <em>Mending</em> (heals 20% more and shields 5%), and the Brands <em>Stone</em>, <em>Venom</em>, <em>Arcana</em> (physical, poison, arcane), <em>Frost</em> (frost and a chill), <em>Ember</em> (fire and a burn) and <em>Storm</em> (lightning and a stun, cooldown 2 longer).</li>
        <li><strong>8 more Sigils are bound from two runes</strong> at the Enhancement Center (Runes tab, see Gathering &amp; crafting). You keep them for good: <em>Breaker</em> (a combo with the skill takes 2 more Poise), <em>Patience</em> (5% stronger for every turn since you last used it, up to 40%), <em>Kindler</em> (opens the state of its damage type instead of cashing one in, 10% weaker), <em>Closing</em> (opens nothing any more and cashes in instead), <em>Reaper</em> (50% harder on foes under 30% health, 10% weaker before that), <em>Blood</em> (no mana, but 4% of your max health), <em>Moon</em> (20% stronger at night, 5% weaker by day) and <em>Bell</em> (your answer is ready again a turn sooner).</li>
        <li>Give back a Sigil's node and the Sigil stops working until you take the node again. Numbers are first guesses.</li>
      </ul>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>🌿 Your subclass branch</h2>
      <ul>
        <li>At level 10, when you take your subclass, a tree of its own opens: the <strong>branch</strong> tab beside the Thornweb. Every subclass has a different one, with 142 nodes. It has its <strong>own points</strong>: 1 at level 10 and 2 more every 5 levels (13 by level 40, 25 by level 70). They are not enough for everything, so choose. No node here asks for a level either.</li>
        <li><strong>The trunk</strong> is for everyone of your subclass. It holds the core bonuses and the general masteries, and a <strong>fork that changes your signature mechanic</strong>: hold more of it, or get more out of it. You can own one side.</li>
        <li><strong>Five crowns</strong> grow from the trunk, one for each specialization. You can grow the crown of the one you chose at level 20. On the bough stands a fork. Then comes a <strong>circle of eight nodes</strong> with two masteries, the first named node and a <strong>node that grows</strong> with what you do. In its middle waits the <strong>keystone</strong> of the specialization (at least 10 points). Own all eight nodes around it and the circle wakes one more power. From the circle a long shoot leads up to the small crown, with a named node (14 points) and a last keystone (17 points).</li>
        <li><strong>The roots and side boughs</strong> hold more of your core bonuses, a node for combos or answers, a cursed node that gives a lot and takes something (8 points) and the last named nodes of the trunk.</li>
        <li><strong>The Graft</strong> (8 points) lets you take <strong>one named node from the circle of another crown</strong>. Learn the Graft, then tap the node you want: a green light joins the two. To choose another one, give the first back at your trainer.</li>
        <li><strong>Powers that change your skills.</strong> Many nodes rewrite the skills themselves: bleeding and poison that last longer or land at once, creatures that stay longer, healing that leaves a shield, executions that work earlier, skills that sometimes cost nothing or are ready again at once. Your skill cards show the numbers with everything counted in.</li>
        <li><strong>Growing nodes on the crowns</strong> count deeds of their own: critical hits, fights won in close combat, fights won without falling under half health, long fights won, foes whose Poise you broke. Deeds count for every hero, also before you learn the node.</li>
        <li><strong>Masteries</strong> are nodes on your branch, each at half its old strength, and they stay yours as long as you keep the subclass and the specialization. Change the specialization and the nodes of the old crown are given back.</li>
      </ul>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>🎓 Masters and training</h2>
      <p>The <strong>Hall of Masters</strong> in every city sells lasting training. It has two wings, each a district of its own on the city map: <strong>Class Masters</strong> and <strong>Profession Masters</strong>. Walk to a Master, pick a lesson and pay: every lesson has ranks, each rank costs gold (the price grows 1.8 times per rank) and needs a level.</p>
      <ul>
        <li><strong>Class Masters</strong> (your class trainer). <em>Class drills</em>, 5 ranks each: Mastery Focus (all your mastery bonuses +4% a rank; drawbacks do not grow), Signature Drills (spell damage for Arcanists and Priests, skill damage for the others, +2%), Practised Forms (magic or skill cooldowns −2%), Battle Tempo (all cooldowns −1%, from level 20), Killing Edge (critical damage +4%), Hard Lessons (health +1%), Field Routine (Auto-Battle speed +1%). <em>Subclass</em>: one lesson for each subclass, open only to it (for example Guardian armor +2%, Elementalist spell damage +3%, Stalker skill cooldowns −3%). <em>Mastery studies</em>: three ranks for each of your class's four general masteries (now nodes on your subclass branch), +10% to that mastery's bonuses a rank.</li>
        <li>Class lessons need hero levels (the first rank from level 5 to 20, each further rank 4 to 6 levels later). They work only while you are of that class and subclass; switch away and they sleep until you return.</li>
        <li><strong>Profession Masters</strong>, one for each gathering and crafting profession. Gathering: <em>Swift Hands</em> (attempts 4% faster a rank), <em>Rich Finds</em> (3% a rank for one more unit; for Skinning, +3% hide chance), <em>Keen Study</em> (+5% profession XP). Crafting: <em>Steady Hands</em> (failure chance cut by 8% a rank), <em>Masterwork</em> (+2% exceptional chance), <em>Thrift</em> (3% a rank to keep the materials), <em>Quick Work</em> (6% faster), <em>Keen Study</em>, and for the six crafts that make gear <em>Fine Finish</em> (+6% item quality bonus a rank, see Gathering and crafting, Item quality). Ranks need the profession's own level (the first at 1 to 10, then every 8 to 10 levels).</li>
        <li>What you hold is shown at each Master and on <strong>Hero, Stats</strong>.</li>
      </ul>
      <h3>The Stats panel</h3>
      <ul>
        <li><strong>Stats</strong> view: the sheet also shows <em>Crit damage</em> (×2.00 before bonuses), <em>Spell damage</em> and <em>Skill damage</em> (added to magic abilities and to physical skills), <em>Magic</em>, <em>Skill</em> and <em>Global cooldowns</em>, and <em>Auto-Battle speed</em> (at most 40%).</li>
        <li><strong>Cooldown reduction</strong>: global plus the kind's own; past 50% it grows more slowly and never reaches 100%. A cooldown never drops below 1 turn; a part of a turn is rolled each time, so a 4-turn skill at −10% comes back in 3 turns 4 times out of 10. Support skills use the better of your magic and skill reductions. Cooldown reduction does not apply in the PvP ring yet.</li>
        <li><strong>Professions</strong> view: <em>Auto-Gathering efficiency</em> (units an hour for mining, woodcutting and herbalism at the best tier your skill opens, with time per attempt, find chance, haul and XP, and where the speed comes from), your Resource Bag, hide chance, every crafting level and the Master perks you hold.</li>
      </ul>
      <p class="small muted">Every number here is a first guess and may be tuned.</p>
    </section>

    <section data-tab="hero" class:off={tab !== 'hero'}>
      <h2>📈 Proficiencies</h2>
      <ul>
        <li>Passive skills from 0 to 100 that grow with use (Hero tab; the full list is under Tables &amp; numbers). <strong>Weapons</strong> (blades, blunt, polearms, bows, quarterstaves, magic staves, wands, grimoires, scythes, totems, lutes and unarmed) grow when you win holding them; <strong>armor</strong> (robes, light, medium, heavy) when you win wearing it; <strong>gathering</strong> (mining, woodcutting, herbalism, skinning) when you gather or skin; <strong>crafting</strong> (smithing, woodworking, leatherworking, tailoring, alchemy, gemcutting) at the Workshop. Stronger monsters and higher tiers teach more.</li>
        <li>They are <strong>requirements</strong>: weapons, armor and tools of the Iron tier need 5, Silver 10, then 10 more for each tier up to 50 for Thornheart, 5 more for each up to 80 for Heartstone, and then 84, 88, 90, 95 and 100 for the last five. Workshop patterns need the same (materials a bit less). Accessories, shields and ammunition need none. Gear you wore when this came in set your starting proficiency.</li>
        <li>Gathering proficiency adds 0.4% to the chance of every try and 2% gathering speed per level, and 25 levels above a tier's need adds one more to each haul (see Gathering &amp; crafting, Gathering). Skinning makes beasts leave hides more often (+0.3% per level); Tailoring, Mining and Herbalism do the same for rags, ore and herbs from monsters.</li>
        <li>Tap any proficiency on the Hero tab to see what its level gives you <strong>now</strong>, what the next level adds, and the milestones ahead (new tiers, extra hauls, enchant lines and so on). Weapon and armor proficiencies also add a <strong>combat bonus</strong>: every weapon proficiency level gives +0.5% attack with that weapon (wands, staves and grimoires: +0.5% spell damage too; two weapons use the average), and every armor proficiency level gives +0.4% armor on the pieces of that kind (shields count as heavy). <strong>Unarmed</strong> covers fighting with bare fists, brass knuckles and spiked gauntlets.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>⚔ Fighting</h2>
      <ul>
        <li>On your turn you get <strong>attacks</strong> from your <strong>attack speed</strong>. Speed 1.0 means one attack a turn; 1.5 means an extra attack every other turn. Agility (+0.006 per point), some gear and "attack speed" perks raise it; past 2.5 it keeps rising more slowly.</li>
        <li><strong>Attack</strong> uses one attack. When you run out, the monster strikes.</li>
        <li><strong>Double strike:</strong> each Attack has a chance to hit twice. 2% plus 0.25% per Agility plus gear bonuses; past 35% each point counts half, and past 100% the rest is a chance of a <strong>triple strike</strong> (and more).</li>
        <li><strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus (see the comparison in the Classes chapter). Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.</li>
        <li><strong>Defend</strong> ends your turn and halves the next hit. <strong>Items</strong> (key I) opens your consumables, grouped as Medical supplies, Healing potions, Mana and Other. Using one ends your turn. Your belt decides how many you may use per fight, from each of three pools: healing (medical and potions), mana, and other (3 each with the starting belt). Keys B and M use the medicine and mana potion in your belt's quick slots, and auto-combat uses those too. <strong>Skip turn</strong> ends your turn without acting. <strong>Flee</strong> ends the fight with no reward and no penalty, about half the time.</li>
        <li>Your skills stand as one row of pictures above Attack: tap one to use it (keys 1 to 0). The small number is its mana, a big one the turns until it is ready, and a glow with 🔗 or 💥 means it would close a combo or meet the monster's move now. On a phone the row slides sideways.</li>
        <li>Buttons with a dashed outline and a <strong>▾</strong> (Skills, Items) only open a list: they never use your turn. <strong>Skills ▾</strong> tells what each of them does. The list <strong>stays open</strong> between turns, and between fights, until you close it (key S).</li>
        <li><strong>Reflected damage</strong> (thorns perks) normally counts only the damage that got through to you. The <strong>Crown of Thorns</strong> perk makes it count the full blow, before your armor and Physical Resistance soften it.</li>
        <li>On a keyboard: A attack, R fall back, S skills (then 1-9, 0), I items, D defend, B bandage, M mana potion, W skip. Outside fights, P opens your consumables pouch.</li>
        <li><strong>The turn clock.</strong> Every turn lasts at least <strong>2 seconds</strong> and at most <strong>30 seconds</strong>, in every kind of fight: solo, party, the ring and the battle for a land. The bar above the buttons empties as the turn runs; for the first moments of a turn it says <em>Get ready</em> and the buttons wait. When the 30 seconds run out your hero <strong>fights on instinct</strong> with your Auto-Battle settings for that monster, and the next turn begins. A fight you leave open goes on the same way while you are away, one instinct turn every 30 seconds. In a party the others wait for you only twice: after two missed turns you are marked 💤, and your hero acts on instinct as soon as the others are done, until you press a button again.</li>
        <li><strong>No knockout before you can act.</strong> An ambusher's first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and others fight on, <strong>nothing they do knocks you out until that turn is over</strong>.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🦴 Giants</h2>
      <ul>
        <li><strong>What a giant is.</strong> The monsters of the far lands, with 🦴 beside their name. A giant's health and its two strikes a turn are made for three heroes. If fewer of you come, it does not get any smaller; a fourth hero makes it stronger by the usual 75%, and every hero past the fourth by 150% (see Party &amp; PvP, Parties). A single hero may try, but will hardly ever win.</li>
        <li><strong>The grip.</strong> It takes one hero in its hand for two turns. The held hero can only Defend and use the belt, and loses 12% of their health each turn. The others tear them loose by taking 3% of the giant's health in one turn. The bar in the fight window shows how much is still missing. Whoever is set free can act in the same turn.</li>
        <li><strong>The great blow.</strong> It is announced one turn before it falls: the giant raises itself over one hero. The blow is worth more than two heroes' health. Every hero past the fourth makes it a quarter heavier. But everybody who <strong>Defends</strong> in the turn it falls stands under it too, and it is shared among all of them. Defending also halves your own share. So keep Defend for that turn, and heal in the turn before.</li>
        <li><strong>The sweep.</strong> It strikes the whole party at once for half of everybody's health. This too is halved for whoever Defends.</li>
        <li><strong>What softens them.</strong> A giant that is stunned, weakened or whose Poise is broken still does all of this, but with less behind it. Half of your armor counts against its tricks; dodging does not help.</li>
        <li><strong>Two must finish it.</strong> If only one hero strikes it in the turn it falls, it gets up once more with 15% of its health. Strike it together at the end.</li>
        <li><strong>The long breath</strong> (Sunless Coast). The giant draws every flame towards itself. One hero of every five has to <strong>Defend</strong> in that turn to shelter the light, so one is enough for a party of up to five. If nobody does, all of you strike at shadows for two turns and do 35% less damage. A hero in its grip can do this too: they have nothing better to do.</li>
        <li><strong>The hungry eye</strong> (Sunless Coast). At the end of the turn it strikes whoever has hurt it the most in that turn. The bigger that hero's share of the damage, the harder it strikes: all of it costs more than a whole life, a third of it a little under half of one. So strike it evenly, or let the strongest of you Defend. If nobody hurts it, it finds nobody.</li>
        <li><strong>The chain</strong> (Worldsend). The giant chains two heroes together and pulls. In that turn exactly one of the two has to <strong>Defend</strong>: one holds, the other strikes. If both Defend or neither does, the chain drags them both and takes 45% of their health. In a big party there is one pair for every five heroes. The fight window says who is chained to whom, and who already holds.</li>
        <li><strong>The breaking ground</strong> (Worldsend). The giant stamps, and the ground cracks. At least half of the party has to <strong>Defend</strong> in that turn to hold it together: two of four, two of five, four of eight. If fewer do, everybody on their feet falls and loses half of their health. So settle beforehand who kneels.</li>
        <li><strong>Which trick when.</strong> The grip comes in turns 2 and 3, the great blow is announced in turn 4 and falls in turn 5, the sweep comes in turn 7, and then it starts again. On the Sunless Coast the long breath comes in turn 3 and the hungry eye in turn 6; in Worldsend the chain comes in turn 3 and the ground breaks in turn 6. Not every giant knows all of them: its card says which ones. The lords of the lands know more than their beasts and have two health bars.</li>
        <li><strong>Auto-Battle.</strong> Alone there is none against giants. Group Auto-Battle works: your heroes Defend together under the great blow, they agree on who holds the chain and who kneels on the breaking ground, and whoever heals does that first.</li>
        <li><strong>What it pays.</strong> Two and a half times the XP and gold of a usual monster of its level, to each of you, and everyone searches it for materials three times.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🔗 Skill combos</h2>
      <p>Many skills leave something behind on a foe. That <strong>opens</strong> a state on it for <strong>3 turns</strong>. The next skill that only hits <strong>cashes the state in</strong> and wins something extra. Every skill says which of the two it does, on the Skills page and in the fight.</p>
      <h3>The seven states</h3>
      <table class="small"><tbody>
        <tr><th>State</th><th>What opens it</th><th>What you win</th></tr>
        {#each STATES as s (s.id)}<tr><th style="color:{s.color}">{s.icon} {STATE_TEXT[s.id].name}</th><td>{STATE_TEXT[s.id].blurb}</td><td>{STATE_TEXT[s.id].text}</td></tr>{/each}
      </tbody></table>
      <h3>The twist of the second skill</h3>
      <table class="small"><tbody>
        {#each TYPES as t (t)}<tr><th style="color:{DMG_INFO[t].color}">{DMG_INFO[t].icon} {DMG_INFO[t].name}</th><td>{TWIST_TEXT[t].text}</td></tr>{/each}
      </tbody></table>
      <ul>
        <li><strong>Which state goes first?</strong> The one that runs out first. A skill that opens a state and also hits cashes in only its own state, when that one is already open. A plain Attack never uses a state up.</li>
        <li><strong>Chains.</strong> Combos within 4 turns of each other make a chain: each link adds 10% to what a combo wins, a little less after the third.</li>
        <li><strong>Duets.</strong> In a party or a battle for a land, cash in what another hero opened: the combo wins 30% more, cracks one more point of Poise, and both of you recover 5% of your mana.</li>
        <li><strong>Poise.</strong> The small diamonds under a foe's health bar. Every combo cracks one, physical ones two. Ordinary monsters have 3, guards 4 and bosses 5, plus one for each extra hero in a party. At zero the foe is <strong>Broken</strong>: it drops the move it was about to make, does not strike that turn and takes <strong>30% more damage</strong> until the end of your next turn. After that its Poise is back, one point higher. Save a combo for a wound-up blow.</li>
        <li><strong>Grand combos.</strong> Twelve secret orders of three to five states. Each step must follow within 4 turns of the last. The Combo book holds a riddle for each one; the first hero of Thornvale to land one is announced to everybody and named in every book.</li>
        <li><strong>The Combo book</strong> (Skills, Combo book) keeps every combo you have landed. A page makes all your combos 0.5% stronger, a grand combo 2%.</li>
        <li><strong>Packs.</strong> States belong to the foe they were opened on. Turn to another one and they stay with the first, ticking down.</li>
        <li><strong>The ring.</strong> Heroes can be Burning or Off balance too. There a combo wins 60% of the usual bonus, everyone has 4 points of Poise, and a Broken hero loses their guard and takes 20% more damage, but never loses a turn.</li>
        <li><strong>Auto-Battle</strong> uses combos on its own: it opens a state with a skill that hits and cashes it in with the next one. It does not go looking for grand combos.</li>
      </ul>
    </section>

    {#if game.answers.length}
    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🛡 Answers</h2>
      <p>An answer is a skill for the <strong>enemy's turn</strong>. You ready one on the Skills page, and it fires by itself when its moment comes. It costs no mana and none of your turns, then it rests. Every class has three: at levels 12, 18 and 24.</p>
      <ul>
        <li><strong>An announced blow.</strong> A crushing, piercing or unleashed blow, a daze, a seal or a mana burn. The answer halves it and shakes off what it would leave behind. If you press <strong>Defend</strong> yourself, the answer is saved for later.</li>
        <li><strong>Answers and combos.</strong> Many answers leave a state on the foe. It stays open for your own next turns, so your next skill can cash it in.</li>
        <li><strong>For others.</strong> Answers marked 👥 also fire for a member of your party who runs low or is about to fall.</li>
        <li><strong>The ring.</strong> Answers work there and in the battle for a land. Their blows hit half as hard and their heals and shields follow the ring's healing. A blow of 180% or more counts as an announced one. Nobody sees which answer you have ready, and an answer never calls another answer.</li>
        <li><strong>Auto-Battle</strong> uses your answer too.</li>
      </ul>
      {#each [...new Set(game.answers.map((a) => a.class))] as cl (cl)}
        <h3>{className(cl)}</h3>
        <table class="small"><tbody>
          {#each game.answers.filter((a) => a.class === cl) as a (a.id)}<tr><th>{a.name}<br /><span class="muted">level {a.min_level}</span></th><td>{answerWhen(a)}: {a.what} <span class="muted">{answerRest(a)}{a.ally ? ' · 👥' : ''}</span></td></tr>{/each}
        </tbody></table>
      {/each}
    </section>
    {/if}

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>📈 Stats past their knee</h2>
      <p>No stat has a hard cap. Each one works exactly as listed up to its <strong>knee</strong>. Past the knee it keeps growing, just more slowly, so stacking one stat always pays a little more but never breaks the game.</p>
      <ul>
        <li><strong>Chances that never reach 100%</strong> (dodge from 35%, block from 40%, tenacity from 60%, resistances from 75%, cooldown cut from 50%, Auto-Battle and walking speed from 40%, weaken from 50%): past the knee they creep toward 100% but never get there. Dodge 60% before the curve shows as 53%, 100% as 68%, 200% as 82%.</li>
        <li><strong>Amounts with no ceiling</strong> (lifesteal from 15%, thorns from 30%, boss damage from +60%, tree skill and spell bonus from +100%, attack speed from 2.5, accuracy and penetration from 30%, HP regeneration from 3% a turn): they keep growing forever, slower and slower. Lifesteal 50% before the curve gives 33%, 100% gives 43%, 200% gives 54%.</li>
        <li><strong>Critical hits</strong>: past 50% each point counts half. Past 100% every crit lands, and the rest is a chance of a <strong>Devastating crit</strong>: the crit applies again at half strength (×1.5 plus half your crit damage). At 250% you always get one and have a half chance of a second.</li>
        <li><strong>Double strike</strong>: past 35% each point counts half. Past 100% the rest is a chance of a <strong>triple strike</strong>, then a fourth, and so on.</li>
        <li>The same curves work in the PvP ring, where dodge (after the attacker's accuracy) slows past 50%.</li>
        <li><strong>Monsters still push back</strong>: <em>Unbreakable</em> bosses blunt huge hits, <em>Devour</em> heals them from your damage, <em>Evasive</em> monsters slip blows, and <em>Retribution</em> throws back a share of big hits.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>↔ Distance and reach</h2>
      <ul>
        <li><strong>Distance</strong>: solo fights start <strong>4 steps apart</strong> (bosses 5, ambushes face to face). A bow opens the fight 2 steps further away, a wand or staff 1. You can only hit within your weapon's <strong>reach</strong>:
          <table><tbody>
            <tr><th>Reach 1</th><td>Fists, knuckles, daggers, one-handed swords, axes and maces</td></tr>
            <tr><th>Reach 2</th><td>Two-handed swords, vowblades, twinblades, banner spears, clock hands, grave spades, mauls and warpicks; short spears and quarterstaves; scythes and totems</td></tr>
            <tr><th>Reach 3</th><td>Halberds, glaives, chain blades and tridents</td></tr>
            <tr><th>Reach 4</th><td>Lutes, crossbows, quills and decks of cards</td></tr>
            <tr><th>Reach 5</th><td>Wands and magic staves (spells themselves reach 6)</td></tr>
            <tr><th>Reach 7</th><td>Bows</td></tr>
          </tbody></table>
        </li>
        <li><strong>Closing in</strong>: out of reach, <strong>Attack becomes Advance</strong>: you close in by 1 step (2 with 40 Agility, 3 with 120; heavy armor on 4 or more pieces costs a step). Your first advance of a fight is a <strong>Charge</strong> that covers one extra step, and you never walk in closer than your own reach. Monsters have a reach too (casters and archers 4, breathing beasts 3) and close in 1 step a turn (quick beasts 2, bosses at least 2), plus one more while they are still far off (more than a move and a step short of reaching you). A monster that has to step in does not strike that turn.</li>
        <li><strong>Bows</strong> decide a fight before it reaches you. <strong>Long shot</strong>: +15% damage from 4 steps or more. <strong>Point blank</strong>: 10% less damage with the monster 1 step away or closer. Against a slow monster that is three free volleys; against a quick one, fall back to open the distance again.</li>
        <li><strong>Fall back</strong> steps back by your whole move and ends your turn. You can do it <strong>once every 4 turns</strong>. With a bow, wand or staff you loose a <strong>parting shot</strong> at 50% as you go. Because the monster must step in again instead of striking, a well-timed step back also takes you out from under a ⚠ announced blow.</li>
        <li><strong>Brace</strong> (polearms and quarterstaves): a monster that steps closer while it is already inside your reach walks onto your point and takes a free strike, 40% of a blow (halberds and glaives 60%).</li>
        <li><strong>Out of its reach</strong>: Thorned hide and Counter stance only answer blows landed from inside the monster's reach, so a longer weapon is safe from both. A <strong>shield</strong> blocks 10% more often against blows from 2 steps or more.</li>
        <li>Physical skills need your weapon's reach, magic skills reach 6, support skills work at any range.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🔢 How a turn is worked out, step by step</h2>
      <p>This is the exact order the game follows. Every fight, by hand, on Auto-Battle or offline, uses the same rules.</p>
      <h3>The order of one turn</h3>
      <ol>
        <li><strong>Your turn begins.</strong> Skill cooldowns tick down, buffs lose a turn, you recover <strong>5% of your max mana</strong> (plus mana regeneration) and any HP regeneration you have (slower past 5% of max HP a turn). Bleeding, burning and poison on <strong>you</strong> hurt now. Your <strong>attacks for the turn</strong> are counted from your attack speed: the whole part is given at once and the rest is saved up, so speed 1.5 gives 1, 2, 1, 2...</li>
        <li><strong>You act</strong> until your attacks run out, or you take an action that ends the turn (Defend, an item, Fall back, Skip).</li>
        <li><strong>The monster's side.</strong> A monster with Regrowth heals 1% (not while it burns, bleeds or is poisoned). Your damage over time on the monster hurts it. Your companions and summons strike. Then the monster either <strong>steps closer</strong> (if you are out of its reach) or <strong>strikes</strong>. A stunned monster does nothing.</li>
        <li>A new turn begins. A fight lasts at most <strong>80 turns</strong> (120 against a boss with two health bars); after that the monster gets away and nobody wins. The count is at the top of the fight (Turn 7 of 80) and on the monster's card before you start; in the last 10 turns a banner says how many are left, and it turns red for the last 3.</li>
      </ol>
      <h3>Tempo: how a fight builds up</h3>
      <ul>
        <li><strong>Mana.</strong> A fight starts with all the mana you carry.</li>
        <li><strong>Taking a blow</strong> gives you 4% of your mana bar.</li>
        <li><strong>Big skills start cooling.</strong> Damage skills with a cooldown of 6 or more start every fight half cooled down: a cooldown 8 skill is ready on turn 4. Open with smaller skills, buffs and lingering damage, then land the big one.</li>
        <li><strong>Stun fatigue.</strong> A monster that was stunned shrugs off stuns for the next 3 turns (5 with Tenacity). Save your stun for the blow that matters.</li>
      </ul>
      <h3>What happens to one of your hits</h3>
      <ol>
        <li><strong>Does it land?</strong> Only <em>Evasive</em> monsters dodge: 15% of the time, less your accuracy.</li>
        <li><strong>Base damage</strong> is your attack (spell attack for magic), times the skill's share.</li>
        <li><strong>Resistance or weak spot</strong> of the monster for that damage type. Armor piercing, penetration and spell penetration take away from its resistance first. No resistance can take more than 90%. <em>Adaptive hide</em> adds 8% per hit of the same type, up to 40%.</li>
        <li><strong>Distance</strong>: long shot +15%, point blank -25% (bows).</li>
        <li><strong>Luck</strong>: every hit rolls between 85% and 115%.</li>
        <li><strong>Bonuses</strong>: first-strike perks on your opening hit, damage against bosses (slower past +60%), Chilling roar on you (-25%).</li>
        <li><strong>Critical hit</strong>: double damage, plus your critical damage bonus.</li>
        <li><strong>Limits on the monster's side</strong>: <em>Unbreakable</em> blunts a hit past 12% of its bar: only a quarter of the rest gets through; a <em>Barrier</em> soaks damage before health does.</li>
        <li><strong>After the hit</strong>: lifesteal heals you (a share of the damage, slower past 15%), <em>Retribution</em> throws back 15% of a hit above a tenth of its bar, <em>Thorned hide</em> returns 8% of a physical hit from inside its reach, and <em>Counter stance</em> answers at 150% of its attack.</li>
      </ol>
      <h3>What happens to one of the monster's blows</h3>
      <ol>
        <li><strong>Strength</strong>: its attack, times its Enrage bonus, times 0.75 if you weakened it, times the special attack's share (Crushing blow x2, Flurry three hits at 50%, Venom 70%, Sealing shriek 60%, Mana burn 80%, Stunning blow 120%).</li>
        <li><strong>Who it goes for</strong>: about 30% of ordinary blows go to a companion, if one stands. With summons out, about a third of blows go to a summon (more with several summons, a taunting one or while you Defend, at most half; half as often for crushing blows, a bit less for bosses). Special attacks other than Flurry always come at you.</li>
        <li><strong>Dodge</strong>: your dodge chance avoids the blow and everything it carries.</li>
        <li><strong>Resistance</strong>: a physical blow is cut by your Physical Resistance (Sunder on you takes 30% of it away). An elemental blow is cut by the matching resistance, then loses a flat quarter of your armor.</li>
        <li><strong>Block</strong> (shields): your block chance (slower past 60%, never 100%), 10% higher against blows from 2 steps or more, halves a physical blow.</li>
        <li><strong>Defend</strong> halves it again. <strong>Shields from skills</strong> soak what is left before your HP does.</li>
        <li><strong>After the blow</strong>: your thorns return a share of the damage (slower past 30%), and <em>Devour</em> heals the monster for 40% of what got through.</li>
      </ol>
      <h3>Afflictions</h3>
      <table><tbody>
        <tr><th>Bleeding</th><td>25% of the monster's attack at the start of each of your turns, 3 turns</td></tr>
        <tr><th>Burning</th><td>30% of its attack, 3 turns</td></tr>
        <tr><th>Poison</th><td>18% of its attack per stack, up to 3 stacks, 4 turns</td></tr>
        <tr><th>Sunder</th><td>30% less Physical Resistance, 3 turns</td></tr>
        <tr><th>Chilling roar</th><td>Your damage is 25% lower (12% if you were defending)</td></tr>
        <tr><th>Stun, seal, mana burn</th><td>Lose your next attack; no skills next turn; lose 20% of your mana. Defend makes them miss or halves them</td></tr>
      </tbody></table>
      <p><strong>Tenacity</strong> (from Resolve and some perks, slower past 60%) gives that chance to shrug off a stun or seal and shortens what does land.</p>
      <h3>How a fight ends</h3>
      <ul>
        <li><strong>Win</strong>: XP = (monster level x 12 + 6) x the monster's own multiplier x your XP bonuses x the level gap rule. Gold = monster level + 1, plus a random 0 to (level + 2), x the monster's own multiplier x your gold bonuses x the level gap rule. Bosses with two bars pay 50% more of both. Then loot is rolled: the place's items and the monster's own piece together, at most one item (see Gear, Where gear drops).</li>
        <li><strong>Level gap</strong>: a monster more than 2 levels below you pays a quarter less XP and gold for each further level (x0.75 a level, so 10 levels below pays 10%), and its gear drops come at the square root of that. A monster above your level gives 8% more per level, up to +40%.</li>
        <li><strong>Defeat</strong>: you lose 10% of the gold you carry and are left at 0 HP until you rest, bandage or drink a potion. You keep your items and XP. In a land under the gloom you are carried to its hearth, which costs nothing more; in a party you lie where you fell until the others are done.</li>
        <li><strong>Flee</strong> works 50% of the time plus your dodge chance (slower past 90%). A failed try costs the turn.</li>
        <li><strong>Wear</strong>: after every fight each piece of gear you wear has a 10% chance to lose 1 durability.</li>
        <li><strong>Ambush</strong> chance (level 3 and up): 4%, raised by how far below the ambusher's level you are and how wounded you are, never above 35%. Its first strike never knocks you out. On Hearthmoor Isle nothing more than one level above you ambushes you.</li>
        <li><strong>Changing gear</strong> is allowed any time except in the middle of a fight, so you can swap weapons while travelling, gathering or between Auto-Battle fights.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🔥 Damage types and resistances</h2>
      <ul>
        <li>Every hit has a type: ⚔ physical, 🔥 fire, ❄ frost, ⚡ lightning, ☣ poison, ☾ shadow or ✦ arcane. Your attacks and weapon skills are physical; spells and poisons carry their element (shown on the Skills tab).</li>
        <li>Each monster deals one type of damage and has its own <strong>resistances</strong> and <strong>weak spots</strong>, listed under its name. Fire creatures fear frost, plants and briars burn, the dead shrug off poison but come apart under arcane light, stone and steel turn blades but conduct lightning, and spirits are hard to hit with steel.</li>
        <li>A weak spot adds the shown share to your damage (weak 30% = +30%); a resistance takes it away. The log marks hits as <em>weak spot!</em> or <em>resisted</em>. Auto-combat and the Skills shortcut take this into account.</li>
        <li><strong>Your resistances</strong> are on the Hero tab. <strong>Physical resistance</strong> comes from your armor (gear armor, Vitality, Strength and armor perks): armor ÷ (armor + 40 + 8 × your level), slower past 60%. Resolve raises fire, frost, lightning, shadow and arcane; Vitality raises poison; some gear may add more. Past 75% each keeps rising slowly but never reaches 100%.</li>
        <li><strong>Physical</strong> blows (and the Briar King's) are reduced by your Physical Resistance. <strong>Elemental</strong> blows are softened by the matching resistance and a quarter of your armor.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>👹 Monster traits and special attacks</h2>
      <p>From level 8 monsters stop trading plain blows. Tap a monster's name on the map, or ⓘ beside its intent in a fight, to read exactly what it does.</p>
      <ul>
        <li><strong>Special attacks</strong> come on a fixed beat (every 4th, 3rd or 2nd turn) and in a fixed order, so you can learn a monster. The dangerous ones are announced with a ⚠ banner as the turn begins, before you act: Crushing blow (double damage), Stunning blow (you lose your next attack), Sealing shriek (no skills next turn), Mana burn (20% of your mana) and Counter stance. <strong>Defend</strong> that turn and the effect is halved or does not land at all.</li>
        <li><strong>Counter stance</strong> is the exception: every blow you land from within its reach that turn is answered at 150%. Defend, skip, use your belt, or strike from out of its reach.</li>
        <li>Other attacks leave something behind: bleeding, burning and poison hurt at the start of your turns (poison stacks to 3), Sunder tears 30% off your physical resistance, Chilling roar cuts your damage by 25%. What ails you is shown under your own bar with the turns left.</li>
        <li>Some monsters heal instead of hitting (Lick wounds, Draining bite) or raise a Barrier that soaks your next hits.</li>
        <li><strong>Traits</strong> are always on. <em>Unbreakable</em>: no single hit takes more than 12% of its bar, so one huge blow no longer ends a boss. <em>Retribution</em>: a hit above 10% of its bar is partly thrown back at you. <em>Adaptive hide</em>: repeating one damage type builds resistance to it, switch types to clear it. <em>Devour</em>: it heals from the damage it deals, so dodging, defending and shields starve it. <em>Regrowth</em>: it heals every turn unless it burns, bleeds or is poisoned. <em>Thorned hide</em>: physical hits within its reach hurt you back. <em>Tenacity</em>: stuns work once every 4 turns. <em>Evasive</em>: 15% of your hits miss. <em>Enrage</em>: late in the fight it hits harder every turn.</li>
        <li><strong>More traits</strong>. <em>Frenzy</em>: up to 50% harder hits as its health runs out. <em>Shell</em>: your first hit each turn does only 40%, so second swings and fast weapons matter. <em>Phasing</em>: every third turn physical blows pass through it (announced as the turn begins); magic still lands. <em>Death burst</em>: it takes 15% of your maximum health with it when it dies, but never your last point. <em>Splitter</em>: it dies into two lesser ones (40% health, 60% strength). <em>Caller</em>: below half health it calls one more monster of the place, once. <em>Coward</em>: below a quarter of its health it may bolt (35% a turn) and you get nothing; a stunned coward cannot run. <em>Hoarder</em>: triple gold, but it is gone after turn 12.</li>
        <li><strong>Hex</strong> (a weaker hit) makes you take 20% more damage for 3 turns. <strong>Snatch</strong> takes gold from your purse unless you Defend; win and it is yours again, lose or let it run and it is gone.</li>
        <li><strong>Intent.</strong> The words above a monster's head say what it will do this turn: <em>Attack</em>, or the name of its special move. Most monsters use a move every 2nd turn.</li>
        <li><strong>The scene.</strong> You and the monster stand as far apart as the steps between you. Golden marks on the ground are within your reach, red ones within its reach. The monsters at your flank stand behind it: tap one to turn on it.</li>
        <li><strong>Piercing blow</strong>: 150% damage that ignores half of your resistance and cannot be blocked. Defend halves it. Every monster with special attacks has it.</li>
        <li><strong>Guard</strong>: it does not attack, and your hits do only 40% this turn. Lingering damage, buffs, heals and shields are worth it; save your big skill.</li>
        <li><strong>Wind-up</strong>: it does not attack this turn, then unleashes a blow for 250% the next. Stun it on that turn and the blow is wasted, or Defend to halve it.</li>
        <li><strong>Rally</strong>: deal 15% of its health that turn and the rally breaks; otherwise it heals 15% of its bar.</li>
        <li>Auto fights and offline fights handle all of this on their own: your hero saves its big skills while a monster guards, stuns or defends against an unleashed blow, saves its guarding skills for the blows it sees coming, defends when dazed and falls back to plain attacks when its skills are sealed.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🎲 Sizes and rarities</h2>
      <p>No two monsters are quite alike. Each ordinary monster and ambusher you meet has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%) than its card says. Some also come in another <strong>size</strong> or of a rarer <strong>kind</strong>, shown as badges beside its name in the fight.</p>
      <ul>
        <li><strong>Size</strong>: Small (less health and damage, a little less reward), Large and Huge (more of all three). About one monster in five is small, one in five large and one in fifteen huge.</li>
        <li><strong>Rarity</strong>: Uncommon, Rare, Epic and Legendary monsters are tougher, hit harder, pay much more XP and gold and drop gear more often. About one in seven is Uncommon, one in twenty Rare, one in eighty Epic and one in five hundred Legendary.</li>
        <li>Size and rarity are rolled apart and multiply: a Huge Rare boar has about two and a half times the health of a plain one and pays almost three times as much.</li>
        <li>Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12, so the first lands stay gentle.</li>
        <li>The exact numbers and chances for a monster are on its card under <strong>No two are alike</strong>.</li>
        <li><strong>Auto-Battle</strong> meets them too, also in the time worked out while you were away. A strong one can beat a hero that only just wins its usual fights, which stops Auto-Battle: keep some margin, or set it to flee at low health.</li>
        <li>Bosses, monsters with two health bars, land and settlement guards and party fights are never rolled, and pack helpers keep their usual numbers.</li>
      </ul>
      <p class="small muted">Every number here is a first guess and may be tuned.</p>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🐺 Monster packs</h2>
      <p>Many monsters do not fight alone. Wolves and jackals, rats and beetles, bandits, the risen dead and flocks of imps or crows belong to a <strong>pack</strong>: attack one and others of its family from the same place may answer. The monster's card gives the odds and the size.</p>
      <ul>
        <li><strong>When</strong>: never below level 4. Most packs answer in 35 to 40% of fights with 1 or 2 helpers (swarms up to 3). A <strong>pack leader</strong> always brings at least two, drawn from whoever lives beside it.</li>
        <li><strong>All at once</strong>: the fight says at once how many there are, and in turn 1 all of them take their places around you. Only those who hear the noise later, or are called, come in the turn the fight screen shows.</li>
        <li><strong>Every monster acts every turn</strong>: the one in front strikes in full or does what it has announced, and each one at your flank strikes at <strong>30%</strong> of its strength (50% while a pack leader stands in front of you). Dodge, Defend, shields and armor all work on these blows. While they are still out of reach of you, they come closer together with the one in front, and what stops that one stops them all.</li>
        <li><strong>One at a time</strong>: your blows go to the monster in front. When it falls the next helper steps up with <strong>60%</strong> of its health; stuns, weakening and damage over time start fresh on it, and it uses its own traits and special attacks.</li>
        <li><strong>Reward</strong>: loot comes from the monster you attacked, and each helper adds 60% of its own XP and gold on top. <strong>Every monster you kill counts on its own</strong>: two beetles killed in one fight count 2 for a beetle quest, a place quest counts every one, and each kind gets the kill on its record and in your tally, even if you lose the fight after. Halves of a monster that splits are pieces of one kill. The turn limit grows by 10 turns per helper.</li>
        <li><strong>Help that comes running</strong>: from the 2nd turn of a fight against an ordinary monster or an ambusher (heroes of level 3 and up), up to the 8th, each turn there is a 12% chance that another monster of the same place hears the noise and comes to help, its packmates first, while the one you fight still stands. The log says so, and it joins at your flank the next turn and strikes from there. Up to two come per fight (the second half as often). Each counts as a pack helper: 60% of its health, it pays 60% of its XP and gold on top, and the fight gets 10 more turns.</li>
        <li><strong>Choose your target</strong>: every enemy at your flank has a card with its health and a <strong>🎯 Target</strong> button. Turning on it is free and does not use your turn: it comes in front of you and strikes in full, and the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★; the fight is won when all of them fall. In a party fight every hero has the button too and picks their own foe: your blows and skills go to the one you picked, whatever the others chose.</li>
        <li><strong>The turn of a kill</strong>: when the one in front falls, the others go on. The one that steps up still strikes as if from the flank that turn, one that bursts out of cover does not strike yet, and nothing knocks you out until the turn is over.</li>
        <li><strong>Tactics</strong>: kill the one in front quickly, above all a leader, or turn on a wounded helper to thin the flank; Defend on the turns the whole pack is on you; splitters and callers add to the queue mid-fight.</li>
        <li><strong>Auto-Battle and party fights</strong> use the same rules. In a party each arrived helper picks one hero a turn, and each hero picks their own target. Auto-Battle fights the pack to the end, so check your flee and heal settings before you leave a hero among wolves. Cowards and hoarders do not run from a party.</li>
      </ul>
      <p class="small muted">Every number here is a first guess and may be tuned.</p>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>☠ Bosses and ambushers</h2>
      <ul>
        <li><strong class="epic">Bosses</strong> (☠) guard some places. They are much tougher, carry several traits and use a special attack every 3rd turn. A win always drops an item from the boss's own loot. After a win the boss returns in 30 minutes. Bosses are fought by hand only.</li>
        <li><strong>Two health bars.</strong> When you empty a boss's first bar it rises again at full health with a larger second bar, harder hits, a special attack every 2nd turn and new traits. Stuns, weakening and damage over time on it are cleared, and it spends that one turn gathering strength, so heal up. Beating both bars pays 50% more XP and gold. These fights can run 60 turns instead of 40.</li>
        <li><strong class="bad">Ambushers</strong> (⚠) are rare monsters you cannot hunt. They find you: when you arrive somewhere, after you win a fight, and between auto fights. They strike first, but that first strike never knocks you out: you always get a turn to fight, heal or flee.</li>
        <li>The weaker you are compared to them, and the more wounded, the more likely they come. Heroes below level 3 are left alone. They give more XP and gold and drop gear more often.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>🐾 Companions and summons</h2>
      <ul>
        <li><strong>Companions</strong> fight beside you in every fight: by hand, on auto-combat, offline and in parties. They appear under your health bar with their own HP bar.</li>
        <li>Every <strong>Ranger</strong> has a 🐺 <strong>Young Wolf</strong> from level 1 (12% of your attack, HP 35% of yours). <strong>Beastmasters</strong> raise a <strong>Grey Wolf</strong> instead (25% of your attack, HP 50% of yours), an <strong>Alpha Wolf</strong> with the Alpha capstone.</li>
        <li><strong>Rootcaller</strong> Arcanists have a 🌿 <strong>Thornling</strong>, a creature of living vines (20% of your attack, HP 45% of yours), an <strong>Elder Thornling</strong> with Heart of the Grove.</li>
        <li><strong>Companion power</strong> (from the skill tree, masteries, a specialization or enchanted jewelry) makes your wolf or Thornling hit harder. With neither, it goes to the hired companion at your side (a Necromancer's stays with the summons). It also adds a fifth of its value to the damage of your summons and machines. It never brings a companion by itself.</li>
        <li>Companions strike after you each turn. About 30% of the monster's ordinary blows go to your companion instead of you (never a crushing blow, so Defend still matters). Its own armor is half of yours.</li>
        <li>A companion that falls sits out the rest of that fight and is back, fully healed, for the next one.</li>
        <li>Beastmaster skills (Maul, Pack Hunt, Alpha's Call) are done by your wolf while it stands.</li>
        <li><strong>Summons</strong> are brought by skills and last a few turns. Wild Growth raises <strong>Thorny Vines</strong> that lash the monster every turn for 4 turns. The dots under them show the turns left.</li>
        <li><strong>Summons have their own HP</strong>, a share of your max HP set by the creature (a Bone Archer about 8%, a Skeleton Warrior about 16%, a Bone Giant or Flesh Golem about 30%), and armor at half of yours. A summon brought to 0 HP is smashed and gone. Crushing blows hit summons twice as hard, Flurry 1.5 times.</li>
        <li><strong>Reach</strong>: each summon has its own reach (Bone Archers 4, wraiths 3, Fly Swarms 2, most others 1, shown as ↔ under it). A summon that cannot reach the monster spends its first turn closing in; once it is at the monster it can <strong>hold it up</strong> (20%, 30% for a taunting summon), so the monster does not step closer that turn.</li>
        <li><strong>Taunt</strong> (🛡 under the summon): big bodies (Risen Corpse, Grave Knights, Abominations, Bone Giants, Flesh Golems, the Colossus) draw blows 2.5 times as often as other summons and make the monster turn on summons more often.</li>
        <li><strong>Necromancers have no starting companion.</strong> Their power is their summons. The Bonelord path gives summons +20% damage (the pet stat), and the Bonelord's <strong>Dread Command</strong> node on the trunk of the branch (level 25) gives summons 20% of your spell damage bonus as extra damage, HP and armor.</li>
        <li><strong>Summon and companion modifiers</strong> (shown with ☠ on items): <em>summon damage</em>, <em>summon HP</em>, <em>summon armor</em>, <em>summon lifesteal</em> (heals you from summon hits, slower past 25%) and <em>summon taunt</em> (more blows go to your summons, slower past +30%) work on summons only; <em>companion damage</em> and <em>companion HP</em> work on every companion and every summon. Scythes carry summon damage and summon HP as their main stat (a little spell power on top). <strong>Bonebound</strong> grimoires carry summon modifiers, <strong>Spiritcaller</strong> totems companion modifiers. They also roll as bonus lines on these weapons, and enchanting can add them to scythes, totems, summoning grimoires and jewellery.</li>
        <li>Summons fight as before in the PvP ring and in party fights.</li>
        <li>In party fights each hero's tile shows their companions, and the log names whose wolf bit.</li>
      </ul>
      <h3>Hired companions (taverns)</h3>
      <ul>
        <li>Anyone can <strong>hire companions</strong> at a 🍺 <strong>tavern</strong>: one stands in the square of every city, and guilds can build their own.</li>
        <li><strong>Recruits</strong>: the tavern shows 4 people looking for work, new every 6 hours (or now, for a little gold). Each has a <strong>class</strong> (any of the 8 hero classes), a trade (fighter, archer, mage, healer who mends you every turn, guardian the monster goes for first) and a rolled <strong>rarity</strong>: Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%. Rarer recruits cost more. Mythical companions only come from Ascension.</li>
        <li><strong>Rarity</strong> sets the highest level a companion can reach (Common 20, Uncommon 30, Rare 40, Epic 50, Legendary 60, Mythical 70), a bonus to its base strength (+8% Uncommon up to +50% Mythical) and how big its tree is. A companion is never higher level than you.</li>
        <li><strong>Companion tree</strong>: every companion has its own tree and its own points, 1 per level after the first (Hero tab › Companions or the tavern › Tree). Branches: the first branch of its class and Guard for everyone; Might from Uncommon; Bond (bonuses for you while it fights beside you) from Rare; the second branch of its class from Epic; Instinct from Legendary; Ascendant for Mythical. Branches get deeper with rarity: notables at the 4th node (Uncommon), companion skills at the 6th (Epic, used on their own every few turns), keystones at the 7th (Legendary). A node opens once the one above it has a rank. Freeing all points costs 10 gold per companion level at a tavern.</li>
        <li><strong>Levels</strong>: a companion that fights beside you gets the XP you get from every won fight (half if it fell), on Auto-Battle and while you are away too. At a tavern you can also <strong>train</strong> it with gold up to your level, never past its rarity's cap.</li>
        <li><strong>Ascension</strong>: a companion at the top level of its rarity ascends one rarity at a tavern for gold and <strong>Oath materials</strong>: Fealty Shard (for Uncommon), Oathstone (Rare), Heartbound Ember (Epic), Kingsworn Seal (Legendary), Thornfather's Tear (Mythical). They drop only in <strong>dungeons</strong>, by the monsters' level (1-14, 15-29, 30-39, 40-54, 55+): every floor guardian leaves 1-2 and often one of the band below; other dungeon monsters now and then. Points spent stay, and the new parts of the tree open.</li>
        <li>A hired companion fights exactly like a wolf: its own HP bar under yours, a strike every turn after you, about 30% of the monster's ordinary blows, and back on its feet for the next fight if it falls. They join manual, auto, offline and party fights, not PvP. Its strength is a share of <strong>your</strong> stats (HP, attack and armor), times its rarity bonus and its tree; each level it is behind you weakens it a little.</li>
        <li>You can keep <strong>3</strong> companions. <strong>1</strong> fights beside you, <strong>2</strong> from level 25. Call one to your side or send one back from anywhere on the Hero tab (Companions), but not mid-fight. They fight alongside your wolf or Thornling, if you have one.</li>
        <li>Hiring costs a base price plus a little per level of yours; training costs per level gained. There is no upkeep. Dismissing is free, but hiring again costs the full price.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>⟳ Auto-Battle</h2>
      <ul>
        <li>Unlocked <strong>per monster</strong>: win {AUTO_COMBAT_KILLS} fights against a monster to unlock it for that monster.</li>
        <li>On <strong>Hearthmoor Isle</strong> it unlocks after only {ISLE_AUTO_KILLS} wins, so new heroes can try it early (not in the Gnawed Deep).</li>
        <li>Each monster has its <strong>own style</strong>: use your skill or not, bandage below X% HP, flee below X% HP, how much HP to rest back to between fights, and whether to keep going after a defeat. Set it with the Auto button next to the monster.</li>
        <li>Auto fights follow the same rules as yours, one fight per search (10 to 28 seconds) plus rest. A fight takes <strong>2 seconds a turn</strong>, about as fast as the quickest hand can play; open the Auto-Battle window to watch it turn by turn.</li>
        <li>It <strong>keeps going when you close the game</strong>, for up to 12 hours. When you come back, the Journal sums up what happened.</li>
        <li><strong>Long absences are worked out, not replayed.</strong> The game remembers your hero's latest real fights against the monster (24 at most). When you come back far behind, it plays a few fights turn by turn and works the rest out in blocks: each missed fight goes like one of the remembered ones, picked at random, and loot, materials, food, essence, quest kills, proficiency, wear and used supplies are rolled with the same chances as in a played fight. A block ends at a level-up, at a defeat, or when bandages, potions or ammunition run low, and real fights take over. New gear, skills, a new style or a level start a fresh memory. The summary says how many fights were worked out.</li>
        <li><strong>Session summary:</strong> from the moment you turn Auto-Battle on until it stops (you stop it, a defeat stops it, or you switch monster) the game keeps a tally: fights won and lost, XP, gold won and lost, every item that dropped (by rarity, and whether auto-dismantle took it apart) and every material and essence that went into your Resource Bag. When the session ends, even while you were away, the summary pops up over the map. Each drop is marked <strong>In your bag</strong> (with what kept it: no rule matched, kept by rarity, better than worn...), <strong>🔨 Dismantled</strong> (with the rule that did it) or <strong>⤓ On the ground</strong> (bag full: it lies where you fought for 30 minutes; a night away leaves at most the last 30 there). Auto-dismantle runs on the server for every Auto-Battle fight, also the ones fought while you were away, and a full bag doesn't stop it. While it runs, the Auto card on the map and the Auto-Battle window (tap the status line) show the totals so far and the latest drops, each marked 🔨 dismantled, ⤓ on the ground or kept, with the last drop's fate spelled out; tap <strong>summary</strong> for the full list.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>👑 The Briar King (world boss)</h2>
      <ul>
        <li>Every player fights the same boss. Open the Boss tab from <strong>level 3</strong>.</li>
        <li>You can strike once every <strong>30 seconds</strong>. A strike deals about 3× your attack. The king hits back, but it never kills you.</li>
        <li><strong>Strike with a skill</strong>: instead of a plain strike you can use any skill you have equipped. It uses the skill's own damage, hits and effects on top of the same 3× base, and costs its mana from your normal pool. Skills with no blow of their own (heals, shields, wards) add their effect to a plain strike. A stun stops the king's answer, Defend-style skills halve it, and a shield soaks it up. Each skill recovers on its own clock: its cooldown × 30 seconds.</li>
        <li>When it falls, everyone who hit it gets XP and gold for their share of the damage. The higher your level, the more a share is worth.</li>
        <li>The top damage dealer always gets a <span class="rare">rare</span> item, and everyone else has a 25% chance of one. From level 10 on it is a piece for your own level.</li>
        <li>It wakes again with health for those who struck it in the last three days: many strong heroes meet a mightier king than a few new ones. When most of them stay away, it weakens day by day.</li>
        <li>The Boss tab shows what your share would pay you if it fell now.</li>
      </ul>
    </section>

    <section data-tab="combat" class:off={tab !== 'combat'}>
      <h2>👑 The King's Night</h2>
      <ul>
        <li>Every <strong>Saturday from 20:00 to 21:00</strong> in Kyiv the Briar King does not stay down: he gets up again a moment after every fall. The Boss tab shows the hour on your own clock, and "Add to calendar" makes a file that reminds you every week.</li>
        <li>You strike him from wherever you are, once every 30 seconds, with or without a skill. <strong>Ten strikes in the hour earn you a chest.</strong></li>
        <li>The chest holds gold worth ten fights at your level, and three fights more for every time he fell that night, forty at most. XP is in it, too. The chance of a rare piece for your level is 20%, and 10% more for every fall. From three falls on there is a Guild Cipher in it.</li>
        <li>He rises with health for the heroes who are striking him, so a handful can fell him as well as a crowd. When nobody fells him for a few minutes, he tires.</li>
        <li>Every fall also pays your share of his wounds, as on any other day. The rare piece that is certain for the hardest hitter goes to each hero only once a night.</li>
        <li>When the hour is over, your chest opens by itself, also when you are not in the game. Your journal says what was in it.</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>👥 Friends and blocking</h2>
      <ul>
        <li>The <strong>Social</strong> tab (Friends half) keeps up to 100 friends. Add a hero by name, or tap them in Heroes here and choose Add friend. They accept or decline; if they had already asked you, you become friends at once.</li>
        <li>Each friend shows level, race, class and guild, whether they are online, where they are and when they were last seen. Tap a friend to invite them to your party, trade (when you stand in the same place) or remove them. A notice tells you when a friend comes online (you can turn it off in Settings).</li>
        <li><strong>Blocking</strong> a hero hides their chat lines from you and stops friend requests, party and guild invites, trades and duel challenges between you, both ways. It also ends a friendship. Unblock them any time on the Social tab.</li>
        <li>Being friends does not change who can fight whom.</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>✉ Mail</h2>
      <ul>
        <li>The <strong>Mail</strong> half of the Social tab. Every city and every guild village or city has a <strong>post</strong>. You send mail from a post; you can read letters anywhere.</li>
        <li>A <strong>letter</strong> costs 5 gold and arrives in about a minute.</li>
        <li>A <strong>parcel</strong> carries up to 6 stacks (each item is one stack, each kind of material is one stack) and any amount of gold. Postage is 10 gold plus 2 per stack. You pick the post where it will wait; it takes 5 to 30 minutes to get there, longer the further it goes. The receiver collects it at that post.</li>
        <li>Worn, locked and rune-holding items can't be sent. You can mail yourself, to move things from one city to another.</li>
        <li>The receiver can send a parcel back for free. A parcel nobody collects for 14 days goes back to the post it came from.</li>
        <li>Up to 30 letters and parcels a day. Blocked heroes can't mail each other.</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>👥 Parties</h2>
      <ul>
        <li>Form a party of up to <strong>20 heroes</strong> in the <strong>Here now</strong> tab of any place: press <strong>Form a party</strong>, type a hero's name and press Invite. Invites last 10 minutes.</li>
        <li>The <strong>leader</strong> presses <strong>Fight together</strong> next to a monster. Everyone in the party who is in the same place, has HP and is free (not travelling or on auto-combat) joins.</li>
        <li>In a party fight every other hero has a tile with their name, HP and mana, red when they are badly hurt, and a sign: ✓ ready, 🛡 defending, 💤 away, ✖ fallen. On a phone a big party shows the five worst off first; <strong>All</strong> opens everybody.</li>
        <li>Each turn every hero acts with their own attacks, skills and belt items. When everyone is done, the monster strikes. Every turn lasts at least 2 and at most 30 seconds, whatever the size of the fight. When the time runs out, anyone who has not acted fights on instinct.</li>
        <li>The monster gets <strong>+75% HP for each extra hero</strong> and strikes <strong>twice a turn</strong> with 3 or more heroes (past four heroes it grows faster, see <em>Big parties</em> below). It goes for Wardens and heroes who Defend more often, so tanks can protect the others.</li>
        <li>On a win every hero still standing gets <strong>full XP</strong>, <strong>75% of the gold</strong> and their own loot roll, as long as there are no more than four of you. Fallen heroes lose gold as usual. Flee leaves the fight; your party fights on.</li>
        <li>Bosses can be challenged together too; each hero's 30-minute boss timer still applies.</li>
        <li>No party? Press 📣 <strong>Call for help</strong> in a fight and your party, your guild, your friends and the heroes in the same area hear it. Whoever stands where you fight can join (see World &amp; travel, The map).</li>
        <li><strong>Parties</strong> fight face to face, in two rows. A weapon with reach 4 or more (bows, wands, staves) puts you in the <strong>back row</strong>. While a front-row hero or any companion stands, the monster picks back-row heroes far less often, their bows count as long shots, and thorns and counters cannot reach them. With nobody in front, a bow fights at point blank.</li>
      </ul>
      <h3>{__t('Big parties')}</h3>
      <p>{__t('With up to four heroes nothing is split: each gets the whole XP. From the fifth hero on there is less for everybody, and the monster gets stronger faster than you do. A big party is for foes that four cannot beat, not for quick gold.')}</p>
      <div class="scroll"><table class="grid">
        <thead><tr><th>{__t('Heroes in the fight')}</th><th class="n">{__t('Share of each')}</th><th class="n">{__t('Gold')}</th><th class="n">{__t('Its health')}</th><th class="n">{__t('Its strikes a turn')}</th><th class="n">{__t('Its blows')}</th></tr></thead>
        <tbody>
          {#each [1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 20] as n (n)}
            <tr><td>{n}</td><td class="n">{Math.round(partyShare(n) * 100)}%</td><td class="n">{n === 1 ? 100 : Math.round(partyShare(n) * 75)}%</td><td class="n">× {partyHp(n)}</td><td class="n">{Math.max(n >= 3 ? 2 : 1, Math.trunc(n / 2))}</td><td class="n">{harderBlows(n) ? `+${harderBlows(n)}%` : '—'}</td></tr>
          {/each}
        </tbody>
      </table></div>
      <ul>
        <li><strong>{__t('What the share counts for.')}</strong> {__t('XP, gold, practice of your skills, materials, runes, food and the chance to find an item: everything is 5% less for each hero past the fourth. Bosses too: in a big party not everybody finds something. Quests and the kill count of each hero stay whole.')}</li>
        <li><strong>{__t('Who counts.')}</strong> {__t('Everybody who took part, also whoever fell or left before the end.')}</li>
        <li><strong>{__t('Its blows get lighter when you fall.')}</strong> {__t('The number of strikes and the weight behind them follow the heroes who still stand, never less than two strikes.')}</li>
        <li><strong>{__t('It stays longer.')}</strong> {__t('A fight of a big party may take more turns: 5 for each hero past the fourth, on top of the usual 80 or 120.')}</li>
        <li><strong>{__t('The fight window')}</strong> {__t('shows the others as small tiles from 7 heroes on, each with a health bar and a mark: ✓ has finished the turn, 🛡 defends, ✖ has fallen. If you have skills that help one hero, tap a tile to pick whom they help.')}</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>⟳ Group Auto-Battle</h2>
      <ul>
        <li>A party can fight on its own. The <strong>leader</strong> presses <strong>👥⟳</strong> next to a regular monster (the leader needs Auto-Battle unlocked for it), picks how long the group rests and whether it keeps going after a defeat, and starts. Every party member who is in the same place, free and has HP joins.</li>
        <li>From then on the group fights that monster again and again by the <strong>party fight rules</strong> above. Nobody needs to press anything, and it <strong>keeps running with everyone offline</strong>.</li>
        <li><strong>When all of you are away</strong>, the server plays one fight of the group now and then and works the others out from the group's latest real fights, as it does for a hero alone (see Auto-Battle). XP, gold, loot, materials, wear and used supplies come out as if every fight were played. As soon as one of you opens the game, every fight is played again. Each summary says how many fights were worked out.</li>
        <li><strong>Bigger groups draw bigger packs.</strong> For every hero past the first, one more monster of the land (of the same pack where it has one) answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group (each hero gets their part of 60% of a kill), so a bigger group fights longer for a little more each. This comes on top of any pack the monster brings anyway. Bosses and two-phase monsters come alone.</li>
        <li>Each hero follows their own <strong>group role</strong>, set under "role and strategy" in the Party panel:
          <ul>
            <li><strong>⚔ Damage</strong>: uses the strongest skill that is ready, as in Auto-Battle.</li>
            <li><strong>✚ Support</strong>: when anyone in the group is under your "heal and shield below" level, casts the strongest party heal that is ready, else its strongest heal for one on whoever is hurt most, then a party shield. Shields the party before a heavy strike, keeps party blessings up, and fights the rest of the time. It needs skills that reach the party (Priest's Mend, for example).</li>
            <li><strong>🛡 Defender</strong>: defends on the monster's heavy strikes and whenever an ally is under your "defend below" level. A defending hero draws the monster's strikes, so the others get room to breathe. It fights the rest of the time.</li>
          </ul>
        </li>
        <li>Every role also has its own <strong>bandage level</strong> and a switch for <strong>mana potions</strong>. Changes count from the next fight. Untick "Join when my party leader starts" if you do not want to be pulled in.</li>
        <li><strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group's <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten, 36% for twenty. Materials are whole up to four heroes and 5% less for each further one. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.</li>
        <li>Between fights the group <strong>rests until everyone</strong> has the HP share the leader chose, then walks at the pace of its slowest member.</li>
        <li>The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. A group of more than six fights on the server's own clock: a fight can come up to a minute after the rest is over, and the time is made up for. Any member can leave on their own; leaving the party leaves the run too.</li>
        <li>While on a run you cannot travel, gather, craft or start another fight. Leave the run first. Ambushers do not join group fights.</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>🤝 Heroes here, trading and challenges</h2>
      <ul>
        <li>The <strong>Heroes here</strong> list (the area panel's <strong>Here now</strong> tab) lists every hero in the same place as you (active in the last 5 minutes, not travelling), with their level, class, guild tag, PvP record and duel rating. Tap a hero for what you can do.</li>
        <li><strong>🤝 Trade</strong>: swap items, materials, dishes, ammunition and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Add materials, dishes and ammunition</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag, the Larder and the ammunition slot, and press <strong>Update goods</strong>. Nobody can be handed more ammunition than they can carry, and it does not change hands while either of you is in a fight. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.</li>
        <li><strong>Invite to party:</strong> the same invite as typing their name in the Party panel. <strong>Invite to guild:</strong> leaders and officers can invite heroes without a guild. The invite comes up on their screen at once, stands on their Guild page for a day, and they can answer it from anywhere.</li>
        <li><strong>Challenge:</strong> fight another hero. Your side is you plus your party members standing here and not busy; theirs is them plus their party members here. So it can be a <strong>duel</strong> (1v1), <strong>party vs one</strong> or <strong>party vs party</strong>. They have 3 minutes to accept or refuse. The challenge pops up at the top of their screen wherever they are in the game. If the two of you are in one party, only you two fight and the others look on.</li>
        <li>You can put up a <strong>stake</strong>: you and the hero who accepts put it up, and the one of you whose side wins takes it all. Party members fight for honour: they pay nothing and win nothing. A draw gives it back.</li>
      </ul>
    </section>

    <section data-tab="party" class:off={tab !== 'party'}>
      <h2>🏟 PvP: the live ring</h2>
      <p>A fight between heroes is played <strong>live</strong>. When a challenge is accepted the <strong>ring</strong> opens for everyone in it, and each hero takes their own turns while the others watch the same log.</p>
      <h3>Turns and the clock</h3>
      <ul>
        <li>Heroes act one at a time, <strong>fastest first</strong> (by attack speed; ties are settled by chance). The order stays the same every round.</li>
        <li>You have <strong>30 seconds</strong> for a turn (and at least 2: your first action waits a moment as the turn begins). The clock at the top counts down; the card of the hero whose turn it is glows. When your turn begins the browser tab is renamed <strong>Your turn!</strong> and a phone buzzes briefly.</li>
        <li>If your time runs out your hero <strong>fights on instinct</strong>: plain attacks, or a step forward when out of reach. <strong>Three missed turns in a row</strong> and you yield the fight. Closing the game does not pause the fight.</li>
        <li>A fight lasts at most <strong>30 rounds</strong> (a battle for the land, 120). After that the side with the larger share of its health left wins; exactly equal is a draw.</li>
        <li>Your class pet, your summons and your <strong>active tavern companions</strong> fight beside you: each strikes with its share of your attack after your turn, and healer companions mend you. They cannot be struck.</li>
        <li><strong>Yield</strong> gives up at once (your side loses if nobody else on it stands).</li>
      </ul>
      <h3>What you can do on your turn</h3>
      <ul>
        <li>The same actions as against monsters: <strong>Attack</strong> (as many as your attack speed gives), <strong>Skills</strong> from your loadout with their real mana costs and cooldowns, <strong>Defend</strong> (halves blows until your next turn), <strong>Items</strong> from your belt, <strong>Wait</strong>.</li>
        <li><strong>Duels have distance</strong>: you start <strong>3 steps apart</strong>. Out of reach, Attack becomes <strong>Advance</strong>; <strong>Fall back</strong> opens the gap (once every 4 turns). Weapon reach, long shot and point blank work as against monsters. Fights with more than two heroes have no distance: everyone can reach everyone.</li>
        <li>With more than one enemy, tap an enemy's card to choose your <strong>target</strong>. Tap a card on your own side to choose whom you <strong>help</strong>: heals, shields, mana and blessings for one go to that ally (to yourself if you pick no one), and party skills reach your whole side. This works the same in the battle for the land.</li>
        <li>On a keyboard: A attack or advance, D defend, 1-9 skills.</li>
      </ul>
      <h3>What is different from fighting monsters</h3>
      <ul>
        <li><strong>Everyone enters at full HP and mana</strong>, and <strong>leaves with exactly what they had before</strong>. Nothing in the ring touches your real health, and nobody dies. This replaces the old rule that left losers at 1 HP.</li>
        <li><strong>Damage is scaled down</strong> so fights last several rounds: full damage at level 1, easing by 10% a level to <strong>45% from level 7</strong> on (by the attacker's level). Above level 20 it goes on falling, so that high duels last as long as others: 37% at level 30, 28% at 50, 24% at 70. <strong>Heals and shields work at 50%.</strong></li>
        <li><strong>Dodge</strong>: the attacker's accuracy takes away from it, and past 50% it grows more slowly. <strong>Block</strong> halves a physical blow, <strong>Defend</strong> halves any blow, skill <strong>shields</strong> soak what is left.</li>
        <li><strong>Resistances</strong> work as on your Hero tab, against the attacker's damage type. Armor piercing and penetration cut them.</li>
        <li><strong>Stun</strong>: the target loses their next turn, then cannot be stunned for 2 turns. Tenacity gives a chance to resist it outright.</li>
        <li><strong>Bleeds, burns and poison</strong> tick at the start of the victim's turn. Regeneration starts in round 2.</li>
        <li><strong>Thorns and Crown of Thorns</strong> reflect, <strong>lifesteal</strong> heals, first-strike perks work on the opening hit.</li>
        <li><strong>Class pets</strong> (wolves, Thornlings) and summons fight for their owner. <strong>Hired tavern companions stay out.</strong></li>
        <li><strong>Belt items are really used up</strong>, within your belt's per-fight limits. Ammunition and gear durability are <strong>not</strong> used up.</li>
        <li>The <em>Brace</em> weapon property does not work in the ring.</li>
      </ul>
      <h3>Stakes, rating and the ladder</h3>
      <ul>
        <li>The <strong>stake</strong> is taken from the challenger and from the one who accepts when the fight starts; whoever of the two is on the winning side takes the pot. The gold of party members is never touched. A draw returns the stake.</li>
        <li>Every hero has a <strong>duel rating</strong>, starting at 1,000. Only <strong>1v1 duels</strong> fought in one of the <strong>six capitals or Ashcross</strong> change it (since v0.20.5); challenges anywhere else are friendly and unranked, and open-world attacks never count. A win over a higher-rated hero is worth more (up to 32 points a fight); fighting the same hero again within 24 hours is worth less each time, so a rating cannot be farmed with a friend.</li>
        <li><strong>🏆 Duel ladder</strong> (link in Here now) opens the Hall of Names: the first fifty by rating with their wins and losses, and beside it the ladders of this week, of level and of the guilds. Your own line always stands at the foot.</li>
        <li><strong>Watching</strong>: fights going on where you stand are listed in Here now with a 👁 Watch button. Finished fights can be reopened from the same list to read the log.</li>
        <li><strong>Rematch</strong>: after a duel, either hero can press Rematch to send a new challenge with the same stake.</li>
        <li>While you are in the ring you cannot travel, gather, start a hunt or change gear. A hero on Auto-Battle cannot be pulled into a fight.</li>
      </ul>
    </section>

    <section data-tab="gear" class:off={tab !== 'gear'}>
      <h2>🧍 Your gear screen</h2>
      <ul>
        <li>The Hero tab has six views: <strong>Gear &amp; bag</strong> (what you wear and carry; on a phone these are two), <strong>Stats</strong> (attributes, combat numbers, resistances, record), <strong>Professions</strong> (gathering and crafting), <strong>Materials</strong> (the Resource Bag), <strong>Companions</strong> and <strong>Feats</strong>. On a phone, slide the row to see them all.</li>
        <li><strong>Saved sets</strong>: from level 5 the row over the figure keeps what you wear. A set is your gear and tools, your skills with their Sigils, and your belt, and one tap puts it all on again. You have three sets, and five from level 40. What is missing is named and the rest goes on; what you wore until then waits under <strong>Before</strong>. It does not work in a fight, nor while a trade or your own challenge is open.</li>
        <li><strong>Feats</strong> count what you have done since your first day: 24 feats with three seals each. A seal that is ready waits on the page until you take it. Feats bring titles, no power: wear one under your name, and others read it.</li>
        <li>A piece you cannot wear yet is grey in the bag, and the level on it is red. In shops and at the auction it has a <strong>lock</strong> on its picture. The card of the piece says what it asks for.</li>
        <li><strong>Your hero</strong> stands on the left and wears the real drawing of every piece, with the weapon in hand. Around the figure are the 14 places. Tap a place, or the piece on the figure, to see what is worn there and everything in your bag that fits. The horse is below the figure, and the tools are under <strong>Tools</strong>.</li>
        <li><strong>How a piece looks</strong> tells you what it is. Its form comes from its shape or its name, its color from its tier, its trim from the temper, and a heart makes it glow. Without a temper the trim has the color of the rarity. From Emberite on gear is engraved, from Skyforge on it has a gilded edge, and from Vaelsteel on it shines. Legendary and mythical finds have this at every level.</li>
        <li><strong>Trying on</strong>: tap a piece in the bag and your hero wears it at once, just to look. The card beside it compares it with what you wear and has the buttons: equip or swap in, first or second ring, main or off hand, lock, sell, dismantle, drop. Two quick taps on a piece put it on or take it off. With a mouse you can also drag it.</li>
        <li><strong>Other heroes</strong>: <strong>See the hero</strong> shows any other hero in full gear, and a tap on a piece compares it with yours. You find it in the list of heroes in a place, on a friend and in the chat; in the party, in the guild and on the duel ladder tap the name. Nobody sees your bag, your gold or your tools.</li>
        <li><strong>The bag</strong> shows every piece as a tile; the two buttons on the right switch between tiles and a list. The number on a tile is the level it needs. ▲ is better than what you wear and worse in nothing, ✦ is enchanted, +3 is an upgrade, and a small light marks what is new since your last visit. Filter by category, search, or tick <strong>Usable now</strong> to hide what you can't equip yet. <strong>Dismantle many</strong> lets you tick several pieces at once; at the Junk Dealer you can sell them too.</li>
        <li><strong>Sorting and filters</strong> work the same in every item list (bag, Junk Dealer, Enhancement Center, enchanting, auction house): category chips with counts, a Type picker (weapon type, armor category), search, and a sort (by category, newest, oldest, rarity, level, value, name). <strong>Filters ▾</strong> opens more: rarity, slot, a level range, stats the item must have, and other checks (can wear now, worn, has bonuses, enchanted, upgraded, locked, known curse, broken). Pick several in a row to see any of them; rows narrow each other down. Each list remembers its filters until you press Clear filters.</li>
        <li><strong>Pictures</strong>: every item is drawn on a tile edged in the color of its rarity: green is uncommon, blue rare, purple epic, orange legendary and red mythical. It is the same drawing in the bag, on the hero, in shops, at the auction and in the workshops. Skills have painted icons coloured by damage type; a gold rim marks specialization and tome skills.</li>
        <li><strong>Tier</strong>: every material and every find wears the badge of a metal, a coin in its color. A piece from a workshop wears the badge of what it is made of, the same one its name speaks of: Oak on an Oak Quarterstaff, Iron on an Iron Sword, and both are of the Iron tier. An item's tier comes from its level: a new tier starts every five levels, from Copper at level 1 to Vaelsteel at 70, and the three highest have item level 75, 80 and 90. A hero of level 70 wears those too, with skill 90, 95 and 100. Tools carry their own tier. Gear of a tier is made from materials of the same tier and dismantles back into them, so the tier tells you at a glance which ore, planks or leather a piece belongs with. You see it in the bag and on worn gear, in shops, at the auction house, on the Junk Dealer's cart, in workshops, in the Resource Bag (only the coin), on ground drops, in a monster's drop list and in the Item database.</li>
        <li><strong>"Per tier"</strong> in the rules of this guide: each of the first seven tiers counts as one step. From Rimesteel on a tier counts as half a step, so Heartstone is step 10 and Vaelsteel step 11; only Worldsteel, the last, is a whole step above the one before it. The table of tiers under Tables &amp; numbers has the step of each.</li>
        <li><strong>All details</strong>: where a row is too small for everything, it opens. On the Junk Dealer's cart press All details on a lot; in his sell list, tap the name of a thing in your bag; in a workshop, tap a recipe's name. The panel shows the tier, rarity, slot, type, item level, every stat and bonus, what the weapon or armor type does (hands, reach, crit, speed), every requirement (level, Strength, Dexterity, Agility, Intellect, proficiency) ticked or crossed for your hero, ⇄ Compare with what I wear, durability, a known curse, what it dismantles into, the Junk Dealer's price, and a link to the Item database for where it comes from.</li>
      </ul>
    </section>

    <section data-tab="gear" class:off={tab !== 'gear'}>
      <h2>🗡 Slots, hands and weapons</h2>
      <ul>
        <li><strong>Apparel</strong>: head, shoulders, chest, hands, belt (consumables), legs and feet. Armor pieces give armor, and many give a little Vitality, Strength or Agility.</li>
        <li><strong>Accessories</strong>: two rings, a necklace and an artifact. They give stats.</li>
        <li><strong>Travel</strong>: backpack (bag slots and Resource Bag room) and mount (a horse from the Stables: faster travel, saddlebag slots and Resource Bag room).</li>
        <li><strong>Hands</strong>: two of them. One one-hander; a one-hander and a shield; two one-handers; two shields; a wand and a grimoire; two grimoires; a two-hander (it takes both hands); or a bow, which takes both hands.</li>
        <li><strong>Two attacking weapons</strong> strike together as one attack: (first + second) / 2 x 1.05, a little more than one weapon, and you get the traits of both.</li>
        <li><strong>Two shields</strong>: equip one as Off hand and one as Main hand. You can't attack with shields, but armor adds up and so does their <strong>Spikes</strong>.</li>
        <li><strong>Spikes</strong> is a shield attribute: every point of it adds to <strong>reflected damage</strong>, on top of Thorns from skills and passives, through the same reflect rules. Spiked shields are sold at the Armorer and made at the Melee Workshop, and any shield can roll Spikes as a bonus (about one in five). The Hero tab shows your total reflect.</li>
        <li><strong>Skills only</strong>: two shields, two grimoires, or a grimoire and a shield leave you without a basic attack: you fight with skills alone.</li>
        <li><strong>Two grimoires</strong> cannot attack: your Attack button becomes <strong>Channel</strong> (+12% mana), and their spell bonuses combine: (first + second) / 2 x 1.3.</li>
        <li>A Warden who takes the <strong>Warlord</strong> keystone (Warbringer, level 20) gains <strong>Titan's Grip</strong>: two two-handers at once, (first + second) / 2 x 1.35, 10% slower.</li>
        <li><strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Players can trade it and sell it to each other, and the Junk Dealer buys it for little. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.</li>
        <li><strong>Taking ammunition apart</strong>: in the ammunition slot on the Hero tab, press <strong>Take apart</strong>. It goes by the bundle (400, or 300 for some elemental ones). Arrows and bolts give back logs and shot gives back ore, of their own tier and worth about a quarter of what making them takes.</li>
        <li><strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. You wear one of them at a time. The Fletcher sells those up to level 70; all 18 tiers are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.</li>
        <li><strong>Brass knuckles and spiked gauntlets</strong> (Monk weapons that any hero can wear) count as <strong>unarmed</strong>: Monk unarmed skills and passives keep working, and your fists hit harder with them. They train the Unarmed proficiency. Sold at the Weaponsmith, made at the Melee Workshop.</li>
        <li><strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows: one per hit; without arrows a bow hits for 60% and reaches 1), pistols, muskets and blunderbusses (need shot), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, need bolts), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3), quills (two-handed, Intellect, reach 4) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables &amp; numbers lists every kind with its numbers.</li>
        <li><strong>Armor kinds</strong>: robes (+2% spell damage per piece, little armor), light (+0.6% dodge per piece), medium (+1% max HP per piece) and heavy (35% more armor, but slower attacks and less dodge).</li>
        <li><strong>Requirements</strong>: weapons, shields and armor need Strength, Agility or Intellect to equip, growing with their level. Accessories need none.</li>
        <li><strong>Attributes on gear</strong>: heavy armor carries Strength and Vitality, medium armor Vitality and Dexterity, light armor Dexterity and Agility, robes Intellect and Spirit (and Resolve on the chest). Shields and necklaces carry Resolve.</li>
        <li><strong>Named gear</strong> (what monsters, bosses and quests give, as opposed to the plain shop and workshop sets) follows the same curves as the plain sets, a step better for each rarity: attack, armor or spell damage is the plain value for that level +6% per rarity step (common +6%, uncommon +12%, rare +18%, epic +24%), it carries more attribute points the rarer it is, and only attributes that suit it: heavy armor gives Strength, Vitality and Resolve; medium Strength, Dexterity and Vitality; light Dexterity, Agility and Vitality; robes Intellect, Spirit and Resolve; a weapon gives what it strikes with. Requirements are those of a plain piece of the same kind and level.</li>
      </ul>
    </section>

    <section data-tab="gear" class:off={tab !== 'gear'}>
      <h2>🧪 Belts and consumables</h2>
      <ul>
        <li><strong>Consumables pouch</strong> (🧪 Pouch in the menu, or key <strong>P</strong>, from anywhere): everything you carry, grouped as Medical supplies, Healing potions, Mana and Other. A count is red when it is over your belt's limit. Put medicine and mana potions on your belt or take them off right there. Consumables never take bag space.</li>
        <li>A belt has <strong>two quick slots</strong>: medicine (bandages, salves, tonics) and mana (mana potions), used by keys B and M and by auto-combat. In a fight the <strong>Items</strong> panel lets you use anything you carry.</li>
        <li><strong>Belts</strong> decide how many consumables you can use in one fight and how many of each you can carry. Every hero starts with a Worn Belt: 3 uses per fight, carries 30 of each. Better belts drop in later zones (up to 7 uses and 200 carried), and rarer, better-quality rolls carry more. Smith upgrades add 4 carried per level and one more use per fight at every second level (+2, +4, +6...). Legendary and mythical belts give one more use. With no belt you get 1 use per fight and carry 20.</li>
        <li>Taking off a belt never throws potions away: if you carry more than your belt holds, you keep them, but you can't buy or earn more of that kind until you are under the limit.</li>
        <li><strong>Other consumables</strong> from the Apothecary: Whetstone Oil (+20% attack for 3 turns), Warding Charm (+15% to all resistances), Hawkeye Drops (+12% crit), Berserker Brew (+40% attack, +5% crit), and flasks you throw for elemental damage (Firepot, Frost Flask, Stormglass). Of two boosts of the same kind the stronger one stays.</li>
      </ul>
    </section>

    <section data-tab="gear" class:off={tab !== 'gear'}>
      <h2>🎯 Where gear drops</h2>
      <ul>
        <li><strong>Every monster has its own piece.</strong> Each ordinary monster and ambusher drops one item that no other monster drops, made from what it is: wolves give pelts and fangs, cultists robes and staves, golems stone plate, wisps essences. About 3% a win (ambushers three times that), at the monster's level.</li>
        <li><strong>Every place has its own loot.</strong> Each hunting place has two items found nowhere else, themed on its land: an uncommon piece (about 2% a win) and a rare keepsake (under 1%). Any monster of the place can drop them.</li>
        <li>On top of that come the place's older drops, including plain set pieces that many places share, and a boss always drops one item from its own list. From level 6 to 40 the plain pieces of a place are of all four kinds: heavy, medium and light armor and robes, so there is something for every class.</li>
        <li>All of a monster's chances are rolled together and at most one item drops per win. A monster's card (tap its name) lists everything with its chance, marked <em>its own</em>, <em>this place</em>, the land's name (only places in that land drop it) or <em>N places</em> (common gear found in many places); search a monster's or a place's name in the Item database to see what it drops.</li>
      </ul>
      <h2>💎 Rarity, quality and wear</h2>
      <ul>
        <li>Rarities, lowest first: <span class="trash">Junk</span>, Common, <span class="uncommon">Uncommon</span>, <span class="rare">Rare</span>, <span class="epic">Epic</span>, <span class="legendary">Legendary</span>, <span class="mythical">Mythical</span>. Plain early gear and everything the Market sells is Junk.</li>
        <li><span class="secret">Secret</span> stands above them all. Such a piece is never found, made or sold: the keepers of Thornvale give it, and most stay with their hero for good.</li>
        <li>Every item has a usual rarity, but each drop rolls its own. About 5% of drops come out one rarity higher (+10% to its stats for each step above usual, and it sells for more). Rising to Epic or Legendary happens only 1.5% of the time, and 8% of those Legendary rolls become <span class="mythical">mythical</span>.</li>
        <li>Some drops come out below their usual rarity, as <span class="trash">Junk</span>: 25% weaker, no bonus attributes, worth little. Sell them to the Junk Dealer.</li>
        <li>Bonus attributes by rarity: Junk none, Common sometimes 1, Uncommon 1, Rare 1–2, Epic 2, Legendary 3 (25% stronger), Mythical 4 (50% stronger). Legendary and mythical finds are announced to the whole valley.</li>
        <li>Bonus stats on gear count the same as stat points, so a Strength ring helps a Warden's attack.</li>
        <li><strong>No two drops are the same.</strong> Each item rolls a quality (crude −15%, normal, fine +10%, superior +20%, masterwork +30% to its stats), its rarity, and random bonus attributes. Gear you craft yourself can roll better quality more often: see Gathering and crafting, Item quality.</li>
        <li>Extremely rarely an item drops <strong>Thornblessed</strong> (✦): superior or better, one rarity higher, with an extra, doubled bonus. Thornblessed is a blessing on top of rarity, so there can be a Thornblessed legendary. The whole valley hears about it.</li>
        <li>Weapons and armor wear out: about one fight in ten costs a point of durability. A broken item gives nothing until you repair it (at the Enhancement Center in a city) for gold.</li>
        <li>The <strong>Enhancement Center</strong> (the old Smithy) <strong>upgrades</strong> gear with no upper limit (shown after its name, like "Rusty Sword +2"). Each level adds 8% to the item's base stats, on top of its quality and rarity. Each level costs about 1.5 times more than the last and more again as the item gets better: an item worth 100 gold costs about 120 for +1, 4,000 for +5, 80,000 for +10 and millions past +20.</li>
        <li>Upgrades, rarity and bonus attributes stay with an item when you sell it on the auction house.</li>
        <li><strong>Drop on the ground</strong> (⤓ in an item's details): the item lies where you stand for 30 minutes. Anyone in the same place sees it under <strong>On the ground</strong> and can pick it up (it needs bag room); after that it is gone for good. Runes in it go back to your pouch first.</li>
      </ul>
    </section>

    <section data-tab="gear" class:off={tab !== 'gear'}>
      <h2>💰 Where gear comes from and what it costs</h2>
      <ul>
        <li>The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows, guns, ammunition and its storages) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.</li>
        <li>Some items need a minimum level. Sell gear you don't use for gold, at the Junk Dealer in a city.</li>
        <li><strong>Prices</strong> are measured in fights. An ordinary fight at your level brings about 6 gold per level plus 5, counting what the loot sells for (about 125 at level 20, 185 at level 30). A shop weapon or chest piece of your level costs about 10 fights at level 5, 30 at level 10, 80 at level 20 and 120 at level 30, so a full shop set takes about half of what you earn while you level through its tier. A healing or mana potion of your level costs about one fight, a bundle of 300 to 400 arrows about four, so ammunition is a small tax, not a wall. Crafting the same things costs far less gold but needs materials and proficiency, so loot, crafting and the auction house still matter. Horses, smith upgrades and mercenaries are the big long-term gold sinks.</li>
        <li><strong>Gathering</strong> follows the same measure. An hour of it at places of your level, sold to the Junk Dealer, brings about as much as an hour of fights (a mine a little more, because of its gems). Raw materials sell for 4 gold (Copper) to 54 (Vaelsteel); those of the three highest tiers for 70, 85 and 110.</li>
        <li><strong>Refining</strong> always pays: an ingot, a plank or a sheet of leather sells for a fifth more than its three raw units and the fee.</li>
        <li><strong>Crafting</strong> pays most. The bench asks a tenth of what the materials are worth, and the Junk Dealer pays the <strong>full price</strong> for a piece a hero made: about 15% more than it cost for a usual one, and about 30% more on average, because some come out finer or rarer. Under every recipe you see what it costs and what it sells for (🪙). Other heroes, trade posts and the auction house often pay better still.</li>
        <li><strong>Better metal, more metal:</strong> a heavy chest plate takes 2 ingots of Copper, 5 of Starsilver, 15 of Heartstone and 21 of Worldsteel.</li>
        <li><strong>Quests</strong> are where the gold is: the reward for a bounty is worth about as much as all the fights it asks for.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🗺 The map</h2>
      <ul>
        <li><strong>The round world</strong> (v0.20.3): the world is a disc. In its middle lie the sealed Heartstone Crater and the neutral <strong>Free City of Ashcross</strong> with its towns Waystone and Lastlight. Around them, six kingdoms each hold a wedge from the middle to the coast, drawn with a wide border in the kingdom's colour, and the Thornwild in the south belongs to no one. Danger rises from each capital toward the crater and toward the coast. <strong>Hearthmoor Isle</strong> sits in a bay off the south coast: from Hearthmoor, ships sail to every capital and to Ashcross (since v0.21.5 only once per hero, from the Harbourmaster, see <em>Kingdoms &amp; races</em>).</li>
        <li><strong>Across the Open Sea</strong> (v0.21.4): three continents for levels 41 to 70 lie beyond the coast. <strong>Varrowmere</strong> (41-50) to the east, the <strong>Kharzul Wastes</strong> (50-60) to the north and the <strong>Briar Cradle</strong> (60-70) to the west. Each has one free port town with every city service: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom's capital to Varrow Landing, from there to Dustwater, and from there to Last Wharf, for a fare (400, 1,200 and 3,000 gold, paid when the ship sails, both ways). A route is only begun when you have the gold for all its passages and border writs; if the gold is gone on the way, you stay where you have arrived. On each continent, danger rises with the distance from its port. Outside the ports no kingdom keeps the peace: anyone may attack anyone, as around Ashcross. Every land there has a mine and a wood or herb patch of its level's tier, from Duskiron at level 40 to Vaelsteel at 70.</li>
        <li><strong>The port cities</strong> (v0.36.6): each of the six kingdoms has one on its coast. Kaldhavn stands in the Kald Glaciers, Bellquay in Mournblight, Lionhaven in Goldshard, Cindermouth in the Cinder Fields, Mosshithe in the Bracken Old Groves and Bannerhaven in the Holy Shrines. The land around a port is still wild: you arrive at its hunting place and walk on to the gate. Its wharf is a safe place to fish. On the map an ⚓ marks a land with a port.</li>
        <li><strong>The islands</strong> (v0.36.6): seven groups lie far out in the sea. The <strong>Candle Isles</strong> (20-30) are in the south, the <strong>Cutpurse Keys</strong> (28-38) in the south-west, the <strong>Parrot Isles</strong> (32-42) in the south-east, the <strong>Giant's Steps</strong> (42-52) in the east, the <strong>Saltbones</strong> (45-55) in the west, the <strong>Long Floes</strong> (55-65) in the north-west and the <strong>Storm Teeth</strong> (60-70) in the north-east. Each group has one harbour village with a trade post and a hearth. No ferry goes there: only a ship of your own, or a friend's, will take you (see <em>A ship of your own</em>).</li>
        <li><strong>The far lands</strong> (v0.36.6): three lands at the edge of the world, for parties: a hero alone will hardly win a fight there. <strong>Whalefall</strong> (71-80) is open since v0.38.2 and has a page of its own below, and so has the <strong>Sunless Coast</strong> (81-90), open since v0.38.6. <strong>Worldsend</strong> (91-100) still lies in the mist.</li>
        <li><strong>The story start</strong> (v0.20.7): new heroes wash ashore on Hearthmoor Isle. Captain Brannoc, Old Mag and Sister Wren give fourteen story quests that teach the game one step at a time and tell the history of the world. A side is chosen from level 6 (the fifteenth and last one, <em>Passage off the isle</em>); choosing on the isle sails you to that side's capital at once, and no ship takes a hero with a side back. Dying on the isle costs no gold, and nobody may fight another hero there.</li>
        <li><strong>The Moot's end and first days</strong> (v0.20.8): the Hearth Moot quest ends with the Briarsworn assassin, a level 6 boss in Mossy Hollow (use Call for help if he is too strong). Story quests open as a short scene. In your capital (or Ashcross) the Steward's hall gives quests only to your side. Every story page you have heard is kept in the <em>Chronicle</em> tab of this guide.</li>
        <li><strong>The endless wars</strong> (v0.20.6): seven fronts run between the crowns (and two against the Thornwild). Each front has a war meter that moves every 6 hours: a little by chance, and by monsters slain in the front's lands, open-world fights won against the other side and war contracts finished. The Briar King pushes on his own. When a meter is full, the loser's front land nearest the line falls to the winner and world chat hears of it; cities, towns and guild-held lands never fall this way. Open the <strong>⚔ War board</strong> from your side line on the Hero page. At the war board in your own capital you can take one <strong>war contract</strong> at a time: slay 25 monsters in a front's lands within 24 hours for 20 gold a level.</li>
        <li><strong>Kingdom lands</strong> (v0.20.4): each kingdom's wedge is full of hunting lands with that kingdom's own monster families, from about level 8 near the capital to 35 at the crater and the coast. The Thornwild is level 32-38 and the lands around Ashcross 36-40. Each land has a hunting ground (three monsters), a warlord's lair, a garrison, a mine and a herb patch or wood. Every monster drops its own signature piece, every land has a keepsake, and each warlord rules its land until a guild takes it.</li>
        <li>The Adventure tab <strong>is</strong> the map, and everything starts from it. It has two layers: the <strong>world map</strong> with every land, and a land's <strong>region map</strong>. The trail at the top left (World › land › area) shows where you are looking; tap a step to go back up.</li>
        <li><strong>Always running</strong>: travel, planned routes, walks across town, gathering and Auto-Battle keep going whatever tab you are on. When a leg of a route ends, the next one starts by itself, and the status line at the top counts down live (tap it for the road-by-road view). If you leave the tab or the phone sleeps, the game catches up as soon as you come back.</li>
        <li><strong>World map:</strong> tap a land to see who rules it, its level, how to get there and its places. Tap it again, double-click it, or press <strong>Open the region map</strong> to zoom into it. ＋ and － zoom, ⛶ shows the whole world, ⌂ jumps back to you.</li>
        <li><strong>Region map:</strong> a land with its <strong>areas</strong>, each a clearing joined to the others by trails: hunting grounds (⚔), boss lairs (☠) beside their hunting grounds, dungeons, mines, woods and herb patches, and in a city land the city's districts, drawn as a walled town with paved streets, houses, towers and gates. Every place keeps its spot in its land, even when the world map changes. Each area shows its level, what is in it and the walk time to its neighbours; dashed roads at the edge lead to other lands, with their time. Your hero marker shows where you stand, 📜 marks areas with quest monsters, and 👥 counts other heroes there.</li>
        <li>Tap an area to open its <strong>panel</strong> (on the right, or the sheet at the bottom on a phone): <strong>Walk here</strong> (the whole shortest way, however many areas lie between: you walk on from place to place by yourself, offline too), or <strong>🧭 Plan my own route</strong>: tap places on the map to pass through them in that order (a numbered red marker shows each, tap again to take one out), see the route drawn as a dashed line with its total time, then press <strong>Walk this route</strong>. While you walk, your route is drawn in blue and the status line shows how many stops are left; <strong>Stop at the next place</strong> ends it where you arrive. If something ambushes you at a stop, the walk goes on after the fight (unless you lose).</li>
        <li><strong>The tabs of a place.</strong> <strong>Monsters</strong> lists what lives there, each with <strong>Fight</strong> and <strong>⟳ Auto-Battle</strong>; tap a monster's name for its stats, resistances and every item it can drop with its chance. In a city the first tab shows its <strong>Buildings</strong>, or the building you are in. <strong>People</strong> are those with quests or something to say. <strong>Here now</strong> lists heroes, your party and the fights in the area, <strong>Ground</strong> what lies dropped there (the tab shows only when something does), <strong>Journal</strong> your log and fights. On a phone the panel is a sheet: drag its handle up for full height or down to fold it (▴ does the same), so the map stays in view while you travel.</li>
        <li><strong>Fights</strong> open in a window over the map. Press <strong>Hide to map</strong> to look around (the fight waits for you; ⚔ Back to the fight brings it back). Auto-combat, walks and long roads show as small cards on the map.</li>
        <li><strong>Call for help:</strong> in a manual fight, press 📣 <strong>Call for help</strong>. Heroes standing in the same area see your fight under <strong>Here now</strong> (a 🆘 count marks the tab) and can press <strong>Join fight</strong>, up to 20 heroes. Your party, your guild and your friends who are in the game get a card, wherever they are: it says where you fight and leads them there. It then plays like a party fight: each hero who joins adds 75% of the monster's base HP (150% past the fourth), from 3 heroes it strikes twice a turn, the turn timer applies, and everyone who wins gets full XP and 75% of the gold, less with more than four heroes (see Party &amp; PvP, Parties). No calls on road ambushes or settlement raids.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🌙 Night, hearths and weather</h2>
      <ul>
        <li><strong>The world clock</strong> (v0.27.1) is the same for every player: Kyiv time. The sky chip in the top bar shows night or day, the season and the weather where you are; tap it to open <strong>The sky</strong> with the exact times and every number below.</li>
        <li><strong>Night</strong> runs from dusk to dawn, about 21:00 to 05:00. Until dawn every ordinary monster outside a hearth place is aggressive: they ambush about 2.5 times as often (on arrival, on the road, while gathering, on Auto-Battle), come to the noise of a fight more often, and find a hero who stands idle in the wild within a few minutes. A fight won out there at night pays 15% more XP, plus 2% for every step of gloom. Heroes below level 3 are left alone.</li>
        <li><strong>Hearths.</strong> Every city keeps a Great Hearth. Its light is a barrier that ends at the city walls. Cities, villages (each keeps a hearth-stone) and guild settlements are <strong>hearth places</strong>: nothing hunts you there, by day or night.</li>
        <li><strong>The gloom</strong> (v0.27.2) is everything outside hearth places. By day it takes nothing and you heal as usual. At night the dark takes a share of your max HP every 5 seconds and natural healing stops: 0.6% in the land around a city (gloom 1; the lands next to a capital and Hearthmoor Isle count as 1 too), growing with every land farther out (about 1.2% at gloom 3, 2.7% at gloom 10). Heroes below level 3 are spared. Dungeons are underground: no gloom and no weather there.</li>
        <li><strong>Camp fire and torch.</strong> On Auto-Battle and on the road between places the dark takes half as much and you heal at 35% of the usual speed at least, so they keep going through the night, slower. If even that cannot keep up (deep in the wild, in a blizzard), Auto-Battle stops with a note in the journal. While gathering or crafting in the wild (v0.27.7) the fire halves the damage but does not heal, so the night wears you down: watch your HP or gather by day. A town's own works and a guild's works on a site are hearth places, safe at any hour.</li>
        <li><strong>Pitched camps.</strong> In any wild place (not a city, village, hearth place or dungeon) you can make camp from the <strong>Camp</strong> tab of the Cooking &amp; camp window (🍲 in the menu, or key K) with 10 logs of firewood. Any log will do, cheapest first; Grocers sell Birch Logs. A log burns 12 minutes, so 10 logs give 2 hours, and you can stack the fire up to 12 hours. While you stay in that place and the fire burns, the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too, and Auto-Battle rests by those numbers), and the dark finds you three times less often when you stand idle. You have one camp: making another elsewhere leaves the old one. A dead fire stays pitched until you strike it, and the region map marks it with ⛺.</li>
        <li><strong>Sharing a fire.</strong> Other heroes in the same place see your burning camp in the Camp tab of their Cooking &amp; camp window and can <strong>Sit at the fire</strong>: while they stay in that place they get the camp's night rules too. You pick who may sit: everyone, your party, guild and friends (the default), or only you. Walking off or taking to the road gets a guest up. You learn a little Cooking for every hour a guest spends at your fire. At night the dark still comes for an idle hero at a camp, a third as often; anyone there can join that fight with Call for help.</li>
        <li><strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking &amp; camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at the Heartstone tier); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at the Copper tier, all of it from Heartstone on); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells the Copper one of each; the General Workshop makes all 18 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom). <strong>Shapes</strong> of camp gear do a little less of their own work and something for the whole camp: a Hammock or a Brazier lets in less gloom, a Yurt or a Samovar heals more, a Grill makes the logs burn longer, a Lean-To or a Smoker keeps the dark away longer.</li>
        <li><strong>Cooking at camp.</strong> Every pot you cook at a burning camp (yours, or one you sit at) rolls quality a little better: a quarter of a Kitchen's bonus, for every method but Raw. A spit, cauldron or clay oven in the kit raises its own methods to 55% at the Copper tier and the full Kitchen bonus from Heartstone on.</li>
        <li><strong>Auto-eat.</strong> A switch on the Eat &amp; drink tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too, also while you are away: each meal works for the hours it lasts (v0.36.1). It is off until you turn it on.</li>
        <li><strong>Feasts.</strong> At a burning camp (yours or one you sit at), or in a city Kitchen, <strong>Serve a feast</strong> cooks the pot with three times the ingredients and serves it at once to everyone at the fire (in a Kitchen, to your party there). Each diner gets the dish's bonus and fills Hunger and Thirst without using their own Larder; you keep the portions. A feast needs at least one other diner.</li>
        <li><strong>Tending yourself</strong> (v0.27.7). Outside a fight the Pouch (key P, or Tend beside the gloom warning) has a Use button on medicine, healing potions and mana potions, one every 20 seconds, with no limit from the belt. Equipped support skills that heal, restore mana or raise a shield can be used there too, for their mana; each turn of cooldown lasts 15 seconds. A shield becomes a ward: the gloom takes nothing for 5 minutes per 100% of shield (a 30% shield wards for 1m 30s).</li>
        <li><strong>Felled by the dark.</strong> At 0 HP in the gloom the lamp-wardens carry you to the nearest hearth: a village of the same land if it has one, else the nearest city. It costs 5% of your gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).</li>
        <li><strong>Seasons</strong> last a week each and turn at midnight on Monday: <strong>Winter</strong> (longest nights, 20:00 to 06:00 at its middle; the dark takes 20% more, ore +15%, herbs −10%), <strong>Spring</strong> (herbs +20%, wood +10%, rain), <strong>Summer</strong> (shortest nights, 22:00 to 04:00; roads 10% quicker, fish +15%, the dark takes 10% less) and <strong>Autumn</strong> (food found while gathering +50%, herbs +10%, XP +5%, fog).</li>
        <li><strong>Weather</strong> is the same for everyone in a land and its neighbours, and may turn about every 3 hours. Fair weather changes nothing. <strong>Bright skies</strong>: the dark takes 40% less, a little more of everything gathered. <strong>Fair wind</strong>: roads 12% quicker. <strong>Rain</strong>: herbs +25%, fish +15%, food +20%, wood +10%. <strong>Fog</strong>: ambushes +50%, XP +5%. <strong>Thunderstorm</strong>: roads 20% slower, the dark +25%, XP +10%, fewer ambushes and fish. <strong>Snow</strong>: roads 15% slower, the dark +20%, monsters found 10% faster. <strong>Blizzard</strong>: roads 35% slower, the dark +50%, XP +15%. <strong>Heatwave</strong>: the dark −20%, ore +10%, herbs −15%. <strong>Sandstorm</strong> and <strong>Ashfall</strong> come only to deserts and volcanoes. Season and weather multiply each other.</li>
        <li>The land panel on the world map shows the gloom of a land, which hearth is nearest, and the weather there now.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>⛵ A ship of your own</h2>
      <ul>
        <li><strong>The licence.</strong> Nine cities have a <strong>Port</strong> with a Shipyard and a Harbour: the six port cities, Varrow Landing, Dustwater and Last Wharf. Before the shipwrights build anything for you, you buy their licence for 25,000 gold. You need it once, and it is good in every port.</li>
        <li><strong>Building.</strong> At the Shipyard you choose the hull, its build and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any material of the right kind will do, of any tier, and each one gives the ship something of its own. The picture and the numbers show the ship before you pay. The gold is paid when the keel is laid. The materials can follow in as many trips as you like, also from your house in the same city, and friends can bring some too. The work begins when the last piece is there. You can own three ships.</li>
        <li><strong>Hulls:</strong> the <strong>Skiff</strong> (2 heroes, 2,000 gold, 30 planks, 2 hours), from Sailing 15 the <strong>Cutter</strong> (4 heroes, 10,000 gold, 90 planks, 8 hours), from Sailing 35 the <strong>Brig</strong> (4 heroes, 45,000 gold, 260 planks, 24 hours), and from Sailing 60 the <strong>Frigate</strong> (4 heroes, 160,000 gold, 600 planks, 48 hours): the fastest and the strongest that one captain can own. The <strong>Galleon</strong> belongs to a guild (see A galleon for the guild).</li>
        <li><strong>Builds:</strong> Even, Slim (faster, less room), Broad (more room, slower), Deep (more hull, takes rougher water, a little slower) and Sly (a hidden hold: whoever beats you finds only a tenth of the cargo).</li>
        <li><strong>Guns</strong> are cast at the Shipyard for a finished ship: three ingots for each gun and a tenth of the price of the hull. A Skiff carries 2, a Cutter 4, a Brig 10, a Frigate 24, a Galleon 32. <strong>Cannons</strong> are good at every distance, <strong>long guns</strong> are fewer but hit from far away, <strong>smashers</strong> are fewer still and terrible from near. A better tier of metal hits harder, and each of the 18 metals does something of its own. New guns give half of the old metal back.</li>
        <li><strong>How far it goes.</strong> Planks of a better tier make a stronger hull that takes rougher water. Home waters are open to every ship. The outer ocean asks for 36, the dark water for 52 and the edge of the world for 68; the Shipyard shows the number of your ship. In water that is too rough a ship turns back.</li>
        <li><strong>Changing it later.</strong> The Shipyard changes one part at a time for a tenth of the price of the hull, and half of the old material comes back. It also repairs the hull, for gold and some of the ship's own planks. A ship that is broken up gives back half of its materials.</li>
        <li><strong>The crew.</strong> At the Harbour you hire sailors (40 gold each, once) and buy rations (2 gold each). A ship without sailors takes twice as long. A sailor eats half a ration in an hour under way; when the food runs out, every stretch takes half as long again. Sailors at anchor eat nothing.</li>
        <li><strong>Friends.</strong> You decide who may come aboard: nobody, friends, or everybody in the harbour. Whoever is aboard when you set sail comes along. You are the captain and choose the way. What friends load into the hold belongs to you. A friend who waits in open water while you are away can wave for a fishing boat.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🌊 At sea</h2>
      <ul>
        <li><strong>The sea chart.</strong> The sea is made of 739 <strong>waters</strong>, and a ship goes from one to the next, as you go from place to place on land. There are no roads: every water beside yours is open, as long as your ship can take it. Press <strong>Open the chart and set sail</strong> at the Harbour, then tap a water on the world map or choose a port. The quickest way is drawn, with the time and the food it takes. A voyage goes on by itself, also while you are away.</li>
        <li><strong>The wind</strong> turns every hour and a half. With the wind a stretch takes a fifth less time, against it a quarter more. At night ships are 15% slower.</li>
        <li><strong>The lookout</strong> sees the waters around the ship. A <strong>storm</strong> ⛈ tears at the hull, but Sailing grows faster in it. In a water without <strong>wind</strong> 〰 the ship takes a third longer. Over a <strong>shoal</strong> 🐟 you catch twice as many extra fish. A <strong>wreck</strong> ⚓ can be searched once by every hero, for gold and materials. A <strong>strange sail</strong> 🏴 or <strong>something big under the water</strong> 🐙 is somebody to fight (see Battles at sea). All of them last up to two hours.</li>
        <li><strong>At anchor</strong> you can fish, go ashore, or enter a harbour if there is one. The boat puts you on the beach of any land the water touches, and the ship waits for you with everything in its hold. To go back aboard, return to that beach and press <strong>Row to the ship</strong>. In a kingdom that is not yours, landing takes a border writ, as on the road. In a harbour the captain's writ is enough for everybody aboard.</li>
        <li><strong>The hold</strong> carries materials beside your Resource Bag: 500 in an Even Skiff, 1,500 in a Cutter, 4,000 in a Brig, 5,000 in a Frigate, 20,000 in a Galleon. Load and unload it in a harbour or from the beach.</li>
        <li><strong>The hull</strong> wears down a little with every water. A ship is never lost: when the hull is gone, it is towed to a port, and a quarter of what is in the hold stays in the sea. With less than a tenth of its hull a ship does not set sail. If it lies at anchor then, <strong>Call for a tow</strong>: the price is the same.</li>
        <li><strong>Which port?</strong> The nearest one. To Whalefall, the Sunless Coast or Worldsend a ship is only towed if it can leave from there again; otherwise it goes to the nearest port at home.</li>
        <li><strong>Without a ship on an island?</strong> Light a signal fire on the beach. A fishing boat takes you to the nearest port at home in 45 minutes, for 20 gold a level. From Whalefall, the Sunless Coast and Worldsend a pilot takes you home in 90 minutes, for 40 gold a level: from the beach, or from the Harbour of the port (<strong>Passage home</strong>). If you have less gold, they take what there is, and if you turn back on the way you get it again. Wanted heroes are not taken. From any harbour you can send a pilot for a ship you left behind, unless somebody is aboard who was in the game within the last day.</li>
        <li><strong>Sailing</strong> is a skill of its own. It grows with every mile under your command, faster in rough water and storms. It opens bigger hulls and makes every voyage a little shorter.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>⚔ Battles at sea</h2>
      <ul>
        <li><strong>Who is out there.</strong> The chart shows corsairs 🏴 and sea beasts 🐙 near your ship, with their level. Tap one to read who it is and how strong it is beside your ship. In home waters they leave you alone. From the outer ocean on corsairs attack every ship that is not much stronger than theirs, and in the dark water the beasts do too. The quickest way goes around them when it can. To attack somebody yourself, sail into that water, drop anchor and press <strong>Attack</strong>.</li>
        <li><strong>Turns.</strong> A turn lasts up to 45 seconds. You always read first what the other side is about to do, and how much of it your orders would let through. Then every post gets one order, and everything happens at once: the helm, the boarders, the guns, the deck, and last the other side.</li>
        <li><strong>Helm:</strong> a Broadside makes your volley almost half as strong again, but they hit you a fifth harder. Weave halves what comes at the ship. Close in and Pull away change the distance, and from three steps away you can escape if you have more sail than they do.</li>
        <li><strong>Guns:</strong> round shot breaks the hull, chain shot tears sails (or the arms of a beast), grapeshot takes sailors (or the rage of a beast) and works only from one step away or nearer.</li>
        <li><strong>Deck:</strong> patch the hull, mend the sails, or brace, which takes a third off everything they do.</li>
        <li><strong>Boarders:</strong> muskets take a few sailors, Repel throws back whoever swings over, Hooks pull the ships together, and Storm takes you over to their deck. There all heroes who are awake aboard fight the corsair captain in an ordinary party fight. The fewer sailors they have left, the weaker the captain is. Each of the seven captains can drop a piece that nobody else has.</li>
        <li><strong>How it ends.</strong> Sink a ship, and half of its cargo floats. Storm it, or leave it without a crew, and you get all of it. A dead beast leaves everything it swallowed, one that has had enough leaves half. The materials go into your hold, so sail with room to spare. Everybody aboard shares the gold and gets XP and Sailing.</li>
        <li><strong>Friends.</strong> Each hero stands at one post and gives its order, and does better there than the mates: Agility helps at the helm, Dexterity at the guns, Spirit on the deck, Strength with the boarders. The captain commands every post that has no hero. Whoever says nothing in time leaves the order to the mates.</li>
        <li><strong>While you are away</strong> the mates see to it. You choose on the Ship tab whether they try to get away or fight. They are not as good as you.</li>
        <li><strong>If you lose,</strong> the ship is towed to a port with a tenth of its hull, and a quarter of the cargo is gone. The ship is never lost, and your hero is unhurt.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🏴‍☠️ Robbery at sea</h2>
      <ul>
        <li><strong>Other ships.</strong> The chart shows the ships of other players in your water and in the waters next to it, with the captain's name and level. The Ship tab says how strong each one is beside yours. To attack, drop anchor in the same water and press <strong>Attack this ship</strong>. A ship that sails through can be caught too. Only the captain gives that order.</li>
        <li><strong>Home waters.</strong> Robbery is a crime there, just as in the kingdom lands. The captain is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and no harbour lets them in. The watch protects captains 8 levels below you or more, and ships whose crew is asleep. None of this counts for a Wanted captain: anyone may attack, and whoever wins gets the bounty. A guild at war with yours may be attacked without becoming Wanted.</li>
        <li><strong>The outer ocean and the dark water</strong> belong to nobody. Every ship may be attacked there, also one whose crew is asleep, so drop anchor in home waters or in a harbour before you go to bed. But if the captain is 10 levels below you or more, there is nothing to win, they lose nothing of their cargo, and a bounty goes on your head.</li>
        <li><strong>Who is left alone:</strong> your own guild and party, a ship with nobody aboard, a ship in a harbour, and a ship that was beaten in the last two hours. You cannot attack the same ship twice within an hour.</li>
        <li><strong>Turns.</strong> Both crews give their orders at the same time, and then everything happens at once. When everybody is ready, the turn does not wait for the clock. The rules are those of a battle against corsairs, with one difference: what you load now is fired in the <em>next</em> turn, and the others can see it. You see theirs too.</li>
        <li><strong>Speed.</strong> If one ship closes in while the other pulls away, the faster one gets its way. Slim hulls and good sails are fast, torn sails and a thin crew are slow. That is what chain shot is for.</li>
        <li><strong>Storming</strong> needs both ships side by side. Then the heroes of both ships fight on the deck, turn by turn as in the ring, and nobody loses health for good. The side that wins has the other ship. If nobody over there is awake, the crews settle it among themselves.</li>
        <li><strong>What it is about.</strong> The beaten ship is towed to a port and loses a quarter of its cargo. During the battle the hold stays shut. The winner gets all of that quarter, or half of it if the ship was sunk, as much as the hold has room for. From a ship with a hidden hold it is only a tenth of the cargo. Nobody loses the ship, gear, gold or anything from their bag.</li>
        <li><strong>If you are away,</strong> the mates give the orders, and they run or fight as you told them on the Ship tab. After twenty turns it gets dark, and both ships go their own way.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🐋 Whalefall</h2>
      <ul>
        <li><strong>The body of a dead god</strong> lies in the sea in the south-west: 121 lands for levels 71 to 80, and nothing but <strong>giants</strong> (see Combat, <em>Giants</em>). It is made for parties of three or four heroes of level 70; bigger parties are welcome, and earn less each.</li>
        <li><strong>How to get there.</strong> Only by ship, across the outer ocean, so you need one that can take rough water. At the tip of the first rib stands <strong>Ribharbour</strong>, the only harbour there, with everything that a city has, except the Merchant Embassy. A boat can also be pulled up in fourteen other lands along the shore, at the ends of the bones; everywhere else the bone stands too steep. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.</li>
        <li><strong>The way inland.</strong> The Landing Rib and the Shoulder Blade are level 71 to 74, the Gut and the Stray Ribs 73 to 75, the Long Rib, the Throat and the Skull 74 to 77, the Jaw, the Crooked Rib, the Chest and the Spine 76 to 79, the Flukes 78 and 79. In the middle of the Chest, at level 80, beats <strong>the Undying Heart</strong>. Four villages have a hearth and a trade post: Greylump, Candle Stairs, Windhook and Bench.</li>
        <li><strong>The heart beats every three hours.</strong> With each beat a third of the side roads closes and others open. Closed roads are dotted red on the map, with the time until the next beat. If you set out on one, you wait in front of it. From every land one way to Ribharbour is always open. The map knows all this when it looks for the shortest way.</li>
        <li><strong>The ground opens.</strong> After each beat eleven lands, marked 🫀, have twice as much to dig, cut, pick and fish until the next one.</li>
        <li><strong>What you find there.</strong> The materials of the Godmarrow tier, for gear of item level 75: they lie nowhere else. Every kind of giant has a piece of its own, every part of the body has one that no other part has, the lords drop the best of them, and the Undying Heart keeps six.</li>
        <li><strong>A hero alone</strong> can gather there. The small beasts that come at you while you work are usual monsters of level 71 to 74; giants do not leap out of the dark. The board in Ribharbour pays well for giants and lords, once you have a party.</li>
        <li><strong>Other players.</strong> The land belongs to nobody, so any hero may attack another there, as in the Thornwild. Guilds cannot besiege its lands.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🏮 The Sunless Coast</h2>
      <ul>
        <li><strong>Somebody ate the sun here.</strong> 94 lands in the far south, for levels 81 to 90, and full of <strong>giants</strong> (see Combat, <em>Giants</em>). They know two tricks more than those of Whalefall. It is made for parties of three or four heroes of level 70, in gear of item level 75 or 80. For the lords, bring somebody who heals.</li>
        <li><strong>How to get there.</strong> Only by ship, and through the <strong>dark water</strong>, which asks more of a ship than the way to Whalefall: 52, as the Shipyard counts it. A Brig of good planks can do it, a Frigate of almost any. At the end of the bay lies <strong>Wickhaven</strong>, the city whose lamps have never gone out, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in sixteen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.</li>
        <li><strong>It is always night.</strong> No dawn comes here. The dark takes your health outside the city and the villages, and the small beasts hunt you at every hour. All that you know of the night elsewhere holds here around the clock, the XP too.</li>
        <li><strong>The lamps.</strong> In every land stands one lamp on a tall post. Put wood into it, any wood from your Resource Bag, and it is day in the whole land, <strong>for everybody</strong>: the dark takes nothing, and the beasts stop hunting. A log burns for 6 minutes, and a lamp holds 12 hours of light. You light it from any place in the land, also from inside a village. On the map a burning lamp is marked 🏮.</li>
        <li><strong>Light is safe, dark is rich.</strong> In a land whose lamp is out, every beast leaves about half as much again in hides, ore, wood, herbs and rags, and a fight is worth more XP. So a strong party leaves the lamp alone, and whoever comes to gather lights it.</li>
        <li><strong>The way inland.</strong> Around the bay the lands are level 81 and 82, on the two horns 82 to 84, in the Unlit City 82 to 85, among the moths and at the Loom 84 to 86, at the Noon Stones 85 to 87, in the two deeps 86 to 88. In the farthest south, at level 90, sits <strong>She Who Ate the Sun</strong>. Six villages have a hearth and a trade post: Snuffers' Croft, Orange Row, Penny Lamp, Hush-a-Bye, Tallymark and Quarter to Twelve.</li>
        <li><strong>What you find there.</strong> The materials of the Gloomsilver tier, for gear of item level 80: they lie nowhere else. Every kind of giant has a piece of its own, every part of the coast has one, the lords drop the best of them, and She Who Ate the Sun keeps six.</li>
        <li><strong>The board in Wickhaven</strong> pays for giants and for lords, other ones every day, and for feeding the lamps: that one needs no party.</li>
        <li><strong>Other players.</strong> The land belongs to nobody, so any hero may attack another there. Guilds cannot besiege its lands.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>⛓ Worldsend</h2>
      <ul>
        <li><strong>The world ends here,</strong> and it has been breaking for some time. 130 lands in the far south-east, for levels 91 to 100, and full of <strong>giants</strong> (see Combat, <em>Giants</em>). They chain you together and break the ground under you. It is made for parties of four heroes of level 70 or more, in gear of item level 80 or 90. For the last lands and for the lords bring five or six.</li>
        <li><strong>How to get there.</strong> Only by ship, over <strong>the edge of the world</strong>, the roughest water there is: 68, as the Shipyard counts it. A Frigate can do it with good planks or a Deep build, a Galleon with almost any. In the west lies <strong>Brink</strong>, the last harbour, with everything that a city has, except the Merchant Embassy. A boat can be pulled up in seventeen other lands along the shore. If your ship is gone, light a signal fire on the beach or ask at the Harbour, and a pilot takes you home for gold.</li>
        <li><strong>The chains.</strong> The land lies in pieces, and 42 chains hold them together. They are drawn as links on the map. A chain is a road like any other, but the <strong>wind</strong> has a word in it, and the wind turns every hour and a half (or goes on). With the wind behind you the way over a chain is a quarter shorter, with the wind in your face a quarter longer. While it blows across the chain nobody can walk: the chain is dotted red on the map, with the time until the wind turns, and if you set out all the same, you hold on to something and wait. Nobody waits for more than three winds. The map knows all this when it looks for the shortest way.</li>
        <li><strong>The edge.</strong> Beyond the outermost lands there is nothing. When the wind blows in from there, it throws up what fell off long ago: in those lands, marked 🌬️, there is twice as much to dig, cut, pick and fish until it turns.</li>
        <li><strong>The way inland.</strong> The Brink is level 91 and 92, the Ringwall 92 and 93, the Long Ledge 92 to 95, the North Shards and the Keel 93 to 96, the Middle Links and the Loose Stones 94 to 98, the Falls 96 to 98, the Last Links 96 to 100. Behind the last chain, at level 100, stands <strong>the Last Titan</strong>, who holds the world together and has had enough of it. It knows all seven tricks of the giants. Come with eight heroes or more. Seven villages have a hearth and a trade post.</li>
        <li><strong>What you find there.</strong> The materials of the Worldsteel tier, for gear of item level 90, the highest there is: they lie nowhere else. Every kind of giant has a piece of its own, every part of the land has one, the lords drop the best of them, and the Last Titan keeps six.</li>
        <li><strong>The board in Brink</strong> pays for giants and for lords, other ones every day, and for walking over the chains: that one needs no party.</li>
        <li><strong>Other players.</strong> The land belongs to nobody, so any hero may attack another there. Guilds cannot besiege its lands.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🚢 A galleon for the guild</h2>
      <ul>
        <li><strong>One ship for all of you.</strong> A guild can have one <strong>Galleon</strong>: 32 guns, 20,000 pieces of cargo, and room for eight heroes. Its hull takes the roughest water with almost any planks. An officer or the leader with Sailing 80 and the shipwright's licence lays its keel at any Shipyard. The 600,000 gold come from the treasury of the guild.</li>
        <li><strong>Everybody builds.</strong> 1,400 planks, 420 fittings, 450 sails, five gems and 80 herbs: every member can bring materials to that Shipyard, in as many trips as they like. When the last piece is there, the work takes four days.</li>
        <li><strong>The helm.</strong> Whoever has the helm chooses the way and gives the orders. Another officer, or the leader, can take it over when they stand in the same place as the ship, or from anywhere while the captain is not aboard. Members of the guild may always come aboard, and nobody else. It does not count towards your own three ships.</li>
        <li><strong>The cargo.</strong> In every harbour any member can carry what is in the hold into the <strong>store of the guild</strong>. Repairs are paid by whoever has them done.</li>
        <li><strong>If somebody leaves.</strong> Whoever leaves the guild leaves the helm, and it goes to the leader. If the guild is dissolved, the ship stays with whoever has the helm. Only the leader can have it broken up, and half of its materials go into the store.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🌀 The Leviathan</h2>
      <ul>
        <li><strong>What it is.</strong> The biggest thing in the sea. It comes up in one water at the edge of the world, <strong>the Maw</strong>, before the south-west coast of Worldsend, every six hours, and stays for two. World chat says so when it does, and the Ship tab of a ship that can sail there shows how much of it is left and which ships fight it.</li>
        <li><strong>One body for all.</strong> Every ship has its own battle with it, by the usual rules (see Battles at sea), but all of them wound the same beast. No ship can kill it alone. If you have to leave, or are towed away, the wounds stay, and you can come back. When it dives, it heals.</li>
        <li><strong>The Maw opens</strong> 🌀. The Leviathan says when it is about to. Whoever is two steps away or more is only drawn one step closer. Whoever is nearer goes in and comes out between two teeth, and that costs a third of the hull. So keep away from it, and pull away in time.</li>
        <li><strong>What it leaves.</strong> When it dies, every ship that has wounded it gets a share, also one that is no longer there: a tenth of its health is enough for a full one. That is a hold full of the best materials there are, and for everybody aboard the chance of one of the five pieces of the Maw.</li>
        <li><strong>Without orders</strong> the mates turn round. It takes somebody who is awake.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🧭 Travel</h2>
      <ul>
        <li>Travel has two scales. The world is made of <strong>lands</strong>. The home continent holds levels 1 to 40: quiet around the capitals, harder toward the crater in the middle and toward the coasts. The islands and continents across the sea go on from there, up to level 100. Each land looks like what lives there: a volcano means fire monsters, so dress for it. Each land holds one or more <strong>places</strong>. The map is big: drag it to look around, zoom with ＋/－, the mouse wheel or two fingers, and press Whole map to see everything.</li>
        <li>Most lands have two places; the smaller ones, <strong>provinces</strong>, have one place with three monsters and a warlord boss. Every province starts in the <strong>realm</strong> of the land next to it.</li>
        <li>A <strong>realm</strong> is all the lands one ruler holds. The World map draws a realm inside one coloured border with its name, and lists every realm and how many lands it has under the map. When a guild takes lands, they form that guild's realm.</li>
        <li><strong>Inside a land</strong> you walk area to area on its region map: open an area and press Walk here, and you follow the shortest path there, stop after stop, without clicking each one; or plan your own route through the places you choose. Each step takes about 1 to 6 minutes. Lands are hidden at first: you only know the places you have been and the paths out of where you stand.</li>
        <li><strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). Close to a capital a long road takes <strong>about 10 minutes on foot</strong>, between the other lands 45 to 90, and only a few minutes on a good horse or, up to level {POST_LEVEL}, with the crown's post (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land's first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.</li>
        <li><strong>Rivers</strong> run along the borders of all kingdoms and around the crater. A road across one goes over a bridge, through a ford or straight through the water. Every border has <strong>one main bridge</strong>, drawn on the map with its name: it costs no extra time. A <strong>ford</strong> takes 20 minutes more on foot, and <strong>straight through the water</strong> takes an hour more. A horse makes that shorter too. The shortest way chooses the bridge when it is worth the way round, and the card of a land says which rivers you cross.</li>
        <li>The map <strong>reveals itself</strong>: lands you have visited are drawn in full, their neighbours show as unexplored outlines (?), the rest is fog.</li>
        <li><strong>Road ambushes:</strong> each long road has a 30% chance that a monster from one of its two lands jumps you on the way (horse Barding lowers it by 10% per level). Win or flee and you ride on; lose and you limp back to where you set out from. Those who fit your level come first. Below level 20 nobody waits for you who is more than 3 levels above you.</li>
        <li>Lands are sealed from each other: no path leads from one land into another, so the World map is the only way across. On the map, the small marks next to a land are its places (filled once found, hollow while unexplored, a house for a city).</li>
        <li>Every land has a <strong>ruler</strong>, shown by a banner on the World map (⚑ a faction, ☠ a boss). Tap a land to see who holds it. A boss ruler has a seat in one of the land's places, where you can challenge them like any boss. Guilds can take lands in sieges (⚔ on the map marks a guild-held land; see Guilds).</li>
        <li>The World map is big: drag or scroll it to explore, and press ⌂ Where am I to find your land again. Further lands are more dangerous. One more is drawn on the map, but no road leads there yet: the Unmapped North inside the Heartstone Crater.</li>
        <li>Each place shows a level: below it, monsters there will be much stronger than you, but nothing stops you going. You can close the game while you travel; you arrive anyway. Skill tree bonuses to travel speed shorten long roads too, down to at least 1 minute.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🐎 Horses</h2>
      <ul>
        <li><strong>Horses</strong> (Stables in every city, worn in the Mount slot) make all travel faster: city walks, paths and long roads. A horse's bonus is real speed: <strong>+400%</strong> means five times as fast, so a journey takes a fifth of the time. Hill Pony (level 5) +75%, Vale Cob (12) +150%, Fen Courser (20) +250%, Thornbred Charger (30) +400%. On the <strong>long roads between lands</strong> a horse counts <strong>five times</strong> its bonus: a road takes about 6 to 13 minutes on a Hill Pony, 3.5 to 7 on a Vale Cob, 2 to 4.5 on a Fen Courser and 1.5 to 3 on a Thornbred. This stacks with skill tree travel bonuses; long roads still take at least 1 minute and paths at least 10 seconds.</li>
        <li><strong>The crown's post</strong> carries you for free up to level {POST_LEVEL}. Once you serve one of the kingdoms or Ashcross, it takes you along the long roads as fast as a Hill Pony, until you ride a horse of your own. It is no caravan: with more than {TRADE_LOAD} units of trade goods you walk. From level {POST_LEVEL + 1} on you need your own horse, so put some gold aside in time.</li>
        <li><strong>Horse training</strong>: Hobb at the Stables trains the horse in your Mount slot. <strong>Gait</strong> (+10% travel speed per level, 10 levels), <strong>Saddlebags</strong> (+2 bag slots and +200 resource capacity, 5 levels) and <strong>Barding</strong> (10% fewer road ambushes per level, 5 levels). Each level costs more; training stays with that horse when you sell or trade it. On long roads Gait counts five times too (+50% per level).</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🕳️ Dungeons</h2>
      <ul>
        <li><strong>{game.dungeons.length || 60} dungeons</strong> lie scattered over the world, about one land in nine, in every kingdom and on every continent: crypts, abandoned mines, imperial ruins, sea caves, warrens, old forges and ice caves. Hearthmoor Isle has one too, under the Old Quarry Road. On the map a dungeon is a dark marker in its land; its way in opens from that land's hunting place, a minute's walk.</li>
        <li><strong>Floors</strong>: a dungeon goes down 3 floors in the lowest lands and up to 7 in the highest. Each floor is a place of its own, with three kinds of monsters and one <strong>guardian</strong>. Fights, Auto-Battle, parties, Call for help and Join fight work as they do above ground.</li>
        <li><strong>The stair down</strong> to the next floor is barred until <em>you</em> have beaten the guardian of the floor you stand on. Once is enough: after that the stair stays open to you for good, and the dungeon's panel opens on the deepest floor you have reached. In a party, every hero who was in the winning fight gets the stair.</li>
        <li><strong>Deeper is harder</strong>: every floor is two levels above the one before it, and on top of that its monsters have 8% more health and 4% more attack per floor than the same monster would have outside. The last guardian has a fifth more health again. Guardians are bosses: two health bars, manual fights only, and they come back 30 minutes after you beat them.</li>
        <li><strong>Deeper pays better</strong>: everything in a dungeon gives <strong>+10% XP and gold per floor</strong> (floor 1 +10%, floor 5 +50%, floor 7 +70%) and drops its loot that much more often. Floors also carry a few pieces from places up to four levels higher than the floor itself.</li>
        <li><strong>Chests</strong>: the first time you beat a floor's guardian you open its chest: gold (the guardian's level x 60, plus half of that again per floor) and the best piece that floor can drop. The chest of the last floor holds the dungeon's <strong>relic</strong>, a named ring, necklace or artifact that drops nowhere else; after that first win the last guardian may drop it again like any of its other loot.</li>
        <li><strong>Defeat</strong>: lose a fight in a dungeon and you are carried back up to its entrance (with the usual loss of a tenth of your gold), and any Auto-Battle down there stops. The stairs you opened stay open.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>⚖ Villages and trade</h2>
      <ul>
        <li><strong>Villages</strong>: about one land in three has a hamlet, a village or a market town, a minute and a half's walk from the land's way in, marked 🏡 or 🏘 on the map. Each has a <strong>trade post</strong> and a <strong>Bounty board</strong>. Every city has a <strong>Market</strong> in its market square, which deals in more goods than any village.</li>
        <li><strong>Guild holdings</strong> trade too (v0.30.1): every guild Village, Watchtower and Castle has a trade post in its own place (a tower's is a small one; a village or castle from level 5 is a market town), and every guild City has a Market beside its gate from the day it is founded. Their goods follow the land's terrain. Anyone may trade there; buying at a guild city's Market pays its shop tax to the guild.</li>
        <li><strong>Local prices</strong>: each place <em>makes</em> some kinds of goods and is <em>short of</em> others, depending on its land (coasts make fish and salt and want timber, mining hills want food, deserts trade spices and glass and want drink). What a place makes is about half price there; what it lacks sells for about 1.6 times as much. Each kingdom also has its own cheap and dear goods.</li>
        <li><strong>Goods</strong>: ores, metals, gems, timber, hides, herbs, food, and 16 bulk goods made for trade (grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk). Everything goes into your Resource Bag. A post deals in goods near its land's level: a small hamlet in about 8, a market town in about 20.</li>
        <li><strong>The spread</strong>: a post sells 12% above its price and buys 12% below it (registered merchants get a narrower margin, see below), so buying and selling in the same place always loses gold. It never sells for less than 1.1 times what the Junk Dealer pays. Profit comes only from carrying goods to where they are wanted.</li>
        <li><strong>Glut and scarcity</strong>: selling many of one good to one post lowers its price there, and buying many raises it (the board says <em>glutted</em> or <em>scarce</em>). The effect fades by half every 3 hours. Every deal is counted <strong>piece by piece</strong>, so one big load costs and brings what the same pieces would one at a time. A post that has had enough of a good goes on buying it, but for no more than the Junk Dealer pays: big loads sell best spread over several towns.</li>
        <li><strong>How many</strong>: type any amount in the box beside a good (or tap 1, 10 or 100), then Buy or Sell. <strong>Max</strong> buys as many as your gold and your Resource Bag allow, counting the price that climbs as you buy; <strong>Sell all</strong> sells every one you carry. The Grocer has the same box and a <strong>Max</strong> button, and the Junk Dealer lets you pick any amount of each material or all of it.</li>
        <li><strong>The Price ledger</strong> (a tab of every trade post) remembers the prices at every post you have stood at and when you saw them, and shows the best offer you have seen for each good you carry. Prices move, so old notes can be wrong.</li>
        <li><strong>World events</strong>: droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits, royal taxes and more (46 kinds). Each strikes one trade post, a whole land or a whole kingdom for some hours to a few days and makes some kinds of goods dearer or cheaper there; several events add up, but never past three times or below 0.4 times the price. About twenty are going on at any time.</li>
        <li><strong>Kingdom prices</strong> drift a little every 6 hours, always pulled back towards each crown's usual level (from 0.75 to 1.35 times the middle price).</li>
        <li><strong>World news</strong> (📰 on the world map, or a tab of any trade post) lists every event, where it is, how it moves prices and when it ends, and each kingdom's dearest and cheapest goods. Lands with an event show its sign on the map, and a post marks goods that events made dearer (▲) or cheaper (▼). Kingdom-wide events are also announced in the System channel.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🏛 Merchant Embassies</h2>
      <ul>
        <li><strong>Where</strong>: every kingdom's capital, Ashcross, the six kingdom ports and the three continent ports (Varrow Landing, Dustwater, Last Wharf) have a Merchant Embassy in the market district.</li>
        <li><strong>Registering</strong> costs 2,000 gold and needs level 10. You become a <strong>Peddler</strong> of the merchants' league.</li>
        <li><strong>Ranks</strong> grow with your trade volume: every gold you pay or take at a trade post and every contract you deliver counts. Peddler (on registering), Trader (25,000), Merchant (150,000), Master Merchant (750,000), Merchant Prince (4,000,000). Each rank takes one point off the post's margin: 11% for a Peddler down to 7% for a Merchant Prince, instead of 12%.</li>
        <li><strong>Pack beasts</strong> are sold only at an Embassy and worn in the Mount slot instead of a horse. They add to your Resource Bag but make every road slower: the Pack Mule (Peddler, level 10, 4,000 gold) carries 4,000 units more and is 15% slower. Bigger wagons are not on sale until the trade posts can take loads of their size. If you own an Ox Cart (+10,000, 25% slower), a Covered Wagon (+25,000, 40% slower) or a Merchant Caravan (+60,000, 60% slower), it stays yours and drives as before.</li>
        <li><strong>Hauling</strong>: with more than 200 units of trade goods (the 16 bulk goods) in your Resource Bag you cannot start Auto-Battle or enter a dungeon, and you earn 20% less XP from fights. Sell down to fight freely again.</li>
        <li><strong>Delivery contracts</strong>: each day the Embassy offers a merchant three contracts: a load of one trade good to a village or town near your level. Take one at a time and deliver it within 48 hours at that place's trade post (press Deliver). A contract pays about 1.3 times the goods' price there, well over what they would sell for, and counts towards your rank. You can give one up at any time.</li>
              <li><strong>Escorts</strong>: a merchant can hire guards at any Embassy, 25 gold × your level an hour, for up to 6 hours. While they ride with you, bandits find you half as often, and bandits or robbers who beat you carry off half as much.</li>
      </ul>
    </section>

    <section data-tab="world" class:off={tab !== 'world'}>
      <h2>🗡 Roads and rivals</h2>
      <ul>
        <li><strong>Bandits</strong>: a hero hauling trade goods (more than 200 units) has a 25% chance on every long road of meeting bandits, a highwayman, raider or cutthroat near their level, on top of the usual ambushes.</li>
        <li><strong>Plunder</strong>: beaten on the road while hauling, you lose a fifth of every trade good you carry (a tenth with an escort).</li>
        <li><strong>Robbing caravans</strong>: any hero may fall on a hero hauling trade goods (🐂 caravan in Heroes here) anywhere outside cities, villages and other safe places, whatever side they serve, but not a guildmate and not a hero far below their own level. Win and you take a quarter of every trade good they carry (an eighth if they ride with an escort), as much as your Resource Bag holds; the rest is left on the road. Lose and you get nothing.</li>
        <li><strong>Wanted</strong>: robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours (more robberies add up, to 24 at most), a bounty of 50 gold × their level goes on their head, and the System channel says so. Anyone may attack a Wanted hero anywhere outside safe places, even on their own side, and beat them to claim the bounty. City guards turn a Wanted hero away: no road or walk leads into a city until the mark runs out. In the neutral lands (Ashcross's lands and the continents across the sea) robbery is no crime.</li>
        <li><strong>Caravan tolls</strong>: a guild that holds lands can set a toll of 0 to 10% (Guild tab, Treasury; leader and officers). Heroes from outside the guild who carry trade goods into its lands pay that share of the goods' value in gold, and it goes to the guild treasury.</li>
</ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>📦 The Resource Bag</h2>
      <ul>
        <li>Materials never go in your item bag. Ore, logs, herbs, hides, rags, gems, ingots, planks, leather, cloth, cut gems and essence are kept in the <strong>Resource Bag</strong> (Hero tab, Materials), counted in units: 50 Copper Ore take 50 units.</li>
        <li><strong>Its size</strong> = 3,000 + 30 per point of Strength + 10 per point of Vitality + your worn backpack + your mount. Strength and Vitality count as shown on the Hero tab, gear included. The panel shows where your room comes from.</li>
        <li><strong>Backpacks</strong> carry two numbers: bag slots and resource capacity, 200 units per bag slot. A Rope Satchel (4 slots) adds 800, a Buckled Haversack (12) adds 2,400, a Thornhide Trekker's Pack (30) adds 6,000. Quality and Smith upgrades raise both numbers together. The table of every backpack is under Tables &amp; numbers.</li>
        <li><strong>Mounts</strong> carry 100 units per saddlebag slot: Hill Pony +900, Vale Cob +1,500, Fen Courser +2,200, Thornbred Charger +3,300. Every Saddlebags training level adds 200 more (and 2 bag slots).</li>
        <li><strong>What fills it:</strong> gathering, what monsters leave (hides, rags, essence, ore, gems, herbs), dismantled gear, materials you craft, goods a guild officer hands you, and half the goods of a building you raid.</li>
        <li><strong>When it is full:</strong> gathering stops, material drops from monsters are lost, and dismantling, Junk Dealer material lots and guild hand-outs are refused until there is room. Taking off a backpack never deletes anything: you keep what you hold and simply cannot add more.</li>
        <li><strong>Making room:</strong> craft with it, sell materials to the Junk Dealer (each has a fixed price), or give them to your guild's storehouse. Other heroes buy them too: the auction house has a <strong>Materials</strong> side (see Cities, The auction house). Materials cannot be traded hand to hand.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>⛏ Gathering</h2>
      <ul>
        <li><strong>Where:</strong> every land has gathering areas: ⛏ mines (ore, and gems now and then), 🌲 timberwoods (logs) and 🌿 herb glades (herbs). Most lands have two of the three; Hearthmoor Vale has all three. They are areas on the land's region map, a short walk from where the road arrives. Every capital has iron, oak and bloodmoss two minutes from its gate. The Item database lists the places for each material, the nearest one you may enter first, and takes you there.</li>
        <li><strong>Tier:</strong> a place gives materials of its land's tier: Copper in lands of level 1-4, Iron (5-9), Silver (10-14), Blackiron (15-19), Starsilver (20-24), Emberite (25-29), Thornheart (30-34), and so on, a new tier every five levels up to Vaelsteel (70). Godmarrow's tier (item level 75) lies on Whalefall and nowhere else. Gloomsilver's (item level 80) lies on the Sunless Coast. The highest, Worldsteel (90), lies at Worldsend. A floor guardian of level 65 or more in a dungeon also lies on a hoard of one raw material of Vaelsteel's tier. You find it when you beat it.</li>
        <li><strong>Tools:</strong> a pickaxe for mines, a woodaxe for timber, a sickle for herbs, in all 18 tiers. A tool only works while worn in its own slot (Hero tab, Tools row); worn tools take no bag room, and you cannot swap them while you are gathering. Tools from Iron up need the matching skill (5, 10, 20 and so on up to 100) and Strength (pickaxe 6 per tier above the first, woodaxe 5) or Agility (sickle 5). The Toolmaker sells Copper and Iron; the rest are made at the General Workshop.</li>
        <li><strong>Chance to find something on a try:</strong> 30% with a bare hand's worth of luck, +25% for holding any tool of the right kind, +20% for each tier the tool is above the place (−20% for each tier below), +0.4% per level of the skill. Never below 5% or above 97%. So bare hands at a Copper place find something 10% of the time, a same-tier tool 55%, one tier better 75%, two tiers better 95%.</li>
        <li><strong>Time for a try:</strong> (20 seconds + 5 per tier of the place) ÷ (1 + 2% per level of the skill + 10% per tier of the tool), never under 4 seconds. A Copper place takes 25 s with bare hands and no skill; with a Copper tool and skill 10 it takes 19.2 s; with skill 50 and a Blackiron tool, 10.4 s.</li>
        <li><strong>Haul on a find:</strong> 1 unit, plus up to 1 more for each tier your tool is above the place, plus 1 once your skill is 25 levels above the tier's need (25 for Copper, 45 for Blackiron, 75 for Thornheart, 100 for Sunbrass; the tiers above ask for more than anybody can learn), plus a 12% chance per tool tier of one more. In a mine each find also has a 15% chance (+1% per pickaxe tier) of a gem of the same tier.</li>
        <li><strong>So tools count three times:</strong> a better chance, faster tries and bigger hauls. Skill counts three times too: chance, speed and the extra unit.</li>
        <li><strong>Skill:</strong> Mining, Woodcutting and Herbalism grow as you gather: 4 XP per tier on a find, 1 XP on a miss. A place only teaches in full up to a point: Copper until skill 15, Iron until 20, Silver until 30, Emberite until 60, Thornheart until 70, Duskiron until 80, Skyforge until 90; past that every try there gives 1 XP, so move on to richer ground to keep learning. Places from Kingsgold on always teach in full. Level L needs 5 × L × L XP in all (level 10: 500, level 25: 3,125, level 50: 12,500, level 100: 50,000). Every herb you gather also teaches a little Alchemy. Hides are not gathered: beasts leave them, more often with Skinning and a skinning knife.</li>
        <li><strong>The panel</strong> at a gathering area shows your own numbers for that place: chance, seconds per try with the skill and tool bonuses, the average haul and about how much you will bring home in an hour.</li>
        <li><strong>Gather</strong> makes one try. <strong>×10</strong> and <strong>×50</strong> queue that many. All of them need you to stand in the area, with at least 1 HP, not on Auto-Battle and with room in the Resource Bag.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🛠 How tools work</h2>
      <ul>
        <li><strong>Tier</strong> sets what a tool does: in gathering, +10% speed and a 12% chance of one more unit per tier (and better odds in places of its tier); in a workshop, 4% gold back and a 3% chance of one extra material or brew per tier, plus +4% crafting quality per tier.</li>
        <li><strong>Quality</strong> sets the tool's <strong>power</strong>: Crude ×0.85, Normal ×1, Fine ×1.1, Superior ×1.2, Masterwork ×1.3. <strong>Smith upgrades</strong> add +2% power a level up to +10 and +1% a level after that, with no cap. Power multiplies everything the tier gives, so a Masterwork tool works like one a tier higher.</li>
        <li><strong>Rarity</strong> gives a tool <strong>work lines</strong>, never combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Junk and Common tools have none.</li>
        <li><strong>Work lines:</strong> Work speed (faster gathering and crafting), Yield (one more unit or piece), Finesse (gems and the next tier's material when gathering, better quality when crafting), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools only: the materials of a piece are kept) and Learning (more experience in the tool's profession).</li>
        <li><strong>Shape and handle</strong>: a crafted tool comes in four shapes. A Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector's Hammer finds more gems. The wood of its handle gives one to three work lines, like a temper does for a weapon. Power makes the plus of a shape stronger; what a shape takes stays the same.</li>
        <li><strong>Rings, necklaces and artifacts</strong> can roll small Work speed, Yield and Learning lines that help every profession at once.</li>
        <li><strong>Work enchantments:</strong> tools can be enchanted at the Enhancement Center, with work lines only (never combat ones). A line for the tool's own profession is the strongest; a line for every gathering or every crafting profession works at 60%, and one for every profession at 40%, but those help from any tool or jewelry you wear. Rings, necklaces and artifacts can take the wide work lines too, instead of combat ones. A tool enchants as an item of its tier's level.</li>
        <li>Each profession has its own tool slot, Cooking too: the <strong>Chef's Pot</strong>, forged by smiths and sold beside the smithing hammers.</li>
        <li><strong>Where better tools come from:</strong> every tool a smith or carpenter makes has extra chances to come out a rarity higher (12%, plus 1% for each profession level above the recipe, up to 45%; each further step is a bit less likely). Gatherers now and then find a forgotten tool, at least Uncommon, and a dungeon guardian's chest often holds one, better on deeper floors. Found tools can be of any profession: sell the ones you don't need at the auction house.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🧾 Orders of the town</h2>
      <ul>
        <li>Walk into any city workshop, the Herb Garden included, and its craftsman has <strong>two orders</strong> for you: two swords, a dozen planks, six healing draughts. They ask only for what your own skill can make, mostly in the craft you are best at.</li>
        <li><strong>The pay</strong> is a quarter more than the Junk Dealer would give for the goods, and on top of it as much as 24 ordinary fights of that tier's level bring for plain work, 36 for a better piece and 54 for special work. You also get experience in the craft.</li>
        <li><strong>Special work</strong> comes from the rank Known on: a piece with one certain temper, of a higher rarity, or of Fine quality or better. An alchemist gets one very large order instead.</li>
        <li><strong>What they take:</strong> pieces made by hand, by you or by another player. For somebody else's work you get the gold, but it teaches you nothing. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.</li>
        <li><strong>Make it</strong> on an order opens the pattern in the same workshop, with the temper, the rarity and the number already picked. The Quests tab lists all your orders and leads you back to the right workshop.</li>
        <li><strong>Time:</strong> an order waits until the end of the day after you got it (Kyiv time). A filled one is replaced the next day. Every city and every workshop has orders of its own.</li>
      </ul>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Rank</th><th>Orders filled in all</th><th>Orders a day</th><th>Pay on top of the goods</th></tr></thead>
          <tbody>
            {#each RANKS as r, i (i)}<tr><th>{r.name}</th><td>{r.at}</td><td>{6 + i}</td><td>{i ? `+${10 * i}%` : '-'}</td></tr>{/each}
          </tbody>
        </table>
      </div>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>📜 Specialist Charters</h2>
      <ul>
        <li>Every gathering and crafting profession has a <strong>Specialist Charter</strong>: three branches of 4 perks (<strong>Mastery</strong> for your own work, <strong>Guild service</strong> for sieges and cities, <strong>Workshop</strong> for helping your guild) and two <strong>capstones</strong>, of which you hold one. You may hold any number of charters.</li>
        <li><strong>Unlock</strong> a charter at your side's <strong>Royal Court</strong>: profession level 50, 200,000 gold for the first charter and 400,000 more for each further one, 1,500 Royal Reputation for each charter you would then hold (1,500 for the first, 3,000 for the second...), and the <strong>Master's Trial</strong>: Smithing, Woodworking, Leatherworking, Tailoring, Gemcutting and Enchanting ask one exceptional (superior or better) piece of the Thornheart tier or better that you made yourself; the others ask 200 to 500 of their materials, Thornheart or better.</li>
        <li><strong>Raise perks</strong> at that profession's Master in any city, one rank at a time up to 10. Rank <em>r</em> needs profession level 45 + 5<em>r</em>, gold (1,000 for rank 1, about 1.55 times more each rank), charter relics (ranks 1-3 Guild Ciphers, 4-7 Master's Seals, 8-10 Founders' Codex) and 5<em>r</em> of the profession's materials, from the Emberite tier up to Heartstone. Each perk needs the one before it in its branch at rank 1 or more.</li>
        <li><strong>Capstones</strong> need the last perk of their branch, profession level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders' Codex. Swapping to the other later costs 50,000 gold.</li>
        <li>Charter perks add to the same bonuses as the Masters' lessons, so the Masters' and workshops' windows show them in their numbers. Gear you craft now carries your name.</li>
        <li><strong>Guild service</strong> perks work for the whole guild: for each perk the guild's best specialist counts, and perks of different professions that do the same thing add up. They make siege repairs and assault strikes stronger, the garrisons of lands the guild holds bigger, the guild's heroes and settlement soldiers tougher in the battle for the land, enemy companies weaker, guild city projects cheaper and quicker, and guild mines, sawmills, gardens and fishing huts richer.</li>
        <li>Guild capstones: <strong>Breaker of Gates</strong> (your assault strikes hit twice as hard), <strong>Collapse</strong> (your first assault strike of a siege also tears down 10% of the garrison), <strong>Rune of Thorns</strong> (attackers of your guild's walls take back 5% of the damage they deal), <strong>Outriders</strong> (your guild's away heroes fight the battle for the land with +15% HP), <strong>Wildfire</strong>, <strong>Trebuchet</strong>, <strong>Bastion Crystal</strong>, <strong>Lifeline</strong>, <strong>Rally</strong>, <strong>Beast Pit</strong>, <strong>Landing Party</strong>, <strong>Victory Feast</strong> and <strong>Raised Overnight</strong>.</li>
        <li><strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies; those still standing when it ends go back to the armoury. The siege panel shows when the walls are burning, when the Bastion Crystal holds and when a trebuchet has struck.</li>
        <li><strong>Guild orders</strong>: on the Treasury page of the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession's charter fills them by parcel to the post where the order was posted, and is paid for each piece. Their own work also teaches them the craft, each piece once. For somebody else's work there is only the gold.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🎣 Fishing and ingredients</h2>
      <ul>
        <li><strong>Fishing</strong> (v0.21.7) is the fifth gathering trade. About half the lands have a 🎣 fishing spot by the water: a <strong>shore</strong> on coasts and on many lands across the sea, a <strong>lake</strong> or <strong>river</strong> inland, <strong>fen pools</strong> in fens and <strong>ice holes</strong> on the ice. Hearthmoor Vale has a shore. Fishing works exactly like the other gathering (chance, time, haul, ×10, ×50 and Auto-Gather, skill up to 100), with a <strong>fishing rod</strong> worn in its own tool slot. The Toolmaker sells Copper and Iron; better rods are made at the General Workshop with Woodworking (planks and leather).</li>
        <li><strong>The catch</strong> depends on the water and the tier: sea fish, shellfish, roe and kelp on shores; lake and river fish and crayfish inland; eels and loaches in fens; cold-water fish under the ice. Fish come three times as often as the rest. Now and then a gem comes up on the hook (2% a find).</li>
        <li><strong>Ingredients</strong> are a new kind of material (they go in the Resource Bag) for <strong>Cooking</strong>. They come from six places: <strong>fishing</strong>; <strong>beasts</strong>, which leave meat 30% of the time (+0.2% per Skinning level) and sometimes fat, bones, eggs, honeycomb or a venom gland (people, the dead, spirits and constructs leave none); <strong>herb glades</strong> (culinary herbs, spices and berries, 12% a find); <strong>timberwoods</strong> (nuts, mushrooms, fruit, sap and honey, 12% a find); <strong>mines</strong> (salt, 6% a find); and the <strong>Grocer</strong> in every city's market, who sells grain, vegetables, milk, eggs and cheese (up to the Silver tier in Hearthmoor, Thornheart in the kingdoms, Duskiron to Heartstone in the ports across the sea) and gives well water for nothing.</li>
        <li><strong>Every ingredient carries numbers</strong> that Cooking will use: eight virtues (Hearty, Vigor, Bright, Fiery, Stony, Keen, Swift, Lucky) that decide a dish's bonus, and six tastes (savory, sweet, sour, bitter, spicy, salty) that decide how well things go together. The Item database shows where each one comes from.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🍲 Cooking</h2>
      <ul>
        <li><strong>Where:</strong> anywhere. Open the Cooking &amp; camp window (🍲 in the menu, or key K) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city's craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. A pot takes 6 seconds plus 2 per tier (a Chef's pot's Speed shortens it) and cooks while you do other things; the status line shows it, and Stop keeps the pots already done. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).</li>
        <li><strong>No recipes:</strong> put 2 to 6 different ingredients in the pot (up to 5 of each) and pick a method: boil, stew, roast, fry, bake, raw or brew. The window shows a known dish before you cook; a pot nobody has cooked yet shows only its main virtue and a strength range. The same pot and method always make the same dish, so good pots can be shared; the first hero to cook a pot discovers it (and learns five times as much Cooking from that first pot), and the Kitchen lists the latest discoveries. The Master Cook gives one tasting tip a day in any city's Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them.</li>
        <li><strong>What decides the dish:</strong> the virtues of what goes in (bent by the method: a stew is heartier, a roast fierier, a brew brighter) give the main bonus and a half-size second one. The tastes decide the harmony: salty with savory, sweet with sour or spice go together; fish with sweet, or too much bitter, do not. Strength = average tier (1 for Copper, 10 for Heartstone) × (0.6 + 0.4 × harmony) × focus × a little more for a fuller pot. (Tiers count in steps here, see "Per tier" under Gear.) A pot whose virtues are all over the place makes a bland dish with a small regeneration bonus.</li>
        <li><strong>Bonuses</strong> per point of strength: Hearty +0.6% max health, Fiery +0.6% attack, Stony +0.8% armor, Bright +0.8% max mana, Keen +0.2% crit, Swift +0.15% dodge, Vigor +0.05% health a turn, Lucky +1% gold. A Copper stew gives about +1%, a Heartstone pie about +7% health and +3% attack.</li>
        <li><strong>Methods need things:</strong> boiling and stewing need water or milk (see Water below), baking needs grain, a brew needs water, milk, sap or honey and makes a drink.</li>
        <li><strong>Water</strong> is free and comes from many places. The cooking window shows <strong>💧 Water here</strong> with what you can draw where you stand and a Draw button:
          <ul>
            <li><strong>Well Water</strong> (Copper, Vigor): any city's well, or the Grocer.</li>
            <li><strong>River Water</strong> (Copper, Vigor and Swift): a fishing spot on a river or lake.</li>
            <li><strong>Sea Water</strong> (Copper, Stony, salty): a fishing spot on the sea or coast.</li>
            <li><strong>Marsh Water</strong> (Copper, Hearty, bitter): a fishing spot in a marsh.</li>
            <li><strong>Glacier Melt</strong> (Iron, Keen): a fishing spot on ice.</li>
            <li><strong>Rainwater</strong> (Iron, Bright): anywhere while it rains or storms (the sky button at the top shows the weather).</li>
            <li><strong>Snowmelt</strong> (Iron, Swift, a little sweet): anywhere while it snows or a blizzard blows.</li>
          </ul>
          Each water counts as water for boiling, stewing and brewing, and its virtue and taste go into the dish like any ingredient. Draw up to 500 a time, as much as your Resource Bag holds.</li>
        <li><strong>One extra herb</strong> can go into a pot on top of its ingredients: Frostleaf makes any meal a little stouter, Stormroot a little nimbler. How much it gives grows with the herb's tier, up to two steps above the dish. It counts as no ingredient and one is enough for the whole pot (a feast takes three).</li>
        <li><strong>Skill:</strong> Cooking decides how often a pot burns (5% when your skill meets the tier's need, more below it, less above) and how many portions a pot gives (half the ingredients you put in). Every pot teaches Cooking XP.</li>
        <li><strong>Quality:</strong> every pot comes out <strong>Plain</strong>, <strong>Good</strong> (×1.15 strength), <strong>Fine</strong> (×1.3) or <strong>Masterwork</strong> (×1.5); stronger dishes also last longer. The roll gets better with Cooking skill above the dish's tier, with a Chef's pot's Finesse, and in a city <strong>Kitchen</strong> (which also burns 25% less). The cooking window shows your chance of each before you cook. Each quality is its own line in the Larder.</li>
        <li><strong>Meals and drinks do different things.</strong> Meals help in fights: Hearty max health, Fiery attack, Stony armor, Keen crit chance, Swift dodge, Bright max mana, Vigor health regeneration a turn, Lucky gold. Drinks (brews) help work and travel: Hearty less gloom damage at night, Fiery crafting speed, Stony fewer ambushes on roads and while gathering, Keen gathering yield, Swift shorter journeys, Bright profession XP, Vigor healing outside fights, Lucky extra finds while gathering.</li>
        <li><strong>Eating:</strong> dishes go to your Larder (in the Kitchen and the Cooking &amp; camp window, 🍲). One meal and one drink work at a time, for 30 to 90 minutes depending on strength: the meal in every fight, Auto-Battle too, the drink while you gather, craft, travel and camp. Eating another replaces the one in its slot.</li>
        <li><strong>Selling food:</strong> dishes and drinks from your Larder can be sold on the auction house's Materials side (with their quality), and sent by mail in a parcel. Bought or received dishes go to your Larder.</li>
        <li><strong>Hunger and Thirst</strong> are two meters from 0 to 100 (in the Larder). Eating a dish fills both by the nourishment and water of its portion (stews, broths and brews carry the most water); a sip of water from the Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more, a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. An empty stomach or flask costs nothing.</li>
        <li><strong>Tastes that go together:</strong> salty with savory, sweet with sour, spicy with savory, spicy with sweet. Too much bitter spoils a pot, fish does not like sweet, and a pot of one taste only is dull. More different tastes help a little.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🌾 Food in the lands</h2>
      <ul>
        <li><strong>Granaries hold real food.</strong> In every land with settlements, Farms (grain, vegetables, milk, eggs), Gardens (greens and spices), Orchards (fruit, nuts, honey, sap) and Fishing Huts (the fish of the land's waters; only in lands with a fishing spot) fill the granary with ingredients of the land's tier. A unit is worth its nourishment in food, and the people eat half a food an hour each, a little of everything in store.</li>
        <li><strong>How a land eats</strong> shows on its settlements card: <strong>well fed</strong> (a day of food in store and more grown than eaten: +10 stability, a 10% stronger siege garrison, food 15% cheaper at its Grocer), <strong>fed</strong>, <strong>hungry</strong> (less than 6 hours left: garrison 15% weaker, food 15% dearer) or <strong>starving</strong> (empty and the fields can't keep up: people leave, garrison 30% weaker, food 30% dearer). A starving land is the easiest to besiege.</li>
        <li><strong>Delivering food:</strong> stand anywhere in a land with settlements and hand ingredients or cooked dishes to its granary from the settlements card. The land pays a share of their value: 150% when starving, 120% hungry, 80% fed, 50% well fed (always less than the Grocer charges). A cooked portion feeds 1.5 times its share of the pot. A full granary takes no more.</li>
        <li><strong>Supply contracts:</strong> the war board in your capital also hands out supply contracts: deliver 600 food in one front's lands within 24 hours for the same gold as a monster contract, and the same push on the war meter. Where the land has no granary, or it is full, the army takes the food for the contract (no extra gold).</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>☠ Resource sites</h2>
      <ul>
        <li><strong>Every gathering place is a resource site</strong> (v0.22.11): a mine, timberwood, herb glade or fishing spot in one of four states. The region map marks each one, and its panel says which it is.</li>
        <li><strong>☠ Wild</strong> is the default in every land that can be conquered. Monsters lair there. The land's ordinary monsters roam the site and can be hunted there like anywhere else: Fight, Auto-Battle and party fights all work, under "Roaming here".</li>
        <li><strong>Ambushes:</strong> while you gather at a wild site, something attacks about once every 10 minutes of work (less often when the monsters are far below your level, never before level 3). Gathering by hand (Gather, ×10, ×50), the run stops, you keep what you found and you fight it yourself. On ∞ Auto-Gather your hero fights on instinct with your Auto-Battle settings, loses about 30 seconds and goes back to work after a win; a defeat ends the run. The Journal counts the ambushes of a run in one line.</li>
        <li><strong>Untouched ground pays:</strong> every find at a wild site has a 25% chance of one more unit.</li>
        <li><strong>🛡 Safe</strong> sites are kept by a town: no monsters, no ambushes, no bonus. Hearthmoor Isle has four, and every other city has its own Town Mine, Timber Yard and Herb Beds (and a Wharf by the sea, a fen, the ice or a highland river) a short walk from its gate.</li>
        <li><strong>⚔ Clearing a lair:</strong> any member of the guild that holds the land, standing at a wild site, can clear it: a hard fight alone against the lair's brood (the land's garrison monster with half again its health). Win, and the site is <strong>🚩 cleared</strong> for 24 hours: no monsters, no ambushes. Then they come back, unless works are founded.</li>
        <li><strong>Founding the works:</strong> at a site your guild cleared, an officer founds the building that fits what grows there, paid from the treasury: a <strong>Mine</strong> at a mine, a <strong>Sawmill</strong> in a timberwood, a <strong>Garden</strong> in a herb glade, a <strong>Fishing Hut</strong> at a fishing spot. It is an ordinary guild building (levels, improvements, garrison, Collect, raids) that stands on the site itself. These four can no longer be raised on a free plot; ones that already stand stay.</li>
        <li><strong>At a guild's works</strong> the site is safe for everyone. Members keep the 25% bonus. Outsiders may gather there too, but a fifth of the ore, logs or herbs they find goes into the works' storage for the guild. Raiders walk to the site to raid the works.</li>
        <li><strong>If the works are torn down</strong>, or the land falls back to its old ruler, the monsters return and the site is wild again.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>∞ Auto-Gathering</h2>
      <ul>
        <li><strong>∞ Auto-Gather</strong> works at every mine, timberwood, herb glade and fishing spot. Your hero keeps making tries until you press Stop or the Resource Bag is full.</li>
        <li><strong>It runs while you are away.</strong> Close the game and come back: every try that fit in the time is worked out at once. Only the last 12 hours count, the same limit as Auto-Battle.</li>
        <li><strong>Every hour counts as it was</strong> (v0.36.1): rain and drinks help for as long as they lasted, and out in the wild the night does what it always does. When the dark takes the last of your strength, the work ends there. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. For a whole night of work, choose a town's own works or a guild's works: they are safe at any hour.</li>
        <li><strong>It gets faster as it goes:</strong> skill XP from the run counts at once, so a long session speeds up and finds more as your level rises (up to the place's teaching limit, see Gathering).</li>
        <li><strong>While it runs</strong> the panel shows a progress bar for the current try and the haul so far, and the top bar shows "Auto-gathering" from every tab. You can use the other tabs, chat and manage your bag, but you cannot walk, travel, fight or change tools without stopping first.</li>
        <li><strong>When it ends</strong> the Journal gets one line with the whole haul and how many tries found something, and the panel keeps "Last run" for that place. Stopping by hand banks every finished try first; only the try in progress is lost.</li>
        <li><strong>What to expect in an hour</strong> (the panel shows your real number): a Copper place with a Copper tool and skill 10, about 120 units; Silver with a Silver tool and skill 20, about 150; Starsilver with skill 40, about 210; Thornheart with skill 75, about 500; Vaelsteel with skill 95, about 350. The full table is under Tables &amp; numbers.</li>
        <li><strong>Getting the most out of a night:</strong> empty the Resource Bag first, wear your biggest backpack and your mount, use the best tool you can, and gather one tier below your tool when you want speed and volume rather than the newest material.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>⚒ Crafting at the bench</h2>
      <ul>
        <li><strong>Try anything</strong>: a pattern's profession level is no longer a lock. Below it, each piece fails with a chance of <strong>25% + 7% for every missing level</strong> (at most 95%). A failed material or brew is simply lost; a failed item is ruined half the time and comes out as <em>Junk</em> (crude, no bonuses) the other half. Materials and gold are spent either way. A failure still teaches a third of the XP, and a success above your level teaches half as much again. The button reads <em>Attempt</em> and the row shows the odds.</li>
        <li><strong>How many</strong>: every recipe has a quantity box. <strong>Craft</strong> starts a job for that many, and <strong>Craft max</strong> for everything your materials, gold and (for gear) free bag slots allow, however many that is. Hover a button for the total time. The job keeps running while you are away, and Stop makes the pieces already finished. The status line at the top shows the job from every tab, and a notice tells you how it came out.</li>
        <li><strong>Crafting takes time</strong>: materials 4 + 2 seconds per tier, brews and ammunition 6 + 3 per tier, items 12 + 8 per tier, made 1% faster per profession level, never under 3 seconds a piece. One job takes as many pieces as you have materials for. Everything is checked when you start; materials are used and results rolled when the job ends, also while you are away. <em>Stop</em> makes the pieces already finished and costs nothing for the rest. You stay at the bench while you work.</li>
        <li>The bench shows the job's progress bar, the piece you are on, and your <strong>profession level with its XP bar</strong>; the same bar shows while you gather. Afterwards it says how many came out, failed or were exceptional.</li>
        <li><strong>Exceptional work</strong>: at or above the asked level each piece has <strong>2% + 1% for every level above</strong> (at most 60%) to come out exceptional. Materials, brews and ammunition: double the amount. Items: at least Superior quality, and five tries at a rarity above the pattern's own.</li>
        <li><strong>Aim for a rarity</strong>: every gear recipe (weapons, armor, shields, jewelry, backpacks, belts and tools; not ammunition, materials or brews) has a <strong>Rarity</strong> picker. Left at <em>As it comes</em>, crafting works as before. Pick a rarity above the pattern's own and every piece that comes out is <strong>at least that rare</strong>, with the bonuses and the +10% stats per step that go with it, but fewer pieces come out: each step up multiplies the chance by <strong>45%</strong> (one step 45%, two 20%, three 9%, four 4%, five 2%), improved by 2% of itself for every profession level you are above the pattern, and never better than 85%. An aimed piece also <strong>costs more</strong>: the pattern's materials and fee are multiplied by 1.5 for one step up and by another 0.5 for every further step (×2, ×2.5, ×3, ×3.5, ×4), each material rounded up; the recipe row shows the raised amounts as soon as you pick a rarity. This comes on top of the fail chance for working above your skill. A piece that does not come out is an ordinary failure: the materials are spent and half the time Junk is left. A piece that does come out still rolls the usual upward steps from the aimed rarity (5% a step, 1.5% into Epic and Legendary, 8% into Mythical), so it can be <strong>rarer than you aimed</strong>; exceptional work tries five times for that. The picker shows the chance for every rarity, and the result line counts the pieces that beat the aim. Open the recipe's details (tap its name) and they follow the picker: the rarity tag, the base stats at that rarity, how many random bonuses it rolls, the comparison with what you wear and what the Junk Dealer would pay.</li>
        <li>The profession <strong>Masters</strong> sell perks for all of this (fewer failures, more exceptional work, materials kept, faster work): see Hero and build, Masters and training.</li>
        <li><strong>Crafting tools</strong>: skinning knife (hides drop more often from beasts), smithing hammer, carpenter's saw, tanner's knife, tailor's needle (folk leave rags more often), mortar and pestle, gem chisel and enchanter's rod. Worn in their own slots, each makes its trade's crafting fee cheaper (4% per tier) and sometimes (3% per tier) gives one extra resource or brew. Plain ones are sold at the <strong>Toolmaker</strong> (Pell Cooper, Shops district); better ones are made at the General Workshop.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>⚔ Shapes: one pattern, many pieces</h2>
      <p>Everything from the workshops that is worn or used can be made in <strong>several shapes</strong>: weapons, shields, armor, jewelry, tools, belts, backpacks, camp gear and arrows. The names begin with the material: a Silver Sword can be a Silver Sabre, a Silver Falchion or a Silver Broadsword, an Iron Helm can be an Iron Great Helm or an Iron Winged Helm, a Garnet Band of Might can be a Garnet Signet or a Garnet Bear Ring, an Oak Bow an Oak Longbow. You pick the shape in the forge window, right under the kind of piece you make.</p>
      <ul>
        <li><strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. Shapes of jewelry give up a fifth of the attributes for a line of their own. Shapes of tools trade one work line for another. A Flask Belt gives more uses in a fight and carries fewer of each remedy, a Double Bag has more slots and less space for resources; other belts and bags give up a fifth of both for a line. Arrows of a special shape hit a little weaker and are strong in one moment of a fight: from afar, in the first turns, against a foe whose Poise is broken. No shape is simply the best one: take the one that fits your hero.</li>
        <li><strong>What stays the same:</strong> the materials, the fee, the level, the attributes you need, the skills of a weapon and what the Junk Dealer pays.</li>
        <li><strong>Skill opens them:</strong> the plain shape is always there, the next ones open at 5, 15, 25, 40 and 55 in the trade. The skill counts, not the tier: a master can make a Copper Cutlass.</li>
        <li><strong>The plus grows with quality:</strong> a Masterwork falchion wounds deeper with critical hits than a crude one. Only attack speed is the same for all. A temper, a heart, enchantments and runes work on every shape.</li>
        <li><strong>Later:</strong> reforging keeps the shape, so an Iron Sabre becomes the sabre of the next tier. A town order for a sword takes a sabre too. The shape of a finished piece cannot be changed.</li>
        <li><strong>One shape only:</strong> masks, plumed helms, circlets, paper hats and the other special things for the head are patterns of their own.</li>
      </ul>
      <ShapeBook />
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🧪 Forms of brews and extra herbs</h2>
      <p class="small">Every brew of the alchemy bench can be made in five ways, and one more herb can go into it. A Healing Draught can be a Healing Dram, a Healing Cordial or a Healing Decoction, and a Healing Cordial with Frostleaf also protects you.</p>
      <ul>
        <li><strong>Each form gives something and takes something.</strong> Gauze, drams, drops, powder and squibs come out twice as many, but each is weaker. A Plaster or a Decoction is stronger and takes half as many materials again. The others give up a little for a second effect.</li>
        <li><strong>Skill opens them:</strong> the plain brew is always there, the others open at Alchemy 5, 15, 25 and 40.</li>
        <li><strong>The extra herb:</strong> one herb for a whole lot, whatever the brew is made of. It adds a little health or mana, attack, resistances or crit. In a flask you throw, most herbs also change the kind of damage. To brew with a herb you need the Alchemy its tier asks for.</li>
        <li><strong>In a fight</strong> two boosts of the same kind do not add up: the stronger one stays. A boost from a form or a herb lasts 3 turns, or as long as the brew's own.</li>
        <li><strong>In the pouch</strong> every form with every herb is a stack of its own. Forms are never sold in shops, and a town order takes only the plain brew.</li>
        <li><strong>In food:</strong> one herb can go into a pot too, on top of its ingredients. It adds a bonus of its own virtue and changes nothing else: the dish is the same, and the discovery too.</li>
      </ul>
      <BrewBook />
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>◆ Temper: what a piece is like</h2>
      <ul>
        <li><strong>Two materials</strong>: the <strong>body</strong> of a piece says how strong it is, that is its tier. Its <strong>temper</strong> says what it is like: a second material with a nature of its own. Any tier works with any body, so Copper and Silver stay useful at level 60.</li>
        <li><strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. A <strong>tool</strong> gets a <strong>handle</strong> of any wood, with work lines instead of fighting ones, a belt or a backpack a <strong>lining</strong> of leather. Camp gear and ammunition take none.</li>
        <li><strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece. For jewelry it is the <strong>Stone and heart</strong> tab of the Jewelry Workshop, for tools, belts and backpacks the <strong>Handle and lining</strong> tab of the General Workshop.</li>
        <li><strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces, belts and backpacks, half a unit (rounded up) for jewelry and tools. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier's metal is worth. In your own workshop there is no fee.</li>
        <li><strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, Tailoring for cloth, Gemcutting for a second stone, at the level the material's own tier asks for: 0 for Copper, 50 for Thornheart, 80 for Heartstone, 100 for Worldsteel. It teaches a little of that trade.</li>
        <li>What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do, a ring two thirds of what a necklace or an artifact does, a belt or a backpack about a third of what a chest does.</li>
        <li>A piece has one temper. A new one takes the place of the old. Dismantling gives half of the temper's material back. Auto-dismantle leaves a tempered piece alone unless you untick <strong>Tempered items</strong> in its settings.</li>
      </ul>
      <TemperTable />
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>✺ The six hearts: a piece with an element</h2>
      <p>A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield, piece of armor or jewelry and gives it an element.</p>
      <HeartTable />
      <ul>
        <li><strong>In a weapon:</strong> every blow that lands also deals a part of its damage with the element: 4% with a two-handed weapon of the first tier and 9% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for it. One blow in five also opens a state on a foe that has none, which your next skill can cash in: see Combat, Skill combos.</li>
        <li><strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 17% at the last, and 0.6% to 1.8% more damage with your own blows of that element. Small pieces give half.</li>
        <li><strong>In jewelry:</strong> a ring makes your own blows of the element 0.8% to 2.5% stronger, a necklace gives 4% to 14% resistance to it, an artifact 2% to 7% resistance and 0.4% to 1.3% more damage.</li>
        <li><strong>Weather:</strong> in its own weather a heart in a weapon deals twice as much and opens a state twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.</li>
        <li><strong>Finding them:</strong> while you gather, about one find in 40 has a heart with it (faster hands do not find more of them in an hour). A monster carries the heart of its land one time in 100, an ambusher one in 50, a boss one in 4. Meadows have none. You can also buy and sell them at the Auction House.</li>
        <li><strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop (for jewelry <strong>Stone and heart</strong> at the Jewelry Workshop), for the same fee as a temper. It asks for no skill and teaches a little Enchanting.</li>
        <li><strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. The orders of the town leave such pieces alone, and so does auto-dismantle unless you untick <strong>Items with a heart</strong>.</li>
        <li><strong>Pieces that already have one:</strong> shops never sell them, but gear from bosses and from dungeon chests has a heart one time in four. You see it in the name: <em>Iron Sword of Rime</em>.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>⚒ Reforging: a piece you love grows with you</h2>
      <p>Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop, tools at the General Workshop.</p>
      <ul>
        <li><strong>What stays:</strong> rarity, quality, bonuses, enchantments, runes, the temper, the heart, the name of the maker and the +N of the smith. Attributes and armor on it grow with the new level, most percentages stay as they are. A temper and a heart grow with the tier, as always.</li>
        <li><strong>What it becomes:</strong> a piece made after a pattern becomes the next pattern, so an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps the name and becomes as strong as a piece of the new level.</li>
        <li><strong>Price:</strong> twice the materials and twice the gold of the pattern it goes by, of the new tier. If the smith has improved the piece, you also pay what the same +N would cost more on the new tier. You can leave the +N behind and save that gold.</li>
        <li><strong>Skill:</strong> the same trade and level as for making a piece of the new tier. It teaches twice as much as making one.</li>
        <li><strong>To wear it</strong> you need the level and the attributes of the new tier. The table shows this before you pay. A worn piece has to come off first.</li>
        <li><strong>Selling:</strong> the Junk Dealer pays for a reforged piece what he paid before. Other players decide for themselves.</li>
        <li>A tool becomes the tool of its kind one tier up and its work lines grow with it. It takes the profession level of the new tool.</li>
        <li>Belts, backpacks, mounts and camp gear cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🏭 Workshops and alchemy</h2>
      <ul>
        <li>Every city has <strong>five workshops</strong> and a <strong>Herb Garden</strong>, each with its own trade:
          <ul>
            <li><strong>General Workshop</strong> (Tilda Brandt): smelts ore into ingots, saws planks, tans leather and cuts gems; makes tools; <strong>Gear</strong>: backpacks (6 to 30 slots) and belts.</li>
            <li><strong>Melee Workshop</strong> (Brann Ironhand): swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles, spiked gauntlets, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents, heavy and medium armor, every shield (spiked ones too).</li>
            <li><strong>Ranged Workshop</strong> (Ysolde Quill): bows, crossbows, guns, lutes, arrows, bolts, shot and light armor (with the light headgear of the classes).</li>
            <li><strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, quills, decks of cards, robes (bone circlets too), cloth from rags, and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.</li>
            <li><strong>Jewelry Workshop</strong> (Linnea Goldwright): rings (Might, Swiftness, Insight) and pendants (Ward, Fang, Focus) by Gemcutting, artifacts (Idol, Lens) by Enchanting. Rings and pendants take ingots and cut gems; artifacts take essence, a cut gem and planks or ingots. It also sets second stones and hearts into jewelry.</li>
            <li><strong>Herb Garden</strong> (in Hearthmoor it is Old Mag's bench, under her quests): every alchemy recipe.</li>
          </ul>
          Everything that is worn or used is made in the <strong>forge window</strong>: pick the piece, its shape, its body (the tier) and its temper, second stone, handle or lining, and see it before you make it. Materials and brews stand in a list with a Type and Tier filter. <strong>Tap a recipe's name</strong> to open everything about what it makes: tier, slot, weapon or armor type and what that type does, every stat, each requirement ticked ✓ or ✗ for your hero, a comparison with what you wear, and the Junk Dealer's price. Materials and brews open the same way. Crafted gear rolls quality and rarity like a drop. Starter tools are sold at the Toolmaker.</li>
        <li><strong>No fee:</strong> build a workshop of your own on Craftsmen's Row (see Cities, Your own workshop). It is worth it when you craft a lot.</li>
        <li><strong>Alchemy</strong> (Herb Garden, in the Workshops district): brew every salve, draught and mana potion, the Apothecary's oils, charms and flasks, and 8 brews no shop sells: Thornmend Wrap, Greater Healing Draught, Phoenix Draught, Primal Draught, Ironbark Tonic, Venom Phial, Shadowflask and Elixir of Might. Magical brews take essence. You can also <strong>transmute</strong> 3 herbs into 1 of the next tier.</li>
        <li>Every brew can be made in five <strong>forms</strong> and with one <strong>extra herb</strong>: see "Forms of brews and extra herbs" on this page.</li>
        <li>Alchemy is tied to <strong>Herbalism</strong>: every brew has a chance of an extra one, +0.5% per Herbalism level and +0.25% per Alchemy level (slower past 60%). Gathering herbs also teaches a little Alchemy. Better recipes need higher Alchemy.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🔨 Dismantling and auto-dismantle</h2>
      <ul>
        <li><strong>Dismantle</strong> (🔨, from your bag, anywhere outside a fight): take apart gear you don't need into materials for your Resource Bag: metal, wood, leather or cloth by the kind of item, gems from jewelry, essence from artifacts, of the item's tier. Bigger, rarer, better and upgraded pieces give more, and enchanted ones also give essence. Tick several items to dismantle them at once. Worn and locked items are never touched. Dismantling gives materials only: it does not raise any proficiency.</li>
        <li><strong>How much comes out</strong> grows with the tier: about a third of what it takes to make the piece. The smallest pieces of the low tiers give two raw units (ore, logs, hides or rags) instead of an ingot, a plank, leather or cloth.</li>
        <li><strong>Auto-dismantle</strong> (Hero tab, the 🔨 strip at the top of your bag): loot that matches your settings is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. <strong>Simple</strong> mode is one choice, "dismantle new drops up to" Junk, Common, Uncommon or Rare, with two optional limits (only plain items with no bonus lines; only items 5+ levels below you). <strong>Rules</strong> mode lets you write up to 12 rules, each read as a sentence ("Dismantle Uncommon or worse that are 5+ levels below me"); a rule can look at rarity, quality, slot, weapon type, armor type, item level, levels below yours, tool tier, bonus lines, gear you can't wear yet and the name. A drop goes if <em>any</em> rule matches. <strong>Never dismantle</strong> always wins: enchanted items, tempered items and items with a heart (all three kept unless you untick them), all tools if you tick <strong>Tools</strong>, a rarity and better (Epic by default), possible upgrades (gear you can wear now that beats what you wear, only of the weapon kind you fight with, only the best copy; a tool stays unless the one you work with, or a copy in your bag, is at least as good in every way), shields with Spikes, items with many bonus lines, and bonuses you pick. Locked and worn items are never touched. Tools you find while gathering or in a dungeon chest go through auto-dismantle like any drop. <strong>Your bag right now</strong> shows what your settings would take and why the rest stays, and can dismantle exactly those items at once. Every change saves at once with a short Undo; a rule you edit goes live when you press Save rule.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>🐺 What monsters leave</h2>
      <p>A monster leaves materials of its level's tier, and <strong>what</strong> depends on what it is, not on how it strikes. Its window, and the list of a place, show it before you fight.</p>
      <LeavesTable />
      <ul>
        <li><strong>How much:</strong> hides, rags, ore, herbs and logs come two at a time at Copper and four at a time from Emberite on; essence one at a time, and two from Emberite on; gems one. An ambusher leaves twice as much, a boss four or five times.</li>
        <li><strong>Skill:</strong> every level of the trade adds 0.3% to the chance and every tier of its tool (skinning knife, needle, pickaxe, sickle) 2%. Each time you take something, the trade learns: Skinning most, and essence teaches Enchanting.</li>
        <li><strong>Rags</strong> are woven into <strong>cloth</strong> at the Arcane Workshop, three into one, by Tailoring. Robes, backpacks and tents are made of cloth, bedrolls and paper hats of rags, and a robe takes its temper from cloth.</li>
        <li>Fights won while you are away count the same way.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>✧ Essence, enchanting and runes</h2>
      <ul>
        <li><strong>Magical Essence</strong> (18 tiers, from Faint Mote to Endless Essence): the undead, spirits and horrors always leave essence of their tier: 1 from a normal one, 2 from an ambusher, 5 from a boss, and twice that from Emberite on. Anything else that strikes with ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage leaves some one time in four. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.</li>
        <li>At the <strong>Arcane Workshop</strong> (Materials) you can <strong>fuse</strong> 3 essence into 1 of the next tier, or <strong>split</strong> 1 into 2 of the tier below, so you are never stuck on one tier. Wands, staves and grimoires need 1 essence of their tier. Essence also feeds enchanting, runes and some alchemy.</li>
        <li><strong>Enchanting</strong> (Enhancement Center, ✧ Enchanting tab, in any city): pick a piece of gear (weapons, armour, shields, jewellery, artifacts, belts).
          <ul>
            <li><strong>Random enchant</strong>: cheap (2 essence of the item's tier per line, plus a little gold). Rolls random stats at 50-100% of their best.</li>
            <li><strong>Targeted enchant</strong> (Enchanting 10+): you choose the stats; each rolls 75-100% of its best. Costs 6 essence, 1 cut gem of the item's tier and more gold per line.</li>
            <li><strong>Summon enchantments</strong>: scythes, totems and summoning grimoires can take summon damage, HP, armor, lifesteal and taunt plus companion damage and HP; rings, necklaces and artifacts can take summon and companion damage and HP.</li>
            <li><strong>39 lines in six groups</strong>, and what a piece can take depends on what it is. Every piece takes the seven attributes, max HP, crit, dodge, attack speed, double strike, lifesteal and each elemental resistance. On top of that:
              <strong>weapons</strong> take attack, accuracy, armor and spell penetration, critical damage, first strike and world boss damage;
              <strong>shields</strong> take armor, block, spikes, thorns, tenacity and health recovery;
              <strong>armor</strong> takes armor, tenacity, health recovery, thorns and max mana;
              <strong>rings, necklaces and artifacts</strong> take accuracy, penetration, critical damage, max mana, mana recovery, healing power, and the fortune lines: experience, gold, loot and companion power;
              <strong>belts</strong> take armor, tenacity, health and mana recovery, max mana and healing power. Higher-level items take bigger numbers. Drops can roll the new lines too.</li>
            <li><strong>14 living lines</strong> wait for their moment. <strong>Weapons</strong>: more damage with combos, to foes above 70% or under 30% health, to foes whose Poise is broken, or at night. <strong>Shields and armor</strong>: less damage taken by day, while you are badly hurt or while you are unhurt, or a shield at the start of every fight. <strong>Rings, necklaces, artifacts and belts</strong>: a stronger answer, mana for every combo, health for every kill or every broken Poise, more damage to foes that carry a state.</li>
            <li>Your <strong>Enchanting</strong> level raises every roll (+1% per level, up to double), gives a 2nd line at 25 and a 3rd at 60. A new enchant replaces the old one. Enchantments show in purple on the item and count like any other bonus.</li>
            <li><strong>Grand enchantments</strong> have a name and a power no ordinary line has. One fits on an item of rare quality or better, beside its lines. A weapon, a piece of armor and a piece of jewelry can each carry one (a shield counts as armor, a belt and an artifact as jewelry). If you wear two of the same group, only the one that needs more Enchanting works. They cost 20 essence and 6 cut gems of the item's tier and 1,500 gold per tier.</li>
            <li><strong>Disenchant</strong> gear you don't need (not worn, not locked) into essence of its tier: more for rarer and enchanted pieces.</li>
          </ul></li>
        <li><strong>Runes</strong> (Enhancement Center, ᚱ Runes tab): twenty-four runes, the whole old alphabet. Each is a letter and gives one stat (Uruz Strength, Raido Agility, Ansuz Intellect, Berkano Vitality, Thurisaz Attack, Algiz Armor, Sowilo Crit, Laguz Max HP, Hagalaz Lifesteal, Eihwaz Magic resistance, Kenaz Dexterity, Mannaz Spirit, Tiwaz Resolve, Gebo Accuracy, Isa Tenacity, Wunjo Healing power, Fehu Gold, Nauthiz less damage when you are badly hurt, Jera Health for kills, Perthro Crit damage, Ehwaz Dodge, Ingwaz Mana recovery, Othala Answers, Dagaz Combos).
          <ul>
            <li><strong>Inscribe</strong> a rank I rune of your choice for 4 Faint Motes, 1 Cut Quartz and 40 gold. Bosses sometimes leave one too.</li>
            <li><strong>Combine</strong> 3 identical loose runes (same rune, same rank) into 1 of the next rank, about 2.2× stronger, up to rank X. Rank N needs Runecrafting (N − 1) × 8 and some essence.</li>
            <li><strong>Refine</strong> any rune, set or loose, like a Smith upgrade: +10% of its value per level, no cap, each level about 1.5× dearer. Runecrafting makes refining up to 40% cheaper.</li>
            <li><strong>Sockets:</strong> junk gear has none, common and uncommon 1, rare 2, epic and better 3 (weapons, armour, shields, jewellery, artifacts, belts). Setting a rune is free; taking it out costs 10 gold per rank. If the item is sold or broken, its runes come back to your pouch.</li>
            <li><strong>Rune words:</strong> three runes in one item, in the right order from the first socket to the third, can spell an old name. The item gains the power of that word on top of what its runes give. The weakest of the three runes decides how strong it is, and some powers only wake at rank III. The same word on two items works once. Eight words are written in the Runes tab. Eight more are secrets with a riddle, and the first hero of Thornvale to spell one is named for everyone.</li>
            <li><strong>Sigils from two runes:</strong> two loose runes of rank II or better lock into one of eight Sigils that no node of the Thornweb holds.</li>
          </ul></li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>★ Grand enchantments and rune words</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Grand enchantment</th><th>Where it goes</th><th class="n">Enchanting</th><th>What it does</th></tr></thead>
          <tbody>
            {#each game.grands as g (g.id)}
              <tr><th>{g.name}</th><td>{MAGIC_ON[g.kind]}</td><td class="n">{g.need}</td><td class="w">{grandText(g).join(', ')}{#if g.grow}<br /><span class="muted">It starts with nothing and is full after {g.grow.goal} fights won while you wear it.</span>{/if}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Rune word</th><th>Where it goes</th><th>Runes, in this order</th><th>What it does at rank III</th></tr></thead>
          <tbody>
            {#each game.runeWords as w (w.id)}
              <tr><th>{w.name}</th><td>{MAGIC_ON[w.kind]}</td>
                {#if w.runes}<td>{w.runes.map((k) => runeName(k)).join(' + ')}</td><td class="w">{wordText(w, 3).join(', ')}</td>{:else}<td class="w" colspan="2"><em>{w.riddle}</em></td>{/if}</tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Once you spell a secret word, the Runes tab at the Enhancement Center shows its runes and its power. Jewelry here means rings, necklaces, artifacts and belts; armor means every piece of armor and shields.</p>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>☠ Curses and bargains</h2>
      <ul>
        <li>Odd things from the Junk Dealer's cart can carry a <strong>curse</strong>. You find out after you have fought with the item on. The Enhancement Center lifts it for gold (Upgrades &amp; repairs tab).</li>
        <li>Six of them are <strong>bargains</strong> (⚖): they take something and give something for it, for example more damage for a little of your health with every skill, or stronger nights for weaker days. Keep a bargain if it suits you. Higher-level items make bigger bargains.</li>
      </ul>
    </section>

    <section data-tab="craft" class:off={tab !== 'craft'}>
      <h2>◈ Item quality</h2>
      <p>Every weapon, piece of armor, shield, piece of jewelry, backpack, belt and tool has a <strong>quality</strong> (its make) besides its rarity. The two are separate rolls. Rarity decides the random bonuses and sockets; quality scales the item's <strong>base numbers</strong>: damage, armor, block, bag slots, tool strength and so on, and its sale value with them. Quality is written in front of the item's name and never changes after the item is made.</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Quality</th><th>Crude</th><th>Normal</th><th>Fine</th><th>Superior</th><th>Masterwork</th></tr></thead>
          <tbody>
            <tr><th>Base stats and value</th><td>−15%</td><td>as listed</td><td>+10%</td><td>+20%</td><td>+30%</td></tr>
            <tr><th>Drops, shops, the Junk Dealer</th><td>15%</td><td>50%</td><td>25%</td><td>9%</td><td>1%</td></tr>
          </tbody>
        </table>
      </div>
      <ul>
        <li><strong>Quality stacks with everything else by multiplying</strong>: a Superior (+20%) Rare piece two rarity steps above its pattern (+20%) upgraded to +3 at the Enhancement Center (+24%) has about 1.2 × 1.2 × 1.24 = 1.79 times the listed base numbers. Random bonus attributes are not scaled by quality.</li>
        <li><strong>Found gear</strong> (monster drops, chests, shop carts, quest rewards) always rolls the plain chances in the table. Nothing changes them. The only way to push quality is to <strong>craft</strong> the piece yourself.</li>
        <li><strong>Crafted gear rolls with your quality bonus</strong>. The bonus is a percentage from 0% to 150%, written <em>q</em> below. It reweights the five chances:
          <ul>
            <li>Crude: 15 × (1 − q), so it is gone at +100%</li>
            <li>Normal: 50 × (1 − q/2)</li>
            <li>Fine: 25 × (1 + q)</li>
            <li>Superior: 9 × (1 + 2q)</li>
            <li>Masterwork: 1 × (1 + 4q)</li>
          </ul>
          The five weights are then shared out again so they add up to 100%.
        </li>
      </ul>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Quality bonus</th><th>Crude</th><th>Normal</th><th>Fine</th><th>Superior</th><th>Masterwork</th><th>Average stats</th></tr></thead>
          <tbody>
            <tr><th>+0% (plain)</th><td>15%</td><td>50%</td><td>25%</td><td>9%</td><td>1%</td><td>+2.3%</td></tr>
            <tr><th>+25%</th><td>11.1%</td><td>43.0%</td><td>30.7%</td><td>13.3%</td><td>2.0%</td><td>+4.7%</td></tr>
            <tr><th>+50%</th><td>7.2%</td><td>36.2%</td><td>36.2%</td><td>17.4%</td><td>2.9%</td><td>+6.9%</td></tr>
            <tr><th>+75%</th><td>3.6%</td><td>29.7%</td><td>41.6%</td><td>21.4%</td><td>3.8%</td><td>+9.0%</td></tr>
            <tr><th>+100%</th><td>0%</td><td>23.4%</td><td>46.7%</td><td>25.2%</td><td>4.7%</td><td>+11.1%</td></tr>
            <tr><th>+150% (cap)</th><td>0%</td><td>10.6%</td><td>53.0%</td><td>30.5%</td><td>5.9%</td><td>+13.2%</td></tr>
          </tbody>
        </table>
      </div>
      <h3>What raises your quality bonus</h3>
      <p>Four things add up, each counted for the profession that makes the piece (Smithing, Woodworking, Leatherworking, Tailoring, Gemcutting or Enchanting):</p>
      <ul>
        <li><strong>Skill above the pattern</strong>: +1% for every profession level you are above the level the pattern asks for, at most <strong>+30%</strong>. A Smith of level 40 working a level 25 pattern gets +15%; working a level 40 pattern, nothing. Easy patterns come out better; a pattern above your skill gets nothing here and can fail as well.</li>
        <li><strong>The crafting tool</strong> you carry in its tool slot (smithing hammer, carpenter's saw, tanner's knife, tailor's needle, gem chisel, enchanting rod): <strong>+4% per tier</strong>, so +4% for a Copper tool and +40% for a Heartstone one. This is on top of what the tool already does for the craft.</li>
        <li><strong>Upgrades of that tool</strong> at the Enhancement Center: <strong>+2% per upgrade level</strong>, at most <strong>+20%</strong> (a +10 tool). Upgrades are unlimited for the tool's own numbers, but quality stops counting at +10.</li>
        <li><strong>Training from the Master</strong>: the lesson <em>Fine Finish</em>, taught by the Master of each of the six item-making crafts in the Profession Masters district of any city. <strong>+6% a rank, 5 ranks, +30%</strong> in all. The first rank needs profession level 10 and each further rank 12 levels more (10, 22, 34, 46, 58). It costs 300 gold for the first rank and 1.8 times more for each next one (300, 540, 972, 1,750, 3,149). A lesson counts only for its own craft: the Master Smith's Fine Finish does nothing for a ring you cut as a Gemcutter.</li>
        <li>All four together reach +108% today (30 + 28 + 20 + 30); the bonus itself is capped at <strong>+150%</strong>.</li>
      </ul>
      <h3>How the Masters shape a crafted piece</h3>
      <ul>
        <li><em>Fine Finish</em> raises the quality bonus, as above. It is the only lesson that changes the five quality chances directly.</li>
        <li><em>Masterwork</em> (the lesson; +2% a rank) raises the chance of <strong>exceptional work</strong>. An exceptional item is <strong>at least Superior</strong>: a Crude, Normal or Fine roll is lifted to Superior, and a Masterwork roll stays Masterwork. It also tries five times for a higher rarity. So exceptional work is the surest road to Superior, and Fine Finish the road to Masterwork-quality rolls.</li>
        <li><em>Steady Hands</em> cuts failures. A failed item never rolls quality at all: half the time it is ruined, half the time it is left as Junk, which is Crude with only 60% of the base numbers and no bonuses.</li>
        <li><em>Thrift</em> (keep the materials) and <em>Quick Work</em> (speed) do not touch quality, but they make each try cheaper and faster, and quality is a matter of tries.</li>
      </ul>
      <h3>The order of the rolls for one crafted piece</h3>
      <ol>
        <li><strong>Failure</strong>, when you are below the pattern's level (25% + 7% a missing level, less with Steady Hands). A failure ends here.</li>
        <li><strong>Aim</strong>, when you picked a higher rarity: the piece comes out with the chance the picker shows, or it is an ordinary failure. Aiming changes rarity and cost only; the quality chances are the same for an aimed and a plain piece.</li>
        <li><strong>Quality</strong>, with your quality bonus for this pattern.</li>
        <li><strong>Rarity</strong>, starting from the pattern's own rarity or the one you aimed for, with the usual upward steps.</li>
        <li><strong>Exceptional work</strong> (2% + 1% a level above the pattern, at most 60%, plus the Masterwork lesson): quality lifted to at least Superior, five tries at a rarer piece.</li>
      </ol>
      <h3>Where you see it</h3>
      <ul>
        <li><strong>Hero, Stats, Professions, Item quality</strong>: the plain chances, and for each of the six crafts your bonus split into Master, tool, tool upgrades and skill, the five chances you get on a pattern of your own level and on an easy one, and the average stat gain.</li>
        <li><strong>In a workshop</strong> every gear recipe shows <em>◈ quality +N%</em> and the chance of Fine or better for that very pattern (your skill above it counted in). Hover or tap and hold for the parts and all five chances.</li>
        <li><strong>At a Master</strong>, Fine Finish shows its rank, the next rank's price and what it gives.</li>
      </ul>
      <p class="small muted">Arrows, materials and brews have no quality, so Alchemy and Runecrafting have no quality bonus. All the numbers here are a first setting and may be tuned.</p>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🏰 Hearthmoor, the starting city</h2>
      <ul>
        <li>Hearthmoor is a <strong>place in Hearthmoor Vale</strong>, next to Mossy Hollow (45 s) and the Old Mill Road (90 s). New heroes wash ashore at the Wreck of the Gull and walk up to it. Whoever has sailed from its harbour does not come back: the cities of the mainland have everything it has. To use anything in it you have to be there.</li>
        <li>On the Vale's region map Hearthmoor is five areas, its <strong>districts</strong>: <strong>Central Square</strong> ⛲ (the gate, the bounty board, the guild hall, the tavern and townsfolk), <strong>Shops</strong> 🏪, <strong>Workshops</strong> ⚒ (the five workshops, the Herb Garden with its alchemy bench, and the Enhancement Center) and the two wings of the Hall of Masters: <strong>Class Masters</strong> 🏛 (the class trainers) and <strong>Profession Masters</strong> 🎓 (the twelve gathering and crafting Masters). Tap a district for its banner and a tile for every building in it, with who works there and the walk time. The district you stand in opens by default. You stand at one spot; tap a place to <strong>walk</strong> there: a few seconds across town (about 30 s from the gate to the class hall). Every service only works where it stands: hand quests to the person who gave them, buy at the apothecary, repair and upgrade at the Enhancement Center, craft at the workshop for that kind of item (jewelry at the Jewelry Workshop, brews at the Herb Garden), trade at the auction house.</li>
        <li>Arriving from the road always puts you at the gate. You can leave from anywhere in town: the paths and the World map are under the city.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>📜 Quests, bounties and townsfolk</h2>
      <ul>
        <li><strong>Quests:</strong> Captain Brannoc, Old Mag and Sister Wren each have a chain of quests (beat certain monsters, or win fights in a place). Each quest says where to go: the place and its land, and for a boss its lair. You can carry 6 quests at once. Wins count in manual and auto fights.</li>
        <li><strong>Quest log:</strong> the Quests tab lists every quest you carry, from anywhere: what to beat, where, your progress and who to hand it in to. You can carry 6 at once, class initiations included, and a finished quest keeps its slot until you hand it in. Monsters that count toward a quest are marked with 📜 on the Adventure tab (for "win fights in a place" quests, every monster there).</li>
        <li><strong>The Bounty Board</strong> stands by the gate of every city and port, and in every village, hamlet and town with a trade post. Take a bounty at one board and hand it in at any other. It has two kinds of repeatable notice, each once every 20 hours: a <strong>bounty for a land</strong> (win 15 fights anywhere in that land) and a <strong>Wanted</strong> notice for the strongest boss of a land (about twelve fights' pay for one head). A board posts the 24 notices that suit you best: up to 2 levels above you and 8 below, in your own kingdom's lands, the lands around that board and the neutral ones. Each shows how long the road is.</li>
        <li><strong>☠ Board of the fallen</strong>, beside the Bounty Board of every city: a hero beaten by a monster that one of their quests asked for is posted there with the monster and the place. A Bounty Board contract is <strong>lost</strong> with that fight and must be taken again (there is no wait); quests from people keep their progress. <strong>Avenge</strong> a posted hero by beating the same monster within a day: the Watch pays you a purse of about three fights' gold at that monster's level, and both of you are told. One posting per defeat, and at most one per quest every six hours.</li>
        <li><strong>Townsfolk:</strong> most places in the city have someone to talk to. Walk there and choose <strong>Talk</strong> to ask about their lives and the valley's past. Some questions only open after others, or once you are a higher level. A 💬 on a place means someone there has something new to say. Talking is free and changes nothing but what you know.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🏪 Shops and services</h2>
      <ul>
        <li><strong>Apothecary:</strong> buy Bandages, poultices, draughts and tonics, and mana potions from Dewdrop Vials (level 1) up to Wellspring Essence (level 35), and combat items (oils, charms, flasks). The strongest brews are made only by alchemists. They sit in your pouch (no bag space). Put one medicine and one mana potion on your <strong>belt</strong>: that is what you use in fights. Your belt item sets how many you can use per fight and how many of each you can carry (see Gear). Every hero starts with 20 Bandages and 10 Dewdrop Vials.</li>
        <li><strong>Enhancement Center</strong> (Crafts): everything that makes gear you already own better, in three tabs: <strong>Upgrades &amp; repairs</strong> (no limit but rising prices; repairs are only done here; lifting known curses), <strong>Enchanting</strong> and <strong>Runes</strong>.</li>
        <li><strong>Stables</strong> (Shops district): Hobb Tanner sells horses, and they are very expensive. A horse is gear: equip it in your <strong>Mount</strong> slot on the Hero tab. Only the equipped horse counts: it makes travel faster and adds saddlebag slots to your bag (+9, +15, +22, +33) and room to your Resource Bag (+900, +1,500, +2,200, +3,300). A new horse is saddled at once if your Mount slot is empty, otherwise it goes to your bag. Sell a spare horse for half its price, or trade it at the auction house.</li>
        {#if horsePrices}<li><strong>What a horse costs:</strong> {horsePrices}.</li>{/if}
        <li><strong>The Thorn &amp; Tankard</strong> (Square): the tavern, where you hire companions who fight beside you (see Combat, Companions and summons).</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🏦 The bank</h2>
      <p>Every city of the world has a bank among its shops (Hearthmoor and the cities of guilds have none). It is <strong>one bank with many doors</strong>: your account, your vault, your deposits and your loan are the same in all of them. Wilmot Grice counts everything twice.</p>
      <ul>
        <li><strong>The account</strong> keeps gold safe. Every loss of gold, to a monster, to the dark or to another hero, counts only the gold you carry. Putting gold in and taking it out is free. What you buy at the bank is paid from the account first, then from the gold on you.</li>
        <li><strong>The vault</strong> keeps items and materials, like the chest of a house, but it opens in every city. A chest is bigger and cheaper and stays where it is. You pay for each size once: worn gear, gear with runes in it and trade goods stay outside.
          <div class="scroll"><table class="grid">
            <thead><tr><th>Vault</th><th class="n">Gold</th><th class="n">Items</th><th class="n">Materials</th></tr></thead>
            <tbody>
              <tr><td>Small box</td><td class="n">2,000</td><td class="n">15</td><td class="n">1,000</td></tr>
              <tr><td>Large box</td><td class="n">8,000</td><td class="n">30</td><td class="n">2,500</td></tr>
              <tr><td>Strongroom</td><td class="n">30,000</td><td class="n">50</td><td class="n">5,000</td></tr>
              <tr><td>Double strongroom</td><td class="n">100,000</td><td class="n">75</td><td class="n">10,000</td></tr>
              <tr><td>Private vault</td><td class="n">300,000</td><td class="n">100</td><td class="n">20,000</td></tr>
            </tbody>
          </table></div>
        </li>
        <li><strong>Deposits:</strong> lock at least 100 gold away and get more back: 1% after 3 days, 3% after 7 days, 15% after 30 days. If you need it earlier, you get it without the interest. You can have 10 deposits, and all of them together can hold 5,000 gold for each of your levels. The gold comes into your account when you collect it.</li>
        <li><strong>Loans</strong> start at level 20, one at a time: 8% for 7 days, 15% for 14 days, 28% for 30 days. If you pay back early, you pay only for the days you used (a day begun is a day). You can also pay in parts.</li>
        <li><strong>How much you can borrow</strong> depends on your level and on what the bank thinks of you. For each of your levels it is 300 gold for a new customer, then 600, 1,200, 2,000 and at last 3,500 for a friend of the bank. You rise by one step when you pay back in time a loan of at least half of your limit that you kept for 3 days or longer.</li>
        <li><strong>A house helps:</strong> what you would get for your houses is added to the limit. If you borrow more than your level alone allows, your houses stand behind the loan, and you cannot sell them until it is paid.</li>
        <li><strong>On the last day</strong> the bank takes what you owe from your account by itself. If there is not enough, it adds 10% to the rest, once. From then on it keeps half of all gold you get until the debt is paid, and you fall by one step. The debt does not grow any more, and the bank never takes items or houses.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🏠 Your own house</h2>
      <ul>
        <li>Every city of the world has a section called <strong>Homes</strong>. On <strong>Home Street</strong> Petra Lockett sells you a house. Hearthmoor has none (nobody comes back to the isle). A guild city has it once its guild has built Home Street.</li>
        <li>You can own one house in each city. The first costs <strong>3,000 gold</strong>, and every further one twice as much as the one before. A house has no upkeep and never gets lost.</li>
        <li><strong>The chest</strong> keeps items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city: to use it you have to stand on Home Street there. Worn gear, gear with runes in it and caravan cargo cannot go in.</li>
        <li><strong>The bed</strong> gives you full health and mana at once and makes you <strong>Rested</strong> for 12 hours: more XP from fights (Auto-Battle too), gathering and crafting, wherever you go. You can sleep as often as you like, the 12 hours just begin anew.</li>
        <li>A bigger house takes gold, materials and time. You can use the house while the builders are at work.
          <div class="scroll"><table class="grid">
            <thead><tr><th>House</th><th class="n">Gold</th><th class="n">Building</th><th class="n">Items</th><th class="n">Materials</th><th class="n">Rested</th><th class="n">Rooms</th></tr></thead>
            <tbody>
              <tr><td>Cottage</td><td class="n">3,000</td><td class="n">at once</td><td class="n">30</td><td class="n">3,000</td><td class="n">+10% XP</td><td class="n">1</td></tr>
              <tr><td>Town house</td><td class="n">12,000</td><td class="n">10 min</td><td class="n">60</td><td class="n">8,000</td><td class="n">+12% XP</td><td class="n">2</td></tr>
              <tr><td>Stone house</td><td class="n">40,000</td><td class="n">30 min</td><td class="n">100</td><td class="n">20,000</td><td class="n">+14% XP</td><td class="n">3</td></tr>
              <tr><td>Manor</td><td class="n">120,000</td><td class="n">2 hours</td><td class="n">150</td><td class="n">40,000</td><td class="n">+17% XP</td><td class="n">5</td></tr>
              <tr><td>Great house</td><td class="n">350,000</td><td class="n">6 hours</td><td class="n">220</td><td class="n">80,000</td><td class="n">+20% XP</td><td class="n">5</td></tr>
            </tbody>
          </table></div></li>
        <li>You can sell a house once its chest is empty. Half of the gold you put into the house and its rooms comes back, the materials do not.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🚪 The rooms of a house</h2>
      <ul>
        <li>A house has space for one to five rooms, by its size. There are six kinds, each with three levels. Level 2 needs a town house, level 3 a manor.
          <div class="scroll"><table class="grid">
            <thead><tr><th>Room</th><th>Level 1</th><th>Level 2</th><th>Level 3</th></tr></thead>
            <tbody>
              <tr><td>Cellar: a bigger chest</td><td>+20 items, +5,000 materials</td><td>+50 items, +15,000 materials</td><td>+100 items, +40,000 materials</td></tr>
              <tr><td>Kitchen: quality bonus, fewer pots burn, faster</td><td>+8%, 30%, 15%</td><td>+15%, 55%, 30%</td><td>+25%, 80%, 50%</td></tr>
              <tr><td>Garden: beds, plants up to, harvest of a bed</td><td>2, Silver, 8</td><td>4, Thornheart, 10</td><td>6, Vaelsteel, 12</td></tr>
              <tr><td>Study: XP from gathering and crafting</td><td>+10%</td><td>+20%</td><td>+30%</td></tr>
              <tr><td>Trophy hall: hooks on the wall</td><td>3</td><td>6</td><td>12</td></tr>
              <tr><td>Guest room: guests a day, their XP while Rested</td><td>2, +8%</td><td>4, +12%</td><td>8, +16%</td></tr>
            </tbody>
          </table></div></li>
        <li><strong>Garden:</strong> put one herb, vegetable or grain into a bed and come back when it is ripe: 5 hours for Copper, 15 hours for Vaelsteel. Herbs of tiers 16 to 18 do not grow in a garden. You need the same Herbalism skill as for picking the plant in the wild, and the harvest teaches half as much. A ripe plant waits for you as long as it takes.</li>
        <li><strong>Kitchen:</strong> its bonus counts for every pot you start on Home Street in that city.</li>
        <li><strong>Study</strong> and <strong>Trophy hall</strong> add to the bed: what they give counts while you are Rested, from your next sleep on. Every boss you have beaten can hang on the wall, and each one gives 1% more XP from fights.</li>
        <li>The builders do one thing at a time, the house or one of its rooms. You can take a room out to make space for another one. Half of its gold comes back.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>📖 Guests and other houses</h2>
      <ul>
        <li>You decide who may come into your house: nobody, your friends, your friends and your guild, or everybody (Home Street, Your house, <strong>Guests</strong>). A new house is open to your friends. Heroes you have blocked always stay outside.</li>
        <li>Guests see your rooms, your trophies and your guest book. They never see your chest and cannot take anything.</li>
        <li><strong>Other houses</strong> on Home Street lists the houses of your friends and your guild, and the ten finest houses of the city that are open to you. You need no house of your own to visit.</li>
        <li><strong>The guest book:</strong> every guest can leave one line. The owner can take lines out, and anyone can report a bad one, as in the chats.</li>
        <li><strong>The Guest room:</strong> a guest who sleeps there gets full health and mana and is Rested, a little less than in a bed of their own. It takes 2, 4 or 8 guests a day. If you are better rested already, that stays.</li>
        <li><strong>✦ How fine a house is:</strong> 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each line in the guest book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).</li>
        <li><strong>In a guild city</strong> you can buy a house and build workshops too, once the guild has built Home Street. A fifth of the gold you pay for a house and its rooms there goes to the city. If the city falls, you lose nothing: your house and your workshops move to the nearest city of the world, with everything in them.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🔑 Your own workshop</h2>
      <ul>
        <li>On <strong>Craftsmen's Row</strong>, next to Home Street, there are six building plots: Melee, Ranged, Arcane, Jewelry, General and Alchemy. Jory Tenpenny's builders put a workshop up for you. It costs <strong>no gold</strong>, only planks and materials, and it has no upkeep.</li>
        <li>In your own workshop <strong>you pay no fee for the work</strong>, tempering included, however much you make. You still need the materials and the skill.</li>
        <li>Bring the materials in as many trips as you like: they wait on the building site, and you can take them back until the builders start. When everything is there, they start by themselves. With a house in the same city they take what is missing from its chest.</li>
        <li>Each grade takes more and makes the workshop better. You can use the workshop while the builders improve it:
          <div class="scroll"><table class="grid">
            <thead><tr><th>Grade</th><th class="n">Planks</th><th class="n">Materials</th><th>Of tier</th><th class="n">Building</th><th>Patterns up to</th><th class="n">Quality bonus</th><th class="n">Faster</th></tr></thead>
            <tbody>
              <tr><td>Plain workshop</td><td class="n">40</td><td class="n">20</td><td>Iron</td><td class="n">10 min</td><td>Silver</td><td class="n">+4%</td><td class="n">5%</td></tr>
              <tr><td>Good workshop</td><td class="n">80</td><td class="n">40</td><td>Silver</td><td class="n">30 min</td><td>Starsilver</td><td class="n">+8%</td><td class="n">10%</td></tr>
              <tr><td>Fine workshop</td><td class="n">140</td><td class="n">70</td><td>Starsilver</td><td class="n">2 hours</td><td>Thornheart</td><td class="n">+12%</td><td class="n">15%</td></tr>
              <tr><td>Great workshop</td><td class="n">220</td><td class="n">110</td><td>Thornheart</td><td class="n">6 hours</td><td>Skyforge</td><td class="n">+16%</td><td class="n">20%</td></tr>
              <tr><td>Masterwork workshop</td><td class="n">360</td><td class="n">180</td><td>Skyforge</td><td class="n">12 hours</td><td>Worldsteel</td><td class="n">+20%</td><td class="n">25%</td></tr>
            </tbody>
          </table></div></li>
        <li>Besides the planks a Melee Workshop takes ingots and a Ranged Workshop leather. The others take two materials: Arcane leather and essences, Jewelry ingots and gems, General ingots and leather, Alchemy ingots and herbs. Jory shows you the exact numbers.</li>
        <li><strong>Open to others:</strong> you can let friends, your guild or everybody work in your workshop, for free or for a part of the city's fee, up to twice as much. Guests bring their own materials and work with the bonuses of your grade. Their gold waits in your till on Craftsmen's Row. You can work there at the same time.</li>
        <li><strong>Of other heroes</strong> on Craftsmen's Row lists the workshops that are open to you, with grade and price. The price is fixed when you start the work.</li>
        <li>The city's own workshops stay as they are: they make everything, for a fee.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>🪙 The Junk Dealer</h2>
      <ul>
        <li><strong>Junk Dealer</strong> (Magpie Venn, Shops): the <strong>only place to sell</strong> items and materials for gold, in any city. Tick several items to sell them at once, or sell all trash. One sale takes <strong>as much as you like</strong>: tick any number of bag items, type how many of each material to sell (or <em>all</em>, or <em>Pick all shown</em>), and add spare consumables from your pouch (he pays a quarter of the Apothecary price), then press <strong>Sell</strong> once for everything. Tap an item's name in the sell list, or <strong>All details</strong> on a lot, to see its tier, every stat and what it needs. His cart of odd things (3 strange curios, 2 pawned finds, one of them a high-end piece, a crafted piece, a tool, a bundle of brews and one of materials) changes every hour. <strong>Every city's dealer has his own cart</strong>: everyone in that city bids on the same cart, but the cart in another city is a different one, and a guild city's dealer leans towards finds and materials for his land's level. Everything is settled the same way, and <strong>everything on it is auctioned</strong>: the first bid must meet the starting price (much higher for high-level pieces), each new bid must beat the last by 5%, and when nobody outbids for <strong>5 minutes</strong> the top bidder wins. Your gold is held while you lead and comes back if you are outbid; you get what you win even while away: ended auctions are settled by the server every minute, whether or not anyone has the game open. Lots nobody bid on leave at the top of the hour. <strong>Buyer beware</strong>: a curio has about a 35% chance and a find about 25% to carry a <strong>hidden curse</strong> (lower attributes, a harmful passive, or worse). A curse shows itself only after your first fight wearing the item. Lift it at the Enhancement Center for five times the item's value (at least 200 gold).</li>
        <li><strong>What he pays</strong>: the full price for gear that a hero made, half of its value for gear that was found or bought, and his list price for materials. Quality, rarity and every bonus line the piece was found or made with raise the price. Runes, enchantments, tempers and hearts do not: they are for whoever wears the piece. Runes in it go back to your pouch when you sell it.</li>
        <li><strong>Prices on his cart</strong>: the starting price follows rarity and is measured in fights of the piece's level: about 20 minutes of them for a common piece, three quarters of an hour for an uncommon one, an hour and a half for a rare one, four hours for an epic and ten for a legendary. Odd curios cost half as much again, and pieces of the first levels are cheaper.</li>
        <li><strong>Where you can sell</strong>: a gold coin ◉ marks every place that buys from you, on the map and in a city's list of buildings. <strong>Buys your items</strong> is the Junk Dealer (items, materials and spare consumables); <strong>Buys trade goods</strong> is a Market or a village's trade post; <strong>Sell to other heroes</strong> is the auction house. At the Junk Dealer's stall, <strong>Sell to him</strong> and <strong>Buy from his cart</strong> are two tabs, and selling opens first.</li>
        <li><strong>Selling ammunition</strong>: the Junk Dealer buys arrows, bolts and shot from your ammunition slot for a sixth of what the Fletcher asks, counted over the whole sale.</li>
      </ul>
    </section>

    <section data-tab="city" class:off={tab !== 'city'}>
      <h2>⚖ The auction house</h2>
      <ul>
        <li><strong>Auction house</strong> (from level 5): you can look at listings from anywhere, but listing, buying and taking back happen at the auction house. Sell items to other players for a price you set, and buy theirs. Listing costs 2% of the price, and the house keeps 5% when it sells. You can have up to 10 listings at once. Listings last 48 hours; take unsold items back under <strong>My own</strong>, the tab for all your listings and orders. The Buy tab shows what others sell, a line for each: its price, what you still lack to wear it, and what it is against the piece you wear (green = better). Choose a slot, or let <strong>Filters</strong> narrow the listings by rarity, level, price, weapon or armor type, and only what you can wear, can afford or is Thornblessed; sort by price, level or best rarity. A tap on the name opens the listing: its <strong>requirements</strong> (level, attributes, proficiency) ticked ✓ or ✗ for your hero, and a comparison stat by stat with what you wear in that slot.</li>
        <li><strong>Who may buy</strong> (v0.20.2): when you list an item or a stack of materials, pick who can see and buy it. <strong>⚑ My guild</strong>: only your guild's members, for half the listing fee. <strong>♜ My kingdom</strong>: only heroes of your side, for the normal fee. <strong>◎ Everyone</strong>: every hero, for one and a half times the fee. Your side's perk (Kaldmark pays more, Sunreach less) changes the fee first. Guild and kingdom listings carry a ⚑ or ♜ mark on their card, and the <strong>Sold to</strong> filter shows only one kind. A listing keeps its reach even if you later leave the guild or change sides. Listings from before this update are for everyone.</li>
        <li><strong>Materials at the auction house</strong>: Buy and Sell each have an <strong>Items</strong> side and a <strong>Materials</strong> side. To sell, pick a material from your Resource Bag, say how many and the <strong>price for one</strong>; the form shows the fee, the cut and what the Junk Dealer would pay for the same stack. Buyers take <strong>any part of a stack</strong> (type a number, or Max for as many as you can pay for and carry), so one listing can sell to many heroes, and the gold reaches you after each sale. The fee is 2% of the whole stack when you list it (at least 1 gold, kept even if nothing sells) and the house keeps 5% of each sale. A stack lasts 48 hours; Take back or Collect returns what is left to your Resource Bag, which must have room for it. You can have 10 material listings up, apart from your 10 item listings. Search by name, filter by kind and tier, and sort by the cheapest price for one, newest, highest tier or biggest stack. Bought materials go straight to your Resource Bag.</li>
        <li><strong>Ammunition at the auction house</strong>: arrows, bolts and shot are on the Materials side too, sold by the hundred from your ammunition slot, and you set the price for 100. A buyer takes any number of hundreds, up to what they can carry. Take back returns what is left to the slot.</li>
        <li><strong>Wanted goods</strong>: on the <strong>Wanted</strong> tab you ask for a material yourself. Say which, how many (1 to 999) and the <strong>price for one</strong>, at least what the Junk Dealer pays. The gold is set aside at once, with a fee of 2%. Any hero who carries the material can sell into your order, also in part, at an auction house or a village board, and is paid at once, less 5%. The goods come as a <strong>parcel</strong> to the city where you asked. An order stands for 7 days, and you can have 5 at a time; take one back and the gold for what is missing returns to you. In a guild's city that taxes its auction house, the tax is set aside too, and the city gets it only for goods that come. The <strong>quartermaster</strong> of your capital asks for three raw materials every day, up to 200 pieces of each, and pays up to 1.6 times what the Junk Dealer does, but no more than the cheapest trade post asks.</li>
        <li><strong>Picking items to sell</strong> (auction house, Junk Dealer, dismantling, trading): the bag tools filter by category, rarity, quality, value, and flags like <strong>Worse than worn</strong>, <strong>Can't wear</strong> and <strong>Duplicates</strong>. At the Junk Dealer, <strong>All shown below</strong> ticks everything the filters leave, and the materials list filters by kind and tier.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>⚑ Founding and running a guild</h2>
      <ul>
        <li>A <strong>guild</strong> is a company of adventurers. Once you have chosen your side you can ask any guild of it to take you, from wherever you are, on the Guild tab. To found one, walk to the <strong>Guild hall</strong> of any city.</li>
        <li><strong>Founding</strong> costs 500 gold and needs level 10. Choose a name (3-24 letters) and a tag of 2-4 letters or numbers. You become the leader.</li>
        <li><strong>Joining:</strong> pick a guild in the list and ask. The list says when somebody of a guild was last there, and those of the last week stand first. An officer or the leader accepts or refuses, from anywhere. You can have 3 requests out at once; one that nobody answers for 7 days falls away, and your journal tells you. Open guilds take you at once. A guild holds up to 30 members, and you can be in one guild at a time.</li>
        <li><strong>Ranks:</strong> the <strong>leader</strong> promotes members to officer and back, hands leadership to someone else, and can disband the guild. <strong>Officers</strong> answer requests, remove members, and change the motto, banner colour and whether joining is open. A leader must hand over leadership before leaving, unless they are the last member (then leaving disbands the guild).</li>
        <li>The <strong>Guild tab</strong> shows your guild from anywhere, on four pages: <strong>Members</strong>, <strong>Treasury</strong> (gold, storehouse, armoury and orders), <strong>Diplomacy</strong> (relations, wars, the ladder) and <strong>Kingdom</strong> (Guild Hall upgrades, founding and ruling a kingdom). The chat gets a <strong>Guild</strong> channel that only your guild can read, and the guild's notices stand under <strong>News</strong>.</li>
        <li><strong>Treasury:</strong> members give gold to their guild on the Treasury page of the Guild tab. It pays for buildings and garrisons.</li>
        <li><strong>Storehouse:</strong> on the Treasury page of the Guild tab. Any member can give materials from their Resource Bag; officers hand materials out to members.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>🤝 Diplomacy: alliances, pacts and Standing</h2>
      <ul>
        <li>Every pair of guilds is <strong>Allied</strong>, under a <strong>Pact</strong> or <strong>Neutral</strong>. The <strong>Diplomacy</strong> page of the Guild tab lists every other guild with its kingdom, members, lands, Standing and your relation to it. Only the guild <strong>leader</strong> makes and answers offers; an offer lasts a day.</li>
        <li><strong>Alliances</strong> are sworn for <strong>7 or 14 days</strong> and hold up to <strong>4 guilds</strong>. If one of the two guilds is already in an alliance, the other joins it until its term ends; two guilds that are both in alliances cannot merge them. When the term ends, the alliance ends and the guilds can swear a new one. Guilds at war with each other cannot swear an alliance or a pact. The founding guild's leader names the alliance and picks its colour. Leaving takes <strong>24 hours' notice</strong>, which can be taken back; an alliance left with one guild ends.</li>
        <li>Guilds of two kingdoms <strong>at war on a front</strong> cannot be allies. Independent guilds can ally with anyone.</li>
        <li><strong>Pacts</strong> last <strong>3 or 7 days</strong>. Guilds under a pact cannot declare war on each other, unless one breaks the pact (Standing -25 and the Oathbreaker mark for 7 days).</li>
        <li><strong>Standing</strong> (0 to 100, starting at 50) shows whether a guild keeps its word. Each pact or alliance that runs its course adds 2.</li>
        <li>If a guild offers you exactly what you have already offered it, the two offers meet and it is done at once.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>⚔ Guild wars</h2>
      <ul>
        <li>A land held by a guild can be besieged only during an <strong>open war</strong> with that guild, and only if the war <strong>claims</strong> that land. Lands held by no one, by a world ruler or by a crown need no war.</li>
        <li><strong>Declaring:</strong> the guild leader presses <strong>⚔ War</strong> beside a guild on the Diplomacy page of the Guild tab, ticks 1 to 3 of its lands and picks when the war opens: <strong>3 to 48 hours</strong> ahead. Both guilds, their allies and the whole server are told at once.</li>
        <li><strong>Cost</strong> (guild treasury): 2,000 gold plus 1,000 × each claimed land's grade (1 to 5 by level). Times your hero ratio if your side outnumbers theirs by over 1.5; ×1.5 at Standing below 30; half if your two kingdoms fight on a front. An open war costs 300 gold a day, and a treasury that cannot pay ends it.</li>
        <li><strong>Not allowed:</strong> wars inside one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once.</li>
        <li><strong>Mobilisation:</strong> until the war opens, allies of both guilds (also a guild that joins the alliance in that time) get a <strong>call to arms</strong> and must accept to fight. The attacker can call the war off before it opens: half the cost back, Standing -5.</li>
        <li><strong>Open war:</strong> heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (⚔ At war beside their name). The attacking side can besiege the claimed lands.</li>
        <li><strong>Winning a land back:</strong> the defenders may besiege a claimed land they lost in this war, but no other land of the attackers. A land that changed hands rests <strong>12 hours</strong> before the next siege of the same war. A land won back goes to the guild it was taken from, also when an ally wins the battle.</li>
        <li><strong>Peace</strong> is always an offer the other side must accept; peace before the war opens gives the attacker half the cost back. A war ends by itself after <strong>7 days</strong>. Every ending brings a <strong>72 hour truce</strong>. No peace can be made while a battle for a land is being fought; a siege whose battle has not begun is lifted by the peace, and at the 7 day limit the war waits for the battle of a siege already declared.</li>
        <li>Leaving an alliance while it fights a war on your side is <strong>betrayal</strong>: Standing -20 and no alliance for 48 hours.</li>
        <li><strong>War score:</strong> each side of an open war earns points. A claimed land taken or won back in a siege gives <strong>+40</strong> to the side that took it; a siege beaten off gives <strong>+25</strong> to the side that held; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side and 3 a day for the same hero, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.</li>
        <li><strong>Peace terms:</strong> a peace offer can carry terms: gold one side pays, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts, refuses, or answers with its own terms. The payer's treasury must hold the gold, and the paying side the land, when the peace is made. Peace without terms is a draw.</li>
        <li><strong>Enforced terms:</strong> a side <strong>100 points</strong> ahead may end the war on its own terms and take 20% of the loser's treasury; <strong>150 points</strong> ahead it may also take one claimed land the loser holds.</li>
        <li><strong>Who wins:</strong> the side that receives the peace terms or enforces its own; at the 7 day limit, the side with more points; the defenders if the attacker cannot pay its upkeep.</li>
        <li><strong>More war score:</strong> plundering an enemy settlement <strong>+3</strong> (at most 5 a day per side); a war or supply contract done on a front against the kingdom of a guild you are at war with <strong>+2</strong> (at most 10 a day per side).</li>
        <li><strong>Kingdom fronts:</strong> a land a guild takes in a siege from a guild of another kingdom pushes the front between the two kingdoms <strong>10 points</strong> toward the winners.</li>
        <li><strong>No bullying:</strong> declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.</li>
        <li><strong>Keeping watch:</strong> while your guild is at war, a badge beside your name counts down to the next thing that matters (a war opening, a siege's battle) and opens the Diplomacy page. On the World map, lands of guilds you fight are ringed in red, your allies' in blue, and the lands your wars claim carry a ⚑ flag.</li>
        <li><strong>Guild Hall upgrades:</strong> each guild star opens one row of upgrades, bought by the leader at the Guild Hall of a kingdom capital with gold from the treasury and materials (from the storehouse first, then the leader's bag). Stars are never spent. One star: War banner, Quartermaster (garrison soldiers 10% cheaper). Two: Mason's guild (repairs 25% stronger), War chest (wars 10% cheaper). Three: Fourth claim, Outriders (faster to your battles). Four: Barracks (25% bigger garrisons), Drill yard (soldiers +15% health). Five: the Royal charter, the right to found a kingdom. If Glory fades and the guild loses stars, upgrades above its stars switch off until it earns them back.</li>
        <li><strong>Founding a kingdom:</strong> an independent guild with the Royal charter that holds 8 lands joined by roads, one with a city of its own, can proclaim a kingdom on the Kingdom page of the Guild tab for 100,000 gold and the Crown regalia (rare ingots and planks). The leader names it, picks which guild city becomes the capital (the others stay as its towns) and one royal edict, an advantage with a drawback. For 7 days the realm must hold while any guild may declare war on it, with no new-land shield; if it drops below 8 joined lands or loses the capital, the coronation fails and half the gold is lost. On day 7 the kingdom is crowned and every hero of the guild becomes its citizen. At most 2 player kingdoms at a time.</li>
        <li><strong>Vassals:</strong> an independent guild can pledge itself to a crown on the Kingdom page of the Guild tab. Before the crowning only the founders' allies can, and their lands count toward the realm. Afterwards any independent guild that holds land may ask, and the <strong>Monarch</strong> (the leader of the royal guild) accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it leaves by declaring independence. The royal guild itself cannot leave.</li>
        <li><strong>Citizens:</strong> any hero can join a player kingdom like an old one, up to 15 heroes for each crown land. A newcomer from the isle is let in only if the capital's land is at most 5 levels above them.</li>
        <li><strong>Crown treasury:</strong> the Monarch sets a tax of 0 to 10% on the gold guilds of the kingdom collect from their settlements and cities. Citizens can give gold, and the Monarch grants it to guilds of the kingdom. Upkeep is <strong>500 gold a day per crown land</strong>. From the third unpaid day the outermost land leaves the crown, one a day: its guild keeps it, but it no longer counts. Each paid day brings one back.</li>
        <li><strong>Fronts of a player kingdom:</strong> 14 days after the crowning up to two bordering kingdoms open a front against it. Lands held by guilds never flip there: a full meter wins 5,000 gold in tribute, and a crown that cannot pay loses its outermost land.</li>
        <li><strong>The War of the crown:</strong> a capital can be claimed and besieged only while its kingdom has <strong>4 crown lands or fewer</strong>, and it never changes hands by peace terms. Its battle comes <strong>3 hours</strong> after the siege is declared, behind walls six times as thick, with 30 crown soldiers, and the heroes of vassal guilds in the land defend it (unless their guild is in another alliance).</li>
        <li><strong>The fall of a kingdom:</strong> when the capital is taken, the royal guild is gone or the Monarch gives up the crown. The conqueror takes the city, the crown treasury and 20 Glory. The kingdom's guilds become independent and keep their other lands; its heroes become free citizens of Ashcross and may choose a new side once for free. The old royal guild waits 30 days before founding another kingdom.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>★ Glory and guild stars</h2>
      <ul>
        <li><strong>Glory</strong> is a guild's record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler's or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who hold every claimed land when an open war of at least a day ends (lands won back count) <strong>6</strong>, each ally on the winning side <strong>4</strong>.</li>
        <li>No glory in beating the weak: Glory is <strong>halved</strong> when the enemy side has under half your heroes, and <strong>none</strong> is given under a quarter. One enemy guild can bring you at most <strong>30 Glory in 30 days</strong> (the fall of a kingdom is not counted).</li>
        <li><strong>Stars</strong> come at 10, 30, 75, 150 and 300 Glory and show beside the guild's name. Glory fades by <strong>10% each month</strong>, so stars must be kept by fighting.</li>
        <li>The <strong>guild ladder</strong> on the Diplomacy page ranks guilds by Glory and shows their wars won and lost, sieges won and held, and pacts kept and broken.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>🏹 Sieges and the battle for a land</h2>
      <ul>
        <li><strong>Sieges:</strong> any guild, even a guild of one, can take a land from its ruler, or from another guild during a war that claims it. An officer or the leader, standing in that land or in one next to it by road, declares a siege from the World map (1,000 gold, paid by them; a siege cannot be called off). Before you pay, the land's panel shows how strong its walls are, how hard you strike, and how many heroes like you it takes. Every land and province can be besieged except Hearthmoor Vale, so a guild can grow its realm one province at a time.</li>
        <li>A siege gives <strong>30 minutes' notice</strong>: the <strong>encirclement</strong> starts the moment it is declared. Members of the besieging guild who are in the land press <strong>Assault the walls</strong> once a minute: the hit uses your attack and Intellect, and the walls hit back. Members of the guild that holds the land press <strong>Repair the walls</strong> instead. Heroes of allied guilds that answered the call to arms do the same for their side, with siege engines from their own armoury.</li>
        <li><strong>A ruler's land</strong> (or one held by no guild) must have its walls broken inside the 30 minutes: then the land and all its places go to the besieging guild at once; otherwise the siege fails. No battle is fought for it. The time runs from the declaration on, so be there before you declare.</li>
        <li><strong>A guild's land</strong> goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers <strong>Breach</strong>: +10% attack for their first 10 turns. Breaking the walls early does not bring the battle forward.</li>
        <li><strong>Quiet hours:</strong> no battle for a land may start between <strong>00:00 and 08:00 Kyiv time</strong>, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.</li>
        <li><strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours (12 from the two sides of the war it changed hands in). A land that held is safe from the same side for 12, and a guild can face at most 2 sieges a day from one side of a war.</li>
        <li><strong>Where to declare:</strong> standing in the land itself or in a land next to it by road.</li>
        <li><strong>Underdog bonus:</strong> when the attackers' heroes on the field outnumber the defenders' by more than 1.5 to 1, the defenders get <strong>+10% health and damage</strong> for every further 0.5 of the ratio, up to +30%.</li>
        <li><strong>Reinforcements:</strong> a hero of either side who reaches the land after the battle began joins it at the start of every <strong>10th round</strong> (rounds 11, 21, 31 and on).</li>
        <li><strong>👑 Crown soldiers:</strong> a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to <strong>30 crown soldiers</strong> for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.</li>
        <li><strong>The battle for the land:</strong> a <strong>guild's</strong> land is decided in a field battle at minute 30 of the siege, if any member of the holding guild (or of its alliance) stands in the land, or any of its buildings has soldiers. Otherwise it falls to the besiegers at that minute, never sooner.
          <ul>
            <li><strong>Muster.</strong> The 30 minutes of the encirclement are the muster: both guilds are told in guild chat at once. The land's panel shows the countdown and who stands on the field. No new soldiers can be hired once the walls are down.</li>
            <li><strong>Who fights.</strong> Besiegers: every member of the besieging guild and of its alliance standing anywhere in the land with at least 1 HP. Defenders: every member of the holding guild and of its alliance standing in the land, plus the <strong>regional garrison</strong>: the soldiers of every building in the whole land, each building as one <strong>company</strong>. In a war, only the allies whose guild <strong>answered the call to arms</strong> fight. Heroes on Auto-Battle, Group Auto-Battle or gathering there are called to the field (those runs stop). Heroes on the road, at a workbench or in another fight are left out.</li>
            <li><strong>A live battle, played by hand.</strong> When the 30 minutes end, the battle opens on every fighter's screen as a live turn-based fight, like the ring (see Party &amp; PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero's turn follows the <strong>turn clock</strong> below. Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.</li>
            <li><strong>Garrison companies</strong> act at once on their turn, played by the server. A company has the HP of all its soldiers; each soldier has 8% of the HP and 35% of the attack of the land's guard (Castles raise the HP, Archer Towers the damage). It strikes with as many soldiers as can reach: 2 per standing enemy hero, shared among the companies. <strong>Ballistae</strong> and caught beasts fight the same way, as companies of one.</li>
            <li><strong>Who the server's fighters strike.</strong> Companies, ballistae, beasts and heroes on instinct spread out: each picks a foe few of its side are fighting yet and keeps at it until it falls. Soldiers and beasts go for the heroes in front of them, ballistae for enemy engines and companies, heroes on instinct for wounded foes.</li>
            <li><strong>The turn clock.</strong> A round lasts <strong>20 seconds plus 3 for each hero</strong> playing their own turns, shared out: each hero's turn is 3 seconds + 20 seconds ÷ the heroes playing (one hero 23 s, four heroes 8 s, twenty-four heroes about 4 s). Companies, ballistae and heroes on instinct act at once and take no time.</li>
            <li><strong>On instinct.</strong> A hero who is away when the battle begins is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. If your clock runs out, the server plays that one turn the same way and you keep command. <strong>Leave the field</strong> takes you out of the battle for good.</li>
            <li><strong>Damage</strong> follows the ring's rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder (75%) than they strike each other (45% at level 20, 28% at level 50).</li>
            <li><strong>Who wins.</strong> The side with someone left standing. After 120 rounds (duels in the ring stop at 30), the side with the larger share of its HP left holds the field. A draw means the defenders hold. If no besieger stands in the land when the muster ends, the defenders win; if nobody defends, the land falls.</li>
            <li><strong>After.</strong> Besiegers win: the land and its buildings are theirs, and the old garrisons are scattered (0 soldiers). Defenders win: the siege fails and each building keeps only the soldiers that survived. As in the ring, nobody is hurt for real: heroes leave with the HP and mana they came with, and nobody loses gold or gear. The report (everyone's final state and the whole fight log) stays on the land's panel for a day.</li>
          </ul></li>
        <li>If a guild that holds land disbands, the land goes back to its old ruler. While a guild stands in a siege it cannot be disbanded, and its last member cannot leave.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>🏘 Buildings and the land's economy</h2>
      <ul>
        <li><strong>Buildings:</strong> officers of a guild that holds a land, standing in it, build up to 8 there. Each one is a <strong>place</strong> with a path from the land's entry; officers can pick its spot on the map (📍). Every building has <strong>its own plot</strong> on the World map and the region map, drawn as what it is: a farm with its fields, a walled city with streets, a castle with a moat, a mine with its pit, a sawmill by a stream, a camp inside a palisade. The plot grows with the building's level, and improvements show (more fields, thicker walls, more carts). Tap a plot to open the building: its panel shows the view from inside with its parts named, what it gives the land, and Walk here. Standing there you collect, upgrade, improve and garrison it, or raid it if it is not yours.
          <ul>
            <li><strong>Camp</strong> (1,500): 40 gold an hour, houses 15. <strong>Village</strong> (8,000): houses 60, 30 gold an hour, +5 stability. Their gold (and how much the stash holds) is <strong>multiplied by the people living there</strong>: ×1, plus ×1 for every 6 residents. A land's people are shared out among its camps, villages and cities by housing, so a level 3 village (60 gold an hour, 120 beds) in a full land earns 1,260 gold an hour, and only 250 if hunger has driven the land down to 19 people. Feed the land to keep it full.</li>
            <li><strong>Farm</strong> (3,000): 40 food an hour, needs 8 workers. <strong>Garden</strong> (2,500): herbs and a little food, 6 workers, +5 stability.</li>
            <li><strong>Mine</strong> (5,000): 14 ore an hour and now and then a gem, 12 workers. <strong>Sawmill</strong> (4,000): 14 logs an hour, 10 workers. Goods are of the land's tier and go to the guild <strong>storehouse</strong>, not to gold.</li>
            <li><strong>Archer Tower</strong> (4,000): the land's garrison deals 20% more damage. <strong>Castle</strong> (15,000, one per land): the land's garrison has 35% more HP. Both work against raiders and in sieges.</li>
            <li><strong>City</strong> (25,000, one per land): houses 120 and starts as a bare gate; its guild builds it up into a town (see Guild cities and City works).</li>
          </ul></li>
        <li><strong>People, food and stability:</strong> each land has a <strong>population</strong> that grows up to its housing while there is food, and leaves when there isn't. Each person eats half a food an hour. Farms, mines, mills and gardens only work at full speed when the land has people for every job. <strong>Stability</strong> (0-100) settles near 70 when fed and 20 when starving; gardens, villages and cities raise it, high city taxes and raided buildings lower it. Gold, goods and taxes are multiplied by 0.5 + stability/100. People pay <strong>land taxes</strong> (0.6 gold each an hour) into the stash of the buildings that house them. The land strip on the map shows 👥 people, 🌾 food, ⚖ stability and ⚒ staffing.</li>
        <li><strong>Collecting:</strong> any member standing at a building brings its stash home: gold to the treasury, goods to the storehouse. The economy keeps running while nobody is there, for up to 3 days.</li>
        <li><strong>Levels and improvements:</strong> there is no top level. Officers standing at a building raise its level from the treasury (each level costs more than the last); each level adds 50% output and stash, 50% more soldiers and tougher guards. Each building also has two <strong>improvements</strong> (for example Hunters and Palisade on a camp, Granary and Irrigation on a farm) that officers buy one step at a time, also with no cap.</li>
        <li><strong>Garrisons:</strong> officers hire soldiers for each building. Each soldier makes its guards 60% tougher and costs 60 gold a day from the treasury; if it can't pay, soldiers leave. Castles and Archer Towers in the land make every garrison there stronger.</li>
        <li><strong>Raids:</strong> anyone outside the owning guild can raid a building at any time. Travel to it and press Raid to fight its garrison (or its settlers, if it has none). Win and you take half its gold and half its goods into your Resource Bag; an Archer Tower or Castle is burned instead. A raided building recovers for 6 hours: no raids, no output and no bonus until then.</li>
        <li>If another guild takes the land, the buildings become theirs. If the land goes back to its old ruler, they burn.</li>
      </ul>
    </section>

    <section data-tab="guilds" class:off={tab !== 'guilds'}>
      <h2>🏗 Guild cities and City works</h2>
      <ul>
        <li><strong>Cities:</strong> a city is a second town in the land that its guild builds from nothing: an apothecary, Enhancement Center, weapon and armour shops, fletcher, toolmaker, curio shop, auction house, its own Junk Dealer, the five workshops and a Herb Garden for alchemy, each only once it is built (see City works). As it grows, its <strong>quarters</strong> appear inside its walls on the region map like Hearthmoor's districts: the plot itself is the <strong>Central Square</strong> (the gate, bounty board, guild hall, tavern), and the <strong>Shops</strong>, <strong>Workshops</strong> and <strong>Class Masters</strong> quarters show up as soon as their first building stands. Tap a quarter to see its buildings and walk to them. Its officers (or the <strong>governor</strong> they name) set its <strong>laws</strong>: a road toll for travellers entering the land (up to 1,000 gold; high tolls lower stability), and taxes on shop purchases, auction buys and crafting there (up to 25% each), and whether outsiders may use the city at all. Guild members pay no toll or tax. Taxes fill the city's treasury, which is collected like any stash; the governor can be given a share.</li>
        <li><strong>City works</strong>: every guild city is built from scratch, and each city keeps its own progress. Stand at its gate and open <strong>🏗 City works</strong>:
          <ul>
            <li>An officer presses <strong>Start</strong> on a building to mark out its ground. Up to <strong>2</strong> buildings go up at once in one city.</li>
            <li>Then <strong>any member</strong> standing in the city brings what it needs: <strong>Give</strong> takes gold from your purse or materials from your Resource Bag; officers can also pay <strong>From guild</strong> (the treasury and storehouse). Nobody can give more than is still missing. The bar shows how much is delivered.</li>
            <li>Once everything is in, the <strong>builders</strong> need time (10 to 45 minutes), shown as a green bar and a countdown. Then the building opens in the city by itself, even if nobody is there.</li>
            <li>Some buildings need another first: the Melee, Ranged, Arcane and Jewelry Workshops and the Enhancement Center need the <strong>General Workshop</strong>. An officer can call off a project before the builders start; what was delivered goes to the treasury and storehouse.</li>
            <li>What things cost: Junk Dealer 1,500 gold + 30 Birch Planks (10 min); Apothecary 3,000 + planks and herbs; Herb Garden 3,000; Toolmaker 3,500; General Workshop 4,000 + planks, copper and leather (20 min); Fletcher 4,000; Tavern 4,000; Weaponsmith and Armorer 5,000; Curio shop 6,000; Guild hall 6,000; Stables 8,000; Home Street with Craftsmen's Row 10,000 + 120 Oak Planks, 40 Iron Ingots and 20 leather (45 min); Melee and Ranged Workshops 8,000 with Iron materials (30 min); Arcane 9,000; Jewelry 10,000; Enhancement Center 12,000 (45 min); Auction house 15,000 + 120 Oak Planks, 60 Iron Ingots and 20 Cut Quartz (45 min). The panel lists the exact materials.</li>
            <li>The <strong>class trainers</strong> are people, not buildings: hire each for 12,000 gold, or invite them for free once the land has 120 people and stability 60. Everything they offer works just as in Hearthmoor.</li>
            <li>Hearthmoor, the starting city, is already fully built.</li>
          </ul></li>
      </ul>
    </section>

    <section data-tab="chronicle" class:off={tab !== 'chronicle'}>
      <h2>🌊 The Night the Rivers Came Back</h2>
      <p>In the Thornfall, forty years ago, the thorns drank the rivers of the empire dry, and the lands behind them were lost and crossed out on every map. This winter the dead Heartstone under Ashcross beat once, one single time. From the crater to the coast the thorns let go. The rivers ran back into their old beds along the borders and around the crater, and beside them rose 150 lost lands, 18 of them close around each capital.</p>
      <p>The sea drew back from every shore. Hearthmoor Isle lies further out now, with four lands of its own that nobody had walked since that night, and the far continents and islands are a longer way off. By morning the masons were out, and every border has one great bridge again. Nobody knows why the thorns let go.</p>
      <p><button onclick={() => (story.night = true)}>Watch that night again</button></p>
      <h2>📜 Chronicle</h2>
      {#if chron === null}<p class="muted">Opening the book…</p>
      {:else if !chron.length}<p class="muted">Nothing written yet. The story quests on Hearthmoor Isle and the first tasks from your steward fill this book.</p>
      {:else}
        {#each chron as c (c.id)}
          <h3>{c.title}</h3>
          <p>{c.intro}</p>
        {/each}
      {/if}
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>⬆ Level table</h2>
      <p class="small muted">XP needed for the next level, XP earned in all, and what a hero of that level has to spend. Base HP is before Vitality and class bonuses.</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Level</th><th class="n">XP to next</th><th class="n">XP in all</th><th class="n">Attribute points</th><th class="n">Passive points</th><th class="n">Skill points</th><th class="n">Skill slots</th><th class="n">Base HP</th><th class="n">Attribute soft cap</th></tr></thead>
          <tbody>
            {#each LEVELS as lv (lv)}
              <tr><th>{lv}</th><td class="n">{lv < MAX_LEVEL ? xpToNext(lv).toLocaleString(): 'cap'}</td><td class="n">{xpTotal(lv).toLocaleString()}</td><td class="n">{(lv - 1) * 5}</td>
                <td class="n">{lv + Math.floor(lv / 5)}</td><td class="n">{Math.floor(lv / 2) + Math.floor(lv / 10)}</td><td class="n">{lv >= 60 ? 12 : lv >= 50 ? 11 : Math.min(10, 2 + Math.floor(lv / 5))}</td>
                <td class="n">{40 + 8 * lv}</td><td class="n">{20 + 4 * lv}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>🪨 Tiers and materials</h2>
      <p class="small muted">Everything gathered, dropped and crafted follows the same 18 tiers, named after 18 metals. Proficiency is what tools, weapons, armor and recipes of that tier ask for. "Step" is what the tier counts as wherever a rule says "per tier".</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Tier</th><th class="n">Land and monster level</th><th class="n">Step</th><th class="n">Proficiency needed</th><th class="n">Raw materials sell for</th><th class="n">Refined ones sell for</th></tr></thead>
          <tbody>
            {#each TIERS as t (t)}
              <tr><th><Metal {t} /></th><td class="n">{TIER_LEVELS[t - 1]}</td><td class="n">{tierPow(t)}</td><td class="n">{PROF_NEED[t - 1]}</td><td class="n">{game.resources[matId('ore', t)]?.value ?? '-'} gold</td><td class="n">{game.resources[matId('ingot', t)]?.value ?? '-'} gold</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Ore and ingots carry the name of the metal. Planks, leather, cloth and cut gems carry the name of the log, the hide, the rags or the gem they are made of.</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Tier</th>{#each RES_KINDS as k (k)}<th>{RESOURCE_KIND[k]}</th>{/each}</tr></thead>
          <tbody>
            {#each TIERS as t (t)}
              <tr><th><Metal {t} /></th>{#each RES_KINDS as k (k)}<td>{resName(k, t)}</td>{/each}</tr>
            {/each}
          </tbody>
        </table>
      </div>
      <ul>
        <li>Ore, logs and herbs are gathered, gems come from mines, and monsters leave all of these and hides, rags and essence too: see What monsters leave under Gathering &amp; crafting.</li>
        <li>Ingots, planks, leather and cut gems are made at the General Workshop from ore, logs, hides and gems of the same tier. Rags are woven into cloth and essence is fused up a tier (3 into 1) or split down (1 into 2) at the Arcane Workshop, and 3 herbs can be turned into 1 of the next tier at the Herb Garden.</li>
        <li>A monster's materials follow its own level, not the land's.</li>
      </ul>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>⛏ Gathering numbers</h2>
      <h3>Chance to find something on a try (before the skill's +0.4% per level)</h3>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Tool tier ↓ / place tier →</th>{#each TIERS as t (t)}<th class="n"><Metal {t} coin /></th>{/each}</tr></thead>
          <tbody>
            {#each [0, ...TIERS] as tool (tool)}
              <tr><th>{#if tool}<Metal t={tool} />{:else}Bare hands{/if}</th>{#each TIERS as t (t)}<td class="n">{pc(gatherChance(tool, t))}</td>{/each}</tr>
            {/each}
          </tbody>
        </table>
      </div>
      <h3>Seconds for one try</h3>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Place tier</th><th class="n">Base</th><th class="n">Same-tier tool, skill at the tier's need</th><th class="n">Same-tier tool, skill 25 above</th><th class="n">Same-tier tool, skill 100</th></tr></thead>
          <tbody>
            {#each TIERS as t (t)}
              <tr><th><Metal {t} /></th><td class="n">{Math.round(20 + 5 * tierPow(t))}</td><td class="n">{gatherTime(t, PROF_NEED[t - 1], t)}</td><td class="n">{gatherTime(t, Math.min(100, PROF_NEED[t - 1] + 25), t)}</td><td class="n">{gatherTime(t, 100, t)}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <h3>Units an hour with Auto-Gather (average)</h3>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Place tier</th><th class="n">Bare hands, skill at need</th><th class="n">Tool one tier below</th><th class="n">Same-tier tool</th><th class="n">Same-tier tool, skill 25 above</th><th class="n">Tool one tier above</th><th class="n">Vaelsteel tool, skill 100</th></tr></thead>
          <tbody>
            {#each TIERS as t (t)}
              <tr><th><Metal {t} /></th><td class="n">{gatherHour(t, PROF_NEED[t - 1], 0)}</td><td class="n">{t > 1 ? gatherHour(t, PROF_NEED[t - 1], t - 1): '-'}</td><td class="n">{gatherHour(t, PROF_NEED[t - 1], t)}</td>
                <td class="n">{gatherHour(t, Math.min(100, PROF_NEED[t - 1] + 25), t)}</td><td class="n">{gatherHour(t, PROF_NEED[t], t + 1)}</td><td class="n">{gatherHour(t, 100, 15)}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">"Skill at need" means the skill a tool of that tier asks for (0, 5, 10, 20 and so on up to 88 for Vaelsteel). Mines add gems on top: 15% of finds, +1% per pickaxe tier.</p>
      <h3>Proficiency XP</h3>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Level</th>{#each [5, 10, 20, 30, 40, 50, 60, 75, 100] as l (l)}<th class="n">{l}</th>{/each}</tr></thead>
          <tbody><tr><th>XP in all</th>{#each [5, 10, 20, 30, 40, 50, 60, 75, 100] as l (l)}<td class="n">{(5 * l * l).toLocaleString()}</td>{/each}</tr></tbody>
        </table>
      </div>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>🎒 Backpacks and mounts</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Backpack</th><th class="n">Level</th><th class="n">Bag slots</th><th class="n">Resource capacity</th></tr></thead>
          <tbody>
            {#each packs as p (p.id)}
              <tr><th>{p.name}</th><td class="n">{p.min_level}</td><td class="n">+{p.capacity ?? 0}</td><td class="n">+{(p.res_capacity ?? (p.capacity ?? 0) * 200).toLocaleString()}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Base numbers: quality (crude −15% to masterwork +30%), a higher rarity and Smith upgrades (+8% a level) raise both. Hide Satchel to Thornhide Trekker's Pack are made at the General Workshop; the others drop from monsters or turn up on the Junk Dealer's cart (see the Item database).</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Mount</th><th class="n">Level</th><th class="n">Price</th><th class="n">Travel speed</th><th class="n">On long roads</th><th class="n">Bag slots</th><th class="n">Resource capacity</th></tr></thead>
          <tbody>
            {#each guideData.mounts as m (m.id)}
              <tr><th>{m.name}</th><td class="n">{m.min_level}</td><td class="n">{m.price.toLocaleString()}</td><td class="n">+{pc(m.speed)}</td><td class="n">+{pc(m.speed * 5)}</td><td class="n">+{m.bag}</td><td class="n">+{(m.bag * 100).toLocaleString()}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Training at the Stables: Gait +10% speed a level (10 levels), Saddlebags +2 bag slots and +200 resource capacity a level (5 levels), Barding 10% fewer road ambushes a level (5 levels).</p>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>🗡 Weapon kinds</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Kind</th><th>Hands</th><th class="n">Reach</th><th>Strikes with</th><th class="n">Speed</th><th>What it adds</th></tr></thead>
          <tbody>
            {#each wtypes as w (w.id)}
              <tr><th>{w.name}</th><td>{w.hands}</td><td class="n">{w.offensive ? w.reach: '-'}</td><td>{SCALE[(w as unknown as { scale?: string }).scale ?? 'str'] ?? ''}</td><td class="n">{w.offensive ? `×${Number(w.speed_mult).toFixed(2)}`: '-'}</td>
                <td>{[Number(w.crit) ? `+${pc(w.crit)} crit`: '', Number(w.dbl) ? `+${pc(w.dbl)} double strike`: '', Number(w.dodge) ? `+${pc(w.dodge)} dodge`: '', Number(w.pierce) ? `ignores ${pc(w.pierce)} of physical resistance`: '',
                  Number(w.stun) ? __t('{0} stun', [pc(w.stun)]): '', Number(w.far) ? `long shot +${pc(w.far ?? 0)}`: '', Number(w.near) ? (Number(w.near) > 0 ? `point blank −${pc(w.near ?? 0)}` : `point blank +${pc(-Number(w.near))}`): '', Number(w.brace) ? `brace strike ${pc(w.brace ?? 0)}`: '',
                  Number(w.opening) ? `opens ${w.opening} ${w.opening === 1 ? 'step': 'steps'} further`: '', Number(w.parting) ? `parting shot ${pc(w.parting ?? 0)}`: '', w.magic ? 'spell damage': '', !w.offensive ? 'no basic attack': ''].filter(Boolean).join(', ') || 'plain damage'}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Armor kinds: robes +2% spell damage a piece; light +0.6% dodge a piece; medium +1% max HP a piece; heavy 35% more armor, slower attacks, less dodge, and one step less when closing in with 4 or more pieces.</p>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>💎 Rarity and quality</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Rarity</th><th>Bonus attributes</th><th class="n">Rune sockets</th><th>Notes</th></tr></thead>
          <tbody>
            <tr><th class="trash">Junk</th><td>none</td><td class="n">0</td><td>25% weaker than usual when a drop rolls down to it. Shop gear is Junk.</td></tr>
            <tr><th>Common</th><td>sometimes 1</td><td class="n">1</td><td></td></tr>
            <tr><th class="uncommon">Uncommon</th><td>1</td><td class="n">1</td><td></td></tr>
            <tr><th class="rare">Rare</th><td>1-2</td><td class="n">2</td><td>Dismantles into essence too. Announced in chat.</td></tr>
            <tr><th class="epic">Epic</th><td>2</td><td class="n">3</td><td>Dismantles into a cut gem too. Belts: +1 use per fight.</td></tr>
            <tr><th class="legendary">Legendary</th><td>3, each 25% stronger</td><td class="n">3</td><td>Announced to the whole valley.</td></tr>
            <tr><th class="mythical">Mythical</th><td>4, each 50% stronger</td><td class="n">3</td><td>8% of legendary rolls.</td></tr>
          </tbody>
        </table>
      </div>
      <p class="small">A drop is one step above its item's usual rarity about 5% of the time (+10% stats for each step), and reaches Epic or Legendary that way only 1.5% of the time.</p>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Quality</th><th>Crude</th><th>Normal</th><th>Fine</th><th>Superior</th><th>Masterwork</th></tr></thead>
          <tbody><tr><th>Base stats</th><td>−15%</td><td>as listed</td><td>+10%</td><td>+20%</td><td>+30%</td></tr></tbody>
        </table>
      </div>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>🧪 Consumables</h2>
      {#if !guideData.ready}<p class="muted small">Loading…</p>{/if}
      <div class="scroll">
        <table class="grid wrapc">
          <thead><tr><th>Name</th><th>Belt pool</th><th class="n">Level</th><th class="n">Apothecary</th><th>Effect</th></tr></thead>
          <tbody>
            {#each guideData.consumables as c (c.id)}
              <tr><th>{c.name}</th><td>{c.slot === 'heal' ? 'healing': c.slot}</td><td class="n">{c.min_level}</td><td class="n">{c.brewed_only ? 'brewed only': `${c.price.toLocaleString()} g`}</td><td>{conEffect(c)}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Every one of them can be brewed at the Herb Garden (Alchemy). Recipes and materials are in the Item database.</p>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>👹 Monster traits and special attacks</h2>
      <table>
        <tbody>
          {#each Object.values(game.monsterTraits) as t (t.id)}<tr><th>{t.name}</th><td>{t.blurb}</td></tr>{/each}
        </tbody>
      </table>
      <h3>Special attacks</h3>
      <table>
        <tbody>
          {#each Object.values(game.monsterMoves) as m (m.id)}<tr><th>{m.warned ? '⚠ ': ''}{m.name}</th><td>{m.blurb}</td></tr>{/each}
        </tbody>
      </table>
      <p class="small muted">⚠ marks attacks that are announced at the start of the turn, so you can Defend. Only bosses use those.</p>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>ᚱ Runes</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Rune</th><th>Letter</th><th>Stat</th><th class="n">Rank I gives</th></tr></thead>
          <tbody>
            {#each guideData.runes as r (r.id)}
              <tr><th>{r.glyph} {r.name}</th><td>{r.letter ?? ''}{#if r.means}<span class="muted">{' '}· {r.means}</span>{/if}</td><td>{r.blurb}</td><td class="n">{Math.abs(Number(r.base)) < 1 ? `${Number(r.base) < 0 ? '−' : '+'}${(Math.abs(Number(r.base)) * 100).toFixed(2).replace(/\.?0+$/, '')}%` : `+${r.base}`}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Each rank is about 2.2 times the one before (three runes of a rank combine into one of the next, up to rank X), and every refine level adds 10% of the rune's value.</p>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>📈 Proficiencies</h2>
      <table>
        <tbody>
          {#each game.proficiencies as p (p.id)}<tr><th>{p.name}</th><td><span class="muted">{p.kind}</span> · {p.blurb}</td></tr>{/each}
        </tbody>
      </table>
    </section>

    <section data-tab="tables" class:off={tab !== 'tables'}>
      <h2>🏘 Guild buildings</h2>
      <div class="scroll">
        <table class="grid">
          <thead><tr><th>Building</th><th class="n">Cost</th><th class="n">Per land</th><th class="n">Houses</th><th class="n">Workers</th><th class="n">Gold / h</th><th class="n">Food / h</th><th>Goods / h</th></tr></thead>
          <tbody>
            {#each guideData.buildings as b (b.id)}
              <tr><th>{b.icon} {b.name}</th><td class="n">{Number(b.cost).toLocaleString()}</td><td class="n">{b.max_per_land}</td><td class="n">{b.housing || '-'}</td><td class="n">{b.workers || '-'}</td>
                <td class="n">{Number(b.gold_hour) || '-'}</td><td class="n">{Number(b.food_hour) || '-'}</td><td>{b.res_kind ? `${b.res_hour} ${RESOURCE_KIND[b.res_kind as ResourceKind]?.toLowerCase() ?? b.res_kind} of the land's tier`: '-'}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
      <p class="small muted">Numbers at level 1 with every job filled; each building level adds 50%, and stability multiplies output by 0.5 to 1.5. A land holds 8 buildings in all.</p>
    </section>

        <div class="end"><button class="primary" onclick={onclose}>Got it</button></div>
      </div>
    </div>
  </div>
</Window>

<style>
  .book { flex: 1; min-height: 0; display: flex; flex-direction: column; }
  .q { flex: 2 1 0; min-width: 0; }
  .runote { margin: 0; padding: 0.4rem 1rem; border-bottom: 1px solid var(--line); }
  .body { flex: 1; min-height: 0; display: grid; grid-template-columns: 230px minmax(0, 1fr); }
  /* Sidebar: the categories. */
  .side { border-right: 1px solid var(--line); overflow-y: auto; padding: 0.6rem 0.5rem 1rem; background: color-mix(in srgb, var(--bg, #000) 25%, var(--panel)); }
  .cats { display: flex; flex-direction: column; gap: 2px; }
  .cats button { display: flex; align-items: center; gap: 0.55rem; width: 100%; min-height: 34px; padding: 0.3rem 0.6rem; border: 1px solid transparent; border-radius: 8px;
    background: transparent; text-align: left; font-size: 0.9rem; color: var(--text); }
  .cats button:hover { background: var(--panel-2); }
  .cats button.on { background: var(--chosen); border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); color: var(--accent); font-weight: 600; }
  .cats .ci { width: 1.3rem; text-align: center; flex: none; }
  /* Content. */
  .pane { overflow-y: auto; overflow-x: hidden; min-width: 0; padding: 1rem 1.3rem 1.5rem; scroll-padding-top: 0.5rem; }
  .intro { margin-bottom: 0.6rem; }
  .ititle { margin: 0; font-size: 1.35rem; color: var(--accent); }
  .intro p { margin: 0.2rem 0 0; }
  .found { display: flex; flex-wrap: wrap; gap: 0.35rem; margin-top: 0.5rem; }
  section { min-width: 0; margin: 0.45rem 0; padding: 0 1.1rem; border: 1px solid var(--line); border-radius: 12px; background: color-mix(in srgb, var(--panel-2) 55%, var(--panel)); }
  section.off { display: none; }
  .searching section { display: none; }
  .searching :global(section.hit) { display: block; }
  section :global(> h2) { margin: 0; font-size: 1.08rem; scroll-margin-top: 0.6rem; }
  section :global(> h2 > .hb) { display: flex; align-items: center; gap: 0.5rem; width: 100%; min-height: 2.9rem; padding: 0.3rem 0; background: none; border: 0; font: inherit; letter-spacing: inherit; color: inherit; text-align: left; }
  section :global(> h2 > .hb)::after { content: '▾'; margin-left: auto; color: var(--muted); font-size: 0.9rem; transition: transform 0.15s; }
  section :global(> h2):hover { color: var(--accent); }
  section:not(:global(.open)) > :global(:not(h2)) { display: none; }
  section:global(.open) { padding-bottom: 1rem; }
  section:global(.open) > :global(h2) { margin-bottom: 0.5rem; border-bottom: 1px solid color-mix(in srgb, var(--accent) 35%, var(--line)); color: var(--accent); }
  section:global(.open) > :global(h2 > .hb)::after { transform: rotate(180deg); }
  .searching :global(section.hit > *) { display: revert; }
  h3 { margin: 0.9rem 0 0.25rem; font-size: 0.98rem; color: var(--accent); }
  ol { padding-left: 1.3rem; margin: 0.3rem 0; }
  ul { padding-left: 1.15rem; margin: 0.3rem 0; }
  li { margin: 0.32rem 0; line-height: 1.5; }
  li::marker { color: color-mix(in srgb, var(--accent) 70%, var(--muted)); }
  section :global(li > strong:first-child) { color: var(--accent); font-weight: 600; }
  p { line-height: 1.55; }
  .lead { font-size: 1.02rem; margin-top: 0; }
  .note, section :global(p.small.muted) { padding: 0.45rem 0.7rem; border-left: 3px solid color-mix(in srgb, var(--accent) 60%, var(--line)); background: color-mix(in srgb, var(--accent) 6%, transparent); border-radius: 0 6px 6px 0; font-size: 0.86rem; }
  .scroll { overflow-x: auto; }
  table { border-collapse: collapse; width: 100%; font-size: 0.93rem; margin: 0.4rem 0; }
  th { text-align: left; vertical-align: top; padding: 0.4rem 0.75rem 0.4rem 0.4rem; color: var(--accent); white-space: nowrap; }
  td { padding: 0.4rem 0.4rem; border-bottom: 1px solid var(--line); vertical-align: top; }
  tbody tr:nth-child(even) { background: color-mix(in srgb, var(--text) 3%, transparent); }
  tr:first-child td { border-top: 1px solid var(--line); }
  .where th { white-space: normal; width: min(42%, 14rem); }
  .grid th, .grid td { padding: 0.28rem 0.6rem 0.28rem 0.4rem; white-space: nowrap; font-size: 0.87rem; }
  .grid td.w { white-space: normal; min-width: 15rem; }
  .grid thead th { color: var(--muted, #a89f8c); font-weight: 400; border-bottom: 1px solid var(--line); }
  .grid td.n, .grid th.n { text-align: right; }
  .wrapc td { white-space: normal; }
  .hp { color: #98cf7c; }
  .mana { color: #6aaeee; }
  /* Start here: a tile per category. */
  /* Classes. */
  .classes { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(16rem, 100%), 1fr)); gap: 0.5rem; margin-top: 0.6rem; }
  .ccard { display: flex; gap: 0.7rem; text-align: left; align-items: flex-start; padding: 0.7rem; border-radius: 10px; min-height: 0; background: var(--panel); }
  .ccard:hover { border-color: var(--accent); }
  .cicon { font-size: 1.8rem; line-height: 1; width: 2.4rem; height: 2.4rem; display: grid; place-items: center; border-radius: 50%; flex: none;
    background: color-mix(in srgb, var(--accent) 15%, var(--panel-2)); border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); font-size: 1.25rem; }
  .cbody { display: flex; flex-direction: column; gap: 0.25rem; min-width: 0; }
  .cbody strong { color: var(--accent); font-size: 1.02rem; }
  .cbody .muted { line-height: 1.35; }
  .chips { display: flex; flex-wrap: wrap; align-items: center; gap: 0.25rem; }
  .chips .gchip, .found .gchip { display: inline-block; height: auto; width: auto; line-height: 1.4; padding: 0.05rem 0.45rem; border-radius: 999px; border: 1px solid var(--line); background: var(--panel-2); font-size: max(0.76rem, var(--fs-min)); white-space: nowrap; }
  .gchip.sub { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); }
  td .good { color: var(--good, #7fbf7f); }
  td .bad { color: var(--bad-text); }
  .gchip.bad { color: var(--bad-text); border-color: color-mix(in srgb, var(--bad) 45%, var(--line)); }
  .gchip.ring { color: var(--muted); }
  button.gchip { min-height: 0; cursor: pointer; }
  .sub { margin-top: 0.8rem; padding: 0.6rem 0.8rem; border-radius: 10px; border: 1px solid var(--line); background: var(--panel); }
  .subhead { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 0.3rem 0.8rem; }
  .subhead h3 { margin: 0; }
  .mech { padding: 0.4rem 0.6rem; border-radius: 8px; background: color-mix(in srgb, var(--accent) 7%, transparent); }
  .specs { display: grid; grid-template-columns: max-content 1fr; gap: 0.3rem 0.8rem; margin: 0.5rem 0 0; font-size: 0.88rem; }
  .specs dt { color: var(--accent); font-weight: 600; }
  .specs dd { margin: 0; color: var(--text); }
  .end { display: flex; justify-content: center; margin-top: 1rem; }
  /* Phones: categories become a strip. */
  @media (max-width: 760px) {
    .q { order: 3; flex: 1 1 100%; margin: 0 0.6rem 0.35rem 0; }
    .body { grid-template-columns: minmax(0, 1fr); grid-template-rows: auto minmax(0, 1fr); }
    .side { border-right: none; border-bottom: 1px solid var(--line); padding: 0.4rem 0.5rem; overflow: visible; }
    .cats { flex-direction: row; overflow-x: auto; gap: 0.3rem; scrollbar-width: none; }
    .cats button { width: auto; flex: none; border-color: var(--line); border-radius: 999px; padding: 0.2rem 0.65rem; white-space: nowrap; font-size: 0.84rem; min-height: 32px; }
    .pane { padding: 0.7rem 0.7rem 1.2rem; }
    section { padding: 0 0.75rem; }
    .specs { grid-template-columns: 1fr; gap: 0 0; }
    .specs dd { margin-bottom: 0.4rem; }
    th { white-space: normal; }
    .where th { width: 34%; }
  }
</style>
